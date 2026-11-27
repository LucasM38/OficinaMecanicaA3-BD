-- =====================================================================
-- Oficina Mecânica - regras de negócio dentro do banco (PL/pgSQL)
-- Carrega DEPOIS do seed (02_inserts.sql): assim o trigger de estoque não dispara sobre os dados de exemplo.
-- Pode ser rodado de novo à mão: tudo é CREATE OR REPLACE (o trigger é recriado).
--
-- Erros de negócio usam SQLSTATE próprio, para a aplicação distinguir de erro técnico:
--   BL001 = regra de negócio violada
--   BL002 = estoque insuficiente
--
-- Regras:  RN-01 garantia de 90 dias        -> sp_adicionar_servico
--          RN-02 estoque de peças           -> trg_item_peca_estoque (trigger) + ck_peca_estoque
--          RN-03 máx. 3 OS em execução      -> sp_iniciar_os
--          RN-04 10% de fidelidade (5 OS)   -> sp_adicionar_servico
--          RN-05 conclusão / cancelamento   -> sp_concluir_os, sp_cancelar_os
-- =====================================================================

-- Função auxiliar: soma serviços + peças da OS e grava em ordem_servico.valor_total
CREATE OR REPLACE FUNCTION fn_recalcula_total(p_id_os INT) RETURNS NUMERIC
LANGUAGE plpgsql AS $$
DECLARE v_total NUMERIC(10,2);
BEGIN
    SELECT COALESCE((SELECT SUM(valor_cobrado)              FROM item_servico WHERE id_os = p_id_os), 0)
         + COALESCE((SELECT SUM(quantidade * preco_unitario) FROM item_peca    WHERE id_os = p_id_os), 0)
      INTO v_total;
    UPDATE ordem_servico SET valor_total = v_total WHERE id_os = p_id_os;
    RETURN v_total;
END $$;

-- =====================================================================
-- TRIGGER (RN-02): mantém peca.estoque_atual coerente com os itens da OS
--   INSERT de item  -> baixa a quantidade (bloqueia com BL002 se não houver saldo)
--   UPDATE quantid. -> baixa ou repõe a diferença
--   DELETE de item  -> repõe a quantidade (se a OS cancelada já repôs, não repõe de novo)
--   Só aceita mudança em OS aberta (A) ou em execução (E).
--   Saldo abaixo do estoque_minimo gera um aviso (NOTICE) de reposição.
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_item_peca_estoque() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_status CHAR(1);
    v_delta  INT;            -- positivo = baixa estoque; negativo = devolve
    v_saldo  INT;
    v_minimo INT;
    v_codigo VARCHAR(30);
    v_desc   VARCHAR(150);
    v_atual  INT;
BEGIN
    IF TG_OP = 'DELETE' THEN
        SELECT status INTO v_status FROM ordem_servico WHERE id_os = OLD.id_os;
        IF v_status IN ('A','E') THEN
            UPDATE peca SET estoque_atual = estoque_atual + OLD.quantidade WHERE id_peca = OLD.id_peca;
        END IF;
        RETURN NULL;
    END IF;

    SELECT status INTO v_status FROM ordem_servico WHERE id_os = NEW.id_os;
    IF v_status IS NULL OR v_status NOT IN ('A','E') THEN
        RAISE EXCEPTION 'Peças só podem ser lançadas em OS aberta ou em execução' USING ERRCODE = 'BL001';
    END IF;

    IF TG_OP = 'INSERT' THEN
        v_delta := NEW.quantidade;
    ELSE  -- UPDATE
        IF NEW.id_peca <> OLD.id_peca OR NEW.id_os <> OLD.id_os THEN
            RAISE EXCEPTION 'Não é permitido trocar a peça ou a OS de um item; remova e lance de novo' USING ERRCODE = 'BL001';
        END IF;
        v_delta := NEW.quantidade - OLD.quantidade;
    END IF;

    IF v_delta = 0 THEN
        RETURN NULL;
    END IF;

    UPDATE peca
       SET estoque_atual = estoque_atual - v_delta
     WHERE id_peca = NEW.id_peca AND estoque_atual - v_delta >= 0
    RETURNING estoque_atual, estoque_minimo, codigo INTO v_saldo, v_minimo, v_codigo;

    IF NOT FOUND THEN
        SELECT descricao, estoque_atual INTO v_desc, v_atual FROM peca WHERE id_peca = NEW.id_peca;
        RAISE EXCEPTION 'Estoque insuficiente de "%": saldo %, solicitado %', v_desc, v_atual, v_delta
              USING ERRCODE = 'BL002';
    END IF;

    IF v_saldo < v_minimo THEN
        RAISE NOTICE 'Reposição: a peça % está abaixo do estoque mínimo (% < %)', v_codigo, v_saldo, v_minimo;
    END IF;
    RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_item_peca_estoque ON item_peca;
