package oficina;

import java.math.BigDecimal;
import java.sql.SQLException;
import java.text.NumberFormat;
import java.util.List;
import java.util.Locale;
import javax.swing.*;

/** Oficina Mecânica - interface com caixas de diálogo JOptionPane sobre o banco PostgreSQL. */
public class OficinaApp {

    private static final String TITULO = "Oficina Mecânica";
    private static final NumberFormat MOEDA = NumberFormat.getCurrencyInstance(Locale.forLanguageTag("pt-BR"));

    private static final String[] MENU = {
        "1 - Consultar OS por placa",
        "2 - Abrir OS",
        "3 - Iniciar execução da OS (RN-03)",
        "4 - Incluir serviço na OS (RN-01, RN-04)",
        "5 - Incluir peça na OS (RN-02)",
        "6 - Concluir OS (RN-05)",
        "7 - Cancelar OS (RN-05)",
        "8 - Ver veículos, mecânicos, serviços e peças",
        "0 - Sair"
    };

    /** Janela-pai invisível e "sempre no topo": faz as caixas abrirem à frente do terminal, não atrás dele. */
    private static JDialog dono;

    private static JDialog dono() {
        if (dono == null) {
            dono = new JDialog();
            dono.setAlwaysOnTop(true);
            dono.setLocationRelativeTo(null);
        }
        return dono;
    }

    /** Lançada quando o usuário aperta Cancelar ou fecha uma caixa de texto. */
    private static class Cancelado extends Exception {}

    /** Abre a conexão e o menu. Chamado por Main. */
    public static void iniciar() {
        System.out.println("Conectando ao PostgreSQL...");
        try (OficinaRepositorio repo = OficinaRepositorio.conectar()) {
            System.out.println("Conexão estabelecida. As caixas de diálogo abrem à frente; se não aparecerem, olhe a barra de tarefas.");
            info("Conexão estabelecida com sucesso.\n\n" + repo.infoConexao());
            menu(repo);
        } catch (SQLException e) {
            System.err.println("Falha na conexão: " + e.getMessage());
            JOptionPane.showMessageDialog(dono(),
                    "Não foi possível conectar ao banco.\nO PostgreSQL está no ar? (docker compose up -d --wait)\n\n"
                    + e.getMessage(), TITULO, JOptionPane.ERROR_MESSAGE);
            System.exit(1);
        }
    }

    private static void menu(OficinaRepositorio repo) {
        while (true) {
            Object escolha = JOptionPane.showInputDialog(dono(), "Escolha uma opção:", TITULO,
                    JOptionPane.QUESTION_MESSAGE, null, MENU, MENU[0]);
            if (escolha == null || escolha.toString().startsWith("0")) return;
            try {
                switch (escolha.toString().charAt(0)) {
                    case '1' -> consultar(repo);
                    case '2' -> abrir(repo);
                    case '3' -> iniciarExecucao(repo);
                    case '4' -> incluirServico(repo);
                    case '5' -> incluirPeca(repo);
                    case '6' -> concluir(repo);
                    case '7' -> cancelar(repo);
                    case '8' -> texto("Catálogo", repo.catalogo());
                }
            } catch (Cancelado c) {
                // usuário desistiu: volta ao menu
            } catch (OficinaRepositorio.ErroNegocio e) {
                // erro de negócio vindo do banco: mensagem clara, sem derrubar a aplicação
                String titulo = e.isRegraDeNegocio() ? "Regra de negócio" : "Dado recusado";
                JOptionPane.showMessageDialog(dono(), e.getMessage() + "\n\n(código " + e.getCodigo() + ")",
                        titulo, JOptionPane.WARNING_MESSAGE);
            } catch (SQLException e) {
                JOptionPane.showMessageDialog(dono(), "Erro técnico no banco:\n" + e.getMessage(),
                        TITULO, JOptionPane.ERROR_MESSAGE);
            }
        }
    }

    // ------------------------------------------------------------------ ações

    private static void consultar(OficinaRepositorio repo) throws Cancelado, SQLException, OficinaRepositorio.ErroNegocio {
        texto("OS do veículo", repo.consultarOsPorPlaca(lerTexto("Placa do veículo (ex.: PQR6789):")));
    }

