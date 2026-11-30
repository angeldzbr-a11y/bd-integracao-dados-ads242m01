-- 04_validacao
-- ======================= A. CONCILIACAO DE TOTAIS ====================

-- V01 Linhas por tabela (comparar com a planilha e com o relatorio do cliente)
SELECT 'fornecedor' AS tabela, COUNT(*) AS linhas FROM public.fornecedor
UNION ALL SELECT 'produtos_filial',     COUNT(*) FROM public.produtos_filial
UNION ALL SELECT 'pedido_compra',       COUNT(*) FROM public.pedido_compra
UNION ALL SELECT 'entradas_mercadoria', COUNT(*) FROM public.entradas_mercadoria
UNION ALL SELECT 'venda',               COUNT(*) FROM public.venda;

-- V02 Totais de vendas de fev/2025 por filial (+ linha de total geral)
SELECT filial_id,
       COUNT(*)                                          AS linhas,
       COUNT(DISTINCT venda_id)                          AS vendas,
       SUM(qtde_vendida)                                 AS qtde_total,
       ROUND(SUM(qtde_vendida::numeric * valor_unitario), 2) AS valor_total_rs,
       MIN(data_emissao) AS primeira_data, MAX(data_emissao) AS ultima_data
FROM public.venda
WHERE data_emissao >= DATE '2025-02-01' AND data_emissao < DATE '2025-03-01'
GROUP BY ROLLUP (filial_id)
ORDER BY filial_id;

-- V03 Totais por dia (o cliente confere contra o fechamento diario dele)
SELECT data_emissao, COUNT(*) AS linhas,
       SUM(qtde_vendida) AS qtde,
       ROUND(SUM(qtde_vendida::numeric * valor_unitario), 2) AS valor_rs
FROM public.venda
WHERE data_emissao >= DATE '2025-02-01' AND data_emissao < DATE '2025-03-01'
GROUP BY data_emissao ORDER BY data_emissao;

-- V03b Dias de fevereiro SEM nenhuma venda
SELECT d::date AS dia_sem_venda
FROM generate_series(DATE '2025-02-01', DATE '2025-02-28', INTERVAL '1 day') d
WHERE NOT EXISTS (SELECT 1 FROM public.venda v WHERE v.data_emissao = d::date);

-- V03c Checksum por dia: o mesmo calculo sobre a origem deve dar o mesmo hash
SELECT data_emissao, COUNT(*) AS linhas,
       md5(string_agg(CONCAT_WS('|', filial_id, venda_id, produto_id, item, horariomov,
                                qtde_vendida, valor_unitario),
                      ',' ORDER BY filial_id, venda_id, produto_id, item, horariomov)) AS hash_dia
FROM public.venda
WHERE data_emissao >= DATE '2025-02-01' AND data_emissao < DATE '2025-03-01'
GROUP BY data_emissao ORDER BY data_emissao;

-- V03d Total por produto (mesmo resultado de 2.1; base da conciliacao com o ERP)
SELECT produto_id, SUM(qtde_vendida) AS qtde,
       ROUND(SUM(qtde_vendida::numeric * valor_unitario), 2) AS valor_rs
FROM public.venda
WHERE data_emissao >= DATE '2025-02-01' AND data_emissao < DATE '2025-03-01'
GROUP BY produto_id ORDER BY valor_rs DESC;

-- ======================= B. QUALIDADE: VENDAS ========================

-- V04 Distribuicao de vendas por mes (revela datas fora do esperado: 1900, 2205, mes errado)
SELECT date_trunc('month', data_emissao)::date AS mes, COUNT(*) AS linhas
FROM public.venda GROUP BY 1 ORDER BY 1;

-- V05 Possiveis duplicidades: mesma venda/produto/item/qtde/valor, so muda o horario
SELECT filial_id, venda_id, data_emissao, produto_id, item, qtde_vendida, valor_unitario,
       COUNT(*) AS ocorrencias, ARRAY_AGG(horariomov ORDER BY horariomov) AS horarios
