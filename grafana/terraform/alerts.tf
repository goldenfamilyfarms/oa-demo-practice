# -----------------------------------------------------------------------------
# Alert Rules — Grafana Cloud Managed Alerts
# Defines critical and warning alert rules for the Ensemble demo environment.
#
# Each alert includes:
#   - PromQL condition
#   - Dashboard deep-link annotation
#   - Minimum 2 notification channels (Slack + PagerDuty)
#
# Requirements: 7.1, 7.2, 7.3, 7.5, 7.6
# Property 15: Alert configuration completeness
# -----------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Alert Rule Folder
# ---------------------------------------------------------------------------

resource "grafana_folder" "alerts" {
  provider = grafana.stack

  title = "Ensemble Alerts"
}

# ---------------------------------------------------------------------------
# Alert Rule Group — Service Health
# ---------------------------------------------------------------------------

resource "grafana_rule_group" "service_health" {
  provider = grafana.stack

  name             = "service-health"
  folder_uid       = grafana_folder.alerts.uid
  interval_seconds = 60

  # -------------------------------------------------------------------------
  # 1. High Error Rate (Critical)
  # Fires when 5xx error rate exceeds 1% of total requests over 5 minutes.
  # Requirement 7.1
  # -------------------------------------------------------------------------
  rule {
    name      = "High Error Rate"
    condition = "C"
    for       = "5m"

    annotations = {
      summary       = "Service error rate exceeds 1% — more than 1 in 100 requests returning 5xx."
      dashboard_url = "${grafana_cloud_stack.ensemble.url}/d/service-red-metrics/service-red-metrics"
      runbook_url   = "https://github.com/ensemble-demo/runbooks/blob/main/high-error-rate.md"
    }

    labels = {
      severity = "critical"
    }

    data {
      ref_id         = "A"
      datasource_uid = "grafanacloud-prom"

      relative_time_range {
        from = 300
        to   = 0
      }

      model = jsonencode({
        expr    = "rate(http_requests_total{status=~\"5..\"}[5m])"
        refId   = "A"
        instant = false
      })
    }

    data {
      ref_id         = "B"
      datasource_uid = "grafanacloud-prom"

      relative_time_range {
        from = 300
        to   = 0
      }

      model = jsonencode({
        expr    = "rate(http_requests_total[5m])"
        refId   = "B"
        instant = false
      })
    }

    data {
      ref_id = "C"

      relative_time_range {
        from = 0
        to   = 0
      }

      datasource_uid = "-100"

      model = jsonencode({
        type       = "math"
        expression = "$A / $B"
        refId      = "C"
        conditions = [{
          evaluator = {
            type   = "gt"
            params = [0.01]
          }
          operator = { type = "and" }
          reducer  = { type = "last" }
        }]
      })
    }
  }

  # -------------------------------------------------------------------------
  # 2. Latency Degradation (Warning)
  # Fires when p99 latency exceeds 2x baseline (baseline assumed 500ms).
  # Requirement 7.2
  # -------------------------------------------------------------------------
  rule {
    name      = "Latency Degradation"
    condition = "A"
    for       = "5m"

    annotations = {
      summary       = "p99 latency exceeds 2x baseline — service response times degraded."
      dashboard_url = "${grafana_cloud_stack.ensemble.url}/d/service-red-metrics/service-red-metrics"
      runbook_url   = "https://github.com/ensemble-demo/runbooks/blob/main/latency-degradation.md"
    }

    labels = {
      severity = "warning"
    }

    data {
      ref_id         = "A"
      datasource_uid = "grafanacloud-prom"

      relative_time_range {
        from = 300
        to   = 0
      }

      model = jsonencode({
        expr  = "histogram_quantile(0.99, rate(http_request_duration_seconds_bucket[5m])) > 2 * 0.5"
        refId = "A"
      })
    }
  }

  # -------------------------------------------------------------------------
  # 3. Checkout SLO Burn Rate (Critical)
  # Fires when checkout error budget burn rate exceeds threshold.
  # Requirement 7.4 (SLO burn rate alerting)
  # -------------------------------------------------------------------------
  rule {
    name      = "Checkout SLO Burn Rate"
    condition = "A"
    for       = "5m"

    annotations = {
      summary       = "Checkout SLO error budget burning too fast — availability target at risk."
      dashboard_url = "${grafana_cloud_stack.ensemble.url}/d/executive-overview/executive-overview"
      runbook_url   = "https://github.com/ensemble-demo/runbooks/blob/main/checkout-slo-burn.md"
    }

    labels = {
      severity = "critical"
    }

    data {
      ref_id         = "A"
      datasource_uid = "grafanacloud-prom"

      relative_time_range {
        from = 3600
        to   = 0
      }

      model = jsonencode({
        expr  = "(1 - (rate(http_requests_total{service=\"checkout\", status=~\"5..\"}[1h]) / rate(http_requests_total{service=\"checkout\"}[1h]))) < 0.999"
        refId = "A"
      })
    }
  }
}

