# Oficina Mecânica — Projeto Integrador A3 (Banco de Dados)

## Domínio

Sistema de gestão de uma oficina mecânica: clientes, veículos, mecânicos, catálogo de serviços e peças, e **ordens de serviço (OS)** com estoque de peças, garantia e regras de negócio dentro do banco.
SGBD: **PostgreSQL 17** (PL/pgSQL). Aplicação: **Java** (JDBC, pasta `app/`). Uso interno: quem opera é a equipe da oficina; o cliente é um cadastro, sem login.
O problema: controlar o que cada veículo recebeu de serviço e peça, sem deixar o estoque ficar negativo, respeitar a garantia de 90 dias e não sobrecarregar os mecânicos. As 5 regras com número (RN-01 a RN-05) estão na seção do DER.

## Como rodar (só precisa do Docker)

```bash
docker compose up -d --wait        # sobe o PostgreSQL já com esquema, dados, procedures e índices
docker compose run --rm testes     # verificação automatizada (Java), contra o banco do compose
docker compose run --rm app        # aplicação Java em modo texto (menu no terminal)
docker compose down -v             # apaga tudo; a próxima subida recarrega os scripts
```

Os testes gravam dados no banco. Para rodá-los de novo, recrie o banco: `docker compose down -v && docker compose up -d --wait`.
A interface com caixas de diálogo (`JOptionPane`) precisa de tela e roda fora do Docker: `iniciar.bat` (Windows) ou `./iniciar.sh` (Mac/Linux), com JDK 17 ou superior.

Na primeira subida o banco executa, em ordem: `postgresql/01_ddl.sql`, `postgresql/02_inserts.sql`, `postgresql/procedures/procedures.sql` e `postgresql/04_indices.sql`.

| Item | Valor |
|---|---|
| Banco / usuário / senha | `oficina` / `oficina` / `oficina_pwd` (senha de laboratório) |
| Porta do PostgreSQL | `5432` (outra porta: `PG_PORT=5433 docker compose up -d --wait`) |
| Consultar pelo terminal | `docker compose exec db psql -U oficina -d oficina` |
| pgAdmin (opcional, não é necessário para avaliar) | http://localhost:5050 (servidor `oficina` já cadastrado; senha do banco: `oficina_pwd`) |

Rodar um arquivo `.sql` no PowerShell (o `<` não funciona lá):

```powershell
docker compose cp postgresql/03_consultas.sql db:/tmp/q.sql
docker compose exec db psql -U oficina -d oficina -f /tmp/q.sql
```
No Mac, Linux ou Git Bash: `docker compose exec -T db psql -U oficina -d oficina < postgresql/03_consultas.sql`.

## Estrutura

```
.
├── docker-compose.yml          # banco, aplicação Java e testes (+ pgAdmin opcional)
├── README.md
├── AGENTS.md                   # memória do projeto para o agente de IA
├── opencode.json               # política de permissões do agente (push negado, comandos com ask)
├── iniciar.bat / iniciar.sh    # sobe o banco e abre a interface gráfica Java
├── app/                        # aplicação Java (JDBC), ver docs/README_APLICACAO.md
│   ├── Dockerfile
│   ├── lib/postgresql-42.7.2.jar
│   └── src/oficina/            # Main, OficinaRepositorio, ConsoleApp, OficinaApp, TesteRegras
├── der/
│   ├── oficina.puml            # DER em PlantUML (fonte)
│   ├── oficina.mmd             # DER em Mermaid
│   └── oficina.png             # imagem do DER
├── postgresql/
│   ├── 01_ddl.sql              # tabelas, constraints nomeadas, ON DELETE
│   ├── 02_inserts.sql          # dados de exemplo
│   ├── 03_consultas.sql        # 10 consultas
│   ├── 04_indices.sql          # 3 índices nas FKs
│   ├── performance/
│   │   ├── medir_indices.sql   # EXPLAIN ANALYZE antes/depois, com volume
│   │   └── explain_antes_depois.txt  # planos e tempos (texto colado das execuções)
│   ├── verifica_ddl.sql        # conferência das constraints
│   └── procedures/
│       ├── procedures.sql      # trigger + procedures
│       └── testes_procedures.sql
├── pgadmin/servers.json        # servidor pré-cadastrado no pgAdmin (opcional)
└── docs/prints/                # capturas de tela
```


## Modelo (DER)

![DER da Oficina Mecânica](der/oficina.png)

Fonte do diagrama: `der/oficina.puml` (PlantUML). A mesma modelagem em Mermaid está em `der/oficina.mmd` e abaixo.

```mermaid
erDiagram
    CLIENTE ||--o{ VEICULO : "possui (1,1)-(0,N)"
    VEICULO ||--o{ ORDEM_SERVICO : "recebe (1,1)-(0,N)"
    MECANICO ||--o{ ORDEM_SERVICO : "responsavel por (1,1)-(0,N)"
    ORDEM_SERVICO ||--o{ ITEM_SERVICO : "executa (1,1)-(0,N)"
    SERVICO ||--o{ ITEM_SERVICO : "e executado em (1,1)-(0,N)"
    ORDEM_SERVICO ||--o{ ITEM_PECA : "consome (1,1)-(0,N)"
    PECA ||--o{ ITEM_PECA : "e usada em (1,1)-(0,N)"

    CLIENTE {
        int id_cliente PK
        varchar cpf UK
        varchar nome
        varchar telefone
        varchar email UK
    }
    VEICULO {
        int id_veiculo PK
        int id_cliente FK
        varchar placa UK
        varchar marca
        varchar modelo
        smallint ano
        int km_atual
    }
    MECANICO {
        int id_mecanico PK
        varchar cpf UK
        varchar nome
        varchar especialidade
        boolean ativo
    }
    SERVICO {
        int id_servico PK
        varchar nome UK
        numeric valor_mao_obra
        int garantia_dias
    }
    PECA {
        int id_peca PK
        varchar codigo UK
        varchar descricao
        numeric preco_venda
        int estoque_atual
        int estoque_minimo
    }
    ORDEM_SERVICO {
        int id_os PK
        int id_veiculo FK
        int id_mecanico FK
        date data_abertura
        date data_conclusao
        int km_entrada
        char status "A, E, C ou X"
        numeric valor_total
    }
    ITEM_SERVICO {
        int id_item_servico PK
        int id_os FK, UK
        int id_servico FK, UK
        numeric valor_cobrado
        date garantia_ate
    }
    ITEM_PECA {
        int id_item_peca PK
        int id_os FK, UK
        int id_peca FK, UK
        int quantidade
        numeric preco_unitario
    }
```

