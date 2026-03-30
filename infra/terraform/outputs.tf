# -----------------------------------------------------------------------------
# Root Module Outputs
# Exposes cluster endpoints and credential references for downstream use
# (Helm deployments, Alloy config, CI/CD pipelines).
# -----------------------------------------------------------------------------

# ─── AKS Primary Cluster ────────────────────────────────────────────────────

output "aks_cluster_name" {
  description = "Name of the provisioned AKS cluster"
  value       = module.aks.cluster_name
}

output "aks_cluster_endpoint" {
  description = "API server endpoint for the AKS cluster"
  value       = module.aks.kube_host
  sensitive   = true
}

output "aks_kube_config" {
  description = "Raw kubeconfig for the AKS cluster"
  value       = module.aks.kube_config_raw
  sensitive   = true
}

output "aks_resource_group" {
  description = "Azure resource group containing the AKS cluster"
  value       = module.aks.resource_group_name
}

# ─── AWS Secondary ──────────────────────────────────────────────────────────

output "aws_region" {
  description = "AWS region used for secondary namespace simulation"
  value       = module.aws.region
}

output "aws_simulation_namespace" {
  description = "Kubernetes namespace simulating the AWS secondary cluster"
  value       = module.aws.simulation_namespace
}

# ─── General ─────────────────────────────────────────────────────────────────

output "environment" {
  description = "Current deployment environment label"
  value       = var.environment
}

output "project_name" {
  description = "Project name used for resource tagging"
  value       = var.project_name
}
