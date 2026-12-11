# OR-CRUCIBLE — developer entrypoint.
SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

CLUSTER_NAME ?= or-crucible
IMAGE        ?= agent-worker:dev
PLATFORMS    ?= linux/amd64,linux/arm64
TF_DIR       := infra/oci/terraform
SVC_DIR      := services/agent-worker
OPERATOR_DIR := operator

export CLUSTER_NAME IMAGE

.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*##"; printf "Usage: make \033[36m<target>\033[0m\n\n"} \
	/^[a-zA-Z0-9_-]+:.*##/ { printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

## ---------- Local cluster ----------
.PHONY: up-local
up-local: ## Create Kind cluster, build+load agent-worker, apply local manifests
	./infra/local/up.sh

.PHONY: down-local
down-local: ## Delete the local Kind cluster
	./infra/local/down.sh

## ---------- Lint ----------
.PHONY: lint
lint: lint-tf lint-yaml lint-py lint-go ## Run all linters

.PHONY: lint-tf
lint-tf: ## terraform fmt -check
	terraform fmt -check -recursive infra/oci/terraform

.PHONY: lint-yaml
lint-yaml: ## yamllint all YAML
	@command -v yamllint >/dev/null || { echo "yamllint missing: pipx install yamllint (or: uv tool install yamllint)"; exit 1; }
	yamllint -s .

.PHONY: lint-py
lint-py: ## ruff check the agent-worker
	@command -v ruff >/dev/null || { echo "ruff missing: pipx install ruff (or: uv tool install ruff)"; exit 1; }
	ruff check $(SVC_DIR)

.PHONY: lint-go
lint-go: ## go vet the operator (skipped if Go is not installed)
	@if command -v go >/dev/null; then cd $(OPERATOR_DIR) && go vet ./...; else echo "go not installed — skipping lint-go"; fi

## ---------- Terraform ----------
.PHONY: tf-validate
tf-validate: ## terraform init (no backend) + validate
	terraform -chdir=$(TF_DIR) init -backend=false -input=false
	terraform -chdir=$(TF_DIR) validate

## ---------- Build ----------
.PHONY: build
build: ## Build agent-worker image for the host arch
	docker build -t $(IMAGE) $(SVC_DIR)

.PHONY: buildx
buildx: ## Multi-arch build (amd64+arm64), no push
	docker buildx build --platform $(PLATFORMS) -t $(IMAGE) $(SVC_DIR)

.PHONY: operator-build
operator-build: ## Build the operator binary
	cd $(OPERATOR_DIR) && go build -o bin/manager ./cmd

## ---------- Chaos ----------
.PHONY: chaos-ddil
chaos-ddil: ## Apply DDIL chaos experiments (requires Chaos Mesh installed)
	kubectl apply -k chaos/chaos-mesh/experiments

.PHONY: chaos-stop
chaos-stop: ## Remove DDIL chaos experiments
	kubectl delete -k chaos/chaos-mesh/experiments --ignore-not-found
