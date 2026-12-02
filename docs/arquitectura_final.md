# Arquitectura final de Cloud Provider Analytics

**Entrega final · 2 de diciembre de 2026**

Implementación validada el 1 de diciembre de 2026 en Google Colab con PySpark 4.0.5, Google Drive, Parquet y AstraDB. El [documento del primer parcial](Cloud_Provider_Analytics.docx) y el [diagrama v1](Arquitectura%20anal%C3%ADtica%20cloud%20por%20capas.png) registran el diseño inicial. Esta página describe el flujo ejecutado en los notebooks `02` a `06`.

```mermaid
flowchart LR
    CSV["Landing · 4 fuentes CSV"] --> B["02 · Batch Bronze"]
    JSONL["Landing · 120 JSONL, v1/v2"] --> S["03 · Streaming Bronze"]
    S --> CP["Checkpoint de streaming"]
    B --> SL["04 · Silver · 5 tablas Parquet"]
    S --> SL
    SL --> Q["Cuarentena · organizaciones y eventos"]
    SL --> G["05 · Gold · 10 marts Parquet"]
    B -->|Dimensión de organizaciones| G
    G -->|5 marts| C["06 · AstraDB · finops"]
    C --> CQL["5 consultas CQL"]
```

## Flujo y almacenamiento

La prueba toma los archivos de `MyDrive/cloud-provider-analytics-data/landing/` y utiliza una copia en `MyDrive/cloud-provider-analytics-final-test/landing/`. Las rutas inferiores se expresan desde esta segunda carpeta raíz. `resources.csv`, `marketing_touches.csv` y `nps_surveys.csv` se exploraron en el `01` y quedan fuera del pipeline final validado.

| Capa y notebook | Entradas y procesamiento | Salidas verificadas |
|---|---|---|
| [02 · Batch Bronze](../notebooks/02_batch_bronze.ipynb) | `customers_orgs.csv`, `users.csv`, `billing_monthly.csv` y `support_tickets.csv`. Esquema explícito, `ingest_ts` y `source_file`. | Parquet en `bronze/`. 80 organizaciones por `hq_region` (7 particiones), 800 usuarios por `role` (6), 240 facturas por `month` (3) y 1.000 tickets por `created_month` (4). |
| [03 · Streaming Bronze](../notebooks/03_streaming_bronze.ipynb) | `landing/usage_events_stream/*.jsonl`. `availableNow`, hasta 10 archivos por microbatch, esquema compatible v1/v2, `try_cast` y deduplicación por `event_id` dentro de un watermark de 60 días sobre `timestamp`. | 43.200 eventos únicos de 120 archivos en `bronze/usage_events_reprocesado`. Checkpoint en `checkpoints/usage_events_bronze_prueba_final`. 877 valores de origen nulos y 0 fallos de conversión. |
| [04 · Silver](../notebooks/04_silver_transformaciones.ipynb) | Cuatro Parquet batch y eventos reprocesados. Reglas de calidad, normalización y enriquecimiento de eventos con la dimensión de organizaciones de Bronze. | Cinco Parquet en `silver/` y dos en `quarantine/`. 79 organizaciones en Silver y 1 en cuarentena. 43.200 eventos en Silver y 2.244 copiados a cuarentena para revisión. |
| [05 · Gold](../notebooks/05_gold_finops.ipynb) | Eventos, facturas y tickets Silver. Lee organizaciones de Bronze para enriquecer `org_cost_summary`. Agrega costos, uso, facturación, soporte y GenAI, y calcula anomalías. | Diez marts en `gold/`. La escritura del flujo validado es Parquet por mart, sin particionamiento físico explícito por fecha o servicio. El diccionario identifica el grano de cada uno. |
| [06 · Cassandra](../notebooks/06_cassandra_serving_2.ipynb) | Lee cinco marts Gold con Drive montado en modo lectura. Usa el driver de Cassandra y sentencias preparadas. | Cinco tablas de prueba en `finops`, 12.430 filas conciliadas con Gold y cinco consultas ejecutadas. |

## Calidad, trazabilidad y operación

- **Organizaciones.** El rango de `nps_score` es de −100 a 100, inclusive. El valor 101 va a cuarentena con `quality_error` y `quarantine_ts`. Se conservan los 11 NPS nulos. El enriquecimiento usa atributos de Bronze, por lo que el mart de uso mantiene la cobertura de las 80 organizaciones sin propagar ese NPS inválido.
- **Eventos.** Se registra en cuarentena un ID nulo, un costo inferior a −0,01 USD o un valor informado sin unidad. En la prueba, ninguno tenía ID nulo. Los eventos con ID se conservan en Silver y sus costos participan en los agregados. Solo se computa `requests` cuando `metric = 'requests'`, `unit = 'count'` y hay un valor numérico. `cost_anomaly_flag` de Silver identifica costos por debajo de −0,01 USD. La alerta de Gold evalúa la desviación respecto al historial.
- **Facturas y soporte.** Se preservan los créditos faltantes y se marcan 13 facturas con subtotal negativo. Para USD se aplica FX 1 y se registra si la tasa de origen difiere. En soporte, se normaliza la severidad y se toma CSAT de 1 a 5 como supuesto de trabajo. El cálculo de tasa de SLA usa solo los tickets con `sla_breached` informado.
- **Linaje y verificación.** Bronze conserva archivo y hora de ingesta. La cuarentena preserva los metadatos de origen. Silver registra `silver_processed_ts` en eventos, usuarios y facturas. Gold se controla releyendo los Parquet y comparando claves, conteos y métricas. AstraDB se reconcilia por partición, clave y columna.
- **Reejecución.** Batch, Silver y Gold escriben con `overwrite`. El arranque limpio del `03` pide salida y checkpoint nuevos. Una reanudación del mismo flujo conserva ambos juntos. Los bloques de demostración del `03` se ejecutan aparte. El `06` comprueba que los cinco nombres de prueba estén libres al iniciar una carga limpia.
- **Alcance operativo.** La ingesta con `availableNow` procesa el histórico disponible y finaliza. La demora admitida por el watermark corresponde a la deduplicación de ese flujo. La cuarentena de Silver recibe eventos que llegaron a Bronze y cumplen sus reglas. La operación de la demo se verifica con salidas y controles de los notebooks. El token y el Secure Connect Bundle se manejan fuera del repositorio.

## Referencias de la implementación

- [Diccionario de datos y marts](diccionario_datos.md)
- [Modelo de Cassandra](modelo_cassandra.md)
- [Quickstart y resultados](../README.md)
- [Registro de decisiones](../DECISIONS.md)