### Cardinalidades (mín., máx.)

| Relacionamento | Cardinalidade | Observação |
|---|---|---|
| Cliente — possui — Veículo | (1,1) — (0,N) | Todo veículo tem dono; cliente pode estar sem veículo cadastrado |
| Veículo — recebe — Ordem_servico | (1,1) — (0,N) | Veículo novo ainda não tem OS |
| Mecânico — responsável por — Ordem_servico | (1,1) — (0,N) | Toda OS tem um mecânico responsável |
| Ordem_servico — executa — Item_servico | (1,1) — (0,N) | OS recém-aberta pode ainda não ter serviço (a conclusão exige pelo menos 1) |
| Servico — é executado em — Item_servico | (1,1) — (0,N) | |
| Ordem_servico — consome — Item_peca | (1,1) — (0,N) | Há serviços sem troca de peça |
| Peca — é usada em — Item_peca | (1,1) — (0,N) | |

### Regras de negócio (com número)

| ID | Regra | Onde será aplicada |
|---|---|---|
| RN-01 | **Garantia de 90 dias:** serviço refeito no mesmo veículo em até 90 dias após a conclusão é cobrado a R$ 0,00 | procedure de inclusão de serviço |
| RN-02 | **Estoque de peças:** a peça só é usada se houver saldo; o saldo nunca fica negativo; abaixo do `estoque_minimo` entra no alerta de reposição | trigger em `item_peca` + `ck_peca_estoque` |
| RN-03 | **Limite por mecânico:** no máximo 3 OS em execução ao mesmo tempo | procedure de abertura/atribuição |
| RN-04 | **Fidelidade:** cliente com 5 ou mais OS concluídas ganha 10% de desconto na mão de obra | procedure de conclusão |
| RN-05 | **Conclusão:** OS só conclui com pelo menos 1 serviço; cancelada devolve as peças ao estoque | procedure de conclusão/cancelamento |

Entidade com estado: `ORDEM_SERVICO.status` (A = aberta, E = em execução, C = concluída, X = cancelada).
Operação que altera várias tabelas: concluir ou cancelar a OS mexe em `ordem_servico`, `item_peca`/`peca` e `item_servico`.

### Decisões de modelagem

| Decisão | Justificativa |
|---|---|
| `ORDEM_SERVICO` como entidade central de estado | Concentra o ciclo de vida do atendimento (A, E, C, X) e é onde ficam as regras RN-03 a RN-05 |
| `ITEM_SERVICO` e `ITEM_PECA` como entidades associativas | Resolvem dois N:M (OS × Serviço e OS × Peça) e carregam atributos próprios (`valor_cobrado`, `garantia_ate`, `quantidade`, `preco_unitario`) |
| `preco_unitario` e `valor_cobrado` copiados para o item | Preserva o preço praticado na data, mesmo que o catálogo mude depois |
| `garantia_dias` em `SERVICO` e `garantia_ate` em `ITEM_SERVICO` | O prazo é regra do serviço; a data final é fato de cada execução e permite consultar a garantia vigente |
| `VEICULO` separado de `CLIENTE` | Um cliente tem vários veículos, e a garantia (RN-01) pertence ao veículo, não à pessoa |
| PK artificial por identidade + UK no dado natural | Chaves estáveis e curtas nas FKs; CPF, placa e código continuam únicos via `uk_*` |
| UK composta (`id_os`, `id_servico`) e (`id_os`, `id_peca`) | Impede o mesmo serviço ou peça duas vezes na mesma OS; mais de uma unidade usa `quantidade` |
| `valor_total` em `ORDEM_SERVICO` | Atributo derivado mantido pela procedure de conclusão, evita recalcular em toda listagem; a consulta de conferência soma os itens |
| `MECANICO.ativo` em vez de apagar | Preserva o histórico das OS (FK com `ON DELETE RESTRICT`) |

## DDL (PostgreSQL 17)

Script: `postgresql/01_ddl.sql`. Cria as 8 tabelas do DER do zero, sem nenhum passo manual. O `docker-compose.yml` o executa na primeira subida do banco.

### Como rodar e verificar

```bash
docker compose up -d --wait        # sobe o PostgreSQL 17 já com o esquema
docker compose exec -T db psql -U oficina -d oficina < postgresql/verifica_ddl.sql
docker compose down -v             # apaga os dados; a próxima subida recarrega os scripts
```

Conexão para um cliente SQL (DBeaver, psql): `localhost:5432`, banco `oficina`, usuário `oficina`, senha `oficina_pwd`.


O `verifica_ddl.sql` faz três checagens: lista todas as constraints com a definição, mostra as que fogem da convenção de nomes e mostra as FKs sem `ON DELETE` explícito. As duas últimas devem retornar 0 linhas.

Resultado da execução no pgAdmin (banco `oficina`):

1. Lista das constraints: **42 linhas** (8 PK, 8 UK, 7 FK, 19 CK).

   ![verifica_ddl, consulta 1: 42 constraints](docs/prints/verifica_ddl_print1.png)

2. Constraints fora da convenção de nomes: **0 linhas**.

   ![verifica_ddl, consulta 2: 0 linhas](docs/prints/verifica_ddl_print2.png)

3. FKs sem `ON DELETE` explícito: **0 linhas**.

   ![verifica_ddl, consulta 3: 0 linhas](docs/prints/verifica_ddl_print3.png)

