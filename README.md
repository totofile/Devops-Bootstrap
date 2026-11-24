# Devops-Bootstrap

Socle pour démarrer un projet IaC **Terraform / Azure / Azure DevOps** avec, dès le
premier commit : pipelines CI/CD optimisés, pre-commit, lint, scans de sécurité,
tests Terraform, conventions et documentation.

Issu de pratiques éprouvées en mission (landing zones Azure), généralisé et sans
référence client.

```mermaid
flowchart LR
    B[Devops-Bootstrap] -->|scripts/new-project.sh| P[Nouveau dépôt]
    P --> L[pre-commit local]
    P --> CI[CI : fmt, validate, test, TFLint, Checkov, gitleaks]
    P --> CD[CD : Plan par layer → approbation → Apply du plan publié]
```

## Démarrer un projet

```bash
git clone git@github.com:totofile/Devops-Bootstrap.git
cd Devops-Bootstrap
scripts/new-project.sh ~/work/mon-projet \
  --workload connectivity \
  --agent-pool mdp-mon-projet \
  --sc-nonprod sc-mon-projet-nonprod \
  --sc-prod sc-mon-projet-prod \
  --vg-prefix mon-projet-tf \
  --git
```

Puis dans le projet : `make setup && make check`, et la configuration Azure DevOps de
[docs/azure-devops-setup.md](docs/azure-devops-setup.md).

## Ce que contient un projet généré

| Élément | Détail |
| --- | --- |
| Pipelines | `ci.yml` (build validation) + un pipeline par workload et niveau d'environnement |
| Templates | `tf-ci`, `tf-plan`, `tf-apply`, orchestrateurs DAG, outils, modules git, providers |
| Qualité locale | pre-commit : hygiène, gitleaks, fmt, validate, lock file, TFLint, Checkov, shellcheck, versions, Conventional Commits, nom de branche |
| Terraform | layers `foundation` → `services` (contrat par data source), module `naming`, lock files 4 plateformes |
| Tests | `terraform test` avec `mock_provider`, découverts automatiquement en CI |
| Outillage | `Makefile` (`setup`, `check`, `test`, `lock`...), `scripts/check-tool-versions.sh` |
| Gouvernance | template de PR, `.gitignore` adapté aux tfvars versionnés, `.editorconfig`, `.gitattributes` |

## Contenu du dépôt

```text
.
├── pipelines/terraform/          # templates Azure DevOps (source, copiés dans chaque projet)
├── scaffold/terraform-azure/     # squelette de projet (configs, exemple Terraform, pipelines)
├── scripts/new-project.sh        # génère un projet à partir des deux dossiers ci-dessus
├── docs/
│   ├── pipelines-terraform.md    # fonctionnement CI/CD, DAG, plan/apply, sécurité
│   ├── pre-commit.md             # hooks locaux
│   ├── azure-devops-setup.md     # prérequis ADO : SC OIDC, backend, groups, environnements, policies
│   ├── conventions.md            # Git, arborescence, nommage, secrets, versionnement
│   └── testing.md                # stratégie terraform test avec mocks
├── .github/workflows/ci.yml      # CI de ce dépôt : pre-commit + smoke test du scaffold
└── CHANGELOG.md
```

## Principes

1. CI sans accès Azure ; CD = plan par layer, apply du plan publié, jamais en PR ni hors `main`.
2. Un layer = un root module = un state ; dépendances par data sources, pas de remote state.
3. Approbation, branch control et exclusive lock sur chaque environnement ADO.
4. Suppressions/remplacements bloqués par défaut, autorisés explicitement après relecture.
5. OIDC partout, une identité par niveau d'environnement, aucun secret dans le dépôt.
6. Versions d'outils centralisées et vérifiées entre local et pipeline ; binaires vérifiés SHA-256 et mis en cache.

Détails : [docs/pipelines-terraform.md](docs/pipelines-terraform.md).

## Templates : copie ou référence

Par défaut `new-project.sh` **copie** les templates dans `pipelines/templates/terraform/`
du projet (avec `BOOTSTRAP_VERSION`) : aucun accès inter-dépôt à configurer, adapté
quand ce dépôt est sur GitHub et le projet sur Azure Repos.

Pour plusieurs projets dans la même organisation ADO, importer ce dépôt dans Azure Repos
et le **référencer** par tag :

```yaml
resources:
  repositories:
    - repository: templates
      type: git
      name: <projet>/Devops-Bootstrap
      ref: refs/tags/v1.0.0

stages:
  - template: pipelines/terraform/tf-map-layers-envs.yml@templates
    parameters: { ... }
```

Règles de versionnement : [docs/conventions.md](docs/conventions.md#versionner-des-templates-partagés).

## Développer ce dépôt

```bash
pre-commit install --install-hooks
pre-commit run -a
scripts/new-project.sh /tmp/demo --git && make -C /tmp/demo check
```

Toute modification de version d'outil touche `pipelines/terraform/versions.yml`, le
`.pre-commit-config.yaml` racine et celui du scaffold (vérifié par le hook
`tool-versions`).

## Roadmap

- Pipeline de détection de drift planifié (plan `-detailed-exitcode` sur `main`, notification).
- Commentaire du résumé de plan sur la PR (API ADO).
- Terraform de bootstrap du backend (storage account, private endpoint, RBAC).
- Scaffold `terraform-docs` pour les README de modules.
- Variante GitHub Actions des templates.
- Templates hors Terraform (Ansible, conteneurs).
