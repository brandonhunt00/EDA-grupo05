# Raiz: só chama os três módulos (padrão LAB03). Nomes na seção 14 do PLANO-PARTE-2.md.
module "lake" {
  source               = "./modules/lake"
  prefixo              = var.prefixo
  teto_workgroup_bytes = var.teto_workgroup_bytes
}

module "pipeline" {
  source         = "./modules/pipeline"
  prefixo        = var.prefixo
  buckets        = module.lake.buckets
  bucket_arns    = module.lake.bucket_arns
  periodo_inicio = var.periodo_inicio
  periodo_fim    = var.periodo_fim
  glue_workers   = var.glue_workers
}

module "governanca" {
  source         = "./modules/governanca"
  prefixo        = var.prefixo
  bucket_arns    = module.lake.bucket_arns
  workgroup_arns = module.lake.workgroup_arns
  databases      = module.lake.databases
  database_ids   = module.lake.database_ids
  tabelas        = module.lake.tabelas
  tabela_ids     = module.lake.tabela_ids
}