CREATE TRIGGER trg_item_peca_estoque
AFTER INSERT OR UPDATE OR DELETE ON item_peca
FOR EACH ROW EXECUTE FUNCTION fn_item_peca_estoque();

-- =====================================================================
-- PROCEDURE 1: abre uma OS (status A)
-- Valida veículo, mecânico ativo, quilometragem e se o veículo já tem OS em andamento.
-- Devolve o id da nova OS em p_id_os e atualiza a quilometragem do veículo.
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_abrir_os(
    p_id_veiculo  INT,
    p_id_mecanico INT,
    p_km_entrada  INT,
    INOUT p_id_os INT DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE v_km INT;
BEGIN
    SELECT km_atual INTO v_km FROM veiculo WHERE id_veiculo = p_id_veiculo FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Veículo não encontrado' USING ERRCODE = 'BL001';
    END IF;
    IF p_km_entrada IS NULL OR p_km_entrada < v_km THEN
        RAISE EXCEPTION 'A quilometragem de entrada (%) não pode ser menor que a atual do veículo (%)', p_km_entrada, v_km
              USING ERRCODE = 'BL001';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM mecanico WHERE id_mecanico = p_id_mecanico AND ativo) THEN
        RAISE EXCEPTION 'Mecânico não encontrado ou inativo' USING ERRCODE = 'BL001';
    END IF;
    IF EXISTS (SELECT 1 FROM ordem_servico WHERE id_veiculo = p_id_veiculo AND status IN ('A','E')) THEN
        RAISE EXCEPTION 'O veículo já possui uma OS em andamento' USING ERRCODE = 'BL001';
    END IF;

    INSERT INTO ordem_servico (id_veiculo, id_mecanico, km_entrada)
    VALUES (p_id_veiculo, p_id_mecanico, p_km_entrada)
    RETURNING id_os INTO p_id_os;

    UPDATE veiculo SET km_atual = p_km_entrada WHERE id_veiculo = p_id_veiculo;
END $$;

