"""
Importa dados/base_teste.xlsx para o PostgreSQL (DDL: sql/01_ddl_postgres.sql).

- Cada linha roda dentro de um SAVEPOINT: uma linha ruim NAO desfaz as demais.
- Linhas rejeitadas ou duplicadas vao para rejeitados/<tabela>.csv com o motivo.
- No fim imprime lidas / inseridas / duplicadas / rejeitadas por tabela, para
  conferir com a planilha.
- Configuracao por variaveis de ambiente (ARQUIVO_XLSX, PGHOST, PGPORT,
  PGDATABASE, PGUSER, PGPASSWORD); os padroes abaixo valem se nao definidas.
"""
import os
import re
import csv
from datetime import datetime, date, time, timedelta

import pandas as pd
import psycopg2

ARQUIVO = os.getenv("ARQUIVO_XLSX", "dados/base_teste.xlsx")
DB = {
    "host": os.getenv("PGHOST", "localhost"),
    "port": int(os.getenv("PGPORT", 5432)),          # MySQL usa 3306
    "database": os.getenv("PGDATABASE", "postgres"),
    "user": os.getenv("PGUSER", "postgres"),
    "password": os.getenv("PGPASSWORD", "1234"),
}

# nomes errados do enunciado -> nomes do DDL corrigido
ALIASES = {
    "idproduto": "produto_id",
    "decricao": "descricao",
    "idforncedor": "idfornecedor",
    "idfonecedor": "idfornecedor",
}


# ── Conversores ────────────────────────────────────────────
def vazio(v):
    if v is None:
        return True
    if isinstance(v, str):
        return v.strip() == ""
    try:
        return bool(pd.isna(v))
    except (TypeError, ValueError):
        return False


def txt(v):
    """Texto limpo; 123.0 vira '123' (ids lidos como float pelo Excel)."""
    if vazio(v):
        return None
    if isinstance(v, float) and v.is_integer():
        return str(int(v))
    return str(v).strip()


def to_float(v):
    if vazio(v):
        return None
    if isinstance(v, str):
        s = v.strip()
        if "," in s:
            s = s.replace(".", "").replace(",", ".")
        return float(s)
    return float(v)


def to_int(v):
    f = to_float(v)
    if f is None:
        return None
    if not f.is_integer():
        raise ValueError(f"valor nao inteiro: {v!r}")
    return int(f)


def to_date(v):
    """Aceita Timestamp/datetime/date, serial do Excel e texto dd/mm/aaaa ou aaaa-mm-dd."""
    if vazio(v):
        return None
    if isinstance(v, datetime):          # inclui pd.Timestamp
        return v.date()
    if isinstance(v, date):
        return v
    if isinstance(v, (int, float)):
        return (datetime(1899, 12, 30) + timedelta(days=int(v))).date()
    s = str(v).strip()
    for fmt in ("%d/%m/%Y", "%Y-%m-%d", "%d-%m-%Y", "%Y-%m-%d %H:%M:%S"):
        try:
            return datetime.strptime(s, fmt).date()
        except ValueError:
            pass
    if re.fullmatch(r"\d+(\.0+)?", s):
        return to_date(float(s))
    raise ValueError(f"data invalida: {v!r}")


def to_hora(v):
    """HH:MM:SS a partir de time, datetime, fracao de dia (Excel) ou texto."""
    if vazio(v):
        return "00:00:00"
    if isinstance(v, (datetime, time)):
        return v.strftime("%H:%M:%S")
    if isinstance(v, (int, float)):
        seg = round(float(v) * 86400)
        return f"{seg // 3600 % 24:02d}:{seg % 3600 // 60:02d}:{seg % 60:02d}"
    s = str(v).strip()
    m = re.fullmatch(r"(\d{1,2}):(\d{2})(?::(\d{2}))?", s)
    if not m:
        raise ValueError(f"horario invalido: {v!r}")
    return f"{int(m[1]):02d}:{m[2]}:{m[3] or '00'}"


def req(v, nome):
    if v is None:
        raise ValueError(f"{nome} vazio (campo obrigatorio)")
    return v


# ── Montagem dos parametros de cada tabela ─────────────────
def m_fornecedor(r):
    return (req(to_int(r["idfornecedor"]), "idfornecedor"),
            req(txt(r["razao_social"]), "razao_social"))


def m_produtos(r):
    return (req(to_int(r["filial_id"]), "filial_id"),
            req(txt(r["produto_id"]), "produto_id"),
            req(txt(r["descricao"]), "descricao"),
            to_float(r.get("estoque")) or 0,
            to_float(r.get("preco_unitario")) or 0,
            to_float(r.get("preco_compra")) or 0,
            to_float(r.get("preco_venda")) or 0,
            to_int(r.get("idfornecedor")))


def m_pedido(r):
    pedida = to_float(r.get("qtde_pedida"))
    entregue = to_float(r.get("qtde_entregue")) or 0
    pendente = to_float(r.get("qtde_pendente"))
    if pendente is None:                       # coluna ausente/vazia: calcula
        pendente = (pedida - entregue) if pedida is not None else 0
    return (req(to_int(r["pedido_id"]), "pedido_id"),
            to_date(r.get("data_pedido")),
            req(to_int(r["item"]), "item"),
            req(txt(r["produto_id"]), "produto_id"),
            txt(r.get("descricao_produto")),
            to_int(r.get("ordem_compra")) or 0,
            pedida,
            to_int(r.get("filial_id")),
            to_date(r.get("data_entrega")),
            entregue,
            pendente,
            to_float(r.get("preco_compra")) or 0,
            to_int(r.get("fornecedor_id")))


