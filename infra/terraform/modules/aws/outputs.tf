# -----------------------------------------------------------------------------
# AWS Module — Outputs
# Exposes the simulated region and namespace for downstream use.
# -----------------------------------------------------------------------------

output "region" {
  description = "AWS region used for the secondary namespace simulation"
  value       = var.aws_region
}

output "simulation_namespace" {
  description = "Kubernetes namespace simulating the AWS secondary cluster"
  value       = kubernetes_namespace.aws_secondary.metadata[0].name
}
