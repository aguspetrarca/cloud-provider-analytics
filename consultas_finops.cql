-- Cloud Provider Analytics | Entrega final
-- Ejecutar en la consola CQL de la base AstraDB usada por el notebook 06.
-- Requiere las cinco tablas finops.prueba_final_* cargadas desde Gold.
-- Contiene cinco consultas de lectura. Las fechas y organizaciones son
-- ejemplos del dataset utilizado en la prueba final.

-- 1. Costo y solicitudes por día y servicio para una organización.
-- Partición: org_id. Orden dentro de la partición: event_date, service.
-- El rango inclusivo de event_date devuelve 18 filas de ejemplo.
SELECT org_id, event_date, service, total_events, total_cost_usd,
       requests, carbon_kg
FROM finops.prueba_final_org_daily_usage_by_service
WHERE org_id = 'org_om5igqpk'
  AND event_date >= '2025-08-10'
  AND event_date <= '2025-08-16';

-- 2. Top 5 servicios por costo acumulado durante los últimos 14 días.
-- Partición: (org_id, fecha_corte). Orden: posicion.
-- Gold calcula el ranking del 18 al 31 de agosto. CQL lee las primeras 5 posiciones.
SELECT posicion, service, costo_usd
FROM finops.prueba_final_org_service_cost_rank_14d
WHERE org_id = 'org_53lc58dr'
  AND fecha_corte = '2025-08-31'
ORDER BY posicion ASC
LIMIT 5;

-- 3. Tickets críticos y tasa diaria de incumplimiento de SLA en 30 días.
-- Partición: fecha_corte. Orden: event_date. Devuelve los 30 días del corte.
-- sla_breach_rate es una proporción. Multiplicar por 100 para mostrar el porcentaje.
SELECT event_date, tickets_totales, tickets_criticos, sla_evaluables,
       sla_incumplidos, sla_breach_rate
FROM finops.prueba_final_support_daily_30d
WHERE fecha_corte = '2025-08-31'
ORDER BY event_date ASC;

-- 4. Facturación mensual por organización, créditos, impuestos y FX.
-- Partición: org_id. Orden: month. El ejemplo devuelve 3 meses.
-- Un total nulo indica que no fue calculable con los datos disponibles.
SELECT month, facturas, facturas_con_total, facturas_sin_total,
       moneda_origen, fx_aplicado, creditos_aplicados_usd,
       impuestos_aplicados_usd, facturacion_conocida_usd
FROM finops.prueba_final_revenue_by_org_month
WHERE org_id = 'org_0lvsnujz'
ORDER BY month ASC;

-- 5. Tokens GenAI y costo asociado de una organización en un día.
-- Partición: org_id. Orden: event_date. La clave completa devuelve hasta una fila.
SELECT genai_tokens, costo_asociado_usd, eventos_con_tokens
FROM finops.prueba_final_genai_tokens_by_org_date
WHERE org_id = 'org_253j2d54'
  AND event_date = '2025-07-20';
