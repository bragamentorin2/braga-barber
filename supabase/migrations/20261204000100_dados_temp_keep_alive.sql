CREATE TABLE IF NOT EXISTS public.dados_temp (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ciclo_numero INTEGER NOT NULL DEFAULT 1,
    dia_ciclo SMALLINT NOT NULL CHECK (dia_ciclo BETWEEN 1 AND 6),
    referencia TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'ativo',
    payload JSONB NOT NULL DEFAULT '{}'::jsonb,
    data_referencia DATE NOT NULL,
    criado_em TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_dados_temp_data_referencia
    ON public.dados_temp (data_referencia);

ALTER TABLE public.dados_temp ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.dados_temp FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.dados_temp TO service_role;

CREATE OR REPLACE FUNCTION public.executar_ciclo_keepalive()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_hoje DATE;
    v_ciclo INTEGER;
    v_linhas_hoje INTEGER;
    v_ultimo_id_hoje BIGINT;
    v_total_linhas INTEGER;
    v_dias_distintos INTEGER;
    v_dia_ciclo SMALLINT;
BEGIN
    v_hoje := (timezone('America/Sao_Paulo', now()))::date;
    v_ciclo := GREATEST(((v_hoje - DATE '2026-01-01') / 6) + 1, 1);

    SELECT COUNT(*), MAX(id)
    INTO v_linhas_hoje, v_ultimo_id_hoje
    FROM public.dados_temp
    WHERE data_referencia = v_hoje;

    IF v_linhas_hoje > 0 THEN
        UPDATE public.dados_temp
        SET payload = payload || jsonb_build_object('ultimo_heartbeat', now())
        WHERE id = v_ultimo_id_hoje;

        RETURN jsonb_build_object(
            'ok', true,
            'acao', 'heartbeat_mesmo_dia',
            'data', v_hoje,
            'linhas_hoje', v_linhas_hoje
        );
    END IF;

    SELECT COUNT(*), COUNT(DISTINCT data_referencia)
    INTO v_total_linhas, v_dias_distintos
    FROM public.dados_temp;

    IF v_total_linhas >= 10 OR v_dias_distintos >= 5 THEN
        DELETE FROM public.dados_temp;

        RETURN jsonb_build_object(
            'ok', true,
            'acao', 'limpeza_sexto_dia',
            'linhas_removidas', v_total_linhas,
            'data', v_hoje
        );
    END IF;

    v_dia_ciclo := LEAST(v_dias_distintos + 1, 5);

    INSERT INTO public.dados_temp (
        ciclo_numero,
        dia_ciclo,
        referencia,
        status,
        payload,
        data_referencia
    )
    VALUES
        (
            v_ciclo,
            v_dia_ciclo,
            format('ciclo-%s-dia-%s-lote-1', v_ciclo, v_dia_ciclo),
            'ativo',
            jsonb_build_object('origem', 'keep_alive_api', 'lote', 1, 'executado_em', now()),
            v_hoje
        ),
        (
            v_ciclo,
            v_dia_ciclo,
            format('ciclo-%s-dia-%s-lote-2', v_ciclo, v_dia_ciclo),
            'ativo',
            jsonb_build_object('origem', 'keep_alive_api', 'lote', 2, 'executado_em', now()),
            v_hoje
        );

    RETURN jsonb_build_object(
        'ok', true,
        'acao', 'inserido_par_diario',
        'ciclo_numero', v_ciclo,
        'dia_ciclo', v_dia_ciclo,
        'total_linhas', v_total_linhas + 2,
        'data', v_hoje
    );
END;
$$;

REVOKE ALL ON FUNCTION public.executar_ciclo_keepalive() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.executar_ciclo_keepalive() TO service_role;

SELECT public.executar_ciclo_keepalive();
