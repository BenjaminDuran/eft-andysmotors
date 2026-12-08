# Taxonomía de etiquetado FinOps (AC-6)

Todas las claves usan PascalCase y los valores minúsculas sin espacios, para que Cost Explorer
las agrupe sin duplicados (`Lab` y `lab` serían dos valores distintos).

| Clave | Valor | Para qué sirve |
|---|---|---|
| `Proyecto` | `AndysMotors` | Agrupa todo el gasto del caso |
| `Ambiente` | `lab` (`dev`, `qa`, `prod` en la empresa real) | Separa lo productivo de lo de pruebas |
| `CentroCosto` | `TI-Observabilidad` | A qué presupuesto se carga el gasto |
| `Propietario` | `ingeniero-observabilidad` | A quién preguntar por el recurso |
| `Criticidad` | `alta` | Prioridad ante incidentes y recortes |
| `Componente` | `computo`, `logs`, `notificaciones`, `alarmas`, `dashboards` | Desglose del costo dentro del proyecto |
| `Origen` | `EFT-ADY1103` | Trazabilidad de quién creó el recurso |
| `Name` | `andys-motors-eft` | Nombre visible en la consola (solo EC2) |

## Recursos etiquetados

| Recurso | Componente | Cómo se etiquetó |
|---|---|---|
| Instancia EC2 | `computo` | `aws ec2 create-tags` (script) |
| Volumen EBS | `computo` | `aws ec2 create-tags` (script) |
| Grupo de seguridad | `computo` | `aws ec2 create-tags` (script) |
| Log Group `/andysmotors/plataformas` | `logs` | `aws logs tag-resource` (script) |
| Tópico SNS `andysmotors-soporte-alertas` | `notificaciones` | `--tags` en `create-topic` |
| 3 alarmas `AndysMotors-*` | `alarmas` | `--tags` en `put-metric-alarm` |
| Dashboard unificado | `dashboards` | `aws cloudwatch tag-resource` (si el lab lo permite) |

## Activar las etiquetas para costos

Billing and Cost Management > **Cost allocation tags** > seleccionar `Proyecto`, `CentroCosto`
y `Componente` > **Activate**. En el Learner Lab esta pantalla puede estar bloqueada: si es así,
documéntalo con una captura y muestra las etiquetas desde **Resource Groups & Tag Editor**
(buscar `Proyecto = AndysMotors`, todas las regiones, todos los tipos de recurso).
