# operator

OR-CRUCIBLE control plane. Reconciles `ReliabilityTrial` resources into Chaos Mesh experiments, evaluates SLOs from Prometheus and records verdicts in `.status`.

## Current state (Phase 0)

- `cmd/main.go` — stdlib-only manager bootstrap with `/healthz` and `/readyz` on `:8081`.
- `config/crd/bases/` — hand-authored `ReliabilityTrial` CRD (v1alpha1) so the API contract can be reviewed and applied before code generation.
- `PROJECT` — Kubebuilder go/v4 descriptor.

## Phase 2 bootstrap

```bash
cd operator
kubebuilder create api --group crucible --version v1alpha1 --kind ReliabilityTrial --resource --controller
make manifests generate   # regenerates config/crd/bases from Go types
```

Local run:

```bash
kubectl apply -f config/crd/bases/
go run ./cmd
```
