# Dashboards de Grafana (explicados panel por panel)

Los JSON de Grafana no admiten comentarios, así que aquí se documenta cada panel: qué consulta usa, en qué unidad se muestra, qué umbrales de color tiene y por qué. Los archivos se cargan solos al iniciar Grafana (`provisioning/`).

## Ajustes comunes a los tres dashboards

| Campo del JSON | Valor | Por qué |
|---|---|---|
| `datasource.uid` | `prometheus` | Coincide con el `uid` fijo de `provisioning/datasources/prometheus.yml`; así los paneles encuentran la fuente sin configurarla a mano |
| `refresh` | `10s` | Durante la simulación cada falla se nota en menos de un minuto; con 15 s de scrape, refrescar cada 10 s no deja datos sin mostrar |
| `time` | `now-90m` | La simulación dura ~62 min reales: 90 min la cubren completa con margen antes y después. Para revisar un periodo exacto se usa el selector de tiempo en modo *Absolute* (por ejemplo, 21:15 a 22:25 del 08-12) |
| `timezone` | `browser` | Muestra la hora de Chile del navegador, para comparar con la bitácora |
| `schemaVersion` / `editable` | `39` / `true` | Formato de Grafana 11; editable para ajustar paneles en vivo (los cambios se exportan y reemplazan el JSON) |
| `reduceOptions.calcs` | `lastNotNull` | Los gauges y stats muestran el último valor válido: el estado actual, que es lo que se mira en vivo |
| `legendFormat` | `{{servicio}}`, `{{destino}}`, etc. | Nombra cada serie con su etiqueta para que la leyenda diga "pagos" o "gateway-externo" y no la consulta completa |
| `thresholdsStyle` | `line+area` | Dibuja el umbral sobre el gráfico de series, para ver cuándo se cruzó el SLO o el SLA |
| `[1m]` en paneles en vivo, `[5m]` en SLI | — | Ventana corta para reaccionar rápido; ventana de 5 min para los porcentajes de SLO, que con 1 min oscilan demasiado |
| `$__range` | rango visible | Los totales ("período visible") se recalculan según el rango que se elija arriba a la derecha |

## Infraestructura (`01-infraestructura.json`)

**Audiencia y propósito:** Estado técnico de la plataforma: EC2 (node_exporter) y métricas RED por plataforma. Audiencia: equipo técnico.

| Panel | Tipo | Consulta PromQL | Unidad | Umbrales | Por qué |
|---|---|---|---|---|---|
| CPU EC2 (%) | Gauge (medidor) | `100 - avg(rate(node_cpu_seconds_total{mode="idle"}[1m])) * 100` | `percent` | green base · yellow ≥ 70 · red ≥ 85 | Uso de CPU de la instancia. Umbral: 70 % amarillo, 85 % rojo. |
| Memoria EC2 (%) | Gauge (medidor) | `(1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100` | `percent` | green base · yellow ≥ 75 · red ≥ 90 | Memoria usada = 1 - MemAvailable/MemTotal. t3.medium = 4 GB. |
| Disco raíz EC2 (%) | Gauge (medidor) | `(1 - node_filesystem_avail_bytes{mountpoint="/",fstype!="rootfs"} / node_filesystem_size_bytes{mountpoint="/",fstype!="rootfs"}) * 100` | `percent` | green base · yellow ≥ 75 · red ≥ 90 | Uso del filesystem raíz. |
| Targets caídos | Stat (número grande) | `count(up == 0) or vector(0)` | `short` | green base · red ≥ 1 | Cantidad de targets de Prometheus con up == 0. Debe ser 0. |
| Latencia p95 por plataforma (s) | Serie de tiempo | `histogram_quantile(0.95, sum by (servicio, le) (rate(http_request_duration_seconds_bucket[1m])))` | `s` | green base · yellow ≥ 2 · red ≥ 3 | histogram_quantile(0.95) sobre http_request_duration_seconds. SLO ≤ 2 s (amarillo), SLA ≤ 3 s (rojo). |
| Latencia p95 de dependencias (s) | Serie de tiempo | `histogram_quantile(0.95, sum by (destino, le) (rate(dependencia_request_duration_seconds_bucket[1m])))` | `s` | green base · yellow ≥ 2 · red ≥ 3 | Lo que tarda OTRA plataforma o el proveedor externo en responder. Detecta gateway_lento y db_lenta aunque la CPU esté normal. |
| Tasa de peticiones por plataforma (req/s) | Serie de tiempo | `sum by (servicio) (rate(http_requests_total[1m]))` | `reqps` | green base | Rate: sum by (servicio) (rate(http_requests_total[1m])). |
| Disponibilidad técnica por plataforma (%) | Barras horizontales | `100 * (1 - (sum by (servicio) (rate(http_requests_total{status_code=~"5.."}[5m])) or sum by (servicio) (rate(http_requests_total[5m])) * 0) / sum by (servicio) (rate(http_requests_total[5m])))` | `percent` | red base · yellow ≥ 99 · green ≥ 99.5 | Respuestas no-5xx / totales, ventana 5 min. SLO ≥ 99,5 % (verde), SLA ≥ 99 % (amarillo), < 99 % rojo. |
| Respuestas de error por código (resp/s) | Serie de tiempo | `sum by (servicio, status_code) (rate(http_requests_total{status_code=~"4..\|5.."}[1m]))` | `reqps` | green base | 4xx y 5xx por plataforma y código. El 402 de pagos revela gateway_rechazos; el 502 errores del proveedor. |

