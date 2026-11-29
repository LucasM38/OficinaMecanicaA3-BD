-- =====================================================================
-- Oficina Mecânica - índices de apoio às chaves estrangeiras (PostgreSQL)
-- O PostgreSQL indexa PK e UNIQUE sozinho, mas NÃO indexa FK. Os 3 índices abaixo cobrem as buscas
-- que as regras de negócio fazem a cada operação (procedures) e as consultas de relatório.
-- Carrega por último (depois do seed e das procedures). A medição antes/depois com volume está em
-- performance/medir_indices.sql, que usa as mesmas definições.
-- =====================================================================

-- RN-01 e sp_abrir_os: "este veículo já tem OS em andamento?" e histórico do veículo (Q08)
CREATE INDEX IF NOT EXISTS idx_os_veiculo ON ordem_servico (id_veiculo);

-- RN-03 e sp_iniciar_os: "quantas OS em execução tem este mecânico?" (e Q10)
CREATE INDEX IF NOT EXISTS idx_os_mecanico_status ON ordem_servico (id_mecanico, status);

-- RN-04 e sp_adicionar_servico: "quantas OS concluídas tem este cliente?" passa por veiculo.id_cliente (e Q06, Q09)
CREATE INDEX IF NOT EXISTS idx_veiculo_cliente ON veiculo (id_cliente);

COMMENT ON INDEX idx_os_veiculo         IS 'FK ordem_servico.id_veiculo: RN-01, sp_abrir_os, Q08';
COMMENT ON INDEX idx_os_mecanico_status IS 'FK ordem_servico.id_mecanico + status: RN-03, sp_iniciar_os, Q10';
COMMENT ON INDEX idx_veiculo_cliente    IS 'FK veiculo.id_cliente: RN-04, Q06, Q09';
