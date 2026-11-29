#!/usr/bin/env python3
"""testar_regras.py - testa, em Python puro, a regra do job raw -> trusted sobre a raw em disco.

Não há PySpark nem Java nesta máquina, então o teste aplica as funções de
parte-2/scripts/regras.py (as mesmas tabelas de domínio, faixas e formatos que o job Glue
usa) linha a linha:

  1. dedup: vence a última chegada (dt desc, nome do arquivo desc);
  2. normalização da vencedora com o formato de data do próprio sistema;
  3. checagem de domínio e de faixa, na ordem de regras.MOTIVOS;
  4. contagem por regra (inclusive zero) e por ano e mês da consulta.

Depois compara com o gabarito (parte-2/dados/relatorio-geracao.json).

Teste injetado (lição da AV1): repete a normalização do sistema C com a ordem do parse_date
da Parte 1 (tenta dd/MM/yyyy antes de MM/dd/yyyy), que troca dia e mês em silêncio sempre que
o dia é até 12, e mostra que a checagem de faixa e a contagem por mês acusam.

Uso: python3 parte-2/testes/testar_regras.py [--saida parte-2/dados/saida]
"""

from __future__ import annotations

import argparse
import csv
import json
import sys
from array import array
from datetime import date
from pathlib import Path

AQUI = Path(__file__).resolve().parent
sys.path.insert(0, str(AQUI.parent / "scripts"))
import regras as R  # noqa: E402

NOMES = {"parte-0001.csv": 0, "parte-0002-atrasado.csv": 1, "parte-0002-reenvio.csv": 2}
ERRO_AV1 = {**R.FORMATOS_PY, "c": ["%d/%m/%Y", "%m/%d/%Y"]}   # a ordem do parse_date da Parte 1: dia/mês antes de mês/dia


def arquivos(saida: Path):
    for base in (saida / "raw", saida / "atrasado"):
        for arq in sorted(base.rglob("*.csv")):
            yield arq, arq.parent.parent.name.split("=")[1], date.fromisoformat(arq.parent.name.split("=")[1])


def linhas(arq: Path):
    with arq.open(encoding="utf-8", newline="") as f:
        r = csv.reader(f)
        next(r)
        yield from r


def novo_mes():
    return {"linhas": 0, "consultas": 0, "no_shows": 0, "impacto_centavos": 0}


def somar(por_mes: dict, reg: dict) -> None:
    k = f"{reg['data_consulta'].year}-{reg['data_consulta'].month:02d}"
    m = por_mes.setdefault(k, novo_mes())
    m["linhas"] += 1
    if reg["status"] in ("REALIZADO", "NO_SHOW"):
        m["consultas"] += 1
    if reg["status"] == "NO_SHOW":
        m["no_shows"] += 1
        m["impacto_centavos"] += int(reg["valor_consulta"] * 100)


