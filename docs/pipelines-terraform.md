# Pipelines Terraform — fonctionnement et bonnes pratiques

Logique CI/CD Terraform sur Azure DevOps : architecture des pipelines, templates,
dépendances entre layers, génération des plans, mécanisme d'apply et règles de
sécurité. Modèle reproductible pour tout nouveau workload.

## Vue d'ensemble

La validation du code est séparée du déploiement :

- la **CI** valide le code sans accéder à Azure ;
- la **CD** génère un plan Terraform par layer et par environnement ;
- une **Pull Request** ne peut jamais déclencher un apply ;
- sur `main`, l'apply utilise le plan déjà publié et approuvé ;
- chaque layer possède son propre state Terraform ;
- les dépendances entre layers sont explicites dans les pipelines appelants.

```mermaid
flowchart TD
    A[Branche feature] --> B[pre-commit local]
    B --> C[Pull Request vers main]
    C --> D[CI Terraform]

    D --> D0[Versions alignées]
    D0 --> D1[terraform fmt]
    D1 --> D2[terraform validate]
    D2 --> D3[terraform test]
    D3 --> D4[TFLint]
    D4 --> D5[Checkov]
    D5 --> D6[gitleaks]

    D6 --> E{Contrôles réussis ?}
    E -->|Non| F[Merge bloqué]
    E -->|Oui| G[Plans des workloads concernés]

    G --> H{Branche main ?}
    H -->|Non : Pull Request| I[Plan uniquement]
    H -->|Oui| S{Suppression ou remplacement ?}
    S -->|Oui et allowDestroy=false| X[Apply bloqué, relecture]
    S -->|Non| J[Approbation environnement ADO]
    J --> K[Apply du plan publié]
```

## Organisation des fichiers

Dans un projet généré par `scripts/new-project.sh` :

```text
pipelines/
├── ci.yml                               # build validation de main
└── templates/terraform/                 # copiés depuis Devops-Bootstrap/pipelines/terraform
    ├── versions.yml
    ├── tf-tools.yml
    ├── tf-ci.yml
    ├── tf-map-layers-envs.yml
    ├── tf-map-stages.yml
    ├── tf-plan.yml
    ├── tf-apply.yml
    ├── tf-git-modules.yml
    ├── tf-register-providers.yml
    └── BOOTSTRAP_VERSION                # version d'origine des templates

platform/<workload>/
├── pipelines/<workload>-nonprod.yml
├── pipelines/<workload>-prod.yml
└── <layer>/ ...
```

| Fichier | Rôle |
|---|---|
| `ci.yml` → `tf-ci.yml` | Contrôles statiques communs et obligatoires |
| `tf-map-layers-envs.yml` | DAG Plan/Apply : mêmes layers pour chaque environnement, un parent par layer |
| `tf-map-stages.yml` | DAG explicite : plusieurs parents, parents dans un autre environnement |
| `tf-plan.yml` | init, plan, résumé du plan, Checkov sur le plan, artefact |
| `tf-apply.yml` | Apply sécurisé du plan publié |
| `tf-tools.yml` | Installation vérifiée (SHA-256) et mise en cache des outils |
| `tf-git-modules.yml` | Accès authentifié aux modules `git::ssh` d'Azure Repos en pipeline |
| `tf-register-providers.yml` | Enregistrement des resource providers Azure avant les plans |
| `versions.yml` | Source unique des versions des outils côté pipeline |

```mermaid
flowchart LR
    P1[Pipeline workload] --> O[tf-map-layers-envs.yml / tf-map-stages.yml]
    O --> P[tf-plan.yml]
    O --> A[tf-apply.yml]

    CI[ci.yml] --> TC[tf-ci.yml]
    TC --> T[tf-tools.yml]
    P --> T
    A --> T

    CI --> V[versions.yml]
    P --> V
    A --> V
    PC[.pre-commit-config.yaml] -. check-tool-versions.sh .- V
```

## 1. CI : bloquer les erreurs avant le plan

