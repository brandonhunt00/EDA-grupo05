variable "aws_region" {
  description = "Região AWS do projeto."
  type        = string
  default     = "us-east-1"
}

variable "prefixo" {
  description = "Prefixo de todo recurso AWS da parte-2 (PLANO-PARTE-2.md, escolha 27)."
  type        = string
  default     = "eda262-g05"
  validation {
    condition     = var.prefixo == "eda262-g05"
    error_message = "O prefixo do projeto é eda262-g05: todo recurso começa com ele."
  }
}

# Meta de custo da pergunta principal (escolha 32): declarada ANTES de medir, em bytes lidos
# pelo Athena (DataScannedInBytes). Não tem default de propósito: é decisão do grupo.
variable "meta_custo_bytes" {
  description = "Meta de bytes lidos pela pergunta principal sobre a refined."
  type        = number
  validation {
    condition     = var.meta_custo_bytes > 0 && var.meta_custo_bytes <= 10485760
    error_message = "A meta precisa ser positiva e caber no mínimo faturável do Athena (10 MiB)."
  }
}

# Teto do workgroup (escolha 32): o freio de toda consulta. Sem default de propósito.
variable "teto_workgroup_bytes" {
  description = "bytes_scanned_cutoff_per_query do workgroup eda262-g05-athena."
  type        = number
  validation {
    condition     = var.teto_workgroup_bytes >= 10485760
    error_message = "O Athena recusa teto abaixo de 10 MiB (10.485.760 bytes)."
  }
}

variable "periodo_inicio" {
  description = "Primeiro dia de consulta aceito pela checagem de faixa (escolha 11)."
  type        = string
  default     = "2025-12-01"
}

variable "periodo_fim" {
  description = "Último dia de consulta aceito pela checagem de faixa (escolha 11)."
  type        = string
  default     = "2026-11-30"
}

variable "glue_workers" {
  description = "Workers G.1X de cada job Glue."
  type        = number
  default     = 2
}
