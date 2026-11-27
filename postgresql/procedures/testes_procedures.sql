-- =====================================================================
-- Testes das procedures e do trigger (rode depois de 01, 02 e procedures.sql, em banco com a carga original)
-- Tudo o que o teste faz no banco é DESFEITO no final (sub-bloco com exceção proposital),
-- então o script pode ser rodado quantas vezes quiser. O resultado sai na aba "Messages" (pgAdmin) ou no terminal.
-- Cada linha: OK ou FALHOU | teste | esperado | obtido.  A linha final diz quantos falharam (deve ser 0).
-- Obs.: os ids (identity) consumidos pelo teste não voltam; novas OS depois do teste terão ids com "buracos".
-- =====================================================================

-- auxiliar de formatação (vive só nesta sessão)
CREATE OR REPLACE FUNCTION pg_temp.t(p_teste TEXT, p_esperado TEXT, p_obtido TEXT) RETURNS TEXT
LANGUAGE sql AS $$
    SELECT E'\n' || CASE WHEN strpos(p_obtido, p_esperado) > 0 THEN 'OK     ' ELSE 'FALHOU ' END
           || '| ' || p_teste || ' | esperado: ' || p_esperado || ' | obtido: ' || COALESCE(p_obtido, 'NULL');
$$;

DO $$
DECLARE
    v_res   TEXT := '';
    v_os    INT;      -- veículo 9 (Renegade), mecânico 2 (Tiago)
    v_os7   INT;      -- veículo 7 (HB20 do cliente com 5 OS concluídas)
    v_os5   INT;      -- veículo 5 (Corolla), mecânico 3
    v_os1   INT;      -- veículo 1 (Argo), mecânico 1 (Roberto, já com 2 OS em execução)
    v_os6   INT;      -- veículo 6 (Civic), mecânico 1
    v_dummy INT;
    v_val   NUMERIC;
    v_falhas INT;
