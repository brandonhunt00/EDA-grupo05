# DECISOES.md · eda262-projeto-g05 (faltas-em-clinicas)

Decisões do Grupo 05 nas Partes 1 (AV1) e 2 (AV2). Cada decisão traz a **escolha**, **por quê**, **o que
aceitamos perder** e o **número medido, com a origem**. Os números vêm de
[parte-2/MEDICOES-PARTE-2.md](parte-2/MEDICOES-PARTE-2.md), que aponta para o arquivo de
`evidencias/parte-2/` ou o `QueryExecutionId` do Athena; os marcados **gabarito** vêm de
`parte-2/dados/relatorio-geracao.json`. A coluna **Dono** diz quem do grupo responde por cada decisão.

## Cenário, pergunta e regra da taxa

- **Cenário:** uma rede nacional de clínicas (10 unidades, 5 especialidades) recebe os agendamentos de
  três sistemas de origem heterogêneos. Cada sistema grava sexo, status, especialidade, canal, datas e
  valores do seu jeito: o A em inglês e `yyyy-MM-dd`, o B em português e `dd/MM/yyyy` ou `dd-MM-yyyy`, o
  C em inglês e `MM/dd/yyyy`. Os dados são sintéticos (1.000.000 de agendamentos, seed 42).
- **Pergunta:** qual é o impacto financeiro mensal dos no-shows na rede e como ele se distribui por perfil
  demográfico dos pacientes, unidade e especialidade?
- **Taxa de no-show** = `NO_SHOW / (REALIZADO + NO_SHOW) × 100`. Cancelados, agendados e confirmados não
  entram no denominador, porque não são consultas com resultado.
- **Impacto financeiro** = soma de `valor_consulta` das consultas `NO_SHOW` (receita potencial não
  realizada, não prejuízo contábil).

## Resultado da pergunta de negócio e das secundárias

| Pergunta | Resultado | Bytes lidos | Origem |
|---|---|---|---|
| Impacto mensal (refined, gestor) | 826.791 consultas, 109.873 no-shows, **13,29%**, **R$ 31.459.799,07** em 12 meses | 60.262 (meta 524.288) | `pergunta-negocio.txt`, `9231ed5a…` |
| Picos | julho de 2026, 16,70% (R$ 3.488.680,89); dezembro de 2025, 16,34% (R$ 3.413.332,37); o mês mais baixo é janeiro de 2026, 12,26% | 60.262 | `secundarias.txt`, `a9fec415…` |
| Quem mais falta: faltas anteriores do paciente | 0: 12,83%; 1: 14,75%; 2: 17,35%; 3+: 19,83% | 10.711 | `secundarias.txt`, `ffda3c45…` |
| Canal | APP 14,48%; os outros entre 12,82% e 12,97% | 11.054 | `secundarias.txt`, `5ab7a042…` |
| Antecedência | 31+ dias: 15,04%; as outras faixas entre 12,91% e 13,05% | 11.111 | `secundarias.txt`, `2b7d118f…` |
| Perfil | maior taxa em 22-30 masculino, 18,60% | 66.206 | `secundarias.txt`, `7cae17f6…` |
| Especialidade | maior impacto em Neurologia, R$ 8.168.295,00 (13,30%) | 64.494 | `secundarias.txt`, `c8b49ac5…` |
| Concentração (engenharia, trusted) | 35,86% dos 85.654 pacientes com falta somam 50% das faltas; os 10% mais faltosos somam 19,68% | 6.119.060 | `secundarias.txt`, `f98c1f1d…` |

Leitura: a taxa é quase a mesma em todas as especialidades e unidades; o que separa os pacientes é o
histórico de faltas, o canal APP, a antecedência longa e os meses de julho e dezembro. Os dados são
sintéticos: isso mostra associação no gerador, não causa em pacientes reais.

## Por que os números mudaram em relação à AV1

A AV1 publicou 14,51% de no-show e R$ 351.607,97 sobre 10.000 agendamentos. A AV2 dá 13,29% e
R$ 31.459.799,07 sobre 1.000.000. Duas coisas mudaram:

1. **Outra massa de dados.** O gerador da Parte 2 (`parte-2/dados/gerar_raw.py`) gera 100 vezes mais
   agendamentos, em um ano fechado (01/12/2025 a 30/11/2026), com reenvio, pré-exportação, lote atrasado e
   linhas inválidas plantados, e um gabarito que fecha conta por conta.
2. **O erro de datas da AV1 foi corrigido.** O `parse_date` da Parte 1 tentava `dd/MM/yyyy` antes de
   `MM/dd/yyyy`, e lia as datas do sistema C com dia e mês trocados sempre que o dia era até 12. Nos CSVs
   do main isso atingia 1.122 das 2.460 linhas do C (449 na data da consulta), gerava 408 antecedências
   negativas e jogava 255 consultas em 31/12 (`parte-2/MEDICOES-PARTE-2.md`, seção 10). Os valores mensais da AV1
   estão errados por isso. O professor apontou que uma checagem de faixa teria pego o erro; a Parte 2
   tem essa checagem (D25 e índice abaixo).

