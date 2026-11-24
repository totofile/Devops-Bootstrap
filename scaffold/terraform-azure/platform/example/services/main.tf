# Layer enfant de foundation (dependsOnLayer: foundation dans le pipeline).
# Contrat explicite : le resource group est lu par data source, il doit exister avant le plan.
module "naming" {
  source = "../../../modules/naming"

  workload    = "example"
  environment = var.environment
  location    = var.location
}

locals {
  tags = merge(var.tags, {
    environment = var.environment
    managed-by  = "terraform"
    layer       = "services"
  })
}

data "azurerm_resource_group" "foundation" {
  name = module.naming.resource_group
}

resource "azurerm_user_assigned_identity" "workload" {
  name                = module.naming.user_assigned_identity
  resource_group_name = data.azurerm_resource_group.foundation.name
  location            = data.azurerm_resource_group.foundation.location
  tags                = local.tags
}
