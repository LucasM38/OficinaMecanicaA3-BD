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

O mínimo da rubrica é 2 procedures e 1 trigger. Há 6 procedures porque as regras RN-01 a RN-05 precisam de um lugar para viver, e a aplicação em Python usa todas.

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
- Em Python, o erro chega com o código no atributo `sqlstate` (psycopg), e a aplicação decide entre mostrar a mensagem (`BL001`, `BL002`) ou tratar como erro técnico.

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

> Print do resultado: `docs/prints/testes_procedures.png` *(inserir após executar)*