## Índice das decisões

| # | Decisão | Número principal | Dono |
|---|---|---|---|
| **D01** | **Grão e chave** da trusted e da refined | trusted = 995.007 linhas = 995.007 `agendamento_id` distintos | Lucca Gomes |
| **D02** | **Chave de dedup:** vence a última chegada | 101.161 duplicatas removidas, 99.291 de conteúdo diferente, 9 regressões aceitas | Isabela Spinelli |
| D03 | Formato de data decidido pelo sistema | a regra antiga trocaria 179.612 linhas do C (90.086 mudariam de mês) | Isabela Spinelli |
| D04 | Quarentena depois da dedup, sem voltar para a pré-exportação | 4.943 plantadas, 530 pré-exportações válidas perdidas | Isabela Spinelli |
| **D05** | **Partição** `ano`/`mes` da consulta, com projection | 12 partições, 1 arquivo cada; backfill regrava 1 de 12 | Maria Luísa Arruda |
| **D06** | **Formato** Parquet + Snappy na trusted e na refined | raw 146.145.286 bytes → trusted 19.786.028 (13,5%) | Roberto Almeida |
| D07 | Grão e colunas da `no_show_mensal` | 7.200 linhas, 97.951 bytes, 12 de 12 meses reconciliados | Lucca Gomes |
| **D08** | **Custo:** meta da pergunta de negócio | 60.262 bytes lidos, 11,49% da meta de 524.288 | Brandon Hunt |
| D09 | Teto do workgroup | 67.108.864 bytes; a pergunta na raw foi cortada nesse valor | Brandon Hunt |
| D10 | Escrita idempotente (sobrescrita dinâmica de partição) | 2 runs: linhas, distintos e checksum iguais nas 12 partições | Maria Luísa Arruda |
| D11 | Faltas anteriores calculadas no job da refined | backfill × recomputação total: 0 divergências | Lucca Gomes |
| D12 | Backfill de 2026-06 com o lote atrasado | 79.036 → 81.767 (+2.731); as outras 11 partições com o mesmo ETag | Maria Luísa Arruda |
| D13 | Gestor só nas tabelas nomeadas da refined | trusted e raw recusadas; S3 direto recusado | Gabriel Reis |
| D14 | Analista sem `paciente_id` | `SELECT paciente_id` recusado; `SELECT *` responde sem a coluna | Gabriel Reis |
| D15 | Um bucket por camada, registrado no Lake Formation | 3 localizações; `aws s3 ls` recusado para os três perfis | Gabriel Reis |
| D16 | Faixas de antecedência e de reincidência; corte de dia da semana e turno | 12,83% → 19,83% pela reincidência; dia da semana entre 13,10% e 13,38% | Lucca Gomes |
| D17 | Concentração de faltas medida uma vez, como engenharia | 35,86% dos pacientes com falta somam 50% das faltas | Roberto Almeida |
| D18 | Bytes das secundárias | 10.711 a 11.111 bytes cada | Roberto Almeida |
| D19 | Administrador do Lake Formation fora do Terraform | admins 0 → 1; nenhum outro campo mudou | Brandon Hunt |
| D20 | `IAMAllowedPrincipals` revogado dentro do apply | 0 permissões nos 3 databases e 6 tabelas | Brandon Hunt |
| D21 | Custo total da execução | 0,82 DPU-hora de Glue, cerca de US$ 0,36 a US$ 0,44 por DPU-hora | Roberto Almeida |
| D22 | Recursos que não aceitam tag | 38 dos 63 recursos do Terraform não aceitam; os outros 25, mais o backend, têm as três tags | Gabriel Reis |
| D23 | Quarentena em Parquet, sem tabela no catálogo | 4.993 linhas, 1 arquivo, 197.353 bytes | Isabela Spinelli |
| D24 | Raw com dias de chegada mais amplos que as consultas | `dt` de 2025-10-02 a 2026-12-01 | Maria Luísa Arruda |
| **D25** | **Checagem de faixa e o achado das 57 linhas** | 12 regras; 50 `idade_implausivel` achadas sem terem sido plantadas | Isabela Spinelli |
| D26 | Um workgroup e um prefixo de resultados por perfil (o furo do LAB06, corrigido como extra) | o gestor é recusado ao baixar o resultado da engenharia e ao usar o workgroup dela | Brandon Hunt |

## Decisões obrigatórias: grão, chaves, partição, formato e custo

### D01 · Grão e chave

- **Escolha:**
  - **trusted** `eda262_g05_clinica_trusted.agendamentos`: 1 linha = 1 agendamento de consulta, chave
    `agendamento_id`;
  - **refined** `no_show_mensal`: 1 linha = unidade × especialidade × faixa etária × sexo × mês;
  - **refined** `no_show_comportamento_mensal`: 1 linha = canal × faixa de antecedência × faixa de
    reincidência × mês.

  A refined só tem agregados (`total_consultas`, `total_no_shows`, `impacto_financeiro`), sem nenhuma
  coluna por paciente.
