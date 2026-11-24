# Conventions

## Git

- Trunk-based : `main` protégée, branches courtes, PR obligatoire.
- Branches : `feature/<description>`, `bugfix/<description>`, `hotfix/<description>`
  (minuscules, tirets). Pas de branche par environnement, sauf contrainte validée.
- Commits et titres de PR : [Conventional Commits](https://www.conventionalcommits.org/)
  `type(scope)!: description` ; `scope` = workload ou module (`feat(connectivity): ...`).
- Squash merge : un commit par PR sur `main`.

## Arborescence

```text
platform/<workload>/<layer>/   # root modules : un state chacun
modules/<module>/              # modules partagés : sans backend ni lock file
pipelines/                     # ci.yml + templates/terraform
scripts/                       # outillage du dépôt
docs/                          # ADR, schémas, procédures
```

- Workloads courts et stables (`connectivity`, `identity`, `security`, `management`, ...).
- Ne créer un layer que pour un cycle de vie ou un rayon d'impact distinct.
- Ne créer un module que pour un motif **répété** (règles firewall, NSG, ...) :
  pas de module enveloppe autour d'une seule ressource.

## Root module (layer)

| Fichier | Contenu |
| --- | --- |
| `versions.tf` | `required_version`, `required_providers` (contraintes `~>`) |
| `backend.tf` | `backend "azurerm" {}` partiel, valeurs injectées par le pipeline |
| `providers.tf` | configuration des providers (`subscription_id` explicite) |
| `main.tf` | ressources, modules, data sources des layers parents |
| `variables.tf` | variables documentées (`description`, `type`, `validation`) |
| `outputs.tf` | outputs documentés : le contrat lu par les autres layers |
| `tfvars/<env>.tfvars` | valeurs non secrètes par environnement |
| `tests/<layer>.tftest.hcl` | tests avec `mock_provider` |
| `.terraform.lock.hcl` | committé, multi-plateforme |

## Nommage

- Ressources Azure : `<type>-<workload>-<env>-<région>-<instance>` (abréviations
  [CAF](https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/resource-abbreviations)),
  calculé par `modules/naming`.
- Terraform : `snake_case` (TFLint `terraform_naming_convention`) ; `this` pour la
  ressource principale unique d'un module.
- Stages ADO : `Plan_<layer>_<env>` / `Apply_<layer>_<env>` (générés).
- States : `<layer>-<env>.tfstate`, container `<workload>`.

## Tags

Tags communs fusionnés dans `locals.tags` : `environment`, `managed-by = terraform`,
`layer`, + tags d'organisation (`owner`, `cost-center`, ...) depuis les tfvars. Les
imposer côté plateforme par Azure Policy (héritage depuis le resource group).

## Secrets

- Jamais dans le dépôt, les tfvars, les outputs non `sensitive`, ni les logs.
- Azure DevOps Library (liée à Key Vault de préférence) → `terraformEnvVars` → `TF_VAR_*`.
- `.gitignore` exclut `*.auto.tfvars`, `*.local.tfvars`, `*secret*.tfvars`, `.env*` ;
  gitleaks en local et en CI.

## Exceptions qualité

- Checkov global (`.checkov.yaml`) : ID + raison + référence (PR, ticket, ADR).
- Checkov ressource : `#checkov:skip=CKV_AZURE_XXX: raison` sur la ressource.
- TFLint : `# tflint-ignore: <règle> # raison` au plus près.

## Versionner des templates partagés

Si les templates ou modules sont consommés depuis un dépôt central (plutôt que copiés) :

- tag annoté `vMAJEUR.MINEUR.CORRECTIF` sur le commit de merge ;
- correctif rétro-compatible → `Z+1` ; paramètre optionnel ou nouveau module → `Y+1` ;
  paramètre renommé/supprimé, défaut modifié, interface de module changée → `X+1` ;
- un tag publié n'est jamais déplacé ni supprimé (les plans relus en dépendent) ;
- la montée de version se fait par PR dans le dépôt consommateur (`ref: refs/tags/...`
  des pipelines et `?ref=` des modules ensemble).
