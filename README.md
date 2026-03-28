# HashiCorp Vault — Learning Path

Goal: reach intermediate expertise with Vault — understand how it works locally, how to deploy it on Kubernetes, and how to deliver secrets to applications via ESO and VSO.

Each phase is its own subdirectory. Complete them in order. The rule throughout: **understand a concept via CLI first, then codify it.**

---

## Phase 1 — Core Data Model (`phase1-local-vault/`)

Local dev mode. No Kubernetes, no cloud. Learn how Vault stores data, controls access, and manages token lifetimes.

1. **KV engine basics** — start the dev server, mount a KV v2 engine, write and read secrets via CLI
2. **Policies and tokens** — write a policy in HCL, create a scoped token with that policy attached, verify the token cannot exceed its policy
3. **TTLs and lease management** — create short-lived tokens, renew them (with and without an increment), revoke them, observe parent-child token revocation
4. **KV v2 versioning** — write multiple versions of a secret, read old versions, use check-and-set to prevent races, patch individual fields, soft-delete vs permanent destroy

---

## Phase 2 — Machine Auth + IaC (`phase2-machine-auth/`)

AppRole and Terraform. Understand how machines (not humans) authenticate to Vault, then stop using the CLI for config permanently.

5. **AppRole auth** — enable the AppRole engine, create a role, exchange a role-id + secret-id for a scoped token, verify policy enforcement
6. **Terraform Vault provider** — rewrite everything from Phase 1 (policy, KV mount, AppRole role) as Terraform resources; understand why IaC matters for Vault config drift

**Rule:** once you understand a concept with the CLI, codify it in Terraform before moving on.

---

## Phase 3 — Kubernetes Bridge (`phase3-k8s/`)

Local kind or minikube. Deploy Vault on Kubernetes, then connect applications to it using three different secret delivery patterns.

7. **Vault on Kubernetes** — deploy Vault via Helm with Raft storage, init and unseal the cluster, enable the Kubernetes auth method so pods can authenticate using their service account tokens
8. **Vault Agent Sidecar** — inject secrets into a pod's filesystem via an annotated sidecar; understand the mutating webhook pattern
9. **CSI Secret Store Driver** — mount secrets as ephemeral volumes via the CSI driver; compare with the sidecar approach
10. **Vault Secrets Operator (VSO)** — use HashiCorp's native Kubernetes operator to sync Vault secrets into native Kubernetes `Secret` objects with automatic rotation
11. **External Secrets Operator (ESO)** — use the CNCF provider-agnostic operator to sync secrets; understand when to choose ESO over VSO
12. **Terraform for steps 7–11** — codify the Kubernetes auth config, VSO setup, and ESO setup

**Pattern comparison (covered in Phase 3):**

| Pattern | Secret lands as | Auto-rotation | Who maintains it |
|---------|----------------|---------------|-----------------|
| Agent Sidecar | File in pod filesystem | Yes (agent re-renders) | HashiCorp |
| CSI Driver | Volume mount | No (requires pod restart) | Kubernetes SIG |
| VSO | Native k8s Secret | Yes (operator reconciles) | HashiCorp |
| ESO | Native k8s Secret | Yes (operator reconciles) | CNCF community |

---

## Phase 4 — AWS Native (`phase4-aws/`)

Move everything to AWS. Replace local auth with cloud-native identity. Everything is Terraform from step one.

13. **EKS cluster** — provision an EKS cluster with OIDC provider enabled (required for IRSA)
14. **Vault on EKS** — deploy Vault via Helm with Raft HA storage; use AWS KMS for auto-unseal so pods unseal automatically after restarts
15. **IRSA authentication** — a pod assumes an IAM role via OIDC and exchanges it for a Vault token using the JWT auth method; replaces the Kubernetes auth method from Phase 3
16. **ESO on EKS with IRSA** — configure ESO to authenticate to Vault using IRSA instead of a service account token
17. **Full Terraform** — eks, kms, vault helm, irsa roles, eso, and vault config all in one Terraform workspace

---

## Stack

- IaC: Terraform
- Secret delivery: VSO (k8s-native) or ESO (provider-agnostic)
- Cloud: AWS (EKS, KMS, IRSA)
