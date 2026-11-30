-- Pergunta de negócio (PLANO-PARTE-2.md, seção 8): impacto financeiro mensal dos no-shows.
-- Taxa = NO_SHOW / (REALIZADO + NO_SHOW); impacto = soma do valor das consultas NO_SHOW.
-- Lê só a refined: a meta (meta_custo_bytes = 524288) vale para esta consulta.
SELECT ano, mes,
       SUM(total_consultas)                                         AS consultas,
       SUM(total_no_shows)                                          AS no_shows,
       ROUND(100.0 * SUM(total_no_shows) / SUM(total_consultas), 2) AS taxa_no_show_pct,
       SUM(impacto_financeiro)                                      AS impacto_financeiro
FROM eda262_g05_clinica_refined.no_show_mensal
GROUP BY ano, mes
ORDER BY ano, mes
