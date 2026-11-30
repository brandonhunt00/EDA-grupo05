# Plano de implementação - Parte 2 (AV2), EDA262 Grupo 05

Escrito em 28/11/2026 (sábado) no worktree `~/EDA-grupo05-parte-2`, branch `parte-2`, em `adc7eca`, alinhada com `origin/main` (0 commits à frente, 0 atrás) e sem alterações. Entrega na quarta-feira, 02/12/2026. Não existe `CLAUDE.md` no repositório: a leitura de contexto foi o `README.md` e o `DECISOES.md` da raiz. Nenhum comando tocou a AWS para escrever este plano; os números sobre a conta vêm das medições do LAB06 em 28/11.

**Revisão 2 (28/11):** incorpora as respostas às 17 perguntas da revisão 1. A regra geral é seguir o LAB06, exceto onde a resposta disse o contrário. A seção 0 resume as escolhas; as seções seguintes já estão reescritas com elas.

**Revisão 3 (28/11):** incorpora as respostas 18 a 21 (escolhas 18 a 21 na seção 0).

**Revisão 4 (28/11), plano fechado:** incorpora a resposta 22 (escolha 22 na seção 0).

**Revisão 5 (28/11), etapa 1 feita:** registra o que a etapa de dados implementou e mediu (seção 6), as respostas da etapa 1 (escolhas 23 a 27 na seção 0), a revisão de nomes (seção 14) e a lista de recursos sem tag (seção 15). 

**Revisão 6 (28/11):** escolhas 28 a 30: tabelas com nome curto, corte da secundária 3 (dia da semana e turno) e grupo de logs próprio dos jobs. Sem perguntas em aberto. A etapa 2 começa no próximo prompt.

**Revisão 7 (28/11/2026 16:25 -03):** feedback da AV1. Acrescenta as lições da AV1 (seção 16), a regra de prioridade e a ordem de corte dos extras (seção 17), e as escolhas 31 a 33 (nome do repositório, meta e teto declarados, checagem de faixa). Os critérios do `verifica.sh` (seção 7) passam a ser marcados como requisito, lição ou extra. A limpeza pedida pelo professor está feita: commit `6ab0ce0` no main, sem `parte-1/tfplan`, e repositório renomeado para `eda262-projeto-g05`.

**Revisão 8 (29/11/2026):** escolhas 34 a 36. O achado `idade_implausivel` entra no gabarito sem regenerar a raw (trusted esperada 995.007); um workgroup só, com a limitação dos resultados compartilhados declarada e o workgroup por perfil como último extra; as três divergências da etapa 2 aprovadas. O primeiro passo da etapa 2 mostrou que o provider não expressa `create_table_default_permission` vazio (escolha 18, seção 2).

**Revisão 8, execução (29/11/2026):** etapas 2 a 4 executadas. Decisões tomadas na execução, sem mudar requisito:
- **Lugar dos scripts:** `rodar-job.sh`, `consultas/` e `MEDICOES-PARTE-2.md` ficam em `parte-2/`, como o `como.sh` e os testes (escolha 36 c).
- **Credenciais do Terraform:** com `aws login`, o Terraform não lê a sessão. Os scripts usam um `tf()` que exporta a credencial com `aws configure export-credentials` só para cada chamada.
- **Glue `--JOB_RUN_ID`:** o `getResolvedOptions` já reserva `--JOB_RUN_ID`; os jobs passam a lê-lo do mesmo dicionário. O primeiro run falhou por isso.
- **Log contínuo (escolha 30):** o Glue chama `logs:CreateLogGroup` mesmo com o grupo existente e desliga o log contínuo se for negado. A role ganhou `CreateLogGroup` só no grupo `eda262-g05-glue-jobs`. Os grupos `/aws-glue/jobs/output` e `/error` continuam sendo escritos pelo serviço: limitação declarada.
- **Critério 7:** sem o lote, a trusted tem 992.276 linhas, e não 995.007.
- **Prova de idempotência:** é pelo checksum de todas as colunas. O ETag muda a cada regravação da partição, porque a ordem das linhas no arquivo muda. O ETag só prova onde a partição não é regravada (backfill).
- **Critério 3:** lista explícita de 23 recursos (os 21 taggeáveis do Terraform mais o bucket de state e a tabela de lock).
- **`--pos-destroy`:** ganhou o critério P8, por tag (Tagging API), além dos critérios por nome.
- **Ensaio:** o `gerar_raw.py` não roda de novo, porque a raw em disco é a da etapa 1, com o mesmo `sha256`. O ensaio apaga `parte-2/.terraform/` para simular um clone novo.
- **Apresentação:** mantém a estrutura da AV1 (eyebrow, título, cards, KPIs, rodapé com página, controles), mas troca a paleta verde por cinza com acento laranja, sem sombra, em Arial, pela diretriz da CESAR. Onde as duas conflitam, vale a diretriz.
- **Teste manual da revogação (extra 2), feito em 29/11:** o plan comum **não** respondeu "No changes", ao contrário do previsto na seção 2. Com o grant manual, o provider lê de outro jeito a permissão `table_with_columns` da analista e o SELECT da engenharia na mesma tabela, e propõe recriá-los (código 2). Recriá-los não revoga o grant; o `-replace` revoga. Ficou registrado na D20.
- **Extra 7, workgroup por perfil, feito em 29/11 depois de 27/27 em PASSA:**
  - três workgroups e três políticas de consumo, cada uma restrita ao próprio workgroup e prefixo;
  - um bloco `moved` manteve o `eda262-g05-athena` sem recriar;
  - o stack passou de 59 para 63 recursos;
  - o `verifica.sh` ganhou o extra E6, e o critério 3 passou a 27 recursos.

  Como o código mudou depois do primeiro ensaio, o ensaio de conta limpa foi refeito inteiro com o código final. As evidências do primeiro ficaram no commit `933a075`.
- **D11:** a medida "linhas da `no_show_comportamento_mensal` que mudaram de faixa nos meses seguintes ao backfill" não foi tirada. Ficou só a prova de 0 divergências contra a recomputação total.

Fontes lidas por inteiro:
- `parte-1/` (raiz, `modules/lake`, `bootstrap`), `dados/gerar_agendamentos.py`, `dados/normalizar_agendamentos.py`, `consultas/*.sql`, `verificacao/verifica.sh`, `README.md`, `DECISOES.md`;
- `LAB03/terraform/`;
- `LAB04/` e `LAB05/` (Terraform, scripts, `rodar-job.sh`, `carregar-raw.sh`, `verifica.sh`, `DECISOES.md`);
- `LAB06/` inteiro.

Como referência de ideia, sem copiar: `~/Lab01-EDA/verificacao/verifica.sh`, `dados/gerador.py`, `DECISOES.md` e `sql/`.

---

## 0. Escolhas fechadas (respostas da revisão 1)