-- =====================================================================
-- PROCEDURE 2: lança um serviço na OS e calcula o valor cobrado
--   RN-01: serviço já feito no mesmo veículo com garantia vigente na abertura da OS -> R$ 0,00
--   RN-04: cliente com 5 ou mais OS concluídas -> 10% de desconto na mão de obra
-- O valor aplicado volta em p_valor_cobrado.
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_adicionar_servico(
    p_id_os              INT,
    p_id_servico         INT,
    INOUT p_valor_cobrado NUMERIC DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
    v_status        CHAR(1);
    v_id_veiculo    INT;
    v_data_abertura DATE;
    v_id_cliente    INT;
    v_nome          VARCHAR(120);
    v_valor         NUMERIC(10,2);
    v_concluidas    INT;
BEGIN
    SELECT o.status, o.id_veiculo, o.data_abertura, v.id_cliente
      INTO v_status, v_id_veiculo, v_data_abertura, v_id_cliente
      FROM ordem_servico o
      JOIN veiculo v ON v.id_veiculo = o.id_veiculo
     WHERE o.id_os = p_id_os
       FOR UPDATE OF o;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'OS não encontrada' USING ERRCODE = 'BL001';
    END IF;
    IF v_status NOT IN ('A','E') THEN
        RAISE EXCEPTION 'Só é possível lançar serviço em OS aberta ou em execução' USING ERRCODE = 'BL001';
    END IF;

    SELECT nome, valor_mao_obra INTO v_nome, v_valor FROM servico WHERE id_servico = p_id_servico;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Serviço não encontrado' USING ERRCODE = 'BL001';
    END IF;

    IF EXISTS (SELECT 1
                 FROM item_servico i
                 JOIN ordem_servico o2 ON o2.id_os = i.id_os
                WHERE o2.id_veiculo = v_id_veiculo
                  AND o2.status = 'C'
                  AND i.id_servico = p_id_servico
                  AND i.garantia_ate >= v_data_abertura) THEN
        p_valor_cobrado := 0;                                                    -- RN-01
        RAISE NOTICE 'Retorno em garantia: "%" cobrado a R$ 0,00', v_nome;
    ELSE
        SELECT COUNT(*) INTO v_concluidas
          FROM ordem_servico o2
          JOIN veiculo v2 ON v2.id_veiculo = o2.id_veiculo
         WHERE v2.id_cliente = v_id_cliente AND o2.status = 'C';
        IF v_concluidas >= 5 THEN
            p_valor_cobrado := ROUND(v_valor * 0.90, 2);                        -- RN-04
            RAISE NOTICE 'Desconto de fidelidade (10%%) aplicado: % OS concluídas', v_concluidas;
        ELSE
            p_valor_cobrado := v_valor;
        END IF;
    END IF;

    INSERT INTO item_servico (id_os, id_servico, valor_cobrado)
    VALUES (p_id_os, p_id_servico, p_valor_cobrado);

    PERFORM fn_recalcula_total(p_id_os);
EXCEPTION
    WHEN unique_violation THEN
        RAISE EXCEPTION 'Este serviço já foi lançado nesta OS' USING ERRCODE = 'BL001';
END $$;

-- =====================================================================
-- PROCEDURE 3: lança uma peça na OS (o preço é o do catálogo na data; o trigger baixa o estoque)
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_adicionar_peca(
    p_id_os      INT,
    p_id_peca    INT,
    p_quantidade INT)
LANGUAGE plpgsql AS $$
DECLARE
    v_preco NUMERIC(10,2);
BEGIN
    IF p_quantidade IS NULL OR p_quantidade <= 0 THEN
        RAISE EXCEPTION 'A quantidade deve ser maior que zero' USING ERRCODE = 'BL001';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM ordem_servico WHERE id_os = p_id_os) THEN
        RAISE EXCEPTION 'OS não encontrada' USING ERRCODE = 'BL001';
    END IF;
    SELECT preco_venda INTO v_preco FROM peca WHERE id_peca = p_id_peca;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Peça não encontrada' USING ERRCODE = 'BL001';
    END IF;

    INSERT INTO item_peca (id_os, id_peca, quantidade, preco_unitario)
    VALUES (p_id_os, p_id_peca, p_quantidade, v_preco);       -- trigger valida a OS e baixa o estoque

    PERFORM fn_recalcula_total(p_id_os);
EXCEPTION
    WHEN unique_violation THEN
        RAISE EXCEPTION 'Esta peça já foi lançada nesta OS; ajuste a quantidade do item' USING ERRCODE = 'BL001';
END $$;

-- =====================================================================
-- PROCEDURE 4: inicia a execução da OS (A -> E)
--   RN-03: o mecânico não pode ter mais de 3 OS em execução ao mesmo tempo
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_iniciar_os(p_id_os INT)
LANGUAGE plpgsql AS $$
DECLARE
    v_status      CHAR(1);
    v_id_mecanico INT;
    v_ativo       BOOLEAN;
    v_em_execucao INT;