def main() -> int:
    p = argparse.ArgumentParser()
    p.add_argument("--saida", type=Path, default=AQUI.parent / "dados" / "saida")
    p.add_argument("--relatorio", type=Path, default=AQUI.parent / "dados" / "relatorio-geracao.json")
    a = p.parse_args()
    gab = json.loads(a.relatorio.read_text(encoding="utf-8"))
    inicio, fim = date.fromisoformat(gab["parametros"]["inicio"]), date.fromisoformat(gab["parametros"]["fim"])
    n = gab["parametros"]["agendamentos"]

    # 1. dedup: a chave da vencedora de cada agendamento.
    melhor = array("q", [-1]) * (n + 1)
    lidas = 0
    for arq, _, dt in arquivos(a.saida):
        k = dt.toordinal() * 4 + NOMES[arq.name]
        for c in linhas(arq):
            lidas += 1
            i = int(c[0][1:])
            if k > melhor[i]:
                melhor[i] = k

    # 2-4. normaliza e checa só a vencedora; certo e com o erro da AV1 injetado no C.
    certo = {"motivos": {m: 0 for m in R.MOTIVOS}, "por_mes": {}, "trusted": 0}
    injetado = {"motivos": {m: 0 for m in R.MOTIVOS}, "por_mes": {}, "trusted": 0}
    idade_negativa = []
    for arq, sistema, dt in arquivos(a.saida):
        k = dt.toordinal() * 4 + NOMES[arq.name]
        for c in linhas(arq):
            if melhor[int(c[0][1:])] != k:
                continue
            for alvo, fmts in ((certo, None), (injetado, ERRO_AV1)):
                if alvo is injetado and sistema != "c":
                    # fora do C o injetado é igual ao certo: reaproveita a regra certa
                    fmts = None
                reg = R.normalizar(c, sistema, fmts)
                mot = R.motivo(reg, inicio, fim)
                if mot:
                    alvo["motivos"][mot] += 1
                    if alvo is certo and mot == "idade_implausivel" and len(idade_negativa) < 3:
                        idade_negativa.append((reg["agendamento_id"], str(reg["nascimento"]), str(reg["data_consulta"])))
                else:
                    alvo["trusted"] += 1
                    somar(alvo["por_mes"], reg)

    falhas = 0

    def item(ok: bool, texto: str) -> None:
        nonlocal falhas
        print(("PASSA  " if ok else "FALHA  ") + texto)
        falhas += 0 if ok else 1

    print(f"linhas lidas da raw: {lidas} (gabarito {gab['raw']['linhas_total']})")
    print("\n== regra certa (formato do próprio sistema) contra o gabarito")
    esperado = {m: gab["quarentena"]["por_motivo"].get(m, 0) for m in R.MOTIVOS}
    for m in R.MOTIVOS:
        marca = "" if certo["motivos"][m] == esperado[m] else "   <- difere do gabarito"
        print(f"   {m:<32} {certo['motivos'][m]:>7}  (gabarito {esperado[m]}){marca}")
    item(lidas == gab["raw"]["linhas_total"], "linhas lidas = gabarito")
    item(all(certo["motivos"][m] == esperado[m] for m in ("data_invalida", "valor_invalido", "status_desconhecido")),
         "os três motivos plantados batem com o gabarito")
    item(all(certo["motivos"][m] == esperado[m] for m in R.MOTIVOS),
         "as 12 regras batem com o gabarito, inclusive as que dão zero")
    print(f"   idade_implausivel (achado da checagem de faixa, D25): {certo['motivos']['idade_implausivel']} "
          f"agendamentos com consulta antes do nascimento (ex.: {idade_negativa})")
    item(certo["trusted"] == gab["trusted"]["linhas"],
         f"trusted = gabarito: {certo['trusted']} (gabarito {gab['trusted']['linhas']})")
    meses_ok = [k for k, v in certo["por_mes"].items()
                if v["linhas"] == gab["por_mes"][k]["trusted"] and v["consultas"] == gab["por_mes"][k]["consultas"]
                and v["no_shows"] == gab["por_mes"][k]["no_shows"]
                and f"{v['impacto_centavos'] / 100:.2f}" == gab["por_mes"][k]["impacto_financeiro"]]
    item(len(meses_ok) == 12, f"linhas, consultas, no-shows e impacto por mês iguais ao gabarito: {len(meses_ok)} de 12")

    print("\n== erro da AV1 injetado: sistema C lido com dd/MM/yyyy antes de MM/dd/yyyy (o parse_date da Parte 1)")
    for m in R.MOTIVOS:
        if injetado["motivos"][m] != certo["motivos"][m]:
            print(f"   {m:<32} {injetado['motivos'][m]:>7}  (com a regra certa: {certo['motivos'][m]})")
    faixa_acusou = sum(injetado["motivos"][m] - certo["motivos"][m] for m in
                       ("data_invalida", "antecedencia_negativa", "consulta_fora_do_periodo", "idade_implausivel"))
    item(faixa_acusou > 0, f"a checagem de faixa acusa: {faixa_acusou} linhas a mais na quarentena "
                           "(data impossível, antecedência negativa, consulta fora do período ou idade)")
    divergem = []
    for k in sorted(gab["por_mes"]):
        v = injetado["por_mes"].get(k, novo_mes())
        if v["linhas"] != certo["por_mes"][k]["linhas"]:
            divergem.append((k, certo["por_mes"][k]["linhas"], v["linhas"]))
    item(len(divergem) > 0, f"a contagem por mês acusa: {len(divergem)} de 12 meses com linhas diferentes")
    for k, ok, errado in divergem[:12]:
        print(f"   {k}: certo {ok:>6}  com o erro {errado:>6}  ({errado - ok:+d})")

    print(f"\n{'tudo confere' if falhas == 0 else f'{falhas} item(ns) com FALHA'}")
    return 0 if falhas == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
