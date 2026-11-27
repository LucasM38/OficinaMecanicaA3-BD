-- =====================================================================
-- Oficina Mecânica - 10 consultas (PostgreSQL)
-- Tipos: JOIN (Q01, Q02, Q03), agregação (Q02, Q04, Q05, Q09, Q10) e window function (Q06, Q07, Q08).
-- Rode depois de 01_ddl.sql e 02_inserts.sql:
--   docker compose exec -T db psql -U oficina -d oficina < postgresql/03_consultas.sql   (ou cole uma por vez)
-- =====================================================================

-- Q01 [JOIN de 4 tabelas] OS concluídas com cliente, veículo e mecânico responsável
SELECT os.id_os,
       c.nome                       AS cliente,
       v.placa,
       v.marca || ' ' || v.modelo   AS veiculo,
       m.nome                       AS mecanico,
       os.data_abertura,
       os.data_conclusao,
       os.valor_total
  FROM ordem_servico os
  JOIN veiculo  v ON v.id_veiculo  = os.id_veiculo
  JOIN cliente  c ON c.id_cliente  = v.id_cliente
  JOIN mecanico m ON m.id_mecanico = os.id_mecanico
 WHERE os.status = 'C'
 ORDER BY os.data_conclusao DESC, os.id_os;

-- Q02 [LEFT JOIN + agregação] RN-02: peças abaixo do estoque mínimo e quanto delas já está em OS em execução
SELECT p.codigo,
       p.descricao,
       p.estoque_atual,
       p.estoque_minimo,
       p.estoque_minimo - p.estoque_atual                              AS faltam_para_o_minimo,
       COALESCE(SUM(ip.quantidade) FILTER (WHERE os.status = 'E'), 0)  AS qtd_em_os_em_execucao
  FROM peca p
  LEFT JOIN item_peca ip     ON ip.id_peca = p.id_peca
  LEFT JOIN ordem_servico os ON os.id_os   = ip.id_os
 WHERE p.estoque_atual < p.estoque_minimo
 GROUP BY p.id_peca, p.codigo, p.descricao, p.estoque_atual, p.estoque_minimo
 ORDER BY faltam_para_o_minimo DESC, p.codigo;

-- Q03 [JOIN de 5 tabelas] RN-01: garantias vigentes hoje (serviço concluído, garantia_ate >= hoje)
SELECT v.placa,
       c.nome                              AS cliente,
       s.nome                              AS servico,
       os.data_conclusao,
       i.garantia_ate,
       (i.garantia_ate - CURRENT_DATE)     AS dias_restantes,
       i.valor_cobrado
  FROM item_servico i
  JOIN ordem_servico os ON os.id_os      = i.id_os
  JOIN servico s        ON s.id_servico  = i.id_servico
  JOIN veiculo v        ON v.id_veiculo  = os.id_veiculo
  JOIN cliente c        ON c.id_cliente  = v.id_cliente
 WHERE os.status = 'C'
   AND i.garantia_ate >= CURRENT_DATE
 ORDER BY i.garantia_ate, v.placa;

-- Q04 [agregação] Desempenho por mecânico: OS concluídas, faturamento e ticket médio (inclui quem não tem OS)
SELECT m.nome,
       m.ativo,
       COUNT(os.id_os)                                                      AS total_os,
       COUNT(os.id_os) FILTER (WHERE os.status = 'C')                       AS concluidas,
       COALESCE(SUM(os.valor_total) FILTER (WHERE os.status = 'C'), 0)      AS faturamento,
       COALESCE(ROUND(AVG(os.valor_total) FILTER (WHERE os.status = 'C'), 2), 0) AS ticket_medio
  FROM mecanico m
  LEFT JOIN ordem_servico os ON os.id_mecanico = m.id_mecanico
 GROUP BY m.id_mecanico, m.nome, m.ativo
 ORDER BY faturamento DESC, m.nome;