### Convenção de nomes

Todas as 42 constraints têm nome explícito:

| Prefixo | Tipo | Quantidade |
|---|---|---|
| `pk_` | PRIMARY KEY | 8 |
| `uk_` | UNIQUE | 8 |
| `fk_` | FOREIGN KEY | 7 |
| `ck_` | CHECK | 19 |

### ON DELETE de cada FK

| FK | ON DELETE | Por quê |
|---|---|---|
| `veiculo.id_cliente` → cliente | RESTRICT | Não se apaga cliente que tem veículo cadastrado |
| `ordem_servico.id_veiculo` → veiculo | RESTRICT | Preserva o histórico de atendimentos e a garantia (RN-01) |
| `ordem_servico.id_mecanico` → mecanico | RESTRICT | Preserva o histórico; o mecânico é desativado (`ativo = FALSE`), não apagado |
| `item_servico.id_os` → ordem_servico | CASCADE | O item não existe sem a OS (parte da OS) |
| `item_servico.id_servico` → servico | RESTRICT | Serviço já executado não pode sair do catálogo |
| `item_peca.id_os` → ordem_servico | CASCADE | O item não existe sem a OS (parte da OS) |
| `item_peca.id_peca` → peca | RESTRICT | Peça já usada não pode sair do catálogo |

A regra geral é bloquear a exclusão de quem tem histórico (RESTRICT) e propagar só para os itens que fazem parte de uma OS (CASCADE). Na operação normal a OS não é apagada, e sim cancelada (status `X`).

### Tipos de dados

| Uso | Tipo | Justificativa |
|---|---|---|
| Chaves primárias | `INTEGER GENERATED BY DEFAULT AS IDENTITY` | Chave artificial curta e estável nas FKs; o dado natural (CPF, placa, código) fica protegido por `UNIQUE` |
| Dinheiro | `NUMERIC(10,2)` | Exato; `FLOAT` acumularia erro de arredondamento |
| Datas | `DATE` | Todas as regras são em dias (garantia, conclusão) |
| Status da OS | `CHAR(1)` com `CHECK` | Domínio fechado de 4 valores: A, E, C, X |
| Ativo do mecânico | `BOOLEAN` | Estado binário |
| CPF | `VARCHAR(11)` | Só dígitos, validado por regex |
| Placa | `VARCHAR(7)` | Sem hífen; aceita o padrão antigo e o Mercosul |

### CHECKs de domínio

| Constraint | Regra garantida |
|---|---|
| `ck_cliente_cpf`, `ck_mecanico_cpf` | CPF com exatamente 11 dígitos |
| `ck_cliente_email` | E-mail com formato mínimo `x@y` |
| `ck_veiculo_placa` | Placa `ABC1234` ou `ABC1D23` |
| `ck_veiculo_ano`, `ck_veiculo_km` | Ano entre 1900 e 2100; km não negativo |
| `ck_servico_valor`, `ck_servico_garantia` | Valor e garantia não negativos (padrão 90 dias, RN-01) |
| `ck_peca_preco`, `ck_peca_minimo` | Preço e estoque mínimo não negativos |
| `ck_peca_estoque` | **RN-02:** o saldo nunca fica negativo |
| `ck_os_status` | Status somente A, E, C ou X |
| `ck_os_km`, `ck_os_valor` | km de entrada e valor total não negativos |
| `ck_os_datas` | Conclusão não pode ser anterior à abertura |
| `ck_os_conclusao` | Só a OS concluída (`C`) tem data de conclusão |
| `ck_item_servico_valor` | Valor cobrado não negativo (0,00 vale para retorno em garantia) |
| `ck_item_peca_qtd`, `ck_item_peca_preco` | Quantidade maior que zero; preço não negativo |

### UNIQUE

`cpf` e `email` em cliente, `cpf` em mecânico, `placa` em veículo, `nome` em serviço e `codigo` em peça, mais as UKs compostas `(id_os, id_servico)` e `(id_os, id_peca)`, que impedem o mesmo serviço ou peça duas vezes na mesma OS. Para usar mais de uma unidade de uma peça, aumenta-se a `quantidade`.

### Decisões

| Decisão | Justificativa |
|---|---|
| Índices das FKs fora do DDL | Ficam em `04_indices.sql`, para medir o `EXPLAIN` antes e depois (critério 5). As UKs compostas já indexam `id_os` nas duas tabelas de item |
| `DROP TABLE IF EXISTS` no topo | Permite rodar o script de novo em desenvolvimento; no Docker o banco já sobe vazio |
| Regras de negócio com lógica de procedimento ficam em outro arquivo | O DDL só guarda o que é restrição de dado. RN-01, RN-03, RN-04 e RN-05 entram nas procedures e no trigger (`procedures/procedures.sql`, carregado depois do seed), e o `ck_peca_estoque` é a defesa final da RN-02 |
| Sem `COMMIT` explícito | O script roda dentro da inicialização do contêiner; nas procedures, quem chama decide a transação |

## Dados de exemplo e consultas

Scripts: `postgresql/02_inserts.sql` (dados) e `postgresql/03_consultas.sql` (10 consultas).

```bash
docker compose up -d --wait                                                   # DDL + dados
docker compose exec -T db psql -U oficina -d oficina < postgresql/03_consultas.sql
```

### Dados de exemplo

| Tabela | Linhas | Observação |
|---|---|---|
| cliente | 8 | Um deles (Marcos) tem 5 OS concluídas, o limite da RN-04 |
| veiculo | 10 | |
| mecanico | 4 | Um inativo (Paulo Henrique), com OS antiga no histórico |
| servico | 8 | Garantia de 90 dias (padrão da RN-01) |
| peca | 12 | Duas abaixo do estoque mínimo (RN-02) |
| ordem_servico | 17 | 12 concluídas, 3 em execução, 1 aberta e 1 cancelada |
| item_servico | 21 | A OS 7 é um retorno em garantia (valor 0,00) |
| item_peca | 22 | |

