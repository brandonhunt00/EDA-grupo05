# Escolha 18 e 22: revoga IAMAllowedPrincipals dos nossos 3 databases e 6 tabelas dentro do apply.
# No provider 5.100.0 não há como mandar create_table_default_permission vazio (o bloco só vai à
# API com pelo menos um item), então databases e tabelas ficam todos aqui.
# Gatilho só nos ids: o plan normal fica limpo; o teste manual reaplica com
#   terraform apply -replace=module.governanca.terraform_data.revoga_iam_allowed
# O script só lê e revoga o principal IAM_ALLOWED_PRINCIPALS nos recursos listados, todos nossos.
resource "terraform_data" "revoga_iam_allowed" {
  triggers_replace = concat(values(var.database_ids), var.tabela_ids)

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = "${path.module}/revoga_iam_allowed.sh"
    environment = {
      RECURSOS = join(" ", concat(values(var.databases), var.tabelas["raw"], var.tabelas["trusted"], var.tabelas["refined"]))
      PREFIXO  = replace(var.prefixo, "-", "_")
    }
  }
}
