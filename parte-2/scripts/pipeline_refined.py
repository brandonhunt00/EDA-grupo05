# pipeline_refined.py - job Glue eda262-g05-trusted-para-refined (PLANO-PARTE-2.md, seção 8 e D11).
#
# ENTRADA ....... s3://<trusted>/agendamentos/ano=AAAA/mes=MM/ (a trusted inteira)
# PROCESSAMENTO . (adaptado de LAB06/terraform/scripts/refinar-madrugada.py)
#   1. no_shows_anteriores de cada agendamento: NO_SHOW do mesmo paciente estritamente antes,
#      na ordem (data_consulta, hora_consulta, agendamento_id), sobre o histórico inteiro da
#      trusted. Por isso o job sempre lê a trusted inteira, e o backfill de um mês na trusted
#      basta (escolha 9);
#   2. agrega, só sobre REALIZADO + NO_SHOW, as duas tabelas da refined, sem nenhuma coluna por
#      paciente (escolha 5 e LGPD, art. 6º, III).
# SAÍDA ......... s3://<refined>/no_show_mensal/ano=AAAA/mes=MM/
#                 s3://<refined>/no_show_comportamento_mensal/ano=AAAA/mes=MM/
#                 s3://<pipeline>/relatorios/trusted-para-refined.json (+ cópia por execução)
# Sobrescrita dinâmica: rodar de novo dá o mesmo resultado (idempotente).

import json
import sys
from datetime import datetime, timezone

import boto3
from awsglue.context import GlueContext
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import Window
from pyspark.sql import functions as F
from pyspark.sql import types as T

import regras as R

args = getResolvedOptions(sys.argv, ["BUCKET_TRUSTED", "BUCKET_REFINED", "BUCKET_PIPELINE"])
RUN_ID = getResolvedOptions(sys.argv, ["JOB_RUN_ID"])["JOB_RUN_ID"] if "--JOB_RUN_ID" in sys.argv else "local"
ORIGEM = f"s3://{args['BUCKET_TRUSTED']}/agendamentos/"
DESTINO = f"s3://{args['BUCKET_REFINED']}/"

sc = SparkContext.getOrCreate()
spark = GlueContext(sc).spark_session
spark.conf.set("spark.sql.session.timeZone", "UTC")
spark.conf.set("spark.sql.sources.partitionColumnTypeInference.enabled", "false")
spark.conf.set("spark.sql.sources.partitionOverwriteMode", "dynamic")

trusted = spark.read.parquet(ORIGEM)
lidas = trusted.count()

# 1. Reincidência: faltas anteriores do paciente, na ordem cronológica, sem olhar a chegada.
historico = (Window.partitionBy("paciente_id")
             .orderBy("data_consulta", "hora_consulta", "agendamento_id")
             .rowsBetween(Window.unboundedPreceding, -1))
eh_falta = F.when(F.col("status") == "NO_SHOW", 1).otherwise(0)
t = trusted.withColumn("no_shows_anteriores", F.coalesce(F.sum(eh_falta).over(historico), F.lit(0)))

faixa_antec = None
for lo, hi, nome in R.FAIXAS_ANTECEDENCIA:
    cond = F.col("dias_antecedencia").between(lo, hi)
    faixa_antec = F.when(cond, nome) if faixa_antec is None else faixa_antec.when(cond, nome)
faixa_antec = faixa_antec.otherwise(R.FAIXA_ANTECEDENCIA_RESTO)
faixa_reinc = F.when(F.col("no_shows_anteriores") >= 3, "3+").otherwise(F.col("no_shows_anteriores").cast("string"))

base = (t.filter(F.col("status").isin("REALIZADO", "NO_SHOW"))
        .withColumn("faixa_antecedencia", faixa_antec)
        .withColumn("faixa_reincidencia", faixa_reinc)
        .cache())

metricas = [
    F.count(F.lit(1)).cast("bigint").alias("total_consultas"),
    F.sum(eh_falta).cast("bigint").alias("total_no_shows"),
    F.coalesce(F.sum(F.when(F.col("status") == "NO_SHOW", F.col("valor_consulta"))), F.lit(0))
     .cast(T.DecimalType(14, 2)).alias("impacto_financeiro"),
]
tabelas = {
    "no_show_mensal": ["unidade_id", "especialidade", "faixa_etaria", "sexo"],
    "no_show_comportamento_mensal": ["canal_agendamento", "faixa_antecedencia", "faixa_reincidencia"],
}

# 2. Agregar e gravar, uma pasta por ano/mes, um arquivo por pasta.
relatorio_tabelas = {}
for nome, dims in tabelas.items():
    df = base.groupBy("ano", "mes", *dims).agg(*metricas).select(*dims, "total_consultas", "total_no_shows",
                                                                    "impacto_financeiro", "ano", "mes")
    df.repartition("ano", "mes").write.mode("overwrite").partitionBy("ano", "mes") \
      .option("compression", "snappy").parquet(DESTINO + nome + "/")
    lido = spark.read.parquet(DESTINO + nome + "/")
    tot = lido.agg(F.count(F.lit(1)).alias("linhas"), F.sum("total_consultas").alias("consultas"),
                   F.sum("total_no_shows").alias("no_shows"), F.sum("impacto_financeiro").alias("impacto")).first()
    relatorio_tabelas[nome] = {"linhas": tot["linhas"], "consultas": tot["consultas"], "no_shows": tot["no_shows"],
                               "impacto_financeiro": f"{tot['impacto'] or 0:.2f}",
                               "colunas": lido.columns}

taxa_reinc = {}
for r in base.groupBy("faixa_reincidencia").agg(*metricas[:2]).collect():
    taxa_reinc[r["faixa_reincidencia"]] = {"consultas": r["total_consultas"], "no_shows": r["total_no_shows"],
                                           "taxa_no_show_pct": round(100 * r["total_no_shows"] / r["total_consultas"], 4)}

relatorio = {
    "job": "eda262-g05-trusted-para-refined", "run_id": RUN_ID,
    "quando": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    "linhas_lidas_da_trusted": lidas,
    "consultas_com_resultado": base.count(),
    "tabelas": relatorio_tabelas,
    "taxa_por_reincidencia": {k: taxa_reinc.get(k) for k in R.FAIXAS_REINCIDENCIA},
    "colunas_por_paciente_na_refined": [c for v in relatorio_tabelas.values() for c in v["colunas"]
                                        if c in ("paciente_id", "agendamento_id", "profissional_id")],
}
texto = json.dumps(relatorio, indent=2, ensure_ascii=False)
print(texto)
s3 = boto3.client("s3")
for chave_s3 in ("relatorios/trusted-para-refined.json", f"relatorios/execucoes/trusted-para-refined-{RUN_ID}.json"):
    s3.put_object(Bucket=args["BUCKET_PIPELINE"], Key=chave_s3, Body=texto.encode("utf-8"),
                  ContentType="application/json")
