# -----------------------------------------------------------------------------
# Input Variables — all secrets sourced from environment via TF_VAR_ prefix
# No hardcoded values. Set via: export TF_VAR_<name>=<value>
# -----------------------------------------------------------------------------

# ─── Grafana Cloud ───────────────────────────────────────────────────────────

variable "grafana_cloud_api_key" {
  description = "Grafana Cloud API key for provisioning"
  type        = string
  sensitive   = true
}

variable "grafana_cloud_stack_slug" {
  description = "Grafana Cloud stack slug identifier"
  type        = string
}

variable "grafana_cloud_org_id" {
  description = "Grafana Cloud organization ID"
  type        = string
}

# ─── Azure (AKS Primary Cluster) ────────────────────────────────────────────

variable "aks_resource_group" {
  description = "Azure resource group for the AKS cluster"
  type        = string
}

variable "aks_cluster_name" {
  description = "Name of the AKS cluster"
  type        = string
}

variable "aks_location" {
  description = "Azure region for AKS deployment"
  type        = string
  default     = "eastus"
}

variable "aks_node_count" {
  description = "Number of nodes in the AKS default node pool"
  type        = number
  default     = 3
}

variable "aks_node_vm_size" {
  description = "VM size for AKS nodes"
  type        = string
  default     = "Standard_DS2_v2"
}

# ─── AWS (Secondary / Namespace Simulation) ──────────────────────────────────

variable "aws_region" {
  description = "AWS region for secondary cluster or namespace simulation"
  type        = string
  default     = "us-east-1"
}

# ─── Notification Channels ───────────────────────────────────────────────────

variable "slack_webhook_url" {
  description = "Slack webhook URL for alert notifications"
  type        = string
  sensitive   = true
  default     = ""
}

variable "pagerduty_integration_key" {
  description = "PagerDuty integration key for escalation alerts"
  type        = string
  sensitive   = true
  default     = ""
}

# ─── General ─────────────────────────────────────────────────────────────────

variable "environment" {
  description = "Deployment environment label (e.g., demo, staging)"
  type        = string
  default     = "demo"
}

variable "project_name" {
  description = "Project name used for resource tagging"
  type        = string
  default     = "ensemble-observability"
}
