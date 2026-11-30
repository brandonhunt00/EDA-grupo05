variable "prefixo" { type = string }
variable "bucket_arns" { type = map(string) }
variable "workgroup_arns" { type = map(string) } # perfil -> workgroup
variable "databases" { type = map(string) }
variable "database_ids" { type = map(string) }
variable "tabelas" { type = map(list(string)) }
variable "tabela_ids" { type = list(string) }
