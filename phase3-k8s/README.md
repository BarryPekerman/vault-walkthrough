# Phase 3 — Vault on Kubernetes

## What This Phase Covers

Phase 3 builds on the local Vault setup from Phase 2 and moves into Kubernetes. It is organized into three sub-phases:

| Sub-phase | Focus |
|-----------|-------|
| **3a — Vault on k8s** | Deploy Vault itself into a minikube cluster using Helm with Raft storage. Initialize, unseal, and configure Kubernetes auth. |
| **3b — Secret injection patterns** | Three patterns for getting secrets into pods: Vault Agent Sidecar, CSI Secret Store Driver, and Vault Secrets Operator (VSO). |
| **3c — External Secrets Operator** | Provider-agnostic alternative to VSO. Useful when you need one operator to span multiple secret backends (Vault today, AWS Secrets Manager tomorrow). |

---

## Prerequisites

Before starting Phase 3, make sure you have the following installed and working:

- **minikube** or **kind** — a local Kubernetes cluster
- **helm 3** — `helm version` should show v3.x
- **kubectl** — configured to talk to your local cluster
- **vault CLI** — `vault version` should work
- **Phase 2 complete** — you should be familiar with Vault's KV v2 engine, policies, and basic auth methods

---

## How the Sub-phases Relate

```
3a-vault-on-k8s  (must be done first)
       |
       +---> 3b-secret-injection  (any order)
       |
       +---> 3c-eso               (any order, independent of 3b)
```

**3a must be completed before 3b or 3c.** It deploys Vault into the cluster and configures the Kubernetes auth method that every subsequent sub-phase depends on.

**3b and 3c are independent of each other.** You can do them in any order, or skip one entirely. If you want a practical recommendation: do 3b for understanding, use 3c (or VSO from 3b) in real projects.

---

## Sub-phase Index

| Directory | What it teaches | Key resources used |
|-----------|-----------------|--------------------|
| `3a-vault-on-k8s/` | Deploy Vault with Raft storage via Helm. Initialize and unseal. Configure the Kubernetes auth method so pods can authenticate using their ServiceAccount tokens. | `vault-values.yaml`, `k8s-auth-setup.sh` |
| `3b-secret-injection/sidecar/` | Vault Agent Sidecar — injected by a mutating webhook; secrets written to `/vault/secrets/` as files. | `deployment.yaml`, `policy.hcl` |
| `3b-secret-injection/csi/` | CSI Secret Store Driver — secrets mounted as ephemeral volumes at pod start time via a `SecretProviderClass`. | `secret-provider-class.yaml`, `deployment.yaml` |
| `3b-secret-injection/vso/` | Vault Secrets Operator — an operator that syncs Vault paths into native Kubernetes Secret objects on a poll interval. | `vault-auth.yaml`, `vault-static-secret.yaml`, `policy.hcl` |
| `3c-eso/` | External Secrets Operator — same outcome as VSO but provider-agnostic; useful for multi-cloud or when standardizing across teams. | `secret-store.yaml`, `cluster-secret-store.yaml`, `external-secret.yaml`, `rbac.yaml` |

---

## Reference

- HashiCorp Vault Kubernetes introduction: https://developer.hashicorp.com/vault/tutorials/kubernetes-introduction
