# eda262-projeto-g05 · faltas-em-clinicas

Projeto da disciplina **Engenharia de Dados (EDA262, CESAR School), Grupo 05**. Repositório
`https://github.com/brandonhunt00/eda262-projeto-g05`.

Uma rede nacional de clínicas recebe agendamentos de **três sistemas de origem heterogêneos** (A, B e C),
cada um com as próprias grafias de sexo, status, especialidade, canal, datas e valores. O projeto monta,
em Terraform, um data lake em três camadas na AWS que responde à pergunta de negócio:

> **Qual é o impacto financeiro mensal dos no-shows na rede de clínicas e como esse impacto se distribui
> por perfil demográfico dos pacientes, unidade e especialidade?**

- **Taxa de no-show** = `NO_SHOW / (REALIZADO + NO_SHOW) × 100`. Cancelados, agendados e confirmados não
  entram no denominador.
- **Impacto financeiro** = soma de `valor_consulta` das consultas com `NO_SHOW` (receita potencial não
  realizada).

As decisões, cada uma com o número medido e a origem, estão em [DECISOES.md](DECISOES.md). Todos os
números medidos estão em [parte-2/MEDICOES-PARTE-2.md](parte-2/MEDICOES-PARTE-2.md).

## Parte 2 (AV2): o que sobe

| Camada | Bucket | Database Glue | Tabelas | Formato |
|---|---|---|---|---|
| raw | `eda262-g05-lake-raw` | `eda262_g05_clinica_raw` | `sistema_a`, `sistema_b`, `sistema_c` | CSV como chegou, tudo `string`, partição `dt` (dia de chegada) |
| trusted | `eda262-g05-lake-trusted` | `eda262_g05_clinica_trusted` | `agendamentos` (1 linha = 1 agendamento) | Parquet Snappy, partição `ano`/`mes` da consulta |
| refined | `eda262-g05-lake-refined` | `eda262_g05_clinica_refined` | `no_show_mensal`, `no_show_comportamento_mensal` | Parquet Snappy, partição `ano`/`mes` |

- **Dois jobs Glue (PySpark, Glue 4.0):** `eda262-g05-raw-para-trusted` (dedup pela última chegada,
  normalização com o formato de data de cada sistema, checagem de domínio e de faixa com quarentena por
  motivo) e `eda262-g05-trusted-para-refined` (faltas anteriores do paciente e as duas agregações).
- **Lake Formation:** os três buckets das camadas registrados; três perfis assumíveis, com permissão por
  camada: `eda262-g05-engenharia` lê as três, `eda262-g05-analista` lê a trusted sem a coluna
  `paciente_id` e a refined, `eda262-g05-gestor` lê só as duas tabelas da refined.
- **Athena:** um workgroup por perfil (`eda262-g05-athena` para a engenharia, `eda262-g05-athena-analista`
  e `eda262-g05-athena-gestor`), todos com `enforce` e o mesmo teto de bytes por consulta, cada um com o
  próprio prefixo de resultados; um perfil não lê o resultado de outro.
- **Apoio:** `eda262-g05-athena-results` (resultados do Athena), `eda262-g05-pipeline` (scripts e
  relatórios dos jobs), grupo de logs `eda262-g05-glue-jobs`.
- **Schema declarado no Terraform**, com partition projection; não há Crawler.
- **Todo recurso** começa com `eda262-g05-` (databases com `eda262_g05_`) e leva as tags
  `turma=eda262`, `grupo=g05`, `projeto=engenharia-de-dados`.

```text
parte-2/
├── versions.tf, providers.tf, variables.tf, main.tf, outputs.tf   raiz: só chama os três módulos
├── backend.hcl.example, terraform.tfvars.example                  modelos (os reais ficam fora do git)
├── bootstrap-backend.sh        cria o bucket de state e a tabela de lock, só se não existirem
├── bootstrap-lakeformation.sh  acrescenta quem roda como admin do Lake Formation, sem tirar ninguém
├── modules/lake/               5 buckets, 3 databases, 6 tabelas, 3 workgroups
├── modules/pipeline/           papel dos jobs, scripts no S3, 2 jobs, grupo de logs
├── modules/governanca/         papel do LF, 3 registros, 3 perfis e as políticas de consumo, permissões,
│                               revogação do IAMAllowedPrincipals dentro do apply
├── scripts/                    pipeline_trusted.py, pipeline_refined.py e regras.py (as regras num lugar só)
├── dados/                      gerar_raw.py, conferir_raw.py, carregar-raw.sh e o gabarito relatorio-geracao.json
├── consultas/                  a pergunta de negócio e as secundárias, em SQL
├── testes/testar_regras.py     teste local da checagem de faixa, com o erro da AV1 injetado
├── rodar-job.sh                roda os dois jobs (carga completa ou backfill de um mês)
├── como.sh                     roda uma consulta no Athena como um dos três perfis
└── MEDICOES-PARTE-2.md         todos os números medidos, com a origem
verificacao/verifica.sh         aceite: PASSA ou FALHA por critério (com apoio.py)
evidencias/parte-2/             a saída de cada passo
```

