#!/usr/bin/env bash
# revoga_iam_allowed.sh - chamado pelo terraform_data.revoga_iam_allowed (escolha 18).
# Para cada recurso em $RECURSOS ("database" ou "database.tabela"), lista o que
# IAM_ALLOWED_PRINCIPALS tem e revoga exatamente isso. Sem grant = sucesso (idempotente).
# Recusa qualquer recurso que não comece com o prefixo do projeto: nunca toca outro grupo.
set -euo pipefail
export AWS_PAGER=""
: "${RECURSOS:?}" "${PREFIXO:?}"
P='DataLakePrincipalIdentifier=IAM_ALLOWED_PRINCIPALS'
for r in $RECURSOS; do
  [[ "$r" == "${PREFIXO}_"* ]] || { echo "recurso fora do prefixo, recusado: $r" >&2; exit 1; }
  if [[ "$r" == *.* ]]; then
    res="{\"Table\":{\"DatabaseName\":\"${r%%.*}\",\"Name\":\"${r#*.}\"}}"
  else
    res="{\"Database\":{\"Name\":\"$r\"}}"
  fi
  perms="$(aws lakeformation list-permissions --principal "$P" --resource "$res" \
           --query 'PrincipalResourcePermissions[].Permissions[]' --output text)"
  if [[ -z "$perms" || "$perms" == "None" ]]; then
    echo "IAMAllowedPrincipals em $r: nada a revogar"
    continue
  fi
  # shellcheck disable=SC2086
  if saida="$(aws lakeformation revoke-permissions --principal "$P" --resource "$res" --permissions $perms 2>&1)"; then
    echo "IAMAllowedPrincipals em $r: revogado ($perms)"
  elif grep -qiE 'no permissions revoked|grantee has no permissions' <<<"$saida"; then
    echo "IAMAllowedPrincipals em $r: nada a revogar"
  else
    echo "falha ao revogar IAMAllowedPrincipals em $r: $saida" >&2
    exit 1
  fi
done
