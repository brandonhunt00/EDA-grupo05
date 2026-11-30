#!/usr/bin/env bash
# como.sh - roda uma consulta no workgroup eda262-g05-athena COMO um perfil (adaptado de LAB06/como.sh).
# Uso: ./como.sh <engenharia|analista|gestor> "<SQL>"
# Assume o papel por 15 min, imprime o resultado (até 30 linhas) e o Data scanned; se o Athena
# recusar, imprime RECUSADO e o motivo, com o account id mascarado.
set -uo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
export AWS_PAGER=""
cd "$(dirname "$0")"
PERFIL="${1:?uso: ./como.sh <engenharia|analista|gestor> \"<SQL>\"}"; SQL="${2:?falta o SQL}"
mascarar() { python3 -I -c 'import re,sys; print(re.sub(r"\b\d{12}\b", "<account_id>", sys.stdin.read()), end="")'; }
# terraform com as credenciais da sessão corrente (funciona também com `aws login`, que o terraform não lê).
tf() { ( eval "$(aws configure export-credentials --format env 2>/dev/null)"; terraform "$@" ); }
ARN="$(tf output -raw "papel_$PERFIL" 2>/dev/null)" || { echo "perfil desconhecido: $PERFIL" >&2; exit 2; }
WG="$(tf output -raw "workgroup_$PERFIL")"   # um workgroup por perfil (escolha 35)
read -r AK SK ST < <(aws sts assume-role --role-arn "$ARN" --role-session-name "eda262-g05-$PERFIL" \
  --duration-seconds 900 --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text) || exit 1
export AWS_ACCESS_KEY_ID="$AK" AWS_SECRET_ACCESS_KEY="$SK" AWS_SESSION_TOKEN="$ST"; unset AWS_PROFILE
ID=$(aws athena start-query-execution --work-group "$WG" --query-string "$SQL" \
     --query QueryExecutionId --output text 2>&1) || { echo "RECUSADO antes de começar: $ID" | mascarar; exit 1; }
while :; do
  read -r ESTADO BYTES < <(aws athena get-query-execution --query-execution-id "$ID" \
    --query 'QueryExecution.[Status.State,Statistics.DataScannedInBytes]' --output text)
  case "$ESTADO" in SUCCEEDED) break;; FAILED|CANCELLED)
    echo "RECUSADO: $(aws athena get-query-execution --query-execution-id "$ID" \
      --query 'QueryExecution.Status.StateChangeReason' --output text)" | mascarar
    echo "Data scanned: ${BYTES} bytes  (QueryExecutionId $ID, $ESTADO)"; exit 1;; esac
  sleep 1
done
aws athena get-query-results --query-execution-id "$ID" --output json | python3 -I -c '
import json, sys
for r in json.load(sys.stdin)["ResultSet"]["Rows"][:30]:
    print("\t".join(c.get("VarCharValue", "") for c in r["Data"]))'
echo "Data scanned: ${BYTES} bytes  (QueryExecutionId $ID)"