`pipelines/ci.yml` est la **build validation** des PR vers `main`. Elle tourne aussi sur
`main` après merge, ce qui garde `main` vert et alimente les caches (une PR lit le cache
de `main` mais ne peut pas l'écrire).

Elle s'exécute sans backend ni accès Azure.

### Contrôles exécutés

1. alignement des versions `versions.yml` ↔ `.pre-commit-config.yaml` ;
2. `terraform fmt -check -recursive` ;
3. `terraform init -backend=false -lockfile=readonly` + `terraform validate` sur chaque dossier contenant des `.tf` ;
4. `terraform test` sur chaque dossier contenant des `*.tftest.hcl` (découverte automatique) ;
5. TFLint (`--recursive`, `.tflint.hcl` racine) ;
6. Checkov sur le code (`.checkov.yaml` racine) ;
7. gitleaks.

### Pourquoi avant Azure ?

- retour rapide, sans dépendance à une infrastructure déployée ;
- impossible d'utiliser la CI comme raccourci vers Azure ;
- retour identique pour tous les workloads ;
- aucun plan si la qualité minimale n'est pas respectée.

Les mêmes contrôles tournent en local via `.pre-commit-config.yaml` (voir
[pre-commit.md](pre-commit.md)). Les hooks peuvent être contournés (`--no-verify`) :
la CI reste l'autorité finale.

### Paramètres de `tf-ci.yml`

| Paramètre | Défaut | Usage |
|---|---|---|
| `terraformPaths` | `[platform, modules]` | Dossiers à valider |
| `lockfileReadonly` | `true` | `false` pour un dépôt de modules sans lock file |
| `testsAutoDiscover` | `true` | Teste tout dossier contenant `*.tftest.hcl` |
| `tests` | `[]` | Tests explicites `{ path, varFile }` |
| `providerCache` | `true` | Cache des providers indexé sur les lock files |
| `gitModules` | `false` | Modules `git::ssh` d'Azure Repos (voir § 14) |
| `checkToolVersions` | `true` | Lance `scripts/check-tool-versions.sh` s'il existe |

## 2. Modèle Layer / State

Un layer est un **root module Terraform indépendant** : `platform/<workload>/<layer>/`.

Chaque layer possède son cycle de vie, son state, ses `tfvars/<env>.tfvars`, son
`.terraform.lock.hcl`, ses plans et artefacts.

```text
Workload : connectivity
Layer    : hub-network
Env      : prod
State    : hub-network-prod.tfstate
```

Ce découpage limite le rayon d'impact : une erreur dans un layer ne met pas en jeu
tous les states de la plateforme. Ne pas créer de layer sans besoin de cycle de vie
distinct.

## 3. Définition d'un pipeline workload

Un pipeline de workload décrit uniquement : environnements, layers, dépendances,
variables techniques, service connection, agent pool. Il délègue tout le reste aux
templates.

**Un pipeline par niveau d'environnement** (`<workload>-nonprod.yml`,
`<workload>-prod.yml`) : chaque niveau a sa propre identité (service connection), et
la service connection prod n'est autorisée que pour les pipelines prod.

```yaml
parameters:
  - name: allowDestroy
    type: boolean
    default: false

stages:
  - template: /pipelines/templates/terraform/tf-map-layers-envs.yml
    parameters:
      workload: connectivity
      variableGroupPrefix: terraform
      blockOnDestroy: ${{ not(parameters.allowDestroy) }}
      envs:
        - prod
      layers:
        - name: hub-network
          dependsOnLayer: ''
        - name: hub-dns
          dependsOnLayer: hub-network
      ServiceConnection: sc-terraform-prod
      AgentPool: my-agent-pool
```

## 4. Orchestration des stages

Pour chaque couple `layer × environnement`, l'orchestrateur génère
`Plan_<layer>_<env>` et `Apply_<layer>_<env>` (tirets remplacés par des underscores :
ADO les interdit dans un nom de stage).