## Negocio (`02-negocio.json`)

**Audiencia y propósito:** ¿Se concretan los agendamientos, las oportunidades y los pagos? Audiencia: gerencia comercial.

| Panel | Tipo | Consulta PromQL | Unidad | Umbrales | Por qué |
|---|---|---|---|---|---|
| Visitas agendadas que sí quedaron registradas (%) | Gauge (medidor) | `negocio:agenda_exito:ratio_rate5m` | `percent` | red base · yellow ≥ 98 · green ≥ 99 | De cada 100 visitas que piden los clientes, cuántas quedan realmente guardadas. Meta ≥ 99 %, compromiso ≥ 98 %. |
| Oportunidades con cliente asignado (%) | Gauge (medidor) | `negocio:crm_vinculacion:ratio_rate5m` | `percent` | red base · yellow ≥ 95 · green ≥ 99 | De cada 100 oportunidades comerciales creadas, cuántas tienen un cliente asociado que el vendedor pueda contactar. |
| Pagos fallidos (%) | Stat (número grande) | `negocio:pagos_fallidos:ratio_rate5m` | `percent` | green base · yellow ≥ 6 · red ≥ 10 | (Rechazados + errores) ÷ total de pagos, ventana de 5 min. Línea base: el post-mortem (§4.3) considera esperable que falle el 4 % del total de pagos. Amarillo en 6 % (1,5 veces lo normal) y rojo en 10 % (2,5 veces). No es la misma condición que la alarma de CloudWatch, que mide solo rechazos 402 en 2 de 3 periodos de 1 min. |
| Visitas pedidas vs. visitas registradas (por minuto) | Serie de tiempo | `sum(increase(agendamientos_solicitados_total[1m]))`<br>`sum(increase(agendamientos_confirmados_total[1m]))` | `short` | green base | Si la línea 'Registradas' se aplana mientras 'Pedidas' sigue subiendo, los clientes reciben confirmaciones falsas. |
| Oportunidades creadas vs. con cliente (por minuto) | Serie de tiempo | `sum(increase(oportunidades_creadas_total[1m]))`<br>`sum(increase(oportunidades_vinculadas_total[1m]))` | `short` | green base | Si 'Con cliente' deja de seguir a 'Creadas', los vendedores no ven a sus clientes. |
| Pagos por resultado (por minuto) | Serie de tiempo | `sum by (resultado) (increase(pagos_total[1m]))` | `short` | green base | Pagos aprobados, rechazados y con error. Un salto de rechazados indica problemas del proveedor de pagos. |
| Visitas perdidas por sucursal (período visible) | Barras horizontales | `sum by (sucursal) (increase(agendamientos_solicitados_total[$__range])) - sum by (sucursal) (increase(agendamientos_confirmados_total[$__range]))` | `short` | green base · yellow ≥ 1 · red ≥ 10 | Visitas confirmadas al cliente que no quedaron registradas, por sucursal. |
| Monto cobrado (período visible) | Stat (número grande) | `sum(increase(monto_transado_clp_total[$__range]))` | `currency:$` | blue base | Pesos efectivamente aprobados en reservas y pies. |

