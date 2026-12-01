# Cloud Provider Analytics

Proyecto integrador de **Minería de Datos II**, ISTEA, segundo cuatrimestre de 2026. Integrantes: Agustina Petrarca y Matías Rodríguez.

## Objetivo

Integrar datos de clientes, usuarios, facturación, soporte y eventos de uso para responder preguntas de FinOps, Soporte y Producto. La exploración inicial también abarca recursos cloud, contactos de marketing y encuestas NPS.

## Arquitectura

`Landing → Bronze → Silver → Gold → Cassandra/AstraDB`

- **Landing** conserva los CSV y JSONL de origen.
- **Bronze** ingiere los CSV con PySpark y los eventos JSONL con Spark Structured Streaming. Guarda Parquet con trazabilidad de archivo e ingesta. El batch se particiona por región, rol, mes de facturación o mes de creación del ticket, según la tabla.
- **Silver** valida y enriquece los datos. Registra casos observados en `quarantine/`, conserva los eventos de uso para conciliar costos y excluye del cálculo de solicitudes los registros sin unidad válida.
- **Gold** genera marts para consumo, costos, facturación, anomalías, soporte y GenAI.
- **AstraDB** sirve cinco marts en tablas Cassandra diseñadas según las consultas CQL.

El [documento de diseño](docs/Cloud_Provider_Analytics.docx), el [diagrama](docs/Arquitectura%20anal%C3%ADtica%20cloud%20por%20capas.png) y el [registro de decisiones](DECISIONS.md) documentan el diseño del proyecto.

## Quickstart en Colab

### Requisitos

- Google Colab con Python 3, acceso a Google Drive y PySpark `4.0.5`. Si `import pyspark` falla en un entorno nuevo, ejecutá `%pip install -q pyspark==4.0.5` antes de inicializar Spark.
- Dataset `cloud_provider_challenge_dataset_v1.zip`, provisto por la materia. Extraé `datalake/landing/` bajo `MyDrive/cloud-provider-analytics-data/landing/`. Ahí deben quedar `customers_orgs.csv`, `users.csv`, `billing_monthly.csv`, `support_tickets.csv` y la carpeta `usage_events_stream/` con los 120 JSONL.
- Para el `06`, una base AstraDB activa, el keyspace `finops` y un token con permisos para crear, modificar y consultar las tablas de prueba en ese keyspace. Guardá el token en Secretos de Colab como `ASTRA_DB_TOKEN` y habilitá su acceso para ese notebook. Subí el Secure Connect Bundle `secure-connect-cloud-provider-analytics*.zip` a Archivos de Colab. El notebook instala `cassandra-driver` y usa una copia temporal del bundle cuando se conecta. El token y el bundle se guardan fuera del repositorio.

### Orden de ejecución

Abrí los notebooks en Colab y autorizá el montaje de Drive cuando se solicite. El flujo crea sus salidas en `MyDrive/cloud-provider-analytics-final-test/`.

1. El [01 · Exploración](notebooks/01_exploracion_datos.ipynb) describe las fuentes y los problemas de calidad. Es una referencia previa a la ejecución.
2. [02 · Batch Bronze](notebooks/02_batch_bronze.ipynb). Ejecutá todas las celdas. La configuración copia Landing al entorno de prueba y el control final verifica el conteo, las claves y las particiones de los cuatro Parquet.
3. [03 · Streaming Bronze](notebooks/03_streaming_bronze.ipynb). Ejecutá el montaje, la configuración, la definición de `events_schema`, la construcción de `eventos_reprocesados`, su escritura y la lectura de `bronze_reprocesado`. La ingesta usa `availableNow`, watermark y deduplicación por `event_id`. La salida que consume Silver es `bronze/usage_events_reprocesado`. El notebook también conserva bloques de demostración de idempotencia y eventos tardíos para ejecutar por separado.
4. [04 · Silver](notebooks/04_silver_transformaciones.ipynb). Ejecutá todas las celdas con `silver/` y `quarantine/` inicialmente vacías. El control final relee las cinco tablas Silver y los dos Parquet de cuarentena.
5. [05 · Gold](notebooks/05_gold_finops.ipynb). Ejecutá todas las celdas con `gold/` inicialmente vacía. El control final relee los diez marts y valida conteos, claves y métricas.
6. [06 · Cassandra](notebooks/06_cassandra_serving_2.ipynb). Montá Drive, verificá los cinco Parquet, inicializá Spark, instalá el controlador y conectate a `finops`. Ejecutá la creación y carga de las cinco tablas `prueba_final_*`. La celda final compara los Parquet de Gold con AstraDB por clave y columna.

