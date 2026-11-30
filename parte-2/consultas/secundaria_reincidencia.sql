-- Secundária 1: taxa de no-show por faixa de reincidência (faltas anteriores do paciente).
SELECT faixa_reincidencia, SUM(total_consultas) AS consultas, SUM(total_no_shows) AS no_shows,
       ROUND(100.0 * SUM(total_no_shows) / SUM(total_consultas), 2) AS taxa_no_show_pct
FROM eda262_g05_clinica_refined.no_show_comportamento_mensal
GROUP BY faixa_reincidencia ORDER BY faixa_reincidencia