- **Por quê:** o agendamento é o evento que gera a falta e o valor; a refined tem o grão da pergunta
  (mês × perfil × unidade × especialidade) e é o que o gestor lê.
- **O que aceitamos perder:** a refined não responde perguntas por paciente; quem precisa disso é a
  engenharia, na trusted (D17).
- **Número:**
  - trusted com `count(*)` = `count(DISTINCT agendamento_id)`: 995.007 = 995.007 com o lote e 992.276 =
    992.276 antes dele, iguais ao gabarito (`lake-formation.txt` `3684bc3e…`; `trusted-athena.txt`
    `af40d08d…`; critério 7);
  - `no_show_mensal` tem 7.200 linhas (= 10 × 5 × 6 × 2 × 12) e `no_show_comportamento_mensal` 1.075;
  - nenhuma coluna `paciente_id`, `agendamento_id` ou `profissional_id` na refined (critério 14).

### D02 · Chave de dedup: vence a última chegada

- **Escolha:** `row_number()` por `agendamento_id`, ordenado por `dt` (dia de chegada) decrescente e
  nome do arquivo decrescente. A versão mais recente vence.
- **Por quê:** um agendamento chega mais de uma vez:
  - a pré-exportação, `AGENDADO` ou `CONFIRMADO`, no dia da marcação;
  - o status final, no dia seguinte à consulta;
  - às vezes um reenvio do arquivo inteiro.

  A última chegada é o status mais novo.
- **O que aceitamos perder:** um reenvio tardio de um arquivo velho regride o status. São **9 regressões**
  (**gabarito**): pré-exportações de antecedência 0 que chegam no arquivo reenviado no mesmo dia do status
  final e ganham pelo nome do arquivo.
- **Número:** 101.161 duplicatas removidas, 99.291 com conteúdo diferente, iguais ao gabarito
  (`carga-jobs.txt`, run `jr_f796c33b…`).

### D05 · Partição `ano`/`mes` da data da consulta, com partition projection

- **Escolha:**
  - **Partição:** trusted e refined particionadas por `ano`/`mes` da `data_consulta`
    (`s3://…/agendamentos/ano=AAAA/mes=MM/`), um arquivo por partição (`repartition("ano","mes")`).
  - **Projection:** declarada no Terraform, `enum` (`ano` 2025,2026; `mes` 01..12), sem `MSCK` nem Crawler.
  - **Raw:** particionada pelo dia de chegada `dt`, com projection `date`.
- **Por quê:** a pergunta é mensal e o backfill é por mês; com a partição, o backfill regrava só o mês que
  mudou (D12). A projection dispensa registrar partições.
- **O que aceitamos perder:**
  - a projection `enum` é fechada: um ano fora de 2025-2026 fica invisível ao Athena sem erro, e ampliar o
    intervalo é mudar o Terraform;
  - `enum` em vez de `integer` foi escolhido porque as pastas são `mes=01`, com dois dígitos e como
    string.
- **Número:**
  - 12 partições (2025-12 a 2026-11), 1 arquivo Parquet por pasta, de 1,5 MB a 1,7 MB (critério 12;
    `objetos-carga.txt`);
  - o backfill regravou 1 de 12 partições e as outras 11 ficaram com o mesmo ETag (`backfill.txt`);
  - filtrar um mês pela partição leu 293.057 bytes, e pela `data_consulta` 293.777 (`comparacoes.txt`
    `3d6374ae…`, `fa9753f9…`), com o mesmo resultado (84.172 linhas, 12.166 no-shows). Aqui a diferença de
    leitura é pequena, porque o Parquet guarda mínimo e máximo de cada coluna e o Athena pula os arquivos
    dos outros meses. O ganho principal da partição está na escrita do backfill, não na leitura.

### D06 · Formato: Parquet + Snappy

- **Escolha:**
  - a raw fica como chegou: CSV, tudo `string`, `OpenCSVSerde`;
  - trusted e refined em Parquet comprimido com Snappy, com tipos (`date`, `decimal(10,2)`, `int`).
- **Por quê:** o Athena cobra por byte lido. O Parquet é colunar, então uma consulta lê só as colunas que
  usa.
- **O que aceitamos perder:** os arquivos deixam de ser legíveis num editor de texto; a raw continua em CSV
  para auditoria.
- **Número:**
  - **Tamanho:** a raw tem 146.145.286 bytes e a trusted 19.786.028 (13,5%).
  - **A mesma pergunta de negócio, nas três camadas:**
    - na refined, 60.262 bytes;
    - na trusted, 3.554.006, com o mesmo resultado nos 12 meses;
    - na raw, todas as colunas em CSV, a consulta foi cortada pelo teto, com 67.108.864 bytes lidos.

  Origem: `comparacoes.txt` (`bf2c710a…`, `1f5df514…`, `4e79bed1…`).

