{{/*
Common labels applied to all resources.
Usage: {{ include "ensemble.labels" (dict "name" .name "tier" .tier "cluster" .cluster) }}
*/}}
{{- define "ensemble.labels" -}}
app: {{ .name }}
tier: {{ .tier }}
cluster: {{ .cluster }}
project: ensemble-observability
{{- end -}}

{{/*
Common annotations applied to all pods.
Usage: {{ include "ensemble.annotations" (dict "port" .port) }}
*/}}
{{- define "ensemble.annotations" -}}
grafana.com/scrape: "true"
grafana.com/port: {{ .port | quote }}
{{- end -}}

{{/*
OTel and error injection env vars for a service container.
Usage: {{ include "ensemble.envVars" (dict "env" .env) }}
*/}}
{{- define "ensemble.envVars" -}}
- name: OTEL_EXPORTER_OTLP_ENDPOINT
  value: {{ .env.OTEL_EXPORTER_OTLP_ENDPOINT | quote }}
- name: OTEL_SERVICE_NAME
  value: {{ .env.OTEL_SERVICE_NAME | quote }}
- name: ERROR_RATE
  value: {{ .env.ERROR_RATE | quote }}
- name: LATENCY_MS
  value: {{ .env.LATENCY_MS | quote }}
{{- end -}}

{{/*
Resource requests and limits for a container.
Usage: {{ include "ensemble.resources" .resources }}
*/}}
{{- define "ensemble.resources" -}}
requests:
  cpu: {{ .requests.cpu }}
  memory: {{ .requests.memory }}
limits:
  cpu: {{ .limits.cpu }}
  memory: {{ .limits.memory }}
{{- end -}}