| # | Tema | Escolha | Diferença para o LAB06 |
|---|---|---|---|
| 1 | Configuração do LF na conta | fora do Terraform: `parte-2/bootstrap-lakeformation.sh` lê os settings, acrescenta quem roda como admin se ainda não for, preserva todo o resto e nunca remove ninguém. Roda uma vez antes do apply. No `--pos-destroy`, a permanência desse admin é uma exceção declarada | sim: o LAB06 usa `aws_lakeformation_data_lake_settings` como recurso |
| 2 | Buckets das camadas | `eda262-g05-lake-raw`, `-lake-trusted` e `-lake-refined` | sim: o LAB06 usa 1 bucket com prefixos |
| 3 | Buckets de apoio | `eda262-g05-athena-results` (resultados do Athena) e `eda262-g05-pipeline` (`scripts/` e `relatorios/`), nenhum dos dois registrado no LF | sim: no LAB06 ficam como prefixos do lake |
| 4 | Databases | `eda262_g05_clinica_raw`, `eda262_g05_clinica_trusted` e `eda262_g05_clinica_refined` | igual (um por camada) |
| 5 | Analista | SELECT na trusted com `paciente_id` excluído (`table_with_columns`) e SELECT na refined. A concentração por paciente é medida uma vez como engenharia e vira número no DECISOES. Se a permissão de coluna custar mais de 1 hora, a analista vê a tabela inteira e isso vira limitação declarada | igual em forma (lá eram as colunas de id da corrida) |
| 6 | Gestor | SELECT só nas duas tabelas nomeadas da refined; uma tabela nova exige grant novo | igual à nossa escolha no LAB06 (`tabela`) |
| 7 | Engenharia | papel IAM novo `eda262-g05-engenharia`, assumível como os outros dois, com SELECT nas três camadas | sim: no LAB06 a engenharia era quem rodava o Terraform |
| 8 | Jobs | dois: raw → trusted e trusted → refined; o `rodar-job.sh` encadeia os dois | igual |
| 9 | `no_shows_anteriores` | sai da trusted. É calculado no job da refined, sobre o histórico inteiro da trusted. O backfill de um mês na trusted reescreve só aquela partição, e o job da refined recalcula as dele | - |
| 10 | Dedup | vence a última chegada. Aceita-se perder: um reenvio tardio de arquivo velho regride o status. Mede-se quantas duplicatas tinham conteúdo diferente | sim: o LAB05 ficava com a primeira |
| 11 | Período | de 01/12/2025 a 30/11/2026; a projeção cobre 2025 e 2026 | - |
| 12 | Turno | ~~manhã até 11h59 e tarde a partir de 12h~~ **cortado pela escolha 29**: a refined e o gabarito não têm turno | - |
| 13 | Backend | bucket `eda262-g05-tfstate` e lock `eda262-g05-tflock`, com os nomes vindo do `backend.hcl` e não do código. O bootstrap do backend cria só se não existir. O README avisa que, em outra conta, se o nome global estiver ocupado, usa-se um sufixo | - |
| 14 | Workgroup e convivência | o workgroup continua `eda262-g05-athena`. A Parte 1 e a Parte 2 não convivem na mesma conta: destrói-se uma antes de subir a outra (o README diz isso) | - |
| 15 | `parte-1/tfplan` | removido por um commit seu; os comandos estão na seção 13 | - |
| 16 | Janela de atraso | nenhuma. Carga total mais backfill: a carga roda sem o lote atrasado; depois o lote chega e o backfill roda só naquele mês. A partição desse mês sobe exatamente o número do gabarito, sem nenhuma outra mudar, e rodar o mesmo backfill de novo não muda nada | sim: o LAB05 tinha janela |
| 17 | Quem roda | você. O script da escolha 1 torna administrador quem estiver rodando, seja você ou o avaliador | - |
| G | Gerador | corrigir os quatro problemas: escrita em fluxo, período, antecedência zero e histórico em ordem cronológica | - |
| 18 | `IAMAllowedPrincipals` | revogado dentro do próprio apply, para não existir um passo que o avaliador possa esquecer. Onde o provider tiver atributo nativo, usa-se o nativo (`create_table_default_permission` vazio nos três databases); o resto vai num `terraform_data` com `local-exec` idempotente, que não falha quando o grant não existe. O critério 17 confere. Teste manual obrigatório, porque esta conta não exercita esse caminho (seção 2) | sim: o LAB06 resolvia pelo recurso de settings |
| 19 | Pré-exportação | 10% dos agendamentos chegam antes com `AGENDADO`/`CONFIRMADO`; o status final chega sempre num dia posterior. O gabarito fecha: linhas na raw = agendamentos distintos + reenvios + pré-exportações, com o número de duplicatas de conteúdo diferente | - |
| 20 | Lote atrasado | definido pelo mês da consulta: sistema B, uma unidade só, consultas de junho de 2026, entregues num único arquivo com `dt=2026-07-15`. O backfill de 2026-06 conserta exatamente uma partição da trusted, e a contagem dela sobe o número exato do gabarito | - |
| 21 | Aviso aos grupos 04 e 09 | você avisa o monitor e a turma; fora do escopo deste plano | - |
| 22 | Gatilho da revogação | opção (a): o `triggers_replace` do `terraform_data` são só os ids dos 3 databases e das 6 tabelas. O teste manual reaplica com `terraform apply -replace`, e o plan normal fica sempre limpo. Aceita-se perder: um grant de `IAMAllowedPrincipals` recolocado à mão depois do apply não é revertido por um apply comum; quem pega é o critério 17 (D20) | - |
| 23 | Formato de data do sistema C | um só: `MM/dd/yyyy`, em todas as datas do C, inclusive a de nascimento. Mantém a história do erro do `parse_date` e a medida da D03 | - |
| 24 | Linhas inválidas e quarentena | cerca de 0,5% dos agendamentos têm, na versão final, um de **três** motivos: `data_invalida`, `valor_invalido` e `status_desconhecido`. A validação vem depois da dedup: se a última chegada é inválida, o agendamento vai para a quarentena **sem voltar para a pré-exportação**. As taxas do gabarito excluem os inválidos, e não há inválida no recorte do lote (nem no arquivo reenviado) | - |
| 25 | Onde fica a quarentena | arquivos Parquet com o motivo em `s3://eda262-g05-lake-trusted/quarentena/`, gravados pelo job raw → trusted, com a contagem por motivo no relatório do job. **Sem tabela no catálogo:** continuam 6 tabelas, sem grant nem critério novo. Limitação declarada: a quarentena não é consultável pelo Athena | - |
| 26 | Local e nome dos arquivos de dados | tudo em `parte-2/dados/`, num script só: `gerar_raw.py` (o nome evita confusão com `dados/gerar_agendamentos.py` da Parte 1). O `dados/` da Parte 1 fica intocado | - |
| 27 | Nomes AWS | todo recurso criado pela `parte-2` começa com `eda262-g05-`, sem exceção, e os databases usam `eda262_g05_`. Não há sufixo de grupo, que era convenção dos labs. Nomes fixados na seção 14 | sim: os labs usavam `eda-aNN-<sufixo>` |
| 28 | Nomes das tabelas Glue | curtos, dentro dos databases prefixados: `eda262_g05_clinica_raw.sistema_a`, `.sistema_b`, `.sistema_c`; `eda262_g05_clinica_trusted.agendamentos`; `eda262_g05_clinica_refined.no_show_mensal` e `.no_show_comportamento_mensal`. O database já carrega o prefixo | - |
| 29 | Pergunta secundária 3 (dia da semana e turno) | **cortada.** O gerador não tem esse efeito, e não se planta um efeito só para ter slide. A `no_show_comportamento_mensal` fica com canal, faixa de antecedência e faixa de reincidência por mês; o gabarito não traz mais dia da semana nem turno | - |
| 31 | Nome do repositório | `eda262-projeto-g05` (padrão pedido na AV1), renomeado em 28/11 com `gh repo rename`; o remote é `https://github.com/brandonhunt00/eda262-projeto-g05.git`; README e referências novas usam esse nome | - |
| 32 | Meta de custo e teto, **declarados em 28/11/2026 às 16:25 (-03), antes de qualquer medição, e que não mudam depois** | `meta_custo_bytes = 524288`. Origem: a `no_show_mensal` tem no máximo 7.200 linhas (10 unidades × 5 especialidades × 6 faixas etárias × 2 sexos × 12 meses); a cerca de 40 bytes por linha são perto de 300 KB sem compressão, e 512 KiB dá folga. `teto_workgroup_bytes = 67108864`. Origem: fica abaixo da raw inteira (146.145.286 bytes) e acima do tamanho estimado da trusted em Parquet. Os dois são variáveis obrigatórias, sem default, com validação; os valores ficam no `terraform.tfvars` local | sim: no LAB04 a meta valia para a madrugada |
| 33 | Checagem de faixa (lição da AV1) | no job raw → trusted, depois da dedup, toda linha passa por regras de domínio e de faixa; a que violar vai para a quarentena com o motivo, e o relatório traz a contagem de **cada** regra, mesmo quando é zero. Regras: `data_invalida`, `valor_invalido`, `status_desconhecido`, `sexo_desconhecido`, `canal_desconhecido`, `especialidade_desconhecida`, `unidade_desconhecida`, `antecedencia_negativa`, `marcacao_posterior_a_consulta`, `consulta_fora_do_periodo`, `valor_fora_da_faixa` (faixa de cada especialidade) e `idade_implausivel`. O gerador planta só as três primeiras; as demais devem dar zero, e zero é o número que prova a checagem, **exceto `idade_implausivel`, que deu 50 sem ter sido plantada (escolha 34)**. Amplia a escolha 24 | - |
| 34 | Achado `idade_implausivel` (D25) | o teste local da checagem de faixa achou 57 linhas da raw (50 agendamentos depois da dedup) com consulta antes do nascimento: pacientes de 1 ano, porque o gerador sorteia o nascimento a partir de 31/12/2026 e não do início do período. Exemplo: `A0000256`, nascido em 14/12/2025, consulta em 01/12/2025. **A raw não é regenerada** (o `sha256` continua `c7a2f872...a3facc`, conferido rodando o gerador numa pasta temporária); o gerador passou a contar essas linhas no gabarito como `idade_implausivel`, sem nenhum sorteio novo. Gabarito novo: quarentena 4.993 (1.642 + 1.672 + 1.629 + 50), trusted 995.007. Só o mês 2025-12 muda (84.851 → 84.801 linhas). Entra no DECISOES e na apresentação como achado real da checagem | - |
| 35 | Resultados do Athena (D26) | um workgroup só, `eda262-g05-athena`, com um prefixo de resultados para os três perfis. Limitação declarada: um perfil consegue ler pelo S3 o resultado de outro (o gestor leria um resultado da engenharia com `paciente_id`). O LAB06 tem o mesmo desenho. Correção, como último extra (seção 17): um workgroup e um prefixo de resultados por perfil | igual ao LAB06 |
| 36 | Divergências da etapa 2, aprovadas | (a) a role dos jobs não recebe grant do Lake Formation: lê e escreve por caminho no S3, como no LAB06; (b) a projeção `ano`/`mes` usa `enum` (`2025,2026` e `01..12`) em vez de `integer`; (c) `como.sh` e os testes ficam em `parte-2/` | (a) igual |
| 30 | Logs dos jobs | grupo de logs próprio, `eda262-g05-glue-jobs`, criado e destruído pelo Terraform, se for só configuração do job. Se custar mais de meia hora, os grupos padrão do Glue (`/aws-glue/jobs/*`) entram como exceção declarada no `--pos-destroy`, com a justificativa de que são criados pelo serviço e compartilhados pela conta | - |

---

## 1. Estado de partida, medido

| Item | Situação no main | Onde |
|---|---|---|
| Terraform | módulo `lake` com 1 bucket trusted, 1 bucket de resultados, database `eda262_g05_clinica`, tabela `agendamentos` em CSV (LazySimpleSerDe, 19 colunas), workgroup `eda262-g05-athena` com teto 117.455.962 bytes | `parte-1/modules/lake/main.tf` |
| Backend | `backend "s3" {}` vazio em `versions.tf`; **não há `backend.hcl.example`** em `parte-1/`, embora o README liste um | `parte-1/versions.tf` |
| Bootstrap do backend | Terraform que cria `eda262-g05-tfstate-<account_id>` e `eda262-g05-tflock`. O README diz `eda262-g05-tfstate`; a escolha 13 fica com o nome do README | `parte-1/bootstrap/main.tf`, `README.md` |
| Workspace | `dev`, só no README | `README.md` |
| Tags | `default_tags` com `turma=eda262`, `grupo=g05`, `projeto=engenharia-de-dados` | `parte-1/providers.tf` |
| Raw / refined na AWS | não existem | - |
| Normalização | local, em Python puro; só o CSV trusted de 10.000 linhas sobe | `dados/normalizar_agendamentos.py` |
| verifica.sh | 4 checagens de existência e 3 no `--pos-destroy`; não mede grão, custo, tags, backend nem dados; sai sempre com código 0 | `verificacao/verifica.sh` |
| DECISOES.md | esqueleto de 45 linhas, sem nenhum número medido | `DECISOES.md` |
| Arquivo sensível versionado | `parte-1/tfplan` (zip de 15 KB): um plano salvo embute o state e o account_id, num repositório público. O `.gitignore` tem `*.tfplan`, que **não** casa com um arquivo chamado só `tfplan` | `parte-1/tfplan`, `.gitignore` |

Medido localmente sobre os CSVs do main (somente leitura):
- o sistema C tem 2.460 linhas, e **1.122 delas têm ao menos uma data lida com dia e mês trocados** pelo `parse_date` (449 em `visit_date`, 444 em `booked_on`, 442 em `dob`);
- na trusted, 408 linhas têm `dias_antecedencia` negativo e 255 consultas caem em 31/12;
- só 3 linhas têm antecedência 0;
- as horas de consulta vão de 07h a 18h.

---

## 2. O padrão de Lake Formation do LAB06 e o que a Parte 2 muda nele

Fonte: `LAB06/terraform/main.tf`, `LAB06/verificacao/verifica.sh`, `LAB06/como.sh`, `LAB06/enunciado.html`.

**O que o LAB06 faz:**
- **Configuração no nível da conta:**
  - `aws_lakeformation_data_lake_settings` define `admins = [quem roda o Terraform]` e omite os blocos `create_*_default_permissions`. Com isso, a lista de admins da conta é **substituída**, e databases e tabelas novos deixam de dar acesso automático a `IAMAllowedPrincipals`.
  - Os databases têm `depends_on` nesse recurso.
  - No destroy, a configuração fica vazia.
- **Localizações:** três `aws_lakeformation_resource` sobre os prefixos do único bucket, com o papel `<nome>-lf`, assumido por `lakeformation.amazonaws.com`, com Get/Put/Delete nas camadas e ListBucket.
- **Perfis:**
  - dois papéis IAM assumíveis pelo `root` da conta, com uma política de consumo: Athena só no workgroup, `glue:Get*`, `lakeformation:GetDataAccess` e S3 só no prefixo de resultados;
  - nenhum S3 nas camadas.
- **Job:** o papel do Glue lê e escreve direto no S3 e não passa pelo LF.
- **Grants:** `aws_lakeformation_permissions` por recurso nomeado, sem LF-Tags:
  - `DESCRIBE` no database;
  - `SELECT`+`DESCRIBE` na tabela nomeada ou em `wildcard`;
  - `table_with_columns` com `excluded_column_names`.
