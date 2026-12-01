package oficina;

/**
 * Ponto de entrada único da aplicação Java da Oficina Mecânica.
 *
 *   (sem argumentos)       abre a aplicação com as caixas JOptionPane (precisa de tela)
 *   console                abre o mesmo menu em modo texto (é o que roda no Docker: docker compose run --rm app)
 *   teste                  roda os testes das regras RN-01 a RN-05 no console
 *   teste-concorrencia     roda os testes de concorrência (RN-03 e RN-02)
 *
 * Os testes gravam dados: recarregue o banco do zero antes de cada execução.
 */
public class Main {
    public static void main(String[] args) throws Exception {
        String modo = args.length == 0 ? "app" : args[0];
        switch (modo) {
            case "app" -> OficinaApp.iniciar();
            case "console" -> ConsoleApp.iniciar();
            case "teste" -> System.exit(TesteRegras.executar("regras") ? 0 : 1);
            case "teste-concorrencia" -> System.exit(TesteRegras.executar("concorrencia") ? 0 : 1);
            default -> {
                System.err.println("Uso: Main [console | teste | teste-concorrencia]   (sem argumentos abre a aplicação)");
                System.exit(2);
            }
        }
    }
}