def m_entrada(r):
    return (to_date(r.get("data_entrada")),
            req(txt(r["nro_nfe"]), "nro_nfe"),
            req(to_int(r["item"]), "item"),
            req(txt(r["produto_id"]), "produto_id"),
            txt(r.get("descricao_produto")),
            req(to_int(r["ordem_compra"]), "ordem_compra"),
            to_float(r.get("qtde_recebida")),
            to_int(r.get("filial_id")),
            to_float(r.get("custo_unitario")) or 0)


def m_venda(r):
    return (req(to_int(r["venda_id"]), "venda_id"),
            req(to_date(r["data_emissao"]), "data_emissao"),
            to_hora(r.get("horariomov")),
            req(txt(r["produto_id"]), "produto_id"),
            to_float(r.get("qtde_vendida")),
            to_float(r.get("valor_unitario")) or 0,
            to_int(r.get("filial_id")) or 1,
            to_int(r.get("item")) or 0,
            txt(r.get("unidade_medida")))


TABELAS = [
    ("fornecedor", "fornecedor", ["idfornecedor", "razao_social"], m_fornecedor,
     """INSERT INTO public.fornecedor (idfornecedor, razao_social)
        VALUES (%s, %s) ON CONFLICT (idfornecedor) DO NOTHING"""),
    ("produtos_filial", "produtos_filial", ["filial_id", "produto_id", "descricao"], m_produtos,
     """INSERT INTO public.produtos_filial
        (filial_id, produto_id, descricao, estoque, preco_unitario, preco_compra, preco_venda, idfornecedor)
        VALUES (%s,%s,%s,%s,%s,%s,%s,%s) ON CONFLICT (filial_id, produto_id) DO NOTHING"""),
    ("pedido_compra", "pedido_compra", ["pedido_id", "item", "produto_id", "ordem_compra"], m_pedido,
     """INSERT INTO public.pedido_compra
        (pedido_id, data_pedido, item, produto_id, descricao_produto, ordem_compra, qtde_pedida,
         filial_id, data_entrega, qtde_entregue, qtde_pendente, preco_compra, fornecedor_id)
        VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
        ON CONFLICT (pedido_id, produto_id, item) DO NOTHING"""),
    ("entradas_mercadoria", "entradas_mercadoria", ["nro_nfe", "item", "produto_id", "ordem_compra"], m_entrada,
     """INSERT INTO public.entradas_mercadoria
        (data_entrada, nro_nfe, item, produto_id, descricao_produto, ordem_compra,
         qtde_recebida, filial_id, custo_unitario)
        VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)
        ON CONFLICT (ordem_compra, item, produto_id, nro_nfe) DO NOTHING"""),
    ("venda", "venda", ["venda_id", "data_emissao", "produto_id"], m_venda,
     """INSERT INTO public.venda
        (venda_id, data_emissao, horariomov, produto_id, qtde_vendida, valor_unitario,
         filial_id, item, unidade_medida)
        VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)
        ON CONFLICT (filial_id, venda_id, data_emissao, produto_id, item, horariomov) DO NOTHING"""),
]


def importar_tabela(conn, nome, aba, obrig, montar, sql):
    print(f"Importando {nome}...")
    df = pd.read_excel(ARQUIVO, sheet_name=aba, dtype=object)
    df.columns = [ALIASES.get(str(c).strip().lower(), str(c).strip().lower()) for c in df.columns]
    print(f"  colunas encontradas: {list(df.columns)}")
    faltando = [c for c in obrig if c not in df.columns]
    if faltando:
        raise SystemExit(f"  ERRO: aba '{aba}' sem as colunas {faltando}. Ajuste ALIASES ou a planilha.")

    df = df.dropna(how="all")
    ins = dup = 0
    rejeitadas = []
    cur = conn.cursor()
    for idx, row in df.iterrows():
        linha_excel = idx + 2                      # cabecalho = linha 1
        cur.execute("SAVEPOINT sp")
        try:
            cur.execute(sql, montar(row))
            if cur.rowcount == 1:
                ins += 1
            else:
                dup += 1
                rejeitadas.append((linha_excel, "duplicada (PK ja existe)"))
            cur.execute("RELEASE SAVEPOINT sp")
        except Exception as e:
            cur.execute("ROLLBACK TO SAVEPOINT sp")
            rejeitadas.append((linha_excel, str(e).strip().replace("\n", " ")))
    conn.commit()

    if rejeitadas:
        os.makedirs("rejeitados", exist_ok=True)
        with open(f"rejeitados/{nome}.csv", "w", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(["linha_excel", "motivo"])
            w.writerows(rejeitadas)
    cur.execute(f"SELECT COUNT(*) FROM public.{nome}")
    total_banco = cur.fetchone()[0]
    cur.close()
    n_rej = len(rejeitadas) - dup
    print(f"  lidas={len(df)} inseridas={ins} duplicadas={dup} rejeitadas={n_rej} | no banco={total_banco}\n")
    return nome, len(df), ins, dup, n_rej, total_banco


def main():
    print("Conectando no PostgreSQL...")
    conn = psycopg2.connect(**DB)
    print("Conectado!\n")
    resumo = [importar_tabela(conn, *t) for t in TABELAS]
    conn.close()

    print("=" * 62)
    print(f"{'tabela':22}{'lidas':>8}{'ins.':>8}{'dup.':>8}{'rej.':>8}{'banco':>8}")
    for n, l, i, d, r, b in resumo:
        print(f"{n:22}{l:>8}{i:>8}{d:>8}{r:>8}{b:>8}")
    print("=" * 62)
    print("Detalhes das linhas nao inseridas em rejeitados/<tabela>.csv")


if __name__ == "__main__":
    main()
