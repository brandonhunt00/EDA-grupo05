-- A mesma pergunta de negócio sobre a raw (comparação de camadas, D06 e D09): normaliza, deduplica
-- pela última chegada e aplica as regras da quarentena em SQL. Lê a raw inteira em CSV; o teto do
-- workgroup (teto_workgroup_bytes = 67108864) deve cortá-la, e o corte é a prova do teto.
WITH u AS (
  SELECT appointment_id AS id, 'a' AS s, dt, "$path" AS arq, appointment_date AS dc, created_at AS da, birth_date AS nasc, status AS st, price AS v
  FROM eda262_g05_clinica_raw.sistema_a
  UNION ALL
  SELECT id_agendamento, 'b', dt, "$path", dt_consulta, dt_marcacao, nascimento, situacao, valor
  FROM eda262_g05_clinica_raw.sistema_b
  UNION ALL
  SELECT booking, 'c', dt, "$path", visit_date, booked_on, dob, visit_status, amount
  FROM eda262_g05_clinica_raw.sistema_c
), vencedora AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY id ORDER BY dt DESC, element_at(split(arq, '/'), -1) DESC) AS n FROM u
), norm AS (
  SELECT
    CASE s WHEN 'a' THEN TRY(date_parse(dc, '%Y-%m-%d')) WHEN 'b' THEN COALESCE(TRY(date_parse(dc, '%d/%m/%Y')), TRY(date_parse(dc, '%d-%m-%Y'))) ELSE TRY(date_parse(dc, '%m/%d/%Y')) END AS dc,
    CASE s WHEN 'a' THEN TRY(date_parse(nasc, '%Y-%m-%d')) WHEN 'b' THEN COALESCE(TRY(date_parse(nasc, '%d/%m/%Y')), TRY(date_parse(nasc, '%d-%m-%Y'))) ELSE TRY(date_parse(nasc, '%m/%d/%Y')) END AS nasc,
    CASE upper(replace(trim(st), ' ', '_'))
      WHEN 'NO_SHOW' THEN 'NO_SHOW' WHEN 'NO-SHOW' THEN 'NO_SHOW' WHEN 'FALTOU' THEN 'NO_SHOW' WHEN 'AUSENTE' THEN 'NO_SHOW'
      WHEN 'REALIZADO' THEN 'REALIZADO' WHEN 'DONE' THEN 'REALIZADO' WHEN 'ATENDIDO' THEN 'REALIZADO'
      WHEN 'CANCELADO' THEN 'OUTRO' WHEN 'CANCELLED' THEN 'OUTRO' WHEN 'AGENDADO' THEN 'OUTRO' WHEN 'SCHEDULED' THEN 'OUTRO'
      WHEN 'CONFIRMADO' THEN 'OUTRO' WHEN 'CONFIRMED' THEN 'OUTRO' END AS st,
    TRY_CAST(CASE WHEN strpos(replace(replace(v, 'R$', ''), ' ', ''), ',') > 0 AND strpos(replace(replace(v, 'R$', ''), ' ', ''), '.') > 0
                  THEN replace(replace(replace(replace(v, 'R$', ''), ' ', ''), '.', ''), ',', '.')
                  ELSE replace(replace(replace(v, 'R$', ''), ' ', ''), ',', '.') END AS DECIMAL(10, 2)) AS v
  FROM vencedora WHERE n = 1
)
SELECT date_format(dc, '%Y') AS ano, date_format(dc, '%m') AS mes,
       COUNT_IF(st IN ('REALIZADO', 'NO_SHOW')) AS consultas,
       COUNT_IF(st = 'NO_SHOW') AS no_shows,
       ROUND(100.0 * COUNT_IF(st = 'NO_SHOW') / COUNT_IF(st IN ('REALIZADO', 'NO_SHOW')), 2) AS taxa_no_show_pct,
       SUM(CASE WHEN st = 'NO_SHOW' THEN v END) AS impacto_financeiro
FROM norm
WHERE dc IS NOT NULL AND nasc IS NOT NULL AND st IS NOT NULL AND v IS NOT NULL AND nasc <= dc
GROUP BY 1, 2
ORDER BY 1, 2