As datas são relativas a `CURRENT_DATE`, então os resultados abaixo não mudam com o dia da execução (só `dias_restantes` da Q03 e as próprias datas exibidas).
O seed carrega antes das procedures e do trigger: o saldo de `peca.estoque_atual` já é o saldo depois das OS, e o trigger de estoque não dispara sobre a carga.

### As 10 consultas

| # | Tipo | Regra | O que responde |
|---|---|---|---|
| Q01 | JOIN (4 tabelas) | — | OS concluídas com cliente, veículo e mecânico |
| Q02 | LEFT JOIN + agregação | RN-02 | Peças abaixo do estoque mínimo e quanto está em OS em execução |
| Q03 | JOIN (5 tabelas) | RN-01 | Garantias vigentes hoje e dias restantes |
| Q04 | Agregação | — | OS concluídas, faturamento e ticket médio por mecânico |
| Q05 | Agregação com HAVING | RN-01 | Serviços mais executados, receita e retornos em garantia |
| Q06 | Window: `RANK()` | — | Ranking de clientes por valor gasto |
| Q07 | Window: `SUM() OVER` acumulado | — | Faturamento acumulado de cada mecânico |
| Q08 | Window: `LAG()` | — | Dias e km desde a visita anterior de cada veículo |
| Q09 | Agregação com CTE | RN-04 | Clientes elegíveis ao desconto de 10% |
| Q10 | Agregação com LEFT JOIN | RN-03 | OS em execução e vagas restantes por mecânico |

A rubrica pede no mínimo 2 de cada tipo: há 3 consultas com JOIN (Q01 a Q03), 3 com window function (Q06 a Q08) e 5 com agregação (Q02, Q04, Q05, Q09 e Q10).

### Resultados esperados

**Q02** — peças abaixo do mínimo

| codigo | estoque_atual | estoque_minimo | faltam_para_o_minimo | qtd_em_os_em_execucao |
|---|---|---|---|---|
| AM-DIA01 | 2 | 4 | 2 | 2 |
| CD-KIT01 | 3 | 4 | 1 | 1 |

**Q04** — por mecânico

| nome | ativo | total_os | concluidas | faturamento | ticket_medio |
|---|---|---|---|---|---|
| Tiago Fernandes | t | 6 | 4 | 2649.00 | 662.25 |
| Roberto Silva | t | 7 | 5 | 1732.80 | 346.56 |
| Sérgio Lima | t | 3 | 2 | 990.90 | 495.45 |
| Paulo Henrique | f | 1 | 1 | 701.90 | 701.90 |

**Q05** — serviços com pelo menos 2 execuções

| servico | vezes | receita_mao_obra | retornos_em_garantia |
|---|---|---|---|
| Troca de pastilhas de freio | 4 | 540.00 | 1 |
| Alinhamento e balanceamento | 3 | 450.00 | 0 |
| Diagnóstico eletrônico | 3 | 420.00 | 0 |
| Troca de óleo e filtro | 3 | 360.00 | 0 |
| Troca de correia dentada | 2 | 900.00 | 0 |
| Revisão completa | 2 | 760.00 | 0 |
| Troca de amortecedores | 2 | 640.00 | 0 |

**Q06** — ranking de clientes

| nome | os_concluidas | total_gasto | posicao |
|---|---|---|---|
| Marcos Vinícius Teixeira | 5 | 2860.80 | 1 |
| Fernanda Lopes | 1 | 890.00 | 2 |
| Carlos Eduardo Menezes | 3 | 715.00 | 3 |
| Ricardo Almeida | 1 | 701.90 | 4 |
| Anderson Rocha | 1 | 465.00 | 5 |
| Juliana Prado | 1 | 441.90 | 6 |

**Q09** — fidelidade (RN-04)

| nome | qtd_concluidas | desconto_mao_obra | faltam_para_o_desconto |
|---|---|---|---|
| Marcos Vinícius Teixeira | 5 | 10% | 0 |
| Carlos Eduardo Menezes | 3 | 0% | 2 |
| Anderson Rocha, Fernanda Lopes, Juliana Prado, Ricardo Almeida | 1 | 0% | 4 |

**Q10** — carga dos mecânicos ativos (RN-03)

| nome | os_em_execucao | vagas_restantes |
|---|---|---|
| Roberto Silva | 2 | 1 |
| Tiago Fernandes | 1 | 2 |
| Sérgio Lima | 0 | 3 |

**Conferências rápidas das demais**
- **Q01:** 12 linhas, a mais recente é a OS 12 (R$ 140,00) e a OS 7 aparece com R$ 0,00 (retorno em garantia).
- **Q03:** lista os serviços concluídos há menos de 90 dias; a OS 7 (R$ 0,00) aparece porque a garantia dela também conta.
- **Q07:** o acumulado final de cada mecânico bate com o faturamento da Q04 (Tiago 2649.00, Roberto 1732.80, Sérgio 990.90 e Paulo 701.90).
- **Q08:** os `dias_desde_anterior` são 60 (Argo), 12 (Gol), 149 (Ka), 25, 50 (Civic) e 40 (HB20), todos com `km_desde_anterior` positivo.

### Como foi conferido

A lógica das consultas foi testada com os mesmos dados em outro motor (SQLite), e os valores acima vêm dessa execução. A execução no PostgreSQL deve repetir esses resultados; se algum for diferente, a diferença merece investigação, e não ajuste da tabela.

Resultados no pgAdmin, conferidos com a tabela de resultados esperados:

**Q01** — 12 linhas; a OS 12 vem primeiro e a OS 7 aparece com R$ 0,00 (retorno em garantia)

![Q01](docs/prints/consultas/consultaQ01.png)

**Q02** — 2 peças abaixo do mínimo: AM-DIA01 e CD-KIT01

![Q02](docs/prints/consultas/consultaQ02.png)

**Q03** — 11 garantias vigentes (os `dias_restantes` mudam com o dia da execução)

![Q03](docs/prints/consultas/consultaQ03.png)

