-- 02_consultas
-- ---------------------------------------------------------------------
-- 2.1  Total vendido (quantidade e R$) por produto em fevereiro/2025
-- ---------------------------------------------------------------------
-- Premissas:
--  * valor da linha = qtde_vendida * valor_unitario (valor_unitario e o preco por unidade).
--  * Filtro de data em intervalo semiaberto [01/02, 01/03): pega o mes inteiro e usa indice.
--  * qtde_vendida (float8) e convertida para numeric antes da multiplicacao para o
--    total em R$ nao sofrer erro de ponto flutuante; o arredondamento so ocorre no final.
--  * Descricao vem de produtos_filial agregada por produto (o mesmo produto pode existir
--    em varias filiais; juntar direto multiplicaria as linhas de venda).
--  * "unidades" lista as unidades de medida usadas: mais de uma por produto indica
--    que a soma de quantidades mistura unidades (ver V08 em 04_validacao.sql).
--  * Devolucoes (qtde negativa), se existirem, entram como abatimento na soma.
SELECT
    v.produto_id                                              AS produto,
    COALESCE(pf.descricao, '(sem cadastro)')                  AS descricao,
    COUNT(*)                                                  AS linhas,
    SUM(v.qtde_vendida)                                       AS qtde_vendida,
    ROUND(SUM(v.qtde_vendida::numeric * v.valor_unitario), 2) AS valor_total_rs,
    STRING_AGG(DISTINCT v.unidade_medida, ',')                AS unidades
FROM public.venda v
LEFT JOIN (
    SELECT produto_id, MIN(descricao) AS descricao
    FROM public.produtos_filial
    GROUP BY produto_id
) pf ON pf.produto_id = v.produto_id
WHERE v.data_emissao >= DATE '2025-02-01'
  AND v.data_emissao <  DATE '2025-03-01'
GROUP BY v.produto_id, pf.descricao
ORDER BY valor_total_rs DESC, v.produto_id;


-- ---------------------------------------------------------------------
-- 2.2  Produtos requisitados e nao recebidos (itens com pendencia)
-- ---------------------------------------------------------------------
-- Interpretacao:
--  * "requisitado" = item de pedido_compra; "recebido" = entradas_mercadoria.
--  * Ligacao pedido -> entrada pelo campo ORDEM_COMPRA (regra do enunciado), junto
--    com produto_id, para nao misturar produtos diferentes da mesma ordem.
--  * As entradas sao somadas ANTES do join (CTE recebido), evitando duplicar linhas.
--  * Pendente = qtde_pedida - soma recebida. Lista so itens com pendente > 0:
--      situacao = 'NAO RECEBIDO'      -> nenhuma entrada para o item
--      situacao = 'RECEBIDO PARCIAL'  -> recebeu menos do que pediu
--  * Para ver so o que nao teve NENHUM recebimento, filtre situacao = 'NAO RECEBIDO'.
--  * Limitacao: se a mesma ordem_compra tiver duas linhas do mesmo produto (itens
--    diferentes), o total recebido do produto aparece nas duas (ver V15).
--  * Usa-se a soma real das entradas, e nao a coluna qtde_pendente do pedido, porque
--    essa coluna pode estar desatualizada (a divergencia e checada em V12/V13).
WITH recebido AS (
    SELECT ordem_compra, produto_id, SUM(qtde_recebida) AS qtde_recebida
    FROM public.entradas_mercadoria
    GROUP BY ordem_compra, produto_id
),
itens AS (
    SELECT
        pc.pedido_id, pc.item, pc.ordem_compra, pc.filial_id, pc.data_pedido,
        pc.produto_id, pc.descricao_produto,
        COALESCE(pc.qtde_pedida, 0)                           AS qtde_pedida,
        COALESCE(r.qtde_recebida, 0)                          AS qtde_recebida,
        COALESCE(pc.qtde_pedida, 0) - COALESCE(r.qtde_recebida, 0) AS qtde_pendente
    FROM public.pedido_compra pc
    LEFT JOIN recebido r
           ON r.ordem_compra = pc.ordem_compra
          AND r.produto_id   = pc.produto_id
)
SELECT
    produto_id, descricao_produto, pedido_id, item, ordem_compra, filial_id,
    data_pedido, qtde_pedida, qtde_recebida, qtde_pendente,
    CASE WHEN qtde_recebida = 0 THEN 'NAO RECEBIDO' ELSE 'RECEBIDO PARCIAL' END AS situacao
FROM itens
WHERE qtde_pendente > 0
ORDER BY produto_id, data_pedido, pedido_id, item;


-- ---------------------------------------------------------------------
-- 2.3  Mesma analise resumida por produto
-- ---------------------------------------------------------------------
WITH recebido AS (
    SELECT ordem_compra, produto_id, SUM(qtde_recebida) AS qtde_recebida
    FROM public.entradas_mercadoria
    GROUP BY ordem_compra, produto_id
),
itens AS (
    SELECT pc.produto_id,
           COALESCE(pc.qtde_pedida, 0)  AS qtde_pedida,
           COALESCE(r.qtde_recebida, 0) AS qtde_recebida
    FROM public.pedido_compra pc
    LEFT JOIN recebido r
           ON r.ordem_compra = pc.ordem_compra AND r.produto_id = pc.produto_id
)
SELECT produto_id,
       COUNT(*)                          AS itens_pendentes,
       SUM(qtde_pedida)                  AS qtde_requisitada,
       SUM(qtde_recebida)                AS qtde_recebida,
       SUM(qtde_pedida - qtde_recebida)  AS qtde_pendente
FROM itens
WHERE qtde_pedida > qtde_recebida
GROUP BY produto_id
ORDER BY qtde_pendente DESC;
