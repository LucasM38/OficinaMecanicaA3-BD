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

> Prints das consultas: `docs/prints/` *(inserir após executar)*
