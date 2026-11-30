"""regras.py - as regras da trusted num lugar só (PLANO-PARTE-2.md, seções 5 e 7; escolhas 23, 24 e 33).

Usado de dois jeitos:
  - pelos jobs Glue (pipeline_trusted.py e pipeline_refined.py), via --extra-py-files: os jobs
    constroem as expressões Spark a partir destas tabelas, então domínio, faixas e formatos
    existem em um único arquivo;
  - pelo teste local (parte-2/testes/testar_regras.py), em Python puro, com as funções
    normalizar() e motivo() abaixo, que aplicam as mesmas tabelas linha a linha.

Sem dependência externa: só a biblioteca padrão.
"""

from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal, InvalidOperation

SISTEMAS = ("a", "b", "c")

# Colunas de cada sistema, na ordem do arquivo, e o nome canônico de cada posição.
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
CANONICAS = ["agendamento_id", "paciente_raw", "unidade_raw", "uf_raw", "regiao_raw", "sexo_raw",
             "nascimento_raw", "especialidade_raw", "profissional_raw", "data_agendamento_raw",
             "data_consulta_raw", "hora_consulta", "status_raw", "canal_raw", "tipo_raw", "valor_raw"]

# O formato de data é propriedade do sistema (escolha 23). Formatos do Spark e do Python.
FORMATOS_SPARK = {"a": ["yyyy-MM-dd"], "b": ["dd/MM/yyyy", "dd-MM-yyyy"], "c": ["MM/dd/yyyy"]}
FORMATOS_PY = {"a": ["%Y-%m-%d"], "b": ["%d/%m/%Y", "%d-%m-%Y"], "c": ["%m/%d/%Y"]}

# Domínios fechados (mapas de grafia -> valor canônico), herdados de dados/normalizar_agendamentos.py.
SEXO = {"M": "MASCULINO", "MASC": "MASCULINO", "MASCULINO": "MASCULINO", "MALE": "MASCULINO",
        "F": "FEMININO", "FEM": "FEMININO", "FEMININO": "FEMININO", "FEMALE": "FEMININO"}
STATUS = {"NO_SHOW": "NO_SHOW", "NO-SHOW": "NO_SHOW", "FALTOU": "NO_SHOW", "AUSENTE": "NO_SHOW",
          "REALIZADO": "REALIZADO", "DONE": "REALIZADO", "ATENDIDO": "REALIZADO",
          "CANCELADO": "CANCELADO", "CANCELLED": "CANCELADO", "AGENDADO": "AGENDADO",
          "SCHEDULED": "AGENDADO", "CONFIRMADO": "CONFIRMADO", "CONFIRMED": "CONFIRMADO"}
ESPECIALIDADE = {"CARDIOLOGIA": "Cardiologia", "CARDIO": "Cardiologia", "CARD": "Cardiologia",
                 "DERMATOLOGIA": "Dermatologia", "DERMA": "Dermatologia",
                 "ORTOPEDIA": "Ortopedia", "ORTO": "Ortopedia",
                 "PEDIATRIA": "Pediatria", "PED": "Pediatria",
                 "NEUROLOGIA": "Neurologia", "NEURO": "Neurologia"}
CANAL = {"APP": "APP", "APLICATIVO": "APP", "MOBILE": "APP", "SITE": "SITE", "WEB": "SITE",
         "PORTAL": "SITE", "TELEFONE": "TELEFONE", "PHONE": "TELEFONE", "CALL": "TELEFONE",
         "PRESENCIAL": "PRESENCIAL", "BALCAO": "PRESENCIAL", "BALCÃO": "PRESENCIAL",
         "FRONTDESK": "PRESENCIAL"}
