# 3b — Secret Injection Patterns

> PRIMARY LEARNING MATERIAL — work through each sub-directory manually before looking at the answer keys.

---

## Why You Need a Pattern

Your application probably does not have a Vault SDK. It expects secrets in a form it already understands: an environment variable, a file on disk, or a native Kubernetes Secret object that other tools (cert-manager, Helm, operators) already know how to work with.

The patterns in this sub-phase are the bridge between Vault (the source of truth) and the application (the consumer). Each pattern authenticates to Vault using the Kubernetes auth method from 3a — the difference is how the secret arrives in the pod and who is responsible for keeping it current.

---

## Pattern Comparison

| Pattern | How secret arrives in pod | Rotation without pod restart | Maintained by |
|---------|--------------------------|------------------------------|---------------|
| **Agent Sidecar** | File at `/vault/secrets/` on a shared volume | Yes — the sidecar agent re-renders the file when the lease renews | HashiCorp |
| **CSI Driver** | Volume mount (ephemeral, populated at mount time) | No — the pod must restart to re-fetch | Kubernetes SIG |
| **VSO (Vault Secrets Operator)** | Native Kubernetes `Secret` object, kept in sync by the operator | Yes — the operator polls Vault and updates the Secret | HashiCorp |

---

## Recommendation

**Use VSO unless you have a specific reason not to.**

- No sidecar overhead (no extra container per pod)
- Secrets land in a native `Secret` object — existing tooling (envFrom, volumeMount, etc.) works unchanged
- The operator reconciles continuously — secrets rotate without pod restarts
- Single operator manages secrets for the whole cluster

Reasons you might choose otherwise:
- **Sidecar**: you need secrets delivered as files and cannot change the application; or you need dynamic secrets with short-lived leases that must be renewed continuously
- **CSI**: your organization has standardized on the Secrets Store CSI Driver for multiple providers and you want consistency; or you prefer secrets to not be stored in etcd at all (CSI volumes are ephemeral)

---

## Prerequisites

All three patterns require 3a to be complete:
- Vault running and unsealed in the `vault` namespace
- Kubernetes auth method enabled and configured
- `secret/myapp/creds` seeded with `username=alice password=supersecret`
- `myapp-read-only` policy written
- `myapp` Kubernetes auth role bound to `myapp-sa` in `default` namespace
- `myapp-sa` ServiceAccount created in `default` namespace

---

## Sub-directory Index

| Directory | Pattern | When to use |
|-----------|---------|-------------|
| `sidecar/` | Vault Agent Sidecar | File-based secrets, continuous lease renewal, no SDK needed |
| `csi/` | CSI Secret Store Driver | Ephemeral volume-mounted secrets, multi-provider standardization |
| `vso/` | Vault Secrets Operator | Recommended default — native k8s Secrets, no sidecar overhead |

**Do sidecar and csi for understanding. Use vso in practice.**

---

## Learning Path

1. Work through `sidecar/README.md` to understand how the mutating webhook injection works.
2. Work through `csi/README.md` to understand the CSI volume approach and how it differs.
3. Work through `vso/README.md` to see the operator pattern and why it is the preferred choice.
4. After completing all three, revisit the comparison table above and make sure you can explain each row from memory.
