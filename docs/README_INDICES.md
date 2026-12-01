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

*(Escrever com as palavras do grupo, a partir dos planos acima: o que mudou de `Seq Scan` para busca por índice, quantas linhas foram lidas antes e depois, quanto caiu o tempo e por quê.)*

- Índices aceleram a leitura, mas custam espaço e deixam cada `INSERT` e `UPDATE` um pouco mais lento, porque o índice também é atualizado. Por isso só foram criados nas colunas que as regras consultam.
- Em tabelas pequenas, como os dados de exemplo, o otimizador continua preferindo ler a tabela inteira; o ganho aparece com volume.
- Outras FKs sem índice (`item_servico.id_servico`, `item_peca.id_peca`) ficaram de fora porque o enunciado pede 3 índices; seriam os próximos candidatos.