- **Prova:** assume-role por perfil (`como.sh`, `verifica.sh`):
  - o que deve passar devolve o número certo;
  - o que deve ser recusado termina em `RECUSADO`;
  - o S3 direto é testado com `aws s3 ls`.
- **Correção herdada do LAB06:** `s3:GetBucketLocation` numa instrução própria da política de consumo, sem a condição `s3:prefix`. Sem isso, toda consulta dos perfis falha com "Unable to verify/create output bucket".
- **Conta compartilhada, medida em 28/11:** `DataLakeAdmins = []` e `CreateDatabaseDefaultPermissions = []` antes e depois do LAB06. Há localizações registradas por `eda262-g04-lake-*`, `eda262-g09-lake-*` e `eda-a29-lake-grupo04/*`.

**O que a Parte 2 muda (escolhas 1 a 7):**
- **Settings fora do Terraform.** `parte-2/bootstrap-lakeformation.sh`:
  1. `aws lakeformation get-data-lake-settings` grava a configuração inteira num arquivo de antes, em `evidencias/parte-2/`.
  2. `aws sts get-caller-identity` dá o ARN de quem roda. Se for uma sessão de papel assumido, usa o ARN do papel, como o `issuer_arn` do LAB06.
  3. Se o ARN já está em `DataLakeAdmins`, o script não faz nada e diz isso.
  4. Senão, monta o mesmo JSON com o ARN **acrescentado** a `DataLakeAdmins`. Os campos `ReadOnlyAdmins`, `CreateDatabaseDefaultPermissions`, `CreateTableDefaultPermissions`, `Parameters`, `TrustedResourceOwners`, `AllowExternalDataFiltering` e `ExternalDataFilteringAllowList` são copiados como vieram. Então roda `put-data-lake-settings`.
  5. Relê e confere que todo admin de antes continua na lista e que só o ARN novo entrou. Grava o depois.
  - O `PutDataLakeSettings` substitui o objeto inteiro, então o script só pode escrever o que acabou de ler. Ver o risco 2.
- **Sem o `depends_on` nos settings**, os databases e tabelas da Parte 2 herdam o que a conta tiver como padrão. Nesta conta o padrão está vazio hoje; numa conta limpa, o padrão dá `ALL` a `IAMAllowedPrincipals` em database e tabela novos.

### Revogação do `IAMAllowedPrincipals` dentro do apply (escolha 18)

Em conta limpa, `IAMAllowedPrincipals` pode chegar aos nossos recursos por dois caminhos:
- no **database**, pelo `CreateDatabaseDefaultPermissions` da conta;
- nas **tabelas**, pelo `CreateTableDefaultPermissions` do database onde elas são criadas.

O desenho tem duas partes:

1. **Atributo nativo, nos três `aws_glue_catalog_database`:** `create_table_default_permission` vazio, para que as tabelas novas não herdem o grant.
   - **Primeiro passo da implementação, antes de qualquer outra coisa:** confirmar no provider `~> 5.0` como esse "vazio" se expressa. O bloco aceita `permissions` e `principal`, e omitir o bloco pode significar "usar o padrão da conta" em vez de "nenhum".
   - Se não houver como mandar a lista vazia pelo provider, as tabelas também passam para a parte 2, e isso vai registrado na D20.
   - **Resultado (etapa 2, provider 5.100.0):** não há. O bloco é `Optional+Computed` e só vai para a API com pelo menos um item; omitido, vale o padrão da conta; `{}` vira um item sem principal. Por isso os 3 databases e as 6 tabelas são revogados no `terraform_data`. Limitação: numa conta limpa, uma tabela criada depois, fora do Terraform, herda o padrão do database.
   - Não existe atributo nativo para o grant que o próprio database recebe.
2. **`terraform_data.revoga_iam_allowed`** no módulo `governanca`:
   - **o que faz:** um `local-exec` que, para cada um dos 3 databases e das 6 tabelas, roda `aws lakeformation revoke-permissions` com `Principal = IAM_ALLOWED_PRINCIPALS` e `Permissions = ALL`;
   - **idempotência:** a resposta "não existe grant" é tratada como sucesso, e qualquer outro erro derruba o apply;
   - **ordem:** `depends_on` nas tabelas e nos databases; as permissões dos perfis dependem dele;
   - **`triggers_replace`:** os ids dos 3 databases e das 6 tabelas, para que um recurso recriado seja revogado de novo.

**Gatilho (escolha 22, opção a).** O `triggers_replace` são só os ids dos 3 databases e das 6 tabelas. Um `terraform_data` só roda de novo quando o gatilho muda, então:
- o plan normal fica sempre limpo, e o critério 23 passa;
- o teste manual reaplica com `terraform apply -replace=module.governanca.terraform_data.revoga_iam_allowed`;
- **o que se aceita perder:** um grant de `IAMAllowedPrincipals` recolocado à mão depois do apply não é revertido por um apply comum. Quem pega é o critério 17 do `verifica.sh`, e a correção é o mesmo `-replace`.

Ficaram descartados:
- o gatilho sobre o estado lido do Lake Formation, que exigiria um segundo apply depois de cada correção;
- um gatilho `timestamp()`, que quebraria o plan limpo para sempre.

### Teste manual da revogação (esta conta não exercita o caminho)

Roda uma vez, depois do apply e antes do `verifica.sh`. A saída vai para `evidencias/parte-2/teste-iam-allowed.txt`.

1. Conceder `IAMAllowedPrincipals` em **uma tabela nossa, só nela**:
   ```bash
   aws lakeformation grant-permissions \
     --principal DataLakePrincipalIdentifier=IAM_ALLOWED_PRINCIPALS \
     --permissions ALL \
     --resource '{"Table":{"DatabaseName":"eda262_g05_clinica_trusted","Name":"agendamentos"}}'
   ```
2. Confirmar que o grant existe (`aws lakeformation list-permissions` filtrando essa tabela). Como analista, `SELECT paciente_id` deve **passar**: isso mostra o furo que o teste quer fechar.
3. Reaplicar com `terraform apply -replace=module.governanca.terraform_data.revoga_iam_allowed` (escolha 22). Um `terraform apply` comum, antes disso, deve responder "No changes": isso é o comportamento aceito na D20.
4. Confirmar que o grant sumiu. Como analista, `SELECT paciente_id` volta a ser **recusado**, e o critério 17 passa.
5. Rodar `terraform plan -detailed-exitcode` e confirmar código 0.

O teste só toca recursos nossos. Nenhum setting da conta é alterado.
- **Três buckets registrados inteiros** (`arn:aws:s3:::eda262-g05-lake-raw` etc.), e não prefixos. O papel `eda262-g05-lf` recebe Get/Put/Delete e ListBucket só nesses três.
- **Três perfis:** `eda262-g05-engenharia`, `eda262-g05-analista` e `eda262-g05-gestor`, com a mesma política de consumo do LAB06, já corrigida, apontando para `eda262-g05-athena-results`.

**Mapa de permissões** (DESCRIBE no database de cada camada marcada):

| Perfil | raw (3 tabelas) | trusted `agendamentos` | refined (2 tabelas nomeadas) |
|---|---|---|---|
| engenharia | SELECT | SELECT | SELECT |
| analista | - | SELECT, menos `paciente_id` | SELECT |
| gestor | - | - | SELECT |

---

## 3. Requisito por requisito

### R1. Trusted e refined em Parquet particionado, com meta de custo declarada e cumprida

- **Existe:** nada em Parquet. A trusted é CSV (`parte-1/modules/lake/main.tf`), e o teto do workgroup não tem medição que o justifique.
- **Adaptar:**
  - de `LAB04/terraform/main.tf`: a tabela Parquet (input/output format, `ParquetHiveSerDe`, `parquet.compression = SNAPPY`), o bloco de partition projection e o workgroup com `enforce` e `bytes_scanned_cutoff_per_query`;
  - de `LAB04/terraform/variables.tf`: as validações de meta e teto;
  - de `LAB04/terraform/scripts/trusted-parquet.py`: `gravar()` e a conferência que lista arquivos e bytes;
  - de `LAB04/verificacao/verifica.sh`, critérios 4 e 5: a medição de `DataScannedInBytes` e a prova do teto.
- **Escrever do zero:**
  - **a projeção `ano`/`mes`:**
    - `projection.ano.type=integer` com `range=2025,2026`;
    - `projection.mes.type=integer` com `range=1,12` e `digits=2`;
    - `storage.location.template` terminando em `ano=${ano}/mes=${mes}/`;
    - essa projeção vale na trusted e nas duas refined;
  - **o schema da trusted:** 18 colunas de dados (as 19 da Parte 1 menos `no_shows_anteriores`, escolha 9), mais `chegada` (dia de chegada da versão que venceu a dedup), menos `ano` e `mes`, que vão para o caminho;
  - **o schema das duas refined** (seção 8);
  - **a meta da pergunta principal sobre a refined**, declarada antes de medir;
  - **a medição das secundárias e da concentração**, só registrada.
- **Observação de custo:** a `no_show_mensal` tem no máximo 10 × 5 × 6 × 2 × 12 = 7.200 linhas, e a pergunta principal sobre ela deve ler bem menos de 1 MB. O Athena cobra no mínimo 10 MB por consulta. A mesma pergunta sobre a trusted e sobre a raw dá a comparação da decisão de formato.

### R2. Ingestão idempotente, com backfill de ao menos uma partição

- **Existe:** nada. O `parte-1` sobe um arquivo por `aws_s3_object`.
- **Adaptar:**
  - de `LAB05/terraform/scripts/pipeline-corridas.py`: `partitionOverwriteMode=dynamic`, a dedup por `row_number()` e o parâmetro de seleção, com `--DIAS` virando `--MESES=todos|AAAA-MM`. Sem o trecho da janela (escolha 16). O `row_number()` passa a ordenar por chegada **decrescente** (escolha 10);
  - de `LAB06/terraform/scripts/refinar-madrugada.py`: o job de refined com sobrescrita dinâmica e relatório;
  - de `LAB05/rodar-job.sh` e `LAB06/rodar-jobs.sh`: o disparo encadeado e o `--arguments` do backfill;
  - de `LAB05/app/plantar-problemas.py`: a ideia de plantar reenvio e atraso num script separado;
  - de `LAB05/verificacao/verifica.sh`, critério 2: rodar de novo e comparar antes e depois.
- **Escrever do zero:**
  - **a leitura dos três CSVs com schemas diferentes:** `header`, tudo string, com `sistema` e `dt` vindo do caminho;
  - **a normalização em PySpark** (seção 5);
  - **a seleção do backfill:** o job trusted com `MESES=AAAA-MM` lê a raw inteira, normaliza, deduplica por `agendamento_id` com a última chegada e **só então** filtra pelo `ano`/`mes` da `data_consulta`. O mês sai completo, venha a versão vencedora de qualquer dia de chegada;
  - **o cálculo de `no_shows_anteriores` e das faixas no job refined** (D11, seção 9);
  - **a prova do backfill:**
    - ETag e contagem de cada partição da trusted, antes e depois;
    - a diferença da partição do mês igual ao lote do gabarito;
    - todas as outras partições com o mesmo ETag.