    private static void abrir(OficinaRepositorio repo) throws Cancelado, SQLException, OficinaRepositorio.ErroNegocio {
        String placa = lerTexto("Placa do veículo:");
        int mecanico = lerInt("ID do mecânico (a opção 8 mostra a lista):");
        int km = lerInt("Quilometragem de entrada (não pode ser menor que a atual):");
        var r = repo.abrirOs(placa, mecanico, km);
        info("OS " + r.id() + " aberta (status A).\nPara começar o trabalho, use \"Iniciar execução da OS\"." + avisos(r.avisos()));
    }

    private static void iniciarExecucao(OficinaRepositorio repo) throws Cancelado, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS a iniciar:");
        var r = repo.iniciarOs(os);
        info("OS " + os + " em execução." + avisos(r.avisos()));
    }

    private static void incluirServico(OficinaRepositorio repo) throws Cancelado, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS:");
        int servico = lerInt("ID do serviço:");
        var r = repo.incluirServico(os, servico);
        info("Serviço incluído na OS " + os + ".\nValor cobrado: " + moeda(r.valor()) + avisos(r.avisos()));
    }

    private static void incluirPeca(OficinaRepositorio repo) throws Cancelado, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS:");
        int peca = lerInt("ID da peça:");
        int qtd = lerInt("Quantidade:");
        var r = repo.incluirPeca(os, peca, qtd);
        info("Peça incluída na OS " + os + " e estoque atualizado." + avisos(r.avisos()));
    }

    private static void concluir(OficinaRepositorio repo) throws Cancelado, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS a concluir:");
        var r = repo.concluirOs(os);
        info("OS " + os + " concluída.\nValor total: " + moeda(r.valor()) + avisos(r.avisos()));
    }

    private static void cancelar(OficinaRepositorio repo) throws Cancelado, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS a cancelar:");
        int ok = JOptionPane.showConfirmDialog(dono(), "Cancelar a OS " + os + " e devolver as peças ao estoque?",
                TITULO, JOptionPane.YES_NO_OPTION);
        if (ok != JOptionPane.YES_OPTION) throw new Cancelado();
        repo.cancelarOs(os);
        info("OS " + os + " cancelada. As peças voltaram ao estoque.");
    }

    // ------------------------------------------------------------------ caixas de texto

    private static String lerTexto(String pergunta) throws Cancelado {
        while (true) {
            String s = JOptionPane.showInputDialog(dono(), pergunta, TITULO, JOptionPane.QUESTION_MESSAGE);
            if (s == null) throw new Cancelado();
            if (!s.isBlank()) return s.trim();
            JOptionPane.showMessageDialog(dono(), "Preencha o campo.", TITULO, JOptionPane.WARNING_MESSAGE);
        }
    }

    private static int lerInt(String pergunta) throws Cancelado {
        while (true) {
            String s = lerTexto(pergunta);
            try {
                return Integer.parseInt(s);
            } catch (NumberFormatException e) {
                JOptionPane.showMessageDialog(dono(), "\"" + s + "\" não é um número inteiro.", TITULO,
                        JOptionPane.WARNING_MESSAGE);
            }
        }
    }

    private static void info(String msg) {
        JOptionPane.showMessageDialog(dono(), msg, TITULO, JOptionPane.INFORMATION_MESSAGE);
    }

    private static void texto(String titulo, String conteudo) {
        JTextArea area = new JTextArea(conteudo, 22, 62);
        area.setEditable(false);
        area.setFont(new java.awt.Font(java.awt.Font.MONOSPACED, java.awt.Font.PLAIN, 12));
        JOptionPane.showMessageDialog(dono(), new JScrollPane(area), titulo, JOptionPane.PLAIN_MESSAGE);
    }

    private static String avisos(List<String> avisos) {
        return avisos.isEmpty() ? "" : "\n\nAvisos do banco:\n- " + String.join("\n- ", avisos);
    }

    private static String moeda(BigDecimal v) { return MOEDA.format(v); }
}