**Q04** — 4 mecânicos; Tiago 2649.00, Roberto 1732.80, Sérgio 990.90 e Paulo 701.90

![Q04](docs/prints/consultas/consultaQ04.png)

**Q05** — 7 serviços com 2 ou mais execuções; 1 retorno em garantia nas pastilhas de freio

![Q05](docs/prints/consultas/consultaQ05.png)

**Q06** — 6 clientes; Marcos Vinícius Teixeira em 1º, com 2860.80

![Q06](docs/prints/consultas/consultaQ06.png)

**Q07** — 12 linhas; o acumulado final de cada mecânico bate com a Q04

![Q07](docs/prints/consultas/consultaQ07.png)

**Q08** — 16 linhas; `dias_desde_anterior` de 60, 12, 149, 25, 50 e 40

![Q08](docs/prints/consultas/consultaQ08.png)

**Q09** — Marcos é o único com 5 OS concluídas e 10% de desconto

![Q09](docs/prints/consultas/consultaQ09.png)

**Q10** — Roberto com 2 OS em execução (1 vaga), Tiago com 1 e Sérgio com 0

![Q10](docs/prints/consultas/consultaQ10.png)

## Procedures e trigger (PL/pgSQL)

Scripts: `postgresql/procedures/procedures.sql` (objetos) e `postgresql/procedures/testes_procedures.sql` (testes).
O compose carrega o `procedures.sql` na subida, depois do seed, para que o trigger de estoque não dispare sobre os dados de exemplo.

### Objetos

| Objeto | Tipo | Regra | O que faz |
|---|---|---|---|
| `trg_item_peca_estoque` / `fn_item_peca_estoque` | **Trigger** (AFTER INSERT, UPDATE, DELETE em `item_peca`) | RN-02 | Baixa ou repõe o estoque; bloqueia com `BL002` se faltar saldo; só aceita mudança em OS aberta ou em execução; avisa quando o saldo fica abaixo do mínimo |
| `sp_abrir_os` | Procedure | — | Abre a OS (status A); valida veículo, mecânico ativo, quilometragem e se o veículo já tem OS em andamento |
| `sp_adicionar_servico` | Procedure | RN-01, RN-04 | Lança o serviço; cobra 0,00 se houver garantia vigente no mesmo veículo; aplica 10% a cliente com 5 ou mais OS concluídas |
| `sp_adicionar_peca` | Procedure | RN-02 | Lança a peça pelo preço do catálogo; o trigger baixa o estoque |
| `sp_iniciar_os` | Procedure | RN-03 | A → E; bloqueia se o mecânico já tem 3 OS em execução |
| `sp_concluir_os` | Procedure | RN-05 | E → C; exige pelo menos 1 serviço; fecha a garantia (hoje + `garantia_dias`) e devolve o valor total |
| `sp_cancelar_os` | Procedure | RN-05 | A ou E → X; devolve as peças ao estoque; valor total 0,00 |
| `fn_recalcula_total` | Função | — | Soma serviços e peças e grava em `ordem_servico.valor_total` |

O mínimo da rubrica é 2 procedures e 1 trigger. Há 6 procedures porque as regras RN-01 a RN-05 precisam de um lugar para viver, e a aplicação Java usa todas.

### Ciclo de vida da OS

```
sp_abrir_os ──► A ──sp_iniciar_os──► E ──sp_concluir_os──► C
                │                    │
                └──── sp_cancelar_os ┴──► X
```
Serviços e peças entram em A ou E (`sp_adicionar_servico`, `sp_adicionar_peca`).

### Tratamento de erros

| SQLSTATE | Significado | Exemplos |
|---|---|---|
| `BL001` | Regra de negócio violada | km menor que a atual, mecânico inativo, 4ª OS em execução, OS sem serviço, serviço repetido |
| `BL002` | Estoque insuficiente | Lançar peça com saldo menor que a quantidade |

- Cada validação usa `RAISE EXCEPTION ... USING ERRCODE`, com mensagem em português que a aplicação pode mostrar ao usuário.
- `unique_violation` é capturado em `EXCEPTION` e convertido em `BL001` (serviço ou peça já lançados na OS).
- O `CHECK ck_peca_estoque` continua como defesa final se alguém alterar o estoque direto.
- Em Java, o erro chega como `SQLException` com o código em `getSQLState()` (`BL001` ou `BL002`), e a aplicação decide entre mostrar a mensagem ou tratar como erro técnico.

### Decisões

| Decisão | Justificativa |
|---|---|
| Estoque em trigger, não em procedure | Vale para qualquer caminho de escrita (procedure, SQL direto ou aplicação) |
| `SELECT ... FOR UPDATE` na OS e no mecânico | Duas operações simultâneas não furam a RN-03 nem alteram a mesma OS ao mesmo tempo |
| Garantia comparada com a data de abertura da OS | O retorno vale se a garantia estava vigente quando o cliente voltou |
| Cancelar mantém os itens | Preserva o histórico; a reposição de estoque é feita pela procedure, e o trigger não repõe de novo em OS cancelada |
| `INOUT` para devolver id, valor cobrado e total | A aplicação lê o resultado da própria chamada, sem consultar de novo |

### Como testar

```bash
# pgAdmin: Query Tool no banco "oficina", abrir procedures/testes_procedures.sql e executar o arquivo inteiro.
# Resultado na aba "Messages". Terminal:
docker compose cp postgresql/procedures/testes_procedures.sql db:/tmp/t.sql
docker compose exec db psql -U oficina -d oficina -f /tmp/t.sql
```

São 25 testes (T01 a T25) que cobrem cada regra, cada erro de negócio, o trigger e o `CHECK`. Todo o efeito dos testes no banco é desfeito no final (sub-bloco com exceção proposital), então o script pode ser repetido. O resumo final deve dizer **0 teste(s) com falha**.

Resultado da execução no pgAdmin (aba Messages): **25 testes `OK` e 0 com falha**.

![Resultado dos testes das procedures](docs/prints/testes_procedures.png)

