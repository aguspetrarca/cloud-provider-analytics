# Diccionario de datos

**Cloud Provider Analytics · Entrega final · 2 de diciembre de 2026**

El grano indica qué representa una fila. Los tipos de Bronze siguen los esquemas de PySpark de los notebooks `02` y `03`. Para las métricas derivadas se indica el tipo lógico y la unidad. Los tipos CQL y las claves físicas están en el [modelo de Cassandra](modelo_cassandra.md).

## Landing y Bronze

Landing conserva los CSV y JSONL originales. En Bronze, las cinco tablas agregan `ingest_ts` (`timestamp` de ingesta) y `source_file` (`string` con la ruta del archivo original).

| Origen → tabla Bronze | Grano y clave de control | Campos tipados y significado |
|---|---|---|
| `customers_orgs.csv` → `customers_orgs` | Organización, `org_id` | `org_id`, `org_name`, `industry`, `hq_region`, `plan_tier`, `sales_rep`, `lifecycle_stage`, `marketing_source` (`string`). `is_enterprise` (`boolean`), `signup_date` (`date`), `nps_score` (`double`, NPS agregado). |
| `users.csv` → `users` | Usuario, `user_id` | `user_id`, `org_id`, `email`, `role` (`string`). `active` (`boolean`), `created_at`, `last_login` (`date`). Un `last_login` nulo se conserva. |
| `billing_monthly.csv` → `billing_monthly` | Factura, `invoice_id` | `invoice_id`, `org_id`, `currency` (`string`). `month` (`date`, primer día del mes). `subtotal`, `credits`, `taxes` (`decimal(18,2)`, moneda de origen), `exchange_rate_to_usd` (`decimal(18,8)`, tasa de origen a USD). |
| `support_tickets.csv` → `support_tickets` | Ticket, `ticket_id` | `ticket_id`, `org_id`, `category`, `severity` (`string`). `created_at`, `resolved_at` (`date`), `csat` (`double`), `sla_breached` (`boolean`). `created_month` (`string`, `yyyy-MM`) se deriva de `created_at`. |
| `usage_events_stream/*.jsonl` → `usage_events_reprocesado` | Evento, `event_id` | `event_id`, `org_id`, `resource_id`, `service`, `region`, `metric`, `unit`, `value_raw` (`string`). `timestamp` (`timestamp` del evento), `schema_version` (`int`), `value` (`double` convertido desde `value_raw`), `cost_usd_increment` (`double`, USD), `carbon_kg` (`double`, kg) y `genai_tokens` (`double` en la lectura). |

`carbon_kg` y `genai_tokens` se incorporan al esquema v2. La ausencia de una medición se representa con `null`. La deduplicación de streaming usa `event_id` y su ventana de estado depende del tiempo del evento.

## Silver y cuarentena

Silver conserva los campos de Bronze. Esta tabla describe los cambios del `04`. `silver_processed_ts` y `quarantine_ts` son timestamps del procesamiento y del envío a revisión, respectivamente.

| Salida | Filas | Transformaciones y campos nuevos |
|---|---:|---|
| `silver/customers_orgs` | 79 | Filtra valores de `nps_score` fuera de [−100, 100] y conserva nulos. |
| `silver/users` | 800 | Agrega `silver_processed_ts` y conserva nulos de `last_login`. |
| `silver/billing_monthly` | 240 | Agrega `requires_review` (`boolean`, subtotal negativo) y `silver_processed_ts`. |
| `silver/support_tickets` | 1.000 | Normaliza `severity`. Agrega `es_critico` (`boolean`, severidad `critical`), `csat_valido` (`double`, rango [1, 5]) y `csat_fuera_de_rango` (`boolean`, valor informado e inválido). |
| `silver/usage_events` | 43.200 | Agrega `event_date` (`date`), `motivo_calidad` (`string`), `silver_processed_ts` y atributos de Bronze `org_name`, `industry`, `hq_region`, `plan_tier` (`string`). Agrega los indicadores y la métrica que se describen abajo. |
| `quarantine/customers_orgs` | 1 | Conserva el registro de la organización con NPS 101, `quality_error` (`string`) y `quarantine_ts`. |
| `quarantine/usage_events` | 2.244 | Conserva los eventos observados con `motivo_calidad` y `quarantine_ts`. Una fila puede tener más de un motivo. |

| Campo de eventos Silver | Tipo y regla |
|---|---|
| `event_date` | `date` derivado de `timestamp`. |
| `motivo_calidad` | `string` que reúne los motivos detectados. Queda vacío si ninguno aplica. |
| `missing_usage_data` | `boolean`. Vale verdadero si falta `value` o `unit`. |
| `negative_cost_flag` | `boolean`. Identifica costos menores a 0 USD. |
| `cost_anomaly_flag` | `boolean`. Identifica costos menores a −0,01 USD. |
| `missing_genai_tokens` | `boolean`. Identifica eventos GenAI de esquema v2 sin tokens informados. |
| `requests` | `double`, cantidad. Toma `value` si la métrica es `requests` y la unidad es `count`. Queda `null` en los demás casos. |