```mermaid
flowchart LR
    P[Plan layer parent] --> A[Apply layer parent]
    A --> PC[Plan layer enfant]
    PC --> AC[Apply layer enfant]
```

Le plan d'un layer enfant attend le succès du plan parent, puis le succès **ou** le
`Skipped` de l'apply parent. Un apply est `Skipped` sans bloquer l'enfant en PR ou
quand le plan parent ne contient aucun changement.

### `tf-map-stages.yml` : DAG explicite

Quand un layer a plusieurs parents, ou un parent dans un autre environnement :

```yaml
stages:
  - template: /pipelines/templates/terraform/tf-map-stages.yml
    parameters:
      workload: datalake
      ServiceConnection: sc-terraform-nonprod
      AgentPool: my-agent-pool
      deployments:
        - { layer: network, env: dev, dependsOn: '' }
        - { layer: network, env: rec, dependsOn: '' }
        - layer: storage
          env: dev
          dependsOn: network@dev, network@rec
```

`dependsOn` est une **chaîne** obligatoire (`''` pour une racine, parents
`<layer>@<env>` séparés par des virgules) : ADO ne sait pas mesurer une liste imbriquée
dans un élément de boucle. Chaque parent doit être déclaré dans `deployments`. Le
paramètre `dependsOn` de l'orchestrateur (ex. `[RegisterProviders]`) s'applique aux
racines du DAG.

## 5. Stage Plan

```mermaid
flowchart LR
    A[Checkout] --> B[Outils + caches]
    B --> C[Init backend]
    C --> D[Pré-contrôles du workload]
    D --> E[terraform plan]
    E --> F[Export JSON]
    F --> R[Résumé + détection destroy]
    R --> G[Checkov sur le plan]
    G --> H[Publication de l'artefact]
```

```bash
terraform init -input=false -lockfile=readonly   # versions des providers = lock file commité
terraform plan -input=false -lock-timeout=10m -var-file=tfvars/<env>.tfvars -out=tf.plan
```

`TerraformTask@5` ajoute `-detailed-exitcode` et publie `changesPresent` :
`true` → un apply est nécessaire ; `false` → aucun apply. Le plan est aussi affiché dans
l'onglet **Terraform Plan** du run.

### Résumé du plan et suppressions

Un résumé (create / update / replace / delete) est publié dans l'onglet **Extensions**
du run, avec un avertissement par ressource supprimée ou remplacée.

Avec `blockOnDestroy: true` (défaut des orchestrateurs), hors PR, un plan destructif
termine en `SucceededWithIssues` : l'apply (condition `Succeeded`) et les layers enfants
ne tournent pas. Après relecture, relancer le run avec le paramètre runtime
`allowDestroy=true`. En PR, seul l'avertissement est émis, pour ne pas bloquer le plan
des layers enfants.

### Contenu de l'artefact

Code du layer, tfvars, `definitions/`, lock file, `tf.plan`, `tfplan.json`, modules
locaux `modules/**`. L'arborescence du dépôt est conservée : les chemins relatifs vers
les modules restent valides dans l'apply.

> **Sécurité** : `tf.plan` et `tfplan.json` contiennent les valeurs en clair, y compris
> celles marquées `sensitive`. Restreindre la lecture des runs (permissions du pipeline)
> et privilégier les valeurs éphémères (`ephemeral = true`, write-only arguments) pour
> les secrets.

## 6. Stage Apply

```bash
terraform apply -input=false -lock-timeout=10m tf.plan
```

Aucun checkout, aucun recalcul : l'apply télécharge l'artefact du layer et applique
le plan relu.

```mermaid
flowchart LR
    A[Plan Succeeded] --> B[changesPresent = true]
    B --> C[refs/heads/main]
    C --> D[Hors Pull Request]
    D --> E[Approbation environnement ADO]
    E --> F[Apply du plan publié]
```

Si le state a évolué depuis le plan, Terraform refuse le plan périmé : impossible
d'appliquer une décision qui n'a pas été relue.

