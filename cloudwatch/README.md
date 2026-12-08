# Configuración de AWS CloudWatch (explicada)

Los archivos JSON no admiten comentarios, así que la explicación de cada bloque va aquí.

## `amazon-cloudwatch-agent.json`

| Bloque | Valor | Por qué |
|---|---|---|
| `agent.metrics_collection_interval` | 60 | Métricas del SO cada 60 s: resolución estándar, sin costo de alta resolución |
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
| `AndysMotors-Agenda-AgendamientosDescartados-CRITICA` | Suma ≥ 3 en 1 min, 1 de 1 | Lo normal es 0. Cada descarte vale CLP 279.720 y rompe el SLO de éxito (≥ 99 %) |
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