### R3. Três camadas, com permissão por camada via Lake Formation

- **Existe:** nada.
- **Adaptar:** de `LAB06/terraform/main.tf`:
  - seção 4: o papel `lf` e os `aws_lakeformation_resource`;
  - seção 5: os perfis e a política de consumo, com a correção;
  - seção 6: os `aws_lakeformation_permissions`.

  E de `LAB06/como.sh` e `LAB06/verificacao/verifica.sh`: `como()` e `athena()`.
- **Escrever do zero:**
  - `parte-2/bootstrap-lakeformation.sh` (seção 2);
  - o terceiro perfil (engenharia) e o mapa de permissões da seção 2;
  - o registro de três buckets inteiros;
  - **a revogação do `IAMAllowedPrincipals` dentro do apply:** atributo nativo nos databases e `terraform_data` para o resto (escolha 18, seção 2);
  - a checagem disso no `verifica.sh` (critério 17);
  - o teste manual de conceder, reaplicar e confirmar.

### R4. DECISOES.md fechado: grão, chaves, partição, formato e custo

- **Existe:** só o esqueleto.
- **Adaptar:** a forma de `LAB04/DECISOES.md` a `LAB06/DECISOES.md`: escolha, número medido e o que se aceitou perder.
- **Ideia de referência:** `~/Lab01-EDA/DECISOES.md` (grão, chave, dedup, faixas de antecedência, só agregados por perfil, custo e teto, um bucket por camada).
- **Escrever do zero:** todo o conteúdo, com os números da seção 9.

### Herdados

| Requisito | Existe | Adaptar de | Do zero |
|---|---|---|---|
| Sobe do zero em conta limpa, em `parte-2/` | `parte-1/bootstrap` (Terraform, nome com account_id) | ideia de `parte-1/bootstrap/main.tf` (versionamento, public access block, `PAY_PER_REQUEST`) | `parte-2/bootstrap-backend.sh`, que cria o bucket e a tabela só se não existirem, com os nomes do `backend.hcl`. A ordem de deploy está na seção 4 |
| Módulo | `parte-1/modules/lake` | `LAB03/terraform/main.tf` (raiz só chama módulos) | três módulos (seção 4) |
| Backend S3 + DynamoDB | `parte-1/versions.tf` | `LAB03/terraform/backend.tf` e `backend.hcl.example` | `parte-2/backend.hcl.example`: `bucket = "eda262-g05-tfstate"`, `key = "parte-2/terraform.tfstate"`, `dynamodb_table = "eda262-g05-tflock"`, `encrypt = true` |
| Workspace `dev` | só no README | `LAB03/DECISOES.md` D03 | checagem no `verify` (critério 1) |
| Schema no IaC, sem Crawler | `parte-1/modules/lake/main.tf` | `dynamic "columns"` de `LAB04/terraform/main.tf` | 3 tabelas raw (OpenCSVSerde, todas string, `skip.header.line.count=1`, projeção `dt` de 2025-10-01 a 2026-12-01, seção 6), trusted e 2 refined; checagem "nenhum Crawler" (ideia de `~/Lab01-EDA/verificacao/verifica.sh`, critério 06) |
| Prefixo `eda262-g05-` | `var.prefixo` | idem | aplicar em buckets, papéis, jobs, políticas e workgroup; os databases usam `eda262_g05_` porque o Glue recusa hífen |
| Tags em todo recurso | `default_tags` | `parte-1/providers.tf` | checagem pela Resource Groups Tagging API; nota no DECISOES com os recursos que não aceitam tag |
| `verifica.sh` PASSA/FALHA | 4 checagens | `passa`/`falha` com peso de `LAB05`/`LAB06/verificacao/verifica.sh`; ideias de `~/Lab01-EDA/verificacao/verifica.sh` (tags por bucket, backend com versionamento, custo com arredondamento) | os critérios da seção 7 |
| README com deploy e destroy | descreve a Parte 1 | seções de execução do README atual | seção Parte 2 com bootstrap, deploy, execução, destroy, aviso de convivência com a Parte 1 e de nome global ocupado |
| Evidências | 14 PNGs da Parte 1 | `LAB06/evidencias/*.txt` | `evidencias/parte-2/` em texto |
| Destroy sem órfão | README da Parte 1 | `LAB06/verificacao/verifica.sh --pos-destroy` | 5 buckets, 3 databases, 2 jobs, 5 papéis, políticas, workgroup, 3 registros e as permissões do LF; exceção declarada para o admin acrescentado |
| Região `us-east-1` | `var.aws_region` | idem | - |

---

## 4. Estrutura de `parte-2/` e ordem de deploy

```text
parte-2/
├── bootstrap-backend.sh           novo: cria eda262-g05-tfstate (versionado, criptografado, sem acesso público) e eda262-g05-tflock só se não existirem; lê os nomes do backend.hcl
├── bootstrap-lakeformation.sh     novo: acrescenta quem roda como admin do LF, preserva o resto (seção 2)
├── versions.tf                    parte-1/versions.tf (aws ~> 5.0, backend "s3" {})
├── providers.tf                   parte-1/providers.tf (default_tags)
├── backend.hcl.example            LAB03/terraform/backend.hcl.example com os nomes da escolha 13
├── variables.tf                   parte-1/variables.tf + meta e teto de LAB04/terraform/variables.tf
├── terraform.tfvars.example       novo
├── main.tf                        três chamadas de módulo, padrão LAB03/terraform/main.tf
├── outputs.tf                     contrato lido pelos scripts, padrão LAB06/terraform/outputs.tf
├── modules/
│   ├── lake/                      5 buckets + public access block, 3 databases, 6 tabelas, workgroup
│   │   ├── main.tf                buckets: parte-1/modules/lake; workgroup e teto: LAB04/terraform/main.tf
│   │   ├── tabelas_raw.tf         novo: 3 tabelas CSV, todas string, partição dt (dia de chegada)
│   │   ├── tabelas_parquet.tf     trusted e 2 refined, projeção ano/mes: LAB04/terraform/main.tf
│   │   └── variables.tf, outputs.tf
│   ├── pipeline/                  um papel para os dois jobs (como o LAB06), 2 scripts, 2 jobs (nomes na seção 14)
│   │   ├── main.tf                LAB06/terraform/main.tf seção 3 (aws_iam_role.job, policy, aws_s3_object.script, aws_glue_job x2)
│   │   └── variables.tf, outputs.tf
│   └── governanca/                papel lf, 3 registros, 3 perfis, política de consumo, permissões, revogação do IAMAllowedPrincipals
│       ├── main.tf                LAB06/terraform/main.tf seções 4, 5 e 6, sem a seção 1 (settings)
│       ├── revoga_iam_allowed.tf  novo: terraform_data com local-exec idempotente (seção 2)
│       └── variables.tf, outputs.tf
├── scripts/
│   ├── pipeline_trusted.py        novo; esqueleto de LAB05/terraform/scripts/pipeline-corridas.py + gravar() de LAB04; grava a quarentena (escolha 25)
│   └── pipeline_refined.py        novo; esqueleto de LAB06/terraform/scripts/refinar-madrugada.py
└── dados/                         FEITO na etapa 1 (escolha 26)
    ├── gerar_raw.py               gerador da raw, com os problemas plantados e o gabarito
    ├── conferir_raw.py            relê o disco com a regra do pipeline e confere o gabarito
    ├── relatorio-geracao.json     o gabarito (versionado)
    ├── carregar-raw.sh            padrão LAB05/carregar-raw.sh; modos normal e atrasado; bucket do output bucket_raw
    ├── README.md                  gerar, conferir, carregar
    └── saida/                     os CSVs (fora do git: parte-2/dados/saida/ no .gitignore)
```

Fora de `parte-2/`:

```text
rodar-job.sh                   novo; trusted e depois refined; MESES=AAAA-MM faz backfill da trusted e recalcula a refined
como.sh                        cópia de LAB06/como.sh com os três perfis
consultas/                     principal sobre a refined, 3 secundárias, concentração na trusted
verificacao/verifica.sh        reescrito (seção 7)
DECISOES.md, README.md         reescritos
evidencias/parte-2/            saídas em texto
```

O papel dos jobs fica único, como no LAB06, com leitura na raw, leitura e escrita na trusted e na refined, leitura de `scripts/` e escrita em `relatorios/`. O que se aceita: o job trusted poderia escrever na refined, e isso fica registrado.

Ordem de deploy:
1. `bootstrap-backend.sh`;
2. `bootstrap-lakeformation.sh`;
3. `terraform init -backend-config=backend.hcl`;
4. `terraform workspace new dev` (ou `select dev`);
5. `terraform apply`, que já revoga o `IAMAllowedPrincipals` (escolha 18);
6. uma vez, o teste manual da revogação (seção 2);
7. `parte-2/dados/carregar-raw.sh`;
8. `rodar-job.sh`;
9. `parte-2/dados/carregar-raw.sh atrasado`;
10. `rodar-job.sh MESES=2026-06`;
11. `verificacao/verifica.sh`.

O destroy é `terraform destroy` e depois `verificacao/verifica.sh --pos-destroy`.

O `parte-1/` fica intocado. Nomes que colidem com a Parte 1: `eda262-g05-lake-trusted`, `eda262-g05-athena-results` e o workgroup `eda262-g05-athena`. O README diz para destruir uma parte antes de subir a outra.

---

## 5. Normalização a portar para PySpark

Fonte: `dados/normalizar_agendamentos.py`. Na raw tudo é string; a trusted recebe os tipos.

| # | Regra | Python atual | PySpark |
|---|---|---|---|
| 1 | Mapear colunas de cada sistema para o schema único | três chamadas a `normalize()` | um `select` por sistema com `alias`, depois `unionByName` |
| 2 | `sexo` | `SEX[upper]` (M, MASC, MALE → MASCULINO; F, FEM, FEMALE → FEMININO) | `create_map` sobre `upper(trim())` |
| 3 | `status` | `STA[upper.replace(" ", "_")]` | mapa; não mapeado vai para a quarentena com o motivo `status_desconhecido` |
| 4 | `especialidade` | `ESP[upper]` com abreviações e fallback `title()` | mapa, sem fallback silencioso; não mapeado é contado |
| 5 | `canal_agendamento` | `CAN[upper]` | mapa |
| 6 | `tipo_consulta` | `upper().replace(" ", "_")` | `upper(regexp_replace(trim(), " ", "_"))` |
| 7 | `valor_consulta` | tira `R$` e espaço; trata milhar e vírgula | `regexp_replace` em cadeia e `cast(decimal(10,2))`; nulo vai para a quarentena com o motivo `valor_invalido`. O B às vezes grava `str(round(v))` e perde os centavos: isso é contado e declarado |
| 8 | ids | só dígitos: `P%06d`, `U%03d`, `M%04d` | `regexp_extract(..., "(\\d+)")`, `lpad` e `concat` |
| 9 | `estado_unidade` / `regiao_unidade` | `upper` / `title` | `upper(trim())` / `initcap(trim())` |
| 10 | `faixa_etaria` | idade na data da consulta: 0-17, 18-21, 22-30, 31-45, 46-60, 61+ | `floor(months_between(data_consulta, nascimento) / 12)` e `when` |
| 11 | `dias_antecedencia` | `data_consulta - data_agendamento` | `datediff` |
| 12 | Dedup | `setdefault` (a primeira na ordem A, B, C) | `row_number()` sobre `agendamento_id` ordenado por `chegada` desc e nome do arquivo desc (escolha 10); duplicata com conteúdo diferente é contada. A validação (regras 3, 7 e a data da consulta) vem **depois** da dedup (escolha 24) |
| 13 | `no_shows_anteriores` | ordena por `(data_consulta, agendamento_id)` e conta os NO_SHOW anteriores | **sai da trusted**; vai para o job refined (D11) |
| 14 | `sistema_origem` | literal | vem da partição `sistema` do caminho |

