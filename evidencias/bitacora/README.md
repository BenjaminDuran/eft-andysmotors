# Bitácora de la simulación

`bitacora_incidente.csv` es la bitácora original que generó `simular_incidente.py` y se entrega
sin modificar.

| Columna | Contenido |
|---|---|
| `hora_real_local` | Hora local **del servidor**. La EC2 opera en UTC, así que en este archivo es **UTC**, igual que la columna siguiente |
| `hora_real_utc` | Hora UTC en formato ISO 8601 |
| `segundos_desde_inicio` | Segundos reales desde que partió la simulación |
| `hora_incidente` | Hora equivalente del incidente del 14-nov (velocidad x6) |
| `tipo`, `escenario`, `accion` | Tipo de evento (hito, escenario, tráfico), falla afectada y ON/OFF |
| `descripcion`, `resultado` | Qué pasó y la respuesta de las plataformas |

**Para hora de Chile, restar 3 horas.** Ejemplo: `00:31:25` UTC del 09-12 = **21:31:25** del
08-12 en Chile (activación de `agenda_silenciosa`). Todas las horas del README están en hora de Chile.
