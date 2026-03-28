# 3a — Vault on Kubernetes

> PRIMARY LEARNING MATERIAL — work through each step manually before looking at the answer key.

---

## Concepts

### Why not dev mode on Kubernetes?

When you ran `vault server -dev` in Phase 2, Vault stored everything in memory. That's fine for a laptop, but on Kubernetes it means:

- Every time the pod restarts, all secrets are gone.
- There is no persistence — no PersistentVolumeClaim, no data on disk.
- Dev mode starts pre-initialized and pre-unsealed, which hides the real operational lifecycle from you.

In this sub-phase you will run Vault in **standalone mode** with file storage, which is the minimal step up from dev mode that gives you real persistence.

### Raft storage (and why we're not using it yet)

Raft is Vault's built-in distributed consensus storage. It does not need an external database — Vault nodes form a cluster and replicate the storage log between themselves. It survives pod restarts because it writes to a PersistentVolume.

For a minikube single-node setup, **file storage** is simpler and sufficient. If you wanted a real HA cluster you would switch to Raft with `server.ha.enabled=true` and multiple replicas. The `vault-values.yaml` in this directory uses file storage to keep things simple.

### Init vs unseal

These are two distinct operations that people often confuse:

**Init** happens **once, ever** for a Vault cluster. It:
- Generates the root token (used for initial configuration)
- Generates the unseal keys (used to reconstruct the master key)
- Writes the encrypted storage root to disk

You only run `vault operator init` once. After that, init is done forever.

**Unseal** happens **every time Vault starts cold** (pod restart, node reboot, etc.). Vault stores its data encrypted. It cannot decrypt anything until enough unseal keys (meeting the key threshold) are provided. This is Shamir's Secret Sharing — the master key is split across N key shares, and you need at least K of them to reconstruct it.

In this exercise you use `-key-shares=1 -key-threshold=1` (one key, one needed) to keep it simple. In production you would use something like 5 shares with a threshold of 3, distributed across different people or systems.

### Kubernetes auth method

The core problem: your pod needs to talk to Vault, but how does Vault know the pod is who it claims to be? You cannot burn a static token or username/password into the pod spec — that defeats the purpose of having a secrets manager.

The Kubernetes auth method solves this with a trust chain:

1. The pod has a **ServiceAccount** assigned to it. Kubernetes automatically mounts a JWT for that ServiceAccount into the pod at `/var/run/secrets/kubernetes.io/serviceaccount/token`.
2. The pod sends that JWT to Vault: `vault login -method=kubernetes role=myapp jwt=<token>`
3. Vault calls the **Kubernetes TokenReview API** to validate the JWT — it asks Kubernetes "is this token real and which ServiceAccount does it belong to?"
4. If valid, Vault checks whether the ServiceAccount name and namespace match what's configured in the auth role.
5. If they match, Vault issues a **Vault token** with the policies attached to that role.

The pod never needs a static credential. The only credential is the ServiceAccount JWT that Kubernetes itself provides.

---

## Step 7 — Deploy Vault on Kubernetes

### Exercises

Work through these steps manually. The answer key (`k8s-auth-setup.sh`) is available after you've tried them yourself.

**1.** Start minikube:

```bash
minikube start
```

Wait for it to report that the cluster is ready.

**2.** Add the HashiCorp Helm repository:

```bash
helm repo add hashicorp https://helm.releases.hashicorp.com
helm repo update
```

**3.** Before installing, open `vault-values.yaml` and read it. Answer these questions:
- What storage backend is configured, and where does it write data?
- Why is TLS disabled here? Would you disable it in production?
- Why is the injector disabled? (Hint: look at the comment.)

**4.** Install Vault using the values file:

```bash
helm install vault hashicorp/vault -n vault --create-namespace -f vault-values.yaml
```

**5.** Watch the pod come up:

```bash
kubectl -n vault get pods -w
```

You will see it stuck at `0/1 Running`. Think about why before reading on.

The pod is `Running` (the container process is alive) but `0/1` means the readiness probe is failing. Vault's readiness probe calls `/v1/sys/health`. A freshly started Vault that has never been initialized returns HTTP 501 from that endpoint — it is not ready to serve traffic.

**6.** Initialize Vault. This generates the unseal key and root token:

```bash
kubectl -n vault exec vault-0 -- vault operator init \
  -key-shares=1 \
  -key-threshold=1 \
  -format=json
```

The output is JSON. **Save the `unseal_keys_b64[0]` value and the `root_token` value somewhere.** You will need them in the next steps. In a real environment you would use PGP-encrypted key shares or Vault's auto-unseal feature — never store unseal keys in plaintext.

**7.** Unseal Vault using the key from step 6:

```bash
kubectl -n vault exec vault-0 -- vault operator unseal <unseal_key_from_step_6>
```

**8.** Verify the pod is now healthy:

```bash
kubectl -n vault get pods
```

It should now show `1/1 Running`. The readiness probe passes because Vault is initialized, unsealed, and serving traffic.

---

## Step 7b — Enable Kubernetes Auth

**9.** Port-forward so you can reach Vault from your laptop:

```bash
kubectl -n vault port-forward svc/vault 8200:8200 &
export VAULT_ADDR='http://127.0.0.1:8200'
export VAULT_TOKEN='<root_token_from_step_6>'
```

Verify connectivity: `vault status` should show `Sealed: false`.

**10.** Enable the Kubernetes auth method:

```bash
vault auth enable kubernetes
```

**11.** Configure the auth method. Vault needs to know the address of the Kubernetes API server so it can call the TokenReview API:

```bash
vault write auth/kubernetes/config \
  kubernetes_host="https://$(kubectl get svc kubernetes -o jsonpath='{.spec.clusterIP}'):443"
```

This tells Vault: "when a pod presents a JWT, call this address to validate it."

**12.** Enable the KV v2 secrets engine. Unlike dev mode, a real Vault server does not auto-mount it:

```bash
vault secrets enable -path=secret kv-v2
```

**13.** Seed a test secret that the exercises in 3b will read:

```bash
vault kv put secret/myapp/creds username=alice password=supersecret
```

**14.** Write a policy file `myapp-read-only.hcl` that grants `read` on `secret/data/myapp/*`, then load it:

```bash
vault policy write myapp-read-only myapp-read-only.hcl
```

Compare your file against the answer key `myapp-read-only.hcl` in this directory.

**15.** Create a Kubernetes auth role. This binds a ServiceAccount in a specific namespace to the policy you just created:

```bash
vault write auth/kubernetes/role/myapp \
  bound_service_account_names=myapp-sa \
  bound_service_account_namespaces=default \
  policies=myapp-read-only \
  ttl=1h
```

**16.** Create the ServiceAccount that pods will use:

```bash
kubectl create serviceaccount myapp-sa
```

**17.** Think through these questions before moving to 3b:

- What would happen if a pod used the `default` ServiceAccount instead of `myapp-sa`? Would Vault issue it a token?
- What would happen if a pod with `myapp-sa` ran in the `kube-system` namespace instead of `default`?
- The role has `ttl=1h`. What happens to the pod's Vault token after one hour?
- The policy allows `read` on `secret/data/myapp/*`. Could a pod using this role create or delete secrets?

---

## Answer Key

Once you have worked through the steps above, you can run the answer key script to see the full automated setup:

```bash
bash k8s-auth-setup.sh
```

Run this from within the `3a-vault-on-k8s/` directory.

---

## Reference

- https://developer.hashicorp.com/vault/tutorials/kubernetes-introduction/kubernetes-minikube-raft