### D08 · Custo: meta da pergunta de negócio

- **Escolha:** `meta_custo_bytes = 524288`, declarada em 28/11/2026 às 16:25 (-03), **antes de qualquer
  medição**, e não alterada depois. É uma variável obrigatória do Terraform, com validação.
  - Origem: a `no_show_mensal` tem no máximo 7.200 linhas; a cerca de 40 bytes por linha, isso dá perto
    de 300 KB, e 512 KiB deixa folga.
- **Por quê:** o guia pede uma meta por consulta declarada e cumprida. A refined pequena, com um arquivo
  por mês e só as colunas da pergunta, é o desenho que a cumpre.
- **O que aceitamos perder:** a refined não responde nada fora do seu grão; uma pergunta nova pode pedir
  uma tabela nova.
- **Número:** a pergunta (`parte-2/consultas/pergunta_principal.sql`), como gestor, leu **60.262 bytes =
  11,49% da meta**, com folga de 464.026 bytes (`pergunta-negocio.txt`, `9231ed5a…`; critério 15).
  - **Custo:** a US$ 5/TB, os bytes lidos custam US$ 0,000000274; o Athena fatura no mínimo 10 MB por
    consulta, então cada execução custa **US$ 0,0000477**.

## Demais decisões

### D03 · Formato de data decidido pelo sistema de origem

- **Escolha:** cada sistema tem o seu formato:
  - A: `yyyy-MM-dd`;
  - B: `dd/MM/yyyy` ou `dd-MM-yyyy`;
  - C: `MM/dd/yyyy`, em todas as datas, inclusive a de nascimento.

  Com `spark.sql.legacy.timeParserPolicy = CORRECTED`, uma data impossível (`02/30/2026`) vira nula e vai
  para a quarentena.
- **Por quê:** é a correção do erro da AV1. Tentar formatos em sequência troca dia e mês sem avisar.
- **O que aceitamos perder:** um sistema que mude de formato sem aviso manda as linhas para a quarentena
  (`data_invalida`), em vez de ser "adivinhado".
- **Número:** o job mede quantas linhas do C a regra antiga trocaria: **179.612 das 248.336** linhas do C
  na trusted, e em **90.086** a troca seria na data da consulta, o que muda o mês (`carga-jobs.txt`,
  `sistema_c_regra_antiga`; igual ao gabarito). Na AV1 eram 1.122 das 2.460 linhas e 449 consultas.

### D04 · Quarentena com motivo, validação depois da dedup

- **Escolha:** a validação roda sobre a versão vencedora. Se ela é inválida, o agendamento vai para a
  quarentena e **não volta** para uma pré-exportação válida.
- **Por quê:** voltar para a pré-exportação poria na trusted um status velho (`AGENDADO`) como se fosse o
  atual.
- **O que aceitamos perder:** 530 agendamentos tinham uma pré-exportação válida e saem da trusted
  (**gabarito**). Eles deixam de contar como consulta, e o histórico desses pacientes perde o registro.
- **Número:** motivos plantados: 1.642 `data_invalida`, 1.672 `valor_invalido` e 1.629
  `status_desconhecido`, iguais ao gabarito (critério 10).

### D07 · Grão e colunas da `no_show_mensal`

- **Escolha:**
  - colunas: `unidade_id`, `especialidade`, `faixa_etaria`, `sexo`, `total_consultas` (`bigint`),
    `total_no_shows` (`bigint`) e `impacto_financeiro` (`decimal(14,2)`);
  - só REALIZADO + NO_SHOW entram.
- **Por quê:** são as dimensões da pergunta, e nada mais.
- **O que aceitamos perder:** a refined não tem cancelados nem a taxa por canal; o canal fica na
  `no_show_comportamento_mensal`.
- **Número:** 7.200 linhas em 12 arquivos, 97.951 bytes. A soma de no-shows e de impacto bate com a trusted
  em 12 de 12 meses (critério 13).

### D09 · Teto do workgroup

- **Escolha:** `teto_workgroup_bytes = 67108864` (64 MiB), com `enforce_workgroup_configuration`, declarado
  com a meta. Fica abaixo da raw inteira (146.145.286 bytes) e acima da trusted em Parquet.
- **Por quê:** é o freio para uma consulta descuidada na raw.
- **O que aceitamos perder:** uma consulta legítima sobre a raw inteira não roda. Para contar a raw, conta-se
  sistema por sistema: o maior, o A, tem cerca de 57 MB.
- **Número:** a pergunta de negócio escrita sobre a raw foi cortada com 67.108.864 bytes lidos, "Bytes
  scanned limit was exceeded" (`comparacoes.txt`, `4e79bed1…`; critério 16).

### D10 · Escrita idempotente

