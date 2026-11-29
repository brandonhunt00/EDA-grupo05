variable "prefixo" { type = string }
variable "buckets" { type = map(string) }
variable "bucket_arns" { type = map(string) }
variable "periodo_inicio" { type = string }
variable "periodo_fim" { type = string }
variable "glue_workers" { type = number }
