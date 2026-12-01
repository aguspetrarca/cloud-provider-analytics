# Evidencia de consultas FinOps en AstraDB

Cloud Provider Analytics · Entrega final · 1 de diciembre de 2026

Se ejecutaron en Colab las cinco consultas preparadas del notebook `06` contra las tablas `finops.prueba_final_*`, pobladas con el Gold de prueba del `05`. El archivo `consultas_finops.cql` contiene las mismas consultas con los parámetros de esta ejecución escritos como literales para reproducir las salidas en la consola CQL. [Notebook 06 de prueba](https://colab.research.google.com/drive/1vJNI_OLEK1tZWrPDT2oBL9Foees-RI4L)

## 1. Costo y solicitudes diarios por organización y servicio

Para `org_om5igqpk`, del `2025-08-10` al `2025-08-16` inclusive, AstraDB devolvió **18 filas**. Estas son las tres primeras.

| Fecha | Servicio | Eventos | Costo (USD) | Solicitudes | Carbono (kg) |
|---|---|---:|---:|---:|---:|
| 2025-08-10 | analytics | 6 | 36,4824 | 514 | 0,108965 |
| 2025-08-10 | compute | 3 | 21,6950 | 255 | 0,052603 |
| 2025-08-11 | analytics | 3 | 9,0890 | 109 | 0,025641 |

`org_id` localiza la partición. Cassandra recorre el intervalo sobre `event_date` y devuelve los servicios de cada día.

## 2. Top 5 servicios por costo en 14 días

Para `org_53lc58dr`, del `2025-08-18` al `2025-08-31`, las cinco posiciones coincidieron con Gold.

| Posición | Servicio | Costo (USD) |
|---:|---|---:|
| 1 | analytics | 282,0746 |
| 2 | genai | 271,2743 |
| 3 | compute | 237,4770 |
| 4 | database | 182,7793 |
| 5 | storage | 36,2660 |

La partición `(org_id, fecha_corte)` contiene un ranking ya calculado en Gold. `posicion` permite leer las primeras cinco filas en orden.

## 3. Tickets críticos y tasa de incumplimiento de SLA en 30 días

Para el corte `2025-08-31`, AstraDB devolvió **30 días** del `2025-08-02` al `2025-08-31`. La comparación de la serie con Gold dio `True`. La suma de las filas de AstraDB dio 246 tickets, 17 críticos, 246 SLA evaluables y 30 incumplimientos.

| Fecha | Tickets | Críticos | SLA evaluables | Incumplimientos | Tasa (%) |
|---|---:|---:|---:|---:|---:|
| 2025-08-02 | 6 | 1 | 6 | 1 | 16,67 |
| 2025-08-03 | 12 | 0 | 12 | 0 | 0,00 |
| 2025-08-31 | 9 | 1 | 9 | 2 | 22,22 |

`fecha_corte` localiza la ventana precomputada de 30 días. Dentro de la partición, `event_date` ordena la serie. La consola devuelve la tasa como proporción y el notebook la muestra como porcentaje.

## 4. Facturación mensual normalizada a USD

Para `org_0lvsnujz`, AstraDB devolvió **tres meses** y la comparación de todas las columnas consultadas, incluidos créditos e impuestos, dio `True`. Este es el extracto impreso por el notebook.

| Mes | Moneda de origen | FX aplicado | Facturas sin total | Total conocido (USD) |
|---|---|---:|---:|---:|
| 2025-06-01 | ARS | 0,00152000 | 1 | `null` |
| 2025-07-01 | USD | 1,00000000 | 0 | 1.915,2700 |
| 2025-08-01 | USD | 1,00000000 | 1 | `null` |

`org_id` localiza la partición y `month` ordena las filas. El mart conserva el tipo de cambio aplicado y los importes calculados en USD. `null` identifica un total que no se pudo calcular con los datos disponibles.

## 5. Tokens GenAI y costo asociado por día

Para `org_253j2d54` el `2025-07-20`, AstraDB devolvió **2.412 tokens**, **USD 16,7360** de costo asociado y **3 eventos con medición**. La fila coincidió con Gold.

`org_id` y `event_date` forman la clave completa. La consulta recupera la fila de una organización en un día cuando hay medición.

## Conciliación completa con Gold

El notebook `06` comparó las claves y columnas de las tablas de prueba con los cinco Parquet de Gold. Para los valores de punto flotante aplicó una tolerancia numérica y para los decimales usó la precisión de carga.

| Mart | Filas conciliadas |
|---|---:|
| `org_daily_usage_by_service` | 11.050 |
| `org_service_cost_rank_14d` | 262 |
| `support_daily_30d` | 30 |
| `revenue_by_org_month` | 240 |
| `genai_tokens_by_org_date` | 848 |
| **Total** | **12.430** |