- **Escolha:**
  - `spark.sql.sources.partitionOverwriteMode = dynamic`: cada run substitui só as partições que grava;
  - o job da trusted lê a raw inteira, deduplica e só então filtra pelos meses pedidos (`--MESES`);
  - não há job bookmark.
- **Por quê:** rodar de novo, ou rodar depois de uma falha, dá o mesmo resultado, sem duplicar.
- **O que aceitamos perder:**
  - todo run lê a raw inteira, cerca de 3 a 4 min por run do job da trusted;
  - cada run regrava o arquivo, então o ETag muda mesmo sem mudar o conteúdo.
- **Número:** dois runs seguidos com a mesma raw (`idempotencia.txt`):
  - **Contagens:** 992.276 linhas e distintos nos dois.
  - **Checksum:** o checksum de todas as colunas é igual nas 12 partições.
  - **Arquivos:** 12 na trusted e 24 na refined, com os mesmos bytes.
  - **ETag:** diferente nas 12 partições, pelo motivo acima. Por isso a prova é pelo conteúdo.

### D11 · Faltas anteriores calculadas no job da refined

- **Escolha:**
  - `no_shows_anteriores` não fica na trusted. O job da refined lê a trusted inteira e conta, por
    paciente, os `NO_SHOW` estritamente anteriores na ordem `(data_consulta, hora_consulta,
    agendamento_id)`;
  - daí sai a faixa de reincidência (0, 1, 2, 3+).
- **Por quê:** guardar o histórico na trusted acoplaria o backfill de um mês aos meses seguintes.
- **O que aceitamos perder:** o job da refined sempre lê a trusted inteira (74 s a 92 s por run). Depois de
  um backfill, a reincidência dos meses seguintes pode mudar, e isso é o correto.
- **Número:** a refined depois do backfill é igual à de uma recomputação total nas duas tabelas (linhas,
  somas e checksum): **0 divergências** (`backfill.txt`; critério 19).

### D12 · Backfill de 2026-06 com o lote atrasado

- **Escolha:** o lote do sistema B (unidade U003, consultas de junho de 2026) chega depois, num único
  arquivo `sistema=b/dt=2026-07-15`. `rodar-job.sh MESES=2026-06` reescreve só essa partição da trusted e
  recalcula a refined. Não há janela de atraso.
- **Por quê:** é o caso real do "arquivo que chegou atrasado", e prova que o backfill conserta exatamente
  um mês.
- **O que aceitamos perder:** quem roda precisa saber o mês a reprocessar.
- **Número:** em `ano=2026/mes=06`, **79.036 → 81.767** (+2.731, o lote; **gabarito** 79.036 → 81.767).
  - **Outras partições:** as 11 ficaram com o mesmo ETag.
  - **Backfill repetido:** não mudou linhas nem checksum.

  Origem: `backfill.txt`; critério 18.

### D13 · Gestor só nas tabelas nomeadas da refined

- **Escolha:** o papel `eda262-g05-gestor` tem `DESCRIBE` no database da refined e `SELECT` nas duas
  tabelas pelo nome, e nada na trusted nem na raw.
- **Por quê:** o gestor precisa dos agregados, não de dado por paciente (LGPD, art. 6º, III, necessidade).
- **O que aceitamos perder:** uma tabela nova na refined exige um grant novo no Terraform.
- **Número:**
  - o gestor leu a refined (826.791 consultas, 109.873 no-shows);
  - a trusted e a raw foram recusadas com "Insufficient Lake Formation permission(s): Required Describe";
  - `aws s3 ls` na refined foi recusado (AccessDenied).

  Origem: `lake-formation.txt`; critério 21.

### D14 · Analista sem `paciente_id`

- **Escolha:** a analista recebe `SELECT` na trusted por `table_with_columns`, com `paciente_id` excluído,
  e `SELECT` nas duas tabelas da refined.
- **Por quê:**
  - o `paciente_id` é um pseudônimo de dado de saúde (dado sensível, LGPD, art. 5º, II, e art. 11;
    pseudonimização, art. 13, § 4º);
  - a análise por agendamento não precisa dele.
- **O que aceitamos perder:** a analista não mede concentração por paciente. Isso é medido uma vez pela
  engenharia, e só o número sai (D17).
- **Número:**
  - `SELECT paciente_id` foi recusado ("COLUMN_NOT_FOUND … not authorized");
  - `SELECT *` responde, sem a coluna;
  - a trusted respondeu 995.007 linhas e a raw foi recusada.

  Origem: `lake-formation.txt`; critério 22 e extra E3.

### D15 · Um bucket por camada, registrado no Lake Formation

- **Escolha:** `eda262-g05-lake-raw`, `-lake-trusted` e `-lake-refined`, registrados inteiros no Lake
  Formation com o papel `eda262-g05-lf`.
  - **Perfis:** os três não têm nenhuma permissão S3 nas camadas; leem pelo Athena, com a credencial
    temporária que o Lake Formation entrega.
  - **Jobs:** a role dos jobs lê e grava direto no S3 e não recebe grant do Lake Formation, como no LAB06.
