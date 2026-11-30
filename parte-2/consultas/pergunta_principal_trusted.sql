-- A mesma pergunta de negócio, calculada sobre a trusted (comparação de camadas, D06).
SELECT ano, mes,
       COUNT_IF(status IN ('REALIZADO', 'NO_SHOW'))                 AS consultas,
       COUNT_IF(status = 'NO_SHOW')                                 AS no_shows,
       ROUND(100.0 * COUNT_IF(status = 'NO_SHOW') / COUNT_IF(status IN ('REALIZADO', 'NO_SHOW')), 2) AS taxa_no_show_pct,
       SUM(CASE WHEN status = 'NO_SHOW' THEN valor_consulta END)    AS impacto_financeiro
FROM eda262_g05_clinica_trusted.agendamentos
GROUP BY ano, mes
ORDER BY ano, mes
