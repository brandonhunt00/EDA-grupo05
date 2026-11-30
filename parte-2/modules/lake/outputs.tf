output "buckets" { value = { for k, b in aws_s3_bucket.b : k => b.bucket } }
output "bucket_arns" { value = { for k, b in aws_s3_bucket.b : k => b.arn } }
output "databases" { value = { for k, d in aws_glue_catalog_database.camada : k => d.name } }
output "database_ids" { value = { for k, d in aws_glue_catalog_database.camada : k => d.id } }
output "workgroup" { value = aws_athena_workgroup.wg["engenharia"].name }
output "workgroups" { value = { for k, w in aws_athena_workgroup.wg : k => w.name } }
output "workgroup_arns" { value = { for k, w in aws_athena_workgroup.wg : k => w.arn } }

# Tabelas por camada, como "database.tabela" (usado pelas permissões e pela revogação).
output "tabelas" {
  value = {
    raw     = [for t in aws_glue_catalog_table.raw : "${t.database_name}.${t.name}"]
    trusted = ["${aws_glue_catalog_table.parquet["trusted_agendamentos"].database_name}.${aws_glue_catalog_table.parquet["trusted_agendamentos"].name}"]
    refined = [for k in ["refined_no_show_mensal", "refined_no_show_comportamento_mensal"] : "${aws_glue_catalog_table.parquet[k].database_name}.${aws_glue_catalog_table.parquet[k].name}"]
  }
}
output "tabela_ids" {
  value = concat([for t in aws_glue_catalog_table.raw : t.id], [for t in aws_glue_catalog_table.parquet : t.id])
}
