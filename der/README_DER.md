# Oficina Mecânica — Modelo (DER)

Fonte do diagrama: `der/oficina.puml` (PlantUML). A versão abaixo é a mesma em Mermaid, que o GitHub renderiza.

```mermaid
erDiagram
    CLIENTE ||--o{ VEICULO : possui
    VEICULO ||--o{ ORDEM_SERVICO : recebe
    MECANICO ||--o{ ORDEM_SERVICO : "responsavel por"
    ORDEM_SERVICO ||--o{ ITEM_SERVICO : executa
    SERVICO ||--o{ ITEM_SERVICO : "e executado em"
    ORDEM_SERVICO ||--o{ ITEM_PECA : consome
    PECA ||--o{ ITEM_PECA : "e usada em"

    CLIENTE { int id_cliente PK
              varchar cpf UK
              varchar nome
              varchar telefone
              varchar email UK }
    VEICULO { int id_veiculo PK
              int id_cliente FK
              varchar placa UK
              varchar marca
              varchar modelo
              smallint ano
              int km_atual }
    MECANICO { int id_mecanico PK
               varchar cpf UK
               varchar nome
               varchar especialidade
               boolean ativo }
    SERVICO { int id_servico PK
              varchar nome UK
              numeric valor_mao_obra
              int garantia_dias }
    PECA { int id_peca PK
           varchar codigo UK
           varchar descricao
           numeric preco_venda
           int estoque_atual
           int estoque_minimo }
    ORDEM_SERVICO { int id_os PK
                    int id_veiculo FK
                    int id_mecanico FK
                    date data_abertura
                    date data_conclusao
                    int km_entrada
                    char status
                    numeric valor_total }
    ITEM_SERVICO { int id_item_servico PK
                   int id_os FK
                   int id_servico FK
                   numeric valor_cobrado
                   date garantia_ate }
    ITEM_PECA { int id_item_peca PK
                int id_os FK
                int id_peca FK
                int quantidade
                numeric preco_unitario }
```

## Cardinalidades (mín., máx.)

| Relacionamento | Cardinalidade | Observação |
|---|---|---|
| Cliente — possui — Veículo | (1,1) — (0,N) | Todo veículo tem dono; cliente pode estar sem veículo cadastrado |
| Veículo — recebe — Ordem_servico | (1,1) — (0,N) | Veículo novo ainda não tem OS |
| Mecânico — responsável por — Ordem_servico | (1,1) — (0,N) | Toda OS tem um mecânico responsável |
| Ordem_servico — executa — Item_servico | (1,1) — (0,N) | OS recém-aberta pode ainda não ter serviço (a conclusão exige pelo menos 1) |
| Servico — é executado em — Item_servico | (1,1) — (0,N) | |
| Ordem_servico — consome — Item_peca | (1,1) — (0,N) | Há serviços sem troca de peça |
| Peca — é usada em — Item_peca | (1,1) — (0,N) | |

## Regras de negócio (com número)

| ID | Regra | Onde será aplicada |
|---|---|---|
| RN-01 | **Garantia de 90 dias:** serviço refeito no mesmo veículo em até 90 dias após a conclusão é cobrado a R$ 0,00 | procedure de inclusão de serviço |
| RN-02 | **Estoque de peças:** a peça só é usada se houver saldo; o saldo nunca fica negativo; abaixo do `estoque_minimo` entra no alerta de reposição | trigger em `item_peca` + `ck_peca_estoque` |
| RN-03 | **Limite por mecânico:** no máximo 3 OS em execução ao mesmo tempo | procedure de abertura/atribuição |
| RN-04 | **Fidelidade:** cliente com 5 ou mais OS concluídas ganha 10% de desconto na mão de obra | procedure de conclusão |
| RN-05 | **Conclusão:** OS só conclui com pelo menos 1 serviço; cancelada devolve as peças ao estoque | procedure de conclusão/cancelamento |

Entidade com estado: `ORDEM_SERVICO.status` (A = aberta, E = em execução, C = concluída, X = cancelada).
Operação que altera várias tabelas: concluir ou cancelar a OS mexe em `ordem_servico`, `item_peca`/`peca` e `item_servico`.

## Decisões de modelagem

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
