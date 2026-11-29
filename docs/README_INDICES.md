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

> **Preencher com a saída da SUA execução** (copie "Planning Time" e "Execution Time" de cada plano; não use números de outra máquina). O que se espera ver: `Seq Scan` antes e `Index Scan`, `Index Only Scan` ou `Bitmap Index Scan` depois.

| Consulta | Índice | Plano antes | Tempo antes | Plano depois | Tempo depois | Ganho |
|---|---|---|---|---|---|---|
| 1A: OS do veículo 54321 | `idx_os_veiculo` | *(nó principal)* | ___ ms | *(nó principal)* | ___ ms | ___x |
| 1B: OS em execução do mecânico 7 | `idx_os_mecanico_status` | *(nó principal)* | ___ ms | *(nó principal)* | ___ ms | ___x |
| 1C: OS concluídas do cliente 12345 | `idx_veiculo_cliente` (+ `idx_os_veiculo`) | *(nó principal)* | ___ ms | *(nó principal)* | ___ ms | ___x |

Plano completo de cada medição (cole o texto do EXPLAIN):

**1A antes**
```
(colar aqui)
```
**1A depois**
```
(colar aqui)
```
**1B antes**
```
(colar aqui)
```
**1B depois**
```
(colar aqui)
```
**1C antes**
```
(colar aqui)
```
**1C depois**
```
(colar aqui)
```

### Análise

*(Escrever com as palavras do grupo, a partir dos planos acima: o que mudou de `Seq Scan` para busca por índice, quantas linhas foram lidas antes e depois, quanto caiu o tempo e por quê.)*

- Índices aceleram a leitura, mas custam espaço e deixam cada `INSERT` e `UPDATE` um pouco mais lento, porque o índice também é atualizado. Por isso só foram criados nas colunas que as regras consultam.
- Em tabelas pequenas, como os dados de exemplo, o otimizador continua preferindo ler a tabela inteira; o ganho aparece com volume.
- Outras FKs sem índice (`item_servico.id_servico`, `item_peca.id_peca`) ficaram de fora porque o enunciado pede 3 índices; seriam os próximos candidatos.