TIPO = {"ROTINA": "ROTINA", "RETORNO": "RETORNO", "PRIMEIRA_CONSULTA": "PRIMEIRA_CONSULTA"}
# Tabela de unidades: UF e região vêm daqui, e não da grafia de cada sistema.
UNIDADES = {"U001": ("PE", "Nordeste"), "U002": ("BA", "Nordeste"), "U003": ("CE", "Nordeste"),
            "U004": ("SP", "Sudeste"), "U005": ("RJ", "Sudeste"), "U006": ("MG", "Sudeste"),
            "U007": ("PR", "Sul"), "U008": ("RS", "Sul"), "U009": ("GO", "Centro-Oeste"),
            "U010": ("DF", "Centro-Oeste")}
SISTEMA_ORIGEM = {"a": "SISTEMA_A", "b": "SISTEMA_B", "c": "SISTEMA_C"}

# Faixa plausível de valor por especialidade, em reais (a mesma do gerador).
FAIXA_VALOR = {"Cardiologia": (220, 420), "Dermatologia": (160, 320), "Ortopedia": (200, 380),
               "Pediatria": (140, 280), "Neurologia": (260, 480)}
IDADE_MAX = 120

# Faixas da refined.
FAIXAS_ETARIAS = [(0, 17, "0-17"), (18, 21, "18-21"), (22, 30, "22-30"), (31, 45, "31-45"),
                  (46, 60, "46-60"), (61, IDADE_MAX, "61+")]
FAIXAS_ANTECEDENCIA = [(0, 0, "0"), (1, 3, "1-3"), (4, 7, "4-7"), (8, 14, "8-14"), (15, 30, "15-30")]
FAIXA_ANTECEDENCIA_RESTO = "31+"
FAIXAS_REINCIDENCIA = ["0", "1", "2", "3+"]

# A checagem de faixa e de domínio (escolha 33), na ordem em que é aplicada. A primeira regra
# violada é o motivo da quarentena; o relatório traz a contagem de todas, inclusive zero.
# antecedencia_negativa e marcacao_posterior_a_consulta são a mesma condição escrita de dois
# jeitos (o professor pediu as duas): a segunda nunca conta, porque a primeira pega antes.
MOTIVOS = [
    "data_invalida",                  # data da consulta, da marcação ou de nascimento fora do formato do sistema
    "valor_invalido",                 # valor que não vira número
    "status_desconhecido",            # status fora do domínio
    "sexo_desconhecido",
    "canal_desconhecido",
    "especialidade_desconhecida",
    "unidade_desconhecida",           # fora de U001 a U010
    "antecedencia_negativa",          # data_consulta - data_agendamento < 0
    "marcacao_posterior_a_consulta",  # data_agendamento > data_consulta
    "consulta_fora_do_periodo",       # fora do período declarado
    "valor_fora_da_faixa",            # fora da faixa da especialidade
    "idade_implausivel",              # negativa ou acima de IDADE_MAX
]

# Desempate da dedup: vence a última chegada (dt desc) e, no mesmo dt, o maior nome de arquivo.
DESEMPATE = "dt desc, arquivo desc"


# ----------------------------------------------------------------------------- Python puro

def chave(texto: str) -> str:
    return texto.strip().upper().replace(" ", "_")


def data(texto: str, sistema: str) -> date | None:
    for fmt in FORMATOS_PY[sistema]:
        try:
            return datetime.strptime(texto.strip(), fmt).date()
        except ValueError:
            pass
    return None


def valor(texto: str) -> Decimal | None:
    s = texto.strip().replace("R$", "").replace(" ", "")
    if "," in s and "." in s:
        s = s.replace(".", "").replace(",", ".")
    elif "," in s:
        s = s.replace(",", ".")
    try:
        return Decimal(s).quantize(Decimal("0.01"))
    except InvalidOperation:
        return None


def digitos(texto: str) -> int | None:
    d = "".join(ch for ch in texto if ch.isdigit())
    return int(d) if d else None


def idade(nascimento: date, ref: date) -> int:
    return ref.year - nascimento.year - ((ref.month, ref.day) < (nascimento.month, nascimento.day))


