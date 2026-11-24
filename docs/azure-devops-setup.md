# Mise en place Azure DevOps

Prérequis d'un projet généré, dans l'ordre. Les noms sont ceux par défaut de
`new-project.sh` ; adapter si les options ont été changées.

## 1. Organisation et projet

- Installer l'extension **Terraform** (Microsoft DevLabs, `ms-devlabs.custom-terraform-tasks`) :
  tâches `TerraformInstaller@1` et `TerraformTask@5`.
- **Project settings > Pipelines > Settings** : activer *Limit job authorization scope
  to current project* et *... to referenced Azure DevOps repositories*.

## 2. Agent pool

- Managed DevOps Pool (recommandé : agents éphémères, réseau privé) ou Microsoft-hosted
  `ubuntu-latest` pour un projet sans réseau privé.
- Agents Linux x64 avec `bash`, `curl`, `python3` (+ `venv`), `git`.
- Valider la connectivité agent → Azure Resource Manager, Storage Account du backend,
  Key Vault, Private Endpoints et Private DNS si utilisés, `github.com` (téléchargement
  outils, en cas de miss de cache), `registry.terraform.io`, `pypi.org`.

## 3. Identités et service connections

Une identité par niveau d'environnement, en **Workload Identity Federation** (OIDC),
sans secret client.

| Niveau | Identité | Service connection |
| --- | --- | --- |
| Non-prod | `id-terraform-nonprod` | `sc-terraform-nonprod` |
| Prod | `id-terraform-prod` | `sc-terraform-prod` |

Droits minimaux :

| Périmètre | Rôle | Pourquoi |
| --- | --- | --- |
| Storage Account du backend | `Storage Blob Data Contributor` | lecture, écriture, lease (lock) du state |
| Storage Account du backend | `Reader` | lecture des propriétés du compte |
| Périmètre déployé | `Contributor` | ressources |
| Périmètre déployé | `Resource Policy Contributor` | si Terraform gère des Azure Policies |
| Périmètre déployé | `Role Based Access Control Administrator` (conditionnel) | si Terraform gère des role assignments ; préférer à `User Access Administrator` |

Pas d'`Owner` par défaut. La service connection prod n'est autorisée que pour les
pipelines prod (**Security > Pipeline permissions**), avec ses propres approvals/checks.

## 4. Backend Terraform

Storage Account dédié aux states, séparé prod / non-prod si possible : accès privé,
clés partagées désactivées, versioning et soft delete des blobs.

```bash
az group create -n rg-tfstate-prod -l francecentral
az storage account create -n sttfstateprod001 -g rg-tfstate-prod -l francecentral \
  --sku Standard_ZRS --kind StorageV2 --min-tls-version TLS1_2 \
  --allow-blob-public-access false --allow-shared-key-access false \
  --public-network-access Disabled
az storage account blob-service-properties update -n sttfstateprod001 -g rg-tfstate-prod \
  --enable-versioning true --enable-delete-retention true --delete-retention-days 30 \
  --enable-container-delete-retention true --container-delete-retention-days 30
az storage container create -n <workload> --account-name sttfstateprod001 --auth-mode login
```

Avec `--public-network-access Disabled`, ajouter un Private Endpoint `blob` joignable par
l'agent pool. Un container par workload ; une clé `<layer>-<env>.tfstate` par layer.

## 5. Variable Groups (Library)

| Groupe | Variables |
| --- | --- |
| `terraform-globals` | `BackendSubscriptionId`, `BackendRGName`, `BackendStorageAccountName` |
| `terraform-<workload>` | `BackendContainerName` (+ secrets du workload, marqués secrets ou liés à Key Vault) |

Autoriser chaque groupe pour les pipelines concernés (**Pipeline permissions**).

## 6. Environnements

Créer `dev`, `prod` (et autres), puis pour chacun, **Approvals and checks** :

- **Approvals** : approbateurs nommés ; en prod, interdire l'auto-approbation du demandeur ;
- **Branch control** : `refs/heads/main` uniquement, *Verify branch protection* coché ;
- **Exclusive lock** : un seul apply à la fois par environnement ;
- **Pipeline permissions** : seuls les pipelines du niveau concerné.

## 7. Dépôt et branch policies

**Repos > Branches > main > Branch policies** :

- *Require a minimum number of reviewers* (≥ 1, pas d'auto-approbation, reset au push) ;
- *Check for linked work items* (optionnel) ;
- *Check for comment resolution* ;
- *Limit merge types* : squash merge (historique linéaire, titre de PR Conventional Commits) ;
- **Build validation** : `pipelines/ci.yml`, *Required*, expiration immédiate au push ;
- **Build validation** optionnelle par workload : `platform/<workload>/pipelines/<workload>-nonprod.yml`
  avec un filtre de chemins `/platform/<workload>/*;/modules/*` (plans visibles en PR) ;
- *Automatically included reviewers* : référent IaC sur `/platform/*` et `/pipelines/*`.

**Repos > Security** : refuser *Force push* aux contributeurs (protège aussi les tags).

## 8. Pipelines

1. **Pipelines > New pipeline > Azure Repos Git > Existing YAML** :
   `pipelines/ci.yml`, puis `platform/<workload>/pipelines/<workload>-<niveau>.yml`.
2. Nommer : `ci`, `<workload>-nonprod`, `<workload>-prod`.
3. Premier run : **Permit** sur les ressources demandées (variable groups, service
   connection, environnement, dépôts de modules).
4. Lancer la CI sur `main` une première fois pour alimenter les caches.

## 9. Checklist

- [ ] Extension Terraform installée
- [ ] Agent pool joignable, réseau validé
- [ ] Service connections OIDC, droits minimaux, pipeline permissions
- [ ] Backend créé, privé, versioning et soft delete actifs
- [ ] Variable Groups créés et autorisés
- [ ] Environnements : approvals, branch control, exclusive lock
- [ ] Branch policies de `main` + build validation `ci.yml`
- [ ] Pipelines enregistrés, ressources autorisées
- [ ] Premier run CI sur `main` (caches)