- **Por quê:** a permissão por camada fica no Lake Formation e não depende de política de bucket.
- **O que aceitamos perder:** a role dos jobs passa por fora do Lake Formation e poderia, por exemplo, o
  job da trusted escrever na refined. Isso fica registrado.
- **Número:** 3 localizações registradas; `aws s3 ls` recusado para gestor, analista e engenharia
  (`lake-formation.txt`).

### D16 · Faixas de antecedência e de reincidência; corte de dia da semana e turno

- **Escolha:**
  - antecedência: 0, 1-3, 4-7, 8-14, 15-30, 31+ dias;
  - reincidência: 0, 1, 2, 3+ faltas anteriores;
  - dia da semana e turno ficaram fora da refined.
- **Por quê:** a regra que gera o no-show tem efeito de canal, antecedência e histórico, mas não de dia da
  semana nem de turno. Não se planta um efeito só para ter um slide.
- **O que aceitamos perder:** a pergunta "que dia falta mais" não é respondida.
- **Número:**
  - reincidência de 12,83% a 19,83%; antecedência 31+ com 15,04% (`secundarias.txt`);
  - na primeira geração, o dia da semana ficou entre 13,10% e 13,38%, e o turno em 13,23% (manhã) e
    13,33% (tarde) (`parte-2/MEDICOES-PARTE-2.md`, seção 10).

### D17 · Concentração de faltas por paciente, medida uma vez

- **Escolha:** a concentração é medida uma vez, como engenharia, na trusted
  (`parte-2/consultas/concentracao_faltas.sql`), e vira número aqui. Não vira tabela.
- **Por quê:** é a única pergunta que precisa do `paciente_id`.
- **O que aceitamos perder:** a concentração não é acompanhada mês a mês.
- **Número:** 85.654 pacientes com falta. 35,86% deles somam 50% das faltas, e 74,35% somam 80%; os 10%
  mais faltosos têm 19,68% das faltas, igual ao gabarito (`secundarias.txt`, `f98c1f1d…`,
  6.119.060 bytes).

### D18 · Bytes das perguntas secundárias

- **Escolha:** as secundárias leem a `no_show_comportamento_mensal`, de 40.235 bytes.
- **Por quê:** é o mesmo desenho da meta, uma tabela pequena por pergunta.
- **O que aceitamos perder:** nada além do grão da tabela.
- **Número:** reincidência 10.711 bytes, canal 11.054, antecedência 11.111 (`secundarias.txt`).

### D19 · Administrador do Lake Formation fora do Terraform

- **Escolha:** não há `aws_lakeformation_data_lake_settings` no Terraform. `parte-2/bootstrap-lakeformation.sh`
  acrescenta quem roda à lista de administradores, copia o resto como veio, relê e para com erro se algo
  além disso mudou.
- **Por quê:** a configuração é da conta inteira. Declará-la no Terraform substituiria a lista dos outros
  grupos e a zeraria no destroy.
- **O que aceitamos perder:** o administrador acrescentado fica depois do destroy (exceção declarada no
  `--pos-destroy`); e, se outro grupo regravar a configuração, quem roda pode sair da lista. O
  `verifica.sh` avisa quando isso acontece.
- **Número:** `DataLakeAdmins` 0 → 1, e nenhum outro campo mudou (`lf-settings-antes-…json`,
  `lf-settings-depois-…json`).

### D20 · `IAMAllowedPrincipals` revogado dentro do apply

- **Escolha:** um `terraform_data` com `local-exec` lista e revoga as permissões de `IAM_ALLOWED_PRINCIPALS`
  nos 3 databases e nas 6 tabelas. O gatilho são só os ids desses recursos, então o plan normal fica
  limpo.
- **Por quê:** numa conta limpa, o padrão da AWS dá `ALL` a `IAMAllowedPrincipals` em todo database e
  tabela novos. Isso anularia a exclusão de coluna da analista.
- **O que aceitamos perder:**
  - o provider 5.100.0 não expressa um `create_table_default_permission` vazio (o bloco só vai para a API
    com pelo menos um item), por isso tudo vai no `terraform_data`;
  - um grant recolocado à mão depois do apply não é revogado por um apply comum. O plan comum acusa
    diferença (código 2), porque o provider passa a ler de outro jeito duas permissões da tabela, a
    `table_with_columns` da analista e o SELECT da engenharia, e propõe recriá-las; mas recriá-las não tira
    o grant. Quem pega o grant são os critérios 20 e 27, e a correção é
    `terraform apply -replace=module.governanca.terraform_data.revoga_iam_allowed`;
  - numa conta limpa, uma tabela criada depois, fora do Terraform, herda o padrão do database.
