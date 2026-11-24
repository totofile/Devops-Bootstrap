# __PROJECT__

Infrastructure as Code Terraform sur Azure, déployée par Azure DevOps.

- CI sans accès Azure (fmt, validate, tests, TFLint, Checkov, gitleaks) en build validation de `main`.
- Un layer = un root module = un state `<layer>-<env>.tfstate`.
- Plan en PR, apply uniquement sur `main`, après approbation de l'environnement ADO, à partir du plan publié.

## Démarrage

```bash
make setup      # pre-commit + hooks pre-commit, commit-msg, pre-push
make check      # équivalent local de la CI
make help       # toutes les cibles
```

Outils : Terraform, TFLint, Checkov, gitleaks aux versions de
[`pipelines/templates/terraform/versions.yml`](pipelines/templates/terraform/versions.yml)
(alignement contrôlé par le hook `tool-versions` et par la CI).

## Arborescence

```text
.
├── .azuredevops/pull_request_template.md
├── .pre-commit-config.yaml / .tflint.hcl / .checkov.yaml
├── Makefile
├── docs/                           # documentation de référence (issue de Devops-Bootstrap)
├── scripts/check-tool-versions.sh
├── modules/                        # modules partagés, sans lock file ni backend
│   └── naming/
├── pipelines/
│   ├── ci.yml                      # build validation de main
│   └── templates/terraform/        # templates CI / Plan / Apply (issus de Devops-Bootstrap)
└── platform/
    └── <workload>/
        ├── pipelines/<workload>-<nonprod|prod>.yml
        └── <layer>/                # root module : backend.tf, versions.tf, providers.tf,
            ├── tfvars/<env>.tfvars # main.tf, variables.tf, outputs.tf, .terraform.lock.hcl
            └── tests/*.tftest.hcl
```

## Workloads

| Workload | Pipelines | Environnements | DAG |
| --- | --- | --- | --- |
| `example` | `platform/example/pipelines/example-{nonprod,prod}.yml` | dev, prod | `foundation` → `services` |

## Ajouter un layer

1. Copier un layer existant dans `platform/<workload>/<layer>/`.
2. Adapter `tfvars/<env>.tfvars` (aucun secret).
3. `make lock`, puis committer `.terraform.lock.hcl`.
4. Déclarer le layer et son `dependsOnLayer` dans le pipeline du workload.
5. Ajouter `tests/<layer>.tftest.hcl` avec `mock_provider`.

## Documentation

- [Pipelines Terraform](docs/pipelines-terraform.md) : CI, DAG, plan/apply, sécurité
- [Mise en place Azure DevOps](docs/azure-devops-setup.md)
- [pre-commit](docs/pre-commit.md) · [Tests](docs/testing.md) · [Conventions](docs/conventions.md)

## Conventions

- Branches `feature|bugfix|hotfix/<description>` ; commits Conventional Commits.
- Aucun commit direct sur `main` : PR, build validation et reviewer obligatoires.
- Secrets : Azure DevOps Library uniquement, injectés via `terraformEnvVars` (`TF_VAR_*`).
- Dépendances entre layers par data sources Azure, jamais `terraform_remote_state`.
