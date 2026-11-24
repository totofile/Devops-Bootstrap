# naming

Module sans provider : calcule les noms de ressources selon `<type>-<workload>-<env>-<région>-<instance>`.

```hcl
module "naming" {
  source      = "../../../modules/naming"
  workload    = "example"
  environment = "dev"
  location    = "francecentral"
}
# module.naming.resource_group => "rg-example-dev-frc-001"
```

Tests : `terraform -chdir=modules/naming test` (aucun accès Azure).