- **Número:** 0 permissões de `IAM_ALLOWED_PRINCIPALS` nos nossos 9 recursos (`apply.txt`; critério 20).
  Nesta conta, o padrão já estava vazio, então o apply registrou "nada a revogar".
  - **Teste manual** (`teste-iam-allowed.txt`):
    1. Concedemos `ALL` a `IAM_ALLOWED_PRINCIPALS` só em `trusted.agendamentos`. A analista passou a ler
       `paciente_id` (`cf245637…`): é o furo.
    2. O plan comum acusou 2 permissões a recriar.
    3. O `apply -replace` revogou o grant ("revogado (ALL)").
    4. A analista voltou a ser recusada (`b7b09b09…`), e o plan voltou a `No changes`.

### D21 · Custo total da execução

- **Escolha:** jobs com 2 workers G.1X, timeout de 20 min e sem retry.
- **Por quê:** 1 milhão de linhas cabe com folga em 2 workers.
- **O que aceitamos perder:** cada run leva de 3 a 4 min, mais o tempo de partida do Glue.
- **Número:**
  - **Glue:** os 11 runs até a medição de 29/11, antes do `verifica.sh` (um falhou na primeira
    tentativa), somaram 2.962 DPU-segundos = 0,82 DPU-hora, cerca de US$ 0,36 a US$ 0,44 por DPU-hora
    (`aws glue get-job-runs`, 29/11);
  - **Athena:** cada consulta de medição custa no mínimo US$ 0,0000477.

### D22 · Recursos que não aceitam tag

- **Escolha:** o `default_tags` do provider põe as três tags em todo recurso que aceita tag. O
  `bootstrap-backend.sh` faz o mesmo no bucket de state e na tabela de lock.
- **Por quê:** é o requisito do guia.
- **O que aceitamos perder:** 38 dos 63 recursos do Terraform não aceitam tag e ficam fora do critério 3:
  - 6 tabelas Glue, 3 registros e 17 permissões do Lake Formation;
  - 2 políticas inline, 4 anexos de política, 5 public access blocks;
  - o `terraform_data`.
- **Número:** 27 de 27 recursos da lista explícita com as três tags (critério 3):
  - 5 buckets de camada e de apoio, mais o de state;
  - 3 scripts, 3 databases, 2 jobs;
  - 5 papéis, 3 políticas de consumo, 3 workgroups, o grupo de logs e a tabela de lock.

### D23 · Quarentena em Parquet, sem tabela no catálogo

- **Escolha:** o job grava as linhas inválidas, com o motivo, em `s3://eda262-g05-lake-trusted/quarentena/`,
  só quando roda com `MESES=todos`.
- **Por quê:** manter 6 tabelas, sem grant nem critério novo.
- **O que aceitamos perder:** a quarentena não é consultável pelo Athena; quem investiga uma linha lê o
  Parquet como engenharia.
- **Número:** 4.993 linhas num arquivo de 197.353 bytes; trusted + quarentena = distintos (995.007 + 4.993 =
  1.000.000) (extra E2).

### D24 · Raw com dias de chegada mais amplos que as consultas

- **Escolha:** a projection `dt` da raw vai de 2025-10-01 a 2026-12-01.
- **Por quê:** a pré-exportação de uma consulta de dezembro de 2025 marcada com 60 dias chega em outubro de
  2025, e o status final de 30/11/2026 chega em 01/12/2026.
- **O que aceitamos perder:** nada. Um intervalo menor faria o Athena ignorar, sem erro, essas linhas.
- **Número:** `dt` de 2025-10-02 a 2026-12-01 na raw, contra consultas de 2025-12-01 a 2026-11-30
  (**gabarito**). A contagem da raw pelo Athena dá 1.101.161, igual ao gabarito (critério 6).

### D25 · Checagem de faixa e o achado das 57 linhas

- **Escolha:** no job raw → trusted, depois da dedup, toda linha passa por 12 regras de domínio e de
  faixa, na ordem abaixo. A primeira violada é o motivo da quarentena, e o relatório do job traz a
  contagem de **todas**, inclusive as que dão zero.
  - domínio e formato: `data_invalida`, `valor_invalido`, `status_desconhecido`, `sexo_desconhecido`,
    `canal_desconhecido`, `especialidade_desconhecida`, `unidade_desconhecida`;
  - faixa: `antecedencia_negativa`, `marcacao_posterior_a_consulta`, `consulta_fora_do_periodo`,
    `valor_fora_da_faixa` e `idade_implausivel`.

  O `verifica.sh` repete a checagem na trusted e compara a contagem por ano e mês com o gabarito. As
  regras ficam num lugar só (`parte-2/scripts/regras.py`), usado pelo job e pelo teste local.
- **Por quê:** é a lição da AV1. O erro de datas do sistema C passou porque nada conferia se a antecedência
  era negativa ou se o mês batia.
