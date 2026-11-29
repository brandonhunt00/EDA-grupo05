#!/usr/bin/env bash
# bootstrap-lakeformation.sh - acrescenta quem está rodando como administrador do Lake Formation
# (escolha 1). É a ÚNICA alteração que a parte-2 faz na configuração do LF da conta:
#   - lê a configuração inteira e salva uma cópia (account id mascarado) em evidencias/parte-2/;
#   - se quem roda já é admin, não faz nada;
#   - senão, grava a MESMA configuração com o ARN acrescentado em DataLakeAdmins, copiando todos
#     os outros campos como vieram; nunca remove ninguém;
#   - relê e para com erro se algum admin anterior sumiu ou se mudou algo além do ARN acrescentado.
# Uso: ./bootstrap-lakeformation.sh   (uma vez, antes do terraform apply)
set -euo pipefail
export AWS_PAGER=""
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
cd "$(dirname "$0")"
EVID="../evidencias/parte-2"; mkdir -p "$EVID"
QUANDO="$(date -u +%Y%m%d-%H%M%S)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

CALLER="$(aws sts get-caller-identity --query Arn --output text)"
# Sessão de papel assumido: usa o ARN do papel (como o issuer_arn do LAB06).
ARN="$(python3 -I -c '
import re, sys
a = sys.argv[1]
m = re.match(r"arn:aws:sts::(\d+):assumed-role/([^/]+)/.+", a)
print(f"arn:aws:iam::{m.group(1)}:role/{m.group(2)}" if m else a)' "$CALLER")"

aws lakeformation get-data-lake-settings --output json > "$TMP/antes.json"
mascarar() { python3 -I -c 'import re,sys; print(re.sub(r"\b\d{12}\b", "<account_id>", sys.stdin.read()), end="")'; }
mascarar < "$TMP/antes.json" > "$EVID/lf-settings-antes-$QUANDO.json"

rc=0
python3 -I - "$TMP/antes.json" "$ARN" "$TMP/novo.json" <<'PY' || rc=$?
import json, sys
antes = json.load(open(sys.argv[1]))["DataLakeSettings"]
arn = sys.argv[2]
admins = [a["DataLakePrincipalIdentifier"] for a in antes.get("DataLakeAdmins", [])]
if arn in admins:
    print(f"{arn} já é administrador do Lake Formation: nada a fazer")
    sys.exit(3)
novo = dict(antes)   # todos os campos como vieram
novo["DataLakeAdmins"] = antes.get("DataLakeAdmins", []) + [{"DataLakePrincipalIdentifier": arn}]
json.dump(novo, open(sys.argv[3], "w"))
print(f"admins antes: {len(admins)}; acrescentando {arn}")
PY
if [[ $rc -eq 3 ]]; then
  cp "$EVID/lf-settings-antes-$QUANDO.json" "$EVID/lf-settings-depois-$QUANDO.json"; exit 0
elif [[ $rc -ne 0 ]]; then exit $rc; fi

aws lakeformation put-data-lake-settings --data-lake-settings "file://$TMP/novo.json"
aws lakeformation get-data-lake-settings --output json > "$TMP/depois.json"
mascarar < "$TMP/depois.json" > "$EVID/lf-settings-depois-$QUANDO.json"

python3 -I - "$TMP/antes.json" "$TMP/depois.json" "$ARN" <<'PY'
import json, sys
a = json.load(open(sys.argv[1]))["DataLakeSettings"]
d = json.load(open(sys.argv[2]))["DataLakeSettings"]
arn = sys.argv[3]
adm = lambda s: {x["DataLakePrincipalIdentifier"] for x in s.get("DataLakeAdmins", [])}
sumiram = adm(a) - adm(d)
entraram = adm(d) - adm(a)
outros = {k for k in set(a) | set(d) if k != "DataLakeAdmins" and a.get(k) != d.get(k)}
if sumiram:
    sys.exit(f"ERRO: administradores anteriores sumiram: {sorted(sumiram)}")
if entraram != {arn}:
    sys.exit(f"ERRO: a diferença nos admins não é só {arn}: {sorted(entraram)}")
if outros:
    sys.exit(f"ERRO: campos além de DataLakeAdmins mudaram: {sorted(outros)}")
print(f"ok: {len(adm(a))} administrador(es) anterior(es) preservado(s); só {arn} entrou; nenhum outro campo mudou")
PY