FROM public.venda
GROUP BY filial_id, venda_id, data_emissao, produto_id, item, qtde_vendida, valor_unitario
HAVING COUNT(*) > 1;

-- V06 Quantidade nula/zero/negativa ou valor unitario zero/negativo (fev/2025)
SELECT * FROM public.venda
WHERE data_emissao >= DATE '2025-02-01' AND data_emissao < DATE '2025-03-01'
  AND (qtde_vendida IS NULL OR qtde_vendida <= 0 OR valor_unitario <= 0);

-- V07 Outliers de preco e quantidade (> 5x ou < 1/5 da mediana do produto; qtde > 10x)
WITH med AS (
    SELECT produto_id,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY valor_unitario) AS med_preco,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY qtde_vendida)   AS med_qtde
    FROM public.venda
    WHERE valor_unitario > 0 AND qtde_vendida > 0
    GROUP BY produto_id
)
SELECT v.venda_id, v.filial_id, v.data_emissao, v.produto_id, v.qtde_vendida, v.valor_unitario,
       m.med_preco, m.med_qtde
FROM public.venda v
JOIN med m ON m.produto_id = v.produto_id
WHERE v.data_emissao >= DATE '2025-02-01' AND v.data_emissao < DATE '2025-03-01'
  AND (v.valor_unitario > 5 * m.med_preco OR v.valor_unitario < m.med_preco / 5
       OR v.qtde_vendida > 10 * m.med_qtde);

-- V08 Unidade de medida: produtos com mais de uma unidade, e linhas sem unidade
SELECT produto_id, ARRAY_AGG(DISTINCT unidade_medida) AS unidades
FROM public.venda
GROUP BY produto_id
HAVING COUNT(DISTINCT unidade_medida) > 1;

SELECT COUNT(*) AS vendas_sem_unidade
FROM public.venda WHERE unidade_medida IS NULL OR TRIM(unidade_medida) = '';

-- V09 Horario fora do formato HH:MM:SS valido
SELECT venda_id, filial_id, data_emissao, horariomov
FROM public.venda
WHERE horariomov !~ '^([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$';

-- V18 Preco vendido x preco de venda do cadastro (diferenca > 10%, fev/2025)
SELECT v.venda_id, v.filial_id, v.produto_id, v.valor_unitario, pf.preco_venda,
       ROUND((100 * (v.valor_unitario - pf.preco_venda) / NULLIF(pf.preco_venda, 0))::numeric, 1) AS dif_pct
FROM public.venda v
JOIN public.produtos_filial pf ON pf.filial_id = v.filial_id AND pf.produto_id = v.produto_id
WHERE v.data_emissao >= DATE '2025-02-01' AND v.data_emissao < DATE '2025-03-01'
  AND ABS(v.valor_unitario - pf.preco_venda) > 0.10 * NULLIF(pf.preco_venda, 0);

-- ======================= C. INTEGRIDADE ENTRE TABELAS ================

-- V10a Produtos vendidos sem cadastro em produtos_filial (fev/2025)
SELECT DISTINCT v.filial_id, v.produto_id
FROM public.venda v
LEFT JOIN public.produtos_filial pf ON pf.filial_id = v.filial_id AND pf.produto_id = v.produto_id
WHERE pf.produto_id IS NULL
  AND v.data_emissao >= DATE '2025-02-01' AND v.data_emissao < DATE '2025-03-01';

-- V10b Produtos de pedido de compra sem cadastro
SELECT DISTINCT pc.filial_id, pc.produto_id
FROM public.pedido_compra pc
LEFT JOIN public.produtos_filial pf ON pf.filial_id = pc.filial_id AND pf.produto_id = pc.produto_id
WHERE pf.produto_id IS NULL;

