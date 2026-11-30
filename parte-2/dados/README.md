# parte-2/dados - a camada raw da Parte 2

Gera, confere e carrega a raw do projeto (cenário e gabarito no `DECISOES.md`; números em `parte-2/MEDICOES-PARTE-2.md`). Tudo local até o passo 3; a carga precisa do `terraform apply` de `parte-2/`.

| Arquivo | O que é | Versionado |
|---|---|---|
| `gerar_raw.py` | gera 1.000.000 de agendamentos (01/12/2025 a 30/11/2026) e a raw no layout do S3, com os problemas plantados, e grava o gabarito | sim |
| `conferir_raw.py` | relê o disco com a regra do pipeline (última chegada vence, validação depois da dedup) e confere o gabarito | sim |
| `relatorio-geracao.json` | o gabarito: o que o pipeline precisa recuperar | sim |
| `carregar-raw.sh` | sobe a raw para `eda262-g05-lake-raw` em dois modos | sim |
| `saida/` | os CSVs gerados (cerca de 146 MB) | não (`.gitignore`) |

## 1. Gerar

```bash
python3 parte-2/dados/gerar_raw.py
```

Leva cerca de 20 s e 40 MB de memória. Os defaults são os que geraram o gabarito (`relatorio-geracao.json`), e todos podem ser trocados na linha de comando (`python3 parte-2/dados/gerar_raw.py --help`):

| Parâmetro | Default |
|---|---|
| `--agendamentos`, `--inicio`, `--fim`, `--seed` | 1.000.000, 2025-12-01, 2026-11-30, 42 |
| `--pct-pre-exportacao`, `--pct-invalidas` | 0,10 e 0,005 |
| `--reenvio-sistema`, `--reenvio-dt`, `--reenvio-destino` | c, 2026-03-10, o dia seguinte |
| `--lote-sistema`, `--lote-unidade`, `--lote-mes`, `--lote-dt` | b, U003, 2026-06, 2026-07-15 |

A saída fica assim:

```text
saida/raw/agendamentos/sistema=<a|b|c>/dt=<dia de chegada>/parte-0001.csv
saida/raw/agendamentos/sistema=c/dt=2026-03-11/parte-0002-reenvio.csv      o reenvio
saida/atrasado/agendamentos/sistema=b/dt=2026-07-15/parte-0002-atrasado.csv o lote atrasado, separado
```

**O que cada sistema grava.** As colunas e as grafias são as da Parte 1. O formato de data é propriedade do sistema:

| Sistema | Formato de data |
|---|---|
| A | `yyyy-MM-dd` |
| B | `dd/MM/yyyy` ou `dd-MM-yyyy` |
| C | `MM/dd/yyyy`, em todas as datas, inclusive nascimento |

**Chegada.** O status final de cada agendamento chega em `dt = data_consulta + 1`.

**Problemas plantados:**
- **Pré-exportação:** 10% dos agendamentos chegam também em `dt = data_agendamento`, com `AGENDADO` ou `CONFIRMADO`. Isso é sempre antes do status final.
- **Reenvio:** o arquivo do sistema C de `dt=2026-03-10` chega de novo em `dt=2026-03-11`, byte a byte.
- **Lote atrasado:** os agendamentos do sistema B, unidade U003, com consulta em junho de 2026, ficam fora da carga normal, inclusive as pré-exportações. O status final deles chega num único arquivo em `dt=2026-07-15`.
- **Inválidas:** 0,5% dos agendamentos têm, na versão final, um de três motivos: `data_invalida` (data de consulta impossível no formato do sistema), `valor_invalido` ou `status_desconhecido`. Nenhuma fica no recorte do lote nem no arquivo reenviado.

O script para com erro se `linhas na raw ≠ agendamentos distintos + reenvios + pré-exportações`. Ele imprime o `sha256` da saída inteira: a mesma seed dá o mesmo hash.

## 2. Conferir

```bash
python3 parte-2/dados/conferir_raw.py
```

Imprime PASSA/FALHA por item e sai com código 1 se algo falhar. Confere:
- o fechamento;
- as duplicatas iguais e diferentes;
- a quarentena por motivo;
- trusted + quarentena = distintos;
- o status final;
- o lote numa única partição de mês;
- as datas do C;
- a antecedência zero;
- a taxa crescendo com a reincidência;
- os picos de julho e dezembro.

## 3. Conferir que a geração é determinística

```bash
python3 parte-2/dados/gerar_raw.py | grep sha256_saida
python3 parte-2/dados/gerar_raw.py --saida /tmp/raw2/saida --relatorio /tmp/raw2/relatorio.json | grep sha256_saida
cmp parte-2/dados/relatorio-geracao.json /tmp/raw2/relatorio.json && echo "relatório idêntico"
```

Os dois hashes precisam ser iguais.

## 4. Carregar (precisa do `terraform apply` de `parte-2/`)

```bash
parte-2/dados/carregar-raw.sh            # carga normal: tudo menos o lote; apaga agendamentos/ antes
parte-2/dados/carregar-raw.sh atrasado   # só o lote atrasado, depois da primeira carga
```

O bucket vem de `terraform -chdir=parte-2 output -raw bucket_raw`. Antes de subir, o script confere que as linhas no disco são as que o gabarito espera para o modo.

A ordem no projeto é:
1. `carregar-raw.sh`;
2. `rodar-job.sh`;
3. `carregar-raw.sh atrasado`;
4. `rodar-job.sh MESES=2026-06`.

Rodar a carga normal de novo depois do lote apaga o lote e volta ao estado "antes do lote".

## Números da geração com os defaults (seed 42)

| Item | Valor |
|---|---|
| Linhas na raw | 1.101.161 = 1.000.000 distintos + 774 reenvios + 100.387 pré-exportações |
| Arquivos, bytes | 1.276 arquivos, 146.145.286 bytes |
| Dias de chegada | 2025-10-02 a 2026-12-01 (mais amplo que o das consultas) |
| Duplicatas | 101.161: 1.870 com conteúdo igual e 99.291 com conteúdo diferente; 9 regressões de status causadas pelo reenvio |
| Quarentena | 4.993: 1.642 `data_invalida`, 1.672 `valor_invalido`, 1.629 `status_desconhecido` (plantadas; 530 delas tinham uma pré-exportação válida) e 50 `idade_implausivel` (não plantadas: consulta antes do nascimento, achadas pela checagem de faixa) |
| Trusted esperada | 995.007 linhas |
| Lote atrasado | 2.731 linhas; `ano=2026/mes=06` passa de 79.036 para 81.767 |
| Pergunta principal | 826.791 consultas com resultado conhecido, 109.873 no-shows (13,29%), R$ 31.459.799,07 |

O detalhe completo está em `relatorio-geracao.json`.
