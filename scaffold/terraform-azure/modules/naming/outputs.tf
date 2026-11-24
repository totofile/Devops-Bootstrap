output "suffix" {
  description = "Suffixe commun : <workload>-<env>-<région>-<instance>."
  value       = local.suffix
}

output "resource_group" {
  description = "Nom de resource group."
  value       = "rg-${local.suffix}"
}

output "user_assigned_identity" {
  description = "Nom d'identité managée."
  value       = "id-${local.suffix}"
}

output "storage_account" {
  description = "Nom de storage account (24 caractères max, sans tiret)."
  value       = substr(replace("st${local.suffix}", "-", ""), 0, 24)
}
