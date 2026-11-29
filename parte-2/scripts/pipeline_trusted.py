# pipeline_trusted.py - job Glue eda262-g05-raw-para-trusted (PLANO-PARTE-2.md, seções 5 e 7).
#
# ENTRADA ....... s3://<raw>/agendamentos/sistema=<a|b|c>/dt=<dia de chegada>/*.csv
#                 os CSVs como chegaram, com o cabeçalho e as grafias de cada sistema.
# PROCESSAMENTO . (adaptado de LAB05/terraform/scripts/pipeline-corridas.py)
#   1. lê os três sistemas com schema explícito (16 colunas string), com dt e o nome do arquivo;
#   2. dedup por agendamento_id: vence a última chegada (dt desc, arquivo desc; escolha 10);
#   3. normaliza a versão vencedora, com o formato de data do próprio sistema (escolha 23);
#   4. checagem de domínio e de faixa DEPOIS da dedup (escolha 33, lição da AV1): a primeira
#      regra violada vira o motivo, e a linha vai para a quarentena;
#   5. grava a trusted com sobrescrita dinâmica de partição (ano/mes da consulta); --MESES
#      escolhe as partições: todos, ou AAAA-MM[,AAAA-MM...] para o backfill (escolha 16).
# SAÍDA ......... s3://<trusted>/agendamentos/ano=AAAA/mes=MM/part-*.snappy.parquet
#                 s3://<trusted>/quarentena/ (Parquet com o motivo; só em MESES=todos)
#                 s3://<pipeline>/relatorios/raw-para-trusted.json (+ cópia por execução)
#
# As tabelas estão declaradas no Terraform, com partition projection: o job não registra nada
# no catálogo e lê e grava direto no S3 (o Lake Formation não entra no caminho do job).

import json
import sys
from datetime import date, datetime, timezone

import boto3
from awsglue.context import GlueContext
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import Window
from pyspark.sql import functions as F
from pyspark.sql import types as T

import regras as R

args = getResolvedOptions(sys.argv, ["BUCKET_RAW", "BUCKET_TRUSTED", "BUCKET_PIPELINE",
                                     "MESES", "PERIODO_INICIO", "PERIODO_FIM"])
RUN_ID = getResolvedOptions(sys.argv, ["JOB_RUN_ID"])["JOB_RUN_ID"] if "--JOB_RUN_ID" in sys.argv else "local"
MESES = args["MESES"].strip()
INICIO = date.fromisoformat(args["PERIODO_INICIO"])
FIM = date.fromisoformat(args["PERIODO_FIM"])
if MESES != "todos":
    for m in MESES.split(","):
        datetime.strptime(m.strip(), "%Y-%m")   # falha cedo com MESES malformado
TRUSTED = f"s3://{args['BUCKET_TRUSTED']}/agendamentos/"
QUARENTENA = f"s3://{args['BUCKET_TRUSTED']}/quarentena/"

sc = SparkContext.getOrCreate()
spark = GlueContext(sc).spark_session
spark.conf.set("spark.sql.session.timeZone", "UTC")
spark.conf.set("spark.sql.sources.partitionColumnTypeInference.enabled", "false")
spark.conf.set("spark.sql.sources.partitionOverwriteMode", "dynamic")  # troca só as partições escritas
spark.conf.set("spark.sql.legacy.timeParserPolicy", "CORRECTED")       # 02/30/2026 vira nulo
spark.conf.set("spark.sql.ansi.enabled", "false")                       # cast inválido vira nulo


def mapa(d):
    return F.create_map(*[F.lit(x) for kv in d.items() for x in kv])


def chave(c):
    return F.upper(F.regexp_replace(F.trim(c), " ", "_"))


# ---------------------------------------------------------------- 1. LER os três sistemas
partes = []
for s in R.SISTEMAS:
    schema = T.StructType([T.StructField(c, T.StringType()) for c in R.COLUNAS[s]])
    base = f"s3://{args['BUCKET_RAW']}/agendamentos/sistema={s}/"
    df = (spark.read.option("header", "true").option("quote", '"').option("escape", '"')
          .option("basePath", base).schema(schema).csv(base))
    df = df.select(*[F.col(orig).alias(canon) for orig, canon in zip(R.COLUNAS[s], R.CANONICAS)],
                   F.col("dt"), F.element_at(F.split(F.input_file_name(), "/"), -1).alias("arquivo"))
    partes.append(df.withColumn("sistema", F.lit(s)))
