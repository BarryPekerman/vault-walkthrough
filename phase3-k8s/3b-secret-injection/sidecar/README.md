# 3b — Vault Agent Sidecar

> PRIMARY LEARNING MATERIAL — work through each step manually before looking at the answer key.

---

## How It Works

The Vault Helm chart ships with a component called the **Vault Agent Injector** — a Kubernetes mutating admission webhook. Here is the sequence of events:

1. You add annotations starting with `vault.hashicorp.com/` to a pod template in your Deployment.
2. When Kubernetes creates the pod, it sends the pod spec to every registered mutating webhook before scheduling it.
3. The injector intercepts the pod creation and rewrites the spec: it adds an **init container** (vault-agent-init) and a **sidecar container** (vault-agent), plus a shared `emptyDir` volume mounted at `/vault/secrets/`.
4. The init container runs first: it authenticates to Vault using the pod's ServiceAccount JWT, fetches the requested secrets, and renders them as files into `/vault/secrets/`. Only after this succeeds does the main container start.
5. The sidecar keeps running alongside the main container. It watches for lease expiry and re-renders the secret files when leases renew — giving you rotation without a pod restart.
6. The main container reads secrets from files in `/vault/secrets/`. It needs no Vault SDK and no knowledge of Vault's address or token.

**Key point:** the secret lives as a file in a shared in-memory volume. It is never stored in etcd. Only processes inside the same pod can read it.

---

## Step 8 — Vault Agent Sidecar

### Prerequisites

- 3a complete: Vault running and unsealed, Kubernetes auth configured, `secret/myapp/creds` seeded, `myapp` role bound to `myapp-sa`
- VAULT_ADDR and VAULT_TOKEN still exported in your shell (or re-run the port-forward from 3a)

### Exercises

**1.** The injector was disabled in `vault-values.yaml` during 3a. Enable it now by upgrading the Helm release:

```bash
helm upgrade vault hashicorp/vault -n vault --set injector.enabled=true
```

Wait for the injector deployment to be ready:

```bash
kubectl -n vault get deployment vault-agent-injector -w
```

**2.** Open `deployment.yaml` in this directory. Before applying it, read each `vault.hashicorp.com/` annotation and answer:
- What does `vault.hashicorp.com/agent-inject` do?
- What is `vault.hashicorp.com/role` telling the agent?
- What path does `vault.hashicorp.com/agent-inject-secret-creds.txt` reference, and where will the file appear?
- What does the `agent-inject-template-creds.txt` annotation control?

**3.** Apply the deployment:

```bash
kubectl apply -f deployment.yaml
```

**4.** Watch the pod come up:

```bash
kubectl get pods -w
```

Notice that the pod shows `2/2` containers — your app container plus the vault-agent sidecar. Also notice there is an init container phase before the main containers start.

**5.** Check the init container logs to see the agent authenticate and fetch secrets:

```bash
kubectl logs <pod-name> -c vault-agent-init
```

Look for lines that show the Kubernetes auth login and the secret being rendered.

**6.** Exec into the app container and read the secret file:

```bash
kubectl exec <pod-name> -c app -- cat /vault/secrets/creds.txt
```

You should see the rendered output from the Go template annotation.

**7.** Think through these questions before moving on:

- What happens to the pod if Vault becomes unreachable after it has started? Does the app stop working immediately?
- The secret is in `/vault/secrets/creds.txt` — is this stored in etcd? On a node disk? In memory? What are the security implications?
- Could another pod running on the same node read this file?
- The sidecar has `vault.hashicorp.com/agent-inject: "true"` — what would happen if you applied a deployment **without** this annotation to the same namespace? Would the webhook affect it?

---

## Reference

- https://developer.hashicorp.com/vault/tutorials/kubernetes/kubernetes-sidecar

---

## Answer Key

`deployment.yaml` and `policy.hcl` in this directory show the working configuration. Compare them against what you wrote.
