# Changelog

Format [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/), versionnement
[SemVer](https://semver.org/lang/fr/) (voir docs/conventions.md).

## [1.0.1] - 2026-11-24

### Corrigé

- pre-commit : `terraform_providers_lock` épingle `--tool-version` (échec sur un poste ou
  runner sans Terraform installé) ; vérifié par `check-tool-versions.sh`.
- `new-project.sh --git` : n'échoue plus sans identité Git configurée (fichiers indexés,
  commit à faire).

## [1.0.0] - 2026-11-24

Première version, à partir des templates de mission (`templates` v1.2.x) et du dépôt
`terraform-precommit-hooks`, généralisés.

### Ajouté

- `scripts/new-project.sh` : génère un projet (scaffold + templates copiés, renommage du
  workload, placeholders agent pool / service connections / variable groups, `git init`).
- `scaffold/terraform-azure` : configs qualité, Makefile, template de PR, layers
  `foundation` → `services`, module `naming`, tests `mock_provider`, lock files 4 plateformes.
- `tf-plan.yml` : résumé du plan (onglet Extensions) et avertissement par suppression ou
  remplacement ; `blockOnDestroy` bloque l'apply hors PR (`SucceededWithIssues`).
  Orchestrateurs : `blockOnDestroy` (défaut `true`) ; pipelines du scaffold : paramètre
  runtime `allowDestroy`.
- `tf-ci.yml` : découverte automatique des `*.tftest.hcl` (`testsAutoDiscover`) ;
  contrôle d'alignement des versions (`checkToolVersions`) ; `terraformPaths` par défaut
  `[platform, modules]`.
- `tf-tools.yml` : cache des binaires TFLint et gitleaks par version (en plus des
  providers, plugins TFLint et venv Checkov).
- `scripts/check-tool-versions.sh` : versions.yml ↔ `.pre-commit-config.yaml`, en hook et en CI.
- pre-commit : `check-json`, `check-case-conflict`, shebangs, taille max 1 Mo, shellcheck,
  `tool-versions` ; commits `Merge`/`Revert` générés par Git acceptés ;
  `terraform_providers_lock` exclu des modules partagés.
- Docs : pipelines, pre-commit, mise en place ADO, conventions, tests.
- CI GitHub Actions du dépôt : pre-commit + smoke test d'un projet généré.

### Modifié

- Variable groups : préfixe paramétrable `variableGroupPrefix` (défaut `terraform`) au
  lieu d'un préfixe client codé en dur.
- `tf-register-providers.yml` : liste des namespaces paramétrable (`providers`).
- `.gitignore` : les `tfvars/<env>.tfvars` sont versionnés (non secrets) ; exclusion des
  `*.auto.tfvars`, `*.local.tfvars`, `*secret*.tfvars`, `.env*`, plans et résumés.
- Tests Terraform versionnés et exécutés en CI (ils étaient ignorés par Git dans le
  dépôt de modules).
