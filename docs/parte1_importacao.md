# Parte 1: Documentação do processo de importação

## Ferramenta utilizada

- **PostgreSQL:** DBeaver 
- **MySQL:** DBeaver 
- Criação das tabelas: `sql/01_ddl_postgres.sql` e `sql/01_ddl_mysql.sql` (versões corrigidas do enunciado).

## Estrutura da planilha

| Aba | Coluna | Tipo | Observação |
| --- | --- | --- | --- |
| fornecedor | idfornecedor | integer | esperado pelo DDL |
| fornecedor | razao_social | varchar(255) | esperado pelo DDL |
| produtos_filial | filial_id | integer | esperado pelo DDL |
| produtos_filial | produto_id | varchar(25) | esperado pelo DDL |
| produtos_filial | descricao | varchar(255) | esperado pelo DDL |
| produtos_filial | estoque | double | esperado pelo DDL |
| produtos_filial | preco_unitario | double | esperado pelo DDL |
| produtos_filial | preco_compra | double | esperado pelo DDL |
| produtos_filial | preco_venda | double | esperado pelo DDL |
| produtos_filial | idfornecedor | integer | esperado pelo DDL |
| pedido_compra | pedido_id | bigint | esperado pelo DDL |
| pedido_compra | data_pedido | date | esperado pelo DDL |
| pedido_compra | item | integer | esperado pelo DDL |
| pedido_compra | produto_id | varchar(25) | esperado pelo DDL |
| pedido_compra | descricao_produto | varchar(255) | esperado pelo DDL |
| pedido_compra | ordem_compra | bigint | esperado pelo DDL |
| pedido_compra | qtde_pedida | double | esperado pelo DDL |
| pedido_compra | filial_id | integer | esperado pelo DDL |
| pedido_compra | data_entrega | date | esperado pelo DDL|
| pedido_compra | qtde_entregue | double | esperado pelo DDL |
| pedido_compra | qtde_pendente | double | esperado pelo DDL |
| pedido_compra | preco_compra | double | esperado pelo DDL |
| pedido_compra | fornecedor_id | integer | esperado pelo DDL |
| entradas_mercadoria | data_entrada | date | esperado pelo DDL |
| entradas_mercadoria | nro_nfe | varchar(255) | esperado pelo DDL|
| entradas_mercadoria | item | integer | esperado pelo DDL |
| entradas_mercadoria | produto_id | varchar(25) | esperado pelo DDL |
| entradas_mercadoria | descricao_produto | varchar(255) | esperado pelo DDL |
| entradas_mercadoria | qtde_recebida | double | esperado pelo DDL |
| entradas_mercadoria | filial_id | integer | esperado pelo DDL|
| entradas_mercadoria | custo_unitario | numeric(12,4) | esperado pelo DDL |
| entradas_mercadoria | ordem_compra | bigint | esperado pelo DDL |
| venda | venda_id | bigint | esperado pelo DDL |
| venda | data_emissao | date | esperado pelo DDL |
| venda | horariomov | varchar(8) (HH:MM:SS) | esperado pelo DDL |
| venda | produto_id | varchar(25) | esperado pelo DDL |
| venda | qtde_vendida | double | esperado pelo DDL |
| venda | valor_unitario | numeric(12,4) | esperado pelo DDL |
| venda | filial_id | bigint | esperado pelo DDL |
| venda | item | integer | esperado pelo DDL |
| venda | unidade_medida | varchar(3) | esperado pelo DDL |

## Erros encontrados no DDL e como foram corrigidos

