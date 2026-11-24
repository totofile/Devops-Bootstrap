#!/usr/bin/env bash
# Vérifie que les versions des outils sont identiques en local (pre-commit) et en pipeline (versions.yml).
# Usage : scripts/check-tool-versions.sh [versions.yml] [.pre-commit-config.yaml]
# Lancé par le hook pre-commit « tool-versions » et par tf-ci.yml.
set -euo pipefail

root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
versions_file="${1:-}"
precommit_file="${2:-$root/.pre-commit-config.yaml}"

if [[ -z "$versions_file" ]]; then
  for candidate in "$root/pipelines/templates/terraform/versions.yml" "$root/pipelines/terraform/versions.yml"; do
    [[ -f "$candidate" ]] && { versions_file="$candidate"; break; }
  done
fi
[[ -f "${versions_file:-}" ]] || { echo "versions.yml introuvable" >&2; exit 2; }
[[ -f "$precommit_file" ]] || { echo "$precommit_file introuvable" >&2; exit 2; }

# Valeur de la variable <name> dans versions.yml (format « - name: X » puis « value: Y »).
pipeline_version() {
  awk -v n="$1" '$0 ~ "name: *"n"$" { getline; sub(/.*value: */, ""); gsub(/["'\'' ]/, ""); print; exit }' "$versions_file"
}

# --tool-version du premier hook <id> dans .pre-commit-config.yaml.
hook_tool_version() {
  awk -v id="$1" '
    $0 ~ "id: *"id"$" { inhook = 1; next }
    inhook && /- id:/ { exit }
    inhook && /--tool-version=/ { sub(/.*--tool-version=/, ""); gsub(/[^0-9.]/, ""); print; exit }
  ' "$precommit_file"
}

# rev du dépôt <url> dans .pre-commit-config.yaml (sans le « v »).
repo_rev() {
  awk -v url="$1" '$0 ~ "repo: *"url { getline; sub(/.*rev: *v?/, ""); gsub(/["'\'' ]/, ""); print; exit }' "$precommit_file"
}

errors=0
check() {
  local label="$1" expected="$2" actual="$3"
  if [[ -z "$actual" ]]; then
    echo "SKIP  $label : non épinglé dans $(basename "$precommit_file")"
  elif [[ "$expected" == "$actual" ]]; then
    echo "OK    $label $actual"
  else
    echo "FAIL  $label : versions.yml=$expected, pre-commit=$actual" >&2
    errors=$((errors + 1))
  fi
}

tf="$(pipeline_version TerraformVersion)"
check "terraform (terraform_fmt)" "$tf" "$(hook_tool_version terraform_fmt)"
check "terraform (terraform_validate)" "$tf" "$(hook_tool_version terraform_validate)"
check "terraform (terraform_providers_lock)" "$tf" "$(hook_tool_version terraform_providers_lock)"
check "tflint" "$(pipeline_version TflintVersion)" "$(hook_tool_version terraform_tflint)"
check "gitleaks" "$(pipeline_version GitleaksVersion)" "$(repo_rev 'https://github.com/gitleaks/gitleaks')"

# Checkov est l'installation locale utilisée par le hook : information seulement.
if command -v checkov >/dev/null 2>&1; then
  local_checkov="$(checkov --version 2>/dev/null | tr -d '[:space:]')"
  expected_checkov="$(pipeline_version CheckovVersion)"
  [[ "$local_checkov" == "$expected_checkov" ]] \
    || echo "WARN  checkov local $local_checkov, pipeline $expected_checkov (pip install checkov==$expected_checkov)"
fi

(( errors == 0 )) || { echo "Aligner $(basename "$versions_file") et $(basename "$precommit_file")." >&2; exit 1; }
