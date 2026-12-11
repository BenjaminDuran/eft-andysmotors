# Configuración de AWS CloudWatch (explicada)

Los archivos JSON no admiten comentarios, así que la explicación de cada bloque va aquí.

## `amazon-cloudwatch-agent.json`

| Bloque | Valor | Por qué |
|---|---|---|
| `agent.metrics_collection_interval` | 60 | Métricas del SO cada 60 s: resolución estándar, sin costo de alta resolución |
| `agent.logfile` | `/opt/aws/amazon-cloudwatch-agent/logs/amazon-cloudwatch-agent.log` | Log del propio agente; es lo primero que se revisa si los streams no aparecen (por ejemplo, si falta el `LabInstanceProfile`) |
| `agent.run_as_user` | `root` | Los archivos de `/var/log/andysmotors/` los escriben los contenedores; root garantiza lectura |
| `logs.force_flush_interval` | 5 | Envía los logs cada 5 s: reduce el tiempo de detección de las alarmas |
| `collect_list[*].file_path` | `/var/log/andysmotors/<plataforma>.log` | Un archivo por plataforma (lo monta el `docker-compose.yml` del caso) |
| `collect_list[*].log_group_name` | `/andysmotors/plataformas` | **Un solo Log Group**: permite consultar las seis plataformas juntas en Logs Insights |
| `collect_list[*].log_stream_name` | nombre de la plataforma | Un stream por plataforma: se filtra el origen sin parsear |
| `collect_list[*].retention_in_days` | 30 | Control de costo: el grupo no crece sin límite |
| `metrics.namespace` | `CWAgent` | Namespace estándar del agente |
| `metrics.append_dimensions.InstanceId` | `${aws:InstanceId}` | Asocia cada métrica a la instancia |
| `metrics_collected.mem` / `disk` | `mem_used_percent`, `used_percent` de `/` | EC2 **no** publica memoria ni disco por defecto; el agente los agrega |

## `configurar_aws.sh`

Comentado línea por línea dentro del archivo. Crea Log Group + retención, 6 filtros métricos,
tópico SNS + suscripción, 3 alarmas, el dashboard unificado y las etiquetas.

### Filtros métricos → métricas personalizadas (namespace `AndysMotors`)

| Métrica | Patrón | Falla que detecta |
|---|---|---|
| `AgendamientosDescartados` | `{ $.mensaje = "agendamiento descartado sin persistir" }` | `agenda_silenciosa` |
| `OportunidadesSinCliente` | `{ $.mensaje = "oportunidad creada sin cliente asociado" }` | `crm_huerfano` |
| `PagosRechazados` | pagos, ruta `/api/pagos`, `status = 402` | `gateway_rechazos` |
| `PagosProcesados` | pagos, ruta `/api/pagos`, status 201, 402 o 502 | denominador del % de rechazo |
| `LatenciaPagosMs` | pagos, valor = `$.duracion_ms` | `gateway_lento`, `db_lenta` |
| `ErroresPlataformas` | `{ $.nivel = "error" }` | timeouts y errores de dependencias |

### Alarmas

| Alarma | Condición | Justificación |
|---|---|---|
| `AndysMotors-Agenda-AgendamientosDescartados-CRITICA` | Suma ≥ 3 en 1 min, 1 de 1 | Señal operativa: lo normal es 0 y cada descarte vale CLP 279.720. No mide el SLO directamente: el incumplimiento del SLO de éxito (≥ 99 %) depende del total de solicitudes en la misma ventana (con menos de 300 por minuto, 3 descartes ya superan el 1 %). Ver README §4.3 |
| `AndysMotors-CRM-OportunidadesSinCliente-ALTA` | Suma ≥ 2 por min, 2 de 2 | Lo normal es 0; dos minutos seguidos descartan un caso aislado |
| `AndysMotors-Pagos-TasaRechazo-ALTA` | % rechazo > 10 %, 2 de 3 min | La tasa normal es 4 % (post-mortem §4.2); > 10 % es anómalo y debe escalarse como P1 |

Todas usan `treat-missing-data notBreaching` (sin tráfico no hay falla) y avisan también al
volver a OK (`--ok-actions`), para registrar en el correo la duración de cada falla.