BEGIN
    SELECT status, id_mecanico INTO v_status, v_id_mecanico
      FROM ordem_servico WHERE id_os = p_id_os FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'OS não encontrada' USING ERRCODE = 'BL001';
    END IF;
    IF v_status <> 'A' THEN
        RAISE EXCEPTION 'Só é possível iniciar uma OS aberta (status atual: %)', v_status USING ERRCODE = 'BL001';
    END IF;

    -- trava o mecânico: duas OS dele iniciando ao mesmo tempo não furam o limite
    SELECT ativo INTO v_ativo FROM mecanico WHERE id_mecanico = v_id_mecanico FOR UPDATE;
    IF NOT v_ativo THEN
        RAISE EXCEPTION 'O mecânico responsável está inativo' USING ERRCODE = 'BL001';
    END IF;

    SELECT COUNT(*) INTO v_em_execucao
      FROM ordem_servico WHERE id_mecanico = v_id_mecanico AND status = 'E';
    IF v_em_execucao >= 3 THEN
        RAISE EXCEPTION 'O mecânico já está com % OS em execução (limite: 3)', v_em_execucao USING ERRCODE = 'BL001';
    END IF;

    UPDATE ordem_servico SET status = 'E' WHERE id_os = p_id_os;
END $$;

-- =====================================================================
-- PROCEDURE 5: conclui a OS (E -> C)
--   RN-05: só conclui OS em execução e com pelo menos 1 serviço
--   Fecha a garantia de cada serviço (data de hoje + garantia_dias) e devolve o valor total em p_valor_total.
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_concluir_os(
    p_id_os            INT,
    INOUT p_valor_total NUMERIC DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE v_status CHAR(1);
BEGIN
    SELECT status INTO v_status FROM ordem_servico WHERE id_os = p_id_os FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'OS não encontrada' USING ERRCODE = 'BL001';
    END IF;
    IF v_status <> 'E' THEN
        RAISE EXCEPTION 'Só é possível concluir uma OS em execução (status atual: %)', v_status USING ERRCODE = 'BL001';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM item_servico WHERE id_os = p_id_os) THEN
        RAISE EXCEPTION 'A OS precisa ter pelo menos um serviço para ser concluída' USING ERRCODE = 'BL001';
    END IF;

    UPDATE item_servico i
       SET garantia_ate = CURRENT_DATE + s.garantia_dias
      FROM servico s
     WHERE i.id_os = p_id_os AND s.id_servico = i.id_servico;

    p_valor_total := fn_recalcula_total(p_id_os);

    UPDATE ordem_servico SET status = 'C', data_conclusao = CURRENT_DATE WHERE id_os = p_id_os;
END $$;

-- =====================================================================
-- PROCEDURE 6: cancela a OS (A ou E -> X) e devolve ao estoque as peças já lançadas
-- Os itens ficam no histórico; o valor total da OS cancelada passa a 0,00.
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_cancelar_os(p_id_os INT)
LANGUAGE plpgsql AS $$
DECLARE v_status CHAR(1);
BEGIN
    SELECT status INTO v_status FROM ordem_servico WHERE id_os = p_id_os FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'OS não encontrada' USING ERRCODE = 'BL001';
    END IF;
    IF v_status NOT IN ('A','E') THEN
        RAISE EXCEPTION 'Só é possível cancelar uma OS aberta ou em execução (status atual: %)', v_status
              USING ERRCODE = 'BL001';
    END IF;

    UPDATE peca p
       SET estoque_atual = p.estoque_atual + t.qtd
      FROM (SELECT id_peca, SUM(quantidade) AS qtd
              FROM item_peca WHERE id_os = p_id_os GROUP BY id_peca) t
     WHERE p.id_peca = t.id_peca;

    UPDATE ordem_servico SET status = 'X', valor_total = 0 WHERE id_os = p_id_os;
END $$;
