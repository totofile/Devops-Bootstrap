# Le data source du layer parent est simulé : le test ne dépend pas d'un déploiement réel.
mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = {
      location = "francecentral"
    }
  }
}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  environment     = "prod"
}

run "identity_in_foundation_resource_group" {
  command = apply

  assert {
    condition     = data.azurerm_resource_group.foundation.name == "rg-example-prod-frc-001"
    error_message = "services doit lire le resource group créé par foundation."
  }

  assert {
    condition     = azurerm_user_assigned_identity.workload.name == "id-example-prod-frc-001"
    error_message = "L'identité doit suivre la convention de nommage."
  }
}
