output "resource_group_name" {
  description = "Nom du resource group, contrat lu par les layers enfants."
  value       = azurerm_resource_group.this.name
}

output "resource_group_id" {
  description = "ID du resource group."
  value       = azurerm_resource_group.this.id
}
