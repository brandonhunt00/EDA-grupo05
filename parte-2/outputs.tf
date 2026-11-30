# Contrato lido pelos scripts (carregar-raw.sh, rodar-job.sh, como.sh, verifica.sh).
output "bucket_raw" { value = module.lake.buckets["raw"] }
output "bucket_trusted" { value = module.lake.buckets["trusted"] }
output "bucket_refined" { value = module.lake.buckets["refined"] }
output "bucket_athena_results" { value = module.lake.buckets["athena_results"] }
output "bucket_pipeline" { value = module.lake.buckets["pipeline"] }
output "database_raw" { value = module.lake.databases["raw"] }
output "database_trusted" { value = module.lake.databases["trusted"] }
output "database_refined" { value = module.lake.databases["refined"] }
output "workgroup" { value = module.lake.workgroup } # o da engenharia
output "workgroup_engenharia" { value = module.lake.workgroups["engenharia"] }
output "workgroup_analista" { value = module.lake.workgroups["analista"] }
output "workgroup_gestor" { value = module.lake.workgroups["gestor"] }
output "job_trusted" { value = module.pipeline.job_trusted }
output "job_refined" { value = module.pipeline.job_refined }
output "log_group_jobs" { value = module.pipeline.log_group }
output "papel_engenharia" { value = module.governanca.papeis["engenharia"] }
output "papel_analista" { value = module.governanca.papeis["analista"] }
output "papel_gestor" { value = module.governanca.papeis["gestor"] }
output "meta_custo_bytes" { value = var.meta_custo_bytes }
output "teto_workgroup_bytes" { value = var.teto_workgroup_bytes }
output "periodo" { value = { inicio = var.periodo_inicio, fim = var.periodo_fim } }
output "workspace" { value = terraform.workspace }
