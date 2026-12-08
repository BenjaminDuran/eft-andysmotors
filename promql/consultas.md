# Consultas PromQL

Todas las métricas de las plataformas traen la etiqueta `servicio`. Ventana `[1m]` en paneles
en vivo (reacciona rápido) y `[5m]` en los SLI (más estable). Las agregaciones usan
`sum by (...)` **antes** de `histogram_quantile` para calcular el percentil sobre el total y no
sobre cada instancia.

## A. Consultas orientadas a fallas de infraestructura (mínimo exigido: 3)

### Q1 · Latencia p95 por plataforma — detecta `db_lenta`
```promql
histogram_quantile(0.95,
  sum by (servicio, le) (rate(http_request_duration_seconds_bucket[1m])))
```
Umbral: SLO 2 s (amarillo), SLA 3 s (rojo). Con `db_lenta` suben stock, agenda, crm y pagos a
la vez: el problema es común a todas → la base de datos.

### Q2 · Latencia p95 de dependencias — aísla `gateway_lento`
```promql
histogram_quantile(0.95,
  sum by (destino, le) (rate(dependencia_request_duration_seconds_bucket[1m])))
```
Si sube solo `destino="gateway-externo"` mientras la CPU sigue normal, el cuello de botella es
el proveedor externo y no nuestra infraestructura.

### Q3 · Disponibilidad técnica por plataforma (%) — detecta errores 5xx
```promql
100 * (1 - (
  (sum by (servicio) (rate(http_requests_total{status_code=~"5.."}[5m]))
     or sum by (servicio) (rate(http_requests_total[5m])) * 0)
  / sum by (servicio) (rate(http_requests_total[5m]))))
```
El `or ... * 0` evita que una plataforma sin errores desaparezca del panel (queda en 100 %).
SLO 99,5 %, SLA 99 %.

### Q4 · Respuestas 402 de pagos — detecta `gateway_rechazos`
```promql
sum by (servicio, status_code) (rate(http_requests_total{status_code=~"4..|5.."}[1m]))
```

### Q5 · Recursos de la EC2 (node_exporter)
```promql
100 - avg(rate(node_cpu_seconds_total{mode="idle"}[1m])) * 100          # CPU %
(1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100  # Memoria %
count(up == 0) or vector(0)                                              # Targets caídos
```
Sirven para demostrar el hallazgo del post-mortem: **la CPU no se mueve** durante el incidente.

## B. Consultas de negocio

```promql
# Éxito de agenda (%) - detecta agenda_silenciosa (la falla que no tiene señal técnica)
100 * sum(rate(agendamientos_confirmados_total[5m])) / sum(rate(agendamientos_solicitados_total[5m]))

# Oportunidades vinculadas (%) - detecta crm_huerfano
100 * sum(rate(oportunidades_vinculadas_total[5m])) / sum(rate(oportunidades_creadas_total[5m]))

# Visitas perdidas por sucursal en el rango visible
sum by (sucursal) (increase(agendamientos_solicitados_total[$__range]))
  - sum by (sucursal) (increase(agendamientos_confirmados_total[$__range]))
```

## C. Consultas de pérdidas en CLP (reglas de grabación en `monitoreo/prometheus/reglas/`)

```promql
negocio:perdida_agenda_clp:por_minuto   # (solicitados - confirmados)/min × 279.720
negocio:perdida_crm_clp:por_minuto      # (creadas - vinculadas)/min × 186.480
negocio:perdida_pagos_clp:por_minuto    # (fallidos - 4 % del total)/min × 0,22 × 1.132.200
negocio:perdida_total_clp:por_minuto    # suma de las tres

# Pérdida acumulada en el rango visible (las reglas se evalúan cada 15 s → /4 pasa a CLP)
sum_over_time(negocio:perdida_total_clp:por_minuto[$__range]) / 4
```

## Evidencias

| Consulta | Captura |
|---|---|
| Q1 | `evidencias/promql/q1-latencia-p95.png` |
| Q2 | `evidencias/promql/q2-dependencias.png` |
| Q3 | `evidencias/promql/q3-disponibilidad.png` |
| Q4 | `evidencias/promql/q4-errores.png` |
| Q5 | `evidencias/promql/q5-ec2.png` |

Captura cada una en **Prometheus > Graph** (pestaña *Graph*) con la falla correspondiente
encendida, de modo que se vea el cambio.
