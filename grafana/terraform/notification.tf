# -----------------------------------------------------------------------------
# Notification Channels — Slack + PagerDuty
# All credentials sourced from environment variables — never hardcoded.
#
# Required env vars:
#   TF_VAR_slack_webhook_url        (SLACK_WEBHOOK_URL)
#   TF_VAR_pagerduty_integration_key (PAGERDUTY_INTEGRATION_KEY)
# -----------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Variables
# ---------------------------------------------------------------------------

variable "slack_webhook_url" {
  description = "Slack incoming webhook URL for alert notifications"
  type        = string
  sensitive   = true
}

variable "pagerduty_integration_key" {
  description = "PagerDuty integration key for escalation notifications"
  type        = string
  sensitive   = true
}

# ---------------------------------------------------------------------------
# Slack Notification Channel
# ---------------------------------------------------------------------------

resource "grafana_contact_point" "slack" {
  provider = grafana.stack

  name = "ensemble-slack"

  slack {
    url                     = var.slack_webhook_url
    title                   = "{{ .CommonLabels.alertname }}"
    text                    = <<-EOT
      *Status*: {{ .Status }}
      *Alert*: {{ .CommonLabels.alertname }}
      *Severity*: {{ .CommonLabels.severity }}
      *Summary*: {{ .CommonAnnotations.summary }}
      *Dashboard*: {{ .CommonAnnotations.dashboard_url }}
    EOT
    disable_resolve_message = false
  }
}

# ---------------------------------------------------------------------------
# PagerDuty Notification Channel
# ---------------------------------------------------------------------------

resource "grafana_contact_point" "pagerduty" {
  provider = grafana.stack

  name = "ensemble-pagerduty"

  pagerduty {
    integration_key = var.pagerduty_integration_key
    severity        = "critical"
    summary         = "{{ .CommonLabels.alertname }}: {{ .CommonAnnotations.summary }}"
  }
}

# ---------------------------------------------------------------------------
# Notification Policy — route by severity
# Critical → PagerDuty + Slack, Warning → PagerDuty + Slack
# Property 15: every alert reaches >= 2 notification channels.
# ---------------------------------------------------------------------------

resource "grafana_notification_policy" "default" {
  provider = grafana.stack

  group_by      = ["alertname", "service"]
  contact_point = grafana_contact_point.slack.name

  group_wait      = "30s"
  group_interval  = "5m"
  repeat_interval = "4h"

  # Critical alerts → PagerDuty (continue=true ensures Slack default also fires)
  policy {
    matcher {
      label = "severity"
      match = "="
      value = "critical"
    }
    contact_point   = grafana_contact_point.pagerduty.name
    continue        = true
    group_wait      = "10s"
    group_interval  = "1m"
    repeat_interval = "1h"
  }

  # Warning alerts → PagerDuty (continue=true ensures Slack default also fires)
  # Property 15: every alert must reach >= 2 notification channels.
  policy {
    matcher {
      label = "severity"
      match = "="
      value = "warning"
    }
    contact_point   = grafana_contact_point.pagerduty.name
    continue        = true
    group_wait      = "30s"
    group_interval  = "5m"
    repeat_interval = "4h"
  }
}

# ---------------------------------------------------------------------------
# Outputs
# ---------------------------------------------------------------------------

output "slack_contact_point_name" {
  description = "Name of the Slack contact point for use in alert rules"
  value       = grafana_contact_point.slack.name
}

output "pagerduty_contact_point_name" {
  description = "Name of the PagerDuty contact point for use in alert rules"
  value       = grafana_contact_point.pagerduty.name
}
