# Proyección financiera: costo de la observabilidad vs. pérdidas del INC-2026-1114

> Estimación hecha en **AWS Pricing Calculator** (región `us-east-1`, la del Learner Lab), el
> 08-12-2026. Tipo de cambio del post-mortem: 1 USD = CLP 950.
> Estimación compartida: [https://calculator.aws/#/estimate?id=af766cce5a9b415147c435df5c8156ac48170b54](https://calculator.aws/#/estimate?id=af766cce5a9b415147c435df5c8156ac48170b54)
>
> ![Resumen en AWS Pricing Calculator](../evidencias/finops/pricing-calculator-resumen.jpg)

## 1. Costo mensual del entorno de observabilidad (escenario producción)

Supuesto: en producción el stack Prometheus + Grafana corre en una instancia **dedicada**
(separada de las plataformas, para que una falla de la aplicación no ciegue el monitoreo).

| Servicio | Configuración en la calculadora | USD/mes |
|---|---|---:|
| Amazon EC2 | 1 × t3.medium Linux, On-Demand, 100 % de uso (730 h × 0,0416) + EBS gp3 20 GB | 31,97 |
| Amazon CloudWatch | 8 métricas (6 filtros + 2 del agente), 5 GB de logs ingeridos con retención de 1 mes, 10 GB escaneados por Logs Insights, 1 dashboard (capa gratuita), 4 métricas en alarmas estándar (agenda, CRM y 2 de la alarma de pagos con metric math) | 5,37 |
| Amazon SNS | 100 publicaciones y 100 correos al mes (dentro de la capa gratuita) | 0,00 |
| **Total calculadora** | | **37,34** |
| Contingencia 10 % (crecimiento de logs, transferencia) | | 3,73 |
| **Total mensual** | | **USD 41,07 ≈ CLP 39.017** |
| **Total anual** | | **USD 492,84 ≈ CLP 468.198** |

El dashboard de Costos y Pérdidas que se entrega ya usa estas cifras (CLP 39.017 al mes y
CLP 468.198 al año). Las capturas y GIF de la simulación muestran la estimación preliminar
(USD 41,10 ≈ CLP 39.045 al mes), que se ve igual en pantalla ($39K); la diferencia es menor
al 0,1 %.

## 2. Pérdida del incidente sin observabilidad (post-mortem §4.3)

| Indicador | Valor |
|---|---:|
| Impacto directo total | CLP 154.843.440 |
| Ventana de impacto (10:12 a 14:50) | 278 min |
| **Pérdida promedio por minuto** | **≈ CLP 557.000** |
| MTTD / MTTR | 3 h 08 min / 4 h 38 min |

## 3. Pérdida proyectada con la observabilidad implementada

**Método.** Cada componente parte de su monto **neto** del post-mortem (§4.3, que ya descuenta
recuperaciones y la tasa normal de rechazo) y se escala linealmente según los minutos que la
falla queda expuesta antes de mitigarse, sobre la ventana histórica de esa falla:

| Componente | Base neta (post-mortem) | Ventana histórica | Fórmula |
|---|---:|---:|---|
| Agenda | 76.083.840 | 278 min (10:12-14:50) | 76.083.840 × D / 278 |
| CRM | 12.121.200 | 145 min (12:10-14:35) | 12.121.200 × D / 145 |
| Pagos | 53.213.400 | 160 min (11:40-14:20) | 53.213.400 × D / 160 |
| Recontacto + compensaciones | 12.600.000 | 278 min (dependen de los agendamientos perdidos) | 12.600.000 × D / 278 |
| Sala de crisis | 825.000 | — | Fijo: se asume que igual se convoca |

**D = minutos de exposición por falla.** Lo medido es solo la detección: entre 1 min 30 s y
2 min 39 s en la simulación (README §4.3). El tiempo de respuesta y mitigación es un
**supuesto**, por eso se presentan tres escenarios:

| Concepto (CLP) | Sin observabilidad | D = 45 min | D = 60 min | D = 90 min |
|---|---:|---:|---:|---:|
| Agenda | 76.083.840 | 12.315.729 | 16.420.973 | 24.631.459 |
| CRM | 12.121.200 | 3.761.752 | 5.015.669 | 7.523.503 |
| Pagos | 53.213.400 | 14.966.269 | 19.955.025 | 29.932.538 |
| Recontacto + compensaciones | 12.600.000 | 2.039.568 | 2.719.424 | 4.079.137 |
| Sala de crisis | 825.000 | 825.000 | 825.000 | 825.000 |
| **Total** | **154.843.440** | **33.908.318** | **44.936.091** | **66.991.637** |
| **Pérdida evitada** | | **120.935.122 (−78,1 %)** | **109.907.349 (−71,0 %)** | **87.851.803 (−56,7 %)** |

Límites del modelo: supone pérdida uniforme durante la ventana (la tarde tuvo más tráfico que
la mañana) y no incluye el daño reputacional (38 reseñas de una estrella en 48 horas).

## 4. Relación costo-beneficio

| Indicador | D = 45 min | D = 60 min | D = 90 min |
|---|---:|---:|---:|
| Costo anual de la observabilidad | CLP 468.198 | CLP 468.198 | CLP 468.198 |
| Pérdida evitada en **un** incidente como el del 14-nov | CLP 120.935.122 | CLP 109.907.349 | CLP 87.851.803 |
| **Retorno (pérdida evitada ÷ costo anual)** | **≈ 258 veces** | **≈ 235 veces** | **≈ 188 veces** |

**Equivalencia de costo:** el costo anual (CLP 468.198) equivale a **0,84 minutos** del impacto
promedio del incidente histórico (CLP 154.843.440 / 278 min ≈ CLP 557.000 por minuto). Es una
equivalencia sobre la pérdida bruta promedio, no una medición.

**Mensaje para la gerencia:** la observabilidad cuesta unos CLP 39.000 al mes. Incluso en el
escenario más pesimista (90 minutos por falla), evitar un solo incidente como el del 14 de
noviembre ahorra cerca de CLP 88 millones, casi 190 veces su costo anual.

## 5. Optimizaciones FinOps aplicadas

- Retención de 30 días en el Log Group (un grupo que nunca expira crece sin límite).
- Retención de 15 días / 2 GB en Prometheus: el detalle fino vive poco; lo histórico va a CloudWatch.
- Filtros métricos solo sobre eventos de negocio (6 métricas), sin dimensiones de alta cardinalidad.
- Solo 1 dashboard de CloudWatch (capa gratuita: 3) y el resto en Grafana (sin costo de licencia).
- Etiquetado `CentroCosto=TI-Observabilidad` para medir el gasto real en Cost Explorer.
- Opción de ahorro: Savings Plan de 1 año para la EC2 de monitoreo (≈ 30 % menos).
