-- Secundária 1, segunda metade: concentração das faltas por paciente. Só a engenharia roda
-- (lê paciente_id na trusted); o resultado vira número no DECISOES, nunca tabela (LGPD, art. 6º, III).
WITH f AS (
  SELECT paciente_id, COUNT(*) AS faltas
  FROM eda262_g05_clinica_trusted.agendamentos WHERE status = 'NO_SHOW' GROUP BY paciente_id
), r AS (
  SELECT faltas,
         SUM(faltas) OVER (ORDER BY faltas DESC, paciente_id ROWS UNBOUNDED PRECEDING) AS acum,
         ROW_NUMBER() OVER (ORDER BY faltas DESC, paciente_id) AS i,
         COUNT(*) OVER () AS n, SUM(faltas) OVER () AS total
  FROM f
)
SELECT MAX(n) AS pacientes_com_falta, MAX(total) AS faltas,
       ROUND(100.0 * MIN(CASE WHEN acum >= 0.5 * total THEN i END) / MAX(n), 4) AS pct_pacientes_para_50pct,
       ROUND(100.0 * MIN(CASE WHEN acum >= 0.8 * total THEN i END) / MAX(n), 4) AS pct_pacientes_para_80pct,
       ROUND(100.0 * SUM(CASE WHEN i <= n / 10 THEN faltas END) / MAX(total), 4) AS pct_faltas_nos_10pct_mais_faltosos
FROM r
