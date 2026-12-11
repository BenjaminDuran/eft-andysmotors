# Andys Motors · Plan de mejora de observabilidad tras el INC-2026-1114

**Evaluación Final Transversal · ADY1103 Monitoreo y Observabilidad · Duoc UC**
Autor: Benjamin Durán · Sección ADY1103-002D · Docente: Andrés Sánchez Ossandón

---

## Declaración de uso de inteligencia artificial

| Herramienta | Propósito específico | Prompts principales utilizados |
|---|---|---|
| Claude (Anthropic), mediante chat | Analizar las instrucciones de la evaluación y proponer un plan de trabajo; generar borradores iniciales de las configuraciones de Prometheus, reglas PromQL, dashboards de Grafana, CloudWatch Agent y automatización mediante AWS CLI; apoyar la organización y redacción del informe; revisar la presentación de las evidencias; extraer fragmentos en formato GIF desde la grabación real de la simulación; y calcular los tiempos de detección mediante el contraste entre la bitácora y el historial de las alarmas. En cada intervención, Claude explicó al autor el propósito y el fundamento de las acciones, configuraciones y recomendaciones propuestas. El autor revisó y ajustó los borradores, ejecutó la implementación en AWS Learner Lab y verificó los resultados con las evidencias incluidas en este repositorio. | 1. «A partir del PDF de la evaluación y de las indicaciones entregadas por el docente, propón un plan de trabajo paso a paso para desarrollar y documentar la solución».<br><br>2. «Propón una primera versión de las configuraciones necesarias para implementar Prometheus, las reglas de grabación, los dashboards de Grafana, CloudWatch Agent y la automatización con AWS CLI».<br><br>3. «Indica qué componentes, eventos y resultados debo mostrar durante la simulación grabada con OBS para demostrar el funcionamiento de la solución».<br><br>4. «A partir de la grabación real de la simulación, identifica los intervalos relevantes para extraer capturas o GIF que muestren la aparición de las fallas y la recuperación del sistema».<br><br>5. «Contrasta las horas de activación registradas en la bitácora con los cambios de estado de las alarmas y calcula el tiempo de detección de cada falla».<br><br>6. «Propón una estructura para el README y ayuda a redactar sus secciones a partir de las configuraciones, resultados y evidencias proporcionadas». |
| Claude (Anthropic), con acceso al navegador | Revisar las vistas de CloudWatch que el autor configuró manualmente y comprobar que mostraran correctamente las métricas, estadísticas, periodos, rangos temporales e historiales de alarmas requeridos. También se utilizó para revisar los resultados de las consultas PromQL ejecutadas manualmente por el autor y verificar que las evidencias fueran completas y legibles. En cada revisión, Claude explicó al autor qué elemento se estaba comprobando, cuál era su finalidad y por qué era necesario incluirlo en la evidencia. La IA no configuró las vistas, no ejecutó las consultas, no tomó las capturas y no creó, modificó ni eliminó recursos de AWS o archivos del repositorio. | 1. «Revisa la vista de la métrica `AgendamientosDescartados` que configuré manualmente y comprueba que muestre la estadística `Sum`, un periodo de 1 minuto y el intervalo de 21:15 a 22:25».<br><br>2. «Revisa la vista del historial de las alarmas y verifica que se observen claramente los cambios de estado a `ALARM`, junto con la hora de cada transición».<br><br>3. «Revisa los resultados de las consultas PromQL Q1 a Q5 que ejecuté manualmente con un rango de 2 horas y comprueba que cada vista contenga la información necesaria para las capturas». |

---

## Índice

