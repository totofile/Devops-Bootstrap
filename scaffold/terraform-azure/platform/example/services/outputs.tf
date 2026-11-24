output "identity_principal_id" {
  description = "Principal ID de l'identité managée du workload."
  value       = azurerm_user_assigned_identity.workload.principal_id
}

output "identity_client_id" {
  description = "Client ID de l'identité managée du workload."
  value       = azurerm_user_assigned_identity.workload.client_id
}
