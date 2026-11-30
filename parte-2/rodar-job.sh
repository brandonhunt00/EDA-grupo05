#!/usr/bin/env bash
# rodar-job.sh - roda os dois jobs Glue da parte-2, um depois do outro (adaptado de LAB06/rodar-jobs.sh).
#
# Uso (de qualquer pasta, depois do terraform apply e do carregar-raw.sh):
#   parte-2/rodar-job.sh                 carga completa: raw -> trusted (MESES=todos) e trusted -> refined
#   parte-2/rodar-job.sh MESES=2026-06   backfill: reescreve só ano=2026/mes=06 da trusted e recalcula a refined
#   parte-2/rodar-job.sh MESES=2026-06 --so-trusted   só o job raw -> trusted (usado pelo verifica.sh)
#
# Os nomes vêm dos outputs do Terraform. Espera cada run terminar, imprime o estado, o tempo,
# o DPU-hora e o relatório JSON que o job gravou em s3://<pipeline>/relatorios/. Sai com
# código 1 se um run não terminar em SUCCEEDED.
set -euo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
export AWS_PAGER=""
TF="$(cd "$(dirname "$0")" && pwd)"

MESES="todos"; SO_TRUSTED=0
for a in "$@"; do
  case "$a" in
    MESES=*) MESES="${a#MESES=}" ;;
    --so-trusted) SO_TRUSTED=1 ;;
    *) echo "uso: $0 [MESES=todos|AAAA-MM[,AAAA-MM]] [--so-trusted]" >&2; exit 2 ;;
  esac
done
[[ "$MESES" == todos || "$MESES" =~ ^[0-9]{4}-[0-9]{2}(,[0-9]{4}-[0-9]{2})*$ ]] \
  || { echo "MESES inválido: $MESES" >&2; exit 2; }

# terraform com as credenciais da sessão corrente (funciona também com `aws login`, que o terraform não lê).
tf() { ( eval "$(aws configure export-credentials --format env 2>/dev/null)"; terraform "$@" ); }
out() { tf -chdir="$TF" output -raw "$1"; }
JOB_T="$(out job_trusted)"; JOB_R="$(out job_refined)"; PIPE="$(out bucket_pipeline)"

rodar() {   # $1 = job, $2 = argumentos JSON, $3 = relatório
  local job="$1" argumentos="$2" relatorio="$3" id estado
  id=$(aws glue start-job-run --job-name "$job" --arguments "$argumentos" --query JobRunId --output text)
  echo ">> $job ($argumentos): run $id"
  while :; do
    estado=$(aws glue get-job-run --job-name "$job" --run-id "$id" --query JobRun.JobRunState --output text)
    case "$estado" in
      SUCCEEDED) break ;;
      FAILED|ERROR|TIMEOUT|STOPPED)
        echo "!! $job terminou em $estado: $(aws glue get-job-run --job-name "$job" --run-id "$id" \
          --query JobRun.ErrorMessage --output text)" >&2
        return 1 ;;
    esac
    sleep 20
  done
  aws glue get-job-run --job-name "$job" --run-id "$id" \
    --query 'JobRun.{estado:JobRunState,segundos:ExecutionTime,dpu_segundos:DPUSeconds,workers:NumberOfWorkers,tipo:WorkerType}' \
    --output json
  aws s3 cp "s3://$PIPE/relatorios/execucoes/$relatorio-$id.json" -
  echo
}

rodar "$JOB_T" "{\"--MESES\":\"$MESES\"}" raw-para-trusted
[[ $SO_TRUSTED -eq 1 ]] || rodar "$JOB_R" "{}" trusted-para-refined
echo ">> pronto: MESES=$MESES"
