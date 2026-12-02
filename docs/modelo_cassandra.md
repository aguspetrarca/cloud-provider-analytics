# Modelo de Cassandra y AstraDB

**Cloud Provider Analytics · Entrega final · 2 de diciembre de 2026**

El notebook `06` carga cinco marts de Gold en el keyspace `finops`. En la ejecución validada, el nombre de cada tabla se construye con `prueba_final_` y el nombre del mart. Las ventanas, métricas y posiciones de ranking se calculan en Spark antes de publicar los datos.

## Modelo según las consultas

| Mart Gold / sufijo de la tabla | Clave de partición | Columnas de clustering, en orden | Consulta que resuelve | Filas conciliadas |
|---|---|---|---|---:|
| `org_daily_usage_by_service` | `org_id` | `event_date`, `service` | Una organización y un rango inclusivo de fechas. Devuelve el desglose por día y servicio con costos y solicitudes. | 11.050 |
| `org_service_cost_rank_14d` | `org_id`, `fecha_corte` | `posicion` | Una organización y un corte. Ordena por `posicion ASC` y aplica `LIMIT 5` para el ejemplo. | 262 |
| `support_daily_30d` | `fecha_corte` | `event_date` | Lee los 30 días de un corte en orden cronológico, con críticos y tasa de incumplimiento de SLA. | 30 |
| `revenue_by_org_month` | `org_id` | `month` | Recupera la facturación de una organización ordenada por mes, incluidos créditos, impuestos y FX. | 240 |
| `genai_tokens_by_org_date` | `org_id` | `event_date` | Usa la clave completa para recuperar los tokens y el costo asociado en un día. | 848 |

Las cinco consultas especifican todos los componentes de la clave de partición. Las condiciones por fecha y el orden se apoyan en las columnas de clustering. Ninguna de las cinco consultas de entrega usa `ALLOW FILTERING`.

## Esquema CQL por tabla

| Tabla de prueba | Clave primaria en CQL | Campos de datos |
|---|---|---|
| `prueba_final_org_daily_usage_by_service` | `PRIMARY KEY (org_id, event_date, service)` | `org_id`, `service` son `text` y `event_date` es `date`. `total_events`, `negative_cost_events`, `incomplete_usage_events` son `bigint`. `total_cost_usd` es `decimal`. `requests`, `carbon_kg` son `double`. |
| `prueba_final_org_service_cost_rank_14d` | `PRIMARY KEY ((org_id, fecha_corte), posicion)` | `org_id`, `service` son `text`, `fecha_corte` es `date`, `posicion` es `int` y `costo_usd` es `decimal`. |
| `prueba_final_support_daily_30d` | `PRIMARY KEY (fecha_corte, event_date)` | `fecha_corte`, `event_date` son `date`. `tickets_totales`, `tickets_criticos`, `sla_evaluables`, `sla_incumplidos` son `bigint`. `sla_breach_rate` es `double` y expresa una proporción. |
| `prueba_final_revenue_by_org_month` | `PRIMARY KEY (org_id, month)` | `org_id`, `moneda_origen` son `text` y `month` es `date`. `facturas`, `facturas_con_total`, `facturas_sin_total` son `bigint`. `fx_aplicado`, `creditos_aplicados_usd`, `impuestos_aplicados_usd`, `facturacion_conocida_usd` son `decimal`. |
| `prueba_final_genai_tokens_by_org_date` | `PRIMARY KEY (org_id, event_date)` | `org_id` es `text` y `event_date` es `date`. `genai_tokens`, `eventos_con_tokens` son `bigint`. `costo_asociado_usd` es `decimal`. |

## Carga y conciliación

1. El `06` lee los Parquet de prueba y confirma que los nombres de destino estén disponibles en `finops` antes de escribir. Usa `ASTRA_DB_TOKEN` desde los Secretos de Colab y el Secure Connect Bundle desde el entorno de ejecución.
2. Crea las tablas y carga las filas mediante inserciones preparadas. Convierte `total_cost_usd` del mart diario a `decimal(20,4)` y `fx_aplicado` a `decimal(20,8)` antes de transferirlos.
3. La validación relee Gold, comprueba sus claves y obtiene las particiones de AstraDB. Compara el conjunto de particiones, detecta claves faltantes o sobrantes y coteja cada columna. Para punto flotante usa tolerancias relativa de `1e-12` y absoluta de `1e-9`. Se conciliaron **12.430 filas**.

Los `INSERT` actualizan filas existentes cuando coincide la clave primaria. Si cambia la composición del mart, las claves que dejaron de existir en Gold requieren una estrategia de reemplazo o limpieza. La prueba del proyecto arranca con tablas de destino nuevas. Las ventanas de ranking y soporte se identifican por su fecha de corte y reflejan el histórico disponible en Gold.

## Consultas y evidencia

- [Notebook de creación, carga y conciliación](../notebooks/06_cassandra_serving_2.ipynb)
- [Cinco consultas CQL reproducibles](../consultas_finops.cql)
- [Resultados observados en AstraDB](../evidence/evidencia_consultas_finops.md)
- [Definición de las métricas](diccionario_datos.md)