### O erro do `parse_date`

`parse_date` testa `%Y-%m-%d`, `%d/%m/%Y`, `%d-%m-%Y` e `%m/%d/%Y`, nessa ordem. O sistema C da Parte 1 gravava `%Y-%m-%d` ou `%m/%d/%Y`, então `03/04/2026` (4 de março) vira 3 de abril. A troca só não acontece quando o dia é maior que 12 ou igual ao mês. Na Parte 2, o C grava só `MM/dd/yyyy` (escolha 23).

No CSV do main, isso atinge 1.122 das 2.460 linhas do C. Em 449 delas o erro está na data da consulta, o que muda o mês, a partição e a pergunta principal. Também gera 408 antecedências negativas.

**Correção:** o formato é decidido pelo sistema de origem.

| Sistema | Formato | Data da consulta fora do formato ou impossível |
|---|---|---|
| A | `yyyy-MM-dd` | quarentena, motivo `data_invalida` |
| B | `dd/MM/yyyy` ou `dd-MM-yyyy` | quarentena, motivo `data_invalida` |
| C | `MM/dd/yyyy` (escolha 23) | quarentena, motivo `data_invalida` |

No Spark, isso é `to_date(col, fmt)`, ou `coalesce` dos dois formatos no B, com `spark.sql.legacy.timeParserPolicy` em `CORRECTED` para que `02/30/2026` vire nulo em vez de ser corrigido. O job grava no relatório quantas linhas do C a regra antiga teria trocado.

Na raw gerada, a regra antiga trocaria ao menos uma data em **179.612 das 248.336 linhas do C** que vão para a trusted (gabarito da revisão 8). Em **90.086** delas a troca é na data da consulta, o que muda o mês.

---

## 6. Gerador da raw (etapa 1, feita em 28/11)

**Implementado em `parte-2/dados/gerar_raw.py`** (escolha 26). Parte de `dados/gerar_agendamentos.py` e mantém:
- as 10 unidades e as 5 especialidades;
- a `prob_no_show`;
- as grafias de cada sistema;
- a regra de sorteio do status.

A idade que entra na probabilidade passa a ser a idade na data da consulta, a mesma que define a faixa etária.

**As quatro correções da escolha G:**
1. **Escrita em fluxo:** um dia de consulta por vez. O status final vai direto para o arquivo do dia de chegada. As pré-exportações ficam num buffer por `(sistema, dt)` até nenhuma consulta futura poder mais cair naquele dia (60 dias). **Pico de memória medido: 38,6 MB de RSS.**
2. **Período:** a consulta é sorteada de 01/12/2025 a 30/11/2026, e a data de agendamento é derivada dela. Não há corte nem pilha no último dia.
3. **Antecedência zero:** pesos 8% (0 dia), 15% (1-3), 17% (4-7), 22% (8-14), 24% (15-30) e 14% (31-60). Resultado: **79.706 consultas com antecedência 0 na trusted (8,01%)** (gabarito da revisão 8).
4. **Histórico cronológico:** os dias andam em ordem e, dentro do dia, as consultas são ordenadas por hora antes de receberem o `agendamento_id`. Ordenar por `(data_consulta, hora_consulta, agendamento_id)` é ordenar pelo id. A probabilidade usa as faltas já ocorridas.

**Chegada e problemas plantados**, todos parametrizáveis na linha de comando:

| Problema | Como é gerado | Medido (seed 42) |
|---|---|---|
| Status final | `dt = data_consulta + 1`, arquivo `parte-0001.csv` | - |
| Pré-exportação (escolha 19) | 10% dos agendamentos fora do lote; `dt = data_agendamento`, `AGENDADO`/`CONFIRMADO`, os outros campos iguais; uma asserção para se a pré-exportação não chegar antes do status final | 100.387 linhas |
| Reenvio | o arquivo `sistema=c/dt=2026-03-10/parte-0001.csv` chega de novo, byte a byte, como `sistema=c/dt=2026-03-11/parte-0002-reenvio.csv`; não pode cair no mês do lote nem no seguinte | 774 linhas |
| Lote atrasado (escolha 20) | sistema B, unidade U003, consultas de 2026-06; todas as linhas desses agendamentos saem da carga normal, inclusive as pré-exportações; o status final fica em `saida/atrasado/agendamentos/sistema=b/dt=2026-07-15/parte-0002-atrasado.csv` | 2.731 linhas; `ano=2026/mes=06` passa de 79.036 para 81.767 |
| Inválidas (escolha 24) | 0,5% fora do lote e fora do arquivo reenviado; na versão final, `data_invalida` (data de consulta impossível no formato do sistema, como `02/30/2026` no C), `valor_invalido` (`N/D`, `--`, `abc`) ou `status_desconhecido` (`EM_ANALISE`, `Pendente?`, `???`) | 4.943: 1.642, 1.672 e 1.629 (mais 50 `idade_implausivel`, não plantadas: escolha 34) |

**Gabarito: `parte-2/dados/relatorio-geracao.json`, com a regra do pipeline.**
- **Regra:** vence a última chegada (`dt` desc, nome do arquivo desc), e a validação vem depois da dedup. O histórico conta os NO_SHOW anteriores na ordem `(data_consulta, hora_consulta, agendamento_id)`.
- **Fechamento:** `linhas_raw = distintos + reenvios + pré-exportações`, ou seja, 1.101.161 = 1.000.000 + 774 + 100.387. Sem o lote, 1.098.430. O script para com erro se não fechar.
- **Duplicatas:** 101.161 removidas, sendo 1.870 de conteúdo igual e **99.291 de conteúdo diferente**. Uma pré-exportação com o mesmo status do final conta como igual.
- **Regressões pelo reenvio: 9.** Uma pré-exportação de antecedência 0 está no arquivo de 10/03 e é reenviada em 11/03, o mesmo dia do status final. Empata no `dt` e ganha pelo nome do arquivo (`parte-0002-reenvio.csv` > `parte-0001.csv`). É a perda aceita na escolha 10, agora com número.
- **Quarentena:** 4.993 = 4.943 plantadas + 50 `idade_implausivel` (escolha 34). **530** das plantadas tinham uma pré-exportação válida que se perde (escolha 24, D04). A trusted esperada é **995.007** linhas.
- **Também traz:**
  - status final, pergunta principal e meses (com e sem o lote);
  - taxa por reincidência, canal e antecedência (dia da semana e turno saíram com a escolha 29);
  - concentração de faltas;
  - a medida da D03.

**Conferência independente:** `parte-2/dados/conferir_raw.py` relê o disco em duas passadas com arrays (52 MB, 12,7 s), aplica a regra do pipeline e dá PASSA nos 15 itens:
- **o fechamento, as duplicatas e a quarentena:** linhas na raw = distintos + reenvios + pré-exportações; as duplicatas iguais e diferentes; a quarentena por motivo; trusted + quarentena = distintos; o status final;
- **o lote:** num único arquivo, mudando só a partição 2026-06;
- **as datas do C:** 826.206 datas, nenhuma fora de `MM/dd/yyyy`;
- **a antecedência zero e a reincidência:** antecedência zero presente; taxa por reincidência de 12,83% < 14,75% < 17,35% < 19,83%, igual ao gabarito (17,34% antes da escolha 34);
- **os picos:** julho de 2026 (16,70%) e dezembro de 2025 (16,34%);
- **as consultas por mês:** iguais ao gabarito.

**Determinismo:** duas execuções com a seed 42 deram o mesmo `sha256` dos 1.276 arquivos (`c7a2f872...a3facc`) e o mesmo relatório, byte a byte.

**Volume e tempo:** 1.276 arquivos, 146.145.286 bytes, 20,3 s.

**Dias de chegada mais amplos que os das consultas:** a raw vai de **2025-10-02** (pré-exportação de uma consulta de 01/12/2025 marcada com 60 dias) a **2026-12-01** (status final das consultas de 30/11/2026). Portanto:
- a projeção `dt` das três tabelas raw precisa ser `projection.dt.range = "2025-10-01,2026-12-01"` (ou mais larga), tipo `date`, formato `yyyy-MM-dd`;
- as consultas, e portanto a trusted e a refined, ficam em 2025-12 a 2026-11, com a projeção `ano` 2025-2026.

Um intervalo menor na raw faria o Athena ignorar sem erro as pré-exportações de outubro e novembro de 2025 e os finais de 01/12/2026.

**Contrato para a etapa 2:** o `carregar-raw.sh` lê o output `bucket_raw` do Terraform de `parte-2/`, que precisa existir com esse nome.

**Corte da secundária 3 (escolha 29):** a `prob_no_show` da Parte 1 não tem efeito de dia da semana nem de turno. Na primeira geração, a taxa ficou entre 13,10% e 13,38% em todos os dias, e em 13,23% na manhã contra 13,33% na tarde. Por isso dia da semana e turno saíram da refined, do gabarito e do plano; não se planta um efeito só para ter slide.

O corte não muda nenhum sorteio: depois dele, a raw saiu com o mesmo `sha256` (`c7a2f872...a3facc`), e o `conferir_raw.py` continua com tudo PASSA. Os efeitos que ficam existem porque estão na regra:
- canal: APP com 14,48%, contra cerca de 12,9% nos outros;
- antecedência 31+: 15,04%, contra cerca de 13,0% nas outras faixas;
- reincidência: 12,83% < 14,75% < 17,35% < 19,83%.

---

## 7. Critérios do novo `verificacao/verifica.sh`

O modo normal assume cada perfil como no LAB06, imprime `PASSA`/`FALHA` com peso e uma linha de evidência no fim. Cada critério leva uma marca:
- **[R]** requisito do guia;
- **[L]** lição da AV1, tratada como requisito;
- **[E]** extra.

**Regra de execução (seção 17):**
- **Independência:** cada critério roda sozinho, captura o próprio erro e nunca interrompe o script. Só o critério 1 é eliminatório.
- **Extras:** são impressos num bloco próprio, com subtotal separado. Um extra em FALHA não muda o resultado dos critérios [R] e [L], nem impede que eles rodem.
- **Evidência:** a saída inteira vai para `evidencias/parte-2/verifica-<AAAAMMDD-HHMM>.txt` (critério 24), com o account_id mascarado.

