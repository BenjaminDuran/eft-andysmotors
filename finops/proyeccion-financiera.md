# Proyección financiera: costo de la observabilidad vs. pérdidas del INC-2026-1114

> Precios de referencia on-demand en `us-east-1` (región del Learner Lab). **Antes de entregar,
> valida cada línea en [AWS Pricing Calculator](https://calculator.aws/) y reemplaza el enlace
> de la estimación guardada aquí:** `<enlace a tu estimación>`.
> Tipo de cambio del post-mortem: 1 USD = CLP 950.

## 1. Costo mensual del entorno de observabilidad (escenario producción)

Supuesto: en producción el stack Prometheus + Grafana corre en una instancia **dedicada**
(separada de las plataformas, para que una falla de la aplicación no ciegue el monitoreo).

| Componente | Cálculo | USD/mes |
|---|---|---:|
| EC2 t3.medium (Prometheus, Grafana, node_exporter) | 730 h × 0,0416 | 30,37 |
| EBS gp3 20 GiB (TSDB con retención de 15 días / 2 GB) | 20 × 0,08 | 1,60 |
| CloudWatch Logs: ingesta | 5 GB × 0,50 | 2,50 |
| CloudWatch Logs: almacenamiento (retención 30 días) | 5 GB × 0,03 | 0,15 |
| Métricas personalizadas (6 filtros métricos + 2 del agente) | 8 × 0,30 | 2,40 |
| Alarmas estándar | 3 × 0,10 | 0,30 |
| Dashboard de CloudWatch | 1 (los 3 primeros son gratis) | 0,00 |
| Consultas Logs Insights | 10 GB escaneados × 0,005 | 0,05 |
| Notificaciones SNS por correo | primeras 1.000 gratis | 0,00 |
| **Subtotal** | | **37,37** |
| Contingencia 10 % (crecimiento de logs, transferencia) | | 3,74 |
| **Total mensual** | | **USD 41,10 ≈ CLP 39.045** |
| **Total anual** | | **USD 493,26 ≈ CLP 468.540** |

## 2. Pérdida del incidente sin observabilidad (post-mortem §4.3)

| Indicador | Valor |
|---|---:|
| Impacto directo total | CLP 154.843.440 |
| Ventana de impacto (10:12 a 14:50) | 278 min |
| **Pérdida promedio por minuto** | **≈ CLP 557.000** |
| MTTD / MTTR | 3 h 08 min / 4 h 38 min |

## 3. Pérdida proyectada con la observabilidad implementada

Supuesto conservador: cada falla dura como máximo **45 minutos** = detección por alarma
(≤ 5 min, medida con la bitácora) + reconocimiento (15 min, el MTTA del post-mortem) +
mitigación (25 min). Las pérdidas se escalan proporcionalmente al tiempo de exposición.

| Concepto | Sin observabilidad | Con observabilidad (45 min por falla) | Cálculo |
|---|---:|---:|---|
| Agenda | 76.083.840 | 12.315.729 | 486 × 45/278 = 78,7 perdidos; 56 % sin recuperar = 44,0 × 279.720 |
| CRM | 12.121.200 | 3.773.326 | 163 × 45/145 = 50,6 huérfanas; 40 % sin recontacto × 186.480 |
| Pagos | 53.213.400 | 14.966.269 | 53.213.400 × 45/160 |
| Costos operativos | 13.425.000 | 2.173.112 | 13.425.000 × 45/278 |
| **Total** | **154.843.440** | **33.228.436** | |
| **Pérdida evitada por incidente** | | **CLP 121.615.004** | **−78,5 %** |

## 4. Relación costo-beneficio

| Indicador | Valor |
|---|---:|
| Costo anual de la observabilidad | CLP 468.540 |
| Pérdida evitada en **un** incidente como el del 14-nov | CLP 121.615.004 |
| **Retorno (pérdida evitada ÷ costo anual)** | **≈ 260 veces** |
| **Punto de equilibrio** | **0,84 minutos** de incidente pagan un año completo de observabilidad |

**Mensaje para la gerencia:** la observabilidad cuesta menos de CLP 40.000 al mes. Cada minuto
de un incidente como el del 14 de noviembre cuesta cerca de CLP 557.000. Con detección en
minutos y no en horas, un solo incidente evitado paga más de 200 años de la plataforma.

## 5. Optimizaciones FinOps aplicadas

- Retención de 30 días en el Log Group (un grupo que nunca expira crece sin límite).
- Retención de 15 días / 2 GB en Prometheus: el detalle fino vive poco; lo histórico va a CloudWatch.
- Filtros métricos solo sobre eventos de negocio (6 métricas), sin dimensiones de alta cardinalidad.
- Solo 1 dashboard de CloudWatch (capa gratuita: 3) y el resto en Grafana (sin costo de licencia).
- Etiquetado `CentroCosto=TI-Observabilidad` para medir el gasto real en Cost Explorer.
- Opción de ahorro: Savings Plan de 1 año para la EC2 de monitoreo (≈ 30 % menos).