raw = partes[0].unionByName(partes[1]).unionByName(partes[2])
raw = raw.withColumn("_conteudo", F.sha2(F.concat_ws("\u001f", *[F.coalesce(F.col(c), F.lit("")) for c in R.CANONICAS]), 256))
raw.cache()
linhas_raw = raw.count()
linhas_por_sistema = {r["sistema"]: r["count"] for r in raw.groupBy("sistema").count().collect()}

# ---------------------------------------------------------------- 2. DEDUP: vence a última chegada
w = Window.partitionBy("agendamento_id").orderBy(F.col("dt").desc(), F.col("arquivo").desc())
ranqueado = raw.withColumn("_n", F.row_number().over(w)).withColumn(
    "_conteudo_vencedor", F.first("_conteudo").over(w.rowsBetween(Window.unboundedPreceding, Window.unboundedFollowing)))
perdedoras = ranqueado.filter("_n > 1")
dup = perdedoras.agg(F.count(F.lit(1)).alias("removidas"),
                     F.sum(F.when(F.col("_conteudo") != F.col("_conteudo_vencedor"), 1).otherwise(0)).alias("diferentes")).first()
vencedoras = ranqueado.filter("_n = 1").drop("_n", "_conteudo", "_conteudo_vencedor")


# ---------------------------------------------------------------- 3. NORMALIZAR (formato pelo sistema)
def data_do_sistema(c):
    expr = None
    for s in R.SISTEMAS:
        fmts = R.FORMATOS_SPARK[s]
        parse = F.coalesce(*[F.to_date(F.trim(F.col(c)), f) for f in fmts]) if len(fmts) > 1 else F.to_date(F.trim(F.col(c)), fmts[0])
        expr = F.when(F.col("sistema") == s, parse) if expr is None else expr.when(F.col("sistema") == s, parse)
    return expr


def numero(c):
    s = F.regexp_replace(F.regexp_replace(F.col(c), "R\\$", ""), " ", "")
    s = F.when(s.contains(",") & s.contains("."), F.regexp_replace(F.regexp_replace(s, "\\.", ""), ",", ".")) \
         .when(s.contains(","), F.regexp_replace(s, ",", ".")).otherwise(s)
    return s.cast(T.DecimalType(10, 2))


def digitos(c):
    return F.regexp_extract(F.col(c), "(\\d+)", 1)


unidade = F.concat(F.lit("U"), F.lpad(digitos("unidade_raw").cast("int").cast("string"), 3, "0"))
uf = F.create_map(*[F.lit(x) for k, (e, _) in R.UNIDADES.items() for x in (k, e)])
regiao = F.create_map(*[F.lit(x) for k, (_, g) in R.UNIDADES.items() for x in (k, g)])

n = (vencedoras
     .withColumn("data_consulta", data_do_sistema("data_consulta_raw"))
     .withColumn("data_agendamento", data_do_sistema("data_agendamento_raw"))
     .withColumn("nascimento", data_do_sistema("nascimento_raw"))
     .withColumn("valor_consulta", numero("valor_raw"))
     .withColumn("status", mapa(R.STATUS)[chave(F.col("status_raw"))])
     .withColumn("sexo", mapa(R.SEXO)[chave(F.col("sexo_raw"))])
     .withColumn("canal_agendamento", mapa(R.CANAL)[chave(F.col("canal_raw"))])
     .withColumn("especialidade", mapa(R.ESPECIALIDADE)[chave(F.col("especialidade_raw"))])
     .withColumn("_unidade", unidade)
     .withColumn("unidade_id", F.when(uf[F.col("_unidade")].isNotNull(), F.col("_unidade")))
     .withColumn("estado_unidade", uf[F.col("unidade_id")])
     .withColumn("regiao_unidade", regiao[F.col("unidade_id")])
     .withColumn("paciente_id", F.concat(F.lit("P"), F.lpad(digitos("paciente_raw").cast("int").cast("string"), 6, "0")))
     .withColumn("profissional_id", F.concat(F.lit("M"), F.lpad(digitos("profissional_raw").cast("int").cast("string"), 4, "0")))
     .withColumn("hora_consulta", F.trim(F.col("hora_consulta")))
     .withColumn("tipo_consulta", chave(F.col("tipo_raw")))
     .withColumn("dias_antecedencia", F.datediff("data_consulta", "data_agendamento"))
     .withColumn("idade", F.floor(F.months_between("data_consulta", "nascimento") / 12).cast("int"))
     .withColumn("sistema_origem", mapa(R.SISTEMA_ORIGEM)[F.col("sistema")])
     .withColumn("chegada", F.to_date("dt")))
