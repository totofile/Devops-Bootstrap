# Layer racine : socle du workload. Ses ressources sont lues par les layers enfants
# via data sources Azure (pas de terraform_remote_state).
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
    layer       = "foundation"
  })
}

resource "azurerm_resource_group" "this" {
  name     = module.naming.resource_group
  location = var.location
  tags     = local.tags
}
