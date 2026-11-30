#!/usr/bin/env bash
# bootstrap-backend.sh - cria o backend remoto da parte-2, só se não existir (escolha 13).
# Lê bucket, região e tabela de lock do backend.hcl (não versionado). Para o bucket:
# versionamento, criptografia SSE-S3 e bloqueio de acesso público. Para a tabela: PAY_PER_REQUEST
# com a chave LockID. Nos dois, aplica as três tags do guia, também quando já existiam
# (acrescenta ou atualiza essas três; nenhuma outra tag é removida).
# Uso: ./bootstrap-backend.sh   (da pasta parte-2/, depois de copiar backend.hcl.example para backend.hcl)
set -euo pipefail
export AWS_PAGER=""
cd "$(dirname "$0")"
[[ -f backend.hcl ]] || { echo "copie backend.hcl.example para backend.hcl antes" >&2; exit 2; }
ler() { sed -n "s/^ *$1 *= *\"\(.*\)\".*/\1/p" backend.hcl | head -1; }
BUCKET="$(ler bucket)"; TABELA="$(ler dynamodb_table)"; REGIAO="$(ler region)"
[[ -n "$BUCKET" && -n "$TABELA" && -n "$REGIAO" ]] || { echo "backend.hcl incompleto" >&2; exit 2; }
[[ "$BUCKET" == eda262-g05-* && "$TABELA" == eda262-g05-* ]] || { echo "nomes fora do prefixo eda262-g05-" >&2; exit 2; }
export AWS_DEFAULT_REGION="$REGIAO"

# ---------------------------------------------------------------- bucket do state
if aws s3api head-bucket --bucket "$BUCKET" 2>/tmp/head-bucket.$$; then
  echo "bucket $BUCKET já existe nesta conta: não recria"
else
  if grep -q '403' /tmp/head-bucket.$$; then
    echo "o nome $BUCKET está ocupado por outra conta: use um sufixo no backend.hcl (README)" >&2; rm -f /tmp/head-bucket.$$; exit 1
  fi
  echo "criando bucket $BUCKET"
  if [[ "$REGIAO" == us-east-1 ]]; then aws s3api create-bucket --bucket "$BUCKET" >/dev/null
  else aws s3api create-bucket --bucket "$BUCKET" --create-bucket-configuration "LocationConstraint=$REGIAO" >/dev/null; fi
  aws s3api wait bucket-exists --bucket "$BUCKET"
  aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled
  aws s3api put-bucket-encryption --bucket "$BUCKET" --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
  aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
fi
rm -f /tmp/head-bucket.$$
# Tags do bucket: lê as atuais, acrescenta/atualiza as três do guia e grava o conjunto.
TAGSET="$(aws s3api get-bucket-tagging --bucket "$BUCKET" --output json 2>/dev/null || echo '{"TagSet":[]}')"
NOVO="$(python3 -I -c '
import json, sys
atual = {t["Key"]: t["Value"] for t in json.loads(sys.argv[1]).get("TagSet", [])}
atual.update({"turma": "eda262", "grupo": "g05", "projeto": "engenharia-de-dados"})
print(json.dumps({"TagSet": [{"Key": k, "Value": v} for k, v in sorted(atual.items())]}))' "$TAGSET")"
aws s3api put-bucket-tagging --bucket "$BUCKET" --tagging "$NOVO"
echo "bucket $BUCKET: versionamento=$(aws s3api get-bucket-versioning --bucket "$BUCKET" --query Status --output text), tags ok"

# ---------------------------------------------------------------- tabela de lock
if aws dynamodb describe-table --table-name "$TABELA" >/dev/null 2>&1; then
  echo "tabela $TABELA já existe: não recria"
else
  echo "criando tabela $TABELA"
  aws dynamodb create-table --table-name "$TABELA" --billing-mode PAY_PER_REQUEST \
    --attribute-definitions AttributeName=LockID,AttributeType=S --key-schema AttributeName=LockID,KeyType=HASH >/dev/null
  aws dynamodb wait table-exists --table-name "$TABELA"
fi
ARN_TABELA="$(aws dynamodb describe-table --table-name "$TABELA" --query Table.TableArn --output text)"
aws dynamodb tag-resource --resource-arn "$ARN_TABELA" \
  --tags Key=turma,Value=eda262 Key=grupo,Value=g05 Key=projeto,Value=engenharia-de-dados
echo "tabela $TABELA: tags ok"
