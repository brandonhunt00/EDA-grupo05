# Módulo lake: os cinco buckets, os três databases (um por camada) e o workgroup.
# As tabelas ficam em tabelas_raw.tf e tabelas_parquet.tf, com o schema escrito à mão.

locals {
  # Escolhas 2 e 3: um bucket por camada e dois de apoio, todos com o prefixo.
  buckets = {
    raw            = "${var.prefixo}-lake-raw"
    trusted        = "${var.prefixo}-lake-trusted"
    refined        = "${var.prefixo}-lake-refined"
    athena_results = "${var.prefixo}-athena-results"
    pipeline       = "${var.prefixo}-pipeline"
  }
  # Escolha 4: o Glue recusa hífen no nome do database.
  banco = "${replace(var.prefixo, "-", "_")}_clinica"
  databases = {
    raw     = "Camada raw: os CSVs dos sistemas A, B e C como chegaram, todas as colunas string, dt = dia de chegada."
    trusted = "Camada trusted: um agendamento por linha, normalizado, deduplicado e checado, em Parquet."
    refined = "Camada refined: agregados de no-show por mês, sem nenhuma coluna por paciente."
  }
}

resource "aws_s3_bucket" "b" {
  for_each      = local.buckets
  bucket        = each.value
  force_destroy = true # destroy sem órfão é critério de aceite
}

resource "aws_s3_bucket_public_access_block" "b" {
  for_each                = aws_s3_bucket.b
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_glue_catalog_database" "camada" {
  for_each    = local.databases
  name        = "${local.banco}_${each.key}"
  description = each.value
  # create_table_default_permission fica omitido: no provider 5.100.0 não há como enviar a
  # lista vazia (o bloco só é enviado com pelo menos um item). A revogação do
  # IAMAllowedPrincipals nas tabelas e nos databases fica no terraform_data do módulo
  # governanca (PLANO-PARTE-2.md, escolha 18).
}

# Escolha 32: o teto vale para todo mundo que consulta por aqui (enforce).
# Escolha 35 (D26), extra: um workgroup e um prefixo de resultados por perfil, para um perfil não
# ler pelo S3 o resultado de outro. O da engenharia mantém o nome eda262-g05-athena.
locals {
  workgroups = {
    engenharia = "${var.prefixo}-athena"
    analista   = "${var.prefixo}-athena-analista"
    gestor     = "${var.prefixo}-athena-gestor"
  }
}

moved {
  from = aws_athena_workgroup.wg
  to   = aws_athena_workgroup.wg["engenharia"]
}

resource "aws_athena_workgroup" "wg" {
  for_each      = local.workgroups
  name          = each.value
  state         = "ENABLED"
  force_destroy = true

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = false
    bytes_scanned_cutoff_per_query     = var.teto_workgroup_bytes

    result_configuration {
      output_location = "s3://${aws_s3_bucket.b["athena_results"].bucket}/resultados/${each.key}/"
      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
  }
}
