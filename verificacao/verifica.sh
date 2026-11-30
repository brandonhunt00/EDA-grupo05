#!/usr/bin/env bash
# verificacao/verifica.sh - aceite da Parte 2 (EDA262, Grupo 05). Critérios descritos no README.md.
#
# Uso, da raiz do repositório, depois do terraform apply, da carga e dos jobs:
#   verificacao/verifica.sh                completo: confere o estado e roda os jobs para provar
#                                          idempotência, backfill e zero divergências (cerca de 30 min;
#                                          termina com o lote atrasado carregado e processado)
#   verificacao/verifica.sh --rapido       pula os critérios 17, 18 e 19, que disparam job, e avisa
#   verificacao/verifica.sh --pos-destroy  depois do terraform destroy: confere que não sobrou nada nosso
#
# Cada critério imprime: PASSA ou FALHA, a marca ([R] requisito do guia, [L] lição da AV1, [E] extra),
# o número do critério e uma linha de evidência com os números medidos. Os critérios são
# independentes: um erro num deles não interrompe os outros. Só o 1 é eliminatório. Os extras ficam
# num bloco próprio, com subtotal, e não mudam o código de saída. Sai com 1 se algum [R] ou [L] falhar.
#
# Nomes: vêm dos outputs do Terraform de parte-2/ e do gabarito parte-2/dados/relatorio-geracao.json.
# Nenhum account id fixo: o da conta corrente é lido em tempo de execução e mascarado na saída, que
# vai inteira para evidencias/parte-2/verifica-saida.txt (ou verifica-pos-destroy.txt).
set -uo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
export AWS_PAGER=""

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
TF="$RAIZ/parte-2"
APOIO="$RAIZ/verificacao/apoio.py"
GAB="$TF/dados/relatorio-geracao.json"
EVID="$RAIZ/evidencias/parte-2"
PREFIXO="eda262-g05"; PREFIXO_DB="eda262_g05"
MODO="completo"
case "${1:-}" in
  "") ;;
  --rapido) MODO="rapido" ;;
  --pos-destroy) MODO="pos-destroy" ;;
  *) echo "uso: $0 [--rapido|--pos-destroy]" >&2; exit 2 ;;
esac
mkdir -p "$EVID"
SAIDA="$EVID/verifica-saida.txt"; [[ "$MODO" == pos-destroy ]] && SAIDA="$EVID/verifica-pos-destroy.txt"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
CONTA="$(aws sts get-caller-identity --query Account --output text 2>/dev/null)" \
  || { echo "FALHA: sem credencial AWS válida (rode aws login ou configure o perfil); nada foi verificado" >&2; exit 2; }
CALLER="$(aws sts get-caller-identity --query Arn --output text)"
# Toda a saída passa pelo mascaramento do account id e vai para o arquivo de evidência.
exec > >(perl -pe "BEGIN{\$|=1} s/$CONTA/<conta>/g" | tee "$SAIDA") 2>&1

# terraform com as credenciais da sessão corrente (funciona também com `aws login`).
tf() { ( eval "$(aws configure export-credentials --format env 2>/dev/null)"; terraform -chdir="$TF" "$@" ); }
py() { python3 -I "$APOIO" "$@"; }

TOTAL_R=0; PASSA_R=0; TOTAL_E=0; PASSA_E=0; FALHOU=()
criterio() {   # $1 número, $2 marca (R, L ou E), $3 descrição, $4 função que imprime a evidência e devolve 0/1
  local num="$1" marca="$2" desc="$3" fn="$4" ev rc
  ev="$( "$fn" 2>&1 )"; rc=$?
  ev="$(printf '%s' "$ev" | tr '\n' ' ' | sed -E 's/  +/ /g; s/ $//')"
  if [[ "$marca" == E ]]; then TOTAL_E=$((TOTAL_E + 1)); else TOTAL_R=$((TOTAL_R + 1)); fi
  if [[ $rc -eq 0 ]]; then
    if [[ "$marca" == E ]]; then PASSA_E=$((PASSA_E + 1)); else PASSA_R=$((PASSA_R + 1)); fi
    printf 'PASSA  [%s] %-3s %s\n       %s\n' "$marca" "$num" "$desc" "$ev"
  else
    [[ "$marca" != E ]] && FALHOU+=("$num")
    printf 'FALHA  [%s] %-3s %s\n       %s\n' "$marca" "$num" "$desc" "$ev"
  fi
}
pulado() { printf 'PULADO [%s] %-3s %s\n       --rapido: este critério dispara jobs Glue; rode sem --rapido para prová-lo\n' "$2" "$1" "$3"; }

# ------------------------------------------------------------------ Athena como um perfil
assumir() {   # exporta credenciais do papel eda262-g05-<perfil> no shell corrente (use dentro de subshell)
  local ak sk st
  read -r ak sk st < <(aws sts assume-role --role-arn "$(py out "$TMP/out.json" "papel_$1")" \
    --role-session-name "$PREFIXO-verifica-$1" --duration-seconds 900 \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text) || return 1
  [[ -n "$st" ]] || return 1
  export AWS_ACCESS_KEY_ID="$ak" AWS_SECRET_ACCESS_KEY="$sk" AWS_SESSION_TOKEN="$st"; unset AWS_PROFILE
}
# athena <perfil> <sql>: imprime as linhas (TSV, sem cabeçalho); grava $TMP/q.{id,bytes,motivo};
# devolve 0 (SUCCEEDED), 3 (recusada ou cortada) ou 2 (erro de credencial).
athena() {
  ( assumir "$1" || exit 2
    rm -f "$TMP/q.id" "$TMP/q.bytes" "$TMP/q.motivo"
    id=$(aws athena start-query-execution --work-group "$(wg_de "$1")" --query-string "$2" \
         --query QueryExecutionId --output text 2>"$TMP/q.err") \
      || { tr '\n' ' ' < "$TMP/q.err" > "$TMP/q.motivo"; exit 3; }
    echo "$id" > "$TMP/q.id"
    while :; do
      read -r estado bytes < <(aws athena get-query-execution --query-execution-id "$id" \
        --query 'QueryExecution.[Status.State,Statistics.DataScannedInBytes]' --output text)
      case "$estado" in SUCCEEDED|FAILED|CANCELLED) break ;; esac
      sleep 1
    done
    echo "$bytes" > "$TMP/q.bytes"
    if [[ "$estado" != SUCCEEDED ]]; then
      aws athena get-query-execution --query-execution-id "$id" --query 'QueryExecution.Status.StateChangeReason' \
        --output text > "$TMP/q.motivo"
      exit 3
    fi
    aws athena get-query-results --query-execution-id "$id" --output json | py tsv )
}
wg_de() { py out "$TMP/out.json" "workgroup_$1" 2>/dev/null || echo "$WG"; }   # um workgroup por perfil (escolha 35)
qid() { echo "QueryExecutionId $(cat "$TMP/q.id" 2>/dev/null || echo -), $(cat "$TMP/q.bytes" 2>/dev/null || echo 0) bytes"; }
motivo() { cut -c1-160 < "$TMP/q.motivo" 2>/dev/null; }

