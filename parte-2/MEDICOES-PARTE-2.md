# Medições da Parte 2 (AV2), EDA262 Grupo 05

Todo número aqui foi medido na conta da turma, em `us-east-1`, workspace `dev`, em 29/11/2026, ou vem do
gabarito `parte-2/dados/relatorio-geracao.json` (marcado **gabarito**). A coluna **Origem** diz de onde
saiu: o arquivo em `evidencias/parte-2/`, o run do Glue (`jr_…`) ou o `QueryExecutionId` do Athena. O
DECISOES.md, o README e os slides só usam números desta página.

Estado final medido: raw com o lote atrasado; trusted e refined depois do backfill de 2026-06 e de uma
recomputação total.

## 1. Infraestrutura

| Medida | Valor | Origem |
|---|---|---|
| Recursos que aceitam tag / não aceitam | 25 / 38 dos 63; com o bucket de state e a tabela de lock, 27 recursos na lista do critério 3 | D22 do `DECISOES.md`; `verifica-saida.txt`, critério 3 |
| Recursos criados pelo `terraform apply` (código final) | 63: 5 buckets, 5 public access blocks, 3 databases, 6 tabelas, 2 jobs, 3 scripts no S3, 5 papéis, 3 políticas de consumo (uma por perfil), 2 políticas inline, 4 anexos, 3 registros LF, 17 permissões LF, 3 workgroups (um por perfil), 1 grupo de logs, 1 `terraform_data`. Antes do extra 7 eram 59 | `ensaio-deploy.txt`; primeiro apply em `apply.txt` |
| `terraform plan` depois do apply | `No changes` (código 0) | `verifica-saida.txt`, critério 27 |
| Configuração do Lake Formation, antes → depois do bootstrap | `DataLakeAdmins` 0 → 1; nenhum outro campo mudou | `lf-settings-antes-20261129-231736.json`, `lf-settings-depois-20261129-231736.json` |
| `IAMAllowedPrincipals` nos 3 databases e 6 tabelas | 0 permissões (o apply revogou: "nada a revogar" nesta conta) | `apply.txt`; `verifica-saida.txt`, critério 20 |
| Teste manual da revogação (extra 2) | grant manual de `ALL` a `IAM_ALLOWED_PRINCIPALS` em `trusted.agendamentos` → a analista lê `paciente_id` (`cf245637…`); o plan comum acusa 2 permissões a recriar (código 2); `apply -replace` revoga ("revogado (ALL)") → a analista é recusada de novo (`b7b09b09…`); plan `No changes` (código 0) | `teste-iam-allowed.txt` |
| Crawlers nossos | 0 | `verifica-saida.txt`, critério 5 |
| Teto dos workgroups | 67.108.864 bytes, `enforce = true` nos 3 workgroups | `verifica-saida.txt`, critério 16 |
| Resultados do Athena por perfil (extra 7) | o gestor é recusado ao baixar pelo S3 o resultado de uma consulta da engenharia e ao usar o workgroup `eda262-g05-athena` | `verifica-saida.txt`, extra E6 |

## 2. Dados e gabarito

| Medida | Valor | Origem |
|---|---|---|
| Agendamentos gerados (seed 42) | 1.000.000 | **gabarito** |
| Linhas na raw | 1.101.161 = 1.000.000 + 774 reenvios + 100.387 pré-exportações | **gabarito**; job `jr_5b1fef9a…` |
| Linhas na raw sem o lote | 1.098.430 (a 440.612, b 382.416, c 275.402) | job `jr_f796c33b…`; Athena, critério 6 |
| Arquivos e bytes da raw | 1.276 arquivos, 146.145.286 bytes (sem o lote: 1.275, 145.777.146) | `carga-jobs.txt`, `backfill-jobs.txt` |
| Hash da raw | `sha256 c7a2f872…a3facc`, igual antes e depois da escolha 34 | D25 do `DECISOES.md` |
| Dias de chegada | 2025-10-02 a 2026-12-01 | **gabarito** |
| Teste local da regra (Python puro) | as 12 regras iguais ao gabarito; 12 de 12 meses iguais | `teste-regras-local.txt` |
| Erro da AV1 injetado no teste local | +60.605 antecedências negativas, +9.866 consultas fora do período; 12 de 12 meses com contagem diferente | `teste-regras-local.txt` |

## 3. Job raw → trusted

