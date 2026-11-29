# A trusted e as duas tabelas da refined, em Parquet + Snappy, partição ano/mes da data da
# consulta. Projeção enum (2025-2026 e 01-12), com as colunas de partição em string, porque
# o job grava as pastas como ano=2026/mes=06 (PLANO-PARTE-2.md, divergência registrada na etapa 2).

locals {
  parquet = {
    input  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"
    serde  = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
  }
  projecao_mes = {
    "projection.enabled"    = "true"
    "projection.ano.type"   = "enum"
    "projection.ano.values" = "2025,2026"
    "projection.mes.type"   = "enum"
    "projection.mes.values" = "01,02,03,04,05,06,07,08,09,10,11,12"
    "classification"        = "parquet"
    "parquet.compression"   = "SNAPPY"
  }

  # Colunas escritas à mão: [nome, tipo, comentário].
  colunas_trusted = [
    ["agendamento_id", "string", "chave do grão: um agendamento por linha"],
    ["paciente_id", "string", "pseudônimo do paciente (P000000); a analista não vê esta coluna"],
    ["unidade_id", "string", "unidade da rede, U001 a U010"],
    ["estado_unidade", "string", "UF da unidade, pela tabela de unidades"],
    ["regiao_unidade", "string", "região da unidade, pela tabela de unidades"],
    ["sexo", "string", "MASCULINO ou FEMININO"],
    ["faixa_etaria", "string", "idade na data da consulta: 0-17, 18-21, 22-30, 31-45, 46-60, 61+"],
    ["especialidade", "string", "uma das 5 especialidades canônicas"],
    ["profissional_id", "string", "profissional (M0000)"],
    ["data_agendamento", "date", "dia em que a consulta foi marcada"],
    ["data_consulta", "date", "dia da consulta; define ano e mes"],
    ["hora_consulta", "string", "HH:MM"],
    ["status", "string", "REALIZADO, NO_SHOW, CANCELADO, AGENDADO ou CONFIRMADO"],
    ["canal_agendamento", "string", "APP, SITE, TELEFONE ou PRESENCIAL"],
    ["tipo_consulta", "string", "ROTINA, RETORNO ou PRIMEIRA_CONSULTA"],
    ["valor_consulta", "decimal(10,2)", "valor em reais, dentro da faixa da especialidade"],
    ["dias_antecedencia", "int", "data_consulta - data_agendamento, nunca negativo"],
    ["sistema_origem", "string", "SISTEMA_A, SISTEMA_B ou SISTEMA_C"],
    ["chegada", "date", "dia de chegada da versão que venceu a dedup"],
  ]
  colunas_no_show_mensal = [
    ["unidade_id", "string", "unidade da rede"],
    ["especialidade", "string", "especialidade"],
    ["faixa_etaria", "string", "faixa etária do paciente na data da consulta"],
    ["sexo", "string", "sexo do paciente"],
    ["total_consultas", "bigint", "consultas com resultado conhecido (REALIZADO + NO_SHOW)"],
    ["total_no_shows", "bigint", "consultas NO_SHOW"],
    ["impacto_financeiro", "decimal(14,2)", "soma do valor das consultas NO_SHOW, em reais"],
  ]
  colunas_comportamento = [
    ["canal_agendamento", "string", "canal do agendamento"],
    ["faixa_antecedencia", "string", "dias entre marcação e consulta: 0, 1-3, 4-7, 8-14, 15-30, 31+"],
    ["faixa_reincidencia", "string", "no-shows anteriores do paciente: 0, 1, 2, 3+"],
    ["total_consultas", "bigint", "consultas com resultado conhecido (REALIZADO + NO_SHOW)"],
    ["total_no_shows", "bigint", "consultas NO_SHOW"],
    ["impacto_financeiro", "decimal(14,2)", "soma do valor das consultas NO_SHOW, em reais"],
  ]

  tabelas_parquet = {
    trusted_agendamentos = {
      camada    = "trusted"
      nome      = "agendamentos"
      pasta     = "agendamentos"
      descricao = "Um agendamento por linha (grão), normalizado dos sistemas A, B e C, deduplicado pela última chegada e aprovado na checagem de faixa. Partição pelo ano e mês da data da consulta."
      colunas   = local.colunas_trusted
    }
    refined_no_show_mensal = {
      camada    = "refined"
      nome      = "no_show_mensal"
      pasta     = "no_show_mensal"
      descricao = "Pergunta principal: consultas, no-shows e impacto financeiro por unidade, especialidade, faixa etária, sexo e mês. Sem nenhuma coluna por paciente."
      colunas   = local.colunas_no_show_mensal
    }
    refined_no_show_comportamento_mensal = {
      camada    = "refined"
      nome      = "no_show_comportamento_mensal"
      pasta     = "no_show_comportamento_mensal"
      descricao = "Perguntas secundárias: consultas, no-shows e impacto por canal, faixa de antecedência e faixa de reincidência, por mês. Sem nenhuma coluna por paciente."
      colunas   = local.colunas_comportamento
    }
  }
}

resource "aws_glue_catalog_table" "parquet" {
  for_each      = local.tabelas_parquet
  name          = each.value.nome
  database_name = aws_glue_catalog_database.camada[each.value.camada].name
  description   = each.value.descricao
  table_type    = "EXTERNAL_TABLE"

  parameters = merge(local.projecao_mes, {
    "storage.location.template" = "s3://${aws_s3_bucket.b[each.value.camada].bucket}/${each.value.pasta}/ano=$${ano}/mes=$${mes}/"
  })

  partition_keys {
    name    = "ano"
    type    = "string"
    comment = "ano da data da consulta (AAAA)"
  }
  partition_keys {
    name    = "mes"
    type    = "string"
    comment = "mês da data da consulta (MM)"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.b[each.value.camada].bucket}/${each.value.pasta}/"
    input_format  = local.parquet.input
    output_format = local.parquet.output

    ser_de_info {
      serialization_library = local.parquet.serde
    }

    dynamic "columns" {
      for_each = each.value.colunas
      content {
        name    = columns.value[0]
        type    = columns.value[1]
        comment = columns.value[2]
      }
    }
  }
}
