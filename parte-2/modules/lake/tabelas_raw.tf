# A raw: uma tabela por sistema, CSV como veio, todas as colunas string (escolha 28).
# dt = dia de CHEGADA do arquivo. A projeção cobre o intervalo de chegada medido na
# etapa 1 (2025-10-02 a 2026-12-01; PLANO-PARTE-2.md, seção 6 e D24), maior que o das consultas.

locals {
  colunas_raw = {
    a = ["appointment_id", "patient_id", "clinic_id", "state", "region", "sex", "birth_date",
      "specialty", "doctor_id", "created_at", "appointment_date", "appointment_time",
    "status", "channel", "consultation_type", "price"]
    b = ["id_agendamento", "id_paciente", "unidade", "uf", "regiao", "genero", "nascimento",
      "especialidade", "medico", "dt_marcacao", "dt_consulta", "horario", "situacao",
    "origem_agendamento", "tipo", "valor"]
    c = ["booking", "patient", "branch", "uf", "macro_region", "gender", "dob", "service",
      "provider", "booked_on", "visit_date", "visit_time", "visit_status",
    "booking_channel", "visit_type", "amount"]
  }
  formato_data = {
    a = "yyyy-MM-dd"
    b = "dd/MM/yyyy ou dd-MM-yyyy"
    c = "MM/dd/yyyy"
  }
}

resource "aws_glue_catalog_table" "raw" {
  for_each      = local.colunas_raw
  name          = "sistema_${each.key}"
  database_name = aws_glue_catalog_database.camada["raw"].name
  description   = "Agendamentos do sistema ${upper(each.key)} como chegaram (CSV com cabeçalho; datas em ${local.formato_data[each.key]}). dt = dia de chegada do arquivo."
  table_type    = "EXTERNAL_TABLE"

  parameters = {
    "classification"              = "csv"
    "skip.header.line.count"      = "1"
    "projection.enabled"          = "true"
    "projection.dt.type"          = "date"
    "projection.dt.format"        = "yyyy-MM-dd"
    "projection.dt.range"         = "2025-10-01,2026-12-01"
    "projection.dt.interval"      = "1"
    "projection.dt.interval.unit" = "DAYS"
    "storage.location.template"   = "s3://${aws_s3_bucket.b["raw"].bucket}/agendamentos/sistema=${each.key}/dt=$${dt}/"
  }

  partition_keys {
    name    = "dt"
    type    = "string"
    comment = "dia de chegada do arquivo (AAAA-MM-DD)"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.b["raw"].bucket}/agendamentos/sistema=${each.key}/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.serde2.OpenCSVSerde"
      parameters = {
        "separatorChar" = ","
        "quoteChar"     = "\""
        "escapeChar"    = "\\"
      }
    }

    dynamic "columns" {
      for_each = each.value
      content {
        name = columns.value
        type = "string"
      }
    }
  }
}
