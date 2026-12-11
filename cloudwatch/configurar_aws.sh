#!/usr/bin/env bash
# =============================================================================
# configurar_aws.sh - Andys Motors (EFT ADY1103)
# -----------------------------------------------------------------------------
# Crea, desde la propia EC2 (credenciales del LabInstanceProfile, sin claves en
# el codigo), todo lo de AWS que pide el encargo:
#   1. Log Group /andysmotors/plataformas con retencion de 30 dias y tags.
#   2. Filtros metricos: convierten eventos de log en metricas personalizadas
#      del namespace "AndysMotors".
#   3. Topico SNS + suscripcion por correo para soporte.
#   4. Tres alarmas de negocio ligadas a esas metricas personalizadas.
#   5. Dashboard unificado de CloudWatch (logs + metricas + alarmas).
#   6. Etiquetado FinOps de instancia, volumen, SG, Log Group, SNS y alarmas.
#
# Uso (en la EC2, DESPUES de instalar el CloudWatch Agent):
#   chmod +x configurar_aws.sh
#   ./configurar_aws.sh tu_correo@duocuc.cl
# Luego CONFIRMA la suscripcion en el correo que llega de AWS Notifications.
# Es idempotente: se puede volver a ejecutar sin duplicar recursos.
# =============================================================================
set -euo pipefail

CORREO="${1:?Uso: ./configurar_aws.sh tu_correo@dominio.cl}"
DIR="$(cd "$(dirname "$0")" && pwd)"

# --- Datos de la instancia (IMDSv2: pide un token antes de leer metadatos) ---
TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
meta() { curl -s -H "X-aws-ec2-metadata-token: $TOKEN" "http://169.254.169.254/latest/meta-data/$1"; }
INSTANCE_ID=$(meta instance-id)
REGION=$(meta placement/region)
export AWS_DEFAULT_REGION="$REGION"
CUENTA=$(aws sts get-caller-identity --query Account --output text)

LOG_GROUP="/andysmotors/plataformas"
NS="AndysMotors"                       # namespace de las metricas personalizadas
TOPICO="andysmotors-soporte-alertas"
DASHBOARD="AndysMotors-INC-2026-1114-Unificado"

# --- Taxonomia FinOps (ver finops/etiquetado.md) -----------------------------
# Claves comunes a todos los recursos; "Componente" cambia segun el recurso.
TAGS_COMUNES=(
  "Proyecto=AndysMotors"
  "Ambiente=lab"
  "CentroCosto=TI-Observabilidad"
  "Propietario=ingeniero-observabilidad"
  "Criticidad=alta"
  "Origen=EFT-ADY1103"
)
# Formatos que pide cada servicio de AWS
tags_kv()   { local c=$1; for t in "${TAGS_COMUNES[@]}" "Componente=$c"; do printf 'Key=%s,Value=%s ' "${t%%=*}" "${t#*=}"; done; }
tags_map()  { local c=$1; local s=""; for t in "${TAGS_COMUNES[@]}" "Componente=$c"; do s+="${t%%=*}=${t#*=},"; done; echo "${s%,}"; }

echo "== Instancia $INSTANCE_ID | region $REGION | cuenta $CUENTA"

# =============================================================================
# 1. Log Group: retencion + tags
# =============================================================================
echo "== 1. Log Group $LOG_GROUP"
aws logs create-log-group --log-group-name "$LOG_GROUP" 2>/dev/null || echo "   (ya existia: lo creo el CloudWatch Agent)"
# Retencion de 30 dias: un grupo que nunca expira es un hallazgo de costo (EP4).
aws logs put-retention-policy --log-group-name "$LOG_GROUP" --retention-in-days 30
aws logs tag-resource \
  --resource-arn "arn:aws:logs:$REGION:$CUENTA:log-group:$LOG_GROUP" \
  --tags "$(tags_map logs)"