## Pré-requisitos

- **Conta e região:** qualquer conta AWS, região `us-east-1`. A entrega foi executada na conta
  compartilhada da turma (o id da conta não é publicado no repositório; os scripts o leem em tempo de
  execução e o mascaram nas evidências).
- **Credencial** com permissão de administrador na conta (IAM, S3, Glue, Athena, Lake Formation,
  DynamoDB, CloudWatch Logs). Funciona com perfil comum ou com `aws login`; os scripts passam a credencial
  da sessão ao Terraform com `aws configure export-credentials`.
- **Ferramentas:** Terraform ≥ 1.6, AWS CLI v2, Python 3.10+, bash, perl e git.
- **Cerca de 150 MB livres** para a raw gerada localmente.

## Deploy, passo a passo

Todos os comandos partem da raiz do repositório.

```bash
cd parte-2

# 1. backend remoto: o bucket de state e a tabela de lock, com os nomes do backend.hcl
cp backend.hcl.example backend.hcl        # backend.hcl fica fora do git
./bootstrap-backend.sh                    # cria eda262-g05-tfstate (versionado, criptografado, sem acesso
                                          # público) e eda262-g05-tflock só se não existirem; aplica as tags

# 2. meta de custo e teto do workgroup, declarados antes de medir (DECISOES, D08 e D09)
cp terraform.tfvars.example terraform.tfvars   # o example tem 0 e falha de propósito
#    preencha: meta_custo_bytes = 524288   e   teto_workgroup_bytes = 67108864

# 3. Lake Formation: torna quem roda administrador do LF (veja "Por que o bootstrap do Lake Formation")
./bootstrap-lakeformation.sh              # grava o antes e o depois em evidencias/parte-2/

# 4. Terraform
eval "$(aws configure export-credentials --format env)"   # só se a credencial vier de `aws login`
terraform init -backend-config=backend.hcl
terraform workspace new dev               # ou: terraform workspace select dev
terraform plan                            # 63 recursos a criar
terraform apply                           # o apply já revoga IAMAllowedPrincipals nos nossos recursos
terraform plan                            # deve responder "No changes"
cd ..
```

Se o nome global `eda262-g05-tfstate` estiver ocupado em outra conta, troque o `bucket` no
`backend.hcl` por `eda262-g05-tfstate-<sufixo>`; nenhum outro arquivo muda.

### Por que o bootstrap do Lake Formation

O Lake Formation só deixa conceder permissão quem é administrador dele, e a lista de administradores é
uma configuração da **conta inteira**. Declará-la no Terraform (`aws_lakeformation_data_lake_settings`)
substituiria a lista e, no destroy, a zeraria, tirando os administradores de outros grupos da mesma conta.
Por isso ela fica fora do Terraform: `bootstrap-lakeformation.sh` lê a configuração, **acrescenta** quem
roda (se ainda não estiver), copia todos os outros campos como vieram, regrava, relê e para com erro se
qualquer coisa além desse acréscimo tiver mudado. Ele nunca remove ninguém. O administrador acrescentado
continua depois do destroy; é a exceção declarada no `verifica.sh --pos-destroy`.

## Carga, jobs e verificação

```bash
# 5. gera a raw localmente (1.000.000 de agendamentos, seed 42, cerca de 20 s) e confere com o gabarito
python3 parte-2/dados/gerar_raw.py
python3 parte-2/dados/conferir_raw.py       # 15 itens, todos PASSA

# 6. carga normal, sem o lote atrasado, e os dois jobs
parte-2/dados/carregar-raw.sh               # sobe saida/raw/ para eda262-g05-lake-raw
parte-2/rodar-job.sh                        # raw -> trusted (MESES=todos) e trusted -> refined

# 7. o lote atrasado chega e o backfill conserta só aquele mês
parte-2/dados/carregar-raw.sh atrasado      # 1 arquivo: sistema=b/dt=2026-07-15
parte-2/rodar-job.sh MESES=2026-06          # reescreve só ano=2026/mes=06 da trusted e recalcula a refined

# 8. aceite
verificacao/verifica.sh                     # completo, cerca de 30 min: roda os jobs de novo para provar
                                            # idempotência, backfill e zero divergências
verificacao/verifica.sh --rapido            # o mesmo, sem os critérios que disparam jobs
```