| Medida | Valor | Origem |
|---|---|---|
| Duplicatas removidas | 101.161 (gabarito 101.161) | `carga-jobs.txt` (`jr_f796c33b…`) |
| Duplicatas de conteúdo diferente | 99.291 (gabarito 99.291) | idem |
| Regressões de status pelo reenvio | 9 | **gabarito** (o job não as distingue) |
| Quarentena por motivo | `data_invalida` 1.642, `valor_invalido` 1.672, `status_desconhecido` 1.629 (as 4.943 plantadas), `idade_implausivel` 50; as outras 8 regras com 0; total 4.993 | idem; `verifica-saida.txt`, critério 10 |
| Agendamentos com pré-exportação válida que foram para a quarentena | 530 | **gabarito** |
| Linhas do sistema C na trusted que a regra antiga (dd/MM antes de MM/dd) leria com alguma data trocada | 179.612 de 248.336 | `carga-jobs.txt` (`sistema_c_regra_antiga`) |
| Delas, com a data da consulta trocada (mudaria o mês) | 90.086 | idem |
| Trusted sem o lote | 992.276 linhas = 992.276 distintos (gabarito 992.276) | `trusted-athena.txt` (`af40d08d…`) |
| Trusted com o lote e o backfill | 995.007 linhas = 995.007 distintos (gabarito 995.007) | `lake-formation.txt` (`3684bc3e…`); `backfill.txt` |
| Violações de faixa na trusted | antecedência negativa 0, marcação depois da consulta 0, consulta fora do período 0, valor fora da faixa 0, nulos 0 | `trusted-athena.txt` (`c795631b…`); `verifica-saida.txt`, critério 9 |
| Domínio na trusted | 5 status, 2 sexos, 4 canais, 5 especialidades, 10 unidades, 6 faixas etárias, 3 tipos | `trusted-athena.txt` (`3314b548…`) |
| Antecedência na trusted | de 0 a 60 dias | `trusted-athena.txt` (`c795631b…`) |
| Consultas com antecedência 0 | 79.706 | **gabarito** |
| Tempo do job (carga completa) | 192 s a 256 s, 2 workers G.1X | `carga-jobs.txt`, `idempotencia-jobs.txt`, `backfill-jobs.txt` |

Trusted por mês (com o lote), linhas: 2025-12 84.801; 2026-01 84.442; 02 76.195; 03 84.191; 04 82.014;
05 85.072; 06 81.767; 07 84.172; 08 84.796; 09 81.330; 10 84.454; 11 81.773. Iguais ao gabarito
(`backfill.txt`; `verifica-saida.txt`, critério 11).

## 4. Bytes por camada

| Camada | Arquivos | Bytes | Origem |
|---|---|---|---|
| raw (CSV) | 1.276 | 146.145.286 (146,1 MB) | `s3api list-objects-v2`, 29/11 |
| trusted (Parquet Snappy) | 12, um por partição | 19.786.028 (19,8 MB; 13,5% da raw) | idem |
| quarentena (Parquet) | 1 | 197.353 | idem |
| refined `no_show_mensal` | 12 | 97.951 | idem |
| refined `no_show_comportamento_mensal` | 12 | 40.235 (as duas tabelas da refined somam 138.186 bytes, 138 KB) | idem |

Linhas da refined: `no_show_mensal` 7.200 (= 10 unidades × 5 especialidades × 6 faixas × 2 sexos × 12
meses); `no_show_comportamento_mensal` 1.075 (de 1.152 combinações possíveis) (`backfill.txt`).

## 5. Idempotência

| Medida | Run 1 | Run 2 (mesma raw) | Origem |
|---|---|---|---|
| Linhas e distintos na trusted | 992.276 / 992.276 | 992.276 / 992.276 | `idempotencia.txt` |
| Checksum do conteúdo, por partição | 12 valores | os mesmos 12 | idem |
| Arquivos Parquet (trusted / refined) | 12 / 24 | 12 / 24 | idem |
| Bytes por partição da trusted | — | iguais nas 12 | idem |
| ETag por partição da trusted | — | diferente nas 12 (a partição é regravada; a ordem das linhas no arquivo muda) | idem |
| Refined (linhas, somas, checksum) | 7.200 e 1.075 linhas, 109.594 no-shows | iguais | idem |

## 6. Backfill de 2026-06

