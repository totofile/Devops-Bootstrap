#!/usr/bin/env bash
# Crée un nouveau dépôt IaC Terraform / Azure DevOps à partir du scaffold et des templates de pipeline.
#
# Usage :
#   scripts/new-project.sh <dossier-cible> [options]
#
# Options :
#   --name <nom>            Nom du projet (défaut : nom du dossier cible)
#   --workload <nom>        Renomme le workload d'exemple (défaut : example)
#   --agent-pool <pool>     Agent pool ADO (défaut : Azure Pipelines)
#   --sc-nonprod <sc>       Service connection non-prod (défaut : sc-terraform-nonprod)
#   --sc-prod <sc>          Service connection prod (défaut : sc-terraform-prod)
#   --vg-prefix <prefix>    Préfixe des variable groups <prefix>-globals / <prefix>-<workload> (défaut : terraform)
#   --git                   git init -b main + premier commit sur main (avant installation des hooks)
#   -h, --help              Aide
#
# GNU/Linux ou WSL (sed -i GNU). Le dossier cible doit être absent ou vide.
set -euo pipefail

usage() { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scaffold="$here/scaffold/terraform-azure"
templates="$here/pipelines/terraform"

target="" name="" workload="example" pool="Azure Pipelines"
sc_nonprod="sc-terraform-nonprod" sc_prod="sc-terraform-prod" vg_prefix="terraform" do_git=0

while (( $# )); do
  case "$1" in
    --name) name="$2"; shift 2 ;;
    --workload) workload="$2"; shift 2 ;;
    --agent-pool) pool="$2"; shift 2 ;;
    --sc-nonprod) sc_nonprod="$2"; shift 2 ;;
    --sc-prod) sc_prod="$2"; shift 2 ;;
    --vg-prefix) vg_prefix="$2"; shift 2 ;;
    --git) do_git=1; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "Option inconnue : $1" >&2; usage >&2; exit 2 ;;
    *) [[ -z "$target" ]] || { echo "Un seul dossier cible." >&2; exit 2; }; target="$1"; shift ;;
  esac
done

[[ -n "$target" ]] || { usage >&2; exit 2; }
if [[ -e "$target" ]] && [[ -n "$(ls -A "$target")" ]]; then
  echo "Le dossier cible existe et n'est pas vide : $target" >&2
  exit 1
fi
[[ "$workload" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ && ${#workload} -le 16 ]] \
  || { echo "--workload : minuscules, chiffres et tirets, 16 caractères max." >&2; exit 2; }
[[ "$vg_prefix" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "--vg-prefix invalide." >&2; exit 2; }

mkdir -p "$target"
target="$(cd "$target" && pwd)"
name="${name:-$(basename "$target")}"

# 1. Scaffold (sans état local Terraform).
tar -C "$scaffold" --exclude='.terraform' -cf - . | tar -C "$target" -xf -

# 2. Templates de pipeline vendorisés, avec la version d'origine pour la traçabilité.
mkdir -p "$target/pipelines/templates/terraform"
cp "$templates"/*.yml "$target/pipelines/templates/terraform/"
version="$(git -C "$here" describe --tags --always --dirty 2>/dev/null || echo unknown)"
cat > "$target/pipelines/templates/terraform/BOOTSTRAP_VERSION" <<EOF
Copié depuis Devops-Bootstrap ${version} le $(date -u +%Y-%m-%d).
Mettre à jour : recopier pipelines/terraform/*.yml d'une version taguée, relire le CHANGELOG.
EOF

# Documentation de référence, pour l'équipe du projet.
mkdir -p "$target/docs"
cp "$here"/docs/*.md "$target/docs/"

# 3. Renommage du workload d'exemple.
if [[ "$workload" != "example" ]]; then
  mv "$target/platform/example" "$target/platform/$workload"
  for f in "$target/platform/$workload/pipelines/"example-*.yml; do
    mv "$f" "${f/example-/$workload-}"
  done
  grep -rlZ --exclude='.terraform.lock.hcl' -w example "$target/platform/$workload" "$target/README.md" \
    | xargs -0 sed -i "s/\bexample\b/$workload/g"
fi

# 4. Placeholders.
escape() { printf '%s' "$1" | sed 's/[&|\\]/\\&/g'; }
grep -rlZ -e '__PROJECT__' -e '__AGENT_POOL__' -e '__SC_NONPROD__' -e '__SC_PROD__' -e '__VG_PREFIX__' "$target" \
  | xargs -0 sed -i \
      -e "s|__PROJECT__|$(escape "$name")|g" \
      -e "s|__AGENT_POOL__|$(escape "$pool")|g" \
      -e "s|__SC_NONPROD__|$(escape "$sc_nonprod")|g" \
      -e "s|__SC_PROD__|$(escape "$sc_prod")|g" \
      -e "s|__VG_PREFIX__|$(escape "$vg_prefix")|g"

# 5. Git (optionnel) : premier commit avant l'installation des hooks (no-commit-to-branch bloque main ensuite).
if (( do_git )); then
  git -C "$target" init -q -b main
  git -C "$target" add -A
  if git -C "$target" config user.name >/dev/null && git -C "$target" config user.email >/dev/null; then
    git -C "$target" commit -q -m "chore: bootstrap from Devops-Bootstrap ${version}"
  else
    echo "Identité Git absente (user.name / user.email) : fichiers indexés, commit initial à faire." >&2
  fi
fi

cat <<EOF
Projet créé : $target

Étapes suivantes :
  cd "$target"
  make setup                     # pre-commit + hooks
  make check                     # équivalent local de la CI
  git switch -c feature/<description>

Azure DevOps (docs/azure-devops-setup.md) :
  - variable groups ${vg_prefix}-globals et ${vg_prefix}-${workload}
  - service connections OIDC ${sc_nonprod} / ${sc_prod}
  - environnements dev / prod (approvals, branch control main, exclusive lock)
  - pipelines/ci.yml en build validation de main
EOF