| Tabela | Erro | Correção |
| --- | --- | --- |
| entradas_mercadoria | PK usa `ordem_compra`, que não existe na tabela (e é o campo que liga a entrada ao pedido) | Coluna `ordem_compra bigint NOT NULL` adicionada |
| produtos_filial | Falta vírgula após `idfonecedor int4 NULL`, antes do `CONSTRAINT` (erro de sintaxe) | Vírgula adicionada |
| produtos_filial | PK referencia `idproduto`, coluna inexistente (é `produto_id`) | PK `(filial_id, produto_id)` |
| produtos_filial | `filial_id` aceita NULL mas está na PK | `NOT NULL` |
| produtos_filial | Typos `decricao` e `idfonecedor` | `descricao` e `idfornecedor` |
| produtos_filial | `produto_id varchar(255)` enquanto nas demais tabelas é `varchar(25)` | Padronizado em `varchar(25)` (**[CONFIRMAR]** maior tamanho na planilha) |
| produtos_filial | Defaults `'0'` (texto) em colunas float | Default `0` |
| fornecedor | PK usa `idproduto`, coluna inexistente (fornecedor não depende de produto) | PK somente `idfornecedor` |
| fornecedor | Typo `idforncedor`; tipo `varchar(25)` enquanto as outras tabelas usam `int4`, o que impede o relacionamento | `idfornecedor integer` |
| pedido_compra / entradas_mercadoria | `pedido_id`, `item`, `ordem_compra` como `float8`, inclusive em PK (comparação inexata) | `bigint` / `integer` |
| pedido_compra | `fornecedor_id DEFAULT 0` aponta para fornecedor inexistente | Default `NULL` |
| pedido_compra | `ordem_compra` não é única; a ligação com entradas pode multiplicar linhas | Índice em `ordem_compra`; checar duplicidade |
| venda | Constraint chamada `pk_consumo` (nome de outra tabela) | `pk_venda` |
| venda | `::character varying`, `int8`, `float8` e `public.` só funcionam no PostgreSQL | Versão MySQL com `BIGINT`, `DOUBLE`, sem casts e sem schema |
| Enunciado | Nomes inconsistentes (`vendas`, `pedidos_compra`, `produtos` no texto; `venda`, `pedido_compra`, `produtos_filial` no DDL) e só uma tabela com `CREATE TABLE` | Mantidos os nomes do DDL |

## Erros encontrados no script de importação e como foram corrigidos

| Erro | Efeito | Correção |
| --- | --- | --- |
| `conn.rollback()` no `except` com `commit()` só no fim da tabela | Um único erro desfaz todas as linhas já inseridas da tabela | `SAVEPOINT` por linha: só a linha com erro é desfeita |
| Mensagem "N registros inseridos" usava `len(df)`; em `pedido_compra` o contador subia mesmo com `ON CONFLICT DO NOTHING` | Contagem falsa; duplicatas e erros invisíveis | Usa `cursor.rowcount`; relatório lidas/inseridas/duplicadas/rejeitadas e CSV em `rejeitados/` |
| `excel_para_data` usava `int(valor)` com `except:` genérico | Se o pandas já entrega `Timestamp`, retorna `None` em silêncio (data NULL ou linha rejeitada) | Aceita Timestamp, serial Excel e texto `dd/mm/aaaa`; data inválida gera erro registrado |
| `pedido_compra`: `df.iloc[:, :12]` com renomeação posicional | Se a aba tem `qtde_pendente`, as colunas se deslocam e valores caem no campo errado | Usa os cabeçalhos da planilha; `qtde_pendente` lida se existir, senão calculada |
| Colunas `idproduto` / `decricao` / `idfornecedor` (nomes do DDL errado) | `KeyError` com o DDL corrigido | Mapa `ALIASES` para os nomes corrigidos |
| `str(row[...])` em ids | `123.0` vira `'123.0'` e `NaN` vira `'nan'`; chaves não casam entre tabelas | Função `txt()`: remove `.0`, vazio vira NULL; obrigatório vazio é rejeitado |
| `idfornecedor` enviado como texto; `ordem_compra` ausente virava `0` | Quebra em coluna inteira; entrada ligada a pedido inexistente | `int` onde a coluna é inteira; `ordem_compra` obrigatório em `entradas_mercadoria` |
| `horariomov` com `str(...)` | Horário do Excel pode vir como `time` ou fração de dia | `to_hora()` normaliza para `HH:MM:SS` |
| Senha fixa no código; comentário "MySQL 3006" | Má prática; porta correta é 3306 | Variáveis de ambiente (`PGHOST`, `PGPASSWORD`...) com os mesmos padrões |

## Tratamentos aplicados aos dados

Implementados no `scripts/importar.py`:

- **Conversão de tipos:** ids para inteiro (`5.0` vira `5`; valor não inteiro é rejeitado); quantidades e preços para número (aceita vírgula decimal); datas (Timestamp, serial Excel, `dd/mm/aaaa`) para `date`; horário para `HH:MM:SS`.
- **Normalizações:** `TRIM` em textos; células vazias viram NULL; `produto_id` sem o sufixo `.0`; cabeçalhos em minúsculas e com nomes corrigidos (`ALIASES`).
- **Validações:** campos obrigatórios vazios rejeitados; duplicatas de PK contadas e registradas (não descartadas em silêncio); `qtde_pendente` calculada (`qtde_pedida - qtde_entregue`) quando ausente.
- **Rastreabilidade:** `rejeitados/<tabela>.csv` com linha do Excel e motivo.


## Conferência final

| Tabela | Linhas na planilha | Linhas no banco |
| --- | --- | --- |
| fornecedor |  |  |
| produtos_filial |  |  |
| pedido_compra |  |  |
| entradas_mercadoria |  |  |
| venda |  |  |


