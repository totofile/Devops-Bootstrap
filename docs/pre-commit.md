# pre-commit

Contrôles locaux rapides et déterministes, avant commit et push. Même outillage et
mêmes versions que la CI ([pipelines-terraform.md](pipelines-terraform.md) § 1), qui
reste l'autorité finale.

```mermaid
flowchart LR
    A[Code Terraform] --> B[pre-commit local]
    B --> C[format + validate + lint + scan]
    C --> D{OK ?}
    D -- Oui --> E[commit / push]
    D -- Non --> F[correction locale]
    F --> A
```

## Installation

```bash
pip install pre-commit        # ou : pipx install pre-commit
pre-commit install --install-hooks
pre-commit run --all-files
```

`pre-commit install` installe les hooks `pre-commit`, `commit-msg` et `pre-push`
déclarés dans `default_install_hook_types`. Raccourci : `make setup`.

Prérequis locaux : `git`, `python3`, `checkov` (pip, version de `versions.yml`).
Terraform et TFLint sont téléchargés par les hooks à la version épinglée
(`--hook-config=--tool-version=...`, cache `~/.cache/pre-commit-terraform`).

## Hooks

`.pre-commit-config.yaml` est la source de vérité ; ce tableau résume.

| Stage | Contrôles |
| --- | --- |
| `pre-commit` | espaces, fin de fichier, fins de ligne LF, YAML, JSON, conflits de merge, conflits de casse, shebangs, gros fichiers (> 1 Mo), clés privées, pas de commit sur `main`, gitleaks, `terraform fmt`, `terraform validate`, lock file multi-plateforme, TFLint, Checkov, shellcheck, alignement des versions |
| `commit-msg` | header Conventional Commits (`Merge` / `Revert` générés par Git tolérés) |
| `pre-push` | branche `feature|bugfix|hotfix/<description>` en minuscules et tirets |

### Fichiers associés

- `.tflint.hcl` : preset `recommended`, ruleset `azurerm`, variables/outputs documentés,
  convention de nommage, structure standard de module ; modules locaux inspectés.
- `.checkov.yaml` : framework Terraform, sortie compacte, pas de téléchargement de
  modules externes. Toute exception globale porte un ID, une raison et une référence de
  revue ; une exception propre à une ressource reste inline.

Les hooks chargent ces fichiers via `__GIT_WORKING_DIR__` : ils restent à la racine.

### Lock file des providers

`terraform_providers_lock` en mode `check-lockfile-is-cross-platform` pour
`linux_amd64`, `darwin_amd64`, `darwin_arm64`, `windows_amd64`. Ce mode compte les
checksums `h1:` par plateforme, sans vérifier leur validité. Générer avec la même liste
(`make lock`) :

```bash
terraform init -backend=false -upgrade
terraform providers lock -platform=linux_amd64 -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64
```

`init` d'abord : `providers lock` échoue si des modules ne sont pas installés.
Les modules partagés (`modules/`) sont exclus : le root module appelant épingle les
providers.

### Alignement des versions

`scripts/check-tool-versions.sh` compare `pipelines/templates/terraform/versions.yml` et
`.pre-commit-config.yaml` (Terraform, TFLint, gitleaks) et avertit si le Checkov local
diffère. Il tourne en hook quand l'un des deux fichiers change, et en CI.

Monter une version : modifier les deux fichiers dans la même PR.

### Conventions Git

- `conventional-commit` vérifie le header `type(scope)!: description` (pas le corps ni
  les footers).
- `branch-name` (pre-push) impose `feature|bugfix|hotfix/<description>`.
- `no-commit-to-branch` bloque les commits directs sur `main`.

Contournables localement (`--no-verify`, hooks non installés) : appliquer les mêmes
règles côté serveur (branch policies, build validation, restriction des noms de branche
via les permissions ADO).

## Hors pre-commit

Les hooks restent limités aux contrôles rapides. Les `terraform test` versionnés
(providers mockés) tournent en CI ; ils peuvent être lancés localement avec `make test`.
Un test sans `mock_provider` crée de vraies ressources : il n'a rien à faire dans un
hook ni dans la build validation.

## Crédits

- [antonbabenko/pre-commit-terraform](https://github.com/antonbabenko/pre-commit-terraform)
- [pre-commit/pre-commit-hooks](https://github.com/pre-commit/pre-commit-hooks)
- [gitleaks](https://github.com/gitleaks/gitleaks)
- [shellcheck-py](https://github.com/shellcheck-py/shellcheck-py)
