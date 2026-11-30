provider "aws" {
  region = var.aws_region

  # As três tags do guia em todo recurso que aceita tag (DECISOES.md, D22).
  default_tags {
    tags = {
      turma   = "eda262"
      grupo   = "g05"
      projeto = "engenharia-de-dados"
    }
  }
}
