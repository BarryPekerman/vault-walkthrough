# 3b — CSI Secret Store Driver

> PRIMARY LEARNING MATERIAL — work through each step manually before looking at the answer key.

---

## How It Works

The **Secrets Store CSI Driver** is a Kubernetes CSI (Container Storage Interface) plugin. It treats external secret stores — Vault, AWS Secrets Manager, Azure Key Vault, etc. — as volume backends.

The flow:

1. You create a `SecretProviderClass` resource that describes which secrets to fetch from Vault and how to map them to files.
2. A pod references this class via a CSI volume in its spec.
3. When Kubernetes mounts the volume, the CSI driver calls the **Vault CSI provider** plugin, which authenticates to Vault (using the pod's ServiceAccount JWT), fetches the secrets, and writes them as files into the ephemeral volume.
4. The pod's container sees the secrets as files in the mounted directory.

**Key differences from the sidecar pattern:**

- There is no agent process running inside the pod. Secrets are fetched once at mount time.
- If Vault becomes unreachable after the pod starts, the pod is unaffected — it already has the files.
- If the pod restarts (or is rescheduled), secrets are re-fetched at mount time. If Vault is unreachable at that moment, the pod will fail to start.
- There is no continuous renewal. For static secrets this is fine; for dynamic secrets with short TTLs this is a problem.
- By default, secrets are NOT synced to a Kubernetes `Secret` object — they exist only as a volume mount. (The CSI driver can optionally sync them, but that's an extra configuration step.)

---

## Step 9 — CSI Secret Store Driver

### Prerequisites

- 3a complete: Vault running and unsealed, Kubernetes auth configured, `secret/myapp/creds` seeded, `myapp` role bound to `myapp-sa`

### Exercises

**1.** Install the Secrets Store CSI Driver:

```bash
helm repo add secrets-store-csi-driver https://kubernetes-sigs.github.io/secrets-store-csi-driver/charts
helm install csi-secrets-store secrets-store-csi-driver/secrets-store-csi-driver -n kube-system
```

Wait for the DaemonSet to be ready:

```bash
kubectl -n kube-system get daemonset csi-secrets-store -w
```

**2.** Enable the Vault CSI provider by upgrading the Vault Helm release:

```bash
helm upgrade vault hashicorp/vault -n vault --set "csi.enabled=true"
```

This deploys a DaemonSet of vault-csi-provider pods — one per node — that the CSI driver calls when mounting a Vault-backed volume.

**3.** Open `secret-provider-class.yaml`. Before applying it, find and understand:
- The `vaultAddress` field — where is Vault being addressed from inside the cluster?
- The `roleName` field — which Vault auth role will be used?
- The `objects` field — what is being fetched, and how does the `objectName` become a filename?

**4.** Apply the SecretProviderClass:

```bash
kubectl apply -f secret-provider-class.yaml
```

**5.** Open `deployment.yaml`. Find:
- The CSI volume definition — what driver string is used?
- The `secretProviderClass` volume attribute — how does it link to the resource you just applied?
- The `volumeMounts` — where will the secret files appear inside the container?

**6.** Apply the deployment:

```bash
kubectl apply -f deployment.yaml
```

Watch the pod start and verify it reaches Running:

```bash
kubectl get pods -w
```

**7.** Exec into the pod and read the mounted secret:

```bash
kubectl exec <pod-name> -- cat /mnt/secrets/password
```

Also read the username:

```bash
kubectl exec <pod-name> -- ls /mnt/secrets/
kubectl exec <pod-name> -- cat /mnt/secrets/username
```

**8.** Think through these questions:

- Delete and recreate the pod: `kubectl delete pod <pod-name>`. When the new pod starts, are the secrets refreshed from Vault? What if you had changed the secret in Vault before the pod restarted?
- Compare to the sidecar: a long-running process that runs for days — will its CSI-mounted secrets go stale? Will its sidecar-managed secrets go stale?
- The CSI volume is `readOnly: true`. What would happen if the application tried to write to `/mnt/secrets/`?
- By default, CSI secrets are not stored in etcd. What are the advantages and disadvantages of this?

---

## Reference

- https://developer.hashicorp.com/vault/tutorials/kubernetes-introduction/kubernetes-secret-store-driver

---

## Answer Key

`secret-provider-class.yaml` and `deployment.yaml` in this directory show the working configuration.