## Gold

Las claves siguientes indican el grano de los Parquet de Gold. `month`, `event_date` y `fecha_corte` son fechas. Los conteos usan enteros largos y `posicion` es un entero. Las tasas se expresan como proporciones. Un agregado de mediciones faltantes puede dar `null`.

| Mart | Grano | Filas | Campos de negocio |
|---|---|---:|---|
| `org_daily_usage_by_service` | Organización, día y servicio | 11.050 | `total_events`, `total_cost_usd`, `requests`, `carbon_kg`, `negative_cost_events`, `incomplete_usage_events`. Los costos incluyen eventos negativos y se redondean a cuatro decimales. |
| `org_cost_summary` | Organización | 80 | `total_cost_usd`, `total_events`, `negative_cost_events`, `incomplete_usage_events`. Incluye `org_name`, `industry`, `hq_region`, `plan_tier` de Bronze. |
| `revenue_by_org_month` | Organización y mes | 240 | `facturas`, `facturas_con_total`, `facturas_sin_total`, `moneda_origen`, `fx_aplicado`, `creditos_aplicados_usd`, `impuestos_aplicados_usd`, `facturacion_conocida_usd`. |
| `org_monthly_billing` | Organización y mes | 240 | `invoice_count`, `subtotal_usd`, `taxes_usd`, `known_credits_usd`, `known_total_billed_usd`, `missing_credits_count`, `usd_exchange_rate_flags`, `invoices_requires_review`. |
| `org_monthly_finops_comparison` | Organización y mes de uso | 160 | Métricas de `org_monthly_billing` más `usage_cost_usd`, `usage_events`, `negative_cost_events`, `incomplete_usage_events`, `subtotal_minus_usage_usd`, `billing_data_missing`, `billing_quality_flag`, `difference_category`. |
| `tickets_by_org_date` | Organización, día y severidad | 984 | `tickets`, `sla_evaluables`, `sla_incumplidos`, `csat_validos`, `csat_promedio`, `sla_breach_rate`. El día corresponde a `created_at`. |
| `support_daily_30d` | Fecha de corte y día calendario | 30 | `tickets_totales`, `tickets_criticos`, `sla_evaluables`, `sla_incumplidos`, `sla_breach_rate`. El corte del dataset es 2025-08-31. |
| `org_service_cost_rank_14d` | Organización, servicio y fecha de corte | 262 | `costo_usd` acumulado y `posicion`. Orden descendente de costo y desempate por nombre de servicio ascendente. |
| `genai_tokens_by_org_date` | Organización y día | 848 | `genai_tokens` enteros, `costo_asociado_usd` decimal y `eventos_con_tokens`. Incluye eventos del servicio `genai` v2 con tokens informados y validados como enteros no negativos. |
| `cost_anomaly_mart` | Organización, día y servicio | 11.050 | `total_cost_usd`, `dias_con_historial`, `costo_referencia_usd`, `mad_usd`, `score_anomalia`, `es_anomalia`, `estado_evaluacion`. |

### Definiciones de métricas

- **Costos y facturación.** El costo de uso suma `cost_usd_increment`. El total calculable por factura es `(subtotal − credits + taxes) × FX`, redondeado a cuatro decimales. Para USD, FX aplicado es 1. Si falta el crédito o el cálculo queda incompleto, el total queda `null`. El mart `revenue_by_org_month` suma créditos e impuestos de las facturas con total calculable y muestra moneda o FX cuando su valor es único y corresponde al grupo. La comparación mensual calcula `subtotal_usd − usage_cost_usd` y marca problemas de calidad de la facturación.
- **Soporte.** `sla_breach_rate = sla_incumplidos / sla_evaluables`, con tasa nula cuando no hay SLA evaluables. `csat_promedio` promedia solo mediciones válidas. El mart de 30 días agrega un calendario completo con cero en los conteos de días sin tickets.
- **Anomalías de costo.** Para cada organización y servicio, se toma la mediana de costos registrados en los 28 días calendario previos y la mediana de las desviaciones absolutas respecto de esa referencia (`mad_usd`). Con al menos siete días observados y MAD distinto de cero, el score es `0,67448975 × (costo − referencia) / MAD`. Hay alerta si su valor absoluto supera `3,5`. El estado distingue también historial insuficiente, costo faltante y MAD cero. La prueba obtuvo 330 alertas y 1.834 filas con historial insuficiente.

Los esquemas y transformaciones se pueden reproducir con los notebooks de [Batch Bronze](../notebooks/02_batch_bronze.ipynb), [Streaming Bronze](../notebooks/03_streaming_bronze.ipynb), [Silver](../notebooks/04_silver_transformaciones.ipynb) y [Gold](../notebooks/05_gold_finops.ipynb).