BEGIN
  BEGIN  -- sub-bloco: o que acontece aqui dentro é desfeito no final
    -- ---------- sp_abrir_os ----------
    CALL sp_abrir_os(9, 2, 79500, v_os);
    v_res := v_res || pg_temp.t('T01 abrir OS: status inicial', 'A', (SELECT status FROM ordem_servico WHERE id_os = v_os)::TEXT);
    v_res := v_res || pg_temp.t('T02 abrir OS: atualiza km do veículo', '79500', (SELECT km_atual FROM veiculo WHERE id_veiculo = 9)::TEXT);

    BEGIN
        CALL sp_abrir_os(3, 2, 30000, v_dummy);
        v_res := v_res || pg_temp.t('T03 km menor que a atual', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T03 km menor que a atual', 'BL001: A quilometragem', SQLSTATE || ': ' || SQLERRM);
    END;

    BEGIN
        CALL sp_abrir_os(3, 4, 38500, v_dummy);
        v_res := v_res || pg_temp.t('T04 mecânico inativo', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T04 mecânico inativo', 'BL001: Mecânico não encontrado ou inativo', SQLSTATE || ': ' || SQLERRM);
    END;

    BEGIN
        CALL sp_abrir_os(9, 2, 80000, v_dummy);
        v_res := v_res || pg_temp.t('T05 veículo com OS em andamento', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T05 veículo com OS em andamento', 'BL001: O veículo já possui', SQLSTATE || ': ' || SQLERRM);
    END;

    -- ---------- sp_adicionar_servico (RN-01 e RN-04) ----------
    CALL sp_adicionar_servico(v_os, 3, v_val);
    v_res := v_res || pg_temp.t('T06 RN-01 retorno em garantia cobra 0,00', '0.00', ROUND(v_val, 2)::TEXT);
    CALL sp_adicionar_servico(v_os, 8, v_val);
    v_res := v_res || pg_temp.t('T07 serviço normal cobra o valor cheio', '320.00', ROUND(v_val, 2)::TEXT);

    BEGIN
        CALL sp_adicionar_servico(v_os, 8, v_val);
        v_res := v_res || pg_temp.t('T08 serviço repetido na OS', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T08 serviço repetido na OS', 'BL001: Este serviço já foi lançado', SQLSTATE || ': ' || SQLERRM);
    END;

    CALL sp_abrir_os(7, 3, 21500, v_os7);
    CALL sp_adicionar_servico(v_os7, 2, v_val);
    v_res := v_res || pg_temp.t('T09 RN-04 desconto de 10% (150,00 -> 135,00)', '135.00', ROUND(v_val, 2)::TEXT);

    -- ---------- sp_adicionar_peca + trigger (RN-02) ----------
    CALL sp_adicionar_peca(v_os, 7, 2);
    v_res := v_res || pg_temp.t('T10 trigger baixa o estoque (2 -> 0)', '0', (SELECT estoque_atual FROM peca WHERE id_peca = 7)::TEXT);

    BEGIN
        CALL sp_adicionar_peca(v_os7, 7, 1);
        v_res := v_res || pg_temp.t('T11 estoque insuficiente', 'BL002', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T11 estoque insuficiente', 'BL002: Estoque insuficiente', SQLSTATE || ': ' || SQLERRM);
    END;

    v_res := v_res || pg_temp.t('T12 valor_total = serviços + peças (0 + 320 + 2x210)', '740.00', (SELECT valor_total FROM ordem_servico WHERE id_os = v_os)::TEXT);

    -- ---------- sp_iniciar_os (RN-03) ----------
    CALL sp_abrir_os(1, 1, 46000, v_os1);
    CALL sp_iniciar_os(v_os1);
    v_res := v_res || pg_temp.t('T13 3ª OS em execução do mecânico é aceita', 'E', (SELECT status FROM ordem_servico WHERE id_os = v_os1)::TEXT);

    CALL sp_abrir_os(6, 1, 150500, v_os6);
    BEGIN
        CALL sp_iniciar_os(v_os6);
        v_res := v_res || pg_temp.t('T14 RN-03 4ª OS em execução', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T14 RN-03 4ª OS em execução', 'BL001: O mecânico já está com 3 OS', SQLSTATE || ': ' || SQLERRM);
    END;

    -- ---------- sp_concluir_os (RN-05) ----------
    BEGIN
        CALL sp_concluir_os(v_os, v_val);          -- ainda está em A
        v_res := v_res || pg_temp.t('T15 concluir OS que não está em execução', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T15 concluir OS que não está em execução', 'BL001: Só é possível concluir uma OS em execução', SQLSTATE || ': ' || SQLERRM);
    END;

    CALL sp_abrir_os(5, 3, 67500, v_os5);
    CALL sp_iniciar_os(v_os5);
    BEGIN
        CALL sp_concluir_os(v_os5, v_val);         -- em E, mas sem serviço
        v_res := v_res || pg_temp.t('T16 RN-05 concluir OS sem serviço', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T16 RN-05 concluir OS sem serviço', 'BL001: A OS precisa ter pelo menos um serviço', SQLSTATE || ': ' || SQLERRM);
    END;

    CALL sp_iniciar_os(v_os);
    CALL sp_concluir_os(v_os, v_val);
    v_res := v_res || pg_temp.t('T17 concluir OS: status final', 'C', (SELECT status FROM ordem_servico WHERE id_os = v_os)::TEXT);
    v_res := v_res || pg_temp.t('T18 concluir OS: valor total devolvido', '740.00', ROUND(v_val, 2)::TEXT);
    v_res := v_res || pg_temp.t('T19 concluir OS: garantia = hoje + 90 dias', '90',
              (SELECT (garantia_ate - CURRENT_DATE) FROM item_servico WHERE id_os = v_os AND id_servico = 8)::TEXT);

    BEGIN
        CALL sp_adicionar_peca(v_os, 1, 1);        -- OS já concluída
        v_res := v_res || pg_temp.t('T20 lançar peça em OS concluída', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T20 lançar peça em OS concluída', 'BL001: Peças só podem ser lançadas', SQLSTATE || ': ' || SQLERRM);
    END;

    -- ---------- sp_cancelar_os ----------
    CALL sp_adicionar_peca(v_os7, 1, 3);
    v_res := v_res || pg_temp.t('T21 peça lançada baixa o estoque (30 -> 27)', '27', (SELECT estoque_atual FROM peca WHERE id_peca = 1)::TEXT);
    CALL sp_cancelar_os(v_os7);
    v_res := v_res || pg_temp.t('T22 cancelar OS devolve a peça ao estoque (27 -> 30)', '30', (SELECT estoque_atual FROM peca WHERE id_peca = 1)::TEXT);
    v_res := v_res || pg_temp.t('T23 cancelar OS: status e valor', 'X / 0.00',
              (SELECT status || ' / ' || valor_total::TEXT FROM ordem_servico WHERE id_os = v_os7));

    BEGIN
        CALL sp_cancelar_os(v_os7);
        v_res := v_res || pg_temp.t('T24 cancelar OS já cancelada', 'BL001', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T24 cancelar OS já cancelada', 'BL001: Só é possível cancelar', SQLSTATE || ': ' || SQLERRM);
    END;

    -- ---------- defesa final do banco (CHECK) ----------
    BEGIN
        UPDATE peca SET estoque_atual = -1 WHERE id_peca = 1;
        v_res := v_res || pg_temp.t('T25 CHECK impede estoque negativo', 'ck_peca_estoque', 'SEM ERRO');
    EXCEPTION WHEN OTHERS THEN
        v_res := v_res || pg_temp.t('T25 CHECK impede estoque negativo', 'ck_peca_estoque', SQLSTATE || ': ' || SQLERRM);
    END;

    RAISE EXCEPTION 'fim dos testes' USING ERRCODE = 'BL999';   -- desfaz tudo o que o sub-bloco fez
  EXCEPTION WHEN SQLSTATE 'BL999' THEN
    NULL;
  END;

  v_falhas := (length(v_res) - length(replace(v_res, 'FALHOU', ''))) / length('FALHOU');
  RAISE NOTICE E'RESULTADO DOS TESTES%', v_res;
  RAISE NOTICE 'RESUMO: % teste(s) com falha (o esperado é 0). Alterações do teste desfeitas.', v_falhas;
END $$;
