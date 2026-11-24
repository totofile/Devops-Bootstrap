# Provider mocké : aucun accès Azure ni backend. Exécuté en CI (tf-ci.yml, découverte automatique).
mock_provider "azurerm" {}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  environment     = "dev"
}

run "resource_group_follows_convention" {
  command = apply

  assert {
    condition     = azurerm_resource_group.this.name == "rg-example-dev-frc-001"
    error_message = "Le nom du resource group est le contrat lu par les layers enfants : ne pas le changer sans eux."
  }

  assert {
    condition     = azurerm_resource_group.this.tags["managed-by"] == "terraform" && azurerm_resource_group.this.tags["environment"] == "dev"
    error_message = "Les tags obligatoires doivent être présents."
  }
}
