# ADR-001: Self-managed K3s on OCI Ampere A1 instead of OKE

- **Status:** Accepted
- **Date:** 2026-12-11
- **Deciders:** OR-System Platform/SRE

## Context

OR-CRUCIBLE needs a persistent, multi-node, ARM64 Kubernetes cluster at zero recurring cost, with full control over the control plane and node networking so chaos experiments (netem, partitions, node loss) can be injected without provider interference.

OCI Always Free offers 4 Ampere A1 OCPUs / 24 GB RAM / 200 GB block storage. OKE Basic clusters have a free control plane, but worker nodes still draw from the same A1 quota and the managed control plane is opaque.

## Decision

Run **K3s** on **3 self-managed A1 VMs** (1 server: 2 OCPU/12 GB, 2 agents: 1 OCPU/6 GB each), provisioned with **Terraform** and configured with **Ansible**. Mirror the topology locally with **Kind** (1 control plane + 2 workers).

## Rationale

| Criterion | K3s on A1 VMs | OKE (Basic) |
|---|---|---|
| Cost | Always Free | Free control plane; nodes on same quota |
| Control-plane access (chaos on API server/etcd, audit config, admission flags) | Full | None |
| Node-level fault injection (kernel netem, kill kubelet, partition) | Full | Restricted on managed node pools |
| Portability to edge/DDIL hardware | K3s is the edge target itself | OCI-specific |
| Footprint | ~512 MB server overhead | N/A, but managed add-ons consume node resources |
| Ops burden | Upgrades, etcd/SQLite backups, certs owned by us | Managed |

## Consequences

- **+** Same distribution (K3s) in cloud and at the tactical edge → test results transfer.
- **+** Control plane is itself a chaos target (server loss, API latency).
- **−** We own upgrades, backups and certificate rotation (automate in Phase 1).
- **−** Single server = no HA control plane. Acceptable for a test bench; revisit with embedded etcd (3 servers) if needed.
- **−** A1 capacity is frequently exhausted in popular regions; provisioning may need retries.

## Revisit when

OCI quota grows beyond Always Free, or a managed HA control plane becomes a requirement.