-- V10c Entradas sem pedido correspondente (ordem_compra + produto)
SELECT e.*
FROM public.entradas_mercadoria e
WHERE NOT EXISTS (SELECT 1 FROM public.pedido_compra pc
                  WHERE pc.ordem_compra = e.ordem_compra AND pc.produto_id = e.produto_id);

-- V10d Fornecedores referenciados que nao existem em fornecedor
SELECT 'pedido_compra' AS origem, pc.fornecedor_id AS idfornecedor, COUNT(*) AS linhas
FROM public.pedido_compra pc
LEFT JOIN public.fornecedor f ON f.idfornecedor = pc.fornecedor_id
WHERE pc.fornecedor_id IS NOT NULL AND f.idfornecedor IS NULL
GROUP BY pc.fornecedor_id
UNION ALL
SELECT 'produtos_filial', pf.idfornecedor, COUNT(*)
FROM public.produtos_filial pf
LEFT JOIN public.fornecedor f ON f.idfornecedor = pf.idfornecedor
WHERE pf.idfornecedor IS NOT NULL AND f.idfornecedor IS NULL
GROUP BY pf.idfornecedor;

-- V11 Codigos de produto mal formatados / equivalentes com zeros a esquerda
CREATE OR REPLACE TEMP VIEW v_ids AS
    SELECT 'venda' AS tab, produto_id FROM public.venda
    UNION ALL SELECT 'pedido_compra',       produto_id FROM public.pedido_compra
    UNION ALL SELECT 'entradas_mercadoria', produto_id FROM public.entradas_mercadoria
    UNION ALL SELECT 'produtos_filial',     produto_id FROM public.produtos_filial;

SELECT tab, produto_id, COUNT(*) AS linhas
FROM v_ids
WHERE produto_id !~ '^[A-Za-z0-9._-]+$' OR LOWER(produto_id) IN ('nan', 'none', 'null', '0')
GROUP BY tab, produto_id;

SELECT LTRIM(produto_id, '0') AS chave, ARRAY_AGG(DISTINCT produto_id) AS variantes
FROM v_ids
GROUP BY 1
HAVING COUNT(DISTINCT produto_id) > 1;

-- ======================= D. COMPRAS E RECEBIMENTO ====================

-- V12 Pedido de compra: inconsistencias internas
SELECT * FROM (
    SELECT pedido_id, item, produto_id, ordem_compra, data_pedido, data_entrega,
           qtde_pedida, qtde_entregue, qtde_pendente, preco_compra,
           CASE
             WHEN qtde_pedida IS NULL OR qtde_pedida <= 0              THEN 'qtde_pedida nula/<=0'
             WHEN qtde_entregue > qtde_pedida                          THEN 'entregue > pedida'
             WHEN ABS(qtde_pendente - (qtde_pedida - qtde_entregue)) > 0.0001
                                                                       THEN 'pendente diverge de pedida - entregue'
             WHEN data_pedido IS NULL                                  THEN 'data_pedido nula'
             WHEN data_entrega < data_pedido                           THEN 'entrega antes do pedido'
             WHEN COALESCE(preco_compra, 0) <= 0                       THEN 'preco_compra nulo/zero'
           END AS problema
    FROM public.pedido_compra
) t WHERE problema IS NOT NULL;

-- V13 qtde_entregue do pedido x soma realmente recebida nas entradas
WITH rec AS (
    SELECT ordem_compra, produto_id, SUM(qtde_recebida) AS recebido
    FROM public.entradas_mercadoria GROUP BY ordem_compra, produto_id
)
SELECT pc.pedido_id, pc.item, pc.ordem_compra, pc.produto_id,
       pc.qtde_entregue AS entregue_no_pedido, COALESCE(r.recebido, 0) AS recebido_nas_entradas
FROM public.pedido_compra pc
LEFT JOIN rec r ON r.ordem_compra = pc.ordem_compra AND r.produto_id = pc.produto_id
WHERE ABS(pc.qtde_entregue - COALESCE(r.recebido, 0)) > 0.0001;

