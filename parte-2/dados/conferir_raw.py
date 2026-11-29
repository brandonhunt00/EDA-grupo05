#!/usr/bin/env python3
"""conferir_raw.py - confere a raw gerada contra o relatorio-geracao.json, lendo só o disco.

É uma implementação independente da regra que o job raw -> trusted vai seguir
(PLANO-PARTE-2.md, seções 5 e 6), feita em duas passadas com arrays, para caber
em memória:

  passada 1  conta linhas por sistema e por arquivo, e acha a versão vencedora de
             cada agendamento_id: a última chegada (dt desc, nome do arquivo desc);
  passada 2  compara as versões perdedoras com a vencedora (conteúdo igual ou
             diferente) e normaliza a vencedora: formato de data do próprio
             sistema, valor e status. Inválida vai para a quarentena, sem voltar
             para a pré-exportação. Também a idade na data da consulta: negativa
             ou acima de 120 é idade_implausivel (achado da checagem de faixa, D25).

Depois recalcula, na ordem (data_consulta, hora_consulta, agendamento_id), a taxa
de no-show por faixa de reincidência, e confere as propriedades pedidas na etapa 1:
o gabarito fecha, nenhuma data do sistema C foge de MM/dd/yyyy, existe antecedência
zero, a taxa cresce com a reincidência, e julho e dezembro são picos.

Imprime PASSA/FALHA por item e sai com código 1 se algo falhar.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import re
import sys
from array import array
from datetime import date, datetime
from pathlib import Path

STA = {"NO_SHOW": "NO_SHOW", "NO-SHOW": "NO_SHOW", "FALTOU": "NO_SHOW", "AUSENTE": "NO_SHOW",
       "REALIZADO": "REALIZADO", "DONE": "REALIZADO", "ATENDIDO": "REALIZADO",
       "CANCELADO": "CANCELADO", "CANCELLED": "CANCELADO", "AGENDADO": "AGENDADO",
       "SCHEDULED": "AGENDADO", "CONFIRMADO": "CONFIRMADO", "CONFIRMED": "CONFIRMADO"}
STATUS_COD = ["REALIZADO", "NO_SHOW", "CANCELADO", "AGENDADO", "CONFIRMADO"]
FORMATOS = {"a": ["%Y-%m-%d"], "b": ["%d/%m/%Y", "%d-%m-%Y"], "c": ["%m/%d/%Y"]}
RE_C = re.compile(r"^\d{2}/\d{2}/\d{4}$")
NOMES = {"parte-0001.csv": 0, "parte-0002-atrasado.csv": 1, "parte-0002-reenvio.csv": 2}


def data(texto: str, sistema: str) -> date | None:
    for f in FORMATOS[sistema]:
        try:
            return datetime.strptime(texto.strip(), f).date()
        except ValueError:
            pass
    return None


def valor_ok(texto: str) -> bool:
    s = texto.strip().replace("R$", "").replace(" ", "")
    if "," in s and "." in s:
        s = s.replace(".", "").replace(",", ".")
    elif "," in s:
        s = s.replace(",", ".")
    try:
        float(s)
        return True
    except ValueError:
        return False


def arquivos(bases: list[Path]):
    for base in bases:
        for arq in sorted(base.rglob("*.csv")):
            sistema = arq.parent.parent.name.split("=")[1]
            dt = date.fromisoformat(arq.parent.name.split("=")[1])
            yield arq, sistema, dt


def main() -> int:
    aqui = Path(__file__).resolve().parent
    p = argparse.ArgumentParser()
    p.add_argument("--saida", type=Path, default=aqui / "saida")
    p.add_argument("--relatorio", type=Path, default=aqui / "relatorio-geracao.json")
    a = p.parse_args()
    rel = json.loads(a.relatorio.read_text(encoding="utf-8"))
    n = rel["parametros"]["agendamentos"]
    bases = [a.saida / "raw", a.saida / "atrasado"]
    falhas = 0

    def item(ok: bool, texto: str) -> None:
        nonlocal falhas
        print(("PASSA  " if ok else "FALHA  ") + texto)
        falhas += 0 if ok else 1

    # ------------------------------------------------------------- passada 1
    melhor = array("q", [-1]) * (n + 1)      # chave da vencedora: dt.toordinal()*4 + posição do nome
    hash_melhor = array("Q", [0]) * (n + 1)
    linhas_sistema = {"a": 0, "b": 0, "c": 0}
    linhas_lote = 0
    c_fora_do_formato = 0
    c_datas = 0
    for arq, sistema, dt in arquivos(bases):
        rank = NOMES[arq.name]
        chave_base = dt.toordinal() * 4 + rank
        with arq.open(encoding="utf-8", newline="") as f:
            r = csv.reader(f)
            next(r)
            for campos in r:
                linhas_sistema[sistema] += 1
                if arq.name == "parte-0002-atrasado.csv":
                    linhas_lote += 1
                if sistema == "c":
                    for i in (6, 9, 10):
                        c_datas += 1
                        if not RE_C.match(campos[i]):
                            c_fora_do_formato += 1
                i = int(campos[0][1:])
                if chave_base > melhor[i]:
                    melhor[i] = chave_base
                    hash_melhor[i] = int.from_bytes(hashlib.blake2b("\x1f".join(campos).encode(), digest_size=8).digest(), "big")

    total = sum(linhas_sistema.values())
    distintos = sum(1 for i in range(1, n + 1) if melhor[i] >= 0)

    # ------------------------------------------------------------- passada 2
    igual = diferente = 0
    quarentena = {"data_invalida": 0, "valor_invalido": 0, "status_desconhecido": 0, "idade_implausivel": 0}
    status = array("b", [-1]) * (n + 1)
    paciente = array("I", [0]) * (n + 1)
    mes = array("B", [0]) * (n + 1)
    antec_zero = 0
    c_impossivel_valida = 0
    for arq, sistema, dt in arquivos(bases):
        chave_base = dt.toordinal() * 4 + NOMES[arq.name]
        with arq.open(encoding="utf-8", newline="") as f:
            r = csv.reader(f)
            next(r)
            for campos in r:
                i = int(campos[0][1:])
                if chave_base != melhor[i]:
                    h = int.from_bytes(hashlib.blake2b("\x1f".join(campos).encode(), digest_size=8).digest(), "big")
                    if h == hash_melhor[i]:
                        igual += 1
                    else:
                        diferente += 1
                    continue
                dc = data(campos[10], sistema)
                if dc is None:
                    quarentena["data_invalida"] += 1
                    continue
                if not valor_ok(campos[15]):
                    quarentena["valor_invalido"] += 1
                    continue
                st = STA.get(campos[12].strip().upper().replace(" ", "_"))
                if st is None:
                    quarentena["status_desconhecido"] += 1
                    continue
                da = data(campos[9], sistema)
                if da is None:
                    c_impossivel_valida += 1
                    continue
                nasc = data(campos[6], sistema)
                if nasc is None:
                    c_impossivel_valida += 1
                    continue
                idade = dc.year - nasc.year - ((dc.month, dc.day) < (nasc.month, nasc.day))
                if idade < 0 or idade > 120:
                    quarentena["idade_implausivel"] += 1
                    continue
                if (dc - da).days == 0:
                    antec_zero += 1
                status[i] = STATUS_COD.index(st)
                paciente[i] = int("".join(ch for ch in campos[1] if ch.isdigit()))
                mes[i] = (dc.year - 2025) * 12 + dc.month   # 12 = 2025-12, 13..23 = 2026-01..11

    # ------------------------------------------------------------- reincidência, na ordem do id
    # O gerador atribui agendamento_id em ordem de (data_consulta, hora_consulta): percorrer
    # os ids em ordem é percorrer a ordem que o job refined vai usar.
    hist = {}
    reinc = {k: [0, 0] for k in ["0", "1", "2", "3+"]}
    por_mes = {}
    for i in range(1, n + 1):
        s = status[i]
        if s < 0:
            continue
        pid = paciente[i]
        h = hist.get(pid, 0)
        chave = f"{2025 + (mes[i] - 1) // 12}-{(mes[i] - 1) % 12 + 1:02d}"
        pm = por_mes.setdefault(chave, [0, 0, 0])
        pm[0] += 1
        if STATUS_COD[s] in ("REALIZADO", "NO_SHOW"):
            k = str(h) if h < 3 else "3+"
            reinc[k][0] += 1
            pm[1] += 1
            if STATUS_COD[s] == "NO_SHOW":
                reinc[k][1] += 1
                pm[2] += 1
        if STATUS_COD[s] == "NO_SHOW":
            hist[pid] = h + 1

    trusted = sum(1 for i in range(1, n + 1) if status[i] >= 0)
    status_cont = {c: 0 for c in STATUS_COD}
    for i in range(1, n + 1):
        if status[i] >= 0:
            status_cont[STATUS_COD[status[i]]] += 1

    # ------------------------------------------------------------- itens
    fe = rel["fechamento"]
    item(total == rel["raw"]["linhas_total"] == fe["agendamentos_distintos"] + fe["reenvios"] + fe["pre_exportacoes"],
         f"linhas na raw = distintos + reenvios + pré-exportações: {total} = {fe['agendamentos_distintos']} + "
         f"{fe['reenvios']} + {fe['pre_exportacoes']}")
    item(distintos == fe["agendamentos_distintos"], f"agendamentos distintos no disco: {distintos}")
    item(linhas_sistema == rel["raw"]["linhas_por_sistema"], f"linhas por sistema: {linhas_sistema}")
    item(igual == rel["dedup"]["duplicatas_conteudo_igual"] and diferente == rel["dedup"]["duplicatas_conteudo_diferente"],
         f"duplicatas: {igual} com conteúdo igual, {diferente} com conteúdo diferente")
    item(quarentena == rel["quarentena"]["por_motivo"], f"quarentena por motivo: {quarentena}")
    item(trusted == rel["trusted"]["linhas"] and trusted + sum(quarentena.values()) == distintos,
         f"trusted + quarentena = distintos: {trusted} + {sum(quarentena.values())} = {distintos}")
    item(status_cont == rel["trusted"]["status_final"], f"status final na trusted: {status_cont}")
    item(linhas_lote == rel["lote_atrasado"]["linhas"], f"lote atrasado: {linhas_lote} linhas num arquivo separado")
    meses_lote = {k for k, v in rel["por_mes"].items() if v["trusted"] != v["trusted_sem_lote"]}
    item(meses_lote == {rel["lote_atrasado"]["mes_consulta"]},
         f"o lote muda uma única partição de mês da consulta: {sorted(meses_lote)}")
    item(c_fora_do_formato == 0 and c_datas > 0,
         f"sistema C: {c_datas} datas, {c_fora_do_formato} fora de MM/dd/yyyy (nenhuma ambígua no formato do sistema)")
    item(c_impossivel_valida == 0, "nenhuma data de agendamento ou de nascimento inválida fora da quarentena")
    item(antec_zero == rel["trusted"]["antecedencia_zero"] and antec_zero > 0.05 * trusted,
         f"antecedência zero: {antec_zero} consultas ({100 * antec_zero / trusted:.2f}% da trusted)")
    taxas = [100 * reinc[k][1] / reinc[k][0] for k in ["0", "1", "2", "3+"]]
    gab = [rel["taxa_por_reincidencia"][k]["taxa_no_show_pct"] for k in ["0", "1", "2", "3+"]]
    item(all(x < y for x, y in zip(taxas, taxas[1:])) and [round(t, 4) for t in taxas] == gab,
         "taxa cresce com a reincidência: " + " < ".join(f"{t:.2f}%" for t in taxas) + " (igual ao gabarito)")
    tx_mes = {k: 100 * v[2] / v[1] for k, v in por_mes.items()}
    top2 = sorted(tx_mes, key=tx_mes.get, reverse=True)[:2]
    item(set(top2) == {"2025-12", "2026-07"},
         f"picos de no-show: {top2[0]} ({tx_mes[top2[0]]:.2f}%) e {top2[1]} ({tx_mes[top2[1]]:.2f}%)")
    item(all(por_mes[k][0] == rel["por_mes"][k]["trusted"] for k in por_mes), "agendamentos por mês da consulta = gabarito")

    print(f"\n{'tudo confere' if falhas == 0 else f'{falhas} item(ns) com FALHA'}")
    return 0 if falhas == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
