# HashiCorp Vault — Local Dev Mode

Run Vault locally to understand how it stores and paths data before touching Kubernetes.

---

## Prerequisites

HashiCorp apt repo must be configured. If not:

```bash
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update
```

---

## Steps

### Step 1 — Install Vault CLI

```bash
sudo apt-get install -y vault
vault version
```

Expected: `Vault v1.x.x`

---

### Step 2 — Start Vault in Dev Mode (Terminal 1)

```bash
vault server -dev -dev-root-token-id="root"
```

Leave this terminal running. Dev mode is in-memory only — data does not persist after the process exits.

Key output to note:
```
Root Token: root
Development Mode: do not run in production
```

---

### Step 3 — Set Environment Variables (Terminal 2)

```bash
export VAULT_ADDR='http://127.0.0.1:8200'
export VAULT_TOKEN='root'
```

Verify:
```bash
vault status
```

Expected: `Sealed: false`, `Dev Mode: true`

> `VAULT_ADDR` must use `http://` — dev mode has no TLS.

---

### Step 4 — Verify the KV Secrets Engine

**Concepts**

Vault organizes secrets into *secrets engines* — pluggable backends that handle different secret types (KV, databases, PKI, etc.). Each engine is mounted at a path. Dev mode auto-mounts a KV v2 engine at `secret/`.

**Exercise**

List all mounted engines:
```bash
vault secrets list
```

- What other engines are mounted besides `secret/`? What are they for?
- What does the `Type` column tell you about each mount?

---

### Step 5 — Write and Read a Secret

**Concepts**

KV v2 stores secrets as key-value maps at a path you choose. Internally it inserts `data/` into the path: `secret/myapp/creds` is stored as `secret/data/myapp/creds`. The CLI handles this transparently, but the raw path matters when writing policies and using the HTTP API.

```
secret/myapp/creds
  ^      ^     ^
  |      |     └── secret name (you choose)
  |      └── app namespace (you choose)
  └── engine mount point
```

**Exercise**

Write a secret with two fields:
```bash
vault kv put secret/myapp/creds username=alice password=supersecret
```

Read it back two ways — the full response and a single field:
```bash
vault kv get secret/myapp/creds
vault kv get -field=password secret/myapp/creds
```

- What extra metadata does `vault kv get` return beyond the data fields?
- What is the `version` number in the output? Run `vault kv put` again with different values — what changes?
- Try reading a path that doesn't exist. What does Vault return?

**Answer key:** `bash demo.sh`

---

## Step 7 — Policies and Tokens

**Concepts**

A *policy* is an HCL file that lists paths and the capabilities allowed on each (`read`, `create`, `update`, `delete`, `list`). A *token* carries one or more policies — it can only do what its policies allow.

