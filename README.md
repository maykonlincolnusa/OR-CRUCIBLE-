# OR-CRUCIBLE

> Zero-trust Kubernetes test bench for measuring the reliability of autonomous agents and mission-critical workloads under **DDIL** (Denied, Disrupted, Intermittent, Limited) network conditions. Part of the **OR-System** ecosystem.

[![ci](https://github.com/maykonlincolnusa/OR-CRUCIBLE-/actions/workflows/ci.yml/badge.svg)](https://github.com/maykonlincolnusa/OR-CRUCIBLE-/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

## Overview

OR-CRUCIBLE turns reliability into a declarative, repeatable experiment:

1. A **`ReliabilityTrial`** custom resource declares a target workload, a DDIL profile and SLOs.
2. A **Go operator** reconciles the trial into **Chaos Mesh** faults (latency, loss, bandwidth caps, partitions, pod/node loss).
3. **Prometheus / OpenTelemetry** capture behavior; the operator evaluates SLOs and writes a verdict to `.status`.

Everything runs on a **zero-trust baseline**: default-deny `NetworkPolicy`, Pod Security `restricted`, Kyverno admission policies, non-root read-only containers and GitOps-only changes via ArgoCD.

Two substrates, one topology (1 server + 2 agents):

| Substrate | Purpose | Stack |
|---|---|---|
| `infra/oci` | Persistent ARM64 bench at zero cost | OCI Always Free Ampere A1 × 3, Terraform, Ansible, K3s |
| `infra/local` | One-command reproduction | Kind (1 control-plane + 2 workers) |

## Architecture

```text
                        ┌──────────────────────────── GitHub ─────────────────────────────┐
                        │  OR-CRUCIBLE repo ──► CI (tf fmt/validate, yamllint, buildx)      │
                        └───────────────┬─────────────────────────────────────────────────┘
                                        │ GitOps (pull)
┌───────────────────────────────────────▼─────────────────────────────────────────────────┐
│ K3s cluster (OCI A1 ARM64)  |  Kind (local, amd64/arm64)                                 │
│                                                                                          │
│  ┌──────────── argocd ────────────┐   ┌──────────── kyverno ───────────┐                 │
│  │ root app ─► apps, policies     │   │ non-root, ro-rootfs, no :latest│◄── admission    │
│  └────────────────────────────────┘   └────────────────────────────────┘                 │
│                                                                                          │
│  ┌──────── crucible-system ───────┐        ┌───── crucible-workloads (default-deny) ────┐│
│  │ OR-CRUCIBLE operator           │ watch  │                                            ││
│  │  ReliabilityTrial CRD ─────────┼───────►│  agent-worker (FastAPI, non-root, RO FS)   ││
│  │  reconcile ─► Chaos Mesh CRs   │        │      ▲             │ /metrics              ││
│  │  evaluate SLO ◄── PromQL       │        │      │ netem/kill  │                       ││
│  └───────────┬────────────────────┘        └──────┼─────────────┼───────────────────────┘│
│              │                                    │             │                        │
│  ┌───────────▼── chaos-mesh ──────┐   ┌───────────┴─────────────▼── observability ─────┐ │
│  │ NetworkChaos / PodChaos /      │──►│ Prometheus ◄── OTel Collector ◄── OTLP         │ │
│  │ Schedule (DDIL profiles)       │   │ Grafana dashboards, SLO rules, Alertmanager    │ │
│  └────────────────────────────────┘   └────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────────────────────────────┘
```

## Repository layout

```text
.
├── .github/workflows/ci.yml     # tf fmt/validate, yamllint, ruff/pytest, go vet, buildx amd64+arm64
├── infra/
│   ├── oci/terraform/           # VCN, security list (admin /32 only), 3× A1.Flex instances
│   ├── oci/ansible/             # K3s server + agents, kernel hardening
│   └── local/                   # kind-config.yaml, up.sh, down.sh
├── operator/                    # Go control plane (Kubebuilder go/v4 layout), ReliabilityTrial CRD
├── services/agent-worker/       # Target workload: FastAPI, Prometheus metrics, multi-arch Dockerfile
├── deploy/
│   ├── argocd/                  # App-of-apps root, AppProject, Applications
│   ├── kyverno/policies/        # ClusterPolicies (Audit → Enforce in Phase 1)
│   ├── network-policies/        # default-deny-all, DNS egress, explicit allows
│   ├── namespaces/              # PSA restricted namespaces
│   ├── apps/                    # Kustomize bases
│   └── environments/{local,oci} # Kustomize overlays
├── chaos/chaos-mesh/            # Helm values + DDIL experiments
├── observability/               # Prometheus values/rules, OTel Collector, Grafana dashboards
└── docs/adr/                    # Architecture Decision Records
```

## Quick start (local)

Requirements: `docker`, `kind` (≥ v0.24), `kubectl`, `make`. Optional: `terraform`, `go`, `yamllint`, `ruff`.

```bash
make help          # list targets
make up-local      # Kind cluster + build/load agent-worker + namespaces, app, NetworkPolicies
kubectl -n crucible-workloads port-forward svc/agent-worker 8080:80 &
curl -s localhost:8080/healthz
curl -s -XPOST localhost:8080/v1/tasks -H 'content-type: application/json' -d '{"payload":"ping","work_ms":100}'
make lint          # terraform fmt, yamllint, ruff, go vet
make tf-validate   # terraform init -backend=false && validate
make buildx        # multi-arch image build (linux/amd64, linux/arm64)
make down-local    # destroy the Kind cluster
```

Optional add-ons on the local cluster:

```bash
helm upgrade --install chaos-mesh chaos-mesh/chaos-mesh -n chaos-mesh --create-namespace \
  -f chaos/chaos-mesh/values.yaml --set chaosDaemon.socketPath=/run/containerd/containerd.sock
make chaos-ddil    # apply DDIL experiments to agent-worker
make chaos-stop
```

## OCI deployment

```bash
cp infra/oci/terraform/terraform.tfvars.example infra/oci/terraform/terraform.tfvars   # fill in
terraform -chdir=infra/oci/terraform init
terraform -chdir=infra/oci/terraform apply
terraform -chdir=infra/oci/terraform output -raw ansible_inventory > infra/oci/ansible/inventory/hosts.ini
cd infra/oci/ansible && ansible-galaxy collection install -r requirements.yml && ansible-playbook playbooks/k3s.yml
```

The kubeconfig is fetched to `infra/oci/ansible/kubeconfig` (git-ignored). See [ADR-001](docs/adr/ADR-001-oci-k3s-vs-oke.md) for why K3s on VMs instead of OKE.

## Roadmap

**Phase 0 — Scaffold**
- [x] Repo layout, CI, Makefile, MIT license
- [x] Kind one-command bring-up with default-deny networking
- [x] Terraform + Ansible skeleton for OCI A1 × 3
- [x] agent-worker target workload (multi-arch, non-root, read-only)

**Phase 1 — Zero-trust platform**
- [ ] Remote Terraform state (OCI Object Storage) + automated K3s upgrades/backups
- [ ] ArgoCD bootstrap; Kyverno + Chaos Mesh + kube-prometheus-stack via GitOps
- [ ] Kyverno policies Audit → Enforce; image signing (cosign) + verifyImages
- [ ] Publish images to GHCR from CI with SBOM + provenance

**Phase 2 — Control plane**
- [ ] `kubebuilder create api` for `ReliabilityTrial` (v1alpha1)
- [ ] Reconcile trials into Chaos Mesh resources per DDIL profile
- [ ] envtest suite + operator image + RBAC least privilege

**Phase 3 — Chaos & telemetry**
- [ ] DDIL profile library (denied / disrupted / intermittent / limited)
- [ ] OTel instrumentation in agent-worker; traces across degraded links
- [ ] SLO evaluation from PromQL; verdict + evidence in `.status`

**Phase 4 — Autonomous agents under DDIL**
- [ ] LLM-agent workload (queueing, retries, offline-first state)
- [ ] Reproducible trial reports (Markdown/JSON) published as CI artifacts
- [ ] Comparative results: local Kind vs OCI ARM64 bench

## License

[MIT](LICENSE)
