package oficina;

import java.math.BigDecimal;
import java.sql.*;
import java.util.*;
import java.util.concurrent.*;

/**
 * Testa as regras RN-01 a RN-05 pela mesma camada JDBC que a interface usa, sobre o banco recém-carregado
 * (esquema + dados de exemplo + procedures do grupo). Os testes gravam dados: recarregue o banco antes de cada grupo.
 */
public class TesteRegras {
    static int ok = 0, falhas = 0;

    static void confere(String nome, boolean cond) {
        if (cond) ok++; else falhas++;
        System.out.println((cond ? "  OK    " : "  FALHA ") + nome);
    }

    /** Executa e devolve o SQLSTATE do erro de negócio, ou "OK" se passou. */
    static String codigo(Callable<?> c) {
        try { c.call(); return "OK"; }
        catch (OficinaRepositorio.ErroNegocio e) { return e.getCodigo(); }
        catch (Exception e) { return "TECNICO:" + e; }
    }

    /** Consulta direta (fora da aplicação) para conferir o que ficou gravado. */
    static String um(String q) throws Exception {
        String url = "jdbc:postgresql://" + System.getenv().getOrDefault("DB_HOST", "localhost") + ":"
                + System.getenv().getOrDefault("PG_PORT", "5432") + "/" + System.getenv().getOrDefault("DB_NAME", "oficina");
        try (Connection c = DriverManager.getConnection(url, System.getenv().getOrDefault("DB_USER", "oficina"),
                System.getenv().getOrDefault("DB_PASSWORD", "oficina_pwd"));
             Statement s = c.createStatement(); ResultSet rs = s.executeQuery(q)) {
            rs.next(); return rs.getString(1);
        }
    }

    /** Executa um comando direto no banco (fora da aplicação) e devolve "OK" ou o SQLSTATE do erro. */
    static String estadoSql(String sql) {
        String url = "jdbc:postgresql://" + System.getenv().getOrDefault("DB_HOST", "localhost") + ":"
                + System.getenv().getOrDefault("PG_PORT", "5432") + "/" + System.getenv().getOrDefault("DB_NAME", "oficina");
        try (Connection c = DriverManager.getConnection(url, System.getenv().getOrDefault("DB_USER", "oficina"),
                System.getenv().getOrDefault("DB_PASSWORD", "oficina_pwd"));
             Statement s = c.createStatement()) {
            s.executeUpdate(sql);
            return "OK";
        } catch (SQLException e) {
            return e.getSQLState();
        }
    }

    static boolean igual(BigDecimal v, String esperado) { return v != null && v.compareTo(new BigDecimal(esperado)) == 0; }

    /** Roda o grupo de testes ("regras" ou "concorrencia") e devolve true se não houve falha. */
    public static boolean executar(String modo) throws Exception {
        ok = 0; falhas = 0;
        if (modo.equals("concorrencia")) concorrencia(); else regras();
        System.out.println("\n" + ok + " verificações OK, " + falhas + " falhas");
        return falhas == 0;
    }

    // ------------------------------------------------------------------ concorrência

    static void concorrencia() throws Exception {
        System.out.println("RN-03 concorrente: 6 OS do mecânico 3 iniciando ao mesmo tempo (ele começa com 0 em execução)");
        String[] placas = {"ABC1D23", "GHI2J34", "MNO3P45", "PQR6789", "STU5V67", "YZA7B89"};
        int[] kms = {45200, 38000, 67000, 150000, 21000, 79000};
        List<Integer> ids = new ArrayList<>();
        try (OficinaRepositorio r = OficinaRepositorio.conectar()) {
            for (int i = 0; i < placas.length; i++) ids.add(r.abrirOs(placas[i], 3, kms[i]).id());
        }
        ExecutorService ex = Executors.newFixedThreadPool(6);
        CountDownLatch largada = new CountDownLatch(1);
        List<Future<String>> fs = new ArrayList<>();
        for (int id : ids) fs.add(ex.submit(() -> {
            try (OficinaRepositorio r = OficinaRepositorio.conectar()) {
                largada.await();
                return codigo(() -> r.iniciarOs(id));
            }
        }));
        largada.countDown();
        int sucesso = 0, recusadas = 0;
        for (var f : fs) { String c = f.get(); if (c.equals("OK")) sucesso++; else if (c.equals("BL001")) recusadas++; }
        confere("exatamente 3 iniciaram", sucesso == 3);
        confere("as outras 3 receberam BL001", recusadas == 3);
        confere("banco tem 3 OS em execução do mecânico 3", um("select count(*) from ordem_servico where id_mecanico=3 and status='E'").equals("3"));

        System.out.println("RN-02 concorrente: peça 9 (saldo 4), duas OS pedindo 3 unidades ao mesmo tempo");
        CountDownLatch l2 = new CountDownLatch(1);
        List<Future<String>> g = new ArrayList<>();
        for (int os : new int[]{13, 14}) g.add(ex.submit(() -> {
            try (OficinaRepositorio r = OficinaRepositorio.conectar()) {
                l2.await();
                return codigo(() -> r.incluirPeca(os, 9, 3));
            }
        }));
        l2.countDown();
        List<String> res = new ArrayList<>(); for (var f : g) res.add(f.get());
        Collections.sort(res);
        confere("uma passou e outra recebeu BL002 " + res, res.equals(List.of("BL002", "OK")));
        confere("saldo da peça 9 = 1 (nunca negativo)", um("select estoque_atual from peca where id_peca=9").equals("1"));
        ex.shutdown();
    }

