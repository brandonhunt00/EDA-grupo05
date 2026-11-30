# Módulo pipeline: o papel dos jobs, os scripts, o grupo de logs e os dois jobs Glue.
# Adaptado de LAB06/terraform/main.tf (seção 3), com o prefixo eda262-g05- (DECISOES.md, D22).

locals {
  scripts = ["pipeline_trusted.py", "pipeline_refined.py", "regras.py"]
  pasta   = "${path.module}/../../scripts"
  s3      = "s3://${var.buckets["pipeline"]}/scripts"
}

# Escolha 30 (extra): o grupo de logs dos jobs, com o prefixo, destruído junto com a stack.
resource "aws_cloudwatch_log_group" "jobs" {
  name              = "${var.prefixo}-glue-jobs"
  retention_in_days = 7
}

resource "aws_iam_role" "glue_job" {
  name = "${var.prefixo}-glue-job"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "glue.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue_job.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

# O job lê e grava direto no S3 (como no LAB06): raw só leitura; trusted e refined leitura e
# escrita; pipeline lê scripts/ e grava relatorios/. Logs só no grupo próprio.
resource "aws_iam_role_policy" "glue_job_s3" {
  name = "${var.prefixo}-glue-job-s3"
  role = aws_iam_role.glue_job.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"],
      Resource = [for k in ["raw", "trusted", "refined", "pipeline"] : var.bucket_arns[k]] },
      { Effect = "Allow", Action = ["s3:GetObject"], Resource = ["${var.bucket_arns["raw"]}/*", "${var.bucket_arns["pipeline"]}/scripts/*"] },
      { Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      Resource = ["${var.bucket_arns["trusted"]}/*", "${var.bucket_arns["refined"]}/*"] },
      { Effect = "Allow", Action = ["s3:PutObject"], Resource = ["${var.bucket_arns["pipeline"]}/relatorios/*"] },
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"],
      Resource = ["${aws_cloudwatch_log_group.jobs.arn}:*"] },
      # O Glue chama CreateLogGroup no grupo do --continuous-log-logGroup mesmo quando ele já existe;
      # sem isso, desliga o log contínuo ("Problem while creating the logGroup"). Só no nosso grupo.
      { Effect = "Allow", Action = ["logs:CreateLogGroup"],
      Resource = [aws_cloudwatch_log_group.jobs.arn, "${aws_cloudwatch_log_group.jobs.arn}:*"] },
    ]
  })
}

resource "aws_s3_object" "script" {
  for_each = toset(local.scripts)
  bucket   = var.buckets["pipeline"]
  key      = "scripts/${each.key}"
  source   = "${local.pasta}/${each.key}"
  etag     = filemd5("${local.pasta}/${each.key}")
}

locals {
  argumentos_comuns = {
    "--extra-py-files"                   = "${local.s3}/regras.py"
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-disable"
    "--enable-continuous-cloudwatch-log" = "true"
    "--continuous-log-logGroup"          = aws_cloudwatch_log_group.jobs.name
    "--BUCKET_PIPELINE"                  = var.buckets["pipeline"]
  }
}

# raw -> trusted. 2 workers G.1X; 20 min de timeout como teto de custo se algo travar.
resource "aws_glue_job" "trusted" {
  name              = "${var.prefixo}-raw-para-trusted"
  role_arn          = aws_iam_role.glue_job.arn
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = var.glue_workers
  timeout           = 20
  max_retries       = 0

  command {
    name            = "glueetl"
    python_version  = "3"
    script_location = "${local.s3}/pipeline_trusted.py"
  }

  default_arguments = merge(local.argumentos_comuns, {
    "--BUCKET_RAW"     = var.buckets["raw"]
    "--BUCKET_TRUSTED" = var.buckets["trusted"]
    "--MESES"          = "todos"
    "--PERIODO_INICIO" = var.periodo_inicio
    "--PERIODO_FIM"    = var.periodo_fim
  })

  depends_on = [aws_s3_object.script, aws_iam_role_policy.glue_job_s3]
}

# trusted -> refined.
resource "aws_glue_job" "refined" {
  name              = "${var.prefixo}-trusted-para-refined"
  role_arn          = aws_iam_role.glue_job.arn
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = var.glue_workers
  timeout           = 20
  max_retries       = 0

  command {
    name            = "glueetl"
    python_version  = "3"
    script_location = "${local.s3}/pipeline_refined.py"
  }

  default_arguments = merge(local.argumentos_comuns, {
    "--BUCKET_TRUSTED" = var.buckets["trusted"]
    "--BUCKET_REFINED" = var.buckets["refined"]
  })

  depends_on = [aws_s3_object.script, aws_iam_role_policy.glue_job_s3]
}
