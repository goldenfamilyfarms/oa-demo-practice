# -----------------------------------------------------------------------------
# Dashboard Provisioning
# Provisions all 6 dashboards from JSON files into the "Ensemble Demo" folder.
# Each dashboard is tagged with ["ensemble", "demo", <type>].
#
# Dashboard JSON files live at grafana/dashboards/*.json and are referenced
# via file() relative to this module's path.
#
# Requirements: 5.6 (config-as-code), 6.7 (JSON export for version control)
# -----------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Dashboard Folder
# ---------------------------------------------------------------------------

resource "grafana_folder" "ensemble_demo" {
  provider = grafana.stack

  title = "Ensemble Demo"
}

# ---------------------------------------------------------------------------
# Dashboards
# ---------------------------------------------------------------------------

resource "grafana_dashboard" "executive_overview" {
  provider = grafana.stack

  folder      = grafana_folder.ensemble_demo.id
  config_json = file("${path.module}/../dashboards/executive-overview.json")

  overwrite = true
}

resource "grafana_dashboard" "service_red_metrics" {
  provider = grafana.stack

  folder      = grafana_folder.ensemble_demo.id
  config_json = file("${path.module}/../dashboards/service-red-metrics.json")

  overwrite = true
}

resource "grafana_dashboard" "infrastructure" {
  provider = grafana.stack

  folder      = grafana_folder.ensemble_demo.id
  config_json = file("${path.module}/../dashboards/infrastructure.json")

  overwrite = true
}

resource "grafana_dashboard" "black_friday_sim" {
  provider = grafana.stack

  folder      = grafana_folder.ensemble_demo.id
  config_json = file("${path.module}/../dashboards/black-friday-sim.json")

  overwrite = true
}

resource "grafana_dashboard" "log_exploration" {
  provider = grafana.stack

  folder      = grafana_folder.ensemble_demo.id
  config_json = file("${path.module}/../dashboards/log-exploration.json")

  overwrite = true
}

resource "grafana_dashboard" "distributed_tracing" {
  provider = grafana.stack

  folder      = grafana_folder.ensemble_demo.id
  config_json = file("${path.module}/../dashboards/distributed-tracing.json")

  overwrite = true
}
