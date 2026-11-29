-- =====================================================================
-- Medição de desempenho: EXPLAIN ANALYZE ANTES e DEPOIS dos 3 índices de 04_indices.sql
--
-- Para não alterar os dados de exemplo, tudo roda no schema separado "perf", com cópias das tabelas
-- (mesmas colunas, PK, UNIQUE e CHECK; sem os índices das FKs) e volume gerado:
--   50 mil clientes, 100 mil veículos, 50 mecânicos e 300 mil ordens de serviço.
--
-- COMO USAR (pgAdmin, Query Tool no banco "oficina"): rode UM BLOCO por vez (selecione e F5), na ordem,
-- sempre na MESMA aba. Para repetir a medição, volte ao BLOCO 0 (ele recria o schema perf do zero).
-- Cada EXPLAIN: rode 3 vezes e copie o texto da aba Data Output da ÚLTIMA execução (cache aquecido),
-- tanto no ANTES quanto no DEPOIS, para a comparação ser justa.
-- Pelo terminal dá para rodar tudo de uma vez e copiar a saída:
--   docker compose cp postgresql/performance/medir_indices.sql db:/tmp/m.sql
--   docker compose exec db psql -U oficina -d oficina -f /tmp/m.sql
-- Os tempos que valem são os SEUS: copie "Planning Time" e "Execution Time" de cada plano.
-- =====================================================================

-- ---------- BLOCO 0: ambiente e volume (leva alguns segundos) ----------
SET max_parallel_workers_per_gather = 0;        -- plano sem paralelismo: comparação mais simples de ler

DROP SCHEMA IF EXISTS perf CASCADE;
CREATE SCHEMA perf;

-- Atenção: INCLUDING ALL também copiaria os índices que já existem em public (inclusive os de 04_indices.sql),
-- e o "antes" deixaria de ser "antes". Por isso copiamos só colunas, defaults, CHECKs e identity,
-- e criamos à mão apenas PK e UNIQUE (que o PostgreSQL indexa sozinho).
CREATE TABLE perf.cliente       (LIKE public.cliente       INCLUDING DEFAULTS INCLUDING CONSTRAINTS INCLUDING IDENTITY);
CREATE TABLE perf.veiculo       (LIKE public.veiculo       INCLUDING DEFAULTS INCLUDING CONSTRAINTS INCLUDING IDENTITY);
CREATE TABLE perf.mecanico      (LIKE public.mecanico      INCLUDING DEFAULTS INCLUDING CONSTRAINTS INCLUDING IDENTITY);
CREATE TABLE perf.ordem_servico (LIKE public.ordem_servico INCLUDING DEFAULTS INCLUDING CONSTRAINTS INCLUDING IDENTITY);

ALTER TABLE perf.cliente       ADD PRIMARY KEY (id_cliente),  ADD UNIQUE (cpf), ADD UNIQUE (email);
ALTER TABLE perf.veiculo       ADD PRIMARY KEY (id_veiculo),  ADD UNIQUE (placa);
ALTER TABLE perf.mecanico      ADD PRIMARY KEY (id_mecanico), ADD UNIQUE (cpf);
ALTER TABLE perf.ordem_servico ADD PRIMARY KEY (id_os);

INSERT INTO perf.cliente (id_cliente, cpf, nome, telefone, email)
SELECT g, lpad(g::text, 11, '0'), 'Cliente ' || g, '(51) 90000-0000', 'c' || g || '@perf.com'
  FROM generate_series(1, 50000) g;

INSERT INTO perf.mecanico (id_mecanico, cpf, nome, especialidade, ativo)
SELECT g, lpad((90000000 + g)::text, 11, '0'), 'Mecanico ' || g, 'Geral', TRUE
  FROM generate_series(1, 50) g;

INSERT INTO perf.veiculo (id_veiculo, id_cliente, placa, marca, modelo, ano, km_atual)
SELECT g,
       1 + (g % 50000),
       chr(65 + (g % 26)) || chr(65 + ((g / 26) % 26)) || chr(65 + ((g / 676) % 26)) || lpad((g / 17576)::text, 4, '0'),
       'Marca', 'Modelo', 2000 + (g % 25), (g % 200) * 1000
  FROM generate_series(1, 100000) g;