| Medida | Valor | Origem |
|---|---|---|
| Lote atrasado | 1 arquivo, 2.731 linhas, `sistema=b/dt=2026-07-15` | `backfill-jobs.txt` |
| `ano=2026/mes=06` antes → depois | 79.036 → 81.767 (+2.731; gabarito 79.036 → 81.767) | `backfill.txt` |
| Partições regravadas pelo backfill | 1 (2026-06); as outras 11 com o mesmo ETag | idem |
| Backfill repetido | 2026-06 com as mesmas linhas e o mesmo checksum; as outras 11 com o mesmo ETag | idem |
| Refined depois do backfill × recomputação total | iguais nas duas tabelas (linhas, somas e checksum): 0 divergências | idem |

## 7. Custo e camadas

| Medida | Valor | Origem |
|---|---|---|
| Meta da pergunta de negócio | 524.288 bytes (declarada em 28/11/2026 16:25, antes de medir) | D08 do `DECISOES.md`; `parte-2/variables.tf` |
| Bytes lidos pela pergunta na refined (gestor) | 60.262 bytes = 11,49% da meta; folga de 464.026 bytes | `pergunta-negocio.txt` (`9231ed5a…`) |
| Custo a US$ 5/TB | US$ 0,000000274 pelos bytes; US$ 0,0000477 (cerca de US$ 0,00005) faturado, com o mínimo de 10 MB por consulta | idem |
| A mesma pergunta na trusted | 3.554.006 bytes, mesmo resultado nos 12 meses | `comparacoes.txt` (`1f5df514…`) |
| A mesma pergunta na raw | cortada pelo teto: "Bytes scanned limit was exceeded" com 67.108.864 bytes lidos | `comparacoes.txt` (`4e79bed1…`) |
| Um mês na trusted, filtro por partição × por `data_consulta` | 293.057 × 293.777 bytes; o mesmo resultado (84.172 linhas, 12.166 no-shows, R$ 3.488.680,89) | `comparacoes.txt` (`3d6374ae…`, `fa9753f9…`) |
| Glue, runs até a medição (antes do `verifica.sh`) | 11 runs (10 SUCCEEDED), 2.962 DPU-segundos = 0,82 DPU-hora, cerca de US$ 0,36 a US$ 0,44 por DPU-hora | `aws glue get-job-runs`, 29/11 |

## 8. Pergunta de negócio e secundárias

| Medida | Valor | Origem |
|---|---|---|
| Consultas com resultado (REALIZADO + NO_SHOW) | 826.791 | `pergunta-negocio.txt` |
| No-shows | 109.873 | idem |
| Taxa de no-show | 13,29% | idem |
| Impacto financeiro (12 meses) | R$ 31.459.799,07 (R$ 31,46 milhões) | idem |
| Taxa por mês | 2025-12 16,34%; 2026-01 12,26%; 02 12,45%; 03 12,51%; 04 12,36%; 05 12,56%; 06 12,61%; 07 16,70%; 08 12,66%; 09 12,71%; 10 12,91%; 11 12,93% | `pergunta-negocio.txt` |
| Picos | julho de 2026, 16,70% (R$ 3.488.680,89); dezembro de 2025, 16,34% (R$ 3.413.332,37) | `secundarias.txt` (`a9fec415…`) |
| Mês mais baixo | janeiro de 2026, 12,26% | `pergunta-negocio.txt` |
| Taxa por faltas anteriores do paciente | 0: 12,83%; 1: 14,75%; 2: 17,35%; 3+: 19,83% | `secundarias.txt` (`ffda3c45…`, 10.711 bytes) |
| Taxa por canal | APP 14,48%; PRESENCIAL 12,82%; SITE 12,86%; TELEFONE 12,97% | `secundarias.txt` (`5ab7a042…`, 11.054 bytes) |
| Taxa por antecedência | 0: 13,05%; 1-3: 12,91%; 4-7: 13,01%; 8-14: 13,04%; 15-30: 12,99%; 31+: 15,04% | `secundarias.txt` (`2b7d118f…`, 11.111 bytes) |
| Concentração das faltas (engenharia, na trusted) | 85.654 pacientes com falta; 35,86% deles somam 50% das faltas e 74,35% somam 80%; os 10% mais faltosos têm 19,68% das faltas | `secundarias.txt` (`f98c1f1d…`, 6.119.060 bytes) |
| Maior taxa por perfil | 22-30 masculino, 18,60% | `secundarias.txt` (`7cae17f6…`, 66.206 bytes) |
| Taxa por especialidade | Neurologia 13,30% (maior impacto, R$ 8.168.295,00); Cardiologia 13,33%; Ortopedia 13,20%; Dermatologia 13,33%; Pediatria 13,29% | `secundarias.txt` (`c8b49ac5…`, 64.494 bytes) |
| Maior impacto por unidade e especialidade | U002 Neurologia, R$ 842.717,70 (13,56%) | `secundarias.txt` (`1091ee1d…`) |