| # | Marca | Critério |
|---|---|---|
| 1 | [R] elimina | O backend é S3 com lock DynamoDB, o state remoto existe e `terraform workspace show` responde `dev` |
| 2 | [R] | Os 5 buckets (`-lake-raw`, `-lake-trusted`, `-lake-refined`, `-athena-results`, `-pipeline`) existem com public access block |
| 3 | [R] | Todo recurso que aceita tag tem `turma=eda262`, `grupo=g05` e `projeto=engenharia-de-dados`, contra a lista explícita da seção 15 |
| 4 | [R] | Existem os 3 databases `eda262_g05_clinica_*`, 3 tabelas raw só com `string` e a trusted e as 2 refined em Parquet com projeção `ano`/`mes` (2025-2026); a raw com projeção `dt` de 2025-10-01 a 2026-12-01 |
| 5 | [R] | Não há Crawler nos databases nem `aws_glue_crawler` no IaC |
| 6 | [R] | Contagens da raw iguais ao gabarito: linhas = distintos + reenvios + pré-exportações (1.101.161 com o lote) |
| 7 | [R] | Grão da trusted: `count(*)` = `count(DISTINCT agendamento_id)` = `trusted.linhas` do gabarito: 995.007 com o lote; antes dele, 992.276 (= 995.007 − 2.731, porque o lote tira esses agendamentos inteiros da carga normal) |
| 8 | [L] | **Domínio fechado** na trusted: status, sexo, canal e especialidade só com os valores canônicos; `unidade_id` de U001 a U010; `faixa_etaria` no conjunto de 6 faixas |
| 9 | [L] | **Checagem de faixa** na trusted, por Athena, com 0 violações em cada regra: `dias_antecedencia ≥ 0`; `data_agendamento ≤ data_consulta`; `data_consulta` entre 2025-12-01 e 2026-11-30; `valor_consulta` dentro da faixa da especialidade; idade (pela faixa etária) plausível; nenhuma `data_consulta` nula |
| 10 | [L] | O relatório do job raw → trusted traz a contagem de **cada** regra de faixa e de domínio, inclusive as que deram zero, e ela é igual ao gabarito: 1.642 `data_invalida`, 1.672 `valor_invalido`, 1.629 `status_desconhecido`, 50 `idade_implausivel` e 0 nas demais |
| 11 | [L] | **Contagem por ano e mês da trusted igual ao gabarito:** linhas, consultas com resultado, NO_SHOW e impacto, mês a mês, nos 12 meses. É a checagem que teria pego o erro de datas da AV1 |
| 12 | [R] | A trusted tem as 12 partições `ano/mes` (2025-12 a 2026-11), em Parquet Snappy, com no máximo N arquivos por pasta |
| 13 | [R] | Reconciliação da `no_show_mensal`: soma de `total_no_shows` e de `impacto_financeiro` igual à trusted, mês a mês |
| 14 | [R] | Nenhuma coluna `paciente_id`, nem coluna por paciente, nas tabelas da refined (Glue API) |
| 15 | [R] | Meta de custo: a pergunta principal sobre a refined lê no máximo `meta_custo_bytes` (524.288) e devolve o total esperado |
| 16 | [R] | Teto do workgroup (`teto_workgroup_bytes` = 67.108.864) existe, com `enforce`, e barra a consulta larga (todas as colunas da raw) |
| 17 | [R] | Idempotência: rodar os dois jobs de novo (`MESES=todos`) deixa iguais as linhas da trusted, as somas da refined e os arquivos |
| 18 | [R] | Backfill: depois do arquivo `sistema=b/dt=2026-07-15`, `MESES=2026-06` faz `ano=2026/mes=06` subir exatamente o lote do gabarito (2.731); as outras 11 partições mantêm o ETag; repetir o backfill não muda nada |
| 19 | [R] | Zero divergências: depois do backfill, um `MESES=todos` completo dá a mesma trusted e a mesma refined, por checksum agregado |
| 20 | [R] | `IAMAllowedPrincipals` não tem permissão em nenhum database ou tabela `eda262_g05_clinica_*` |
| 21 | [R] | Como gestor: a refined responde o número certo; trusted e raw são recusadas; o S3 direto é recusado |
| 22 | [R] | Como analista: trusted e refined respondem; a raw é recusada |
| 23 | [R] | Como engenharia: raw, trusted e refined respondem |
| 24 | [L] | A saída do `verifica.sh` foi gravada em `evidencias/parte-2/` (o script confere que o arquivo existe e não está vazio) |
| 25 | [L] | Nenhum arquivo de plan ou state versionado: `git ls-files` sem `tfplan`, `*.tfplan`, `*.tfstate*` nem `backend.hcl` |
| 26 | [L] | `DECISOES.md` sem seção de pendências: nada de "a completar", "pendente" ou "TODO"; cada decisão D01-D26 presente |
| 27 | [R] | `terraform plan -detailed-exitcode` responde 0 |
| E1 | [E] | Pré-exportação: o job relata `duplicatas_conteudo_diferente` igual ao gabarito (99.291) |
| E2 | [E] | Quarentena com motivo: pelo relatório do job, trusted + quarentena = distintos (995.007 + 4.993) |
| E3 | [E] | Analista: `SELECT paciente_id` é recusado |
| E4 | [E] | Reconciliação da `no_show_comportamento_mensal` com a trusted, mês a mês |
| E5 | [E] | Os streams dos jobs estão no grupo `eda262-g05-glue-jobs` |

Informativo, sem PASSA/FALHA: bytes das secundárias e da concentração, linhas por faixa e custo com o mínimo de 10 MB.

`--pos-destroy`:
- [R] P1. Nenhum dos 5 buckets.
- [R] P2. Nenhum database `eda262_g05_clinica_*`.
- [R] P3. Nenhum job, papel, política nem workgroup `eda262-g05-*`.
- [R] P4. Nenhuma localização registrada no LF dos três buckets.
- [R] P5. Nenhuma permissão LF para os três perfis (os papéis não existem mais).
- [R] P6. `terraform state list` vazio.
- [E] P7. Nenhum grupo de logs `eda262-g05-glue-jobs` (escolha 30). Se a escolha 30 cair no limite de meia hora, os grupos `/aws-glue/jobs/*` são a segunda exceção declarada: criados pelo serviço e compartilhados pela conta.

**Exceções declaradas e o que fica:**
- **Admin do LF:** o admin acrescentado pelo `bootstrap-lakeformation.sh` continua na lista. O script imprime a lista atual e a compara com o arquivo de antes: os admins de antes estão todos lá, e a única diferença é o ARN acrescentado.
- **Backend:** continua no ar (`eda262-g05-tfstate`, `eda262-g05-tflock`).

O script não imprime `PASSA` sem checar: o `LAB04` mostrou o falso positivo com sufixo vazio no macOS.

---

## 8. As duas tabelas da refined e as perguntas secundárias

- **`no_show_mensal`** (pergunta principal, não muda):
  - caminho: `s3://eda262-g05-lake-refined/no_show_mensal/ano=AAAA/mes=MM/`;
  - grão: uma linha por unidade × especialidade × faixa etária × sexo × mês;
  - métricas: `total_consultas`, `total_no_shows` e `impacto_financeiro`, só sobre REALIZADO + NO_SHOW;
  - no máximo 600 linhas por mês.
- **`no_show_comportamento_mensal`:**
  - caminho: `s3://eda262-g05-lake-refined/no_show_comportamento_mensal/ano=AAAA/mes=MM/`;
  - grão: uma linha por canal (4) × faixa de antecedência (6: 0, 1-3, 4-7, 8-14, 15-30, 31+) × faixa de reincidência (4: 0, 1, 2, 3+) × mês (escolha 29: sem dia da semana e sem turno);
  - no máximo 96 linhas por mês, ou 1.152 no ano;
  - as mesmas três métricas.
- **Faixa de reincidência:** vem de `no_shows_anteriores`, calculado no job refined (D11).
- **Concentração por paciente** (secundária 1, segunda metade):
  - medida **uma vez, como engenharia**, por consulta salva em `consultas/` sobre a trusted;
  - exemplos de número: que fração dos pacientes com falta concentra 50% e 80% das faltas, e quanto os 10% mais faltosos concentram;
  - os números e os bytes vão para o DECISOES. Não vira tabela.
- **LGPD:**
  - é dado de saúde, portanto dado sensível (art. 5º, II, e art. 11);
  - o `paciente_id` da trusted é pseudônimo (art. 13, § 4º);
  - tirar o `paciente_id` da analista e deixar a refined só com faixas aplica o princípio da necessidade (art. 6º, III).

---

## 9. Decisões do DECISOES.md e o número de cada uma

