# -----------------------------------------------------------------------------
# AKS Module — Azure Kubernetes Service Cluster Provisioning
#
# Creates:
#   1. Resource group
#   2. AKS cluster with default node pool
#
# Credentials sourced from ARM_* environment variables.
# -----------------------------------------------------------------------------

resource "azurerm_resource_group" "aks" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

resource "azurerm_kubernetes_cluster" "aks" {
  name                = var.cluster_name
  location            = azurerm_resource_group.aks.location
  resource_group_name = azurerm_resource_group.aks.name
  dns_prefix          = var.cluster_name

  default_node_pool {
    name       = "default"
    node_count = var.node_count
    vm_size    = var.node_vm_size
  }

  identity {
    type = "SystemAssigned"
  }

  tags = merge(var.tags, {
    environment = var.environment
    cluster     = "aks-primary"
  })
}