## 9. Permissões (assume-role)

| Perfil | Responde | Recusado | Origem |
|---|---|---|---|
| gestor | refined: 826.791 consultas, 109.873 no-shows, R$ 31.459.799,07 | trusted e raw ("Insufficient Lake Formation permission(s): Required Describe"); `aws s3 ls` na refined e na trusted (AccessDenied) | `lake-formation.txt` |
| analista | trusted: 995.007 linhas; refined: 109.873 no-shows; `SELECT *` sem a coluna `paciente_id` | raw; `SELECT paciente_id` ("COLUMN_NOT_FOUND … not authorized"); `aws s3 ls` na trusted | idem |
| engenharia | raw.sistema_c 275.402 linhas; trusted 245.386 pacientes distintos; refined 7.200 linhas | `aws s3 ls` na raw (o acesso é só pelo Lake Formation) | idem |

## 10. Parte 1 (AV1) e etapa 1, para comparação

| Medida | Valor | Origem |
|---|---|---|
| AV1: agendamentos na trusted | 10.000 linhas | README da Parte 1 (commit `adc7eca`), medido na AV1 |
| AV1: taxa e impacto publicados | 14,51% (1.214 no-shows em 8.367 consultas), R$ 351.607,97 | idem |
| AV1: bytes da consulta principal | 729,61 KB | idem (captura `evidencias/CondultaPrincipalStats.png`) |
| AV1: recursos destruídos | 8 | idem (captura `evidencias/terraformDestroy.png`) |
| AV1: teto do workgroup | 117.455.962 bytes | `parte-1/variables.tf` (default de `teto_bytes`) |
| Erro de datas da AV1, medido nos CSVs do main | 1.122 das 2.460 linhas do sistema C com alguma data trocada (449 na data da consulta, 444 na de marcação, 442 na de nascimento); 408 antecedências negativas; 255 consultas em 31/12 | leitura local dos CSVs de `dados/` do main, 28/11/2026 (D03 do `DECISOES.md`) |
| Etapa 1: taxa por dia da semana e por turno na primeira geração | 13,10% a 13,38% por dia; 13,23% manhã e 13,33% tarde | primeira geração da etapa 1, 28/11/2026 (o motivo do corte, D16 do `DECISOES.md`) |
| Etapa 1: geração e conferência | 20,3 s e 38,6 MB de pico na geração; 12,7 s e 52 MB na conferência | idem |

## 11. Ensaio de conta limpa (fase 4), com o código final

O primeiro ensaio rodou com 59 recursos, antes do extra 7, e passou inteiro (27/27 e 5/5); as evidências
dele estão no commit `933a075`. Como o extra 7 mudou o código, o ensaio foi refeito com o código final:

| Medida | Valor | Origem |
|---|---|---|
| `terraform plan -destroy` | 0 to add, 0 to change, 63 to destroy; todos com o prefixo | sessão de 29/11, antes do destroy |
| `terraform destroy` | 63 destroyed | `destroy.txt` |
| `verifica.sh --pos-destroy` | 7 de 7 requisitos em PASSA e 1 de 1 extra; pela Tagging API, só o backend (2 recursos) com as tags do projeto | `verifica-pos-destroy.txt` |
| Deploy do zero pelo README | `terraform init` com `.terraform/` apagado; plan 63 to add; apply 63 added; plan seguinte `No changes` (código 0) | `ensaio-deploy.txt` |
| `bootstrap-lakeformation.sh` de novo | "já é administrador do Lake Formation: nada a fazer" | `ensaio-deploy.txt` |
| Carga, jobs, lote e backfill pelo README | todos os runs SUCCEEDED; trusted 992.276 → 995.007; 81.767 linhas gravadas no backfill | `ensaio-carga.txt` |