INSERT INTO perf.ordem_servico (id_os, id_veiculo, id_mecanico, data_abertura, data_conclusao, km_entrada, status, valor_total)
SELECT g,
       1 + (g % 100000),
       1 + (g % 50),
       CURRENT_DATE - (g % 1000),
       CASE WHEN g % 997 = 0 THEN NULL ELSE CURRENT_DATE - (g % 1000) + 1 END,
       (g % 200) * 1000,
       CASE WHEN g % 997 = 0 THEN 'E' ELSE 'C' END,      -- ~300 OS em execução, o resto concluída
       50 + (g % 500)
  FROM generate_series(1, 300000) g;

ANALYZE perf.cliente;
ANALYZE perf.veiculo;
ANALYZE perf.mecanico;
ANALYZE perf.ordem_servico;

SET search_path TO perf, public;                -- as consultas abaixo (sem prefixo) passam a usar as tabelas do perf

SELECT 'cliente' AS tabela, count(*) FROM perf.cliente
UNION ALL SELECT 'veiculo', count(*) FROM perf.veiculo
UNION ALL SELECT 'mecanico', count(*) FROM perf.mecanico
UNION ALL SELECT 'ordem_servico', count(*) FROM perf.ordem_servico;

-- Conferência obrigatória antes de medir: no schema perf só pode haver índice de PK ou UNIQUE
-- (nomes terminando em _pkey ou _key). Se aparecer idx_... ou ..._idx, o "antes" está contaminado: refaça o BLOCO 0.
SELECT tablename, indexname FROM pg_indexes WHERE schemaname = 'perf' ORDER BY 1, 2;

-- ---------- BLOCO 1: ANTES (sem índices nas FKs) ----------
-- Rode UM EXPLAIN por vez (o pgAdmin mostra só o resultado da última consulta selecionada).
-- O plano esperado aqui é "Seq Scan on ordem_servico" (e "Seq Scan on veiculo" na 1C).
-- 1A: histórico/andamento do veículo (sp_abrir_os, RN-01)
EXPLAIN (ANALYZE, BUFFERS)
SELECT 1 FROM ordem_servico WHERE id_veiculo = 54321 AND status IN ('A','E');

-- 1B: OS em execução do mecânico (sp_iniciar_os, RN-03)
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM ordem_servico WHERE id_mecanico = 7 AND status = 'E';

-- 1C: OS concluídas do cliente (sp_adicionar_servico, RN-04)
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*)
  FROM ordem_servico o
  JOIN veiculo v ON v.id_veiculo = o.id_veiculo
 WHERE v.id_cliente = 12345 AND o.status = 'C';

-- ---------- BLOCO 2: cria o índice 1 e mede 2A (depois) ----------
CREATE INDEX idx_os_veiculo ON ordem_servico (id_veiculo);
ANALYZE ordem_servico;

EXPLAIN (ANALYZE, BUFFERS)
SELECT 1 FROM ordem_servico WHERE id_veiculo = 54321 AND status IN ('A','E');

-- ---------- BLOCO 3: cria o índice 2 e mede 3B (depois) ----------
CREATE INDEX idx_os_mecanico_status ON ordem_servico (id_mecanico, status);
ANALYZE ordem_servico;

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) FROM ordem_servico WHERE id_mecanico = 7 AND status = 'E';

-- ---------- BLOCO 4: cria o índice 3 e mede 4C (depois; usa idx_veiculo_cliente e idx_os_veiculo) ----------
CREATE INDEX idx_veiculo_cliente ON veiculo (id_cliente);
ANALYZE veiculo;

EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*)
  FROM ordem_servico o
  JOIN veiculo v ON v.id_veiculo = o.id_veiculo
 WHERE v.id_cliente = 12345 AND o.status = 'C';

-- ---------- BLOCO 5: limpeza (apaga o schema perf; os dados de exemplo nunca foram tocados) ----------
-- RESET search_path;
-- RESET max_parallel_workers_per_gather;
-- DROP SCHEMA perf CASCADE;