# ================================================================== --pos-destroy
if [[ "$MODO" == pos-destroy ]]; then
  echo "verifica.sh --pos-destroy  $(date '+%Y-%m-%d %H:%M %Z')  conta <conta>  quem roda ${CALLER/$CONTA/<conta>}"
  echo
  BUCKETS=(lake-raw lake-trusted lake-refined athena-results pipeline)
  p1() { local b achou=(); for b in "${BUCKETS[@]}"; do
           aws s3api head-bucket --bucket "$PREFIXO-$b" >/dev/null 2>&1 && achou+=("$PREFIXO-$b"); done
         echo "buckets restantes: ${achou[*]:-nenhum} (de ${#BUCKETS[@]} procurados: ${BUCKETS[*]})"; [[ ${#achou[@]} -eq 0 ]]; }
  p2() { local n; n=$(aws glue get-databases --query "length(DatabaseList[?starts_with(Name,'$PREFIXO_DB')])" --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
         echo "databases $PREFIXO_DB*: $n"; [[ "$n" == 0 ]]; }
  p3() { local j r p w
         j=$(aws glue get-jobs --query "length(Jobs[?starts_with(Name,'$PREFIXO-')])" --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
         r=$(aws iam list-roles --query "length(Roles[?starts_with(RoleName,'$PREFIXO-')])" --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
         p=$(aws iam list-policies --scope Local --query "length(Policies[?starts_with(PolicyName,'$PREFIXO-')])" --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
         w=$(aws athena list-work-groups --query "length(WorkGroups[?starts_with(Name,'$PREFIXO-')])" --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
         echo "jobs=$j papéis=$r políticas=$p workgroups=$w"; [[ "$j$r$p$w" == 0000 ]]; }
  p4() { local n; n=$(aws lakeformation list-resources --query "length(ResourceInfoList[?contains(ResourceArn,':::$PREFIXO-lake-')])" --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
         echo "localizações registradas $PREFIXO-lake-*: $n"; [[ "$n" == 0 ]]; }
  p5() { local n; n=$(aws lakeformation list-permissions --query "length(PrincipalResourcePermissions[?contains(Principal.DataLakePrincipalIdentifier,':role/$PREFIXO-')])" --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
         echo "permissões LF para papéis $PREFIXO-*: $n"; [[ "$n" == 0 ]]; }
  p6() { local n; n=$(tf state list 2>/dev/null | wc -l | tr -d ' '); echo "terraform state list (workspace $(tf workspace show)): $n recursos"; [[ "$n" == 0 ]]; }
  p8() { local arns resto
         arns=$(aws resourcegroupstaggingapi get-resources --tag-filters Key=grupo,Values=g05 Key=turma,Values=eda262 \
           --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n' | sed '/^$/d') || return 1
         resto=$(printf '%s\n' "$arns" | grep -v -E ":::$PREFIXO-tfstate$|:table/$PREFIXO-tflock$" | sed '/^$/d' || true)
         echo "recursos com turma=eda262 e grupo=g05 (Tagging API): $(printf '%s\n' "$arns" | sed '/^$/d' | wc -l | tr -d ' '); fora o backend: ${resto:-nenhum}"
         [[ -z "$resto" ]]; }
  e7() { local n; n=$(aws logs describe-log-groups --log-group-name-prefix "$PREFIXO-" --query 'length(logGroups)' --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
         echo "grupos de logs $PREFIXO-*: $n"; [[ "$n" == 0 ]]; }
  x2() { local antes; antes=$(ls -1 "$EVID"/lf-settings-antes-*.json 2>/dev/null | head -1)
         aws lakeformation get-data-lake-settings --output json > "$TMP/lf.json"
         python3 -I - "$TMP/lf.json" "$antes" "$CONTA" <<'EOF'
import json, sys
agora = {a["DataLakePrincipalIdentifier"] for a in json.load(open(sys.argv[1]))["DataLakeSettings"]["DataLakeAdmins"]}
antes = set()
if sys.argv[2]:
    antes = {a["DataLakePrincipalIdentifier"].replace("<account_id>", sys.argv[3])
             for a in json.load(open(sys.argv[2]))["DataLakeSettings"]["DataLakeAdmins"]}
sumiu = antes - agora
print(f"admins do LF agora: {len(agora)}; os {len(antes)} de antes do bootstrap continuam: {not sumiu}; "
      "o acrescentado pelo bootstrap-lakeformation.sh fica (exceção declarada)")
sys.exit(1 if sumiu else 0)
EOF
       }
  echo "== requisitos"
  criterio P1 R "Nenhum dos 5 buckets $PREFIXO-*" p1
  criterio P2 R "Nenhum database $PREFIXO_DB*" p2
  criterio P3 R "Nenhum job, papel, política nem workgroup $PREFIXO-*" p3
  criterio P4 R "Nenhuma localização registrada no LF dos três buckets das camadas" p4
  criterio P5 R "Nenhuma permissão LF para os papéis $PREFIXO-*" p5
  criterio P6 R "terraform state list vazio" p6
  criterio P8 R "Por tag: nada com turma=eda262 e grupo=g05 além do backend" p8
  echo; echo "== extras"
  criterio P7 E "Nenhum grupo de logs $PREFIXO-* (escolha 30)" e7
  echo; echo "== exceções declaradas (informativo)"
  echo "backend: bucket $PREFIXO-tfstate versionamento=$(aws s3api get-bucket-versioning --bucket "$PREFIXO-tfstate" --query Status --output text 2>&1);" \
       "tabela $PREFIXO-tflock $(aws dynamodb describe-table --table-name "$PREFIXO-tflock" --query Table.TableStatus --output text 2>&1)"
  x2
  echo
  echo "RESULTADO pos-destroy: $PASSA_R/$TOTAL_R requisitos em PASSA; extras $PASSA_E/$TOTAL_E"
  if [[ ${#FALHOU[@]} -eq 0 ]]; then echo "código de saída 0"; exit 0; else echo "FALHARAM: ${FALHOU[*]}"; exit 1; fi
fi

# ================================================================== modo normal
echo "verifica.sh ($MODO)  $(date '+%Y-%m-%d %H:%M %Z')  conta <conta>  quem roda ${CALLER/$CONTA/<conta>}"
tf output -json > "$TMP/out.json" 2>"$TMP/out.err"
if [[ ! -s "$TMP/out.json" || "$(tr -d ' \n' < "$TMP/out.json")" == "{}" ]]; then
  echo "FALHA: sem outputs do Terraform em parte-2/ ($(head -c 200 "$TMP/out.err")); rode terraform init e apply"; exit 1
fi
o() { py out "$TMP/out.json" "$1"; }
RAW=$(o bucket_raw); TRU=$(o bucket_trusted); REF=$(o bucket_refined); RES=$(o bucket_athena_results); PIPE=$(o bucket_pipeline)
DB_RAW=$(o database_raw); DB_TRU=$(o database_trusted); DB_REF=$(o database_refined); WG=$(o workgroup)
JOB_T=$(o job_trusted); JOB_R=$(o job_refined); LOGS=$(o log_group_jobs)
META=$(o meta_custo_bytes); TETO=$(o teto_workgroup_bytes)
INICIO=$(python3 -I -c "import json,sys;print(json.loads(sys.argv[1])['inicio'])" "$(o periodo)")
FIM=$(python3 -I -c "import json,sys;print(json.loads(sys.argv[1])['fim'])" "$(o periodo)")
LOTE_CHAVE=$(py relatorio "$GAB" lote_atrasado.arquivo)
LOTE_MES=$(py relatorio "$GAB" lote_atrasado.mes_consulta)
LOTE_LINHAS=$(py relatorio "$GAB" lote_atrasado.linhas)
LOTE_PART="ano=${LOTE_MES%-*}/mes=${LOTE_MES#*-}"
estado_lote() { aws s3api head-object --bucket "$RAW" --key "$LOTE_CHAVE" >/dev/null 2>&1 && echo com || echo sem; }
LOTE=$(estado_lote)
esp() { py esperado "$GAB" "$LOTE" "$1"; }
echo "estado da raw: $LOTE o lote atrasado ($LOTE_CHAVE); meta=$META bytes; teto=$TETO bytes"

# Quem roda precisa ser admin do LF (D19 do DECISOES.md: outro grupo pode ter zerado a lista).
EU=$(python3 -I -c "import re,sys;a=sys.argv[1];m=re.match(r'arn:aws:sts::(\d+):assumed-role/([^/]+)/',a);print(f'arn:aws:iam::{m[1]}:role/{m[2]}' if m else a)" "$CALLER")
ADMINS=$(aws lakeformation get-data-lake-settings --query 'DataLakeSettings.DataLakeAdmins[].DataLakePrincipalIdentifier' --output text | tr '\t' '\n')
if ! grep -qxF "$EU" <<< "$ADMINS"; then
  echo "AVISO: quem roda não é administrador do Lake Formation. Rode parte-2/bootstrap-lakeformation.sh e repita;"
  echo "       os critérios de permissão (20 a 23) dependem disso."
fi
echo

# ------------------------------------------------------------------ critérios
c01() { local ws tipo bkt chave tab ver est obj
  ws=$(tf workspace show)
  read -r tipo bkt chave tab < <(python3 -I -c "
import json,sys
b=json.load(open(sys.argv[1]))['backend']; c=b['config']
print(b['type'], c['bucket'], c['key'], c.get('dynamodb_table') or '-')" "$TF/.terraform/terraform.tfstate")
  ver=$(aws s3api get-bucket-versioning --bucket "$bkt" --query Status --output text 2>&1)
  est=$(aws dynamodb describe-table --table-name "$tab" --query Table.TableStatus --output text 2>&1)
  obj=$(aws s3api head-object --bucket "$bkt" --key "env:/$ws/$chave" --query ContentLength --output text 2>&1)
  echo "backend=$tipo bucket=$bkt (versionamento $ver), lock=$tab ($est), state=env:/$ws/$chave ($obj bytes), workspace=$ws"
  [[ "$tipo" == s3 && "$ver" == Enabled && "$est" == ACTIVE && "$obj" =~ ^[0-9]+$ && "$ws" == dev ]]; }
c02() { local b ok=0 v
  for b in "$RAW" "$TRU" "$REF" "$RES" "$PIPE"; do
    v=$(aws s3api get-public-access-block --bucket "$b" --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]' --output text 2>&1)
    if [[ "$v" == $'True\tTrue\tTrue\tTrue' ]]; then ok=$((ok + 1)); else echo "$b: $v;"; fi
  done; echo "$ok de 5 buckets com public access block completo: $RAW, $TRU, $REF, $RES, $PIPE"; [[ $ok -eq 5 ]]; }
c03() { local ok=0 n=0 falta=() b k d j r
  chk() { n=$((n + 1)); if py tags <<< "$2"; then ok=$((ok + 1)); else falta+=("$1"); fi; }
  for b in "$RAW" "$TRU" "$REF" "$RES" "$PIPE" "$PREFIXO-tfstate"; do chk "$b" "$(aws s3api get-bucket-tagging --bucket "$b" --output json 2>/dev/null)"; done
  for k in scripts/pipeline_trusted.py scripts/pipeline_refined.py scripts/regras.py; do chk "$k" "$(aws s3api get-object-tagging --bucket "$PIPE" --key "$k" --output json 2>/dev/null)"; done
  for d in "$DB_RAW" "$DB_TRU" "$DB_REF"; do chk "$d" "$(aws glue get-tags --resource-arn "arn:aws:glue:$AWS_DEFAULT_REGION:$CONTA:database/$d" --output json 2>/dev/null)"; done
  for j in "$JOB_T" "$JOB_R"; do chk "$j" "$(aws glue get-tags --resource-arn "arn:aws:glue:$AWS_DEFAULT_REGION:$CONTA:job/$j" --output json 2>/dev/null)"; done
  for r in engenharia analista gestor lf glue-job; do chk "$PREFIXO-$r" "$(aws iam list-role-tags --role-name "$PREFIXO-$r" --output json 2>/dev/null)"; done
  for r in engenharia analista gestor; do
    chk "$PREFIXO-consumo-$r" "$(aws iam list-policy-tags --policy-arn "arn:aws:iam::$CONTA:policy/$PREFIXO-consumo-$r" --output json 2>/dev/null)"
    chk "$(wg_de $r)" "$(aws athena list-tags-for-resource --resource-arn "arn:aws:athena:$AWS_DEFAULT_REGION:$CONTA:workgroup/$(wg_de $r)" --output json 2>/dev/null)"
  done
  chk "$LOGS" "$(aws logs list-tags-log-group --log-group-name "$LOGS" --output json 2>/dev/null)"
  chk "$PREFIXO-tflock" "$(aws dynamodb list-tags-of-resource --resource-arn "arn:aws:dynamodb:$AWS_DEFAULT_REGION:$CONTA:table/$PREFIXO-tflock" --output json 2>/dev/null)"
  echo "$ok de $n recursos da lista explícita (D22 do DECISOES.md) com turma=eda262, grupo=g05 e projeto=engenharia-de-dados${falta:+; sem as tags: ${falta[*]}}"
  [[ $ok -eq $n ]]; }
c04() { local d; for d in "$DB_RAW" "$DB_TRU" "$DB_REF"; do aws glue get-tables --database-name "$d" --output json > "$TMP/t-$d.json" || return 1; done
  python3 -I - "$TMP/t-$DB_RAW.json" "$TMP/t-$DB_TRU.json" "$TMP/t-$DB_REF.json" <<'EOF'
import json, sys
raw, tru, ref = (json.load(open(p))["TableList"] for p in sys.argv[1:4])
erros = []
for t in raw:
    sd, p = t["StorageDescriptor"], t["Parameters"]
    if any(c["Type"] != "string" for c in sd["Columns"]): erros.append(f"{t['Name']}: coluna não string")
    if "OpenCSVSerde" not in sd["SerdeInfo"]["SerializationLibrary"]: erros.append(f"{t['Name']}: serde")
    if [k["Name"] for k in t["PartitionKeys"]] != ["dt"] or p.get("projection.dt.range") != "2025-10-01,2026-12-01":
        erros.append(f"{t['Name']}: projeção dt")
for t in tru + ref:
    sd, p = t["StorageDescriptor"], t["Parameters"]
    if "parquet" not in sd["InputFormat"].lower(): erros.append(f"{t['Name']}: não é Parquet")
    if [k["Name"] for k in t["PartitionKeys"]] != ["ano", "mes"] or p.get("projection.ano.values") != "2025,2026" \
       or p.get("projection.enabled") != "true":
        erros.append(f"{t['Name']}: projeção ano/mes")
print(f"raw {sorted(t['Name'] for t in raw)}: string, OpenCSVSerde, projeção dt 2025-10-01..2026-12-01; "
      f"trusted {[t['Name'] for t in tru]} e refined {sorted(t['Name'] for t in ref)}: Parquet, projeção ano 2025-2026 e mes 01-12"
      + (f"; ERROS: {erros}" if erros else ""))
sys.exit(1 if erros or len(raw) != 3 or len(tru) != 1 or len(ref) != 2 else 0)
EOF
}
c05() { local n iac lfs
  n=$(aws glue get-crawlers --output json | python3 -I -c "
import json,sys
c=json.load(sys.stdin)['Crawlers']
print(sum(1 for x in c if x['Name'].startswith('$PREFIXO') or x.get('DatabaseName','').startswith('$PREFIXO_DB')))") || return 1
  iac=$(grep -rEn '^\s*resource\s+"aws_glue_crawler"' "$TF" --include='*.tf' | wc -l | tr -d ' ')
  lfs=$(grep -rEn '^\s*resource\s+"aws_lakeformation_data_lake_settings"' "$TF" --include='*.tf' | wc -l | tr -d ' ')
  echo "crawlers nossos na conta: $n; resource aws_glue_crawler no IaC: $iac; resource aws_lakeformation_data_lake_settings no IaC: $lfs"
  [[ "$n$iac$lfs" == 000 ]]; }
c06() { local s n tot=0 ev=()
  for s in a b c; do
    n=$(athena engenharia "SELECT COUNT(*) FROM $DB_RAW.sistema_$s") || { echo "sistema_$s: $(motivo)"; return 1; }
    ev+=("sistema_$s=$n (gabarito $(esp raw_$s))"); tot=$((tot + n))
  done
  echo "raw por Athena: ${ev[*]}; total $tot (gabarito $(esp raw_total) = distintos + reenvios + pré-exportações, $LOTE o lote)"
  [[ "$tot" == "$(esp raw_total)" && "$n" == "$(esp raw_c)" ]]; }
c07() { local r n d; r=$(athena engenharia "SELECT COUNT(*), COUNT(DISTINCT agendamento_id) FROM $DB_TRU.agendamentos") || { motivo; return 1; }
  read -r n d <<< "$r"; echo "count(*)=$n, distintos=$d, gabarito=$(esp trusted) ($LOTE o lote); $(qid)"; [[ "$n" == "$d" && "$n" == "$(esp trusted)" ]]; }
c08() { local r a b c d e f; r=$(athena engenharia "SELECT
   COUNT_IF(status IS NULL OR status NOT IN ('REALIZADO','NO_SHOW','CANCELADO','AGENDADO','CONFIRMADO')),
   COUNT_IF(sexo IS NULL OR sexo NOT IN ('MASCULINO','FEMININO')),
   COUNT_IF(canal_agendamento IS NULL OR canal_agendamento NOT IN ('APP','SITE','TELEFONE','PRESENCIAL')),
   COUNT_IF(especialidade IS NULL OR especialidade NOT IN ('Cardiologia','Dermatologia','Ortopedia','Pediatria','Neurologia')),
   COUNT_IF(unidade_id IS NULL OR unidade_id NOT IN ('U001','U002','U003','U004','U005','U006','U007','U008','U009','U010')),
   COUNT_IF(faixa_etaria IS NULL OR faixa_etaria NOT IN ('0-17','18-21','22-30','31-45','46-60','61+'))
   FROM $DB_TRU.agendamentos") || { motivo; return 1; }
  read -r a b c d e f <<< "$r"
  echo "fora do domínio: status=$a sexo=$b canal=$c especialidade=$d unidade=$e faixa_etaria=$f; $(qid)"; [[ "$a$b$c$d$e$f" == 000000 ]]; }
c09() { local r a b c d e; r=$(athena engenharia "SELECT
   COUNT_IF(dias_antecedencia < 0),
   COUNT_IF(data_agendamento > data_consulta),
   COUNT_IF(data_consulta NOT BETWEEN DATE '$INICIO' AND DATE '$FIM'),
   COUNT_IF(NOT ((especialidade='Cardiologia' AND valor_consulta BETWEEN 220 AND 420) OR (especialidade='Dermatologia' AND valor_consulta BETWEEN 160 AND 320)
             OR (especialidade='Ortopedia' AND valor_consulta BETWEEN 200 AND 380) OR (especialidade='Pediatria' AND valor_consulta BETWEEN 140 AND 280)
             OR (especialidade='Neurologia' AND valor_consulta BETWEEN 260 AND 480))),
   COUNT_IF(data_consulta IS NULL OR data_agendamento IS NULL OR valor_consulta IS NULL OR dias_antecedencia IS NULL)
   FROM $DB_TRU.agendamentos") || { motivo; return 1; }
  read -r a b c d e <<< "$r"
  echo "violações: antecedência negativa=$a, marcação depois da consulta=$b, consulta fora de $INICIO..$FIM=$c, valor fora da faixa=$d, data ou valor nulo=$e (idade: faixa_etaria no critério 8); $(qid)"
  [[ "$a$b$c$d$e" == 00000 ]]; }
c10() { aws s3 cp "s3://$PIPE/relatorios/raw-para-trusted.json" "$TMP/rel-t.json" --only-show-errors || return 1
  echo "relatório raw-para-trusted (MESES=$(py relatorio "$TMP/rel-t.json" meses)):"
  py motivos "$TMP/rel-t.json" "$GAB"; }
c11() { local r dif; r=$(athena engenharia "SELECT ano || '-' || mes, COUNT(*), COUNT_IF(status IN ('REALIZADO','NO_SHOW')), COUNT_IF(status='NO_SHOW'),
   CAST(SUM(CASE WHEN status='NO_SHOW' THEN valor_consulta END) AS DECIMAL(14,2)) FROM $DB_TRU.agendamentos GROUP BY 1 ORDER BY 1") || { motivo; return 1; }
  printf '%s\n' "$r" | tr '\t' ' ' > "$TMP/meses-t.txt"; py meses "$GAB" "$LOTE" > "$TMP/meses-g.txt"
  dif=$(diff "$TMP/meses-g.txt" "$TMP/meses-t.txt" | grep -c '^>' || true)
  echo "12 meses × (linhas, consultas, no-shows, impacto) da trusted contra o gabarito ($LOTE o lote): $(wc -l < "$TMP/meses-t.txt" | tr -d ' ') meses lidos, $dif diferente(s); $(qid)"
  [[ $dif -eq 0 && $(wc -l < "$TMP/meses-t.txt") -eq 12 ]]; }
c12() { aws s3api list-objects-v2 --bucket "$TRU" --prefix agendamentos/ --output json | py etags > "$TMP/obj-t.txt" || return 1
  python3 -I - "$TMP/obj-t.txt" <<'EOF'
import collections, sys
por = collections.defaultdict(list)
for l in open(sys.argv[1]):
    p, k, e, s = l.split()
    if k.endswith(".parquet"): por[p].append((k, int(s)))
esperadas = [f"ano={a}/mes={m:02d}" for a, m in [(2025, 12)] + [(2026, i) for i in range(1, 12)]]
nao_snappy = [k for v in por.values() for k, _ in v if ".snappy." not in k]
maximo = max((len(v) for v in por.values()), default=0)
print(f"{len(por)} partições ({min(por, default='-')} a {max(por, default='-')}), no máximo {maximo} arquivo(s) por pasta, "
      f"{sum(len(v) for v in por.values())} arquivos Parquet Snappy, {sum(s for v in por.values() for _, s in v)} bytes"
      + (f"; não Snappy: {nao_snappy[:2]}" if nao_snappy else ""))
sys.exit(0 if sorted(por) == esperadas and maximo <= 2 and not nao_snappy else 1)
EOF
}
reconciliar() {   # $1 tabela da refined
  local r meses iguais ns imp
  r=$(athena engenharia "WITH t AS (SELECT ano, mes, COUNT_IF(status IN ('REALIZADO','NO_SHOW')) c, COUNT_IF(status='NO_SHOW') n,
     CAST(SUM(CASE WHEN status='NO_SHOW' THEN valor_consulta END) AS DECIMAL(14,2)) i FROM $DB_TRU.agendamentos GROUP BY 1, 2),
   r AS (SELECT ano, mes, SUM(total_consultas) c, SUM(total_no_shows) n, CAST(SUM(impacto_financeiro) AS DECIMAL(14,2)) i FROM $DB_REF.$1 GROUP BY 1, 2)
   SELECT COUNT(*), COUNT_IF(t.c = r.c AND t.n = r.n AND t.i = r.i), SUM(r.n), SUM(r.i) FROM t FULL OUTER JOIN r ON t.ano = r.ano AND t.mes = r.mes") || { motivo; return 1; }
  read -r meses iguais ns imp <<< "$r"
  echo "$1 contra a trusted: $iguais de $meses meses iguais em consultas, no-shows e impacto (total $ns no-shows, R\$ $imp); $(qid)"
  [[ "$meses" == 12 && "$iguais" == 12 ]]; }
c13() { reconciliar no_show_mensal; }
c14() { local cols proib
  cols=$(aws glue get-tables --database-name "$DB_REF" --query 'TableList[].[StorageDescriptor.Columns[].Name, PartitionKeys[].Name]' --output text | tr '\t' '\n' | sed '/^$/d' | sort -u)
  proib=$(printf '%s\n' "$cols" | grep -xE 'paciente_id|agendamento_id|profissional_id|nascimento|paciente_raw' || true)
  echo "colunas da refined (Glue): $(printf '%s\n' "$cols" | tr '\n' ' ')- colunas por paciente: ${proib:-nenhuma}"; [[ -z "$proib" ]]; }
c15() { local r b c n i
  r=$(athena gestor "$(cat "$TF/consultas/pergunta_principal.sql")") || { motivo; return 1; }
  b=$(cat "$TMP/q.bytes")
  read -r c n i < <(printf '%s\n' "$r" | python3 -I -c "
import sys
from decimal import Decimal
c = n = 0; i = Decimal(0)
for l in sys.stdin:
    p = l.rstrip('\n').split('\t'); c += int(p[2]); n += int(p[3]); i += Decimal(p[5])
print(c, n, f'{i:.2f}')")
  echo "pergunta de negócio (parte-2/consultas/pergunta_principal.sql) como gestor: $b bytes, meta $META ($(python3 -I -c "print(f'{100*$b/$META:.2f}')")% da meta);" \
       "$c consultas, $n no-shows, R\$ $i (gabarito $(esp consultas), $(esp no_shows), R\$ $(esp impacto_financeiro)); $(qid)"
  [[ "$b" -le "$META" && "$c" == "$(esp consultas)" && "$n" == "$(esp no_shows)" && "$i" == "$(esp impacto_financeiro)" ]]; }
c16() { local enf cut rc b r e c
  enf=True; cut=$TETO
  for r in engenharia analista gestor; do
    read -r e c < <(aws athena get-work-group --work-group "$(wg_de $r)" --query 'WorkGroup.Configuration.[EnforceWorkGroupConfiguration,BytesScannedCutoffPerQuery]' --output text)
    [[ "$e" == True ]] || enf="$e ($(wg_de $r))"; [[ "$c" == "$TETO" ]] || cut="$c ($(wg_de $r))"
  done
  athena engenharia "$(cat "$TF/consultas/pergunta_principal_raw.sql")" > /dev/null; rc=$?; b=$(cat "$TMP/q.bytes" 2>/dev/null || echo 0)
  echo "workgroups $(wg_de engenharia), $(wg_de analista), $(wg_de gestor): enforce=$enf, teto=$cut (variável $TETO); a pergunta sobre a raw inteira foi $([[ $rc -eq 3 ]] && echo cortada || echo ACEITA) com $b bytes lidos: $(motivo | cut -c1-100); $(qid)"
  [[ "$enf" == True && "$cut" == "$TETO" && $rc -eq 3 ]] && grep -qi 'limit' "$TMP/q.motivo"; }

# ---- foto do estado para 17 a 19: contagens, checksums das linhas e número de arquivos
foto() {   # $1 arquivo de saída
  local t r1 r2 arq_t arq_r
  t=$(athena engenharia "SELECT COUNT(*), COUNT(DISTINCT agendamento_id), to_hex(checksum(concat_ws('|', agendamento_id, paciente_id, unidade_id, estado_unidade,
       regiao_unidade, sexo, faixa_etaria, especialidade, profissional_id, CAST(data_agendamento AS varchar), CAST(data_consulta AS varchar), hora_consulta, status,
       canal_agendamento, tipo_consulta, CAST(valor_consulta AS varchar), CAST(dias_antecedencia AS varchar), sistema_origem, CAST(chegada AS varchar), ano, mes)))
       FROM $DB_TRU.agendamentos") || return 1
  r1=$(athena engenharia "SELECT COUNT(*), SUM(total_no_shows), to_hex(checksum(concat_ws('|', unidade_id, especialidade, faixa_etaria, sexo,
       CAST(total_consultas AS varchar), CAST(total_no_shows AS varchar), CAST(impacto_financeiro AS varchar), ano, mes))) FROM $DB_REF.no_show_mensal") || return 1
  r2=$(athena engenharia "SELECT COUNT(*), SUM(total_no_shows), to_hex(checksum(concat_ws('|', canal_agendamento, faixa_antecedencia, faixa_reincidencia,
       CAST(total_consultas AS varchar), CAST(total_no_shows AS varchar), CAST(impacto_financeiro AS varchar), ano, mes))) FROM $DB_REF.no_show_comportamento_mensal") || return 1
  arq_t=$(aws s3api list-objects-v2 --bucket "$TRU" --prefix agendamentos/ --output json | py etags | grep -c '\.parquet ')
  arq_r=$(aws s3api list-objects-v2 --bucket "$REF" --output json | py etags | grep -c '\.parquet ')
  printf 'trusted [linhas distintos checksum] %s | no_show_mensal [linhas no_shows checksum] %s | comportamento %s | arquivos trusted=%s refined=%s\n' \
    "$(echo $t)" "$(echo $r1)" "$(echo $r2)" "$arq_t" "$arq_r" > "$1"
}
etags_fora() { aws s3api list-objects-v2 --bucket "$TRU" --prefix agendamentos/ --output json | py etags | grep '\.parquet ' | grep -v "^$LOTE_PART " | awk '{print $1, $2, $3}' | sort; }
contar_mes() { athena engenharia "SELECT COUNT(*) FROM $DB_TRU.agendamentos WHERE ano = '${LOTE_MES%-*}' AND mes = '${LOTE_MES#*-}'"; }
job() { "$TF/rodar-job.sh" "$@" > "$TMP/job.log" 2>&1 || { echo "job falhou: $(grep '!!' "$TMP/job.log" | head -1)"; return 1; }; }
c17() { foto "$TMP/f-antes.txt" || { motivo; return 1; }
  job || return 1
  foto "$TMP/f-depois.txt" || { motivo; return 1; }
  echo "antes: $(cat "$TMP/f-antes.txt") || depois de rodar os dois jobs de novo: $(cat "$TMP/f-depois.txt")"
  cmp -s "$TMP/f-antes.txt" "$TMP/f-depois.txt"; }
c18() { local antes depois again outras g_antes g_depois iguais
  aws s3 rm "s3://$RAW/$LOTE_CHAVE" --only-show-errors || return 1
  job MESES="$LOTE_MES" --so-trusted || return 1
  antes=$(contar_mes) || { motivo; return 1; }; etags_fora > "$TMP/e1.txt"
  aws s3 cp "$TF/dados/saida/atrasado/$LOTE_CHAVE" "s3://$RAW/$LOTE_CHAVE" --only-show-errors || return 1
  job MESES="$LOTE_MES" --so-trusted || return 1
  depois=$(contar_mes) || { motivo; return 1; }; etags_fora > "$TMP/e2.txt"
  job MESES="$LOTE_MES" || return 1
  again=$(contar_mes) || { motivo; return 1; }; etags_fora > "$TMP/e3.txt"
  outras=$(awk '{print $1}' "$TMP/e1.txt" | sort -u | wc -l | tr -d ' ')
  g_antes=$(py esperado "$GAB" sem mes_lote); g_depois=$(py esperado "$GAB" com mes_lote)
  cmp -s "$TMP/e1.txt" "$TMP/e2.txt" && cmp -s "$TMP/e2.txt" "$TMP/e3.txt" && iguais=sim || iguais=NÃO
  echo "$LOTE_PART: sem o lote $antes (gabarito $g_antes) -> lote chega e backfill MESES=$LOTE_MES: $depois (gabarito $g_depois), +$((depois - antes)) (lote: $LOTE_LINHAS);" \
       "backfill repetido: $again; as outras $outras partições com o mesmo ETag nos três runs: $iguais"
  [[ "$antes" == "$g_antes" && "$depois" == "$g_depois" && "$again" == "$depois" && "$outras" == 11 && $iguais == sim ]]; }
c19() { foto "$TMP/f-backfill.txt" || { motivo; return 1; }
  job || return 1
  foto "$TMP/f-todos.txt" || { motivo; return 1; }
  echo "depois do backfill: $(cat "$TMP/f-backfill.txt") || depois de um MESES=todos completo: $(cat "$TMP/f-todos.txt")"
  cmp -s "$TMP/f-backfill.txt" "$TMP/f-todos.txt"; }
c20() { local alvo n tot=0
  for alvo in "{\"Database\":{\"Name\":\"$DB_RAW\"}}" "{\"Database\":{\"Name\":\"$DB_TRU\"}}" "{\"Database\":{\"Name\":\"$DB_REF\"}}" \
              "{\"Table\":{\"DatabaseName\":\"$DB_RAW\",\"Name\":\"sistema_a\"}}" "{\"Table\":{\"DatabaseName\":\"$DB_RAW\",\"Name\":\"sistema_b\"}}" \
              "{\"Table\":{\"DatabaseName\":\"$DB_RAW\",\"Name\":\"sistema_c\"}}" "{\"Table\":{\"DatabaseName\":\"$DB_TRU\",\"Name\":\"agendamentos\"}}" \
              "{\"Table\":{\"DatabaseName\":\"$DB_REF\",\"Name\":\"no_show_mensal\"}}" "{\"Table\":{\"DatabaseName\":\"$DB_REF\",\"Name\":\"no_show_comportamento_mensal\"}}"; do
    n=$(aws lakeformation list-permissions --principal DataLakePrincipalIdentifier=IAM_ALLOWED_PRINCIPALS --resource "$alvo" \
        --query 'length(PrincipalResourcePermissions)' --output text | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}') || return 1
    tot=$((tot + n))
  done; echo "permissões de IAM_ALLOWED_PRINCIPALS nos 3 databases e nas 6 tabelas: $tot"; [[ $tot -eq 0 ]]; }
recusa() {   # $1 perfil, $2 sql: 0 se o Athena recusou por permissão
  athena "$1" "$2" > /dev/null; [[ $? -eq 3 ]] && grep -qiE 'denied|permission|not authorized|insufficient' "$TMP/q.motivo"; }
c21() { local n ok_t ok_r m_t s3
  n=$(athena gestor "SELECT SUM(total_no_shows) FROM $DB_REF.no_show_mensal") || { echo "refined: $(motivo)"; return 1; }
  if recusa gestor "SELECT COUNT(*) FROM $DB_TRU.agendamentos"; then ok_t=recusada; else ok_t=ACEITA; fi; m_t=$(motivo | cut -c1-80)
  if recusa gestor "SELECT COUNT(*) FROM $DB_RAW.sistema_a"; then ok_r=recusada; else ok_r=ACEITA; fi
  s3=$( ( assumir gestor && aws s3 ls "s3://$REF/" 2>&1 ) || true )
  [[ "$s3" == *AccessDenied* ]] && s3=recusado || s3=ACEITO
  echo "gestor: refined responde $n no-shows (gabarito $(esp no_shows)); trusted $ok_t (\"$m_t\"); raw $ok_r; aws s3 ls na refined $s3"
  [[ "$n" == "$(esp no_shows)" && $ok_t == recusada && $ok_r == recusada && $s3 == recusado ]]; }
c22() { local t r ok_r
  t=$(athena analista "SELECT COUNT(*) FROM $DB_TRU.agendamentos") || { echo "trusted: $(motivo)"; return 1; }
  r=$(athena analista "SELECT SUM(total_no_shows) FROM $DB_REF.no_show_comportamento_mensal") || { echo "refined: $(motivo)"; return 1; }
  if recusa analista "SELECT COUNT(*) FROM $DB_RAW.sistema_b"; then ok_r=recusada; else ok_r=ACEITA; fi
  echo "analista: trusted responde $t linhas (gabarito $(esp trusted)); refined responde $r no-shows (gabarito $(esp no_shows)); raw $ok_r (\"$(motivo | cut -c1-80)\")"
  [[ "$t" == "$(esp trusted)" && "$r" == "$(esp no_shows)" && $ok_r == recusada ]]; }
c23() { local a b c
  a=$(athena engenharia "SELECT COUNT(*) FROM $DB_RAW.sistema_c") || { echo "raw: $(motivo)"; return 1; }
  b=$(athena engenharia "SELECT COUNT(DISTINCT paciente_id) FROM $DB_TRU.agendamentos") || { echo "trusted: $(motivo)"; return 1; }
  c=$(athena engenharia "SELECT COUNT(*) FROM $DB_REF.no_show_mensal") || { echo "refined: $(motivo)"; return 1; }
  echo "engenharia: raw.sistema_c=$a linhas (gabarito $(esp raw_c)); trusted com paciente_id: $b pacientes distintos; refined.no_show_mensal=$c linhas"
  [[ "$a" == "$(esp raw_c)" && "$b" -gt 0 && "$c" -gt 0 ]]; }
c24() { local n; n=$(wc -l < "$SAIDA" | tr -d ' '); echo "${SAIDA#$RAIZ/} tem $n linhas até este ponto; o resumo entra no fim desta execução"; [[ $n -gt 10 ]]; }
c25() { local v; v=$(git -C "$RAIZ" ls-files | grep -E '(^|/)tfplan$|\.tfplan$|\.tfstate|(^|/)backend\.hcl$' || true)
  echo "arquivos de plan, state ou backend.hcl versionados: ${v:-nenhum}"; [[ -z "$v" ]]; }
c26() { local f="$RAIZ/DECISOES.md" p i faltam=()
  [[ -f "$f" ]] || { echo "DECISOES.md não existe"; return 1; }
  p=$( { grep -niE 'a completar|pendente|pendência' "$f"; grep -nE '\b(TODO|TBD|FIXME)\b' "$f"; } | head -3 || true)
  for i in $(seq -w 1 26); do grep -q "D$i" "$f" || faltam+=("D$i"); done
  echo "DECISOES.md: termos de pendência: ${p:-nenhum}; decisões D01-D26 ausentes: ${faltam[*]:-nenhuma}"; [[ -z "$p" && ${#faltam[@]} -eq 0 ]]; }
c27() { local rc; tf plan -detailed-exitcode -input=false -lock-timeout=60s -no-color > "$TMP/plan.txt" 2>&1; rc=$?
  echo "terraform plan -detailed-exitcode: código $rc ($(grep -E 'No changes|Plan:|Error' "$TMP/plan.txt" | head -1))"; [[ $rc -eq 0 ]]; }
e1() { aws s3 cp "s3://$PIPE/relatorios/raw-para-trusted.json" "$TMP/rel-t.json" --only-show-errors || return 1
  local d r; d=$(py relatorio "$TMP/rel-t.json" duplicatas_conteudo_diferente); r=$(py relatorio "$TMP/rel-t.json" duplicatas_removidas)
  echo "duplicatas removidas: $r; de conteúdo diferente: $d (gabarito $(esp duplicatas_conteudo_diferente))"; [[ "$d" == "$(esp duplicatas_conteudo_diferente)" ]]; }
e2() { aws s3 cp "s3://$PIPE/relatorios/raw-para-trusted.json" "$TMP/rel-t.json" --only-show-errors || return 1
  local v q d nq
  v=$(py relatorio "$TMP/rel-t.json" trusted_validas_na_raw); q=$(py relatorio "$TMP/rel-t.json" quarentena_total); d=$(py relatorio "$TMP/rel-t.json" agendamentos_distintos)
  nq=$(aws s3 ls "s3://$TRU/quarentena/" | grep -c '\.parquet' || true)
  echo "trusted $v + quarentena $q = distintos $d (gabarito $(esp trusted) + $(esp quarentena) = $(esp distintos)); $nq arquivo(s) Parquet em s3://$TRU/quarentena/"
  [[ "$v" == "$(esp trusted)" && "$q" == "$(esp quarentena)" && "$d" == "$(esp distintos)" && $((v + q)) -eq $d && $nq -ge 1 ]]; }
e3() { local ok vis
  if recusa analista "SELECT paciente_id FROM $DB_TRU.agendamentos LIMIT 1"; then ok=recusado; else ok=ACEITO; fi
  vis=$(athena analista "SELECT * FROM $DB_TRU.agendamentos LIMIT 1" > /dev/null && echo "SELECT * responde, sem a coluna" || echo "SELECT * recusado")
  echo "analista: SELECT paciente_id $ok; $vis"; [[ $ok == recusado ]]; }
e4() { reconciliar no_show_comportamento_mensal; }
e6() { local id key s3 wgx
  athena engenharia "SELECT COUNT(DISTINCT paciente_id) FROM $DB_TRU.agendamentos" > /dev/null || { motivo; return 1; }
  id=$(cat "$TMP/q.id"); key="resultados/engenharia/$id.csv"
  s3=$( ( assumir gestor && aws s3 cp "s3://$RES/$key" - 2>&1 >/dev/null ) || true )
  [[ "$s3" == *403* || "$s3" == *AccessDenied* || "$s3" == *Forbidden* ]] && s3=recusado || s3=ACEITO
  wgx=$( ( assumir gestor && aws athena start-query-execution --work-group "$(wg_de engenharia)" --query-string "SELECT 1" --output text 2>&1 ) || true )
  [[ "$wgx" == *AccessDenied* || "$wgx" == *"not authorized"* ]] && wgx=recusado || wgx=ACEITO
  echo "o gestor baixar pelo S3 o resultado de uma consulta da engenharia ($key): $s3; o gestor usar o workgroup $(wg_de engenharia): $wgx"
  [[ $s3 == recusado && $wgx == recusado ]]; }
e5() { local n; n=$(aws logs describe-log-streams --log-group-name "$LOGS" --query 'length(logStreams)' --output text 2>&1 | awk '{for(i=1;i<=NF;i++) s+=$i} END {print s+0}')
  echo "streams no grupo $LOGS: $n"; [[ "$n" =~ ^[0-9]+$ && "$n" -gt 0 ]]; }

echo "== requisitos [R] e lições da AV1 [L]"
criterio 1 R "Backend S3 com lock DynamoDB, state remoto existe, workspace dev (eliminatório)" c01
if [[ ${#FALHOU[@]} -gt 0 ]]; then echo; echo "o critério 1 falhou: o resto não é verificado"; exit 1; fi
criterio 2  R "Os 5 buckets existem com public access block" c02
criterio 3  R "As três tags em todo recurso que aceita tag (lista explícita)" c03
criterio 4  R "Schema no IaC: 3 tabelas raw string; trusted e 2 refined Parquet com projeção ano/mes" c04
criterio 5  R "Nenhum Crawler; nenhum aws_glue_crawler nem aws_lakeformation_data_lake_settings no IaC" c05
criterio 6  R "Contagens da raw iguais ao gabarito (Athena, por sistema)" c06
criterio 7  R "Grão da trusted: count(*) = distintos = gabarito" c07
criterio 8  L "Domínio fechado na trusted" c08
criterio 9  L "Checagem de faixa na trusted: 0 violações em cada regra" c09
criterio 10 L "Relatório do job com a contagem de cada regra, inclusive zero, igual ao gabarito" c10
criterio 11 L "Contagem por ano e mês da trusted igual ao gabarito (a checagem que pegaria o erro da AV1)" c11
criterio 12 R "Trusted com as 12 partições ano/mes, Parquet Snappy, no máximo 2 arquivos por pasta" c12
criterio 13 R "Reconciliação da no_show_mensal com a trusted, mês a mês" c13
criterio 14 R "Nenhuma coluna por paciente na refined" c14
criterio 15 R "Meta de custo: a pergunta de negócio na refined lê no máximo meta_custo_bytes e dá o total esperado" c15
criterio 16 R "Teto do workgroup com enforce barra a consulta larga" c16
criterio 20 R "IAMAllowedPrincipals sem permissão nos nossos databases e tabelas" c20
criterio 21 R "Gestor: refined responde; trusted, raw e S3 direto recusados" c21
criterio 22 R "Analista: trusted e refined respondem; raw recusada" c22
criterio 23 R "Engenharia: raw, trusted e refined respondem" c23
if [[ "$MODO" == rapido ]]; then
  pulado 17 R "Idempotência: rodar os dois jobs de novo não muda linhas, somas nem arquivos"
  pulado 18 R "Backfill do mês do lote: só a partição dele muda, na quantidade do gabarito; repetir não muda nada"
  pulado 19 R "Zero divergências entre o estado do backfill e um MESES=todos completo"
else
  criterio 17 R "Idempotência: rodar os dois jobs de novo não muda linhas, somas nem arquivos" c17
  criterio 18 R "Backfill de $LOTE_MES: só a partição dele muda, na quantidade do gabarito; repetir não muda nada" c18
  LOTE=$(estado_lote)
  criterio 19 R "Zero divergências entre o estado do backfill e um MESES=todos completo" c19
fi
criterio 25 L "Nenhum plan, state nem backend.hcl versionado" c25
criterio 26 L "DECISOES.md sem pendências, com D01 a D26" c26
criterio 27 R "terraform plan -detailed-exitcode responde 0" c27
criterio 24 L "A saída desta execução está sendo gravada em evidencias/parte-2/" c24

echo; echo "== extras [E] (subtotal separado; não mudam o código de saída)"
criterio E1 E "Pré-exportação: duplicatas de conteúdo diferente iguais ao gabarito" e1
criterio E2 E "Quarentena com motivo: trusted + quarentena = distintos" e2
criterio E3 E "Analista: SELECT paciente_id recusado" e3
criterio E4 E "Reconciliação da no_show_comportamento_mensal com a trusted" e4
criterio E5 E "Streams dos jobs no grupo de logs próprio" e5
criterio E6 E "Um workgroup por perfil: o gestor não lê o resultado da engenharia nem usa o workgroup dela" e6

echo
echo "RESULTADO: $PASSA_R/$TOTAL_R critérios [R]/[L] em PASSA; extras $PASSA_E/$TOTAL_E"
[[ "$MODO" == rapido ]] && echo "AVISO: --rapido pulou os critérios 17, 18 e 19 (disparam jobs)"
echo "saída gravada em ${SAIDA#$RAIZ/}"
if [[ ${#FALHOU[@]} -eq 0 ]]; then echo "código de saída 0"; exit 0; else echo "FALHARAM: ${FALHOU[*]}"; echo "código de saída 1"; exit 1; fi