# months_between conta meses fracionados; a idade em anos completos é a mesma de regras.idade().

faixa = None
for lo, hi, nome in R.FAIXAS_ETARIAS:
    cond = F.col("idade").between(lo, hi)
    faixa = F.when(cond, nome) if faixa is None else faixa.when(cond, nome)
n = n.withColumn("faixa_etaria", faixa)

# ---------------------------------------------------------------- 4. CHECAGEM de domínio e de faixa
faixa_valor = None
for esp, (lo, hi) in R.FAIXA_VALOR.items():
    cond = (F.col("especialidade") == esp) & ~F.col("valor_consulta").between(lo, hi)
    faixa_valor = cond if faixa_valor is None else (faixa_valor | cond)
condicoes = {
    "data_invalida": F.col("data_consulta").isNull() | F.col("data_agendamento").isNull() | F.col("nascimento").isNull(),
    "valor_invalido": F.col("valor_consulta").isNull(),
    "status_desconhecido": F.col("status").isNull(),
    "sexo_desconhecido": F.col("sexo").isNull(),
    "canal_desconhecido": F.col("canal_agendamento").isNull(),
    "especialidade_desconhecida": F.col("especialidade").isNull(),
    "unidade_desconhecida": F.col("unidade_id").isNull(),
    "antecedencia_negativa": F.col("dias_antecedencia") < 0,
    "marcacao_posterior_a_consulta": F.col("data_agendamento") > F.col("data_consulta"),
    "consulta_fora_do_periodo": ~F.col("data_consulta").between(F.lit(INICIO), F.lit(FIM)),
    "valor_fora_da_faixa": faixa_valor,
    "idade_implausivel": (F.col("idade") < 0) | (F.col("idade") > R.IDADE_MAX),
}
assert list(condicoes) == R.MOTIVOS, "a ordem das regras precisa ser a de regras.MOTIVOS"
motivo = None
for nome in R.MOTIVOS:   # a primeira regra violada é o motivo
    motivo = F.when(condicoes[nome], nome) if motivo is None else motivo.when(condicoes[nome], nome)
n = n.withColumn("motivo", motivo).cache()

por_motivo = {m: 0 for m in R.MOTIVOS}
for r in n.filter(F.col("motivo").isNotNull()).groupBy("motivo").count().collect():
    por_motivo[r["motivo"]] = r["count"]

# A medida da D03: linhas válidas do C cuja data a regra antiga (dia antes do mês) leria trocada.
def trocada(c):
    lida_antiga = F.to_date(F.trim(F.col(c)), "dd/MM/yyyy")
    return lida_antiga.isNotNull() & (lida_antiga != F.to_date(F.trim(F.col(c)), "MM/dd/yyyy"))

c_validas = n.filter((F.col("sistema") == "c") & F.col("motivo").isNull())
d03 = c_validas.agg(
    F.count(F.lit(1)).alias("linhas_c_na_trusted"),
    F.sum(F.when(trocada("data_consulta_raw") | trocada("data_agendamento_raw") | trocada("nascimento_raw"), 1).otherwise(0)).alias("com_alguma_data_trocada"),
    F.sum(F.when(trocada("data_consulta_raw"), 1).otherwise(0)).alias("consultas_que_mudariam_de_mes")).first()

