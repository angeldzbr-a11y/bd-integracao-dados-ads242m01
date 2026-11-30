-- DDL corrigido para PostgreSQL.

CREATE TABLE public.fornecedor (
    idfornecedor  integer      NOT NULL,
    razao_social  varchar(255) NOT NULL,
    CONSTRAINT fornecedor_pkey PRIMARY KEY (idfornecedor)
);

CREATE TABLE public.produtos_filial (
    filial_id      integer          NOT NULL,
    produto_id     varchar(25)      NOT NULL,
    descricao      varchar(255)     NOT NULL,
    estoque        double precision NOT NULL DEFAULT 0,
    preco_unitario double precision NOT NULL DEFAULT 0,
    preco_compra   double precision NOT NULL DEFAULT 0,
    preco_venda    double precision NOT NULL DEFAULT 0,
    idfornecedor   integer          NULL,
    CONSTRAINT produtos_filial_pkey PRIMARY KEY (filial_id, produto_id)
);

CREATE TABLE public.venda (
    venda_id       bigint        NOT NULL,
    data_emissao   date          NOT NULL,
    horariomov     varchar(8)    NOT NULL DEFAULT '00:00:00',
    produto_id     varchar(25)   NOT NULL DEFAULT '',
    qtde_vendida   double precision NULL,
    valor_unitario numeric(12,4) NOT NULL DEFAULT 0,
    filial_id      bigint        NOT NULL DEFAULT 1,
    item           integer       NOT NULL DEFAULT 0,
    unidade_medida varchar(3)    NULL,
    CONSTRAINT pk_venda PRIMARY KEY (filial_id, venda_id, data_emissao, produto_id, item, horariomov)
);

CREATE TABLE public.pedido_compra (
    pedido_id         bigint           NOT NULL DEFAULT 0,
    data_pedido       date             NULL,
    item              integer          NOT NULL DEFAULT 0,
    produto_id        varchar(25)      NOT NULL DEFAULT '0',
    descricao_produto varchar(255)     NULL,
    ordem_compra      bigint           NOT NULL DEFAULT 0,
    qtde_pedida       double precision NULL,
    filial_id         integer          NULL,
    data_entrega      date             NULL,
    qtde_entregue     double precision NOT NULL DEFAULT 0,
    qtde_pendente     double precision NOT NULL DEFAULT 0,
    preco_compra      double precision NULL DEFAULT 0,
    fornecedor_id     integer          NULL,
    CONSTRAINT pedido_compra_pkey PRIMARY KEY (pedido_id, produto_id, item)
);
CREATE INDEX idx_pedido_compra_ordem ON public.pedido_compra (ordem_compra);

CREATE TABLE public.entradas_mercadoria (
    data_entrada      date             NULL,
    nro_nfe           varchar(255)     NOT NULL,
    item              integer          NOT NULL DEFAULT 0,
    produto_id        varchar(25)      NOT NULL DEFAULT '0',
    descricao_produto varchar(255)     NULL,
    qtde_recebida     double precision NULL,
    filial_id         integer          NULL,
    custo_unitario    numeric(12,4)    NOT NULL DEFAULT 0,
    ordem_compra      bigint           NOT NULL,   -- faltava no enunciado
    CONSTRAINT entradas_mercadoria_pkey PRIMARY KEY (ordem_compra, item, produto_id, nro_nfe)
);

-- FKs: aplicar DEPOIS da importacao e da checagem de orfaos (ver docs/parte1_importacao.md)
-- ALTER TABLE public.produtos_filial ADD CONSTRAINT fk_prod_forn
--     FOREIGN KEY (idfornecedor) REFERENCES public.fornecedor (idfornecedor) NOT VALID;
-- ALTER TABLE public.pedido_compra ADD CONSTRAINT fk_ped_forn
--     FOREIGN KEY (fornecedor_id) REFERENCES public.fornecedor (idfornecedor) NOT VALID;