## Índices e EXPLAIN

O PostgreSQL cria índice sozinho para PK e UNIQUE, mas **não para chave estrangeira**. Sem índice na FK, toda busca "das OS deste veículo" ou "dos veículos deste cliente" lê a tabela inteira. Os 3 índices abaixo (`postgresql/04_indices.sql`, carregado pelo compose) cobrem as buscas que as regras de negócio fazem a cada operação:

| Índice | Coluna(s) | Quem usa |
|---|---|---|
| `idx_os_veiculo` | `ordem_servico (id_veiculo)` | `sp_abrir_os` (veículo já tem OS em andamento?), RN-01, Q08 |
| `idx_os_mecanico_status` | `ordem_servico (id_mecanico, status)` | `sp_iniciar_os` (limite de 3 OS em execução, RN-03), Q10 |
| `idx_veiculo_cliente` | `veiculo (id_cliente)` | `sp_adicionar_servico` (5 OS concluídas, RN-04), Q06, Q09 |

### Como foi medido

Com 8 a 17 linhas, o PostgreSQL ignora índice (ler a tabela inteira é mais barato), então os dados de exemplo não mostram diferença. Por isso a medição usa um volume maior, no schema separado `perf` (cópias das tabelas, **sem tocar nos dados de exemplo**): 50 mil clientes, 100 mil veículos, 50 mecânicos e 300 mil ordens de serviço. O script é `postgresql/performance/medir_indices.sql`.

- Cada consulta é a mesma que a procedure executa, medida com `EXPLAIN (ANALYZE, BUFFERS)`.
- Cada EXPLAIN foi rodado 3 vezes e vale a última (cache aquecido), antes e depois.
- Planos sem paralelismo (`max_parallel_workers_per_gather = 0`), para comparar de forma simples.

```bash
docker compose cp postgresql/performance/medir_indices.sql db:/tmp/m.sql
docker compose exec db psql -U oficina -d oficina -f /tmp/m.sql
```
No pgAdmin, rode um bloco por vez e copie o texto da aba Data Output.

### Resultados

Tempos medidos pelo grupo no pgAdmin: `Execution Time` da **3ª execução** de cada `EXPLAIN (ANALYZE, BUFFERS)`, antes e depois de criar o índice (schema `perf`, 300 mil OS). Ganho = tempo antes ÷ tempo depois. Os tempos de centésimos de milissegundo variam um pouco entre rodadas; a ordem de grandeza não muda.

Leitura de páginas em memória (`Buffers: shared hit`): 1A de 2206 para 6, 1B de 2206 para 4 e 1C de 3040 para 16.

| Consulta | Índice | Plano antes | Tempo antes | Plano depois | Tempo depois | Ganho |
|---|---|---|---|---|---|---|
| 1A: OS do veículo 54321 | `idx_os_veiculo` | Seq Scan on ordem_servico | 23,958 ms | Index Scan using idx_os_veiculo | 0,030 ms | ≈ 799x |
| 1B: OS em execução do mecânico 7 | `idx_os_mecanico_status` | Seq Scan on ordem_servico | 12,511 ms | Index Only Scan using idx_os_mecanico_status | 0,041 ms | ≈ 305x |
| 1C: OS concluídas do cliente 12345 | `idx_veiculo_cliente` (+ `idx_os_veiculo`) | Hash Join com 2 Seq Scan | 42,123 ms | Nested Loop com 2 Index Scan | 0,049 ms | ≈ 860x |

Plano completo de cada medição (texto do `EXPLAIN (ANALYZE, BUFFERS)`, 3ª execução, cache quente):

**1A antes**
```
Seq Scan on ordem_servico  (cost=0.00..6706.00 rows=1 width=4) (actual time=23.944..23.944 rows=0 loops=1)
  Filter: ((status = ANY ('{A,E}'::bpchar[])) AND (id_veiculo = 54321))
  Rows Removed by Filter: 300000
  Buffers: shared hit=2206
Planning Time: 0.069 ms
Execution Time: 23.958 ms
```
**1A depois**
```
Index Scan using idx_os_veiculo on ordem_servico  (cost=0.42..15.55 rows=1 width=4) (actual time=0.020..0.021 rows=0 loops=1)
  Index Cond: (id_veiculo = 54321)
  Filter: (status = ANY ('{A,E}'::bpchar[]))
  Rows Removed by Filter: 3
  Buffers: shared hit=6
Planning Time: 0.066 ms
Execution Time: 0.030 ms
```
**1B antes**
```
Aggregate  (cost=6706.02..6706.03 rows=1 width=8) (actual time=12.493..12.494 rows=1 loops=1)
  Buffers: shared hit=2206
  ->  Seq Scan on ordem_servico  (cost=0.00..6706.00 rows=7 width=0) (actual time=2.110..12.486 rows=6 loops=1)
        Filter: ((id_mecanico = 7) AND (status = 'E'::bpchar))
        Rows Removed by Filter: 299994
        Buffers: shared hit=2206
Planning Time: 0.047 ms
Execution Time: 12.511 ms
```
**1B depois**
```
Aggregate  (cost=4.58..4.59 rows=1 width=8) (actual time=0.025..0.026 rows=1 loops=1)
  Buffers: shared hit=4
  ->  Index Only Scan using idx_os_mecanico_status on ordem_servico  (cost=0.42..4.56 rows=7 width=0) (actual time=0.020..0.021 rows=6 loops=1)
        Index Cond: ((id_mecanico = 7) AND (status = 'E'::bpchar))
        Heap Fetches: 0
        Buffers: shared hit=4
Planning Time: 0.071 ms
Execution Time: 0.041 ms
```
**1C antes**
```
Aggregate  (cost=8826.68..8826.69 rows=1 width=8) (actual time=42.100..42.102 rows=1 loops=1)
  Buffers: shared hit=3040
  ->  Hash Join  (cost=2084.03..8826.67 rows=6 width=0) (actual time=5.043..42.091 rows=6 loops=1)
        Hash Cond: (o.id_veiculo = v.id_veiculo)
        Buffers: shared hit=3040
        ->  Seq Scan on ordem_servico o  (cost=0.00..5956.00 rows=299660 width=4) (actual time=0.007..23.682 rows=299700 loops=1)
              Filter: (status = 'C'::bpchar)
              Rows Removed by Filter: 300
              Buffers: shared hit=2206
        ->  Hash  (cost=2084.00..2084.00 rows=2 width=4) (actual time=3.433..3.434 rows=2 loops=1)
              Buckets: 1024  Batches: 1  Memory Usage: 9kB
              Buffers: shared hit=834
              ->  Seq Scan on veiculo v  (cost=0.00..2084.00 rows=2 width=4) (actual time=0.469..3.428 rows=2 loops=1)
                    Filter: (id_cliente = 12345)
                    Rows Removed by Filter: 99998
                    Buffers: shared hit=834
Planning:
  Buffers: shared hit=6
Planning Time: 0.115 ms
Execution Time: 42.123 ms
```
**1C depois**
```
Aggregate  (cost=42.50..42.51 rows=1 width=8) (actual time=0.029..0.029 rows=1 loops=1)
  Buffers: shared hit=16
  ->  Nested Loop  (cost=0.71..42.48 rows=6 width=0) (actual time=0.015..0.026 rows=6 loops=1)
        Buffers: shared hit=16
        ->  Index Scan using idx_veiculo_cliente on veiculo v  (cost=0.29..11.32 rows=2 width=4) (actual time=0.007..0.009 rows=2 loops=1)
              Index Cond: (id_cliente = 12345)
              Buffers: shared hit=4
        ->  Index Scan using idx_os_veiculo on ordem_servico o  (cost=0.42..15.55 rows=3 width=4) (actual time=0.005..0.007 rows=3 loops=2)
              Index Cond: (id_veiculo = v.id_veiculo)
              Filter: (status = 'C'::bpchar)
              Buffers: shared hit=12
Planning:
  Buffers: shared hit=14
Planning Time: 0.185 ms
Execution Time: 0.049 ms
```

