variable "subscription_id" {
  description = "Souscription cible du layer."
  type        = string
}

variable "environment" {
  description = "Environnement de déploiement (dev, rec, preprod, prod)."
  type        = string
}

variable "location" {
  description = "Région Azure."
  type        = string
  default     = "francecentral"
}

variable "tags" {
  description = "Tags communs appliqués à toutes les ressources du layer."
  type        = map(string)
  default     = {}
}