1. [Introducción](#1-introducción)
2. [Planteamiento del problema](#2-planteamiento-del-problema)
3. [Objetivos de la observabilidad](#3-objetivos-de-la-observabilidad)
4. [Desarrollo de la solución](#4-desarrollo-de-la-solución)
5. [Conclusiones](#5-conclusiones)

---

## 1. Introducción

Andys Motors comercializa vehículos nuevos y usados en cinco sucursales (Santiago Centro,
Providencia, Maipú, Concepción y Viña del Mar). Su sitio web no vende: permite consultar el
catálogo, solicitar contacto y **agendar visitas**. La venta la cierra un ejecutivo en el
**CRM** y la reserva o el pie se cobra en la plataforma de **Pagos**, que autoriza cada
transacción con un proveedor externo. En este rubro (retail automotriz de alto ticket, CLP 14,8
millones promedio) cada visita agendada es una oportunidad de venta con un valor esperado de
CLP 279.720, por lo que la continuidad de la agenda, el CRM y los pagos es crítica en horario
comercial.

## 2. Planteamiento del problema

### 2.1 El incidente

El sábado 14 de noviembre de 2026, durante la Feria de Usados Certificados, cuatro fallas se
encadenaron durante 4 h 38 min **sin que se disparara ninguna alerta**. Lo detectó la sucursal
Maipú cuando llegaron clientes con reservas inexistentes.

| Hora | Falla | Señal técnica visible | Señal de negocio (no recolectada) |
|---|---|---|---|
| 10:12 | `agenda_silenciosa`: Agenda responde 201 sin guardar | Ninguna | Confirmados planos, solicitados al alza |
| 11:05 | `db_lenta`: reporte sin índice en la BD primaria | Latencia +300 a 900 ms | Menos peticiones completadas |
| 11:40 | `gateway_lento`: proveedor de 250 ms a 3-8 s | Latencia de la dependencia | Menos pagos por minuto |
| 12:10 | `crm_huerfano`: oportunidades sin cliente | Ninguna | Vinculadas dejan de seguir a creadas |
| 12:30 | `gateway_rechazos`: ~45 % de rechazos | Respuestas 402 | Rechazos disparados |

### 2.2 Niveles de servicio afectados (ventana 10:00-15:00)

| SLI | SLO | SLA | Observado | Resultado |
|---|---|---|---|---|
| Disponibilidad técnica | ≥ 99,5 % | ≥ 99,0 % | 98,6 % (Pagos 85,9 %) | **SLA incumplido** |
| Latencia p95 · Sitio web | ≤ 2 s | ≤ 3 s | 1,9 s | Al límite |
| Latencia p95 · Pagos | ≤ 2 s | ≤ 3 s | 7,4 s | **SLA incumplido** |
| Éxito de negocio · Agenda | ≥ 99 % | ≥ 98 % | **0 %** entre 10:12 y 14:50 | **SLA incumplido** |

El presupuesto de error mensual de los tres SLO se consumió en un solo día.

### 2.3 Impacto y causa raíz

- 486 agendamientos perdidos, 163 oportunidades sin cliente, 229 de 412 pagos fallidos.
- **Impacto directo: CLP 154.843.440** (≈ USD 163.000). MTTD 3 h 08 min, MTTR 4 h 38 min, 0 alertas.
- **Causa raíz:** la observabilidad estaba diseñada desde la infraestructura (CPU máx. 46 %,
  health checks 200, HAProxy en verde) y no desde los resultados del negocio. Las métricas de
  negocio existían en `/metrics` pero nadie las recolectaba; los logs estaban en archivos locales.

### 2.4 Comportamiento observado en la simulación

La simulación se ejecutó el 08-12-2026 de 21:19:25 a 22:21:05 (hora de Chile) con
`simular_incidente.py` a velocidad x6 (1 minuto real = 6 minutos del incidente). La bitácora
completa está en [`evidencias/bitacora/bitacora_incidente.csv`](evidencias/bitacora/bitacora_incidente.csv).
En ese CSV las columnas `hora_real_local` y `hora_real_utc` muestran la misma hora porque la EC2
opera en UTC: ambas están en UTC. Las horas de este informe están convertidas a Chile (UTC−3).

| Hora real | Hora incidente | Evento | Lo que se observó |
|---|---|---|---|
| 21:31:25 | 10:12 | `agenda_silenciosa` ON | La línea "Registradas en el sistema" cae a 0 mientras "Pedidas" sigue subiendo. El primer evento de descarte queda registrado con timestamp 21:31:32, 7 s después de activarse la falla |
| 21:34:26 | 10:30 | Sube el tráfico (campaña) | Las peticiones pasan de ~5 a ~13 req/s. La CPU sube de ~8 % a ~13 % |
| 21:40:16 | 11:05 | `db_lenta` ON | El p95 de stock, agenda, crm y web sube en escalón a 1-2 s; pagos cruza el SLO de 2 s (~2,05 s), todavía bajo el SLA de 3 s |
| 21:46:05 | 11:40 | `gateway_lento` ON | El p95 de `gateway-externo` llega a ~9,6 s (SLA: 3 s); pagos lo hereda |
| 21:51:05 | 12:10 | `crm_huerfano` ON | La línea "Con cliente asignado" cae a 0 mientras "Creadas" sigue |
| 21:54:25 | 12:30 | `gateway_rechazos` ON | Aparecen los 402 en pagos y gateway; los pagos fallidos (rechazados + errores, ventana de 5 min en Grafana) llegan a ~47-49 % y la alarma de CloudWatch, que mide solo los 402 por minuto, registra 46,7 % de rechazos; la disponibilidad (respuestas 5xx) baja a 97,4 % en gateway y a ~97,9 % en pagos |
| 22:02:46 | 13:20 | Hito: detección real del post-mortem | A esta hora las 3 alarmas de negocio ya habían notificado a soporte (entre 6 y 30 minutos antes) |
| 22:07:45 - 22:17:46 | 13:50 - 14:50 | Fallas OFF una a una | Los paneles vuelven a verde y las alarmas envían correo de OK |

Durante toda la simulación la CPU de la EC2 no superó el **17 %**
([Q5](evidencias/promql/q5-ec2.png)): una alarma de CPU no habría detectado ninguna de las
cinco fallas, igual que el 14 de noviembre.

## 3. Objetivos de la observabilidad

**General:** que un incidente como el INC-2026-1114 se detecte en minutos y que la gerencia
pueda saber en tiempo real cuánto dinero se está perdiendo.

1. Reducir el MTTD de 3 h 08 min a **menos de 5 minutos** por falla, medido con la bitácora.
2. Recolectar las métricas de negocio ya expuestas (agenda, CRM, pagos) y compararlas contra
   los SLO de la sección 2.2 con semáforos.
3. Centralizar los logs de las seis plataformas en CloudWatch Logs con retención controlada.
4. Notificar automáticamente a soporte (SNS) ante una falla de negocio, sin depender de un reclamo.
5. Traducir cada falla a CLP perdidos por minuto y contrastarlo con el costo de observar.
6. Atribuir el costo de la observabilidad con etiquetas FinOps.

## 4. Desarrollo de la solución

### 4.0 Arquitectura

```mermaid
flowchart LR
  U[Clientes y ejecutivos] --> H[HAProxy :80 / :8404]
  subgraph EC2["EC2 t3.medium (LabInstanceProfile)"]
    H --> W[web :8081] & S[stock :8082] & A[agenda :8083] & C[crm :8084] & P[pagos :8085]
    P --> G[gateway externo :8086]
    S & A & C & P --> DB[(PostgreSQL)]
    W & S & A & C & P & G -- logs JSON --> L[/var/log/andysmotors/*.log/]
    NE[node_exporter :9100]
    PR[Prometheus :9090<br/>scrape 15 s · reglas · retención 15 d]
    GF[Grafana :3000<br/>3 dashboards]
    PR -- /metrics --> W & S & A & C & P & G & H & NE
    GF --> PR
    CWA[CloudWatch Agent]
    L --> CWA
  end
  CWA --> LG[CloudWatch Logs<br/>/andysmotors/plataformas · 30 d]
  LG --> MF[6 filtros métricos<br/>namespace AndysMotors]
  MF --> AL[3 alarmas de negocio]
  AL --> SNS[SNS andysmotors-soporte-alertas] --> M[Correo de soporte]
  LG & MF & AL --> DU[Dashboard unificado CloudWatch]
```

Una instancia EC2 `t3.medium` (Learner Lab, `LabInstanceProfile`) con el entorno del caso
(8 contenedores) y el stack de monitoreo (Prometheus, Grafana, node_exporter), más los servicios
administrados CloudWatch Logs, métricas personalizadas, alarmas y SNS.

**Justificación:**
- **Prometheus + Grafana** para métricas de alta resolución (15 s) y de negocio, sin costo de
  licencia, con PromQL para calcular percentiles y pérdidas.
- **CloudWatch** para lo que debe sobrevivir aunque la instancia caiga: logs centralizados,
  alarmas y notificaciones administradas por AWS.
- **Una sola instancia** por el límite de recursos del Learner Lab; en producción el monitoreo
  iría en una instancia dedicada (considerado en la proyección financiera).
- `network_mode: host` para que Prometheus alcance `localhost:8081-8086`, `8404` y `9100`
  sin depender del nombre de la red de Docker.
- `t3.medium` (4 GB): 11 contenedores; con `t3.small` la instancia se queda sin memoria.

### 4.1 Métricas de infraestructura (Prometheus, exporters y PromQL)

- Configuración comentada: [`monitoreo/prometheus/prometheus.yml`](monitoreo/prometheus/prometheus.yml)
- Reglas de grabación: [`monitoreo/prometheus/reglas/andysmotors.yml`](monitoreo/prometheus/reglas/andysmotors.yml)
- Stack: [`monitoreo/docker-compose.yml`](monitoreo/docker-compose.yml) (retención TSDB 15 d / 2 GB)
- Consultas PromQL: [`promql/consultas.md`](promql/consultas.md)

**Targets:** los 9 targets en estado UP (6 plataformas, HAProxy, node_exporter y Prometheus).

![Targets UP](evidencias/prometheus/targets-up.png)

**Consultas PromQL ejecutadas sobre el incidente** (eje en UTC; restar 3 h para hora de Chile):

| Consulta | Qué demuestra | Evidencia |
|---|---|---|
| Q1 · Latencia p95 por plataforma | Pagos y gateway a ~9,6 s; stock y web a 1-2 s por `db_lenta` | ![Q1](evidencias/promql/q1-latencia-p95.png) |
| Q2 · Latencia p95 de dependencias | Solo `gateway-externo` se dispara: el problema está en el proveedor | ![Q2](evidencias/promql/q2-dependencias.png) |
| Q3 · Disponibilidad por plataforma | Gateway baja a 97,4 % y pagos a ~97,9 %, bajo el SLA de 99 % | ![Q3](evidencias/promql/q3-disponibilidad.png) |
| Q4 · Errores 4xx/5xx por código | Los 402 aparecen con `gateway_rechazos` y desaparecen al apagarla | ![Q4](evidencias/promql/q4-errores.png) |
| Q5 · CPU de la EC2 | Máximo ~17 %, lejos del umbral de 70 %: la CPU no ve el incidente | ![Q5](evidencias/promql/q5-ec2.png) |

### 4.2 Instrumentación y logs

- Las plataformas exponen métricas RED y de negocio en `/metrics` (prom-client) y escriben logs
  JSON en `/var/log/andysmotors/<plataforma>.log`.
- CloudWatch Agent: [`cloudwatch/amazon-cloudwatch-agent.json`](cloudwatch/amazon-cloudwatch-agent.json)
  → Log Group `/andysmotors/plataformas`, un stream por plataforma, retención 30 días.
- Métricas personalizadas mediante 6 **filtros métricos** (namespace `AndysMotors`), detallados
  en [`cloudwatch/README.md`](cloudwatch/README.md).
- Dashboard unificado: [`cloudwatch/dashboard-unificado.json`](cloudwatch/dashboard-unificado.json)

![Log Group con los 6 streams](evidencias/cloudwatch/00-log-group-streams.png)

**Trazabilidad de una falla de negocio de punta a punta** (`agenda_silenciosa`):

| Paso | Evidencia |
|---|---|
| 1. El log JSON del descarte, con timestamp 21:31:32 (7 s después de activarse la falla), trae `sucursal` y `request_id` | ![](evidencias/cloudwatch/01-log-evento-agenda.png) |
| 2. Logs Insights cuenta los descartes por minuto entre 21:31 y 22:17 | ![](evidencias/cloudwatch/02-logs-insights.png) |
| 3. El filtro métrico convierte el evento en la métrica `AndysMotors/AgendamientosDescartados` | ![](evidencias/cloudwatch/03a-filtros-metricas.png) |
| 4. La métrica personalizada (Sum, 1 min) muestra el incidente completo | ![](evidencias/cloudwatch/04-metrica-agendamientos.png) |
| 5. La alarma supera el umbral y pasa a ALARM | ![](evidencias/cloudwatch/05a-alarma-grafico.png) |
| 6. El historial registra OK → ALARM a las 21:32:55 y el envío a SNS en el mismo segundo | ![](evidencias/cloudwatch/05b-alarma-historial.png) |

Filtros restantes: [03b](evidencias/cloudwatch/03b-filtros-metricas.png),
[03c](evidencias/cloudwatch/03c-filtros-metricas.png).

**Dashboard unificado de CloudWatch durante la simulación** (capturas de la grabación):

| Vista | Qué muestra |
|---|---|
| ![](evidencias/cloudwatch/video-dashboard-unificado.png) | Parte superior: encabezado, estado de las 3 alarmas y métricas personalizadas con su línea de umbral |
| ![](evidencias/cloudwatch/06a-dashboard-unificado-metricas.png) | Parte media: latencia de pagos con líneas de SLO y SLA, errores de las plataformas y CPU, memoria y disco de la EC2 |
| ![](evidencias/cloudwatch/06b-dashboard-unificado-logs-insights.png) | Parte inferior: los 4 widgets de Logs Insights con datos, a las 21:32 (un minuto después de activarse `agenda_silenciosa`). Ya aparecen los primeros agendamientos perdidos por sucursal, los eventos anómalos por plataforma, la latencia por plataforma y los últimos eventos con su `sucursal` y `request_id` para trazabilidad |

### 4.3 Alarmas, umbrales y notificaciones

| Alarma / umbral | Herramienta | Umbral | Ventana y denominador | Fundamento (SLA/SLO y rubro) |
|---|---|---|---|---|
| Agendamientos descartados | CloudWatch + SNS | ≥ 3 en 1 min, 1 de 1 periodo | Conteo absoluto por minuto (sin denominador) | **Señal operativa, no el SLO.** En operación normal el valor es 0: cualquier descarte es una visita confirmada que no existe (CLP 279.720 c/u). Se exige 3 y no 1 para no alertar por un descarte aislado. Con menos de 300 solicitudes por minuto, 3 descartes ya superan el 1 % de error que permite el SLO de éxito (≥ 99 %); en la simulación hubo ~60 solicitudes por minuto, así que 3 descartes equivalen a ~5 % |
| Oportunidades sin cliente | CloudWatch + SNS | ≥ 2 por min, 2 de 2 periodos | Conteo absoluto por minuto, sostenido 2 min | Lo normal es 0; dos minutos seguidos descartan un caso aislado. Cada oportunidad sin cliente vale CLP 186.480 |
| % pagos rechazados | CloudWatch + SNS (metric math) | > 10 %, 2 de 3 periodos | `PagosRechazados` (402) ÷ `PagosProcesados` (201, 402 y 502), por minuto | La tasa normal de rechazo es 4 % (post-mortem §4.2); sobre 10 % es anómalo. Pedir 2 de 3 minutos evita reaccionar a un minuto con pocos pagos |
| Latencia p95 | Grafana (semáforo) | amarillo 2 s / rojo 3 s | Percentil 95 de las peticiones, ventana 1 min | SLO ≤ 2 s / SLA ≤ 3 s |
| Pagos fallidos | Grafana (semáforo) | amarillo ≥ 6 % / rojo ≥ 10 % | (rechazados + errores) ÷ total de pagos, ventana móvil de 5 min | La línea base sale del post-mortem §4.3, que calcula los pagos perdidos como "229 **fallidos** − 16 esperables (4 %)": es decir, considera normal que el **4 % del total de pagos falle**, sumando rechazos y errores. Sobre esa base, amarillo en 6 % (1,5 veces lo normal: degradación a vigilar) y rojo en 10 % (2,5 veces lo normal: incidente). La regla de pérdida de pagos usa la misma base (`0.04 × total`). **No es la misma condición que la alarma:** Grafana pinta rojo con ≥ 10 % de *fallos totales* en una ventana de 5 min; CloudWatch alerta con > 10 % de *rechazos 402* en 2 de 3 periodos de 1 min. Coinciden en el 10 % porque ambos parten del 4 % normal, pero miden eventos y ventanas distintos |
| Disponibilidad | Grafana (semáforo) | verde ≥ 99,5 % / rojo < 99 % | Respuestas no-5xx ÷ totales, ventana 5 min | SLO 99,5 % / SLA 99 % |
| Éxito de agenda | Grafana (semáforo) | verde ≥ 99 % / rojo < 98 % | Confirmados ÷ solicitados, ventana 5 min | SLO 99 % / SLA 98 % |
| Pérdida acumulada | Grafana (semáforo) | amarillo ≥ CLP 468.198 / rojo ≥ CLP 5.000.000 | Suma de la pérdida por minuto en el rango visible | Amarillo: lo perdido ya supera el costo anual de la observabilidad. Rojo: supera ≈ 9 minutos del impacto promedio del incidente histórico |

> **Con el volumen real de Andys Motors** (486 agendamientos en 278 min ≈ 1,75 por minuto), el
> umbral de 3 descartes por minuto podría pasar inadvertido con ese volumen promedio. Para producción se recomienda que la
> alarma de Agenda dispare con **≥ 1 descarte en 5 minutos**, o que use la tasa
> descartados ÷ solicitados con un tráfico mínimo. El umbral de 3 por minuto se calibró para el
> volumen de la simulación.

![Alarma de Agenda en ALARM](evidencias/cloudwatch/video-alarma-agenda-in-alarm.png)

| Suscripción SNS confirmada | Correo de ALARM (pagos, 21:56:58) | Correo de OK (CRM, 22:17:44) |
|---|---|---|
| ![](evidencias/cloudwatch/sns-suscripcion-confirmada.jpg) | ![](evidencias/cloudwatch/video-correo-alarma-pagos.png) | ![](evidencias/cloudwatch/video-correo-ok-crm.png) |

El envío a SNS al volver a OK queda registrado en el historial de cada alarma (por ejemplo,
Agenda a las 22:19:55 en [`05b-alarma-historial.png`](evidencias/cloudwatch/05b-alarma-historial.png)).

Historial de las otras alarmas: [CRM](evidencias/cloudwatch/05c-alarma-crm-historial.png) ·
[Pagos](evidencias/cloudwatch/05d-alarma-pagos-historial.png).

**Tiempos de detección medidos con la bitácora** (hora de Chile, simulación del 08-12-2026)

| Falla | Activación (bitácora) | Detección | Mecanismo | Tiempo de detección | Post-mortem |
|---|---|---|---|---|---|
| `agenda_silenciosa` | 21:31:25 | 21:32:55 | Alarma CRÍTICA + correo SNS | **1 min 30 s** | 3 h 08 min (reclamo de un cliente) |
| `crm_huerfano` | 21:51:05 | 21:53:44 | Alarma ALTA + correo SNS | **2 min 39 s** | No detectada hasta la sala de crisis |
| `gateway_rechazos` | 21:54:25 | 21:56:58 | Alarma ALTA (% rechazo) + correo SNS | **2 min 33 s** | Sin detección específica: a las 12:45 solo hubo un ticket P3 por pagos lentos, sin escalar |
| `db_lenta` | 21:40:16 | Siguiente refresco del panel | Grafana: p95 de pagos cruza el SLO de 2 s (~2,05 s, amarillo); stock y web suben a 1-2 s | < 1 min (visual, sin notificación) | No detectada |
| `gateway_lento` | 21:46:05 | Siguiente refresco del panel | Grafana: p95 de `gateway-externo` ≈ 9,6 s (rojo, sobre el SLA de 3 s) | < 1 min (visual, sin notificación) | No detectada |

| Recuperación | Fin de la falla (bitácora) | Alarma vuelve a OK | Notificación |
|---|---|---|---|
| `gateway_rechazos` | 22:12:45 | 22:15:58 | Correo OK |
| `crm_huerfano` | 22:15:15 | 22:17:44 | Correo OK |
| `agenda_silenciosa` | 22:17:46 | 22:19:55 | Correo OK |

> La latencia de una alarma de CloudWatch es tiempo real: no se acelera con la simulación (x6).
> Por eso los 1,5 a 2,6 minutos medidos son comparables directamente con las 3 h 08 min del
> post-mortem. Las fallas de latencia (`db_lenta`, `gateway_lento`) se vieron en Grafana pero
> no tienen alarma con notificación: queda como mejora (alarma sobre p95 > 3 s, el SLA).

![Alarma de Agenda](evidencias/cloudwatch/05a-alarma-grafico.png)
![Historial de la alarma](evidencias/cloudwatch/05b-alarma-historial.png)

### 4.4 Estrategia FinOps

- Taxonomía de etiquetas: [`finops/etiquetado.md`](finops/etiquetado.md)
- Proyección financiera: [`finops/proyeccion-financiera.md`](finops/proyeccion-financiera.md)
- Estimación en AWS Pricing Calculator: [ver estimación](https://calculator.aws/#/estimate?id=af766cce5a9b415147c435df5c8156ac48170b54) (USD 37,34 al mes antes de contingencia)

| Resumen | Valor |
|---|---|
| Costo de la observabilidad | USD 41,07/mes ≈ CLP 468.198/año (AWS Pricing Calculator + 10 % de contingencia) |
| Pérdida del INC-2026-1114 | CLP 154.843.440 (≈ CLP 557.000 por minuto) |
| Pérdida evitada por incidente, según cuánto tarde la mitigación | CLP 120,9 millones (45 min) · 109,9 millones (60 min) · 87,9 millones (90 min) |
| Equivalencia de costo | El costo anual equivale a 0,84 min del impacto promedio del incidente histórico |

| Recursos etiquetados (Resource Groups, `Proyecto = AndysMotors`) | Dashboard de CloudWatch (CLI) |
|---|---|
| ![](evidencias/finops/tag-editor.jpg) | ![](evidencias/finops/tags-dashboard-cloudwatch.png) |

El Tag Editor nuevo de la consola usa Resource Explorer, que el Learner Lab no permite; las
etiquetas se verificaron desde Resource Groups y, para el dashboard, con
`aws cloudwatch list-tags-for-resource`.

### 4.5 Evidencias dinámicas: los tres dashboards

Requisitos cumplidos por cada dashboard: ≥ 3 paneles con distintos tipos de visualización,
títulos con unidades, ejes etiquetados y umbrales por color según los SLO. Cada panel
(consulta, unidad, umbrales y motivo) está documentado en
[`monitoreo/grafana/README.md`](monitoreo/grafana/README.md).

| Dashboard | Audiencia | Archivo | Evidencia |
|---|---|---|---|
| Infraestructura | Equipo técnico | [`01-infraestructura.json`](monitoreo/grafana/dashboards/01-infraestructura.json) | Entra `db_lenta`: la latencia p95 se dispara con la CPU en 12-13 % |
| Negocio | Gerencia comercial | [`02-negocio.json`](monitoreo/grafana/dashboards/02-negocio.json) | Agenda en 0 % y oportunidades con cliente cayendo (`crm_huerfano`); luego la recuperación |
| Costos y Pérdidas | Gerencia general | [`03-costos-perdidas.json`](monitoreo/grafana/dashboards/03-costos-perdidas.json) | Normal ($53K/min) → entra la agenda ($4M/min) → peor momento ($46M/min) |

#### Infraestructura
![GIF Infraestructura](evidencias/gif/01-infraestructura.gif)

![Infraestructura, incidente completo](evidencias/grafana/01-infraestructura-incidente-completo.png)

#### Negocio
| Durante la falla | Recuperación |
|---|---|
| ![](evidencias/gif/02-negocio-falla.gif) | ![](evidencias/gif/02b-negocio-recuperacion.gif) |

![Negocio, incidente completo](evidencias/grafana/02-negocio-incidente-completo.png)

#### Costos y Pérdidas
![GIF Costos](evidencias/gif/03-costos-perdidas.gif)

![Costos, incidente completo](evidencias/grafana/03-costos-incidente-completo.png)

> **Sobre los montos en CLP de la simulación:** las fórmulas usan los valores por evento de la
> Gerencia Comercial (post-mortem §4.2), pero el generador de tráfico produce más volumen que el
> sábado real: Logs Insights contó 2.764 agendamientos descartados frente a 486 del incidente.
> Además, el dashboard valoriza **en bruto** (no descuenta las recuperaciones por recontacto ni
> suma costos operativos). Por eso su pérdida acumulada (~CLP 1.000 millones) debe leerse como
> **exposición bruta simulada**; el impacto directo histórico es CLP 154.843.440. Además, "por minuto" se mide en minutos reales, que equivalen a 6 minutos del
> incidente. Lo relevante es que la pérdida se ve en pesos y en tiempo real desde el minuto en
> que empieza cada falla.

Estados más críticos capturados durante la grabación:
[Infraestructura](evidencias/grafana/video-infraestructura-peor-estado.png) ·
[Negocio](evidencias/grafana/video-negocio-peor-estado.png) ·
[Costos](evidencias/grafana/video-costos-peor-estado.png) ·
[Consola de la simulación](evidencias/bitacora/video-consola-simulacion.png).

Bitácora de la simulación: [`evidencias/bitacora/bitacora_incidente.csv`](evidencias/bitacora/bitacora_incidente.csv)

## 5. Conclusiones

1. **La observabilidad orientada al negocio detecta lo que la infraestructura no ve.** La falla
   más cara del incidente real (`agenda_silenciosa`, CLP 76 millones) no genera ninguna señal
   técnica: la Agenda responde 201. Solo la comparación entre agendamientos solicitados y
   confirmados, y el log de descarte convertido en métrica, permitieron detectarla. En la
   simulación la alarma la detectó en **1 min 30 s**, frente a las **3 h 08 min** del 14 de
   noviembre, y notificó a soporte en el mismo segundo.

2. **Las tres fallas de negocio se detectaron en menos de 3 minutos**, con correo automático y
   sin depender del reclamo de un cliente: agenda en 1 min 30 s, CRM en 2 min 39 s y pagos en
   2 min 33 s. A la hora en que el incidente real fue detectado (13:20), la solución ya había
   avisado de las tres.

3. **La CPU es un mal indicador para este tipo de incidente.** Con cinco fallas activas, dos
   SLA de latencia incumplidos (p95 de ~9,6 s frente a 3 s) y la disponibilidad de gateway y
   pagos bajo el 98 %, la CPU nunca superó el 17 %. Confirma la causa raíz del post-mortem.

4. **Traducir las fallas a pesos cambia la prioridad.** El dashboard de Costos y Pérdidas
   muestra la pérdida por minuto en tiempo real. En la simulación, los rechazos del proveedor
   dispararon una alerta automática a soporte en 2 min 33 s, y la lentitud del proveedor quedó
   visible en Grafana (p95 ≈ 9,6 s en rojo) aunque sin notificación. El 14 de noviembre, en cambio,
   el problema de pagos solo generó un ticket P3 por lentitud que nadie escaló.

5. **La inversión se justifica con holgura.** La observabilidad cuesta unos CLP 39.000 al mes
   (CLP 468.198 al año, según AWS Pricing Calculator). Aun suponiendo 90 minutos de exposición
   por falla, evitar un incidente como el del 14 de noviembre ahorra cerca de CLP 88 millones,
   unas 190 veces el costo anual.

**Limitaciones y mejoras pendientes**

- `db_lenta` y `gateway_lento` se ven en Grafana (degradación visible en el siguiente refresco), pero
  no tienen una alarma con notificación. Mejora propuesta: una alarma sobre el p95 de latencia
  mayor a 3 s (el SLA) durante 2 minutos, con aviso por SNS.
- Los montos en CLP de la simulación están inflados por el volumen sintético del generador de
  tráfico y se valorizan en bruto (ver sección 4.5); el modelo de valoración por evento es el del post-mortem.
- El umbral de la alarma de Agenda (3 por minuto) está calibrado para el volumen de la simulación;
  con el volumen real debe bajarse a ≥ 1 descarte en 5 minutos (ver sección 4.3).
- En el Learner Lab todo corre en una sola instancia; en producción el stack de monitoreo debe
  ir en una instancia separada para que una falla de la aplicación no deje ciego al monitoreo.
