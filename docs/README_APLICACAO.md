# Aplicação Java (JDBC)

Conecta no PostgreSQL do projeto (`docker-compose.yml` da raiz), chama as procedures de
`postgresql/procedures/procedures.sql` e mostra os erros de negócio (`BL001`, `BL002`) em caixas `JOptionPane`.
As regras RN-01 a RN-05 ficam no banco; a aplicação só chama e trata o erro.

## Estrutura

```
app/
├── Dockerfile                      imagem usada pelos serviços app e testes do compose
├── executar.sh / executar.bat      compila e roda a Main no computador
├── lib/postgresql-42.7.2.jar       driver JDBC
└── src/oficina/
    ├── Main.java                   ponto de entrada: abre a aplicação ou roda os testes
    ├── OficinaApp.java             interface com caixas JOptionPane (menu e formulários)
    ├── ConsoleApp.java             o mesmo menu em modo texto (roda no Docker)
    ├── OficinaRepositorio.java     JDBC: conexão, CALL das procedures, transação e tradução de erros
    ├── TesteRegras.java            testes das regras RN-01 a RN-05 e de concorrência
    └── UiSmoke.java                teste da interface com java.awt.Robot (precisa de tela)
```

## Rodar pelo Docker (só precisa do Docker)

```bash
docker compose up -d --wait        # na raiz: banco com esquema, dados, procedures, trigger e índices
docker compose run --rm testes     # verificação automatizada (regras, constraints, consultas)
docker compose run --rm app        # menu em modo texto (ConsoleApp), no terminal
```
Os serviços `app` e `testes` compilam o código com o `Dockerfile` desta pasta e falam com o banco pelo nome `db`.
Os testes gravam dados: recrie o banco (`docker compose down -v && docker compose up -d --wait`) antes de cada execução.
`docker compose run --rm testes teste-concorrencia` roda as 5 verificações de concorrência (também em banco recém-criado).

## Rodar no computador, com a interface de caixas de diálogo (JDK 17 ou superior; o driver já está em `lib/`)

Da raiz do projeto, `iniciar.bat` (Windows) ou `./iniciar.sh` sobem o banco e abrem a aplicação. À mão:

```bash
docker compose up -d --wait         # na raiz: banco com esquema, dados, procedures e trigger
cd app
./executar.sh                       # abre a aplicação (Windows: executar.bat)
./executar.sh teste                 # 40 verificações das regras
./executar.sh teste-concorrencia    # 5 verificações (RN-03 e RN-02 simultâneas)
```

Conexão padrão: `localhost:5432`, banco `oficina`, usuário `oficina`, senha `oficina_pwd`.
Variáveis opcionais: `DB_HOST`, `PG_PORT` (a mesma do compose), `DB_NAME`, `DB_USER`, `DB_PASSWORD`.

Os testes gravam dados: recarregue o banco do zero (`docker compose down -v && docker compose up -d --wait`)
antes de cada execução.

## Fluxo da OS no menu

`2 Abrir OS` (status A) → `4 Incluir serviço` e `5 Incluir peça` → `3 Iniciar execução` (E) → `6 Concluir OS` (C).
`7 Cancelar OS` vale em A ou E. A opção `8` lista placas, mecânicos, serviços e peças com os códigos para digitar.

| Opção | Chamada no banco | Regra |
|---|---|---|
| 2 Abrir OS | `CALL sp_abrir_os` | km de entrada não pode ser menor que a atual; veículo sem OS em andamento |
| 3 Iniciar execução | `CALL sp_iniciar_os` | RN-03: no máximo 3 OS em execução por mecânico |
| 4 Incluir serviço | `CALL sp_adicionar_servico` | RN-01: retorno em garantia cobra R$ 0,00; RN-04: 10% para cliente com 5+ OS concluídas |
| 5 Incluir peça | `CALL sp_adicionar_peca` (+ trigger) | RN-02: saldo nunca negativo; alerta abaixo do mínimo |
| 6 Concluir OS | `CALL sp_concluir_os` | RN-05: exige 1 serviço; fixa a garantia |
| 7 Cancelar OS | `CALL sp_cancelar_os` | RN-05: devolve as peças ao estoque |
| 1 e 8 | `SELECT` com bind (`?`) | consultas |

## Erros de negócio

O banco devolve `RAISE EXCEPTION` com SQLSTATE `BL001` (regra violada) ou `BL002` (estoque insuficiente).
A aplicação faz `rollback`, mostra a mensagem num `JOptionPane` e volta ao menu. Violações de constraint
(classe `23`) aparecem como "Dado recusado".

## Se algo não funcionar no Windows

- **Janela preta sem caixa de diálogo:** as caixas abrem à frente, mas confira a barra de tarefas. O terminal imprime
  "Conectando ao PostgreSQL..." e depois "Conexão estabelecida". Se parar em "Conectando", o banco não está
  respondendo (`docker compose up -d --wait` e `docker compose ps`).
- **"javac não foi encontrado":** instale o JDK 17 ou superior (o JRE sozinho não compila) e abra um novo terminal.
- **"Connection refused":** o PostgreSQL não está no ar na porta 5432 (ou defina `PG_PORT`).
- Para ver as mensagens, abra o `cmd` na pasta e digite `executar.bat` em vez de dar duplo clique.
