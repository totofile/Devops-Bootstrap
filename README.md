# Bootstrap Terraform / Azure DevOps

Squelette à copier pour démarrer un projet Terraform sur Azure, déployé par Azure DevOps.

## Démarrer un projet

Copier les fichiers versionnés, sans l'historique Git :

```bash
mkdir ../mon-projet && git archive HEAD | tar -x -C ../mon-projet
```

Dans le nouveau dossier, faire le premier commit, puis :

1. Remplacer les valeurs `__...__` (les retrouver : `grep -rn "__[A-Z_]*__" pipelines platform`).

   | Valeur | Signification |
   | --- | --- |
   | `__AGENT_POOL__` | Agent pool Azure DevOps |
   | `__SC_NONPROD__`, `__SC_PROD__` | Service connections |
   | `__VG_PREFIX__` | Préfixe des variable groups |

2. Renommer le workload `example` : dossier `platform/example`, fichiers et contenu de ses pipelines.
3. Renseigner `subscription_id` dans `tfvars/<env>.tfvars`.
4. Suivre [docs/azure-devops-setup.md](docs/azure-devops-setup.md).
5. Installer les hooks locaux : `pip install pre-commit && pre-commit install --install-hooks`.

## Contenu

```text
.pre-commit-config.yaml, .tflint.hcl, .checkov.yaml   # qualité
pipelines/ci.yml                                      # build validation des PR
pipelines/templates/terraform/                        # templates partagés
platform/<workload>/<layer>/                          # un layer = un state
platform/<workload>/pipelines/                        # un pipeline par niveau d'environnement
```

| Template | Rôle |
| --- | --- |
| `tf-ci.yml` | fmt, validate, TFLint, Checkov, gitleaks, sans accès Azure |
| `tf-map-layers-envs.yml` | Enchaîne plan et apply des layers, un parent au plus par layer |
| `tf-map-stages.yml` | Pareil, avec plusieurs parents ou un parent dans un autre environnement |
| `tf-plan.yml`, `tf-apply.yml` | Un stage plan et un stage apply par layer et environnement |
| `tf-git-modules.yml` | Accès aux modules Terraform d'un autre dépôt Azure Repos |
| `tf-tools.yml`, `versions.yml` | Installation, cache et versions des outils |

## Fonctionnement

```mermaid
flowchart LR
    PR[Pull Request] --> CI[CI + plan]
    CI -->|merge sur main| P[Plan]
    P -->|suppression ou remplacement| X[Apply bloqué]
    P -->|sinon| A[Approbation ADO]
    A --> AP[Apply du plan publié]
```

- Apply sur `main` uniquement, jamais en PR, et toujours à partir du plan publié.
- Apply bloqué si le plan supprime ou remplace une ressource. Après relecture, relancer le
  pipeline avec `allowDestroy` coché.
- State : `<layer>-<env>.tfstate`, dans le container du workload, avec authentification Entra ID.
- Entre layers : data sources Azure, pas de `terraform_remote_state`.
- Secrets : Library Azure DevOps, transmis par `terraformEnvVars` (`TF_VAR_*`).

## En local uniquement

- **pre-commit** : `pre-commit run -a`. Ses versions d'outils doivent rester égales à celles de
  `versions.yml` ; un hook le vérifie.
- **terraform test** : les `*.tftest.hcl` sont ignorés par Git.

Aucun pipeline ne lance l'un ou l'autre.

## Ajouter un layer

1. Copier `platform/example/foundation`.
2. Après un changement de provider, régénérer le lock file dans le layer :

   ```bash
   terraform init -backend=false -upgrade && terraform providers lock -platform=linux_amd64 -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64
   ```

3. Déclarer le layer et son `dependsOnLayer` dans les pipelines du workload.
