package oficina;

import java.math.BigDecimal;
import java.sql.*;
import java.util.ArrayList;
import java.util.List;

/**
 * Acesso ao banco da Oficina Mecânica (JDBC + PostgreSQL).
 * Cada operação é uma transação controlada aqui: commit se deu certo, rollback se o banco recusou.
 * As regras de negócio (RN-01 a RN-05) ficam nas procedures e no trigger de postgresql/procedures/procedures.sql;
 * esta classe só chama e traduz os erros (BL001 = regra violada, BL002 = estoque insuficiente).
 */
public class OficinaRepositorio implements AutoCloseable {

    /** Erro de negócio devolvido pelo banco (SQLSTATE 'BL...') ou dado recusado por constraint (classe 23). */
    public static class ErroNegocio extends Exception {
        private final String codigo;
        public ErroNegocio(String codigo, String mensagem) { super(mensagem); this.codigo = codigo; }
        public String getCodigo() { return codigo; }
        public boolean isRegraDeNegocio() { return codigo.startsWith("BL"); }
    }

    /** Resultado de uma operação: id/valor devolvidos pela procedure e avisos (RAISE NOTICE) do banco. */
    public record Resultado(Integer id, BigDecimal valor, List<String> avisos) {}

    @FunctionalInterface
    private interface Operacao<T> { T executar() throws SQLException, ErroNegocio; }

    private final Connection conn;

    private OficinaRepositorio(Connection conn) { this.conn = conn; }

    /** Conecta usando DB_HOST, PG_PORT, DB_NAME, DB_USER, DB_PASSWORD (padrões do docker-compose do projeto). */
    public static OficinaRepositorio conectar() throws SQLException {
        String host = env("DB_HOST", "localhost");
        String porta = env("PG_PORT", "5432");
        String banco = env("DB_NAME", "oficina");
        String url = "jdbc:postgresql://" + host + ":" + porta + "/" + banco
                + "?escapeSyntaxCallMode=call"            // faz {call proc(?)} virar CALL proc(?)
                + "&connectTimeout=5&loginTimeout=5";    // não fica pendurado se o banco não responder
        Connection c = DriverManager.getConnection(url, env("DB_USER", "oficina"), env("DB_PASSWORD", "oficina_pwd"));
        c.setAutoCommit(false);                           // a aplicação decide commit/rollback
        return new OficinaRepositorio(c);
    }

    private static String env(String nome, String padrao) {
        String v = System.getenv(nome);
        return (v == null || v.isBlank()) ? padrao : v;
    }

    public String infoConexao() throws SQLException {
        DatabaseMetaData md = conn.getMetaData();
        return md.getURL().replaceAll("\\?.*$", "") + "\nUsuário: " + md.getUserName()
                + "\n" + md.getDatabaseProductName() + " " + md.getDatabaseProductVersion();
    }

    // ------------------------------------------------------------------ operações (CALL das procedures)

    /** CALL sp_abrir_os(veículo, mecânico, km): abre a OS em status A. A placa é resolvida para o id do veículo. */
    public Resultado abrirOs(String placa, int idMecanico, int km) throws SQLException, ErroNegocio {
        return transacao(() -> {
            int idVeiculo = idDoVeiculo(placa);
            try (CallableStatement cs = conn.prepareCall("{call sp_abrir_os(?, ?, ?, ?)}")) {
                cs.setInt(1, idVeiculo);
                cs.setInt(2, idMecanico);
                cs.setInt(3, km);
                cs.setNull(4, Types.INTEGER);
                cs.registerOutParameter(4, Types.INTEGER);
                cs.execute();
                return new Resultado(cs.getInt(4), null, coletarAvisos(cs));
            }
        });
    }

    /** CALL sp_iniciar_os(os): A -> E. RN-03 (máximo de 3 OS em execução por mecânico). */
    public Resultado iniciarOs(int idOs) throws SQLException, ErroNegocio {
        return transacao(() -> {
            try (CallableStatement cs = conn.prepareCall("{call sp_iniciar_os(?)}")) {
                cs.setInt(1, idOs);
                cs.execute();
                return new Resultado(idOs, null, coletarAvisos(cs));
            }
        });
    }

    /** CALL sp_adicionar_servico(os, serviço): RN-01 (garantia) e RN-04 (fidelidade). Devolve o valor cobrado. */
    public Resultado incluirServico(int idOs, int idServico) throws SQLException, ErroNegocio {
        return transacao(() -> {
            try (CallableStatement cs = conn.prepareCall("{call sp_adicionar_servico(?, ?, ?)}")) {
                cs.setInt(1, idOs);
                cs.setInt(2, idServico);
                cs.setNull(3, Types.NUMERIC);
                cs.registerOutParameter(3, Types.NUMERIC);
                cs.execute();
                return new Resultado(null, cs.getBigDecimal(3), coletarAvisos(cs));
            }
        });
    }

