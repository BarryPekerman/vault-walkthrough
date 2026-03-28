# HashiCorp Vault — Learning Path

Goal: reach advanced expertise with Vault — from local fundamentals through production-grade deployments with hardening, dynamic secrets, and disaster recovery.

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

## Phase 5 — Vault on a Standalone VM (`phase5-standalone/`)

> Not yet written. Revisit after Phase 4.

Vault running outside Kubernetes as a systemd service on a dedicated VM, with k8s workloads authenticating to it externally. Covers the production topology that HashiCorp recommends for high-security environments.

18. **Vault as a systemd service** — install, configure, and run Vault on a VM with real TLS and file-based or Raft storage
19. **Network boundary** — firewall rules, security groups, and what it means for Vault to have its own network perimeter
20. **External auth from k8s** — point the Kubernetes auth method at a Vault that lives outside the cluster; compare with the in-cluster setup from Phase 3
21. **Terraform for the VM topology** — codify the VM, TLS certs, and Vault config

---

## Phase 6 — Hardening (`phase6-hardening/`)

> Not yet written. Complete Phase 5 first.

Production-grade security controls that are absent from Phases 1–5.

22. **TLS everywhere** — cert-manager or Vault PKI issuing certs; no plain HTTP anywhere
23. **Network policies** — restrict which pods and services can reach Vault at the network level
24. **Audit logging** — enable and ship audit logs to a persistent backend (file, syslog, CloudWatch)
25. **Resource limits and pod disruption budgets** — prevent Vault from being evicted or starved
26. **Policy-as-code** — OPA or Vault Sentinel for fine-grained, reviewable policy enforcement

---

## Phase 7 — PKI Secrets Engine (`phase7-pki/`)

> Not yet written. Complete Phase 6 first.

Vault as an internal certificate authority. One of Vault's most powerful use cases and largely absent from earlier phases.

27. **Vault as a CA** — configure a root and intermediate CA, issue TLS certs for internal services
28. **Short-lived certs** — replace long-lived certs with certs that expire in hours; understand why this is more secure than rotation
29. **cert-manager + Vault PKI** — automatic cert issuance and renewal for k8s workloads via the Vault issuer

---

## Phase 8 — Dynamic Secrets (`phase8-dynamic-secrets/`)

> Not yet written. Complete Phase 7 first.

The shift from storing static secrets to generating them on demand. Changes how you think about secrets management fundamentally.

30. **Database secrets engine** — Vault generates short-lived Postgres/MySQL credentials per request; no static passwords anywhere in the system
31. **AWS secrets engine** — Vault generates temporary IAM credentials instead of long-lived access keys
32. **TTL-scoped access** — credentials expire automatically; compromised credentials are useless after their TTL

---

## Phase 9 — Multi-cluster and Multi-tenancy (`phase9-multi-cluster/`)

> Not yet written. Complete Phase 8 first.

Scaling Vault across teams, clusters, and regions.

33. **Vault namespaces** — isolate teams and environments within a single Vault cluster (enterprise feature)
34. **Federated auth** — multiple k8s clusters authenticating to one Vault; managing auth roles at scale
35. **Performance replication** — read replicas for latency-sensitive workloads across regions (enterprise)
36. **DR replication** — warm standby for disaster recovery (enterprise)

---

## Phase 10 — Break-glass and Disaster Recovery (`phase10-dr/`)

> Not yet written. Complete Phase 9 first.

Operational procedures for when things go wrong.

37. **Root token generation** — how to generate a root token when you don't have one, using unseal/recovery key holders
38. **Rekeying** — replace unseal keys or recovery keys without re-initializing Vault
39. **KMS key unavailability** — what happens when the auto-unseal KMS key is unreachable; recovery procedures
40. **DR runbooks** — step-by-step procedures for common failure scenarios

---

## Stack

- IaC: Terraform
- Secret delivery: VSO (k8s-native) or ESO (provider-agnostic)
- Cloud: AWS (EKS, KMS, IRSA)