The root token (which you've been using) bypasses all policies. In any real scenario, you create a policy first, then create a scoped token with that policy attached.

**Exercise**

1. Read `policy.hcl` and understand what it grants.
2. Load the policy into Vault:
   ```bash
   vault policy write myapp-read-only policy.hcl
   vault policy read myapp-read-only
   ```
3. Create a token with that policy and a 10-minute TTL:
   ```bash
   vault token create -policy=myapp-read-only -ttl=10m
   ```
   Save the token value from the output.
4. Switch to the restricted token and verify its limits:
   ```bash
   export VAULT_TOKEN="<your token here>"
   vault kv get secret/myapp/creds          # should succeed
   vault kv put secret/myapp/creds password=hacked   # should be denied
   vault kv get secret/otherapp/creds       # should be denied
   ```
5. Switch back to root:
   ```bash
   export VAULT_TOKEN='root'
   ```

**Answer key:** `bash policy-demo.sh`

---

## Step 8 — TTLs and Lease Management

**Concepts**

Every token has a TTL (time to live). When it expires, the token becomes invalid. You can:
- **renew** — reset the TTL back to its original value (or extend it with `-increment`)
- **revoke** — immediately invalidate the token, regardless of TTL
- **token hierarchy** — tokens you create with a scoped token become its *children*; revoking a parent revokes all children automatically

**Exercise**

1. Create a short-lived token:
   ```bash
   vault token create -policy=myapp-read-only -ttl=2m
   ```
   Save the token value.

2. Inspect it — find the `expire_time`, `ttl`, and `policies` fields:
   ```bash
   vault token lookup <token>
   ```

3. Renew it (resets TTL to the original 2m):
   ```bash
   vault token renew <token>
   ```

4. Renew with an explicit increment (adds time instead of resetting):
   ```bash
   vault token renew -increment=3m <token>
   vault token lookup <token>   # confirm ttl is now ~3m
   ```

5. Revoke it immediately:
   ```bash
   vault token revoke <token>
   ```

6. Confirm it's dead (expect a 403):
   ```bash
   VAULT_TOKEN=<token> vault token lookup self
   ```

7. **Parent-child exercise.** A token can only create child tokens if its policy grants `auth/token/create`. The `myapp-read-only` policy doesn't — attempting it returns a 403.

   Write a new policy file `myapp-token-creator.hcl` that grants `read` on `secret/data/myapp/*` and `["create", "update"]` on `auth/token/create`. Then write it to Vault:
   ```bash
   vault policy write myapp-token-creator myapp-token-creator.hcl
   ```
   Then:
   ```bash
   export VAULT_TOKEN='root'
   PARENT=$(vault token create -policy=myapp-token-creator -ttl=5m -field=token)
   CHILD=$(VAULT_TOKEN=$PARENT vault token create -policy=myapp-token-creator -ttl=5m -field=token)
   ```
   Revoke the parent and then try to use the child:
   ```bash
   vault token revoke $PARENT
   VAULT_TOKEN=$CHILD vault token lookup self
   ```
   What happens? Why?

**Key distinction:**
- `vault token renew` — resets TTL to the token's *original* value
- `vault token renew -increment=Xm` — sets TTL to X minutes from now (capped by `max_ttl`)

**Answer key:** `bash ttl-lease-demo.sh`

---

## Step 9 — KV v2 Versioning

**Reference:** https://developer.hashicorp.com/vault/tutorials/secrets-management/versioned-kv

**Concepts**

KV v2 stores every write as a new *version*. Old versions are retained (up to a configurable `max_versions`). This gives you:
- Point-in-time secret reads
- Audit trail of what changed and when
- Recovery from accidental overwrites

**Exercise**

Work through each concept below in order. After each command, think about what the output tells you.

**Versioned writes and reads**

Use a fresh path for this exercise so versions start at 1. Writing to `secret/myapp/creds` throughout this session means that path is already at a higher version number, which will throw off the CAS steps below.

```bash
vault kv put secret/myapp/versioning-test username=alice password=v1
vault kv put secret/myapp/versioning-test username=alice password=v2
vault kv get secret/myapp/versioning-test             # current version — what number is it?
vault kv get -version=1 secret/myapp/versioning-test  # read the old version explicitly
vault kv metadata get secret/myapp/versioning-test    # all versions with timestamps
```

**Check-and-set (CAS)**

CAS prevents a write from succeeding unless the current version matches what you specify. It protects against two processes overwriting each other's changes.

```bash
vault kv put -cas=2 secret/myapp/versioning-test username=alice password=v3   # succeeds: current is v2
vault kv put -cas=2 secret/myapp/versioning-test username=alice password=bad  # fails: current is now v3
```

What error does Vault return on the failed CAS write?

**Patch (partial update)**

`kv patch` merges new field values into the latest version instead of replacing all fields.

```bash
vault kv patch secret/myapp/versioning-test password=patched
vault kv get secret/myapp/versioning-test   # username should still be 'alice'
```

**Soft-delete vs destroy**

```bash
vault kv delete secret/myapp/versioning-test           # soft-delete: data gone, metadata retained
vault kv get secret/myapp/versioning-test              # what does Vault show for a deleted version?
vault kv metadata get secret/myapp/versioning-test     # is the version still listed?
vault kv undelete -versions=4 secret/myapp/versioning-test  # restore it
vault kv get secret/myapp/versioning-test              # confirm data is back

vault kv destroy -versions=1 secret/myapp/versioning-test  # permanent: version 1 data is gone forever
vault kv metadata get secret/myapp/versioning-test     # what does version 1 show now?
```

**Questions to answer before moving on:**
- What is the difference between `kv delete` and `kv destroy`?
- Can you restore a destroyed version?
- Why would you enable CAS on a path?

**Answer key:** `bash kv-v2-demo.sh`

The policy in `kv-v2-policy.hcl` shows the full set of path capabilities KV v2 requires for each operation. Read it — the sub-paths (`secret/data/`, `secret/metadata/`, `secret/delete/`, etc.) reveal how KV v2 is structured internally.