    /** CALL sp_adicionar_peca(os, peça, quantidade): o trigger baixa o estoque (RN-02). */
    public Resultado incluirPeca(int idOs, int idPeca, int quantidade) throws SQLException, ErroNegocio {
        return transacao(() -> {
            try (CallableStatement cs = conn.prepareCall("{call sp_adicionar_peca(?, ?, ?)}")) {
                cs.setInt(1, idOs);
                cs.setInt(2, idPeca);
                cs.setInt(3, quantidade);
                cs.execute();
                return new Resultado(null, null, coletarAvisos(cs));
            }
        });
    }

    /** CALL sp_concluir_os(os): E -> C (RN-05). Devolve o valor total. */
    public Resultado concluirOs(int idOs) throws SQLException, ErroNegocio {
        return transacao(() -> {
            try (CallableStatement cs = conn.prepareCall("{call sp_concluir_os(?, ?)}")) {
                cs.setInt(1, idOs);
                cs.setNull(2, Types.NUMERIC);
                cs.registerOutParameter(2, Types.NUMERIC);
                cs.execute();
                return new Resultado(idOs, cs.getBigDecimal(2), coletarAvisos(cs));
            }
        });
    }

    /** CALL sp_cancelar_os(os): A ou E -> X, devolvendo as peças ao estoque (RN-05). */
    public Resultado cancelarOs(int idOs) throws SQLException, ErroNegocio {
        return transacao(() -> {
            try (CallableStatement cs = conn.prepareCall("{call sp_cancelar_os(?)}")) {
                cs.setInt(1, idOs);
                cs.execute();
                return new Resultado(idOs, null, coletarAvisos(cs));
            }
        });
    }

    // ------------------------------------------------------------------ consultas (sempre com bind)

    public String consultarOsPorPlaca(String placa) throws SQLException, ErroNegocio {
        return transacao(() -> {
            String sqlVeiculo = "SELECT v.marca, v.modelo, v.km_atual, c.nome FROM veiculo v "
                    + "JOIN cliente c ON c.id_cliente = v.id_cliente WHERE v.placa = ?";
            StringBuilder sb = new StringBuilder();
            try (PreparedStatement ps = conn.prepareStatement(sqlVeiculo)) {
                ps.setString(1, normalizarPlaca(placa));
                try (ResultSet rs = ps.executeQuery()) {
                    if (!rs.next()) return "Nenhum veículo cadastrado com a placa " + normalizarPlaca(placa) + ".";
                    sb.append(String.format("%s %s | %d km | dono: %s%n%n",
                            rs.getString(1), rs.getString(2), rs.getInt(3), rs.getString(4)));
                }
            }
            String sqlOs = "SELECT o.id_os, "
                    + "CASE o.status WHEN 'A' THEN 'Aberta' WHEN 'E' THEN 'Em execução' "
                    + "WHEN 'C' THEN 'Concluída' WHEN 'X' THEN 'Cancelada' END, "
                    + "o.data_abertura, m.nome, o.valor_total "
                    + "FROM ordem_servico o JOIN veiculo v ON v.id_veiculo = o.id_veiculo "
                    + "JOIN mecanico m ON m.id_mecanico = o.id_mecanico WHERE v.placa = ? ORDER BY o.id_os";
            try (PreparedStatement ps = conn.prepareStatement(sqlOs)) {
                ps.setString(1, normalizarPlaca(placa));
                try (ResultSet rs = ps.executeQuery()) {
                    sb.append(String.format("%-5s %-12s %-11s %-18s %10s%n", "OS", "Status", "Abertura", "Mecânico", "Total"));
                    boolean alguma = false;
                    while (rs.next()) {
                        alguma = true;
                        sb.append(String.format("%-5d %-12s %-11s %-18s %10s%n", rs.getInt(1), rs.getString(2),
                                rs.getDate(3), rs.getString(4), rs.getBigDecimal(5).toPlainString()));
                    }
                    if (!alguma) sb.append("Este veículo ainda não tem OS.");
                }
            }
            return sb.toString();
        });
    }

