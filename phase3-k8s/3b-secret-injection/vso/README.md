# 3b — Vault Secrets Operator (VSO)

> PRIMARY LEARNING MATERIAL — work through each step manually before looking at the answer key.

---

## How It Works

The **Vault Secrets Operator (VSO)** is a Kubernetes operator — a controller that watches custom resources and reconciles the desired state against reality.

VSO watches two custom resource types:

- **`VaultAuth`** — defines how to authenticate to Vault. Specifies the auth method (kubernetes), the mount path, the role, and which ServiceAccount to use.
- **`VaultStaticSecret`** — defines which Vault path to sync and where to put it. References a `VaultAuth`, names the target Kubernetes `Secret`, and sets a `refreshAfter` interval.

The reconciliation loop:

1. VSO reads the `VaultStaticSecret`.
2. It authenticates to Vault using the `VaultAuth` configuration (Kubernetes auth with the specified ServiceAccount).
3. It fetches the secret from Vault.
4. It creates or updates a native Kubernetes `Secret` object with the fetched values.
5. It re-runs this loop after `refreshAfter` — keeping the k8s Secret in sync with Vault without any pod restart.

**What your application sees:** a plain Kubernetes `Secret`. It can mount it as a volume, reference it with `envFrom`, or use `valueFrom.secretKeyRef` — exactly the same as any other k8s Secret. The application has no knowledge of Vault.

---

## Step 10 — Vault Secrets Operator

### Prerequisites

- 3a complete: Vault running and unsealed, Kubernetes auth configured, `secret/myapp/creds` seeded, `myapp` role bound to `myapp-sa`

### Exercises

**1.** Install VSO via Helm:

```bash
helm install vault-secrets-operator hashicorp/vault-secrets-operator \
  -n vault-secrets-operator-system \
  --create-namespace
```

Wait for the operator deployment to be ready:

```bash
kubectl -n vault-secrets-operator-system get deployment vault-secrets-operator -w
```

**2.** Open `policy.hcl`. This is the same read-only policy from 3a, kept here for self-containment. Load it:

```bash
vault policy write myapp-read-only policy.hcl
```

(This is a no-op if you already loaded it in 3a — Vault will just overwrite it with identical content.)

**3.** Open `vault-auth.yaml`. Before applying it, find and understand:
- The `method` field — what auth backend does VSO use?
- The `mount` field — what is the mount path of the Kubernetes auth method?
- The `kubernetes.role` field — which Vault role is being referenced?
- The `kubernetes.serviceAccount` field — which k8s SA does VSO use to authenticate?

**4.** Apply the VaultAuth resource:

```bash
kubectl apply -f vault-auth.yaml
```

**5.** Open `vault-static-secret.yaml`. Find:
- `vaultAuthRef` — how does this link back to the VaultAuth you just applied?
- `mount` and `path` — together they form the Vault path. What is the full path?
- `destination.name` — what will the resulting Kubernetes Secret be named?
- `refreshAfter` — how often will VSO re-sync?

**6.** Apply the VaultStaticSecret:

```bash
kubectl apply -f vault-static-secret.yaml
```

**7.** Watch VSO create the Kubernetes Secret:

```bash
kubectl get secret myapp-creds -o yaml
```

You should see a `Secret` with `data` keys corresponding to the fields in `secret/myapp/creds`.

**8.** Decode the values to verify they match what was seeded in 3a:

```bash
kubectl get secret myapp-creds -o jsonpath='{.data.password}' | base64 -d
echo
kubectl get secret myapp-creds -o jsonpath='{.data.username}' | base64 -d
echo
```

**9.** Test live rotation. Update the secret in Vault:

```bash
vault kv put secret/myapp/creds username=alice password=newpassword123
```

Wait for `refreshAfter` (default in the answer key: 30s), then re-check the k8s Secret:

```bash
kubectl get secret myapp-creds -o jsonpath='{.data.password}' | base64 -d
echo
```

Did the Kubernetes Secret update without any pod restart?

**10.** After working through the exercises, investigate VSO's internals:

```bash
# What CRDs did VSO install?
kubectl get crds | grep hashicorp

# Where does VSO store its Vault token between reconcile cycles?
kubectl -n vault-secrets-operator-system get secrets

# Check the operator logs for reconcile activity
kubectl -n vault-secrets-operator-system logs deployment/vault-secrets-operator
```

**11.** Think through these questions:

- What happens to the `myapp-creds` Kubernetes Secret if you delete the `VaultStaticSecret` resource?
- What happens to the `myapp-creds` Secret if VSO itself is uninstalled (`helm uninstall vault-secrets-operator`)?
- A pod is using `envFrom` to read from `myapp-creds`. VSO updates the Secret after a rotation. Does the pod automatically pick up the new value, or does it need to restart?
- If Vault is unreachable when VSO tries to reconcile, does the existing k8s Secret get deleted?

---

## References

- https://developer.hashicorp.com/vault/docs/deploy/kubernetes/vso
- https://github.com/hashicorp/vault-secrets-operator

---

## Answer Key

`vault-auth.yaml`, `vault-static-secret.yaml`, and `policy.hcl` in this directory show the working configuration.
