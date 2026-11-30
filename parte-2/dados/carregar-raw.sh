#!/usr/bin/env bash
# carregar-raw.sh - carrega a raw gerada por gerar_raw.py no bucket eda262-g05-lake-raw.
# Adaptado de LAB05/carregar-raw.sh. O bucket vem do output bucket_raw do Terraform de
# parte-2/: nada a digitar.
#
# Uso (de qualquer pasta, depois do terraform apply e do gerar_raw.py):
#   parte-2/dados/carregar-raw.sh            a carga normal: tudo, menos o lote atrasado.
#                                            Apaga antes o prefixo agendamentos/ do bucket,
#                                            então o bucket fica igual a saida/raw/ (estado
#                                            "antes do lote"). Rodar de novo dá o mesmo bucket.
#   parte-2/dados/carregar-raw.sh atrasado   só o lote atrasado (saida/atrasado/), sem apagar
#                                            nada. É a chegada que o backfill do mês conserta.
#
# Antes de subir, confere que a saída no disco é a que o relatorio-geracao.json descreve
# (mesmas linhas): carregar dados de outra geração quebraria o gabarito.
set -euo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
export AWS_PAGER=""
AQUI="$(cd "$(dirname "$0")" && pwd)"
TF="$(cd "$AQUI/.." && pwd)"
MODO="${1:-normal}"
REL="$AQUI/relatorio-geracao.json"

case "$MODO" in
  normal)   ORIGEM="$AQUI/saida/raw" ;;
  atrasado) ORIGEM="$AQUI/saida/atrasado" ;;
  *) echo "uso: $0 [normal|atrasado]" >&2; exit 2 ;;
esac
[[ -d "$ORIGEM/agendamentos" ]] || { echo "não achei $ORIGEM/agendamentos: rode python3 $AQUI/gerar_raw.py antes" >&2; exit 2; }
[[ -f "$REL" ]] || { echo "não achei $REL" >&2; exit 2; }

# terraform com as credenciais da sessão corrente (funciona também com `aws login`, que o terraform não lê).
tf() { ( eval "$(aws configure export-credentials --format env 2>/dev/null)"; terraform "$@" ); }
BUCKET="$(tf -chdir="$TF" output -raw bucket_raw 2>/dev/null)" \
  || { echo "sem o output bucket_raw: rode terraform apply em $TF antes" >&2; exit 2; }

# Linhas no disco (sem cabeçalho) x o que o gabarito espera para este modo.
read -r LINHAS ARQUIVOS ESPERADO < <(python3 -I - "$ORIGEM" "$REL" "$MODO" <<'EOF'
import csv, json, sys
from pathlib import Path
origem, rel, modo = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text(encoding="utf-8")), sys.argv[3]
linhas = arqs = 0
for arq in origem.rglob("*.csv"):
    arqs += 1
    with arq.open(encoding="utf-8", newline="") as f:
        linhas += sum(1 for _ in csv.reader(f)) - 1
esperado = rel["raw"]["linhas_sem_lote"] if modo == "normal" else rel["lote_atrasado"]["linhas"]
print(linhas, arqs, esperado)
EOF
)
if [[ "$LINHAS" != "$ESPERADO" ]]; then
  echo "a saída no disco tem $LINHAS linhas e o gabarito espera $ESPERADO: gere de novo antes de carregar" >&2
  exit 1
fi
echo ">> modo $MODO: $ARQUIVOS arquivo(s), $LINHAS linhas, para s3://$BUCKET/agendamentos/"

if [[ "$MODO" == normal ]]; then
  aws s3 rm "s3://$BUCKET/agendamentos/" --recursive --only-show-errors
fi
aws s3 sync "$ORIGEM/" "s3://$BUCKET/" --only-show-errors
aws s3 ls "s3://$BUCKET/agendamentos/" --recursive --summarize | tail -2
if [[ "$MODO" == normal ]]; then
  echo "esperado: Total Objects: $ARQUIVOS (sem o lote atrasado)"
else
  echo "esperado: o total anterior + 1 objeto (o lote em $(python3 -I -c "import json;print(json.load(open('$REL'))['lote_atrasado']['arquivo'])"))"
fi