### Análise

Antes dos indices, o banco tinha que ler a tabela toda pra responder cada uma das consultas, o que levava uns 12 a 42ms, ai depois que colocamos os indicies, ele vai na linhas certas de primeira o que fez o tempo cair muito consideravelmente, com numeros 300 e 800 vezes mais rapido. na 1B o indice já ta com as colunas que a consulta pediu então ele nem precisa de fato ler a tabela, Na 1C, o banco primeiro acha os carros do cliente pelo indice e depois acha as ordens de serviço desses carros também pelo índice, em vez de ter que ler todas as duas tabelas inteiras.

- Índices aceleram a leitura, mas custam espaço e deixam cada `INSERT` e `UPDATE` um pouco mais lento, porque o índice também é atualizado. Por isso só foram criados nas colunas que as regras consultam.
- Em tabelas pequenas, como os dados de exemplo, o otimizador continua preferindo ler a tabela inteira; o ganho aparece com volume.
- Outras FKs sem índice (`item_servico.id_servico`, `item_peca.id_peca`) ficaram de fora porque o enunciado pede 3 índices; seriam os próximos candidatos.

## Aplicação em Java

Aplicação em Java (JDBC) na pasta `app/` (detalhes em `docs/README_APLICACAO.md`). Ela só chama o banco: as regras RN-01 a RN-05 ficam nas procedures e no trigger.

| Peça | O que faz |
|---|---|
| `OficinaRepositorio` | Conexão JDBC, `CALL` das procedures, transação (`commit` ou `rollback`), consultas com bind (`?`) e tradução dos erros do banco |
| `ConsoleApp` | Menu em modo texto, o que roda no Docker (`docker compose run --rm app`) |
| `OficinaApp` | O mesmo menu com caixas de diálogo (`JOptionPane`), rodando no computador (`iniciar.bat` ou `./iniciar.sh`) |
| `TesteRegras` | Verificação automatizada (`docker compose run --rm testes`): procedures no caminho feliz e nos erros, trigger, constraints barrando dado inválido e consultas com resultado esperado |

| Opção do menu | Chamada no banco | Regra |
|---|---|---|
| 2 Abrir OS | `CALL sp_abrir_os` | km não pode ser menor que a atual; veículo sem OS em andamento |
| 3 Iniciar execução | `CALL sp_iniciar_os` | RN-03: no máximo 3 OS em execução por mecânico |
| 4 Incluir serviço | `CALL sp_adicionar_servico` | RN-01 (garantia cobra 0,00) e RN-04 (10% de fidelidade) |
| 5 Incluir peça | `CALL sp_adicionar_peca` (+ trigger) | RN-02: saldo nunca negativo |
| 6 Concluir OS | `CALL sp_concluir_os` | RN-05: exige 1 serviço; fixa a garantia |
| 7 Cancelar OS | `CALL sp_cancelar_os` | RN-05: devolve as peças ao estoque |
| 1 e 8 | `SELECT` com bind | consultas |

Erros de negócio: o banco devolve `RAISE EXCEPTION` com SQLSTATE `BL001` (regra violada) ou `BL002` (estoque insuficiente). A aplicação desfaz a transação (`rollback`), mostra a mensagem em português e volta ao menu. Violações de constraint (classe `23`) aparecem como "Dado recusado"; qualquer outro erro é tratado como erro técnico.

Saída de `docker compose run --rm testes` no compose (**45 verificações OK, 0 falhas**):

![docker compose run --rm testes](docs/prints/docker%20compose%20testes.png)

## Prints

Capturas de tela em `docs/prints/`, já inseridas nas seções correspondentes:
- `verifica_ddl_print1.png` a `verifica_ddl_print3.png`: conferência das constraints (seção DDL);
- `consultas/consultaQ01.png` a `consultaQ10.png`: as 10 consultas (seção de consultas);
- `testes_procedures.png`: resultado dos testes das procedures (seção de procedures).

