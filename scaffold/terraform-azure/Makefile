# Raccourcis locaux. Aucune cible n'accède au backend ni à Azure.
# Usage : make help
SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c

PLATFORMS := -platform=linux_amd64 -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64
# Root modules = dossiers contenant un backend.tf ; modules = dossiers de modules/ contenant des .tf.
ROOTS   := $(shell find platform -name backend.tf -not -path '*/.terraform/*' -printf '%h\n' 2>/dev/null | sort -u)
MODULES := $(shell find modules -name '*.tf' -not -path '*/.terraform/*' -printf '%h\n' 2>/dev/null | sort -u)
TESTED  := $(shell find platform modules -name '*.tftest.hcl' -not -path '*/.terraform/*' -printf '%h\n' 2>/dev/null | sed -E 's|/tests$$||' | sort -u)

.PHONY: help setup hooks fmt validate test lint scan lock check

help: ## Liste les cibles
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'

setup: ## Installe pre-commit et les hooks (pre-commit, commit-msg, pre-push)
	python3 -m pip install --user --upgrade pre-commit
	pre-commit install --install-hooks

hooks: ## Lance tous les hooks pre-commit sur tout le dépôt
	pre-commit run --all-files

fmt: ## Formate le code Terraform
	terraform fmt -recursive

validate: ## init (sans backend) + validate de chaque root module et module
	@for d in $(ROOTS) $(MODULES); do echo "== $$d"; terraform -chdir=$$d init -backend=false -input=false >/dev/null && terraform -chdir=$$d validate; done

test: ## terraform test partout où il y a des .tftest.hcl (providers mockés)
	@for d in $(TESTED); do echo "== $$d"; terraform -chdir=$$d init -backend=false -input=false >/dev/null && terraform -chdir=$$d test; done

lint: ## TFLint récursif
	tflint --init --config="$(CURDIR)/.tflint.hcl"
	tflint --recursive --config="$(CURDIR)/.tflint.hcl" --format=compact

scan: ## Checkov (code) + gitleaks
	checkov --directory . --config-file .checkov.yaml
	gitleaks dir . --redact --no-banner

lock: ## (Re)génère les lock files multi-plateformes des root modules (après changement de version de provider)
	@for d in $(ROOTS); do echo "== $$d"; terraform -chdir=$$d init -backend=false -input=false -upgrade >/dev/null && terraform -chdir=$$d providers lock $(PLATFORMS); done

check: fmt validate test lint scan ## Équivalent local de la CI