| # | Decisão | Número a medir | Onde nasce |
|---|---|---|---|
| D01 | Grão da trusted e chave `agendamento_id` | linhas lidas da raw, agendamentos distintos, linhas na trusted | execução (relatório do job trusted) |
| D02 | Dedup pela última chegada | duplicatas removidas = reenvios + pré-exportações (gabarito: 101.161); de conteúdo diferente (gabarito: 99.291); regressões de status pelo reenvio, a perda aceita da escolha 10 (gabarito: 9) | dados (gabarito) e execução |
| D03 | Formato de data por sistema, C só `MM/dd/yyyy` | linhas do C que a regra antiga trocaria e consultas que mudariam de mês (no main: 1.122 e 449; na raw da Parte 2: 179.612 e 90.086) | dados e execução |
| D04 | Quarentena com três motivos, validação depois da dedup | por motivo (gabarito: 1.642 `data_invalida`, 1.672 `valor_invalido`, 1.629 `status_desconhecido`); linhas do B com valor inteiro. Aceita-se perder, com "não volta para a pré-exportação": um agendamento cuja última versão é inválida sai da trusted, mesmo tendo chegado antes uma pré-exportação válida (`AGENDADO`/`CONFIRMADO`). Ele deixa de contar como consulta, e o histórico do paciente perde esse registro (gabarito: 530 casos) | dados (gabarito) e execução |
| D05 | Partição `ano`/`mes` de `data_consulta` | arquivos por pasta, bytes por arquivo, bytes da pergunta de um mês com e sem filtro de partição | execução e medição |
| D06 | Parquet + Snappy | bytes da raw CSV × trusted Parquet; bytes da mesma pergunta na raw, na trusted e na refined | medição |
| D07 | Grão e colunas da `no_show_mensal` | linhas (≤ 7.200), bytes, reconciliação | execução |
| D08 | Meta de custo da pergunta principal | meta declarada antes; `DataScannedInBytes` depois; custo com o mínimo de 10 MB | infraestrutura (meta) e medição |
| D09 | Teto do workgroup | valor; bytes no corte da consulta larga | medição |
| D10 | Escrita idempotente (sobrescrita dinâmica) | linhas, somas e arquivos antes e depois do segundo run | execução |
| D11 | `no_shows_anteriores` no job refined | ver abaixo | execução |
| D12 | Backfill de 2026-06 com o lote do sistema B (uma unidade, `dt=2026-07-15`) | linhas do lote (gabarito); contagem de `mes=06` antes e depois (diferença = lote); ETag das outras 11 partições; segundo backfill sem mudança | execução |
| D13 | Gestor só nas tabelas nomeadas | recusa numa tabela nova criada na refined, como no LAB06 | execução |
| D14 | Analista sem `paciente_id` | recusa de `SELECT paciente_id`; colunas visíveis. Se a permissão de coluna passar de 1 h de trabalho, declarar a limitação | execução |
| D15 | Um bucket por camada | 3 localizações registradas; recusa do S3 direto como gestor | execução |
| D16 | Faixas de antecedência e de reincidência; corte de dia da semana e turno (escolha 29) | linhas e taxa por faixa (gabarito: reincidência de 12,83% a 19,83%; antecedência 31+ com 15,04%); a taxa por dia da semana (13,10% a 13,38%) e por turno (13,23% e 13,33%) que justificou o corte | dados e medição |
| D17 | Concentração de faltas por paciente | fração dos pacientes que concentra 50% e 80% das faltas; bytes da consulta | medição (como engenharia) |
| D18 | Bytes das três secundárias | `DataScannedInBytes` de cada uma | medição |
| D19 | Configuração do LF fora do Terraform | admins antes e depois; os outros campos idênticos (diff vazio) | bootstrap |
| D20 | `IAMAllowedPrincipals` revogado dentro do apply, gatilho só nos ids | permissões para `IAM_ALLOWED_PRINCIPALS` nos 3 databases e 6 tabelas = 0. No teste manual: grant presente e `SELECT paciente_id` da analista aceito; `apply` comum responde "No changes"; depois do `-replace`, grant ausente e recusa. Também: o que ficou no atributo nativo e o que ficou no `terraform_data`. Aceita-se perder: um grant recolocado à mão depois do apply não é revertido por um apply comum; quem pega é o critério 17 | infraestrutura e teste manual |
| D21 | Custo total da execução | DPU-hora dos runs do Glue e soma do Athena | aceite |
| D22 | Recursos sem tag | lista dos tipos que não aceitam tag (seção 15) | infraestrutura |
| D23 | Quarentena sem tabela no catálogo | contagem por motivo no relatório do job, igual ao gabarito. Limitação declarada: a quarentena não é consultável pelo Athena; quem investiga uma linha lê o Parquet em `s3://eda262-g05-lake-trusted/quarentena/` com a engenharia | execução |
| D25 | Achado da checagem de faixa: `idade_implausivel` (escolha 34) | 57 linhas da raw, 50 agendamentos depois da dedup, com consulta antes do nascimento (ex.: `A0000256`, nascido em 14/12/2025, consulta em 01/12/2025); a raw ficou igual (`sha256`) e o gabarito passou a contá-las | dados (teste local) e execução |
| D26 | Um workgroup só, resultados compartilhados (escolha 35) | limitação declarada; o LAB06 tem o mesmo desenho; correção: um workgroup e um prefixo por perfil | infraestrutura |
| D24 | Raw com dias de chegada mais amplos que as consultas | `dt` de 2025-10-02 a 2026-12-01 na raw contra consultas de 2025-12-01 a 2026-11-30; a projeção da raw cobre o intervalo de chegada | dados |

### D11: `no_shows_anteriores` sem acoplar o backfill

Com a escolha 9, a trusted não guarda histórico. O job refined lê a trusted inteira (cerca de 1.000.000 de linhas, mas só 5 colunas em Parquet: `paciente_id`, `data_consulta`, `hora_consulta`, `agendamento_id` e `status`). Ele calcula `no_shows_anteriores` com uma janela por paciente, ordenada por `data_consulta`, `hora_consulta` e `agendamento_id`: só conta o que é estritamente anterior nessa ordem, independente da chegada. Depois agrega as duas refined e as grava com sobrescrita dinâmica.

O backfill de um mês M reescreve só a partição M da trusted. O job refined roda em seguida sobre a trusted inteira, e é idempotente.

Dois cuidados:
- Com o lote atrasado em M, os números da `no_show_mensal` só mudam em M. Já as faixas de reincidência da `no_show_comportamento_mensal` podem mudar nos meses seguintes a M, porque o histórico desses pacientes ganhou faltas. Isso é o correto, não um efeito colateral: o critério 18 compara ETag só na trusted, e o 19 compara a refined com a recomputação total.
- Números da decisão:
  - divergências entre a refined depois do backfill e a refined de um `MESES=todos` completo (esperado: 0);
  - quantas linhas da `no_show_comportamento_mensal` mudaram de faixa nos meses seguintes a M;
  - o tempo e os bytes do job refined.

---

## 10. Riscos, do mais grave ao menos grave

1. **`IAMAllowedPrincipals` numa conta limpa.**
   - Com os settings fora do Terraform e preservados (escolha 1), uma conta limpa mantém o padrão da AWS: `ALL` para `IAMAllowedPrincipals` em todo database e tabela novos.
   - Nesse caso, a credencial que o LF entrega cobre a tabela inteira, e a permissão por coluna da analista deixa de valer. É o motivo nº 1 de reprovação da rubrica do LAB06.
   - Esta conta compartilhada tem o padrão vazio hoje, então um ensaio aqui **não** exercita esse caminho.
   - **Mitigação (escolha 18):** revogação dentro do apply, critério 17 e o teste manual da seção 2.
   - **O que ainda pode falhar:**
     - o "vazio" do `create_table_default_permission` pode não ser expressável no provider;
     - o caminho do database só é exercitado de verdade numa conta com o padrão ligado.

     O teste manual cobre a tabela, não o database; isso vai declarado na D20.
2. **Corrida no `bootstrap-lakeformation.sh`.**
   - O `PutDataLakeSettings` grava o objeto inteiro. Se outro grupo mudar os settings entre a nossa leitura e a nossa escrita, a mudança dele se perde.
   - Mitigações:
     - ler e escrever no mesmo segundo;
     - reler depois e abortar com mensagem se algum admin de antes sumiu;
     - nunca rodar o script em laço.
   - Isso não elimina o risco: os grupos 04 e 09 usam o LF desta conta, e, se o Terraform deles tiver o recurso de settings do LAB06, o apply deles nos tira da lista e o destroy deles zera a lista.
   - Você avisa o monitor e a turma (escolha 21).
   - No nosso lado, o `verifica.sh` checa no início se quem roda ainda é admin. Se não for, ele para com a instrução de rodar o `bootstrap-lakeformation.sh` de novo, em vez de dar FALHA nos critérios de permissão.
3. **`parte-1/tfplan` versionado num repositório público**, com o state embutido. O `.gitignore` não o cobre (seção 13).
4. **O erro do `parse_date`.** Os números da Parte 1 no README (14,51% e R$ 351.607,97) foram calculados com esse erro. A Parte 2 vai dar outros números, e a apresentação precisa dizer por quê.
5. **Colisão de nomes com a Parte 1:** buckets `-lake-trusted` e `-athena-results` e o workgroup `eda262-g05-athena`. O README diz que a Parte 1 foi destruída, mas isso não foi conferido hoje. O primeiro apply mostra.
6. **Gerador de 1M num Mac de 8 GB:** resolvido. A geração levou 20,3 s com pico de 38,6 MB, e a conferência 12,7 s com 52 MB. A secundária 3 (dia da semana e turno), que não teria efeito nos dados sintéticos, foi cortada (escolha 29).
7. **Prazo.**
   - São 4 dias para dados, infraestrutura, três perfis, dois jobs, 23 critérios e a apresentação.
   - Cada run do Glue com 2 workers G.1X custa perto de US$ 0,07 a 0,15.
   - O plano pede pelo menos 7 runs: carga, segunda carga, backfill, segundo backfill, `todos` de comparação e os do `verifica.sh`, cada um com trusted e refined.
8. **Permissão de coluna acima de 1 h:** a analista vê a tabela inteira e a limitação vai declarada (escolha 5). O critério 21 muda para conferir só trusted e refined.
9. **Recursos sem tag:** tabelas Glue, permissões e registros do LF e anexos de política. Isso vai declarado (D22).
10. **Sessão AWS curta:** o `verifica.sh` precisa falhar com mensagem clara quando a credencial expira, nunca com `PASSA`.

---

## 11. Perguntas que sobraram (uma linha cada)

Nenhuma. As perguntas 1 a 23 e as da etapa 1 foram respondidas e estão na seção 0 (a 23, nomes das tabelas, é a escolha 28).

---

## 12. Sequência de trabalho

| Etapa | O que sai | Horas |
|---|---|---|
| 1. Dados | **feita em 28/11:** `parte-2/dados/gerar_raw.py` (as quatro correções, pré-exportação, reenvio, lote, inválidas), `conferir_raw.py` (15 PASSA), `relatorio-geracao.json`, `carregar-raw.sh` (não executado) e `README.md` | 4 a 5 |
| 2. Infraestrutura | primeiro, conferir como o provider expressa o `create_table_default_permission` vazio; `bootstrap-backend.sh` e `bootstrap-lakeformation.sh`; `parte-2/` com os três módulos; 6 tabelas; 2 jobs e 2 scripts PySpark; 3 perfis e permissões; `terraform_data` da revogação; `plan` limpo | 7 a 9 |
| 3. Execução e medição | apply; teste manual da revogação; carga sem o lote; `todos`; segundo run igual; lote chega; backfill de 2026-06; segundo backfill igual; `todos` de comparação; meta e teto; secundárias e concentração como engenharia; consultas como cada perfil | 4,5 a 6,5 |
| 4. Aceite e documentação | `verifica.sh` com os 23 critérios em PASSA; DECISOES com D01 a D22; README com bootstrap, deploy, destroy e os avisos; destroy e `--pos-destroy`; evidências; apresentação | 5 a 6 |
| **Total** | | **20,5 a 26,5** |

Ordem sugerida até quarta:
- **sábado:** etapa 1 (feita);
- **domingo:** etapa 2;
- **segunda:** etapa 3;
- **terça:** etapa 4, com um destroy e um apply do zero de ensaio;
- **quarta:** só a apresentação.

---

## 13. Comandos para remover o `parte-1/tfplan` (escolha 15)

**Feito em 28/11/2026:** commit `6ab0ce0` no main, com `git rm --cached parte-1/tfplan` e a linha `tfplan` no `.gitignore`, no lugar do `git rm` abaixo; o arquivo continua no disco local, fora do índice.

```bash
cd ~/EDA-grupo05-parte-2
git rm parte-1/tfplan
printf '\n# plano salvo do Terraform sem extensão (embute o state)\ntfplan\n' >> .gitignore
git add .gitignore
git commit -m "[GP5-PARTE2] Remove parte-1/tfplan, que embute o state, e ignora tfplan"
```

O arquivo continua no histórico do repositório. Tirá-lo de lá exige reescrever o histórico e dar push forçado no main, o que eu não recomendo sem combinar com o grupo. Conferido em 28/11, só lendo o zip: ele contém `tfplan`, `tfstate`, `tfstate-prev`, a configuração e o lock file. Expõe o account_id da conta e os atributos dos recursos da Parte 1, e nenhuma access key, secret, session token, senha ou chave privada. Não há credencial para rotacionar.

---

## 14. Nomes de todos os recursos AWS da `parte-2` (escolha 27)

Regra: todo recurso começa com `eda262-g05-`; databases com `eda262_g05_`. Não há sufixo de grupo.