## Dificuldades e aprendizados

- **Caminho dos scripts no compose.** O banco não subiu porque a pasta se chamava `postgres` e o compose procurava `postgresql`: o Docker cria uma pasta vazia no lugar do arquivo e a inicialização quebra. Aprendemos a conferir o caminho dos volumes primeiro e a testar numa cópia limpa (`docker compose down -v`).
- **Índices que mascaram o "antes".** Na primeira medição, o "antes" já usava índice porque o schema de teste tinha copiado os índices existentes, e os tempos ficaram iguais antes e depois. O problema apareceu no plano (`Index Scan` onde devia haver `Seq Scan`); corrigimos o script e refizemos as seis medições. Aprendizado: ler o plano, não só o tempo.
- **Cache frio e paralelismo.** Planos com `shared read` (cache frio) ou com `Gather` (paralelismo, que voltou depois de um `RESET`) deram tempos diferentes. Passamos a rodar cada `EXPLAIN` 3 vezes, usar a última e desligar o paralelismo.
- **Placa com tamanhos diferentes.** O DER tinha `VARCHAR(8)` e o DDL `VARCHAR(7)`. Passamos a comparar DER, DDL e README a cada mudança.
- **Interface gráfica no Docker.** A interface com caixas de diálogo (`JOptionPane`) não abre dentro de um contêiner. Por isso acrescentamos um modo texto (`ConsoleApp`) que roda pelo compose, e deixamos a interface gráfica para rodar no computador com `iniciar.bat` ou `./iniciar.sh`.
- **PowerShell e pgAdmin.** O `<` do terminal não funciona no PowerShell (usamos `docker compose cp`), e o pgAdmin mostra só o resultado da última consulta selecionada, então rodamos um bloco por vez.
- **O que aprendemos de regra de negócio no banco.** O trigger de estoque vale para qualquer caminho de escrita, e as procedures sem `COMMIT` deixam os testes desfazerem tudo. Os testes que gravam dados pedem um banco recriado a cada execução.

## Uso de IA

- **Ferramenta e modelo:** Claude (Anthropic), usado pelo chat, modelo Claude Sonnet 5.5 *(conferir o modelo exibido na conversa)*. A parte da aplicação Java foi escrita por um integrante, e depois adaptada ao compose com o Claude.
- **Skills:** não usamos skills do OpenCode. No chat, o Claude gerou os arquivos e conferiu a lógica das consultas em SQLite e a compilação do Java no JDK. Ele não executou o PostgreSQL: **todo o SQL foi executado e verificado pelo grupo** no Docker.
- **Setup:** não usamos o OpenCode; declaramos a ferramenta e o modelo aqui, como o enunciado permite para outro modelo. Mantemos versionados na raiz o `AGENTS.md` (SGBD, linguagem e regras para o agente) e o `opencode.json` (política de permissões: `git push` negado e comandos com `ask`), como pede o enunciado.

| # | Artefato | Pedido (resumo) | O que o agente errou ou omitiu | O que o grupo fez |
|---|---|---|---|---|
| 1 | DER (PlantUML e Mermaid) | DER da oficina com 8 entidades, PK/UK/FK, cardinalidades e N:M | Deixou a placa como `VARCHAR(8)` no DER e `VARCHAR(7)` no DDL, e o bloco Mermaid do README tinha vários atributos por linha, que o GitHub não renderiza | A diferença apareceu na revisão do DER contra o DDL; corrigimos o `.puml`, exportamos o PNG de novo e refizemos o Mermaid |
| 2 | DDL e dados de exemplo | Scripts do PostgreSQL com constraints nomeadas e `ON DELETE` explícito | Entregou o "roda do zero" sem poder executar o banco | Rodamos no Docker e conferimos com `verifica_ddl.sql`: 42 constraints, 0 fora do padrão, 0 FK sem `ON DELETE` |
| 3 | Consultas | 10 consultas (JOIN, window function e agregação) com resultado esperado | Calculou os resultados esperados em outro motor (SQLite) | Rodamos no PostgreSQL e comparamos as 10 consultas com a tabela do README; todas bateram |
| 4 | Procedures e trigger | Trigger de estoque, 6 procedures e testes | Nenhum erro encontrado nos 25 testes SQL; o agente não pôde executá-los; o grupo conferiu um por um e todos funcionaram | Executamos no pgAdmin: 25 testes OK e 0 falhas |
| 5 | Índices e EXPLAIN | Script de medição antes e depois com volume | O schema de teste copiou os índices existentes e contaminou o "antes" (`Index Scan` em 0,04 ms); o paralelismo voltou depois de um `RESET` | O plano do grupo mostrava `Index Scan` no "antes"; identificamos o problema lendo o plano, derrubamos os índices, desligamos o paralelismo e refizemos os 6 `EXPLAIN` com cache quente |
| 6 | Aplicação Java | Encaixar a aplicação no compose | Só apontou a exigência do serviço `testes` e que a interface gráfica não roda em contêiner depois de reler o enunciado; faltavam testes de constraints e de consultas | Adicionamos o modo texto, o serviço `testes` e 5 verificações; rodamos: 45 OK, 0 falhas |
| 7 | README | Seções, tabelas e este registro | Referências desatualizadas (`02_procedures.sql`, um print que não existia) e um primeiro registro de IA fora do formato exigido | Conferimos o repositório baixado contra os arquivos e corrigimos o README |

**Reflexão do grupo:** A IA ajudou bastante a fazer os scripts, os testes e a documentação mais rápido, além de perceber algumas coisas que estavam faltando no enunciado. Por outro lado, teve dificuldades em manter tudo organizado e igual entre os arquivos, como placas, nomes de arquivos e números usados nos testes. Como ela também não conseguia executar o banco de dados, tivemos que testar tudo por conta própria para ter certeza de que funcionava. Se fôssemos fazer novamente, leríamos todo o enunciado antes de começar, conferiríamos melhor as informações entre os arquivos e faríamos os testes em uma cópia limpa do projeto desde o início.