# =============================================================================
# 2. Filtros metricos -> metricas personalizadas (namespace AndysMotors)
#    Solo cuentan eventos que llegan DESPUES de crearlos: crearlos antes de simular.
#    defaultValue=0 publica 0 cuando hay logs pero sin coincidencias, asi el
#    grafico muestra "cero" y no huecos.
# =============================================================================
echo "== 2. Filtros metricos"
filtro() {  # nombre  patron  metrica  valor  unidad  [default]
  local args=(--log-group-name "$LOG_GROUP" --filter-name "$1" --filter-pattern "$2")
  local mt="metricName=$3,metricNamespace=$NS,metricValue=$4,unit=$5"
  [ -n "${6:-}" ] && mt+=",defaultValue=$6"
  aws logs put-metric-filter "${args[@]}" --metric-transformations "$mt"
  echo "   $1 -> $NS/$3"
}
# Falla 1 (agenda_silenciosa): Agenda responde 201 pero no guarda
filtro andys-agendamientos-descartados \
  '{ $.mensaje = "agendamiento descartado sin persistir" }' \
  AgendamientosDescartados 1 Count 0
# Falla 4 (crm_huerfano): oportunidades sin cliente
filtro andys-oportunidades-sin-cliente \
  '{ $.mensaje = "oportunidad creada sin cliente asociado" }' \
  OportunidadesSinCliente 1 Count 0
# Falla 5 (gateway_rechazos): pagos rechazados (402) por el proveedor
filtro andys-pagos-rechazados \
  '{ ($.servicio = "pagos") && ($.ruta = "/api/pagos") && ($.status = 402) }' \
  PagosRechazados 1 Count 0
# Denominador del % de rechazo: todos los pagos procesados (201, 402 o 502)
filtro andys-pagos-procesados \
  '{ ($.servicio = "pagos") && ($.ruta = "/api/pagos") && (($.status = 201) || ($.status = 402) || ($.status = 502)) }' \
  PagosProcesados 1 Count 0
# Fallas 2 y 3 (db_lenta, gateway_lento): duracion de cada pago en ms
filtro andys-latencia-pagos \
  '{ ($.servicio = "pagos") && ($.ruta = "/api/pagos") && ($.duracion_ms >= 0) }' \
  LatenciaPagosMs '$.duracion_ms' Milliseconds
# Todos los errores de las seis plataformas (timeouts, proveedor, BD)
filtro andys-errores-plataformas \
  '{ $.nivel = "error" }' \
  ErroresPlataformas 1 Count 0

# =============================================================================
# 3. SNS: topico de soporte + suscripcion por correo
# =============================================================================
echo "== 3. SNS"
TOPIC_ARN=$(aws sns create-topic --name "$TOPICO" --tags $(tags_kv notificaciones) --query TopicArn --output text)
aws sns subscribe --topic-arn "$TOPIC_ARN" --protocol email --notification-endpoint "$CORREO" >/dev/null
echo "   $TOPIC_ARN"
echo "   >>> REVISA $CORREO Y CONFIRMA LA SUSCRIPCION (Confirm subscription) <<<"

# =============================================================================
# 4. Alarmas de negocio (umbrales justificados en README, seccion 4.3)
# =============================================================================
echo "== 4. Alarmas"
# 4.1 CRITICA - Agendamientos descartados. En operacion normal el valor es 0:
#     cualquier descarte es un agendamiento confirmado que no existe. Es una
#     senal operativa, no el SLO: con menos de 300 solicitudes por minuto, >= 3
#     descartes en 1 minuto ya superan el 1 % de error que permite el SLO de 99 %
#     (en la simulacion hubo ~60 solicitudes/min). Con el volumen real del caso
#     (~1,75/min) conviene bajar a >= 1 descarte en 5 minutos.
aws cloudwatch put-metric-alarm \
  --alarm-name "AndysMotors-Agenda-AgendamientosDescartados-CRITICA" \
  --alarm-description "AC-5. Agenda confirma visitas que no guarda (SLO exito >= 99%). Revisar version desplegada de Agenda y hacer rollback." \
  --namespace "$NS" --metric-name AgendamientosDescartados \
  --statistic Sum --period 60 --evaluation-periods 1 --datapoints-to-alarm 1 \
  --threshold 3 --comparison-operator GreaterThanOrEqualToThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions "$TOPIC_ARN" --ok-actions "$TOPIC_ARN" \
  --tags $(tags_kv alarmas)

