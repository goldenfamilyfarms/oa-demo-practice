# -----------------------------------------------------------------------------
# AWS Module — Multi-Cloud Namespace Simulation
#
# Instead of provisioning a full EKS cluster, this module creates a
# Kubernetes namespace on the existing AKS cluster labeled as "aws-secondary".
# This avoids the cost of two real clusters while demonstrating multi-cloud
# topology labeling and namespace separation for the demo.
#
# The Kubernetes provider is inherited from the root module (wired to AKS).
# -----------------------------------------------------------------------------

resource "kubernetes_namespace" "aws_secondary" {
  metadata {
    name = "aws-secondary"

    labels = {
      cluster     = "aws-secondary"
      environment = var.environment
      project     = var.project_name
      managed_by  = "terraform"
      simulation  = "true"
      cloud       = "aws"
      region      = var.aws_region
    }

    annotations = {
      "ensemble.io/description" = "Simulated AWS secondary cluster via namespace separation"
      "ensemble.io/aws-region"  = var.aws_region
    }
  }
}
