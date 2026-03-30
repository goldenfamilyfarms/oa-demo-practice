# -----------------------------------------------------------------------------
# Grafana Cloud Terraform Configuration
# Provisions the Grafana Cloud stack and configures the Grafana provider.
# All credentials sourced from environment variables — never hardcoded.
#
# Required env vars:
#   TF_VAR_grafana_cloud_api_key    (GRAFANA_CLOUD_API_KEY)
#   TF_VAR_grafana_cloud_stack_slug (GRAFANA_CLOUD_STACK_SLUG)
#   TF_VAR_grafana_cloud_org_id     (GRAFANA_CLOUD_ORG_ID)
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "~> 2.14"
    }
  }
}

# ---------------------------------------------------------------------------
# Variables — sourced from TF_VAR_* environment variables
# ---------------------------------------------------------------------------

variable "grafana_cloud_api_key" {
  description = "Grafana Cloud API key for stack management"
  type        = string
  sensitive   = true
}

variable "grafana_cloud_stack_slug" {
  description = "Slug identifier for the Grafana Cloud stack"
  type        = string
}

variable "grafana_cloud_org_id" {
  description = "Grafana Cloud organization ID"
  type        = string
}

variable "grafana_cloud_user_id" {
  description = "Grafana Cloud user ID for basic auth to Mimir/Loki/Tempo"
  type        = string
  default     = ""
}

variable "grafana_cloud_mimir_url" {
  description = "Grafana Cloud Mimir remote-write endpoint"
  type        = string
  default     = ""
}

variable "grafana_cloud_loki_url" {
  description = "Grafana Cloud Loki push endpoint"
  type        = string
  default     = ""
}

variable "grafana_cloud_tempo_url" {
  description = "Grafana Cloud Tempo push endpoint"
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Provider — Grafana Cloud
# ---------------------------------------------------------------------------

provider "grafana" {
  cloud_api_key = var.grafana_cloud_api_key
  alias         = "cloud"
}

# ---------------------------------------------------------------------------
# Grafana Cloud Stack
# ---------------------------------------------------------------------------

resource "grafana_cloud_stack" "ensemble" {
  provider = grafana.cloud

  name        = "ensemble-demo"
  slug        = var.grafana_cloud_stack_slug
  region_slug = "us"
  description = "Ensemble Observability Demo — interview environment"
}

# ---------------------------------------------------------------------------
# Stack-scoped provider for dashboards, alerts, SLOs, etc.
# Uses a service account token generated from the provisioned stack.
# ---------------------------------------------------------------------------

resource "grafana_cloud_stack_service_account" "terraform" {
  provider   = grafana.cloud
  stack_slug = grafana_cloud_stack.ensemble.slug
  name       = "terraform-sa"
  role       = "Admin"
}

resource "grafana_cloud_stack_service_account_token" "terraform" {
  provider           = grafana.cloud
  stack_slug         = grafana_cloud_stack.ensemble.slug
  service_account_id = grafana_cloud_stack_service_account.terraform.id
  name               = "terraform-token"
}

provider "grafana" {
  alias = "stack"
  url   = grafana_cloud_stack.ensemble.url
  auth  = grafana_cloud_stack_service_account_token.terraform.key
}

# ---------------------------------------------------------------------------
# Outputs
# ---------------------------------------------------------------------------

output "grafana_stack_id" {
  description = "Provisioned Grafana Cloud stack ID"
  value       = grafana_cloud_stack.ensemble.id
}

output "grafana_stack_url" {
  description = "Grafana Cloud stack URL"
  value       = grafana_cloud_stack.ensemble.url
}

output "grafana_stack_slug" {
  description = "Grafana Cloud stack slug"
  value       = grafana_cloud_stack.ensemble.slug
}