# 4.2 ALTA - Oportunidades sin cliente: normal = 0.
aws cloudwatch put-metric-alarm \
  --alarm-name "AndysMotors-CRM-OportunidadesSinCliente-ALTA" \
  --alarm-description "Oportunidades del CRM sin cliente asociado: los vendedores no ven a sus clientes. Revisar proceso de vinculacion." \
  --namespace "$NS" --metric-name OportunidadesSinCliente \
  --statistic Sum --period 60 --evaluation-periods 2 --datapoints-to-alarm 2 \
  --threshold 2 --comparison-operator GreaterThanOrEqualToThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions "$TOPIC_ARN" --ok-actions "$TOPIC_ARN" \
  --tags $(tags_kv alarmas)

# 4.3 ALTA - % de pagos rechazados (metric math). Normal 4 %; se alerta sobre
#     10 % en 2 de 3 minutos para no reaccionar a un rechazo aislado.
cat > /tmp/alarma_pagos.json <<EOF
[
  {"Id":"rechazados","MetricStat":{"Metric":{"Namespace":"$NS","MetricName":"PagosRechazados"},"Period":60,"Stat":"Sum"},"ReturnData":false},
  {"Id":"procesados","MetricStat":{"Metric":{"Namespace":"$NS","MetricName":"PagosProcesados"},"Period":60,"Stat":"Sum"},"ReturnData":false},
  {"Id":"tasa","Expression":"100 * rechazados / procesados","Label":"% pagos rechazados","ReturnData":true}
]
EOF
aws cloudwatch put-metric-alarm \
  --alarm-name "AndysMotors-Pagos-TasaRechazo-ALTA" \
  --alarm-description "Pagos rechazados sobre 10% (normal 4%). Escalar al proveedor externo de pagos como P1, no P3." \
  --metrics file:///tmp/alarma_pagos.json \
  --evaluation-periods 3 --datapoints-to-alarm 2 \
  --threshold 10 --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions "$TOPIC_ARN" --ok-actions "$TOPIC_ARN" \
  --tags $(tags_kv alarmas)

# =============================================================================
# 5. Dashboard unificado (plantilla con marcadores __REGION__, etc.)
# =============================================================================
echo "== 5. Dashboard $DASHBOARD"
sed -e "s|__REGION__|$REGION|g" -e "s|__INSTANCE_ID__|$INSTANCE_ID|g" -e "s|__CUENTA__|$CUENTA|g" \
  "$DIR/dashboard-unificado.json" > /tmp/dashboard.json
aws cloudwatch put-dashboard --dashboard-name "$DASHBOARD" --dashboard-body file:///tmp/dashboard.json
aws cloudwatch tag-resource \
  --resource-arn "arn:aws:cloudwatch::$CUENTA:dashboard/$DASHBOARD" \
  --tags $(tags_kv dashboards) 2>/dev/null || echo "   (aviso: el Learner Lab no permitio etiquetar el dashboard)"

# =============================================================================
# 6. Etiquetado FinOps de la infraestructura
# =============================================================================
echo "== 6. Etiquetas EC2, volumen y grupo de seguridad"
VOLUMENES=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
  --query 'Reservations[0].Instances[0].BlockDeviceMappings[].Ebs.VolumeId' --output text)
SGS=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
  --query 'Reservations[0].Instances[0].SecurityGroups[].GroupId' --output text)
aws ec2 create-tags --resources "$INSTANCE_ID" $VOLUMENES $SGS \
  --tags $(tags_kv computo) "Key=Name,Value=andys-motors-eft"

echo
echo "Listo. Verifica en la consola:"
echo "  CloudWatch > Log groups > $LOG_GROUP > Metric filters (6)"
echo "  CloudWatch > Alarms (3)  |  CloudWatch > Dashboards > $DASHBOARD"
echo "  SNS > Topics > $TOPICO > Subscriptions: Status = Confirmed"
