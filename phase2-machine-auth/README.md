# HashiCorp Vault — Phase 2: Machine Authentication

Phase 1 covered human-facing auth: tokens, policies, and KV secrets. Phase 2 covers **machine auth**: how a service or script proves its identity to Vault without a human typing a password.

---

## The Problem AppRole Solves

Tokens are great for humans. But what about a CI job, a container, or a deployment script? It can't type a password. You could hardcode a long-lived token — but then you have a secret that never rotates, lives in config files, and gets committed to repos.

AppRole is designed for this. A machine authenticates with two pieces:

| Piece | Analogy | Characteristics |
|---|---|---|
| `role_id` | username | Not secret. Stable. Can be baked into an image or config file. |
| `secret_id` | one-time password | Secret. Short-lived. Fetched at runtime from a trusted source (e.g. a CI secret store). |

The machine exchanges both for a short-lived Vault token scoped to a specific policy. If the token leaks, it expires. If a `secret_id` leaks, you revoke it and issue a new one without changing the `role_id`.

---

## Prerequisites

- Phase 1 complete (you understand policies and tokens)
- Vault dev server running in another terminal:
  ```bash
  vault server -dev -dev-root-token-id="root"
  ```
- In your working terminal:
  ```bash
  export VAULT_ADDR='http://127.0.0.1:8200'
  export VAULT_TOKEN='root'
  vault status
  ```
- A secret already written (if not, write one now):
  ```bash
  vault kv put secret/myapp/creds username=app password=s3cr3t
  ```

---

## Step 5 — AppRole Auth (CLI)

Work through each command yourself before looking at the answer key.

---

### 5.1 — Enable the AppRole Auth Method

Vault ships with many auth methods disabled. Enable AppRole:

```bash
vault auth enable approle
```

Confirm it's listed:
```bash
vault auth list
```

You should see `approle/` in the output.

---

### 5.2 — Write the Policy

The app needs a policy that grants it access to the secrets it legitimately needs — nothing more.

**Exercise:** Before looking at the answer key, write the policy file yourself. It should allow `read` on `secret/data/myapp/*`. Save it as `terraform/approle-policy.hcl` — it lives in the Terraform directory because that's the only tool that needs it as a file. The CLI steps below load it by path.

Once you're happy with the file, load it into Vault:

```bash
vault policy write myapp-approle-reader terraform/approle-policy.hcl
vault policy read myapp-approle-reader
```

> Notice that this is the same policy content as Phase 1's `policy.hcl`. AppRole attaches policies to tokens the exact same way `vault token create -policy=...` does — the only difference is *how* the token is issued.

---

### 5.3 — Create an AppRole Role

A *role* is Vault's named configuration for an AppRole: which policies the resulting token gets, how long it lives, and so on.

```bash
vault write auth/approle/role/myapp-role \
  token_policies="myapp-approle-reader" \
  token_ttl=1h \
  token_max_ttl=4h
```

Confirm the role was created:
```bash
vault read auth/approle/role/myapp-role
```

Read the output. Note the fields `token_policies`, `token_ttl`, and `token_max_ttl`.

---

### 5.4 — Fetch the Role ID

The `role_id` is the non-secret half of the credential. Retrieve it:

```bash
vault read auth/approle/role/myapp-role/role-id
```

Copy the `role_id` value. In a real system this would be baked into the application's configuration at deploy time.

---

### 5.5 — Generate a Secret ID

The `secret_id` is the secret half. Generate one:

```bash
vault write -f auth/approle/role/myapp-role/secret-id
```

> The `-f` flag tells Vault to perform the write with no request body. Without it, `vault write` would wait for you to supply key=value arguments that don't exist here — the `secret_id` is generated server-side.

Copy the `secret_id` value. In a real system this would be fetched at runtime by a trusted orchestrator (e.g., a CI system injecting it as a short-lived environment variable).

---

### 5.6 — Login: Exchange role_id + secret_id for a Token

```bash
vault write auth/approle/login \
  role_id=<your-role-id> \
  secret_id=<your-secret-id>
```

Vault returns a token. Note the `token`, `token_duration`, and `token_policies` fields in the output.

---

### 5.7 — Use the Resulting Token

Switch to the app token and test what it can and can't do:

```bash
export VAULT_TOKEN="<the token from the login step>"

# This should succeed:
vault kv get secret/myapp/creds

# This should be denied:
vault kv put secret/myapp/creds password=hacked
```

When you're done testing, switch back to root:
```bash
export VAULT_TOKEN='root'
```

---

### 5.8 — Questions to Answer Before Moving On

