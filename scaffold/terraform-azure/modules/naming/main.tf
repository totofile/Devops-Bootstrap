# Conventions de nommage Cloud Adoption Framework : <type>-<workload>-<env>-<région>-<instance>.
locals {
  location_short = lookup({
    francecentral = "frc"
    francesouth   = "frs"
    westeurope    = "weu"
    northeurope   = "neu"
  }, var.location, var.location)

  suffix = join("-", [var.workload, var.environment, local.location_short, var.instance])
}
