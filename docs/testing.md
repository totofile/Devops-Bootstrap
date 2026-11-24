# Tests Terraform

`terraform test` (fichiers `*.tftest.hcl`) vérifie le **comportement** du code :
noms calculés, clés de map stables, nombre d'associations, validations de variables.
`validate`, TFLint et Checkov ne le font pas.

## Règle : providers mockés

Les tests versionnés n'accèdent ni à Azure ni au backend :

- `mock_provider "azurerm" {}` : les ressources sont « créées » en mémoire, les attributs
  calculés reçoivent des valeurs factices ;
- `mock_data` / `mock_resource` avec `defaults` quand le code dépend d'un attribut
  (ID, location d'un data source de layer parent) ;
- `command = apply` est alors gratuit et teste aussi les valeurs connues après apply.

Sans `mock_provider`, `terraform test` crée et détruit de vraies ressources : coût,
droits, durée. Ce type de test d'intégration, s'il est voulu, va dans un pipeline dédié
et une souscription de test, pas dans la build validation.

## Où placer les tests

```text
platform/<workload>/<layer>/tests/<layer>.tftest.hcl
modules/<module>/tests/<module>.tftest.hcl
```

La CI (`tf-ci.yml`, `testsAutoDiscover: true`) teste tout dossier contenant des
`*.tftest.hcl` ; en local : `make test`.

## Que tester

| Cible | Exemple d'assertion |
| --- | --- |
| Contrat entre layers | nom du resource group lu par le layer enfant |
| Convention de nommage | `rg-<workload>-<env>-<région>-<instance>` |
| Plan d'adressage | CIDR des subnets par environnement |
| Clés stables | `keys(output.subnet_ids)` (un changement de clé = recréation) |
| Validations | `expect_failures = [var.environment]` sur une valeur interdite |
| Tags obligatoires | présence de `managed-by`, `environment` |

## Exemples

Module pur (sans provider) — `modules/naming/tests/naming.tftest.hcl` :

```hcl
run "rejects_invalid_environment" {
  command = plan
  variables {
    environment = "staging"
  }
  expect_failures = [var.environment]
}
```

Layer enfant avec data source du parent mocké — `services/tests/services.tftest.hcl` :

```hcl
mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = { location = "francecentral" }
  }
}

run "identity_in_foundation_resource_group" {
  command = apply
  assert {
    condition     = data.azurerm_resource_group.foundation.name == "rg-example-prod-frc-001"
    error_message = "services doit lire le resource group créé par foundation."
  }
}
```

Plusieurs alias de provider (hub / spoke) : un `mock_provider "azurerm" { alias = "hub" }`
par alias.
