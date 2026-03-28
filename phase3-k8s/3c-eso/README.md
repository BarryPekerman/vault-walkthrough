# 3c — External Secrets Operator (ESO)

> PRIMARY LEARNING MATERIAL — work through each step manually before looking at the answer key.

---

## What ESO Is and When to Use It

The **External Secrets Operator** is a CNCF project (graduated) that syncs secrets from any external provider into Kubernetes `Secret` objects. It supports:

- HashiCorp Vault
- AWS Secrets Manager and Parameter Store
- Azure Key Vault
- GCP Secret Manager
- 1Password, Doppler, Bitwarden, and many others

The end result looks identical to what VSO produces — a native Kubernetes `Secret`. The difference is in how you get there.

**Use VSO if:**
- You are 100% committed to Vault as your single secret backend
- You want an operator maintained by HashiCorp with tight Vault integration

**Use ESO if:**
- You want one operator that works across multiple cloud providers
- You are moving from AWS to Vault (or vice versa) and need a transition period
- Your organization standardizes on ESO cluster-wide so teams don't have to learn different operators per provider
- Phase 4 of this project (AWS) is in your plans — ESO will be the recommended approach there

### ESO Resource Types

| Resource | Scope | Purpose |
|----------|-------|---------|
| `SecretStore` | Namespace | Connection config for one provider, usable only within the same namespace |
| `ClusterSecretStore` | Cluster | Same as SecretStore but available to all namespaces — avoids duplication |
| `ExternalSecret` | Namespace | Maps one or more paths from a SecretStore into a Kubernetes Secret |

---

## Step 11 — External Secrets Operator

### Prerequisites

- 3a complete: Vault running and unsealed, Kubernetes auth configured, `secret/myapp/creds` seeded, `myapp` role bound to `myapp-sa`

### Exercises

**1.** Install ESO via Helm:

```bash
helm repo add external-secrets https://charts.external-secrets.io
helm install external-secrets external-secrets/external-secrets \
  -n external-secrets \
  --create-namespace
```

Wait for the deployment:

```bash
kubectl -n external-secrets get deployment external-secrets -w
```

**2.** Read `rbac.yaml` before applying it. It creates a ServiceAccount and a ClusterRoleBinding. Answer these questions:
- Why does the ESO ServiceAccount need the `system:auth-delegator` ClusterRole?
- The comment in the file explains the purpose — does that match your understanding of how Vault's Kubernetes auth works?

Apply it:

```bash
kubectl apply -f rbac.yaml
```

**3.** Open `secret-store.yaml`. Before applying it, find and understand:
- The `provider.vault.server` field — what address is Vault being reached at?
- The `provider.vault.auth.kubernetes.mountPath` — what does this correspond to in Vault?
- The `provider.vault.auth.kubernetes.role` — which Vault role will ESO authenticate as?
- The `serviceAccountRef` — which SA's token will ESO use, and in which namespace does it live?

Apply it:

```bash
kubectl apply -f secret-store.yaml
```

**4.** Check the SecretStore's status:

```bash
kubectl get secretstore vault-secret-store -o yaml
```

Look for the `status.conditions` field. It should show `Ready: True`. If it shows an error, check that Vault is running and the port-forward from 3a is still active.

**5.** Open `external-secret.yaml`. Find:
- `secretStoreRef` — which SecretStore does this ExternalSecret use?
- `remoteRef.key` — what Vault path is being read?
- `remoteRef.property` — which field within that KV secret?
- `target.name` — what Kubernetes Secret will be created?

**6.** Apply the ExternalSecret:

```bash
kubectl apply -f external-secret.yaml
```

**7.** Watch the Kubernetes Secret appear:

```bash
kubectl get secret myapp-creds-eso -o yaml
```

Decode the values:

```bash
kubectl get secret myapp-creds-eso -o jsonpath='{.data.password}' | base64 -d
echo
kubectl get secret myapp-creds-eso -o jsonpath='{.data.username}' | base64 -d
echo
```

**8.** Open `cluster-secret-store.yaml` and compare it against `secret-store.yaml`. What is different? (Look at the `kind` field, the presence/absence of `namespace`, and any comments.) Think about when you would use each.

**9.** Think through these questions:

- The `refreshInterval` in `external-secret.yaml` is set to `1m`. What does ESO do at each interval — does it always write the k8s Secret, or only when the value has changed?
- What happens if the `SecretStore` becomes unhealthy (e.g., Vault goes down)? Does the existing `myapp-creds-eso` Secret get deleted? Does it get updated?
- The ExternalSecret has two `data` entries — one for `username` and one for `password`. How would you add a third field from the same Vault path without duplicating the `remoteRef.key`? (Hint: look up `dataFrom` in the ESO docs.)
- How does the `creationPolicy: Owner` setting affect what happens to the k8s Secret if you delete the ExternalSecret?

---

## References

- ESO documentation: https://external-secrets.io/latest/
- ESO FAQ: https://external-secrets.io/latest/introduction/faq/
- Vault provider docs: https://external-secrets.io/latest/provider/hashicorp-vault/
- ESO + Vault tutorial: https://eminalemdar.medium.com/external-secrets-operator-integration-with-hashicorp-vault-aff3f956237b
- ESO + Vault walkthrough: https://earthly.dev/blog/eso-with-hashicorp-vault/

---

## Answer Key

All YAML files in this directory (`rbac.yaml`, `secret-store.yaml`, `cluster-secret-store.yaml`, `external-secret.yaml`) are the answer key. Work through the exercises before reading them.