-- Q05 [agregação com HAVING] Serviços mais executados (sem OS cancelada), receita e retornos em garantia (valor 0,00)
SELECT s.nome                                       AS servico,
       COUNT(*)                                     AS vezes,
       SUM(i.valor_cobrado)                         AS receita_mao_obra,
       COUNT(*) FILTER (WHERE i.valor_cobrado = 0)  AS retornos_em_garantia
  FROM servico s
  JOIN item_servico i   ON i.id_servico = s.id_servico
  JOIN ordem_servico os ON os.id_os     = i.id_os
 WHERE os.status <> 'X'
 GROUP BY s.id_servico, s.nome
HAVING COUNT(*) >= 2
 ORDER BY vezes DESC, receita_mao_obra DESC, s.nome;

-- Q06 [window: RANK] Ranking dos clientes por valor gasto em OS concluídas
SELECT c.nome,
       COUNT(os.id_os)                                  AS os_concluidas,
       SUM(os.valor_total)                              AS total_gasto,
       RANK() OVER (ORDER BY SUM(os.valor_total) DESC)  AS posicao
  FROM cliente c
  JOIN veiculo v        ON v.id_cliente = c.id_cliente
  JOIN ordem_servico os ON os.id_veiculo = v.id_veiculo
 WHERE os.status = 'C'
 GROUP BY c.id_cliente, c.nome
 ORDER BY posicao, c.nome;

-- Q07 [window: SUM acumulado] Faturamento acumulado de cada mecânico ao longo das OS concluídas
SELECT m.nome                AS mecanico,
       os.id_os,
       os.data_conclusao,
       os.valor_total,
       SUM(os.valor_total) OVER (PARTITION BY m.id_mecanico
                                 ORDER BY os.data_conclusao, os.id_os
                                 ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS acumulado_mecanico
  FROM ordem_servico os
  JOIN mecanico m ON m.id_mecanico = os.id_mecanico
 WHERE os.status = 'C'
 ORDER BY m.nome, os.data_conclusao, os.id_os;

-- Q08 [window: LAG] Histórico de visitas por veículo: dias e km desde a visita anterior
SELECT v.placa,
       os.id_os,
       os.data_abertura,
       os.km_entrada,
       LAG(os.data_abertura) OVER w                   AS visita_anterior,
       os.data_abertura - LAG(os.data_abertura) OVER w AS dias_desde_anterior,
       os.km_entrada    - LAG(os.km_entrada)    OVER w AS km_desde_anterior
  FROM ordem_servico os
  JOIN veiculo v ON v.id_veiculo = os.id_veiculo
 WHERE os.status <> 'X'
WINDOW w AS (PARTITION BY os.id_veiculo ORDER BY os.data_abertura, os.id_os)
 ORDER BY v.placa, os.data_abertura, os.id_os;

-- Q09 [agregação com CTE] RN-04: clientes com 5 ou mais OS concluídas ganham 10% na mão de obra
WITH concluidas AS (
    SELECT c.id_cliente, c.nome, COUNT(*) AS qtd_concluidas
      FROM cliente c
      JOIN veiculo v        ON v.id_cliente  = c.id_cliente
      JOIN ordem_servico os ON os.id_veiculo = v.id_veiculo
     WHERE os.status = 'C'
     GROUP BY c.id_cliente, c.nome
)
SELECT nome,
       qtd_concluidas,
       CASE WHEN qtd_concluidas >= 5 THEN '10%' ELSE '0%' END AS desconto_mao_obra,
       GREATEST(5 - qtd_concluidas, 0)                         AS faltam_para_o_desconto
  FROM concluidas
 ORDER BY qtd_concluidas DESC, nome;

-- Q10 [agregação com LEFT JOIN] RN-03: carga dos mecânicos ativos (máximo de 3 OS em execução) e vagas restantes
SELECT m.nome,
       COUNT(os.id_os)      AS os_em_execucao,
       3 - COUNT(os.id_os)  AS vagas_restantes
  FROM mecanico m
  LEFT JOIN ordem_servico os ON os.id_mecanico = m.id_mecanico AND os.status = 'E'
 WHERE m.ativo
 GROUP BY m.id_mecanico, m.nome
 ORDER BY os_em_execucao DESC, m.nome;