    // ------------------------------------------------------------------ regras

    /** Constraints barrando dado inválido e consultas com resultado esperado (rodam primeiro, sobre os dados de exemplo intactos). */
    static void integridadeEConsultas() throws Exception {
        System.out.println("\nIntegridade (constraints) e consultas");
        confere("estoque negativo é barrado pelo CHECK (SQLSTATE 23514)",
                estadoSql("UPDATE peca SET estoque_atual = -1 WHERE id_peca = 1").equals("23514"));
        confere("CPF inválido é barrado pelo CHECK (23514)",
                estadoSql("INSERT INTO cliente (cpf, nome, telefone, email) VALUES ('123','Teste','1','t@t.com')").equals("23514"));
        confere("placa duplicada é barrada pela UNIQUE (23505)",
                estadoSql("INSERT INTO veiculo (id_cliente, placa, marca, modelo, ano, km_atual) VALUES (1,'ABC1D23','X','Y',2020,0)").equals("23505"));
        confere("consulta: faturamento do mecânico Tiago em OS concluídas = 2649.00",
                um("select sum(valor_total) from ordem_servico where id_mecanico = 2 and status = 'C'").equals("2649.00"));
        confere("consulta: o cliente Marcos gastou 2860.80 em 5 OS concluídas",
                um("select sum(os.valor_total) || ' / ' || count(*) from ordem_servico os "
                 + "join veiculo v on v.id_veiculo = os.id_veiculo where v.id_cliente = 5 and os.status = 'C'").equals("2860.80 / 5"));
    }