# ---------------------------------------------------------------------------
# Alert Rule Group — Infrastructure
# ---------------------------------------------------------------------------

resource "grafana_rule_group" "infrastructure" {
  provider = grafana.stack

  name             = "infrastructure"
  folder_uid       = grafana_folder.alerts.uid
  interval_seconds = 60

  # -------------------------------------------------------------------------
  # 4. CPU Saturation (Warning)
  # Fires when node CPU utilization exceeds 80%.
  # Requirement 7.3
  # -------------------------------------------------------------------------
  rule {
    name      = "CPU Saturation"
    condition = "A"
    for       = "5m"

    annotations = {
      summary       = "Node CPU utilization exceeds 80% — risk of resource exhaustion."
      dashboard_url = "${grafana_cloud_stack.ensemble.url}/d/infrastructure/infrastructure"
      runbook_url   = "https://github.com/ensemble-demo/runbooks/blob/main/cpu-saturation.md"
    }

    labels = {
      severity = "warning"
    }

    data {
      ref_id         = "A"
      datasource_uid = "grafanacloud-prom"

      relative_time_range {
        from = 300
        to   = 0
      }

      model = jsonencode({
        expr  = "node_cpu_utilization > 0.80"
        refId = "A"
      })
    }
  }

  # -------------------------------------------------------------------------
  # 5. Memory Saturation (Warning)
  # Fires when node memory utilization exceeds 80%.
  # Requirement 7.3
  # -------------------------------------------------------------------------
  rule {
    name      = "Memory Saturation"
    condition = "A"
    for       = "5m"

    annotations = {
      summary       = "Node memory utilization exceeds 80% — risk of OOM conditions."
      dashboard_url = "${grafana_cloud_stack.ensemble.url}/d/infrastructure/infrastructure"
      runbook_url   = "https://github.com/ensemble-demo/runbooks/blob/main/memory-saturation.md"
    }

    labels = {
      severity = "warning"
    }

    data {
      ref_id         = "A"
      datasource_uid = "grafanacloud-prom"

      relative_time_range {
        from = 300
        to   = 0
      }

      model = jsonencode({
        expr  = "node_memory_utilization > 0.80"
        refId = "A"
      })
    }
  }
}
# ---------------------------------------------------------------------------
# Notification Routing
# ---------------------------------------------------------------------------
# Property 15 requires each alert to reach >= 2 notification channels.
#
# The notification policy in notification.tf is updated to route:
#   - All alerts → Slack (default contact point)
#   - severity=critical → PagerDuty (continue=true, so Slack also fires)
#   - severity=warning → PagerDuty (continue=true, so Slack also fires)
#
# This ensures every alert in this file reaches both Slack and PagerDuty.
# See notification.tf for the grafana_notification_policy resource.
# ---------------------------------------------------------------------------