O `verifica.sh` imprime uma linha por critério com PASSA ou FALHA, a marca (`[R]` requisito do guia,
`[L]` lição da AV1, `[E]` extra) e a evidência com os números, e grava tudo em
`evidencias/parte-2/verifica-saida.txt`. Sai com código 0 só se todos os `[R]` e `[L]` passarem. Os nomes
vêm dos outputs do Terraform; não há account id fixo.

Uma consulta como um perfil, por exemplo a pergunta de negócio como gestor:

```bash
parte-2/como.sh gestor "$(cat parte-2/consultas/pergunta_principal.sql)"
parte-2/como.sh gestor "SELECT COUNT(*) FROM eda262_g05_clinica_trusted.agendamentos"   # RECUSADO
```

## Destroy

```bash
cd parte-2
eval "$(aws configure export-credentials --format env)"   # só se a credencial vier de `aws login`
terraform destroy                           # 63 recursos; os buckets têm force_destroy
cd ..
verificacao/verifica.sh --pos-destroy       # grava evidencias/parte-2/verifica-pos-destroy.txt
```

O `--pos-destroy` confere, por nome e por tag, que não sobrou nenhum bucket, database, job, papel,
política, workgroup, grupo de logs, localização registrada nem permissão do Lake Formation nossos, e que o
state está vazio. Ficam, como exceções declaradas, o backend (`eda262-g05-tfstate` e `eda262-g05-tflock`,
que guardam o próprio state) e o administrador do Lake Formation acrescentado pelo bootstrap. Para apagar
também o backend, depois de todos os destroys: esvazie o bucket, inclusive as versões, rode
`aws s3 rb s3://eda262-g05-tfstate` e `aws dynamodb delete-table --table-name eda262-g05-tflock`.

**Atenção:** a Parte 1 e a Parte 2 usam nomes em comum (`eda262-g05-lake-trusted`,
`eda262-g05-athena-results` e o workgroup `eda262-g05-athena`) e **não convivem na mesma conta**.
Destrua uma antes de subir a outra.

## Parte 1 (AV1)

A Parte 1 está em `parte-1/`: um módulo Terraform com um bucket trusted em CSV, o database
`eda262_g05_clinica`, a tabela `agendamentos` e o workgroup, com backend remoto e workspace `dev`. Os
dados eram gerados e normalizados localmente (`dados/gerar_agendamentos.py` e
`dados/normalizar_agendamentos.py`), as consultas estão em `consultas/` e as evidências da AV1 (capturas
do Athena e do destroy) em `evidencias/`. A stack da Parte 1 foi destruída depois da AV1. A apresentação da
AV1 é `apresentacao_AV1_EDA_G05.html`.

Os números da AV1 (14,51% de no-show e R$ 351.607,97, sobre 10.000 agendamentos) foram calculados com um
erro de leitura das datas do sistema C, que trocava dia e mês. A Parte 2 corrige o erro e usa outra massa
de dados; a explicação está no [DECISOES.md](DECISOES.md), na seção sobre a AV1.

## Laboratórios da disciplina

Os exercícios de laboratório ficam em pastas próprias na raiz e não fazem parte do que é avaliado no
projeto. O resumo de cada um, com as convenções usadas, está em [LABS.md](LABS.md).

| Pasta | Exercício | Tema |
| ----- | --------- | ---- |
| `LAB01/` | Exercício 01 (Aula 04) | Schema declarado no Glue Data Catalog, sem Crawler, em CloudFormation |
| `LAB02/` | Exercício 02 (Aula 08) | O mesmo lake do zero em Terraform, com state local |
| `LAB03/` | Exercício 03 (Aula 12) | Módulo, backend remoto S3 + DynamoDB e workspace |
| `LAB04/` | Exercício 04 (Aula 21) | Trusted em Parquet particionado, com meta de custo |
| `LAB05/` | Exercício 05 (Aula 25) | Pipeline idempotente com chave, janela de atraso e backfill |
| `LAB06/` | Exercício 06 (Aula 29) | O lake em camadas, e quem lê cada uma |
