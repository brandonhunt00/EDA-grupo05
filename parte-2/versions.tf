terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Backend remoto parcial: bucket, key, região e tabela de lock vêm do backend.hcl
  # (terraform init -backend-config=backend.hcl), que não vai para o repositório.
  backend "s3" {}
}