## Costos y Pérdidas (`03-costos-perdidas.json`)

**Audiencia y propósito:** Pérdida en CLP en tiempo real junto al costo de la observabilidad. Audiencia: gerencia general y finanzas.

| Panel | Tipo | Consulta PromQL | Unidad | Umbrales | Por qué |
|---|---|---|---|---|---|
| Pérdida estimada ahora (CLP por minuto) | Stat (número grande) | `negocio:perdida_total_clp:por_minuto` | `currency:$` | green base · yellow ≥ 100.000 · red ≥ 500.000 | Ventas que se dejan de concretar por minuto, valorizadas con los parámetros de la Gerencia Comercial (post-mortem §4.2). |
| Pérdida acumulada (período visible, CLP) | Stat (número grande) | `sum_over_time(negocio:perdida_total_clp:por_minuto[$__range]) / 4` | `currency:$` | green base · yellow ≥ 468.198 · red ≥ 5.000.000 | Exposición bruta simulada: suma de las pérdidas de agenda, CRM y pagos en el rango visible, sin descontar recuperaciones. Amarillo: ya supera el costo anual de la observabilidad. Rojo: supera CLP 5 millones (≈ 9 minutos del impacto promedio histórico). |
| Costo mensual de la observabilidad (CLP) | Stat (número grande) | `vector(39017)` | `currency:$` | blue base | AWS Pricing Calculator (USD 37,34) + 10 % de contingencia = USD 41.07/mes × CLP 950 (EC2 de monitoreo, CloudWatch Logs, métricas, alarmas, SNS). |
| Pérdida por minuto según origen (CLP/min) | Serie de tiempo | `negocio:perdida_agenda_clp:por_minuto`<br>`negocio:perdida_crm_clp:por_minuto`<br>`negocio:perdida_pagos_clp:por_minuto` | `currency:$` | green base · red ≥ 500.000 | Agenda: visitas no registradas × 279.720. CRM: oportunidades sin cliente × 186.480. Pagos: fallidos sobre el 4 % normal × 22 % abandono × 1.132.200. |
| Distribución de la pérdida (período visible) | Dona | `sum_over_time(negocio:perdida_agenda_clp:por_minuto[$__range]) / 4`<br>`sum_over_time(negocio:perdida_crm_clp:por_minuto[$__range]) / 4`<br>`sum_over_time(negocio:perdida_pagos_clp:por_minuto[$__range]) / 4` | `currency:$` | — | Qué parte de la pérdida acumulada explica cada falla. |
| Minutos de incidente que pagan 1 año de observabilidad | Stat (número grande) | `vector(468198 / (154843440 / 278))` | `m` | green base | Equivalencia de costo: costo anual de la observabilidad ÷ impacto promedio por minuto del incidente histórico (CLP 154.843.440 / 278 min ≈ CLP 557.000/min). No es una medición. |
| Costo anual observabilidad vs. pérdida del INC-2026-1114 (CLP) | Barras horizontales | `vector(468198)`<br>`vector(154843440)` | `currency:$` | green base · red ≥ 10.000.000 | Comparación en la misma escala: lo que cuesta ver vs. lo que costó no ver. |

## Unidades

| Unidad | Significado |
|---|---|
| `percent` | Porcentaje 0-100 |
| `s` | Segundos (las latencias vienen de histogramas en segundos) |
| `reqps` | Peticiones por segundo |
| `short` | Número sin unidad, con abreviación (K, M) |
| `currency:$` | Pesos chilenos con abreviación ($39K, $1B) |
| `m` | Minutos |