L'environnement ADO `<env>` porte les contrôles opérationnels : approbations, branch
control `main`, exclusive lock, traçabilité.

## 7. Backend Terraform

Le backend (`backend "azurerm" {}` partiel) est injecté par les templates depuis les
Variable Groups :

| Groupe | Variables |
|---|---|
| `<prefix>-globals` | `BackendSubscriptionId`, `BackendRGName`, `BackendStorageAccountName` |
| `<prefix>-<workload>` | `BackendContainerName` |

`<prefix>` = `variableGroupPrefix` (défaut `terraform`). Clé de state :
`<layer>-<env>.tfstate`. Authentification Entra ID : aucune clé de Storage Account
n'est injectée. Mise en place : [azure-devops-setup.md](azure-devops-setup.md).

## 8. Dépendances entre layers

Pas de `terraform_remote_state` : les layers lisent les ressources déployées par
**data sources Azure**.

- interfaces explicites (nom, ID) au lieu d'un state complet exposé ;
- un parent doit exister avant le plan enfant : le DAG matérialise cet ordre ;
- la suppression d'un parent bloque logiquement ses enfants ;
- une ressource n'est gérée que par **un seul** state.

```mermaid
flowchart LR
    A[Layer parent] -->|Data source Azure| B[Layer enfant]
    P[Plan + Apply parent] --> PE[Plan enfant]
```

Le scaffold illustre ce contrat : `services` lit le resource group de `foundation`,
et chaque test fige le nom attendu.

## 9. Variables spécifiques à un layer

### `terraformEnvVars`