### Reinicio y diagnóstico

- Para repetir la prueba limpia, usá un directorio de prueba nuevo y consistente en los notebooks `02` al `06`. El bloque principal del `03` requiere una salida y un checkpoint nuevos. Para ensayar una reanudación, conservá juntos la salida y el checkpoint del mismo flujo.
- Para una nueva carga aislada de Cassandra, usá una base de prueba con el keyspace `finops` y los cinco nombres disponibles. Si se interrumpe una carga y ya se crearon tablas, verificá el estado antes de retomar desde el bloque correspondiente. Las inserciones por la misma clave actualizan esa fila.
- Si Colab pierde la sesión, volvé a montar Drive y ejecutá la configuración. Si Cassandra no conecta, confirmá que la base esté activa, que el bundle corresponda a esa base y que esa copia tenga permiso para usar `ASTRA_DB_TOKEN`.

## Resultados verificados

El flujo `02` a `06` se ejecutó en Google Colab el 1 de diciembre de 2026, con salidas aisladas y un checkpoint nuevo.

| Etapa | Resultado de la prueba |
|---|---|
| Batch Bronze | 80 organizaciones en 7 particiones, 800 usuarios en 6, 240 facturas en 3 y 1.000 tickets en 4. |
| Streaming Bronze | 43.200 eventos con IDs únicos de los 120 JSONL. Cero IDs nulos y cero errores de conversión de `value`. |
| Silver | 79 organizaciones, 800 usuarios, 240 facturas, 1.000 tickets y 43.200 eventos. Cuarentena registró 1 organización con NPS fuera de rango y 2.244 eventos. Los eventos observados también se conservaron en Silver. |
| Gold | 10 marts verificados al releer los Parquet. El mart diario registró USD 147.433,9778, 2.186.404 solicitudes y 367,5024 kg de carbono. El mart de anomalías registró 330 alertas. |
| Cassandra | 12.430 filas conciliadas contra Gold. Coincidieron las particiones, las claves y los valores de cada fila. |

La facturación mensual conocida suma USD 66.866,2801 en 103 facturas con total calculable. Las otras 137 quedan identificadas sin total calculable. En la ventana de soporte del 2 al 31 de agosto de 2025 hubo 246 tickets, 17 críticos y 30 incumplimientos de SLA. El mart de GenAI registró 2.558.359 tokens en 3.132 eventos con medición.

## Consultas en Cassandra

El [notebook 06](notebooks/06_cassandra_serving_2.ipynb) incluye el CQL, las claves y la comparación con Gold. Las tablas de prueba usan el prefijo `prueba_final_` dentro de `finops`.

| Consulta | Mart Gold | Claves de Cassandra | Filas conciliadas |
|---|---|---|---:|
| Costos y solicitudes diarios por organización y rango de fechas | `org_daily_usage_by_service` | Partición por organización. Orden por fecha y servicio. | 11.050 |
| Top de servicios por costo en los últimos 14 días | `org_service_cost_rank_14d` | Partición por organización y fecha de corte. Orden por posición. | 262 |
| Tickets críticos y tasa de incumplimiento de SLA por día en 30 días | `support_daily_30d` | Partición por fecha de corte. Orden por fecha del ticket. | 30 |
| Facturación mensual en USD, con créditos, impuestos y FX | `revenue_by_org_month` | Partición por organización. Orden por mes. | 240 |
| Tokens y costo asociado de GenAI por día | `genai_tokens_by_org_date` | Partición por organización. Orden por fecha. | 848 |
