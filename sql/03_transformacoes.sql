-- =====================================================================
-- Parte 3 - Transformacoes de dados
-- =====================================================================
-- INTERPRETACAO DE "requisitados MAIS DE 10 VEZES NO PERIODO":
--  * Requisitado = o produto aparece em pedido_compra.
--  * Uma vez = um pedido distinto (COUNT DISTINCT pedido_id). "Mais de 10" = 11 ou mais.
--  * Periodo = da menor a maior data_pedido da tabela (CTE periodo). Para restringir,
--    troque por datas fixas, ex.: DATE '2025-02-01' e DATE '2025-02-28'.
--  * Alternativa: somar a quantidade (HAVING SUM(qtde_pedida) > 10). So o HAVING muda.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 3.1  PEDIDO_COMPRA: concatenacao + data DD/MM/YYYY + filtro > 10 requisicoes
--      Saida no formato do exemplo: Produto | Qtde Requisitada | Data Solicitacao
-- ---------------------------------------------------------------------
-- Descricao: usa descricao_produto quando houver; se vazia, usa o cadastro em
-- produtos_filial; se nao houver nenhuma, mostra so o produto_id.
-- Uma linha por produto e data (qtde somada), como no exemplo.
WITH periodo AS (
    SELECT MIN(data_pedido) AS dt_ini, MAX(data_pedido) AS dt_fim
    FROM public.pedido_compra
),
frequentes AS (
    SELECT pc.produto_id
    FROM public.pedido_compra pc
    CROSS JOIN periodo p
    WHERE pc.data_pedido BETWEEN p.dt_ini AND p.dt_fim
    GROUP BY pc.produto_id
    HAVING COUNT(DISTINCT pc.pedido_id) > 10
),
desc_cad AS (
    SELECT produto_id, MIN(descricao) AS descricao
    FROM public.produtos_filial
    GROUP BY produto_id
),
base AS (
    SELECT pc.produto_id,
           COALESCE(NULLIF(TRIM(pc.descricao_produto), ''), dc.descricao) AS descr,
           pc.data_pedido,
           pc.qtde_pedida
    FROM public.pedido_compra pc
    JOIN frequentes f        ON f.produto_id = pc.produto_id
    LEFT JOIN desc_cad dc    ON dc.produto_id = pc.produto_id
    CROSS JOIN periodo p
    WHERE pc.data_pedido BETWEEN p.dt_ini AND p.dt_fim
)
SELECT CONCAT_WS(' - ', produto_id, NULLIF(TRIM(MAX(descr)), '')) AS "Produto",
       SUM(qtde_pedida)                                           AS "Qtde Requisitada",
       TO_CHAR(data_pedido, 'DD/MM/YYYY')                         AS "Data Solicitação"
FROM base
GROUP BY produto_id, data_pedido
ORDER BY produto_id, data_pedido;


-- ---------------------------------------------------------------------
-- 3.2  VENDA: concatenacao + data DD/MM/YYYY + filtro > 10 vendas no periodo
-- ---------------------------------------------------------------------
-- venda nao tem descricao: vem de produtos_filial. "Vez" = venda distinta
-- (filial_id, venda_id).
WITH periodo AS (
    SELECT MIN(data_emissao) AS dt_ini, MAX(data_emissao) AS dt_fim
    FROM public.venda
),
frequentes AS (
    SELECT v.produto_id
    FROM public.venda v
    CROSS JOIN periodo p
    WHERE v.data_emissao BETWEEN p.dt_ini AND p.dt_fim
    GROUP BY v.produto_id
    HAVING COUNT(DISTINCT (v.filial_id, v.venda_id)) > 10
),
desc_cad AS (
    SELECT produto_id, MIN(descricao) AS descricao
    FROM public.produtos_filial
    GROUP BY produto_id
)
SELECT CONCAT_WS(' - ', v.produto_id, NULLIF(TRIM(MAX(dc.descricao)), '')) AS "Produto",
       SUM(v.qtde_vendida)                                                 AS "Qtde Vendida",
       TO_CHAR(v.data_emissao, 'DD/MM/YYYY')                               AS "Data Emissão"
FROM public.venda v
JOIN frequentes f     ON f.produto_id = v.produto_id
LEFT JOIN desc_cad dc ON dc.produto_id = v.produto_id
CROSS JOIN periodo p
WHERE v.data_emissao BETWEEN p.dt_ini AND p.dt_fim
GROUP BY v.produto_id, v.data_emissao
ORDER BY v.produto_id, v.data_emissao;


-- ---------------------------------------------------------------------
-- 3.3  PRODUTOS_FILIAL: concatenacao + filtro (produtos com > 10 requisicoes)
-- ---------------------------------------------------------------------
WITH periodo AS (
    SELECT MIN(data_pedido) AS dt_ini, MAX(data_pedido) AS dt_fim
    FROM public.pedido_compra
),
frequentes AS (
    SELECT pc.produto_id
    FROM public.pedido_compra pc
    CROSS JOIN periodo p
    WHERE pc.data_pedido BETWEEN p.dt_ini AND p.dt_fim
    GROUP BY pc.produto_id
    HAVING COUNT(DISTINCT pc.pedido_id) > 10
)
SELECT CONCAT_WS(' - ', pf.produto_id, NULLIF(TRIM(pf.descricao), '')) AS "Produto",
       pf.filial_id, pf.estoque, pf.preco_compra, pf.preco_venda, pf.idfornecedor
FROM public.produtos_filial pf
WHERE pf.produto_id IN (SELECT produto_id FROM frequentes)
ORDER BY pf.produto_id, pf.filial_id;


-- ---------------------------------------------------------------------
-- 3.4  TRIGGER: gera idfornecedor numerico automatico em produtos_filial
-- ---------------------------------------------------------------------

CREATE SEQUENCE IF NOT EXISTS public.seq_idfornecedor;

SELECT setval('public.seq_idfornecedor',
              GREATEST(COALESCE((SELECT MAX(idfornecedor) FROM public.fornecedor), 0),
                       COALESCE((SELECT MAX(idfornecedor) FROM public.produtos_filial), 0)) + 1,
              false);

ALTER TABLE public.produtos_filial DROP CONSTRAINT IF EXISTS fk_prod_forn;
ALTER TABLE public.produtos_filial
    ADD CONSTRAINT fk_prod_forn FOREIGN KEY (idfornecedor)
    REFERENCES public.fornecedor (idfornecedor) NOT VALID;

CREATE OR REPLACE FUNCTION public.fn_gera_idfornecedor()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.idfornecedor IS NULL THEN
        NEW.idfornecedor := nextval('public.seq_idfornecedor');
        INSERT INTO public.fornecedor (idfornecedor, razao_social)
        VALUES (NEW.idfornecedor, 'FORNECEDOR A CADASTRAR ' || NEW.idfornecedor);
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_produtos_filial_idfornecedor ON public.produtos_filial;
CREATE TRIGGER trg_produtos_filial_idfornecedor
    BEFORE INSERT ON public.produtos_filial
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_gera_idfornecedor();

