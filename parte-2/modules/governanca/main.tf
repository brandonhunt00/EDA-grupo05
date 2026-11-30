# Módulo governanca: Lake Formation e os três perfis de consumo.
# Adaptado de LAB06/terraform/main.tf (seções 4, 5 e 6), SEM aws_lakeformation_data_lake_settings:
# a configuração da conta fica fora do Terraform (bootstrap-lakeformation.sh; escolha 1).

data "aws_caller_identity" "eu" {}
data "aws_region" "aqui" {}

locals {
  camadas = ["raw", "trusted", "refined"]
  perfis  = ["engenharia", "analista", "gestor"]
  conta   = data.aws_caller_identity.eu.account_id
  regiao  = data.aws_region.aqui.name

  # Mapa de permissões (PLANO-PARTE-2.md, seção 2): DESCRIBE no database de cada camada vista.
  ver_banco = {
    "engenharia-raw"     = ["engenharia", "raw"]
    "engenharia-trusted" = ["engenharia", "trusted"]
    "engenharia-refined" = ["engenharia", "refined"]
    "analista-trusted"   = ["analista", "trusted"]
    "analista-refined"   = ["analista", "refined"]
    "gestor-refined"     = ["gestor", "refined"]
  }
  # SELECT + DESCRIBE em tabela nomeada (nunca wildcard: tabela nova exige grant novo; escolha 6).
  ler_tabela = merge(
    { for t in concat(var.tabelas["raw"], var.tabelas["trusted"], var.tabelas["refined"]) : "engenharia-${t}" => ["engenharia", t] },
    { for t in var.tabelas["refined"] : "analista-${t}" => ["analista", t] },
    { for t in var.tabelas["refined"] : "gestor-${t}" => ["gestor", t] },
  )
}

# ------------------------------------------------------------- o papel que o LF usa nas camadas
resource "aws_iam_role" "lf" {
  name = "${var.prefixo}-lf"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "lakeformation.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy" "lf_s3" {
  name = "${var.prefixo}-lf-s3"
  role = aws_iam_role.lf.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      Resource = [for c in local.camadas : "${var.bucket_arns[c]}/*"] },
      { Effect = "Allow", Action = ["s3:ListBucket"], Resource = [for c in local.camadas : var.bucket_arns[c]] },
    ]
  })
}

# Os três buckets de camada registrados inteiros (escolha 2). Os de apoio não são registrados (escolha 3).
resource "aws_lakeformation_resource" "camada" {
  for_each   = toset(local.camadas)
  arn        = var.bucket_arns[each.key]
  role_arn   = aws_iam_role.lf.arn
  depends_on = [aws_iam_role_policy.lf_s3]
}

# ------------------------------------------------------------- os três perfis
resource "aws_iam_role" "perfil" {
  for_each = toset(local.perfis)
  name     = "${var.prefixo}-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { AWS = "arn:aws:iam::${local.conta}:root" },
    Action = "sts:AssumeRole" }]
  })
}

# O IAM dá: o workgroup do próprio perfil, ler o catálogo dos nossos databases e pedir credencial ao
# LF. Nenhum S3 nas camadas. Resultados do Athena só no prefixo do próprio perfil (escolha 35, D26).
# GetBucketLocation numa instrução própria (correção do LAB06).
resource "aws_iam_policy" "consumo" {
  for_each = toset(local.perfis)
  name     = "${var.prefixo}-consumo-${each.key}"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["athena:StartQueryExecution", "athena:GetQueryExecution", "athena:GetQueryResults",
      "athena:StopQueryExecution", "athena:GetWorkGroup"], Resource = [var.workgroup_arns[each.key]] },
      { Effect = "Allow", Action = ["glue:GetDatabase", "glue:GetDatabases", "glue:GetTable", "glue:GetTables",
        "glue:GetPartition", "glue:GetPartitions"],
        Resource = concat(["arn:aws:glue:${local.regiao}:${local.conta}:catalog"],
          [for d in values(var.databases) : "arn:aws:glue:${local.regiao}:${local.conta}:database/${d}"],
      [for d in values(var.databases) : "arn:aws:glue:${local.regiao}:${local.conta}:table/${d}/*"]) },
      { Effect = "Allow", Action = ["lakeformation:GetDataAccess"], Resource = ["*"] },
      { Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:AbortMultipartUpload"],
      Resource = ["${var.bucket_arns["athena_results"]}/resultados/${each.key}/*"] },
      { Effect = "Allow", Action = ["s3:ListBucket"], Resource = [var.bucket_arns["athena_results"]],
      Condition = { StringLike = { "s3:prefix" = ["resultados/${each.key}/*", "resultados/${each.key}"] } } },
      { Effect = "Allow", Action = ["s3:GetBucketLocation"], Resource = [var.bucket_arns["athena_results"]] },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "perfil" {
  for_each   = aws_iam_role.perfil
  role       = each.value.name
  policy_arn = aws_iam_policy.consumo[each.key].arn
}

# ------------------------------------------------------------- permissão por camada
resource "aws_lakeformation_permissions" "ver_banco" {
  for_each    = local.ver_banco
  principal   = aws_iam_role.perfil[each.value[0]].arn
  permissions = ["DESCRIBE"]
  database {
    name = var.databases[each.value[1]]
  }
  depends_on = [terraform_data.revoga_iam_allowed]
}

resource "aws_lakeformation_permissions" "ler_tabela" {
  for_each    = local.ler_tabela
  principal   = aws_iam_role.perfil[each.value[0]].arn
  permissions = ["SELECT", "DESCRIBE"]
  table {
    database_name = split(".", each.value[1])[0]
    name          = split(".", each.value[1])[1]
  }
  depends_on = [terraform_data.revoga_iam_allowed]
}

# Escolha 5 (extra): a analista lê a trusted inteira, menos paciente_id (permissão por coluna).
resource "aws_lakeformation_permissions" "analista_trusted" {
  principal   = aws_iam_role.perfil["analista"].arn
  permissions = ["SELECT"]
  table_with_columns {
    database_name         = split(".", var.tabelas["trusted"][0])[0]
    name                  = split(".", var.tabelas["trusted"][0])[1]
    wildcard              = true
    excluded_column_names = ["paciente_id"]
  }
  depends_on = [terraform_data.revoga_iam_allowed]
}
