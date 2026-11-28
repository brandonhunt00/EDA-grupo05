# Laboratórios - EDA262, Grupo 05

Os exercícios de laboratório da disciplina Engenharia de Dados (CESAR School). Cada um vive na sua pasta na raiz e foi entregue como um Pull Request próprio contra o `main`. Eles não fazem parte do que é avaliado no projeto; o projeto está descrito no [README.md](README.md).

## Convenções

- Branches: `eda-lab-NN-descricao-breve`.
- Commits: `[GP5-LABNN] Descrição do commit`.
- Entrega: PR contra `main`, com a saída do `verifica.sh` colada na descrição, incluindo a rodada `--pos-destroy`.
- Scripts `verifica.sh`: fornecidos pelo professor, nunca alterados. Qualquer divergência entre o comportamento esperado e o resultado do script é documentada em `NOTA-CRITERIO-N.md` ou no próprio `DECISOES.md`, sem tocar no script original.
- Segurança: nenhuma credencial commitada, nem `backend.hcl`, `.terraform/` ou arquivo de state. Ver o `.gitignore` para os padrões bloqueados.
- Região AWS: `us-east-1`, na conta compartilhada da turma.
- State do Terraform: nunca commitado. No LAB02 ele é local; a partir do LAB03 fica no backend remoto S3 + DynamoDB da disciplina.

## LAB01 - Exercício 01 (Aula 04): schema declarado no Glue Data Catalog

A tabela `corridas` foi declarada à mão no Glue Data Catalog, sem Crawler, em CloudFormation. `valor` ficou `double` com `use.null.for.invalid.data`, o que transformou em `null` 245 das 17.280 linhas do dia (1,42%), as que chegam com vírgula decimal; as colunas de tempo ficaram `string`, legíveis em ISO 8601 no Athena; `ignore.malformed.json` ficou ligado como decisão preventiva. Foram declaradas 3 das 30 partições, e as outras 27 ficam invisíveis ao SQL até serem catalogadas. O teto do workgroup ficou em 11.000.000 bytes: cortou a consulta larga e deixou passar a estreita, que leu 3.921.495 bytes. `LAB01/NOTA-CRITERIO-4.md` documenta um falso negativo do `verifica.sh`, porque o Athena devolve `CANCELLED`, e não `FAILED`, ao cortar a consulta pelo teto.

## LAB02 - Exercício 02 (Aula 08): o mesmo lake do zero em Terraform

O lake do LAB01 refeito do zero em Terraform, com state local. As colunas de tempo ficaram `string` porque o teste no Athena mostrou que elas trazem só a hora (`HH:MM:SS`), sem data; `valor` continuou `double`. Com 3 partições, a consulta larga lia cerca de 10,2 MB, abaixo do piso do teto de bytes, então foram registradas 4 partições não consecutivas, e a larga passou a ler 13.570.081 bytes. O teto de 12.000.000 bytes mata a larga e deixa passar a estreita (3.392.411 bytes). O mesmo falso negativo do critério 4 (`CANCELLED` em vez de `FAILED`) está documentado no fim do `LAB02/DECISOES.md`, e os critérios automáticos deram 50/65.

## LAB03 - Exercício 03 (Aula 12): módulo, backend remoto e workspace

A stack plana de 6 recursos foi refatorada em `modules/lake/`, sem mudar nome nem propriedade, e só os outputs de contrato, o provider e o backend ficaram na raiz. O estado foi movido com seis `terraform state mv`: o plan saiu de `6 to add, 6 to destroy` para `No changes`, e só então o estado foi migrado para o backend S3 (`eda-tfstate-grupo05`, lock na `eda-tflock`), de novo com `No changes`. O workspace `dev` existe vazio, e a stack ficou no `default`, para não mudar o caminho do estado. O `main.tf` do ponto de partida não passava no `terraform validate` (blocos `columns` em uma linha) e foi reescrito sem mudar nenhum atributo.

## LAB04 - Exercício 04 (Aula 21): trusted em Parquet particionado, com meta de custo

Um job Glue grava a trusted em Parquet + Snappy, partição só por `dt` e 1 arquivo por pasta: 518.400 corridas em 30 arquivos. A pergunta da madrugada dos últimos 7 dias leu 355.803 bytes, 67,9% da meta de 524.288 bytes declarada antes de medir, e deu 11.137 corridas; filtrando por `date(inicio)` em vez de `dt`, a mesma pergunta leu 12,6 vezes mais. O teto do workgroup, de 12.582.912 bytes, barrou a consulta de todas as colunas exatamente nesse valor. As partições são resolvidas por partition projection (`2026-01-01,NOW`), sem `MSCK REPAIR`. `LAB04/NOTA-CRITERIO-6.md` documenta um falso positivo do `--pos-destroy` no macOS, em que o sufixo saía vazio, e a conferência manual dos recursos.

## LAB05 - Exercício 05 (Aula 25): pipeline idempotente

O job Glue do Lab-demo 06 em Terraform, com as três decisões do grupo como argumento. Com `sobrescrever`, rodar o job de novo deixou a tabela em 518.400 linhas e a madrugada em 11.137, com os mesmos 30 arquivos. A chave `corrida_id` removeu as 17.280 duplicatas do reenvio; sem ela, a madrugada daria 12.728. A janela de 3 dias, o maior atraso medido no cru, não deixou nenhuma corrida de fora e incluiu as 1.591 da madrugada atrasada; com janela 2, a madrugada daria 9.546. O backfill `./rodar-job.sh DIAS=2026-11-12` reescreveu só aquela pasta, e a tabela continuou com 518.400 linhas. Critérios automáticos 70/70 e destroy limpo.

## LAB06 - Exercício 06 (Aula 29): o lake em camadas, e quem lê cada uma

As três camadas (raw, trusted e refined) em Terraform, com o Lake Formation decidindo quem lê o quê. A Prefeitura recebeu SELECT só na tabela `madrugada_bairro`, e não no database inteiro: leu 11.137 corridas, foi recusada na trusted, na raw e no S3 direto, e uma tabela nova criada na refined ficou invisível para ela. A analista lê a trusted sem `passageiro_id` e `motorista_id`: 9 das 11 colunas, `count(bairro)` = 518.400 e as duas colunas de id recusadas. O contrato da refined está no catálogo, com descrição de 183 caracteres, dono, atualização e comentário em toda coluna. A política de consumo do ponto de partida impedia toda consulta (`s3:GetBucketLocation` preso a uma condição `s3:prefix`) e foi corrigida, como documentado no `LAB06/DECISOES.md`. Critérios automáticos 70/70 e destroy limpo.
