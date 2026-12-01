package oficina;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.sql.SQLException;
import java.text.NumberFormat;
import java.util.List;
import java.util.Locale;
import java.util.Scanner;

/**
 * Oficina Mecânica - mesmo menu da interface com caixas de diálogo, em modo texto (terminal).
 * É a versão que roda dentro do Docker: docker compose run --rm app
 * Toda a regra de negócio continua no banco; aqui só se lê a entrada, chama OficinaRepositorio e mostra o resultado.
 */
public class ConsoleApp {

    private static final NumberFormat MOEDA = NumberFormat.getCurrencyInstance(Locale.forLanguageTag("pt-BR"));
    private static Scanner entrada;

    /** A entrada terminou (Ctrl+D ou pipe vazio): sai do menu sem erro. */
    private static class FimDaEntrada extends Exception {}

    public static void iniciar() {
        entrada = new Scanner(System.in, StandardCharsets.UTF_8);
        System.out.println("Conectando ao PostgreSQL...");
        try (OficinaRepositorio repo = OficinaRepositorio.conectar()) {
            System.out.println("Conexão estabelecida com sucesso.\n" + repo.infoConexao());
            menu(repo);
        } catch (SQLException e) {
            System.err.println("Falha na conexão: " + e.getMessage());
            System.err.println("O PostgreSQL está no ar? (docker compose up -d --wait)");
            System.exit(1);
        }
    }

    private static void menu(OficinaRepositorio repo) {
        while (true) {
            System.out.println("\n=== Oficina Mecânica ===");
            System.out.println("1 - Consultar OS por placa");
            System.out.println("2 - Abrir OS");
            System.out.println("3 - Iniciar execução da OS (RN-03)");
            System.out.println("4 - Incluir serviço na OS (RN-01, RN-04)");
            System.out.println("5 - Incluir peça na OS (RN-02)");
            System.out.println("6 - Concluir OS (RN-05)");
            System.out.println("7 - Cancelar OS (RN-05)");
            System.out.println("8 - Ver veículos, mecânicos, serviços e peças");
            System.out.println("0 - Sair");
            try {
                String opcao = ler("Opção:");
                if (opcao.equals("0")) return;
                switch (opcao) {
                    case "1" -> System.out.println("\n" + repo.consultarOsPorPlaca(ler("Placa do veículo (ex.: PQR6789):")));
                    case "2" -> abrir(repo);
                    case "3" -> iniciarExecucao(repo);
                    case "4" -> incluirServico(repo);
                    case "5" -> incluirPeca(repo);
                    case "6" -> concluir(repo);
                    case "7" -> cancelar(repo);
                    case "8" -> System.out.println("\n" + repo.catalogo());
                    default -> System.out.println("Opção inválida.");
                }
            } catch (FimDaEntrada e) {
                return;
            } catch (OficinaRepositorio.ErroNegocio e) {
                // erro de negócio vindo do banco: mensagem clara, sem derrubar a aplicação
                String titulo = e.isRegraDeNegocio() ? "Regra de negócio" : "Dado recusado";
                System.out.println("\n[" + titulo + "] " + e.getMessage() + " (código " + e.getCodigo() + ")");
            } catch (SQLException e) {
                System.out.println("\n[Erro técnico no banco] " + e.getMessage());
            }
        }
    }

    // ------------------------------------------------------------------ ações

    private static void abrir(OficinaRepositorio repo) throws FimDaEntrada, SQLException, OficinaRepositorio.ErroNegocio {
        String placa = ler("Placa do veículo:");
        int mecanico = lerInt("ID do mecânico (a opção 8 mostra a lista):");
        int km = lerInt("Quilometragem de entrada (não pode ser menor que a atual):");
        var r = repo.abrirOs(placa, mecanico, km);
        System.out.println("\nOS " + r.id() + " aberta (status A). Para começar o trabalho, use \"Iniciar execução da OS\"." + avisos(r.avisos()));
    }

    private static void iniciarExecucao(OficinaRepositorio repo) throws FimDaEntrada, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS a iniciar:");
        var r = repo.iniciarOs(os);
        System.out.println("\nOS " + os + " em execução." + avisos(r.avisos()));
    }

    private static void incluirServico(OficinaRepositorio repo) throws FimDaEntrada, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS:");
        int servico = lerInt("ID do serviço:");
        var r = repo.incluirServico(os, servico);
        System.out.println("\nServiço incluído na OS " + os + ". Valor cobrado: " + moeda(r.valor()) + avisos(r.avisos()));
    }

    private static void incluirPeca(OficinaRepositorio repo) throws FimDaEntrada, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS:");
        int peca = lerInt("ID da peça:");
        int qtd = lerInt("Quantidade:");
        var r = repo.incluirPeca(os, peca, qtd);
        System.out.println("\nPeça incluída na OS " + os + " e estoque atualizado." + avisos(r.avisos()));
    }

    private static void concluir(OficinaRepositorio repo) throws FimDaEntrada, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS a concluir:");
        var r = repo.concluirOs(os);
        System.out.println("\nOS " + os + " concluída. Valor total: " + moeda(r.valor()) + avisos(r.avisos()));
    }

    private static void cancelar(OficinaRepositorio repo) throws FimDaEntrada, SQLException, OficinaRepositorio.ErroNegocio {
        int os = lerInt("Número da OS a cancelar:");
        String ok = ler("Cancelar a OS " + os + " e devolver as peças ao estoque? (s/n)");
        if (!ok.equalsIgnoreCase("s")) { System.out.println("Cancelamento desfeito."); return; }
        repo.cancelarOs(os);
        System.out.println("\nOS " + os + " cancelada. As peças voltaram ao estoque.");
    }

    // ------------------------------------------------------------------ entrada

    private static String ler(String pergunta) throws FimDaEntrada {
        while (true) {
            System.out.print(pergunta + " ");
            System.out.flush();
            if (!entrada.hasNextLine()) throw new FimDaEntrada();
            String s = entrada.nextLine().trim();
            if (!s.isEmpty()) return s;
            System.out.println("Preencha o campo.");
        }
    }

    private static int lerInt(String pergunta) throws FimDaEntrada {
        while (true) {
            String s = ler(pergunta);
            try {
                return Integer.parseInt(s);
            } catch (NumberFormatException e) {
                System.out.println("\"" + s + "\" não é um número inteiro.");
            }
        }
    }

    private static String avisos(List<String> avisos) {
        return avisos.isEmpty() ? "" : "\nAvisos do banco:\n- " + String.join("\n- ", avisos);
    }

    private static String moeda(BigDecimal v) { return v == null ? "-" : MOEDA.format(v); }
}
