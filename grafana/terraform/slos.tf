# -----------------------------------------------------------------------------
# SLO Definitions — Grafana Cloud SLO
# Defines Service Level Objectives for critical Ensemble services.
#
# Checkout Service SLO:
#   - Target: 99.9% availability (0.1% error budget ≈ 43 min/month)
#   - SLI: Success ratio based on http_requests_total for checkout service
#   - Windows: 5m (alerting), 1h (short), 30d (compliance)
#
# Requirements: 7.4
# -----------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Checkout Service — 99.9% Availability SLO
# ---------------------------------------------------------------------------

resource "grafana_slo" "checkout_availability" {
  provider = grafana.stack

  name        = "Checkout Service Availability"
  description = "99.9% of checkout service HTTP requests complete without 5xx errors. Error budget: 0.1% ≈ 43 minutes/month downtime."

  query {
    type = "ratio"

    ratio {
      success_metric  = "http_requests_total{service=\"checkout\",status!~\"5..\"}"
      total_metric    = "http_requests_total{service=\"checkout\"}"
      group_by_labels = ["service"]
    }
  }

  # 30d compliance window — primary SLO target
  objectives {
    value  = 0.999
    window = "30d"
  }

  destination_datasource {
    uid = "grafanacloud-prom"
  }

  label {
    key   = "service_name"
    value = "checkout"
  }

  label {
    key   = "team_name"
    value = "ensemble-platform"
  }

  label {
    key   = "environment"
    value = "demo"
  }

  # ---------------------------------------------------------------------------
  # Alerting — multi-window burn rate alerts
  # Fast burn: detects rapid error budget consumption (5m window)
  # Slow burn: detects gradual degradation (1h window)
  # ---------------------------------------------------------------------------
  alerting {
    fastburn {
      annotation {
        key   = "name"
        value = "Checkout SLO Burn Rate Very High"
      }
      annotation {
        key   = "description"
        value = "Checkout error budget is burning too fast — 5m window indicates rapid availability degradation."
      }
      annotation {
        key   = "dashboard_url"
        value = "${grafana_cloud_stack.ensemble.url}/d/executive-overview/executive-overview"
      }
      annotation {
        key   = "runbook_url"
        value = "https://github.com/ensemble-demo/runbooks/blob/main/checkout-slo-burn.md"
      }

      label {
        key   = "severity"
        value = "critical"
      }
    }

    slowburn {
      annotation {
        key   = "name"
        value = "Checkout SLO Burn Rate High"
      }
      annotation {
        key   = "description"
        value = "Checkout error budget is burning steadily — 1h window indicates gradual availability degradation."
      }
      annotation {
        key   = "dashboard_url"
        value = "${grafana_cloud_stack.ensemble.url}/d/executive-overview/executive-overview"
      }
      annotation {
        key   = "runbook_url"
        value = "https://github.com/ensemble-demo/runbooks/blob/main/checkout-slo-burn.md"
      }

      label {
        key   = "severity"
        value = "warning"
      }
    }
  }
}
