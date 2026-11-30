-- DDL corrigido par
CREATE DATABASE IF NOT EXISTS integracao CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE integracao;

CREATE TABLE fornecedor (
    idfornecedor  INT          NOT NULL,
    razao_social  VARCHAR(255) NOT NULL,
    CONSTRAINT fornecedor_pkey PRIMARY KEY (idfornecedor)
) ENGINE=InnoDB;

CREATE TABLE produtos_filial (
    filial_id      INT          NOT NULL,
    produto_id     VARCHAR(25)  NOT NULL,
    descricao      VARCHAR(255) NOT NULL,
    estoque        DOUBLE       NOT NULL DEFAULT 0,
    preco_unitario DOUBLE       NOT NULL DEFAULT 0,
    preco_compra   DOUBLE       NOT NULL DEFAULT 0,
    preco_venda    DOUBLE       NOT NULL DEFAULT 0,
    idfornecedor   INT          NULL,
    CONSTRAINT produtos_filial_pkey PRIMARY KEY (filial_id, produto_id)
) ENGINE=InnoDB;

CREATE TABLE venda (
    venda_id       BIGINT        NOT NULL,
    data_emissao   DATE          NOT NULL,
    horariomov     VARCHAR(8)    NOT NULL DEFAULT '00:00:00',
    produto_id     VARCHAR(25)   NOT NULL DEFAULT '',
    qtde_vendida   DOUBLE        NULL,
    valor_unitario DECIMAL(12,4) NOT NULL DEFAULT 0,
    filial_id      BIGINT        NOT NULL DEFAULT 1,
    item           INT           NOT NULL DEFAULT 0,
    unidade_medida VARCHAR(3)    NULL,
    CONSTRAINT pk_venda PRIMARY KEY (filial_id, venda_id, data_emissao, produto_id, item, horariomov)
) ENGINE=InnoDB;

CREATE TABLE pedido_compra (
    pedido_id         BIGINT       NOT NULL DEFAULT 0,
    data_pedido       DATE         NULL,
    item              INT          NOT NULL DEFAULT 0,
    produto_id        VARCHAR(25)  NOT NULL DEFAULT '0',
    descricao_produto VARCHAR(255) NULL,
    ordem_compra      BIGINT       NOT NULL DEFAULT 0,
    qtde_pedida       DOUBLE       NULL,
    filial_id         INT          NULL,
    data_entrega      DATE         NULL,
    qtde_entregue     DOUBLE       NOT NULL DEFAULT 0,
    qtde_pendente     DOUBLE       NOT NULL DEFAULT 0,
    preco_compra      DOUBLE       NULL DEFAULT 0,
    fornecedor_id     INT          NULL,
    CONSTRAINT pedido_compra_pkey PRIMARY KEY (pedido_id, produto_id, item),
    INDEX idx_pedido_compra_ordem (ordem_compra)
) ENGINE=InnoDB;

CREATE TABLE entradas_mercadoria (
    data_entrada      DATE          NULL,
    nro_nfe           VARCHAR(255)  NOT NULL,
    item              INT           NOT NULL DEFAULT 0,
    produto_id        VARCHAR(25)   NOT NULL DEFAULT '0',
    descricao_produto VARCHAR(255)  NULL,
    qtde_recebida     DOUBLE        NULL,
    filial_id         INT           NULL,
    custo_unitario    DECIMAL(12,4) NOT NULL DEFAULT 0,
    ordem_compra      BIGINT        NOT NULL,   -- faltava no enunciado
    CONSTRAINT entradas_mercadoria_pkey PRIMARY KEY (ordem_compra, item, produto_id, nro_nfe)
) ENGINE=InnoDB;

-- FKs: aplicar DEPOIS da importacao e da checagem de orfaos
-- ALTER TABLE produtos_filial ADD CONSTRAINT fk_prod_forn FOREIGN KEY (idfornecedor) REFERENCES fornecedor (idfornecedor);
-- ALTER TABLE pedido_compra   ADD CONSTRAINT fk_ped_forn  FOREIGN KEY (fornecedor_id) REFERENCES fornecedor (idfornecedor);a MySQL