## `dashboard-unificado.json`

Plantilla del dashboard con marcadores `__REGION__`, `__INSTANCE_ID__` y `__CUENTA__` que el
script reemplaza. Contiene: estado de alarmas, las métricas personalizadas con su línea de
umbral, CPU/memoria/disco de la EC2, y cuatro widgets de **Logs Insights** (agendamientos
perdidos por sucursal, eventos anómalos por plataforma, latencia por plataforma y los últimos
errores con su `request_id` para trazabilidad).

## `dashboard-unificado.json`, widget por widget

| # | Tipo | Título | Origen de los datos | Ajustes y por qué |
|---|---|---|---|---|
| 1 | text | Encabezado | Markdown fijo | Encabezado con el flujo log → filtro → métrica → alarma → SNS, para que el lector sepa leer el tablero |
| 2 | alarm | Estado de las alarmas de negocio | ARN de las 3 alarmas | Estado de las 3 alarmas de negocio arriba de todo: rojo = acción inmediata |
| 3 | metric | Agendamientos descartados sin guardar (eventos/min) | `AndysMotors/AgendamientosDescartados` | Estadística `Sum`, período 60 s; línea Umbral alarma (≥3/min) |
| 4 | metric | Oportunidades CRM sin cliente (eventos/min) | `AndysMotors/OportunidadesSinCliente` | Estadística `Sum`, período 60 s; línea Umbral alarma (≥2/min) |
| 5 | metric | Pagos rechazados (% por minuto) | `100 * m1 / m2`<br>`AndysMotors/PagosRechazados`<br>`AndysMotors/PagosProcesados` | Estadística `Sum`, período 60 s; línea Umbral alarma (>10 %); línea Normal (4 %) |
| 6 | metric | Latencia de pagos (ms) | `AndysMotors/LatenciaPagosMs`<br>`AndysMotors/LatenciaPagosMs` | Dos series de la misma métrica: `Average` (promedio) y `p95` (percentil 95, el que fija el SLO/SLA); período 60 s; líneas SLO p95 2 s y SLA p95 3 s |
| 7 | metric | Errores en las plataformas (eventos/min) | `AndysMotors/ErroresPlataformas` | Estadística `Sum`, período 60 s |
| 8 | metric | EC2: CPU, memoria y disco (%) | `AWS/EC2/CPUUtilization/InstanceId/__INSTANCE_ID__`<br>`CWAgent/mem_used_percent/InstanceId/__INSTANCE_ID__`<br>`SEARCH('{CWAgent,InstanceId,device,fstype,path} MetricName="disk_used_percent" InstanceId="__INSTANCE_ID__"', 'Average', 300)` | Estadística `Average`, período 300 s |
| 9 | log | Agendamientos perdidos por sucursal (Logs Insights) | `filter mensaje = "agendamiento descartado sin persistir" \| stats count(*) as perdidos by sucursal \| sort perdidos desc` | Logs Insights sobre `/andysmotors/plataformas`, vista `bar` |
| 10 | log | Eventos anómalos por plataforma y tipo | `filter nivel != "info" \| stats count(*) as eventos by servicio, nivel, mensaje \| sort eventos desc` | Logs Insights sobre `/andysmotors/plataformas`, vista `table` |
| 11 | log | Latencia por plataforma (ms) - Logs Insights | `filter mensaje = "peticion atendida" \| stats count(*) as peticiones, avg(duracion_ms) as promedio_ms, pct(duracion_ms, 95) as p95_ms by servicio \| sort p95_ms desc` | Logs Insights sobre `/andysmotors/plataformas`, vista `table` |
| 12 | log | Últimos 50 eventos de error o advertencia (trazabilidad por request_id) | `fields @timestamp, servicio, nivel, mensaje, sucursal, request_id \| filter nivel != "info" \| sort @timestamp desc \| limit 50` | Logs Insights sobre `/andysmotors/plataformas`, vista `table` |

Marcadores que reemplaza `configurar_aws.sh`: `__REGION__` (región de la instancia), `__INSTANCE_ID__` (para CPU, memoria y disco) y `__CUENTA__` (para los ARN de las alarmas). El disco usa `SEARCH(...)` porque las dimensiones `device` y `fstype` dependen de la AMI.