    static void regras() throws Exception {
        try (OficinaRepositorio r = OficinaRepositorio.conectar()) {
            System.out.println("Conexão: " + r.infoConexao().replace("\n", " | "));
            integridadeEConsultas();

            System.out.println("\nAbertura (sp_abrir_os)");
            var a = r.abrirOs("abc-1d23", 3, 45300);
            confere("abre a OS em status A (id " + a.id() + ") e normaliza a placa",
                    a.id() > 17 && um("select status from ordem_servico where id_os=" + a.id()).equals("A"));
            confere("atualiza a quilometragem do veículo", um("select km_atual from veiculo where placa='ABC1D23'").equals("45300"));
            confere("km menor que a atual -> BL001", codigo(() -> r.abrirOs("GHI2J34", 3, 100)).equals("BL001"));
            confere("mecânico inativo -> BL001", codigo(() -> r.abrirOs("GHI2J34", 4, 40000)).equals("BL001"));
            confere("mecânico inexistente -> BL001", codigo(() -> r.abrirOs("GHI2J34", 99, 40000)).equals("BL001"));
            confere("veículo que já tem OS em andamento -> BL001", codigo(() -> r.abrirOs("DEF4567", 3, 118000)).equals("BL001"));
            confere("placa não cadastrada -> BL001", codigo(() -> r.abrirOs("ZZZ0000", 3, 1)).equals("BL001"));

            System.out.println("\nRN-03 / início da execução (sp_iniciar_os)");
            var o19 = r.abrirOs("GHI2J34", 1, 38000);       // mecânico 1 já tem 2 em execução
            confere("mecânico 1 aceita a 3ª OS em execução", codigo(() -> r.iniciarOs(o19.id())).equals("OK"));
            var o20 = r.abrirOs("MNO3P45", 1, 67000);
            confere("4ª OS em execução do mecânico 1 -> BL001", codigo(() -> r.iniciarOs(o20.id())).equals("BL001"));
            confere("iniciar OS que já está em execução -> BL001", codigo(() -> r.iniciarOs(13)).equals("BL001"));
            confere("iniciar OS inexistente -> BL001", codigo(() -> r.iniciarOs(999)).equals("BL001"));

            System.out.println("\nRN-01 / garantia (sp_adicionar_servico)");
            var s1 = r.incluirServico(a.id(), 3);          // pastilhas feitas no ABC1D23 há pouco: garantia vigente
            confere("retorno em garantia cobra 0,00 e avisa", igual(s1.valor(), "0") && !s1.avisos().isEmpty());
            var s2 = r.incluirServico(a.id(), 1);
            confere("serviço sem garantia cobra o preço de tabela (120,00)", igual(s2.valor(), "120.00"));
            confere("serviço repetido na OS -> BL001", codigo(() -> r.incluirServico(a.id(), 1)).equals("BL001"));
            confere("serviço inexistente -> BL001", codigo(() -> r.incluirServico(a.id(), 99)).equals("BL001"));
            confere("OS inexistente -> BL001", codigo(() -> r.incluirServico(999, 1)).equals("BL001"));
            confere("OS concluída não aceita serviço -> BL001", codigo(() -> r.incluirServico(1, 6)).equals("BL001"));

            System.out.println("\nRN-02 / estoque (sp_adicionar_peca + trigger)");
            var p = r.incluirPeca(a.id(), 7, 1);            // amortecedor: saldo 2 -> 1 (mínimo 4)
            confere("baixa o estoque (2 -> 1)", um("select estoque_atual from peca where id_peca=7").equals("1"));
            confere("avisa reposição abaixo do mínimo", !p.avisos().isEmpty());
            confere("o total da OS acompanha: 0,00 + 120,00 + 210,00 = 330,00",
                    um("select valor_total from ordem_servico where id_os=" + a.id()).equals("330.00"));
            confere("pedir mais que o saldo -> BL002", codigo(() -> r.incluirPeca(a.id(), 5, 9)).equals("BL002"));
            confere("saldo não mudou após o erro (rollback)", um("select estoque_atual from peca where id_peca=5").equals("3"));
            confere("quantidade 0 -> BL001", codigo(() -> r.incluirPeca(a.id(), 8, 0)).equals("BL001"));
            confere("peça inexistente -> BL001", codigo(() -> r.incluirPeca(a.id(), 99, 1)).equals("BL001"));
            confere("OS cancelada não aceita peça -> BL001", codigo(() -> r.incluirPeca(17, 8, 1)).equals("BL001"));
            confere("peça repetida na OS -> BL001 e estoque intacto",
                    codigo(() -> r.incluirPeca(a.id(), 7, 1)).equals("BL001") && um("select estoque_atual from peca where id_peca=7").equals("1"));

            System.out.println("\nRN-05 / conclusão (sp_concluir_os)");
            confere("concluir OS que ainda está aberta (A) -> BL001", codigo(() -> r.concluirOs(a.id())).equals("BL001"));
            confere("OS em execução sem serviço não conclui -> BL001", codigo(() -> r.concluirOs(o19.id())).equals("BL001"));
            confere("concluir OS cancelada -> BL001", codigo(() -> r.concluirOs(17)).equals("BL001"));
            r.iniciarOs(a.id());                            // mecânico 3 não tinha nenhuma em execução
            var c1 = r.concluirOs(a.id());
            confere("conclui e devolve o total (330,00); sem desconto para quem tem menos de 5 OS", igual(c1.valor(), "330.00"));
            confere("fixa a garantia (hoje + 90) e a data de conclusão",
                    um("select count(*) from item_servico where id_os=" + a.id() + " and garantia_ate = current_date + 90").equals("2")
                 && um("select data_conclusao = current_date from ordem_servico where id_os=" + a.id()).equals("t"));
            confere("concluir de novo -> BL001", codigo(() -> r.concluirOs(a.id())).equals("BL001"));
            confere("cancelar OS concluída -> BL001", codigo(() -> r.cancelarOs(a.id())).equals("BL001"));

            System.out.println("\nRN-05 / cancelamento (sp_cancelar_os)");
            r.incluirPeca(o19.id(), 8, 4);                  // vela: 40 -> 36
            r.cancelarOs(o19.id());
            confere("cancelar devolve as peças (36 -> 40)", um("select estoque_atual from peca where id_peca=8").equals("40"));
            confere("OS fica cancelada com total 0", um("select status||valor_total from ordem_servico where id_os=" + o19.id()).equals("X0.00"));
            confere("cancelar de novo -> BL001", codigo(() -> r.cancelarOs(o19.id())).equals("BL001"));
            confere("cancelar OS aberta (A) também vale", codigo(() -> r.cancelarOs(o20.id())).equals("OK"));

            System.out.println("\nRN-04 / fidelidade (Marcos tem 5 OS concluídas)");
            var m = r.abrirOs("PQR6789", 3, 150000);
            var sm = r.incluirServico(m.id(), 5);           // revisão completa 380,00
            confere("desconto de 10% na mão de obra: 380,00 -> 342,00", igual(sm.valor(), "342.00"));
            confere("avisa o desconto de fidelidade", !sm.avisos().isEmpty());
            r.iniciarOs(m.id());
            confere("OS concluída com total 342,00", igual(r.concluirOs(m.id()).valor(), "342.00"));

            System.out.println("\nConsulta de exemplo:\n" + r.consultarOsPorPlaca("PQR6789"));
            System.out.println(r.consultarOsPorPlaca("XXX9999"));
        }
    }
}