    /** Veículos, mecânicos, serviços e peças: apoio para o usuário escolher placa e códigos. */
    public String catalogo() throws SQLException, ErroNegocio {
        return transacao(() -> {
            StringBuilder sb = new StringBuilder("VEÍCULOS (placa | modelo | km atual | OS em andamento)\n");
            try (Statement st = conn.createStatement();
                 ResultSet rs = st.executeQuery(
                    "SELECT v.placa, v.marca || ' ' || v.modelo, v.km_atual, "
                  + "(SELECT count(*) FROM ordem_servico o WHERE o.id_veiculo = v.id_veiculo AND o.status IN ('A','E')) "
                  + "FROM veiculo v ORDER BY v.placa")) {
                while (rs.next())
                    sb.append(String.format("%-8s | %-24s | %7d | %s%n", rs.getString(1), rs.getString(2),
                            rs.getInt(3), rs.getInt(4) > 0 ? "sim" : "não"));
            }
            sb.append("\nMECÂNICOS (id | nome | ativo | OS em execução)\n");
            try (Statement st = conn.createStatement();
                 ResultSet rs = st.executeQuery(
                    "SELECT m.id_mecanico, m.nome, m.ativo, "
                  + "(SELECT count(*) FROM ordem_servico o WHERE o.id_mecanico = m.id_mecanico AND o.status = 'E') "
                  + "FROM mecanico m ORDER BY 1")) {
                while (rs.next())
                    sb.append(String.format("%3d | %-18s | %-5s | %d/3%n", rs.getInt(1), rs.getString(2),
                            rs.getBoolean(3) ? "sim" : "não", rs.getInt(4)));
            }
            sb.append("\nSERVIÇOS (id | nome | mão de obra)\n");
            try (Statement st = conn.createStatement();
                 ResultSet rs = st.executeQuery("SELECT id_servico, nome, valor_mao_obra FROM servico ORDER BY 1")) {
                while (rs.next())
                    sb.append(String.format("%3d | %-30s | %8s%n", rs.getInt(1), rs.getString(2), rs.getBigDecimal(3)));
            }
            sb.append("\nPEÇAS (id | descrição | preço | estoque/mínimo)\n");
            try (Statement st = conn.createStatement();
                 ResultSet rs = st.executeQuery(
                    "SELECT id_peca, descricao, preco_venda, estoque_atual, estoque_minimo FROM peca ORDER BY 1")) {
                while (rs.next())
                    sb.append(String.format("%3d | %-34s | %8s | %d/%d%n", rs.getInt(1), rs.getString(2),
                            rs.getBigDecimal(3), rs.getInt(4), rs.getInt(5)));
            }
            return sb.toString();
        });
    }

    // ------------------------------------------------------------------ infraestrutura

    /** As procedures pedem o id do veículo; a tela pede a placa. */
    private int idDoVeiculo(String placa) throws SQLException, ErroNegocio {
        try (PreparedStatement ps = conn.prepareStatement("SELECT id_veiculo FROM veiculo WHERE placa = ?")) {
            ps.setString(1, normalizarPlaca(placa));
            try (ResultSet rs = ps.executeQuery()) {
                if (rs.next()) return rs.getInt(1);
            }
        }
        throw new ErroNegocio("BL001", "Veículo de placa " + normalizarPlaca(placa) + " não está cadastrado.");
    }

    /** Executa e dá commit; se o banco recusar, rollback e traduz o erro (no PostgreSQL um erro aborta a transação). */
    private <T> T transacao(Operacao<T> op) throws SQLException, ErroNegocio {
        try {
            T r = op.executar();
            conn.commit();
            return r;
        } catch (ErroNegocio e) {
            try { conn.rollback(); } catch (SQLException ignorado) { /* conexão já caiu */ }
            throw e;
        } catch (SQLException e) {
            try { conn.rollback(); } catch (SQLException ignorado) { /* conexão já caiu */ }
            String estado = e.getSQLState() == null ? "" : e.getSQLState();
            if (estado.startsWith("BL") || estado.startsWith("23")) {
                throw new ErroNegocio(estado, mensagemLimpa(e));
            }
            throw e;
        }
    }

    private static String mensagemLimpa(SQLException e) {
        if (e instanceof org.postgresql.util.PSQLException p && p.getServerErrorMessage() != null) {
            var m = p.getServerErrorMessage();
            if (m.getSQLState() != null && m.getSQLState().startsWith("23") && m.getConstraint() != null)
                return "O banco recusou o dado (restrição " + m.getConstraint() + ").";
            return m.getMessage();                        // texto do RAISE EXCEPTION, sem o prefixo "ERROR:"
        }
        return e.getMessage();
    }

    private static List<String> coletarAvisos(Statement st) throws SQLException {
        List<String> lista = new ArrayList<>();
        for (SQLWarning w = st.getWarnings(); w != null; w = w.getNextWarning()) lista.add(w.getMessage());
        return lista;
    }

    private static String normalizarPlaca(String placa) {
        return placa == null ? "" : placa.replaceAll("[\\s-]", "").toUpperCase();
    }

    @Override public void close() throws SQLException { conn.close(); }
}
