#!/usr/bin/env python3
"""apoio.py - funções de leitura usadas pelo verificacao/verifica.sh (só biblioteca padrão).

Uso: python3 verificacao/apoio.py <comando> [argumentos]

  out <arquivo outputs.json> <nome>        valor de um output do terraform (texto)
  esperado <gabarito.json> <com|sem> <item> o número que o gabarito espera para o estado da raw:
                                           com = com o lote atrasado carregado; sem = sem ele
  meses <gabarito.json> <com|sem>          "AAAA-MM linhas consultas no_shows impacto", um por mês
  tsv                                      stdin = JSON do get-query-results; stdout = linhas TSV sem cabeçalho
  etags                                    stdin = JSON do list-objects-v2; stdout = "particao chave etag tamanho"
  relatorio <relatorio.json> <campo>       um campo (ou campo.subcampo) do relatório JSON de um job
  motivos <relatorio.json> <gabarito.json> compara a quarentena por motivo; imprime a evidência, sai 1 se diferir
  tags <json>                              stdin = TagSet/Tags em JSON; sai 0 se tiver as três tags do projeto
"""

from __future__ import annotations

import json
import re
import sys
from decimal import Decimal

TAGS = {"turma": "eda262", "grupo": "g05", "projeto": "engenharia-de-dados"}


def carregar(caminho: str) -> dict:
    with open(caminho, encoding="utf-8") as f:
        return json.load(f)


def campo(d, caminho: str):
    for parte in caminho.split("."):
        d = d[parte]
    return d


def esperado(g: dict, estado: str, item: str):
    com = estado == "com"
    lote = g["lote_atrasado"]["linhas"]
    if item == "raw_total":
        return g["raw"]["linhas_total"] if com else g["raw"]["linhas_sem_lote"]
    if item.startswith("raw_"):
        chave = "linhas_por_sistema" if com else "linhas_por_sistema_sem_lote"
        return g["raw"][chave][item[4:]]
    if item == "trusted":
        return g["trusted"]["linhas"] if com else g["trusted"]["linhas"] - lote
    if item == "distintos":
        return g["fechamento"]["agendamentos_distintos"] - (0 if com else lote)
    if item == "quarentena":
        return g["quarentena"]["total"]
    if item == "mes_lote":
        return g["lote_atrasado"]["trusted_mes_depois"] if com else g["lote_atrasado"]["trusted_mes_antes"]
    if item in ("consultas", "no_shows", "impacto_financeiro"):
        if com:
            return g["pergunta_principal"][item]
        if item == "impacto_financeiro":
            return f"{sum(Decimal(m['sem_lote']['impacto_financeiro']) for m in g['por_mes'].values()):.2f}"
        return sum(m["sem_lote"][item] for m in g["por_mes"].values())
    if item == "duplicatas_conteudo_diferente":
        return g["dedup"]["duplicatas_conteudo_diferente"]
    raise SystemExit(f"item desconhecido: {item}")


def main() -> int:
    cmd, *a = sys.argv[1:]
    if cmd == "out":
        v = carregar(a[0])[a[1]]["value"]
        print(v if not isinstance(v, (dict, list)) else json.dumps(v))
    elif cmd == "esperado":
        print(esperado(carregar(a[0]), a[1], a[2]))
    elif cmd == "meses":
        g = carregar(a[0])
        for k, m in sorted(g["por_mes"].items()):
            if a[1] == "com":
                print(k, m["trusted"], m["consultas"], m["no_shows"], m["impacto_financeiro"])
            else:
                s = m["sem_lote"]
                print(k, m["trusted_sem_lote"], s["consultas"], s["no_shows"], s["impacto_financeiro"])
    elif cmd == "tsv":
        linhas = json.load(sys.stdin)["ResultSet"]["Rows"][1:]
        for r in linhas:
            print("\t".join(c.get("VarCharValue", "") for c in r["Data"]))
    elif cmd == "etags":
        for o in json.load(sys.stdin).get("Contents", []) or []:
            m = re.search(r"(ano=\d{4}/mes=\d{2})/", o["Key"])
            print(m.group(1) if m else "-", o["Key"], o["ETag"].strip('"'), o["Size"])
    elif cmd == "relatorio":
        v = campo(carregar(a[0]), a[1])
        print(json.dumps(v, ensure_ascii=False) if isinstance(v, (dict, list)) else v)
    elif cmd == "motivos":
        rel, g = carregar(a[0]), carregar(a[1])
        obtido = rel["quarentena_por_motivo"]
        esperado_m = g["quarentena"]["por_motivo"]
        dif = {m: (obtido.get(m), esperado_m.get(m, 0)) for m in obtido if obtido.get(m) != esperado_m.get(m, 0)}
        faltam = [m for m in esperado_m if m not in obtido]
        print(f"{len(obtido)} regras no relatório, {sum(1 for v in obtido.values() if v == 0)} com zero; "
              + ", ".join(f"{m}={v}" for m, v in obtido.items() if v)
              + (f"; DIFERE do gabarito: {dif}" if dif else "") + (f"; faltam {faltam}" if faltam else ""))
        return 1 if dif or faltam or len(obtido) != 12 else 0
    elif cmd == "tags":
        texto = sys.stdin.read().strip()
        if not texto:
            return 1
        d = json.loads(texto)
        if isinstance(d, dict):
            d = d.get("TagSet") or d.get("Tags") or d.get("tags") or d
        if isinstance(d, list):
            d = {t.get("Key", t.get("key")): t.get("Value", t.get("value")) for t in d}
        return 0 if all(d.get(k) == v for k, v in TAGS.items()) else 1
    else:
        raise SystemExit(f"comando desconhecido: {cmd}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