-- V14a Entradas: quantidade, custo, data ou vinculo invalidos
SELECT * FROM (
    SELECT nro_nfe, ordem_compra, item, produto_id, data_entrada, qtde_recebida, custo_unitario,
           CASE
             WHEN qtde_recebida IS NULL OR qtde_recebida <= 0 THEN 'qtde_recebida nula/<=0'
             WHEN custo_unitario <= 0                         THEN 'custo_unitario zero/negativo'
             WHEN data_entrada IS NULL                        THEN 'data_entrada nula'
             WHEN ordem_compra = 0                            THEN 'ordem_compra = 0 (sem vinculo)'
           END AS problema
    FROM public.entradas_mercadoria
) t WHERE problema IS NOT NULL;

-- V14b Recebido acima do pedido
WITH rec AS (
    SELECT ordem_compra, produto_id, SUM(qtde_recebida) AS recebido
    FROM public.entradas_mercadoria GROUP BY ordem_compra, produto_id
)
SELECT pc.ordem_compra, pc.produto_id, pc.qtde_pedida, r.recebido
FROM public.pedido_compra pc
JOIN rec r ON r.ordem_compra = pc.ordem_compra AND r.produto_id = pc.produto_id
WHERE r.recebido > pc.qtde_pedida;

-- V14c Mesma NF lancada mais de uma vez (mesmo produto, qtde e custo, ordens diferentes)
SELECT nro_nfe, produto_id, qtde_recebida, custo_unitario,
       COUNT(*) AS ocorrencias, ARRAY_AGG(ordem_compra) AS ordens
FROM public.entradas_mercadoria
GROUP BY nro_nfe, produto_id, qtde_recebida, custo_unitario
HAVING COUNT(*) > 1;

-- V15 ordem_compra ambigua: usada por mais de um pedido, ou igual a 0 (valor padrao)
SELECT ordem_compra, COUNT(DISTINCT pedido_id) AS pedidos, COUNT(*) AS linhas
FROM public.pedido_compra
GROUP BY ordem_compra
HAVING COUNT(DISTINCT pedido_id) > 1 OR ordem_compra = 0;

-- ======================= E. CADASTROS ================================

-- V16 Produtos: estoque negativo, precos zerados, margem negativa, descricao vazia, sem fornecedor
SELECT * FROM (
    SELECT filial_id, produto_id, descricao, estoque, preco_compra, preco_venda, idfornecedor,
           CASE
             WHEN estoque < 0                              THEN 'estoque negativo'
             WHEN TRIM(descricao) = ''                     THEN 'descricao vazia'
             WHEN preco_venda <= 0 OR preco_compra <= 0    THEN 'preco zerado'
             WHEN preco_venda < preco_compra               THEN 'preco_venda < preco_compra'
             WHEN idfornecedor IS NULL                     THEN 'sem fornecedor'
           END AS problema
    FROM public.produtos_filial
) t WHERE problema IS NOT NULL;

-- V17 Mesma descricao divergente: entre filiais, ou entre pedido_compra e cadastro
SELECT produto_id, ARRAY_AGG(DISTINCT descricao) AS descricoes
FROM public.produtos_filial
GROUP BY produto_id
HAVING COUNT(DISTINCT descricao) > 1;

SELECT DISTINCT pc.produto_id, pc.descricao_produto, pf.descricao AS descricao_cadastro
FROM public.pedido_compra pc
JOIN public.produtos_filial pf ON pf.produto_id = pc.produto_id
WHERE pc.descricao_produto IS NOT NULL
  AND UPPER(TRIM(pc.descricao_produto)) <> UPPER(TRIM(pf.descricao));

-- V19 Fornecedores com razao social repetida
SELECT UPPER(TRIM(razao_social)) AS razao, ARRAY_AGG(idfornecedor) AS ids
FROM public.fornecedor
GROUP BY 1 HAVING COUNT(*) > 1;