Variables d'environnement des seuls processus `terraform plan` et `terraform apply`
(ce n'est ni un environnement ADO ni un workspace).

```yaml
terraformEnvVars:
  TF_VAR_vpn_shared_key: $(VpnS2sSharedKey)
```

Les valeurs éphémères doivent aussi être fournies à l'apply d'un plan enregistré.

### `terraformPreChecks`

Étapes exécutées après `init` et avant `plan` ou `apply`.

```yaml
terraformPreChecks:
  - bash: |
      set -euo pipefail
      [[ -n "$REQUIRED_VALUE" ]] || exit 1
    displayName: Verify prerequisite
    env:
      REQUIRED_VALUE: $(RequiredValue)
```

Un pré-contrôle échoue explicitement, n'affiche jamais de secret, définit son propre
`env`, est idempotent et reste propre au layer.

## 10. Sécurité des secrets

- aucun secret en dur dans le YAML ni dans les tfvars versionnés ;
- secrets dans Azure DevOps Library (idéalement liée à un Key Vault), résolus au runtime ;
- service connections en Workload Identity Federation (OIDC), sans secret client ;
- vérification explicite qu'un secret attendu est configuré (pré-contrôle) ;
- aucun secret imprimé dans les logs ;
- `sensitive = true` sur les variables et outputs sensibles ; `ephemeral` quand la valeur
  ne doit pas être persistée dans le plan ni le state.

## 11. Versions et caches

`versions.yml` centralise Terraform, TFLint, Checkov et gitleaks. Le script
`scripts/check-tool-versions.sh` échoue si `.pre-commit-config.yaml` diverge (hook local
+ étape CI).

| Cache (`Cache@2`) | Clé | Gain |
|---|---|---|
| Providers Terraform | OS + version Terraform + `**/.terraform.lock.hcl` | Pas de téléchargement registry |
| Binaire TFLint | OS + version | Pas d'appel GitHub (rate limit) |
| Plugins TFLint | OS + `.tflint.hcl` | Pas d'appel GitHub au `tflint --init` |
| venv Checkov | OS + version | Pas de `pip install` (~1 min) |
| Binaire gitleaks | OS + version | Pas d'appel GitHub |

Les caches sont stockés côté Azure DevOps : ils survivent aux agents éphémères
(Managed DevOps Pool). Les binaires sont vérifiés par SHA-256 au téléchargement.

## 12. Reproduire le modèle pour un nouveau workload

1. Copier `platform/example/` en `platform/<workload>/` (ou `new-project.sh --workload`).
2. Un dossier par layer ; `backend.tf` partiel ; `tfvars/<env>.tfvars`.
3. `make lock` et committer les lock files.
4. Créer le Variable Group `<prefix>-<workload>` avec `BackendContainerName`, et le container.
5. Adapter `pipelines/<workload>-{nonprod,prod}.yml` : layers, `dependsOnLayer`, filtres `paths`.
6. Enregistrer les pipelines dans ADO, autoriser variable groups / service connection / environnement.
7. Ajouter le pipeline en build validation de `main` (filtre de chemins) pour voir les plans en PR.
8. Déployer d'abord les layers racines, puis leurs enfants.

## 13. Bonnes pratiques à conserver

1. Un root module = un state ; une ressource = un state propriétaire.
2. Aucun `terraform_remote_state` complet entre layers ; dépendances explicites.
3. Lock files committés, `init -lockfile=readonly` en pipeline.
4. Versions des outils centralisées et vérifiées.
5. CI identique pour tous les workloads, sans accès Azure.
6. Plan obligatoire ; apply du plan publié, jamais recalculé.
7. Aucun apply en PR ni hors `main`.
8. Approval, branch control `main` et exclusive lock sur chaque environnement.
9. Suppressions bloquées par défaut, autorisées explicitement après relecture.
10. Authentification Entra ID / OIDC ; une identité par niveau d'environnement.
11. Aucun secret dans le dépôt ni dans les logs.
12. Aucun pipeline de destruction.
13. Tests Terraform versionnés avec providers mockés.
14. Documentation du DAG au plus près du workload.

## 14. Modules Git partagés (Azure Repos)

Les modules versionnés dans un autre dépôt Azure Repos du même projet sont référencés
en SSH, épinglés sur un tag :

```hcl
module "virtual_network" {
  source = "git::ssh://git@ssh.dev.azure.com/v3/<org>/<project>/<repo>//modules/virtual-network?ref=v1.0.0"
}
```

En pipeline, `tf-git-modules.yml` réécrit l'URL en HTTPS (`url.<https>.insteadOf`) et
passe `System.AccessToken` aux seules étapes `terraform init` et Checkov via
`GIT_CONFIG_*` : rien n'est écrit sur l'agent. Le job doit référencer le dépôt
(`resources.repositories` + paramètre `moduleRepositories` / `gitModules: true`) pour
que le jeton y ait accès quand « Limit job authorization scope » est actif.

## 15. Restitution courte

> Chaque workload Terraform est divisé en roots indépendants, chacun avec son state.
> Le pipeline du workload déclare les layers et leurs dépendances ; un orchestrateur
> commun les transforme en DAG Plan → Apply. Une PR exécute la CI et les plans, jamais
> d'apply. Sur `main`, l'apply est soumis à l'approbation de l'environnement Azure
> DevOps, applique exactement le plan publié en artefact, et est bloqué par défaut si
> le plan supprime ou remplace une ressource. Le backend utilise Entra ID ; les layers
> échangent leurs contrats par data sources Azure.

## 16. Checklist avant mise en production

- [ ] Build validation configurée sur `main`
- [ ] Pipelines du workload enregistrés dans Azure DevOps
- [ ] Agent pool disponible et réseau validé (ARM, backend, Key Vault, private endpoints)
- [ ] Service connections OIDC configurées, une par niveau d'environnement
- [ ] Variable Groups créés
- [ ] Backend précréé, accès privé, droits data plane validés
- [ ] Environnements ADO : approvals, branch control `main`, exclusive lock
- [ ] Secrets stockés dans Azure DevOps Library
- [ ] Lock files committés
- [ ] pre-commit installé localement
- [ ] Plan relu, résumé sans suppression non attendue
- [ ] Dépendances du layer déjà déployées
- [ ] Apply exécuté depuis le plan approuvé