# ---------------------------------------------------------------- 5. GRAVAR
COLUNAS_TRUSTED = ["agendamento_id", "paciente_id", "unidade_id", "estado_unidade", "regiao_unidade",
                   "sexo", "faixa_etaria", "especialidade", "profissional_id", "data_agendamento",
                   "data_consulta", "hora_consulta", "status", "canal_agendamento", "tipo_consulta",
                   "valor_consulta", "dias_antecedencia", "sistema_origem", "chegada"]
validas = (n.filter(F.col("motivo").isNull())
           .withColumn("ano", F.date_format("data_consulta", "yyyy"))
           .withColumn("mes", F.date_format("data_consulta", "MM"))
           .select(*COLUNAS_TRUSTED, "ano", "mes"))
if MESES != "todos":
    pedidos = [m.strip() for m in MESES.split(",")]
    validas = validas.filter(F.concat_ws("-", "ano", "mes").isin(pedidos))

gravar = validas.repartition("ano", "mes")
gravadas = gravar.count()
gravar.write.mode("overwrite").partitionBy("ano", "mes").option("compression", "snappy").parquet(TRUSTED)

if MESES == "todos":   # a quarentena é a foto da raw inteira; o backfill não mexe nela
    (n.filter(F.col("motivo").isNotNull())
     .select("agendamento_id", "sistema", "dt", "arquivo", "motivo", *R.CANONICAS[1:])
     .coalesce(1).write.mode("overwrite").option("compression", "snappy").parquet(QUARENTENA))

# ---------------------------------------------------------------- 6. CONFERIR e relatar
tabela = spark.read.parquet(TRUSTED)
por_mes = {}
for r in (tabela.groupBy("ano", "mes")
          .agg(F.count(F.lit(1)).alias("linhas"),
               F.sum(F.when(F.col("status").isin("REALIZADO", "NO_SHOW"), 1).otherwise(0)).alias("consultas"),
               F.sum(F.when(F.col("status") == "NO_SHOW", 1).otherwise(0)).alias("no_shows"),
               F.sum(F.when(F.col("status") == "NO_SHOW", F.col("valor_consulta"))).alias("impacto"))
          .orderBy("ano", "mes").collect()):
    por_mes[f"{r['ano']}-{r['mes']}"] = {"linhas": r["linhas"], "consultas": r["consultas"],
                                         "no_shows": r["no_shows"], "impacto_financeiro": f"{r['impacto'] or 0:.2f}"}
na_tabela = tabela.count()
distintos_na_tabela = tabela.select("agendamento_id").distinct().count()
distintos = vencedoras.count()
quarentena = sum(por_motivo.values())

relatorio = {
    "job": "eda262-g05-raw-para-trusted", "run_id": RUN_ID,
    "quando": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    "meses": MESES, "periodo": [INICIO.isoformat(), FIM.isoformat()],
    "regra_dedup": R.DESEMPATE,
    "linhas_lidas_da_raw": linhas_raw,
    "linhas_por_sistema": linhas_por_sistema,
    "agendamentos_distintos": distintos,
    "duplicatas_removidas": dup["removidas"] or 0,
    "duplicatas_conteudo_diferente": dup["diferentes"] or 0,
    "quarentena_por_motivo": por_motivo,
    "quarentena_total": quarentena,
    "trusted_validas_na_raw": distintos - quarentena,
    "linhas_gravadas_neste_run": gravadas,
    "linhas_na_tabela": na_tabela,
    "agendamentos_distintos_na_tabela": distintos_na_tabela,
    "por_mes": por_mes,
    "sistema_c_regra_antiga": {k: d03[k] or 0 for k in ("linhas_c_na_trusted", "com_alguma_data_trocada", "consultas_que_mudariam_de_mes")},
}
texto = json.dumps(relatorio, indent=2, ensure_ascii=False)
print(texto)
s3 = boto3.client("s3")
for chave_s3 in ("relatorios/raw-para-trusted.json", f"relatorios/execucoes/raw-para-trusted-{RUN_ID}.json"):
    s3.put_object(Bucket=args["BUCKET_PIPELINE"], Key=chave_s3, Body=texto.encode("utf-8"),
                  ContentType="application/json")
