#!/usr/bin/env python3
"""gerar_raw.py - gera a camada raw da Parte 2 (EDA262, Grupo 05) no layout do S3.

Parte de dados/gerar_agendamentos.py (Parte 1) e mantém as 10 unidades, as 5
especialidades, a prob_no_show e as grafias de cada sistema. Corrige os quatro
problemas descritos no DECISOES.md (D02, D04, D12 e D24):

  1. escrita em fluxo: gera um dia de consulta por vez e grava os arquivos à medida
     que eles fecham; a memória fica limitada a um dia de consultas e ao buffer das
     pré-exportações dos próximos 60 dias;
  2. período: consultas de --inicio a --fim, sem corte nem pilha no último dia;
  3. antecedência zero: distribuição com fração explícita de 0 dia;
  4. histórico em ordem cronológica: os dias andam em ordem e, dentro do dia, as
     consultas seguem hora e agendamento_id, então as faltas anteriores de cada
     paciente são de fato anteriores.

Saída (layout do bucket eda262-g05-lake-raw):

  <saida>/raw/agendamentos/sistema=<a|b|c>/dt=<dia de chegada>/parte-0001.csv
  <saida>/raw/agendamentos/sistema=<s>/dt=<dia>/parte-0002-reenvio.csv      (reenvio)
  <saida>/atrasado/agendamentos/sistema=b/dt=2026-07-15/parte-0002-atrasado.csv

Problemas plantados (DECISOES.md: D02, D04 e D12):

  pré-exportação  --pct-pre-exportacao dos agendamentos chega também em
                  dt = data_agendamento, com AGENDADO ou CONFIRMADO; o status final
                  chega em dt = data_consulta + 1, sempre num dia posterior.
  reenvio         o arquivo de --reenvio-sistema em --reenvio-dt chega de novo em
                  --reenvio-destino (padrão: o dia seguinte), com o mesmo conteúdo.
  lote atrasado   --lote-sistema, --lote-unidade, consultas de --lote-mes: todas as
                  linhas desses agendamentos saem da carga normal (inclusive a
                  pré-exportação) e o status final chega num único arquivo em --lote-dt.
  inválidas       --pct-invalidas dos agendamentos têm, na versão final, um de três
                  motivos: data_invalida, valor_invalido, status_desconhecido.
                  Nenhuma no recorte do lote nem nos agendamentos do arquivo reenviado.
  achado          não plantado: consultas antes do nascimento (paciente de 1 ano em
                  dezembro de 2025). O gabarito as conta como idade_implausivel (D25).

Gabarito: <relatorio> (relatorio-geracao.json), calculado com a mesma regra que o
pipeline vai usar: vence a última chegada (dt desc, nome do arquivo desc), a
validação vem depois da dedup e o histórico conta os NO_SHOW anteriores na ordem
(data_consulta, hora_consulta, agendamento_id). O script para com erro se
linhas na raw != agendamentos distintos + reenvios + pré-exportações.

Determinístico: mesma seed e mesmos parâmetros, mesmos bytes. Python 3.10+, sem
dependência externa.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import os
import shutil
import sys
from array import array
from datetime import date, timedelta
from decimal import Decimal, InvalidOperation
from pathlib import Path
import random

# ------------------------------------------------------------------ domínio (Parte 1)

ESPECIALIDADES = {
    "Cardiologia": ["Cardiologia", "CARDIOLOGIA", "Cardio", "CARD"],
    "Dermatologia": ["Dermatologia", "DERMATOLOGIA", "Derma"],
    "Ortopedia": ["Ortopedia", "ORTOPEDIA", "Orto"],
    "Pediatria": ["Pediatria", "PEDIATRIA", "Ped"],
    "Neurologia": ["Neurologia", "NEUROLOGIA", "Neuro"],
}
CANAIS = {
    "APP": ["APP", "app", "Aplicativo", "mobile"],
    "SITE": ["SITE", "site", "WEB", "Portal"],
    "TELEFONE": ["TELEFONE", "Telefone", "phone", "CALL"],
    "PRESENCIAL": ["PRESENCIAL", "Balcao", "BALCÃO", "frontdesk"],
}
STATUS = {
    "REALIZADO": ["REALIZADO", "Realizado", "DONE", "ATENDIDO"],
    "NO_SHOW": ["NO_SHOW", "No-Show", "no_show", "FALTOU", "AUSENTE"],
    "CANCELADO": ["CANCELADO", "Cancelado", "CANCELLED"],
    "AGENDADO": ["AGENDADO", "Agendado", "SCHEDULED"],
    "CONFIRMADO": ["CONFIRMADO", "Confirmado", "CONFIRMED"],
}
SEXO = {
    "MASCULINO": ["M", "Masculino", "masculino", "MALE", "Masc"],
    "FEMININO": ["F", "Feminino", "feminino", "FEMALE", "Fem"],
}
UNIDADES = [
    ("U001", "PE", "Nordeste"), ("U002", "BA", "Nordeste"), ("U003", "CE", "Nordeste"),
    ("U004", "SP", "Sudeste"), ("U005", "RJ", "Sudeste"), ("U006", "MG", "Sudeste"),
    ("U007", "PR", "Sul"), ("U008", "RS", "Sul"), ("U009", "GO", "Centro-Oeste"),
    ("U010", "DF", "Centro-Oeste"),
]
VALORES = {
    "Cardiologia": (220, 420), "Dermatologia": (160, 320), "Ortopedia": (200, 380),
    "Pediatria": (140, 280), "Neurologia": (260, 480),
}
TIPOS = ["ROTINA", "RETORNO", "PRIMEIRA_CONSULTA"]

# Antecedência (correção 3): fração explícita de 0 dia e uma faixa por grupo da secundária 2.
FAIXAS_ANTEC = [((0, 0), 0.08), ((1, 3), 0.15), ((4, 7), 0.17),
                ((8, 14), 0.22), ((15, 30), 0.24), ((31, 60), 0.14)]
ANTEC_MAX = 60

# Colunas de cada sistema (as da Parte 1).
COLUNAS = {
    "a": ["appointment_id", "patient_id", "clinic_id", "state", "region", "sex", "birth_date",
          "specialty", "doctor_id", "created_at", "appointment_date", "appointment_time",
          "status", "channel", "consultation_type", "price"],
    "b": ["id_agendamento", "id_paciente", "unidade", "uf", "regiao", "genero", "nascimento",
          "especialidade", "medico", "dt_marcacao", "dt_consulta", "horario", "situacao",
          "origem_agendamento", "tipo", "valor"],
    "c": ["booking", "patient", "branch", "uf", "macro_region", "gender", "dob", "service",
          "provider", "booked_on", "visit_date", "visit_time", "visit_status",
          "booking_channel", "visit_type", "amount"],
}
# Posição dos campos que os problemas plantados alteram (igual nos três sistemas).
I_DATA_CONSULTA, I_STATUS, I_VALOR = 10, 12, 15

# Formato de data é propriedade do sistema (plano, seção 5; resposta 1 da etapa 1).
FORMATOS_DATA = {"a": ["%Y-%m-%d"], "b": ["%d/%m/%Y", "%d-%m-%Y"], "c": ["%m/%d/%Y"]}
# Datas impossíveis no formato de cada sistema, para o motivo data_invalida.
DATAS_INVALIDAS = {"a": ["2026-02-30", "2026-04-31"], "b": ["30/02/2026", "31-04-2026"],
                   "c": ["02/30/2026", "04/31/2026"]}
VALORES_INVALIDOS = ["N/D", "--", "abc"]
STATUS_INVALIDOS = ["EM_ANALISE", "Pendente?", "???"]
MOTIVOS = ["data_invalida", "valor_invalido", "status_desconhecido"]
# Achado da checagem de faixa (escolha 33, decisão D25): não é plantado. A data de nascimento
# é sorteada a partir de 31/12/2026, então um paciente de 1 ano pode ter nascido depois de uma
# consulta de dezembro de 2025. A raw fica como está; o gabarito conta essas linhas como o job.
IDADE_MAX = 120
MOTIVOS_ACHADOS = ["idade_implausivel"]

NOME_FINAL = "parte-0001.csv"
NOME_REENVIO = "parte-0002-reenvio.csv"
NOME_ATRASADO = "parte-0002-atrasado.csv"


def prob_no_show(idade: int, sexo: str, mes: int, canal: str, historico: int, antecedencia: int) -> float:
    """A mesma regra de dados/gerar_agendamentos.py (Parte 1)."""
    p = 0.08
    if 22 <= idade <= 30:
        p += 0.05
    if sexo == "MASCULINO":
        p += 0.015
    if mes in (7, 12):
        p += 0.04
    if canal == "APP":
        p += 0.015
    if historico > 0:
        p += min(0.08, historico * 0.02)
    if antecedencia >= 30:
        p += 0.02
    return min(p, 0.40)


def data_fmt(d: date, sistema: str, rng: random.Random) -> str:
    fmts = FORMATOS_DATA[sistema]
    return d.strftime(fmts[0] if len(fmts) == 1 else rng.choice(fmts))


def moeda(v: float, sistema: str, rng: random.Random) -> str:
    if sistema == "b":
        return rng.choice([f"{v:.2f}".replace(".", ","), f"R$ {v:.2f}".replace(".", ","), str(round(v))])
    return f"{v:.2f}"


def uid(u: str, sistema: str) -> str:
    n = int(u[1:])
    return u if sistema == "a" else (f"Unidade {n}" if sistema == "b" else f"BRANCH-{n:03d}")


def pid(n: int, sistema: str) -> str:
    return f"P{n:06d}" if sistema == "a" else (str(n) if sistema == "b" else f"PAT-{n:06d}")


def mid(n: int, sistema: str) -> str:
    return f"M{n:04d}" if sistema == "a" else (f"MED-{n}" if sistema == "b" else f"DR{n:04d}")


def regiao_fmt(r: str, sistema: str) -> str:
    return r if sistema == "a" else (r.lower() if sistema == "b" else r.upper())


def tipo_fmt(t: str, sistema: str) -> str:
    return t if sistema == "a" else (t.title() if sistema == "b" else t.lower())


def valor_centavos(texto: str) -> int | None:
    """A regra value() de dados/normalizar_agendamentos.py, em centavos; None se inválido."""
    s = texto.strip().replace("R$", "").replace(" ", "")
    if "," in s and "." in s:
        s = s.replace(".", "").replace(",", ".")
    elif "," in s:
        s = s.replace(",", ".")
    try:
        return int((Decimal(s) * 100).quantize(Decimal("1")))
    except InvalidOperation:
        return None


def idade_em(nasc: date, ref: date) -> int:
    return ref.year - nasc.year - ((ref.month, ref.day) < (nasc.month, nasc.day))


def faixa_etaria(i: int) -> str:
    if i <= 17:
        return "0-17"
    if i <= 21:
        return "18-21"
    if i <= 30:
        return "22-30"
    if i <= 45:
        return "31-45"
    if i <= 60:
        return "46-60"
    return "61+"


def faixa_antec(d: int) -> str:
    for (a, b), _ in FAIXAS_ANTEC:
        if a <= d <= b:
            return "0" if b == 0 else (f"{a}-{b}" if b < ANTEC_MAX else "31+")
    return "31+"


def faixa_reinc(n: int) -> str:
    return str(n) if n < 3 else "3+"


def antiga_troca(texto: str) -> bool:
    """True se o parse_date da Parte 1 (dia antes de mês) leria esta data MM/dd/yyyy trocada."""
    mm, dd = int(texto[0:2]), int(texto[3:5])
    return dd <= 12 and mm != dd


class Taxa:
    """Acumula consultas, no-shows e impacto (só REALIZADO + NO_SHOW)."""

    __slots__ = ("consultas", "no_shows", "impacto")

    def __init__(self) -> None:
        self.consultas = 0
        self.no_shows = 0
        self.impacto = 0

    def soma(self, status: str, centavos: int) -> None:
        self.consultas += 1
        if status == "NO_SHOW":
            self.no_shows += 1
            self.impacto += centavos

    def json(self) -> dict:
        return {
            "consultas": self.consultas,
            "no_shows": self.no_shows,
            "taxa_no_show_pct": round(100 * self.no_shows / self.consultas, 4) if self.consultas else None,
            "impacto_financeiro": f"{Decimal(self.impacto) / 100:.2f}",
        }


def linha_csv(campos: list[str]) -> str:
    buf = io.StringIO()
    csv.writer(buf, lineterminator="\n").writerow(campos)
    return buf.getvalue()


def cabecalho(sistema: str) -> str:
    return linha_csv(COLUNAS[sistema])


def caminho(base: Path, sistema: str, dt: date, nome: str) -> Path:
    return base / "agendamentos" / f"sistema={sistema}" / f"dt={dt.isoformat()}" / nome


def parse_args(argv: list[str] | None) -> argparse.Namespace:
    aqui = Path(__file__).resolve().parent
    p = argparse.ArgumentParser(description="Gera a camada raw da Parte 2 no layout do S3.")
    p.add_argument("--agendamentos", type=int, default=1_000_000, help="agendamentos distintos")
    p.add_argument("--inicio", type=date.fromisoformat, default=date(2025, 12, 1), help="primeira consulta")
    p.add_argument("--fim", type=date.fromisoformat, default=date(2026, 11, 30), help="última consulta")
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--pacientes", type=int, default=0, help="0 = agendamentos // 4, como na Parte 1")
    p.add_argument("--pct-pre-exportacao", type=float, default=0.10)
    p.add_argument("--pct-invalidas", type=float, default=0.005)
    p.add_argument("--reenvio-sistema", choices=["a", "b", "c"], default="c")
    p.add_argument("--reenvio-dt", type=date.fromisoformat, default=date(2026, 3, 10),
                   help="dia de chegada do arquivo que é reenviado")
    p.add_argument("--reenvio-destino", type=date.fromisoformat, default=None,
                   help="dia em que ele chega de novo (padrão: o dia seguinte)")
    p.add_argument("--lote-sistema", choices=["a", "b", "c"], default="b")
    p.add_argument("--lote-unidade", default="U003")
    p.add_argument("--lote-mes", default="2026-06", help="AAAA-MM das consultas do lote")
    p.add_argument("--lote-dt", type=date.fromisoformat, default=date(2026, 7, 15))
    p.add_argument("--saida", type=Path, default=aqui / "saida")
    p.add_argument("--relatorio", type=Path, default=aqui / "relatorio-geracao.json")
    a = p.parse_args(argv)
    if a.reenvio_destino is None:
        a.reenvio_destino = a.reenvio_dt + timedelta(days=1)
    return a


def validar_args(a: argparse.Namespace) -> tuple[int, int]:
    if a.fim < a.inicio:
        sys.exit("--fim antes de --inicio")
    if not 0 <= a.pct_pre_exportacao < 1 or not 0 <= a.pct_invalidas < 1:
        sys.exit("percentuais entre 0 e 1")
    if a.lote_unidade not in [u for u, _, _ in UNIDADES]:
        sys.exit(f"--lote-unidade desconhecida: {a.lote_unidade}")
    ano, mes = (int(x) for x in a.lote_mes.split("-"))
    fim_lote = date(ano + (mes == 12), mes % 12 + 1, 1) - timedelta(days=1)
    if not (a.inicio <= date(ano, mes, 1) and fim_lote <= a.fim):
        sys.exit("--lote-mes precisa estar inteiro dentro do período")
    if a.lote_dt <= fim_lote + timedelta(days=1):
        sys.exit("--lote-dt precisa ser depois da chegada normal do último dia do lote")
    if a.reenvio_destino <= a.reenvio_dt:
        sys.exit("--reenvio-destino precisa ser depois de --reenvio-dt")
    for d in (a.reenvio_dt, a.reenvio_destino):
        if (d.year, d.month) in ((ano, mes), (fim_lote + timedelta(days=1)).timetuple()[:2]):
            sys.exit("o reenvio não pode cair no mês do lote nem no mês seguinte")
    return ano, mes


def main(argv: list[str] | None = None) -> int:
    a = parse_args(argv)
    lote_ano, lote_mes = validar_args(a)
    rng = random.Random(a.seed)
    n_pac = a.pacientes or max(1200, a.agendamentos // 4)

    raw = a.saida / "raw"
    atrasado = a.saida / "atrasado"
    if a.saida.exists():
        estranhos = [p.name for p in a.saida.iterdir() if p.name not in ("raw", "atrasado")]
        if estranhos:
            sys.exit(f"{a.saida} tem arquivos que não são deste gerador ({estranhos[:3]}); não apago")
        shutil.rmtree(a.saida)
    raw.mkdir(parents=True)
    atrasado.mkdir(parents=True)

    # Pacientes: idade de referência e sexo, como na Parte 1; arrays para caber em memória.
    ref = date(2026, 12, 31)
    nasc = array("i")
    sexo_pac = bytearray()
    for _ in range(n_pac):
        idade = rng.randint(1, 84)
        s = rng.choice(["MASCULINO", "FEMININO"])
        nasc.append((ref - timedelta(days=idade * 365 + rng.randint(0, 364))).toordinal())
        sexo_pac.append(0 if s == "MASCULINO" else 1)
    hist_real = array("H", bytes(2 * n_pac))     # faltas que aconteceram (alimenta a probabilidade)
    hist_trusted = array("H", bytes(2 * n_pac))  # faltas que a trusted vai ver (gabarito)

    # Quantos agendamentos por dia de consulta: sorteio uniforme no período.
    dias = (a.fim - a.inicio).days + 1
    por_dia = array("I", bytes(4 * dias))
    for _ in range(a.agendamentos):
        por_dia[rng.randrange(dias)] += 1

    pre_buffer: dict[tuple[str, date], list[str]] = {}   # pré-exportações por (sistema, dt)
    lote_linhas: list[str] = []
    criados: set[Path] = set()

    def anexar(arq: Path, sistema: str, linhas: list[str]) -> None:
        novo = arq not in criados
        if novo:
            arq.parent.mkdir(parents=True, exist_ok=True)
            criados.add(arq)
        with arq.open("a" if not novo else "w", encoding="utf-8", newline="") as f:
            if novo:
                f.write(cabecalho(sistema))
            f.writelines(linhas)

    def descarregar_pre(ate: date | None) -> None:
        for chave in [k for k in pre_buffer if ate is None or k[1] < ate]:
            sistema, dt = chave
            anexar(caminho(raw, sistema, dt, NOME_FINAL), sistema, pre_buffer.pop(chave))

    # ------------------------------------------------------------- contadores do gabarito
    g = {
        "pre_exportacoes": 0, "lote_linhas": 0, "reenvio_linhas": 0,
        "duplicatas_conteudo_diferente": 0, "duplicatas_conteudo_igual": 0,
        "regressoes_status_pelo_reenvio": 0, "invalidas_com_pre_exportacao_valida": 0,
    }
    invalidas = {m: 0 for m in MOTIVOS + MOTIVOS_ACHADOS}
    status_final: dict[str, int] = {s: 0 for s in STATUS}
    por_mes: dict[str, dict] = {}
    geral = Taxa()
    t_reinc = {k: Taxa() for k in ["0", "1", "2", "3+"]}
    t_canal = {k: Taxa() for k in CANAIS}
    t_antec = {faixa_antec(lo): Taxa() for (lo, _), _ in FAIXAS_ANTEC}
    antec_zero_trusted = 0
    c_trocas = {"linhas_c_na_trusted": 0, "linhas_com_alguma_data_trocada": 0,
                "consultas_que_mudariam_de_mes": 0}
    sistemas_trusted = {"a": 0, "b": 0, "c": 0}

    ant_faixas = [f for f, _ in FAIXAS_ANTEC]
    ant_pesos = [w for _, w in FAIXAS_ANTEC]
    proximo_id = 1
    RS, RX, RY = a.reenvio_sistema, a.reenvio_dt, a.reenvio_destino

    for i_dia in range(dias):
        dia = a.inicio + timedelta(days=i_dia)
        descarregar_pre(dia - timedelta(days=ANTEC_MAX))
        chegada_final = dia + timedelta(days=1)
        mes_chave = f"{dia.year}-{dia.month:02d}"
        no_lote_mes = (dia.year, dia.month) == (lote_ano, lote_mes)

        # 1. sorteia os agendamentos do dia e ordena por hora (o id segue a hora).
        consultas = []
        for _ in range(por_dia[i_dia]):
            sistema = rng.choices(["a", "b", "c"], weights=[0.40, 0.35, 0.25])[0]
            np_ = rng.randint(1, n_pac)
            unidade, uf, reg = rng.choice(UNIDADES)
            esp = rng.choice(list(ESPECIALIDADES))
            canal = rng.choice(list(CANAIS))
            tipo = rng.choice(TIPOS)
            lo, hi = rng.choices(ant_faixas, weights=ant_pesos)[0]
            ant = rng.randint(lo, hi)
            hora = f"{rng.randint(7, 18):02d}:{rng.choice([0, 15, 30, 45]):02d}"
            valor = round(rng.uniform(*VALORES[esp]), 2)
            med = rng.randint(1, 350)
            consultas.append((hora, sistema, np_, unidade, uf, reg, esp, canal, tipo, ant, valor, med))
        consultas.sort(key=lambda c: c[0])

        finais: dict[str, list[str]] = {"a": [], "b": [], "c": []}
        for (hora, sistema, np_, unidade, uf, reg, esp, canal, tipo, ant, valor, med) in consultas:
            ag = f"A{proximo_id:07d}"
            proximo_id += 1
            ip = np_ - 1
            n_dt = date.fromordinal(nasc[ip])
            sexo = "MASCULINO" if sexo_pac[ip] == 0 else "FEMININO"
            idade = idade_em(n_dt, dia)
            data_ag = dia - timedelta(days=ant)

            # 2. status pela regra da Parte 1, com o histórico cronológico (correção 4).
            pns = prob_no_show(idade, sexo, dia.month, canal, hist_real[ip], ant)
            x = rng.random()
            if x < pns:
                st = "NO_SHOW"
                hist_real[ip] += 1
            elif x < pns + 0.72:
                st = "REALIZADO"
            elif x < pns + 0.82:
                st = "CANCELADO"
            elif x < pns + 0.91:
                st = "CONFIRMADO"
            else:
                st = "AGENDADO"

            # 3. a linha do sistema, renderizada uma vez (as grafias são sorteadas aqui).
            base = [
                ag, pid(np_, sistema), uid(unidade, sistema), uf, regiao_fmt(reg, sistema),
                rng.choice(SEXO[sexo]), data_fmt(n_dt, sistema, rng), rng.choice(ESPECIALIDADES[esp]),
                mid(med, sistema), data_fmt(data_ag, sistema, rng), data_fmt(dia, sistema, rng), hora,
                rng.choice(STATUS[st]), rng.choice(CANAIS[canal]), tipo_fmt(tipo, sistema),
                moeda(valor, sistema, rng),
            ]

            em_lote = no_lote_mes and sistema == a.lote_sistema and unidade == a.lote_unidade
            pre = None
            if not em_lote and rng.random() < a.pct_pre_exportacao:
                pre_st = rng.choice(["AGENDADO", "CONFIRMADO"])
                pre = list(base)
                pre[I_STATUS] = rng.choice(STATUS[pre_st])
            no_reenvio = sistema == RS and (chegada_final == RX or (pre is not None and data_ag == RX))
            motivo = None
            if not em_lote and not no_reenvio and rng.random() < a.pct_invalidas:
                motivo = rng.choice(MOTIVOS)
            final = list(base)
            if motivo == "data_invalida":
                final[I_DATA_CONSULTA] = rng.choice(DATAS_INVALIDAS[sistema])
            elif motivo == "valor_invalido":
                final[I_VALOR] = rng.choice(VALORES_INVALIDOS)
            elif motivo == "status_desconhecido":
                final[I_STATUS] = rng.choice(STATUS_INVALIDOS)

            # 4. as versões que chegam e a vencedora: última chegada (dt, depois nome do arquivo).
            if em_lote:
                versoes = [(a.lote_dt, NOME_ATRASADO, final)]
                lote_linhas.append(linha_csv(final))
                g["lote_linhas"] += 1
            else:
                versoes = [(chegada_final, NOME_FINAL, final)]
                finais[sistema].append(linha_csv(final))
                if pre is not None:
                    if not data_ag < chegada_final:
                        sys.exit(f"{ag}: a pré-exportação não chegou antes do status final")
                    versoes.append((data_ag, NOME_FINAL, pre))
                    pre_buffer.setdefault((sistema, data_ag), []).append(linha_csv(pre))
                    g["pre_exportacoes"] += 1
                if sistema == RS:
                    if chegada_final == RX:
                        versoes.append((RY, NOME_REENVIO, final))
                    if pre is not None and data_ag == RX:
                        versoes.append((RY, NOME_REENVIO, pre))
            vence = max(versoes, key=lambda v: (v[0], v[1]))
            for v in versoes:
                if v is not vence:
                    if v[2] == vence[2]:
                        g["duplicatas_conteudo_igual"] += 1
                    else:
                        g["duplicatas_conteudo_diferente"] += 1
            conteudo = vence[2]
            venceu_pre = pre is not None and conteudo is pre
            if venceu_pre:
                g["regressoes_status_pelo_reenvio"] += 1

            # 5. o que a trusted vai ter: inválido vai para a quarentena, sem voltar à pré-exportação.
            if conteudo is final and motivo is not None:
                invalidas[motivo] += 1
                if pre is not None:
                    g["invalidas_com_pre_exportacao_valida"] += 1
                continue
            # a checagem de faixa do job (escolha 33): nascimento e consulta são iguais em todas
            # as versões, então a pré-exportação também seria implausível.
            if idade < 0 or idade > IDADE_MAX:
                invalidas["idade_implausivel"] += 1
                if em_lote:
                    sys.exit(f"{ag}: idade implausível dentro do lote atrasado")
                continue
            st_t = pre_st if venceu_pre else st
            status_final[st_t] += 1
            sistemas_trusted[sistema] += 1
            centavos = valor_centavos(conteudo[I_VALOR])
            m = por_mes.setdefault(mes_chave, {"trusted": 0, "lote": 0, "taxa": Taxa(), "taxa_sem_lote": Taxa()})
            m["trusted"] += 1
            if em_lote:
                m["lote"] += 1
            if ant == 0:
                antec_zero_trusted += 1
            if sistema == "c":
                c_trocas["linhas_c_na_trusted"] += 1
                datas = [conteudo[6], conteudo[9], conteudo[10]]
                if any(antiga_troca(d) for d in datas):
                    c_trocas["linhas_com_alguma_data_trocada"] += 1
                if antiga_troca(conteudo[10]):
                    c_trocas["consultas_que_mudariam_de_mes"] += 1
            reinc = hist_trusted[ip]
            if st_t in ("REALIZADO", "NO_SHOW"):
                for t in (geral, t_reinc[faixa_reinc(reinc)], t_canal[canal], t_antec[faixa_antec(ant)], m["taxa"]):
                    t.soma(st_t, centavos)
                if not em_lote:
                    m["taxa_sem_lote"].soma(st_t, centavos)
            if st_t == "NO_SHOW":
                hist_trusted[ip] += 1

        # 6. grava os status finais do dia (chegam no dia seguinte).
        for sistema, linhas in finais.items():
            if linhas:
                anexar(caminho(raw, sistema, chegada_final, NOME_FINAL), sistema, linhas)

    descarregar_pre(None)
    if proximo_id - 1 != a.agendamentos:
        sys.exit("contagem de agendamentos não fecha")

    # Lote atrasado: um único arquivo, separado do resto.
    if lote_linhas:
        anexar(caminho(atrasado, a.lote_sistema, a.lote_dt, NOME_ATRASADO), a.lote_sistema, lote_linhas)

    # Reenvio: o mesmo arquivo, byte a byte, chegando em outro dia.
    origem = caminho(raw, RS, RX, NOME_FINAL)
    if not origem.exists():
        sys.exit(f"o arquivo do reenvio não existe: {origem}")
    destino = caminho(raw, RS, RY, NOME_REENVIO)
    destino.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(origem, destino)
    with origem.open(encoding="utf-8", newline="") as f:
        g["reenvio_linhas"] = sum(1 for _ in csv.reader(f)) - 1

    # ------------------------------------------------------------- contagem no disco e fechamento
    def contar(base: Path) -> dict:
        r = {"arquivos": 0, "bytes": 0, "linhas": 0, "por_sistema": {"a": 0, "b": 0, "c": 0},
             "dt_min": None, "dt_max": None}
        for arq in sorted(base.rglob("*.csv")):
            sistema = arq.parent.parent.name.split("=")[1]
            dt = arq.parent.name.split("=")[1]
            with arq.open(encoding="utf-8", newline="") as f:
                n = sum(1 for _ in csv.reader(f)) - 1
            r["arquivos"] += 1
            r["bytes"] += arq.stat().st_size
            r["linhas"] += n
            r["por_sistema"][sistema] += n
            r["dt_min"] = min(r["dt_min"] or dt, dt)
            r["dt_max"] = max(r["dt_max"] or dt, dt)
        return r

    disco_raw = contar(raw)
    disco_lote = contar(atrasado)
    distintos = a.agendamentos
    esperado_total = distintos + g["reenvio_linhas"] + g["pre_exportacoes"]
    esperado_sem_lote = esperado_total - g["lote_linhas"]
    total_disco = disco_raw["linhas"] + disco_lote["linhas"]
    if total_disco != esperado_total or disco_raw["linhas"] != esperado_sem_lote:
        sys.exit(f"o gabarito NÃO fecha: disco={total_disco} (sem lote {disco_raw['linhas']}), "
                 f"esperado={esperado_total} (sem lote {esperado_sem_lote})")
    if g["duplicatas_conteudo_igual"] + g["duplicatas_conteudo_diferente"] != g["reenvio_linhas"] + g["pre_exportacoes"]:
        sys.exit("as duplicatas não fecham com reenvios + pré-exportações")
    if disco_lote["arquivos"] != 1:
        sys.exit("o lote atrasado precisa estar em um único arquivo")

    quarentena = sum(invalidas.values())
    trusted = distintos - quarentena
    if sum(status_final.values()) != trusted:
        sys.exit("status finais não fecham com a trusted")

    # Concentração das faltas por paciente (o que a trusted vê).
    faltas = sorted((h for h in hist_trusted if h > 0), reverse=True)
    total_faltas = sum(faltas)

    def fracao_para(pct: float) -> float:
        acum = 0
        for i, h in enumerate(faltas, 1):
            acum += h
            if acum >= pct * total_faltas:
                return round(100 * i / len(faltas), 4)
        return 100.0

    top10 = faltas[: max(1, len(faltas) // 10)]
    lote_part = f"ano={lote_ano}/mes={lote_mes:02d}"
    lote_mes_chave = f"{lote_ano}-{lote_mes:02d}"

    relatorio = {
        "parametros": {
            "agendamentos": a.agendamentos, "inicio": a.inicio.isoformat(), "fim": a.fim.isoformat(),
            "seed": a.seed, "pacientes": n_pac, "pct_pre_exportacao": a.pct_pre_exportacao,
            "pct_invalidas": a.pct_invalidas,
            "reenvio": {"sistema": RS, "dt_origem": RX.isoformat(), "dt_destino": RY.isoformat()},
            "lote": {"sistema": a.lote_sistema, "unidade": a.lote_unidade, "mes": a.lote_mes,
                     "dt": a.lote_dt.isoformat()},
            "formatos_data": {s: [f.replace("%Y", "yyyy").replace("%m", "MM").replace("%d", "dd") for f in fs]
                              for s, fs in FORMATOS_DATA.items()},
            "regra_dedup": "vence a última chegada: dt desc, nome do arquivo desc; validação depois da dedup",
        },
        "raw": {
            "linhas_total": total_disco,
            "linhas_sem_lote": disco_raw["linhas"],
            "linhas_por_sistema": {s: disco_raw["por_sistema"][s] + disco_lote["por_sistema"][s] for s in "abc"},
            "linhas_por_sistema_sem_lote": disco_raw["por_sistema"],
            "arquivos": disco_raw["arquivos"] + disco_lote["arquivos"],
            "bytes": disco_raw["bytes"] + disco_lote["bytes"],
            "dt_min": min(disco_raw["dt_min"], disco_lote["dt_min"] or disco_raw["dt_min"]),
            "dt_max": max(disco_raw["dt_max"], disco_lote["dt_max"] or disco_raw["dt_max"]),
        },
        "fechamento": {
            "formula": "linhas_raw = agendamentos_distintos + reenvios + pre_exportacoes",
            "agendamentos_distintos": distintos,
            "reenvios": g["reenvio_linhas"],
            "pre_exportacoes": g["pre_exportacoes"],
            "linhas_raw": total_disco,
            "fecha": True,
            "sem_lote": {"agendamentos_distintos": distintos - g["lote_linhas"],
                         "linhas_raw": disco_raw["linhas"], "fecha": True},
        },
        "dedup": {
            "duplicatas_removidas": g["reenvio_linhas"] + g["pre_exportacoes"],
            "duplicatas_conteudo_igual": g["duplicatas_conteudo_igual"],
            "duplicatas_conteudo_diferente": g["duplicatas_conteudo_diferente"],
            "regressoes_status_pelo_reenvio": g["regressoes_status_pelo_reenvio"],
        },
        "quarentena": {
            "total": quarentena,
            "por_motivo": invalidas,
            "plantados": MOTIVOS,
            "achados_da_checagem_de_faixa": MOTIVOS_ACHADOS,
            "invalidas_com_pre_exportacao_valida": g["invalidas_com_pre_exportacao_valida"],
        },
        "trusted": {
            "linhas": trusted,
            "formula": "trusted + quarentena = agendamentos_distintos",
            "por_sistema": sistemas_trusted,
            "status_final": status_final,
            "antecedencia_zero": antec_zero_trusted,
        },
        "lote_atrasado": {
            "sistema": a.lote_sistema, "unidade": a.lote_unidade, "mes_consulta": a.lote_mes,
            "dt": a.lote_dt.isoformat(), "arquivo": str(caminho(Path(""), a.lote_sistema, a.lote_dt, NOME_ATRASADO)),
            "linhas": g["lote_linhas"], "particao_trusted": lote_part,
            "trusted_mes_antes": por_mes[lote_mes_chave]["trusted"] - por_mes[lote_mes_chave]["lote"],
            "trusted_mes_depois": por_mes[lote_mes_chave]["trusted"],
        },
        "pergunta_principal": geral.json(),
        "por_mes": {k: {"trusted": v["trusted"], "trusted_sem_lote": v["trusted"] - v["lote"],
                        **v["taxa"].json(), "sem_lote": v["taxa_sem_lote"].json()}
                    for k, v in sorted(por_mes.items())},
        "taxa_por_reincidencia": {k: v.json() for k, v in t_reinc.items()},
        "taxa_por_canal": {k: v.json() for k, v in t_canal.items()},
        "taxa_por_antecedencia": {k: v.json() for k, v in t_antec.items()},
        "concentracao_faltas": {
            "pacientes": n_pac, "pacientes_com_falta": len(faltas), "faltas": total_faltas,
            "pct_pacientes_com_falta_para_50pct_das_faltas": fracao_para(0.5),
            "pct_pacientes_com_falta_para_80pct_das_faltas": fracao_para(0.8),
            "pct_faltas_nos_10pct_mais_faltosos": round(100 * sum(top10) / total_faltas, 4) if total_faltas else None,
        },
        "sistema_c_regra_antiga": c_trocas,
    }
    a.relatorio.write_text(json.dumps(relatorio, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    h = hashlib.sha256()
    for arq in sorted(p for p in a.saida.rglob("*") if p.is_file()):
        h.update(arq.relative_to(a.saida).as_posix().encode())
        h.update(arq.read_bytes())
    print(json.dumps({
        "linhas_raw": total_disco, "linhas_sem_lote": disco_raw["linhas"],
        "arquivos": relatorio["raw"]["arquivos"], "bytes": relatorio["raw"]["bytes"],
        "trusted": trusted, "quarentena": quarentena, "lote": g["lote_linhas"],
        "sha256_saida": h.hexdigest(), "relatorio": str(a.relatorio),
    }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
