variable "workload" {
  description = "Nom court du workload (minuscules, chiffres, tirets)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.workload)) && length(var.workload) <= 16
    error_message = "workload : minuscules, chiffres et tirets, 16 caractères maximum."
  }
}

variable "environment" {
  description = "Environnement de déploiement."
  type        = string

  validation {
    condition     = contains(["dev", "rec", "preprod", "prod"], var.environment)
    error_message = "environment doit valoir dev, rec, preprod ou prod."
  }
}

variable "location" {
  description = "Région Azure (nom programmatique, ex. francecentral)."
  type        = string
}

variable "instance" {
  description = "Suffixe d'instance, pour plusieurs ressources du même type."
  type        = string
  default     = "001"
}