| Recurso | Nome | Onde nasce |
|---|---|---|
| Buckets das camadas | `eda262-g05-lake-raw`, `eda262-g05-lake-trusted`, `eda262-g05-lake-refined` | `modules/lake` |
| Buckets de apoio | `eda262-g05-athena-results`, `eda262-g05-pipeline` | `modules/lake` |
| Backend | `eda262-g05-tfstate` (bucket), `eda262-g05-tflock` (DynamoDB) | `bootstrap-backend.sh`, nomes do `backend.hcl` |
| Databases Glue | `eda262_g05_clinica_raw`, `eda262_g05_clinica_trusted`, `eda262_g05_clinica_refined` | `modules/lake` |
| Tabelas Glue | `sistema_a`, `sistema_b`, `sistema_c`, `agendamentos`, `no_show_mensal`, `no_show_comportamento_mensal`, curtos dentro dos databases prefixados (escolha 28) | `modules/lake` |
| Grupo de logs dos jobs | `eda262-g05-glue-jobs` (escolha 30) | `modules/pipeline` |
| Jobs Glue | `eda262-g05-raw-para-trusted`, `eda262-g05-trusted-para-refined` | `modules/pipeline` |
| Papel dos jobs | `eda262-g05-glue-job` | `modules/pipeline` |
| Política inline do papel dos jobs | `eda262-g05-glue-job-s3` | `modules/pipeline` |
| Papel do Lake Formation | `eda262-g05-lf` | `modules/governanca` |
| Política inline do papel do LF | `eda262-g05-lf-s3` | `modules/governanca` |
| Perfis | `eda262-g05-engenharia`, `eda262-g05-analista`, `eda262-g05-gestor` | `modules/governanca` |
| Política gerenciada dos perfis | `eda262-g05-consumo` | `modules/governanca` |
| Workgroup | `eda262-g05-athena` | `modules/lake` |
| Objetos de script | `s3://eda262-g05-pipeline/scripts/pipeline_trusted.py` e `pipeline_refined.py` (chaves dentro de bucket prefixado) | `modules/pipeline` |
| Registros no LF | identificados pelo ARN dos três buckets prefixados; não têm nome próprio | `modules/governanca` |
| Permissões do LF, anexos de política, `terraform_data` | sem nome AWS | - |

**Revisão do plano, o que fugia do prefixo:**
1. **Políticas inline.** O plano mandava copiar as seções 3 e 4 do `LAB06/terraform/main.tf`. Lá as duas políticas inline se chamam `bucket-rw` e `camadas-rw`, sem prefixo. Copiadas como estavam, essas duas fugiriam. Agora são `eda262-g05-glue-job-s3` e `eda262-g05-lf-s3`.
2. **Nomes que o plano não dava.** Os jobs, o papel dos jobs e a política de consumo não tinham nome. Pelo padrão do LAB06, eles sairiam de `local.nome` (`eda-a29-<sufixo>-...`), com o sufixo de grupo dos labs. Agora estão fixados na tabela acima.
3. **Tabelas Glue.** Ficam com nomes curtos dentro de databases prefixados (escolha 28).
4. **Logs dos jobs (escolha 30).** O Glue grava, por padrão, nos grupos `/aws-glue/jobs/output`, `/aws-glue/jobs/error` e `/aws-glue/jobs/logs-v2`, criados pelo próprio serviço, fora do prefixo e que sobrevivem ao destroy.
   - **O que a etapa 2 faz:** um `aws_cloudwatch_log_group` `eda262-g05-glue-jobs`, com tags, retenção curta e destruído junto com a stack. Os dois jobs recebem nos `default_arguments` `--enable-continuous-cloudwatch-log = true` e `--continuous-log-logGroup = eda262-g05-glue-jobs`, e o papel dos jobs ganha `logs:CreateLogStream`/`PutLogEvents` só nesse grupo.
   - **Como se prova:** depois de um run, os streams do job estão em `eda262-g05-glue-jobs`.
   - **Limite de tempo:** se isso custar mais de meia hora, ou se o Glue continuar criando os grupos padrão mesmo assim, os grupos `/aws-glue/jobs/*` viram exceção declarada no `--pos-destroy`, com a justificativa de que são criados pelo serviço e compartilhados pela conta.
5. **Nomes que já estavam certos:** `eda262-g05-lf`, os três perfis, os cinco buckets, o workgroup, os databases e o backend. A seção 2, quando escreve `<nome>-lf`, descreve o LAB06, não a Parte 2.
6. **Etapa 1:** não cria recurso AWS. O `carregar-raw.sh` só lê o output `bucket_raw`.

---

## 15. Tags: o que aceita e o que não aceita

O `default_tags` do provider (`turma=eda262`, `grupo=g05`, `projeto=engenharia-de-dados`) só vale para recursos do Terraform que aceitam tag. O critério 3 do `verifica.sh` compara com uma **lista explícita** dos recursos taggeáveis. Os que não aceitam tag não entram na lista, e por isso não aparecem como falso órfão.

| Aceita tag (entra no critério 3) | Não aceita tag (fora do critério 3, declarado na D22) |
|---|---|
| 5 `aws_s3_bucket` | 6 `aws_glue_catalog_table` |
| 2 `aws_s3_object` (scripts) | 3 `aws_lakeformation_resource` (registros) |
| 3 `aws_glue_catalog_database` (a confirmar no provider `~> 5.0` na etapa 2) | `aws_lakeformation_permissions` (todas) |
| 2 `aws_glue_job` | 2 `aws_iam_role_policy` (inline) |
| 5 `aws_iam_role` | `aws_iam_role_policy_attachment` (todos) |
| 1 `aws_iam_policy` (`eda262-g05-consumo`) | `aws_s3_bucket_public_access_block` e as configurações de bucket (`versioning`, `server_side_encryption_configuration`), que são sub-recursos do bucket |
| 1 `aws_athena_workgroup` | `terraform_data` (não é recurso AWS) |
| 1 `aws_cloudwatch_log_group` (`eda262-g05-glue-jobs`, escolha 30) | configuração do LF da conta (feita por script, não é recurso) |

**Fora do Terraform:**
- **Backend:** o bucket `eda262-g05-tfstate` e a tabela `eda262-g05-tflock` são criados pelo `bootstrap-backend.sh`. O `default_tags` não os alcança, então o script aplica as três tags (`put-bucket-tagging` e `dynamodb tag-resource`), também quando o recurso já existir.

**Como o critério 3 confere:**
- S3, Glue (database e job) e o workgroup do Athena: pela Resource Groups Tagging API, filtrando `grupo=g05`.
- Papéis e política IAM: por `aws iam list-role-tags` e `list-policy-tags`, porque a Tagging API não é o caminho para IAM. A confirmar na etapa 4.
- A comparação é com a lista acima: falta tag num item da lista é FALHA, e recurso sem tag que não está na lista não é testado.

---

## 16. Lições da AV1

Notas da AV1: Artefato 8,25, Decisões 5,00, Apresentação 10,00, final 7,8.

| # | O que o professor apontou | Onde a Parte 2 resolve |
|---|---|---|
| 1 | O DECISOES.md é um rascunho e lista como pendentes coisas já feitas; cada escolha precisa de número medido (Decisões, 25%) | D01 a D26 (seção 9), cada uma com o número e a etapa em que ele nasce; nenhuma seção de pendências; critério 26 [L] |
| 2 | O parser lê as datas do C (mm/dd/aaaa) como dd/mm: 449 consultas trocadas e 408 antecedências negativas, alterando os valores mensais; uma checagem de faixa teria apontado | formato decidido pelo sistema (escolha 23); checagem de faixa no job raw → trusted, depois da dedup, com contagem por regra no relatório (escolha 33); critérios 8 a 11 [L]; teste local que injeta uma data do C lida no formato errado e mostra a checagem e a contagem por mês acusando (etapa 2) |
| 3 | O verifica.sh só confere se os recursos existem, e nenhuma saída foi guardada | critérios de conteúdo (6 a 19); saída gravada em `evidencias/parte-2/` (critério 24 [L]) |
| 4 | Remover o tfplan commitado, que carrega o state inteiro, e corrigir o .gitignore | feito em 28/11 no commit `6ab0ce0` do main (`git rm --cached parte-1/tfplan` e a linha `tfplan` no `.gitignore`); nada na `parte-2` grava plan dentro do repositório; critério 25 [L] |
| 5 | Apresentação em PDF com o nome padrão | etapa 4: exportar em PDF com o nome do padrão do guia (a confirmar com você na etapa 4) |
| 6 | Repositório no padrão `eda262-projeto-g05` | renomeado em 28/11 (`gh repo rename`); remote local `https://github.com/brandonhunt00/eda262-projeto-g05.git`; README e referências novas usam esse nome |

**O que foi elogiado e se mantém:**
- o cenário dos três sistemas heterogêneos, com as grafias de cada um preservadas no gerador;
- a normalização, agora em PySpark no job raw → trusted;
- a abordagem ETL;
- a análise além da consulta mínima: as secundárias 1 e 2 e a `no_show_comportamento_mensal`;
- a infraestrutura em módulo, com backend, lock, workspace e schema explícito;
- o destroy bem evidenciado, agora com o `--pos-destroy` em `evidencias/parte-2/`.

---

## 17. Regra de prioridade e ordem de corte dos extras

Vale para as etapas 2, 3 e 4: **primeiro os requisitos do guia e as lições da AV1; depois os extras.**

**Requisitos do guia, que não podem falhar:**
- três camadas em buckets próprios;
- trusted e refined em Parquet particionado;
- meta de custo por consulta declarada e cumprida;
- ingestão idempotente e backfill de ao menos uma partição;
- permissão por camada via Lake Formation;
- Terraform em módulo, com backend remoto S3 + DynamoDB e workspace;
- schema declarado no IaC, sem Crawler;
- prefixo `eda262-g05-` e as três tags em todo recurso;
- `verifica.sh` com PASSA/FALHA por critério;
- destroy sem órfão;
- sobe do zero em conta limpa;
- DECISOES.md com grão, chaves, partição, formato e custo, cada um com número medido.

**Lições da AV1, tratadas como requisito:**
- checagem de faixa nos dados;
- `verifica.sh` que confere conteúdo, com a saída em `evidencias/`;
- DECISOES.md sem pendências e coerente com o implementado;
- nenhum plan ou state versionado;
- nome do repositório no padrão.

**Extras, na ordem em que se cortam se faltar tempo:**
1. o grupo de logs próprio (escolha 30);
2. o teste manual de revogação (seção 2);
3. a exclusão da coluna `paciente_id` para a analista (escolha 5);
4. a pré-exportação (escolha 19);
5. a quarentena com motivo (escolha 25);
6. a tabela `no_show_comportamento_mensal`, porque o professor valorizou a análise além da consulta mínima;
7. **por último, o workgroup por perfil** (escolha 35): só começa quando todos os critérios [R] e [L] do `verifica.sh` estiverem em PASSA.

**Limite:** um extra que travar por mais de 30 minutos para o trabalho. Avisa-se, e propõe-se a versão mais simples. Nenhum requisito fica pela metade para terminar um extra.
