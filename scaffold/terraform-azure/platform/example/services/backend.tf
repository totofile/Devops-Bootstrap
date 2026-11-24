# Backend partiel : valeurs injectées par le pipeline (TerraformTask + variable groups <prefix>-*).
# Clé de state : <layer>-<env>.tfstate. Authentification Entra ID, aucune clé de Storage Account.
terraform {
  backend "azurerm" {}
}
