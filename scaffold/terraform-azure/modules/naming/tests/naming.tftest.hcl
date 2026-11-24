# Module pur : command = plan suffit, aucun provider ni accès Azure.
variables {
  workload    = "example"
  environment = "dev"
  location    = "francecentral"
}

run "names_follow_convention" {
  command = plan

  assert {
    condition     = output.resource_group == "rg-example-dev-frc-001"
    error_message = "Le resource group doit suivre rg-<workload>-<env>-<région>-<instance>."
  }

  assert {
    condition     = output.storage_account == "stexampledevfrc001" && length(output.storage_account) <= 24
    error_message = "Le storage account doit être sans tiret et faire 24 caractères maximum."
  }
}

run "unknown_location_kept_as_is" {
  command = plan

  variables {
    location = "swedencentral"
  }

  assert {
    condition     = output.suffix == "example-dev-swedencentral-001"
    error_message = "Une région sans abréviation connue est conservée telle quelle."
  }
}

run "rejects_invalid_environment" {
  command = plan

  variables {
    environment = "staging"
  }

  expect_failures = [var.environment]
}
