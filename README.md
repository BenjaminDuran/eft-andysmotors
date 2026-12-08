# Andys Motors · Plan de mejora de observabilidad tras el INC-2026-1114

**Evaluación Final Transversal · ADY1103 Monitoreo y Observabilidad · Duoc UC**
Autor: Benjamin Durán · Sección ADY1103-002D · Docente: Andrés Sánchez Ossandón

---

## Declaración de uso de Inteligencia Artificial

| Herramienta | Propósito específico | Prompts utilizados |
|---|---|---|
| Claude (Anthropic) | Planificar el desarrollo de la evaluación, generar una primera versión de los archivos de configuración (Prometheus, Grafana, CloudWatch) y de la estructura de este informe. Todo fue revisado, ejecutado y ajustado por el autor en el entorno AWS | 1. "Hazme el paso a paso para realizar el siguiente examen, te adjunté el PDF y las instrucciones del profesor" (con el PDF de instrucciones y el correo del docente) <br> 2. `[COMPLETAR con los demás prompts que uses]` |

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

`[COMPLETAR tras correr simular_incidente.py: qué viste en cada falla, con la bitácora]`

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

`[INSERTAR diagrama: assets/arquitectura.png]`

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

`[INSERTAR captura de Status > Targets con todos UP]`
`[INSERTAR capturas de Q1 a Q5]`

### 4.2 Instrumentación y logs

- Las plataformas exponen métricas RED y de negocio en `/metrics` (prom-client) y escriben logs
  JSON en `/var/log/andysmotors/<plataforma>.log`.
- CloudWatch Agent: [`cloudwatch/amazon-cloudwatch-agent.json`](cloudwatch/amazon-cloudwatch-agent.json)
  → Log Group `/andysmotors/plataformas`, un stream por plataforma, retención 30 días.
- Métricas personalizadas mediante 6 **filtros métricos** (namespace `AndysMotors`), detallados
  en [`cloudwatch/README.md`](cloudwatch/README.md).
- Dashboard unificado: [`cloudwatch/dashboard-unificado.json`](cloudwatch/dashboard-unificado.json)

`[INSERTAR captura del Log Group con los 6 streams]`
`[INSERTAR captura del dashboard unificado de CloudWatch durante la simulación]`

### 4.3 Alarmas, umbrales y notificaciones

| Alarma / umbral | Herramienta | Umbral | Fundamento (SLA/SLO y rubro) |
|---|---|---|---|
| Agendamientos descartados | CloudWatch + SNS | ≥ 3 en 1 min | Lo normal es 0; SLO de éxito ≥ 99 %; cada descarte = CLP 279.720 |
| Oportunidades sin cliente | CloudWatch + SNS | ≥ 2/min por 2 min | Lo normal es 0; el vendedor pierde al cliente (CLP 186.480 c/u) |
| % pagos rechazados | CloudWatch + SNS (metric math) | > 10 % en 2 de 3 min | Tasa normal 4 %; evita repetir el ticket P3 sin escalar |
| Latencia p95 | Grafana (semáforo) | amarillo 2 s / rojo 3 s | SLO ≤ 2 s / SLA ≤ 3 s |
| Disponibilidad | Grafana (semáforo) | verde ≥ 99,5 % / rojo < 99 % | SLO 99,5 % / SLA 99 % |
| Éxito de agenda | Grafana (semáforo) | verde ≥ 99 % / rojo < 98 % | SLO 99 % / SLA 98 % |

`[INSERTAR captura de las alarmas en estado ALARM]`
`[INSERTAR captura del correo de SNS recibido]`

**Tiempos de detección medidos con la bitácora**

| Falla | Hora real (bitácora) | Detección (alarma o panel) | Tiempo de detección | Post-mortem |
|---|---|---|---|---|
| `agenda_silenciosa` ON | `[hh:mm:ss]` | `[hh:mm:ss]` | `[x min]` | 3 h 08 min |
| `db_lenta` ON | | | | No detectada |
| `gateway_lento` ON | | | | No detectada |
| `crm_huerfano` ON | | | | No detectada |
| `gateway_rechazos` ON | | | | 15 min como P3, sin escalar |

### 4.4 Estrategia FinOps

- Taxonomía de etiquetas: [`finops/etiquetado.md`](finops/etiquetado.md)
- Proyección financiera: [`finops/proyeccion-financiera.md`](finops/proyeccion-financiera.md)

| Resumen | Valor |
|---|---|
| Costo de la observabilidad | USD 41,10/mes ≈ CLP 468.540/año |
| Pérdida del INC-2026-1114 | CLP 154.843.440 (≈ CLP 557.000 por minuto) |
| Pérdida evitada con detección temprana (estimación conservadora) | CLP 121,6 millones por incidente |
| Punto de equilibrio | 0,84 min de incidente pagan 1 año de observabilidad |

`[INSERTAR captura de Tag Editor con los recursos etiquetados]`

### 4.5 Evidencias dinámicas: los tres dashboards

Requisitos cumplidos por cada dashboard: ≥ 3 paneles con distintos tipos de visualización,
títulos con unidades, ejes etiquetados y umbrales por color según los SLO.

| Dashboard | Audiencia | Archivo | Evidencia |
|---|---|---|---|
| Infraestructura | Equipo técnico | [`01-infraestructura.json`](monitoreo/grafana/dashboards/01-infraestructura.json) | ![](evidencias/gif/01-infraestructura.gif) |
| Negocio | Gerencia comercial | [`02-negocio.json`](monitoreo/grafana/dashboards/02-negocio.json) | ![](evidencias/gif/02-negocio.gif) |
| Costos y Pérdidas | Gerencia general | [`03-costos-perdidas.json`](monitoreo/grafana/dashboards/03-costos-perdidas.json) | ![](evidencias/gif/03-costos-perdidas.gif) |

Bitácora de la simulación: [`evidencias/bitacora/`](evidencias/bitacora/)

## 5. Conclusiones

`[COMPLETAR con tus resultados reales. Ideas a desarrollar:]`

- La falla más cara (`agenda_silenciosa`, CLP 76 millones) **no tiene señal técnica**: solo una
  métrica de negocio podía detectarla. Con la alarma implementada se detectó en `[x]` minutos
  frente a 3 h 08 min.
- La CPU nunca superó `[x] %` durante la simulación: confirma el hallazgo del post-mortem.
- Traducir las fallas a CLP por minuto habría evitado tratar el problema de pagos como P3.
- La observabilidad cuesta CLP 39.045 al mes; el incidente costó CLP 557.000 por minuto.
