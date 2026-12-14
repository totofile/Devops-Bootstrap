# Checklist Azure DevOps

À faire une fois par projet. `<prefix>` est la valeur choisie pour `__VG_PREFIX__`.

## Organisation

- [ ] Extension **Terraform** de Microsoft DevLabs installée (`TerraformInstaller@1`, `TerraformTask@5`)
- [ ] Agent pool Linux x64 avec accès à ARM, au backend, à `github.com`, `registry.terraform.io` et `pypi.org`

## Service connections

- [ ] Une par niveau d'environnement, en Workload Identity Federation (OIDC), sans secret
- [ ] `Contributor` sur le périmètre déployé
- [ ] `Storage Blob Data Contributor` et `Reader` sur le Storage Account du backend
- [ ] Service connection prod autorisée pour les pipelines prod uniquement

## Backend

- [ ] Storage Account dédié : accès privé, clés partagées désactivées, versioning et soft delete
- [ ] Un container par workload

## Variable groups

- [ ] `<prefix>-globals` : `BackendSubscriptionId`, `BackendRGName`, `BackendStorageAccountName`
- [ ] `<prefix>-<workload>` : `BackendContainerName`, et les secrets du workload

## Environnements (`dev`, `prod`)

- [ ] Approvals
- [ ] Branch control limité à `refs/heads/main`
- [ ] Exclusive lock

## Pipelines et branche main

- [ ] `pipelines/ci.yml` et les pipelines de workload enregistrés
- [ ] Branch policies : PR obligatoire, 1 reviewer minimum
- [ ] Build validation `ci.yml` obligatoire
- [ ] Build validation des pipelines de workload, filtrée sur `/platform/<workload>/*`, pour voir les plans en PR
- [ ] Premier run : **Permit** sur les ressources demandées
