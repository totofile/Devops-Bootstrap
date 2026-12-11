provider "azurerm" {
  subscription_id = var.subscription_id
  # Les resource providers sont enregistrés hors Terraform.
  resource_provider_registrations = "none"
  # Pipeline : authentification OIDC fournie par la service connection (ARM_USE_OIDC).

  features {}
}
