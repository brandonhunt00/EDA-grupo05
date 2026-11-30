output "papeis" { value = { for k, r in aws_iam_role.perfil : k => r.arn } }
output "papel_lf" { value = aws_iam_role.lf.arn }