- What is the TTL of the token you received? How does it relate to `token_ttl` and `token_max_ttl`?
- What policies does the token carry? Run `vault token lookup <token>` to confirm.
- Generate a *second* secret_id from the same role. Does the original token still work? Does the first secret_id still work?
- What is the difference between revoking a secret_id and revoking the role itself?

---

### Answer Key: Step 5

`approle-demo.sh` runs the full AppRole flow automatically. Use it to check your work or to see a working example — not as a substitute for running the commands yourself.

```bash
bash approle-demo.sh
```

---

## Step 6 — Terraform Vault Provider

### Why Terraform?

Everything you did in Step 5 works — but it's ephemeral and manual. Anyone with a root token can run `vault auth disable approle` and undo it in seconds. There's no history, no review process, and no way to know what the intended state should be.

Terraform solves this by making Vault configuration **declarative and version-controlled**:
- The config lives in `.tf` files that can be reviewed in a pull request.
- `terraform apply` drives Vault toward the declared state.
- `terraform plan` shows a diff before you change anything.
- A destroyed resource gets recreated on the next apply.

---

### 6.1 — Read the Docs First

Before writing any code, read the Terraform Vault provider documentation:

**https://registry.terraform.io/providers/hashicorp/vault/latest/docs**

Find the pages for these three resources and read what arguments each one accepts:

- `vault_policy`
- `vault_auth_backend`
- `vault_approle_auth_backend_role`

---

### 6.2 — Create `terraform/variables.tf`

Create the file `terraform/variables.tf`. It should define two input variables:

- `vault_addr` — the Vault server address, defaulting to `http://127.0.0.1:8200`
- `vault_token` — a sensitive variable with no default (you'll pass it via `-var` or `terraform.tfvars`)

> **Never commit `vault_token` to source control.** Add `terraform.tfvars` to `.gitignore` before you create it.

---

### 6.3 — Create `terraform/main.tf`

Create `terraform/main.tf` with:

- A `terraform` block declaring the `hashicorp/vault` provider at version `~> 4.0`
- A `provider "vault"` block that reads `address` and `token` from your variables

No `backend` block — Terraform defaults to local state, which is fine for this exercise.

---

### 6.4 — Create `terraform/policy.tf`

Create `terraform/policy.tf` with a `vault_policy` resource. Use Terraform's `file()` function to read the policy content from `approle-policy.hcl` rather than duplicating it inline — `approle-policy.hcl` is the source of truth.

---

### 6.5 — Create `terraform/approle.tf`

Create `terraform/approle.tf` with two resources:

1. A `vault_auth_backend` resource to enable the AppRole auth method (type = `"approle"`)
2. A `vault_approle_auth_backend_role` resource to create `myapp-role`, referencing the auth backend and applying the policy

Match the same `token_ttl` and `token_max_ttl` values you used in Step 5 (1h and 4h, expressed in seconds).

---

### 6.6 — Create `terraform/outputs.tf`

Create `terraform/outputs.tf` with a single output that exposes the `role_id` from the AppRole role resource.

---

### 6.7 — Initialize and Apply

```bash
cd terraform

# Download the provider:
terraform init

# Preview what will be created (pass the token as a variable):
terraform plan -var="vault_token=root"

# Apply:
terraform apply -var="vault_token=root"
```

Read the plan output carefully before confirming. After apply, check Vault directly to confirm the resources were created:

```bash
vault auth list
vault policy read myapp-approle-reader
vault read auth/approle/role/myapp-role
```

---

### 6.8 — Compare Against the Answer Key

Compare each of your files against the answer key files in `terraform/`:

```
terraform/main.tf
terraform/variables.tf
terraform/policy.tf
terraform/approle.tf
terraform/outputs.tf
```

---

### 6.9 — Questions to Answer Before Moving On

- What happens if you run `terraform apply` a second time without changing anything? What does Terraform print?
- What does `terraform destroy` do to the Vault config? Verify by running it and then checking `vault auth list`.
- Why should `terraform.tfvars` never be committed to git?
- `terraform plan` shows a diff. If you manually changed the role's `token_ttl` in Vault (using `vault write`), would `terraform plan` detect the drift?

---

### Using `terraform.tfvars` (Recommended for Local Dev)

Instead of passing `-var="vault_token=root"` every time, create a `terraform.tfvars` file:

```hcl
vault_token = "root"
```

Terraform automatically reads this file. **Add it to `.gitignore` immediately:**

```bash
echo "terraform.tfvars" >> ../.gitignore
echo ".terraform/" >> ../.gitignore
echo "*.tfstate" >> ../.gitignore
echo "*.tfstate.backup" >> ../.gitignore
```

Then apply without the `-var` flag:

```bash
terraform apply
```
