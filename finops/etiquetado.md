# Taxonomía de etiquetado FinOps (AC-6)

Las claves usan PascalCase y los valores no llevan espacios (se usan guiones). Cada valor se
escribe siempre igual, con las mismas mayúsculas, porque Cost Explorer distingue mayúsculas de
minúsculas (`Lab` y `lab` serían dos valores distintos): por ejemplo, siempre `AndysMotors`,
`TI-Observabilidad` y `lab`.

| Clave | Valor | Para qué sirve |
|---|---|---|
| `Proyecto` | `AndysMotors` | Agrupa todo el gasto del caso |
| `Ambiente` | `lab` (`dev`, `qa`, `prod` en la empresa real) | Separa lo productivo de lo de pruebas |
| `CentroCosto` | `TI-Observabilidad` | A qué presupuesto se carga el gasto |
| `Propietario` | `ingeniero-observabilidad` | A quién preguntar por el recurso |
| `Criticidad` | `alta` | Prioridad ante incidentes y recortes |
| `Componente` | `computo`, `logs`, `notificaciones`, `alarmas`, `dashboards` | Desglose del costo dentro del proyecto |
| `Origen` | `EFT-ADY1103` | Trazabilidad de quién creó el recurso |
| `Name` | `andys-motors-eft` | Nombre visible en la consola. Se aplica a la instancia, su volumen EBS y su grupo de seguridad (los tres reciben las mismas etiquetas en un solo `create-tags`) |

## Recursos etiquetados

| Recurso | Componente | Cómo se etiquetó |
|---|---|---|
| Instancia EC2 | `computo` | `aws ec2 create-tags` (script) |
| Volumen EBS | `computo` | `aws ec2 create-tags` (script) |
| Grupo de seguridad | `computo` | `aws ec2 create-tags` (script) |
| Log Group `/andysmotors/plataformas` | `logs` | `aws logs tag-resource` (script) |
| Tópico SNS `andysmotors-soporte-alertas` | `notificaciones` | `--tags` en `create-topic` |
| 3 alarmas `AndysMotors-*` | `alarmas` | `--tags` en `put-metric-alarm` |
| Dashboard unificado | `dashboards` | `aws cloudwatch tag-resource` (script). No aparece en Tag Editor; verificado con `list-tags-for-resource` (`evidencias/finops/tags-dashboard-cloudwatch.png`) |

## Activar las etiquetas para costos

> **Limitación en esta entrega:** la infraestructura del Learner Lab ya fue eliminada, así que no
> quedó una captura de la pantalla de *Cost allocation tags*. La aplicación de las etiquetas está
> acreditada con Resource Groups y con la CLI (ver README §4.4).

Billing and Cost Management > **Cost allocation tags** > seleccionar `Proyecto`, `CentroCosto`
y `Componente` > **Activate**. En el Learner Lab esta pantalla puede estar bloqueada: si es así,
documéntalo con una captura y muestra las etiquetas desde **Resource Groups & Tag Editor**
(buscar `Proyecto = AndysMotors`, todas las regiones, todos los tipos de recurso).