def faixa_etaria(i: int) -> str | None:
    for lo, hi, nome in FAIXAS_ETARIAS:
        if lo <= i <= hi:
            return nome
    return None


def faixa_antecedencia(d: int) -> str:
    for lo, hi, nome in FAIXAS_ANTECEDENCIA:
        if lo <= d <= hi:
            return nome
    return FAIXA_ANTECEDENCIA_RESTO


def faixa_reincidencia(n: int) -> str:
    return str(n) if n < 3 else "3+"


def normalizar(campos: list[str], sistema: str, formatos: dict | None = None) -> dict:
    """Uma linha da raw (16 campos) -> o registro canônico, com None onde não normaliza.

    formatos permite trocar o formato de data (o teste usa isso para injetar o erro da AV1).
    """
    fmts = formatos or FORMATOS_PY

    def d(texto: str) -> date | None:
        for fmt in fmts[sistema]:
            try:
                return datetime.strptime(texto.strip(), fmt).date()
            except ValueError:
                pass
        return None

    r = dict(zip(CANONICAS, campos))
    u = digitos(r["unidade_raw"])
    unidade = f"U{u:03d}" if u is not None else None
    p = digitos(r["paciente_raw"])
    m = digitos(r["profissional_raw"])
    dc, da, nasc = d(r["data_consulta_raw"]), d(r["data_agendamento_raw"]), d(r["nascimento_raw"])
    reg = {
        "agendamento_id": r["agendamento_id"].strip(),
        "paciente_id": f"P{p:06d}" if p is not None else None,
        "unidade_id": unidade if unidade in UNIDADES else None,
        "sexo": SEXO.get(chave(r["sexo_raw"])),
        "especialidade": ESPECIALIDADE.get(chave(r["especialidade_raw"])),
        "profissional_id": f"M{m:04d}" if m is not None else None,
        "data_agendamento": da,
        "data_consulta": dc,
        "nascimento": nasc,
        "hora_consulta": r["hora_consulta"].strip(),
        "status": STATUS.get(chave(r["status_raw"])),
        "canal_agendamento": CANAL.get(chave(r["canal_raw"])),
        "tipo_consulta": TIPO.get(chave(r["tipo_raw"]), chave(r["tipo_raw"])),
        "valor_consulta": valor(r["valor_raw"]),
        "sistema_origem": SISTEMA_ORIGEM[sistema],
    }
    reg["dias_antecedencia"] = (dc - da).days if dc and da else None
    reg["idade"] = idade(nasc, dc) if dc and nasc else None
    reg["faixa_etaria"] = faixa_etaria(reg["idade"]) if reg["idade"] is not None else None
    return reg


def motivo(reg: dict, inicio: date, fim: date) -> str | None:
    """A primeira regra de MOTIVOS que o registro viola, ou None se ele vai para a trusted."""
    if reg["data_consulta"] is None or reg["data_agendamento"] is None or reg["nascimento"] is None:
        return "data_invalida"
    if reg["valor_consulta"] is None:
        return "valor_invalido"
    if reg["status"] is None:
        return "status_desconhecido"
    if reg["sexo"] is None:
        return "sexo_desconhecido"
    if reg["canal_agendamento"] is None:
        return "canal_desconhecido"
    if reg["especialidade"] is None:
        return "especialidade_desconhecida"
    if reg["unidade_id"] is None:
        return "unidade_desconhecida"
    if reg["dias_antecedencia"] < 0:
        return "antecedencia_negativa"
    if reg["data_agendamento"] > reg["data_consulta"]:
        return "marcacao_posterior_a_consulta"
    if not inicio <= reg["data_consulta"] <= fim:
        return "consulta_fora_do_periodo"
    lo, hi = FAIXA_VALOR[reg["especialidade"]]
    if not lo <= reg["valor_consulta"] <= hi:
        return "valor_fora_da_faixa"
    if reg["idade"] < 0 or reg["idade"] > IDADE_MAX:
        return "idade_implausivel"
    return None
