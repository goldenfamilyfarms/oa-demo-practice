# -----------------------------------------------------------------------------
# Root Module — Ensemble Observability Demo Infrastructure
#
# Provisions:
#   1. AKS primary cluster (Azure)
#   2. AWS secondary namespace simulation
#
# All secrets sourced from TF_VAR_ environment variables.
# -----------------------------------------------------------------------------

locals {
  common_tags = {
    project     = var.project_name
    environment = var.environment
    managed_by  = "terraform"
  }
}

# ─── AKS Primary Cluster ────────────────────────────────────────────────────

module "aks" {
  source = "./modules/aks"

  resource_group_name = var.aks_resource_group
  cluster_name        = var.aks_cluster_name
  location            = var.aks_location
  node_count          = var.aks_node_count
  node_vm_size        = var.aks_node_vm_size
  environment         = var.environment
  tags                = local.common_tags
}

# ─── AWS Secondary (Namespace Simulation) ────────────────────────────────────

module "aws" {
  source = "./modules/aws"

  aws_region   = var.aws_region
  environment  = var.environment
  project_name = var.project_name
  tags         = local.common_tags
}
