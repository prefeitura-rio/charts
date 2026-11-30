{{/* vim: set filetype=mustache: */}}
{{- define "otel-gateway.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "otel-gateway.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "otel-gateway.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "otel-gateway.selectorLabels" -}}
app.kubernetes.io/name: {{ include "otel-gateway.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "otel-gateway.labels" -}}
helm.sh/chart: {{ include "otel-gateway.chart" . }}
{{ include "otel-gateway.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "otel-gateway.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "otel-gateway.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{- define "otel-gateway.collectorImage" -}}
{{- printf "%s:%s" .Values.collector.image.repository (default .Chart.AppVersion .Values.collector.image.tag) -}}
{{- end -}}

{{- define "otel-gateway.tailscaleImage" -}}
{{- if .Values.tailscale.image.fullImage -}}
{{- .Values.tailscale.image.fullImage -}}
{{- else -}}
{{- printf "%s:%s" .Values.tailscale.image.repository .Values.tailscale.image.tag -}}
{{- end -}}
{{- end -}}

{{- define "otel-gateway.authSecretName" -}}
{{- if .Values.tailscale.authKey.existingSecret -}}
{{- .Values.tailscale.authKey.existingSecret -}}
{{- else -}}
{{- printf "%s-tailscale" (include "otel-gateway.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "otel-gateway.needsRbac" -}}
{{- if or .Values.k8sAttributes.enabled .Values.clusterMetrics.enabled -}}true{{- end -}}
{{- end -}}

{{/* Fail early on values that cannot work. */}}
{{- define "otel-gateway.validate" -}}
{{- if not .Values.tailscale.hostname -}}
{{- fail "tailscale.hostname is required" -}}
{{- end -}}
{{- if not .Values.export.endpoint -}}
{{- fail "export.endpoint is required" -}}
{{- end -}}
{{- if not (has .Values.export.protocol (list "grpc" "http")) -}}
{{- fail "export.protocol must be grpc or http" -}}
{{- end -}}
{{- if and .Values.tailscale.authKey.existingSecret .Values.tailscale.authKey.value -}}
{{- fail "set only one of tailscale.authKey.existingSecret and tailscale.authKey.value" -}}
{{- end -}}
{{- if not (or .Values.tailscale.authKey.existingSecret .Values.tailscale.authKey.value) -}}
{{- fail "set tailscale.authKey.existingSecret or tailscale.authKey.value" -}}
{{- end -}}
{{- if not (or .Values.receivers.otlp.grpc.enabled .Values.receivers.otlp.http.enabled) -}}
{{- fail "enable at least one OTLP receiver protocol" -}}
{{- end -}}
{{- end -}}

{{/* The collector config. extraConfig is merged over it. */}}
{{- define "otel-gateway.config" -}}
{{- $v := .Values -}}
{{- $isGrpc := eq $v.export.protocol "grpc" -}}
{{- $exporter := ternary "otlp/signoz" "otlphttp/signoz" $isGrpc -}}

{{- $protocols := dict -}}
{{- if $v.receivers.otlp.grpc.enabled }}{{ $_ := set $protocols "grpc" (dict "endpoint" "0.0.0.0:4317") }}{{ end -}}
{{- if $v.receivers.otlp.http.enabled }}{{ $_ := set $protocols "http" (dict "endpoint" "0.0.0.0:4318") }}{{ end -}}
{{- $receivers := dict "otlp" (dict "protocols" $protocols) -}}
{{- if $v.receivers.prometheusScrapeConfigs }}
{{- $_ := set $receivers "prometheus" (dict "config" (dict "scrape_configs" $v.receivers.prometheusScrapeConfigs)) -}}
{{- end -}}
{{- if $v.clusterMetrics.enabled }}
{{- $_ := set $receivers "k8s_cluster" (dict "collection_interval" "30s") -}}
{{- end -}}

{{- $processors := dict "batch" (dict) "memory_limiter" (dict "check_interval" "1s" "limit_percentage" $v.collector.memoryLimitPercentage "spike_limit_percentage" $v.collector.memorySpikePercentage) -}}
{{- $chain := list "memory_limiter" -}}
{{- if $v.k8sAttributes.enabled }}
{{- $_ := set $processors "k8sattributes" (dict "extract" (dict "metadata" (list "k8s.namespace.name" "k8s.deployment.name" "k8s.statefulset.name" "k8s.daemonset.name" "k8s.cronjob.name" "k8s.job.name" "k8s.node.name" "k8s.pod.name" "k8s.pod.uid"))) -}}
{{- $chain = append $chain "k8sattributes" -}}
{{- end -}}
{{- if $v.resourceAttributes }}
{{- $attrs := list -}}
{{- range $key, $value := $v.resourceAttributes }}
{{- $attrs = append $attrs (dict "key" $key "value" $value "action" "upsert") -}}
{{- end }}
{{- $_ := set $processors "resource" (dict "attributes" $attrs) -}}
{{- $chain = append $chain "resource" -}}
{{- end -}}
{{- $chain = append $chain "batch" -}}

{{- $exp := dict "endpoint" $v.export.endpoint -}}
{{- if $isGrpc }}
{{- $_ := set $exp "tls" (dict "insecure" $v.export.insecure) -}}
{{- else }}
{{- $_ := set $exp "endpoint" (printf "%s://%s" (ternary "http" "https" $v.export.insecure) $v.export.endpoint) -}}
{{- $_ := set $exp "proxy_url" (printf "http://127.0.0.1:%v" $v.tailscale.proxyPort) -}}
{{- end -}}
{{- if ne $v.export.compression "none" }}{{ $_ := set $exp "compression" $v.export.compression }}{{ end -}}
{{- if $v.export.headers }}{{ $_ := set $exp "headers" $v.export.headers }}{{ end -}}

{{- $pipelines := dict -}}
{{- if $v.export.signals.traces }}
{{- $_ := set $pipelines "traces" (dict "receivers" (list "otlp") "processors" $chain "exporters" (list $exporter)) -}}
{{- end -}}
{{- if $v.export.signals.metrics }}
{{- $mr := list "otlp" -}}
{{- if $v.receivers.prometheusScrapeConfigs }}{{ $mr = append $mr "prometheus" }}{{ end -}}
{{- if $v.clusterMetrics.enabled }}{{ $mr = append $mr "k8s_cluster" }}{{ end -}}
{{- $_ := set $pipelines "metrics" (dict "receivers" $mr "processors" $chain "exporters" (list $exporter)) -}}
{{- end -}}
{{- if $v.export.signals.logs }}
{{- $_ := set $pipelines "logs" (dict "receivers" (list "otlp") "processors" $chain "exporters" (list $exporter)) -}}
{{- end -}}

{{- $config := dict "extensions" (dict "health_check" (dict "endpoint" "0.0.0.0:13133")) "receivers" $receivers "processors" $processors "exporters" (dict $exporter $exp) "service" (dict "extensions" (list "health_check") "pipelines" $pipelines) -}}
{{- toYaml (mustMergeOverwrite $config $v.extraConfig) -}}
{{- end -}}