- **O que aceitamos perder:** uma linha com um único campo fora da faixa sai inteira da trusted.
- **Número:**
  - **Contagem por regra:** o gerador plantou só as três primeiras. As outras 9 regras deram 0, exceto
    `idade_implausivel`, que deu **50** (critério 10).
  - **O achado:** 57 linhas da raw, 50 agendamentos depois da dedup, têm a consulta **antes do nascimento
    do paciente**. Exemplo: `A0000256`, nascido em 14/12/2025, consulta em 01/12/2025.
    - A causa está no gerador: ele sorteia a data de nascimento a partir de 31/12/2026, então um paciente
      de 1 ano pode ter nascido depois de uma consulta de dezembro de 2025.
    - Ninguém plantou isso: a checagem achou um defeito real.
  - **Decisão sobre o achado:** a raw não foi regenerada (o `sha256` continua `c7a2f872…a3facc`). O gabarito
    passou a contar essas linhas como `idade_implausivel`: quarentena 4.993, trusted 995.007.
  - **Na trusted:** 0 violações em cada regra (critério 9), e a contagem por mês é igual ao gabarito nos
    12 meses (critério 11).
  - **Com o erro da AV1 injetado no teste local** (`teste-regras-local.txt`):
    - a mesma checagem acusa 60.605 antecedências negativas e 9.866 consultas fora do período;
    - a contagem por mês diverge nos 12 meses.

### D26 · Um workgroup e um prefixo de resultados por perfil

- **O problema (o desenho do LAB06):** com um workgroup só e um prefixo de resultados para os três perfis,
  a política de consumo dava a todos leitura nesse prefixo. Um perfil conseguia baixar pelo S3 o CSV de
  resultado de outro: o gestor poderia ler o resultado de uma consulta da engenharia com `paciente_id`,
  que é dado de saúde (LGPD, art. 46, segurança). O LAB06 tem o mesmo desenho e o mesmo furo. A Parte 2
  subiu primeiro assim, com a limitação declarada.
- **Escolha (o último extra da ordem de prioridade, feito depois de todos os critérios de requisito em
  PASSA):**
  - três workgroups, `eda262-g05-athena` (engenharia), `eda262-g05-athena-analista` e
    `eda262-g05-athena-gestor`, todos com o mesmo teto e `enforce`;
  - cada um grava em `s3://eda262-g05-athena-results/resultados/<perfil>/`;
  - uma política de consumo por perfil (`eda262-g05-consumo-<perfil>`), restrita ao próprio workgroup e
    ao próprio prefixo.
- **Por quê:** o mínimo privilégio vale também para o resultado da consulta, não só para a tabela.
- **O que aceitamos perder:** três workgroups para manter em vez de um. O teto continua igual nos três,
  conferido pelo critério 16.
- **Número:** o gestor foi recusado ao baixar pelo S3 o resultado de uma consulta da engenharia
  (`resultados/engenharia/<id>.csv`) e ao usar o workgroup `eda262-g05-athena` (extra E6 do
  `verifica.sh`).

## Parte 1 (AV1)

| Decisão da AV1 | Número | O que a Parte 2 mudou |
|---|---|---|
| Trusted única em CSV, normalizada localmente, 1 bucket | 10.000 linhas; consulta principal com 729,61 KB lidos | raw, trusted e refined em buckets próprios; normalização num job Glue (D03, D06, D15) |
| Grão: 1 linha = 1 agendamento, chave `agendamento_id` | 10.000 agendamentos | mantido (D01); a dedup passa a ser pela última chegada (D02) |
| Schema declarado no Terraform, sem Crawler; módulo, backend S3 + DynamoDB, workspace `dev` | 8 recursos criados e destruídos | mantido; 63 recursos em 3 módulos |
| Teto do workgroup sem medição que o justificasse | 117.455.962 bytes | meta e teto declarados com origem antes de medir (D08, D09) |
| `parse_date` tentando formatos em sequência | 1.122 linhas do C com data trocada, 449 consultas, 408 antecedências negativas | formato por sistema e checagem de faixa (D03, D25) |

## Limitações declaradas

- **A quarentena não é consultável pelo Athena** (D23).
- **Revogação do `IAMAllowedPrincipals`:**
  - não é refeita por um apply comum depois de um grant manual; é preciso o `-replace`;
  - não alcança tabelas criadas fora do Terraform (D20);
  - o caminho da tabela foi exercitado no teste manual; o do database, não, porque o padrão da conta já
    estava vazio.
- **A role dos jobs passa por fora do Lake Formation** (D15).
- **O administrador do Lake Formation acrescentado fica depois do destroy** (D19).
- **Os grupos de log do próprio Glue continuam:** o job grava o log contínuo em `eda262-g05-glue-jobs`, mas
  o Glue também escreve a saída do driver em `/aws-glue/jobs/output` e `/aws-glue/jobs/error`. Esses grupos
  são criados pelo serviço, compartilhados pela conta e ficam depois do destroy.
- **A projection `enum` só enxerga 2025 e 2026** (D05).
- **Regressões aceitas:** as 9 regressões de status pelo reenvio e os 530 agendamentos que saem da trusted
  (D02, D04).
- **Dados sintéticos:** os padrões mostram associação no gerador, não causa.
