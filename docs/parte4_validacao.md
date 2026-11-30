# Parte 4: Roteiro de validação com o cliente (fevereiro/2025)

## 1. Pontos a validar

**Definições (antes dos números)**
- Período e filiais incluídos: 01 a 28/02/2025, todas as filiais?
- O que é "valor" de venda: `qtde × valor_unitario`, com ou sem impostos e descontos? Cancelamentos e devoluções (quantidade negativa) entram?
- O que o cliente chama de "requisição": o pedido de compra? "Mais de 10 vezes" conta pedidos ou quantidade?
- Como ligar entrada e pedido: só por `ordem_compra`, ou também por produto e item?
- Unidades de medida: o mesmo produto é vendido em unidades diferentes (UN, CX)? Como converter?

**Totais**
- Linhas, vendas distintas, quantidade e R$ por filial, dia e produto contra o fechamento do cliente.
- Dias sem venda: feriado real ou dado perdido?

**Cadastros**
- Produtos vendidos ou comprados sem cadastro, descrições divergentes, preços zerados, fornecedores faltando ou duplicados.

**Compras e recebimento**
- Pedidos sem entrada, recebimento parcial, recebido acima do pedido, entradas sem pedido, `qtde_pendente` que não bate com pedido menos entregue.

**Exceções**
- Cada linha rejeitada na importação e cada anomalia (duplicidade, outlier, data fora do mês), com a decisão do cliente: corrigir na origem, excluir ou manter e documentar.

Ordem sugerida da reunião: definições, totais, integridade, exceções com decisão, aceite e pendências.

## 2. Técnicas para garantir exatidão e precisão

- **Conciliação por totais de controle:** linhas, quantidade e R$ por filial, dia e produto comparados com o relatório do sistema de origem.
- **Contagem planilha × banco:** o script imprime lidas, inseridas, duplicadas e rejeitadas; a conta precisa fechar (lidas = inseridas + duplicadas + rejeitadas) e bater com o `COUNT(*)` do banco.
- **Checksum por dia:** hash `md5` dos registros de cada dia. O mesmo cálculo na origem deve dar o mesmo hash; se um dia diverge, o problema fica localizado.
- **Amostragem manual:** cerca de 20 registros (os de maior valor e alguns aleatórios) conferidos campo a campo com o sistema do cliente.
- **Integridade referencial:** procurar órfãos entre vendas, produtos, pedidos, entradas e fornecedores antes de criar as chaves estrangeiras.
- **Regras de domínio:** nulos, zero, negativos, datas impossíveis, horários inválidos e saldos que não fecham.
- **Duplicidade e outliers:** duplicatas quase idênticas e preços ou quantidades muito fora da mediana do produto.
- **Precisão numérica:** quantidades são `float8`; o valor em R$ é calculado convertendo para `numeric` e arredondado só no resultado final. Tolerância de R$ 0,01 por arredondamento.
- **Cálculo independente:** recalcular os totais fora do SQL (por exemplo, com pandas direto da planilha) e comparar.
- **Reprodutibilidade:** reimportar em banco limpo e conferir que totais e hashes são idênticos.
- **Rastreabilidade:** todo ajuste documentado (o quê, quantas linhas, por quê, quem aprovou); rejeitados guardados em `rejeitados/*.csv`.

## 3. Consultas preparadas para a reunião

(As consultas ficam em `sql/04_validacao.sql`. Explique aqui o que cada uma mostra.)

**Totais e conciliação**
- **V01:** quantidade de linhas por tabela, para comparar com a planilha.
- **V02:** vendas de fevereiro por filial (linhas, vendas, quantidade, R$), com total geral.
- **V03:** o mesmo total por dia, para conferir com o fechamento diário do cliente.
- **V03b:** dias de fevereiro sem nenhuma venda.
- **V03c:** hash por dia, para provar que os dados são idênticos aos da origem.
- **V03d:** quantidade e R$ por produto (mesmo resultado da consulta 2.1).

**Vendas**
- **V04:** distribuição das vendas por mês; revela datas fora do esperado.
- **V05:** vendas duplicadas (mesmos dados, só muda o horário).
- **V06:** quantidade nula, zero ou negativa e valor unitário zerado.
- **V07:** preços e quantidades muito fora da mediana do produto.
- **V08:** produtos com mais de uma unidade de medida e linhas sem unidade.
- **V09:** horários fora do formato HH:MM:SS.
- **V18:** vendas com preço diferente do cadastro em mais de 10%.

**Integridade entre tabelas**
- **V10a / V10b:** produtos vendidos ou pedidos sem cadastro.
- **V10c:** entradas sem pedido correspondente.
- **V10d:** fornecedores referenciados que não existem.
- **V11:** códigos de produto mal formatados ou equivalentes com zeros à esquerda.

**Compras e recebimento**
- **Consultas 2.2 e 2.3** (`sql/02_consultas.sql`): itens e produtos requisitados e não recebidos, ou recebidos parcialmente.
- **V12:** pedidos com quantidade, preço ou datas incoerentes, ou `qtde_pendente` errada.
- **V13:** quantidade entregue no pedido diferente da soma das entradas.
- **V14a:** entradas com quantidade, custo ou data inválidos, ou sem ordem de compra.
- **V14b:** recebido acima do pedido.
- **V14c:** nota fiscal lançada em duplicidade.
- **V15:** `ordem_compra` usada por mais de um pedido ou igual a 0.

**Cadastros**
- **V16:** estoque negativo, preço zerado, margem negativa, sem fornecedor.
- **V17:** descrição divergente entre filiais ou entre pedido e cadastro.
- **V19:** fornecedores com razão social repetida.

## Erros encontrados nos dados

| Tabela | Problema | Quantidade | Consulta que mostra |
| --- | --- | --- | --- |
|  |  |  |  |
