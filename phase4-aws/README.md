# Phase 4 — HashiCorp Vault on AWS / EKS

PRIMARY LEARNING MATERIAL. Read this before touching any Terraform.

The Terraform files in `terraform/` are answer keys — attempt to write them yourself first, then compare.

---

## What Changes in AWS

In Phase 3, pods authenticated to Vault using the **Kubernetes auth method**: the pod presented its ServiceAccount JWT directly to Vault, and Vault verified it by calling the Kubernetes API.

In Phase 4, authentication is a two-step process based on **IRSA (IAM Roles for Service Accounts)**:

1. The pod presents its ServiceAccount JWT to the **AWS STS API** (`sts.amazonaws.com`). AWS verifies the JWT against the EKS cluster's OIDC endpoint and returns short-lived IAM credentials for a specific IAM role.
2. The pod presents those IAM credentials (or the original JWT with the STS audience) to Vault's **JWT auth method**. Vault verifies the token against the same OIDC endpoint and issues a Vault token.

The key shift: the trust root moves from "Vault trusts the Kubernetes API" to "Vault trusts AWS IAM / the cluster's OIDC provider." This is standard for production EKS workloads and removes the need for a static `vault-auth` ServiceAccount with wide permissions.

**KMS Auto-Unseal** also replaces the manual unseal process from Phase 3. In Phase 3 you ran `vault operator unseal` with Shamir key shares after every Vault restart. In AWS, Vault is configured to call an AWS KMS key at startup to decrypt its master key — the cluster unseals itself, even after pod restarts or node replacement. This is essential for any production deployment.

---

## Prerequisites

- AWS account. The IAM principal used for `terraform apply` must have:
  - `eks:*` (create/describe/delete EKS clusters and node groups)
  - `kms:CreateKey`, `kms:CreateAlias`, `kms:PutKeyPolicy`, `kms:ScheduleKeyDeletion`, `kms:DescribeKey`
  - `iam:PassRole`, `iam:CreateRole`, `iam:AttachRolePolicy`, `iam:CreatePolicy`, `iam:GetRole`, `iam:DeleteRole`, `iam:DetachRolePolicy`
  - `s3:CreateBucket`, `s3:PutObject`, `s3:GetObject`, `s3:ListBucket`, `s3:DeleteObject` (for Terraform state)
  - `dynamodb:CreateTable`, `dynamodb:PutItem`, `dynamodb:GetItem`, `dynamodb:DeleteItem` (for state locking)
  - `ec2:Describe*` (VPC/subnet lookups used by the EKS module)
- AWS CLI configured and working — verify: `aws sts get-caller-identity`
- `kubectl` installed
- `helm` >= 3.x installed
- Terraform >= 1.5
- Phase 2 Terraform patterns understood (modules, data sources, depends_on, for_each)

---

## Backend Setup (do this before `terraform init`)

Terraform state will be stored remotely in S3 with DynamoDB locking. Create these resources once before your first `terraform init`:

```bash
# Replace <your-bucket-name> with something globally unique, e.g. vault-setup-tfstate-<your-aws-account-id>
aws s3api create-bucket \
  --bucket <your-bucket-name> \
  --region us-east-1

# Enable versioning so you can recover from accidental state corruption
aws s3api put-bucket-versioning \
  --bucket <your-bucket-name> \
  --versioning-configuration Status=Enabled

# Create the DynamoDB table for state locking
aws dynamodb create-table \
  --table-name terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region us-east-1
```

Then open `terraform/main.tf` and fill in the `backend "s3"` block with your bucket name. That block is not parameterizable — it must be a literal value.

---

## Step 13 — EKS Cluster

**Concepts:** EKS managed node groups, OIDC provider, `kubeconfig` setup.

**Exercises:**

1. Open `terraform/eks.tf`. Find the `module "eks"` source. Look up the module on the Terraform Registry: [registry.terraform.io/modules/terraform-aws-modules/eks/aws](https://registry.terraform.io/modules/terraform-aws-modules/eks/aws). Read the inputs section.

2. Find the `enable_irsa = true` argument. What resource does the module create when this is set? (Hint: search the module source for `aws_iam_openid_connect_provider`.)

3. Why does IRSA require an OIDC provider? The EKS control plane exposes a public OIDC endpoint (e.g. `https://oidc.eks.us-east-1.amazonaws.com/id/EXAMPLED539D4633E53DE1B71EXAMPLE`). It signs the ServiceAccount JWTs it issues with a private key, and publishes the corresponding public keys at that endpoint. AWS IAM (and Vault) can fetch those public keys and verify that a JWT was genuinely issued by that specific cluster.

4. Before applying, create a `terraform/terraform.tfvars` file (this file is gitignored — see `.gitignore`) with at minimum:
   ```hcl
   cluster_name = "vault-learning"
   aws_region   = "us-east-1"
   ```

5. Plan and apply just the EKS resources:
   ```bash
   cd terraform/
   terraform init
   terraform apply -target=module.eks
   ```
   This takes 10–15 minutes.

6. Configure kubectl once the cluster is up:
   ```bash
   aws eks update-kubeconfig --region us-east-1 --name vault-learning
   kubectl get nodes
   ```

**Questions to answer before moving on:**
- What EC2 instance type is used for the worker nodes? Where in `eks.tf` is this set?
- What are `min_size`, `max_size`, and `desired_size`? When would EKS scale up to `max_size`?
- The OIDC provider is created automatically by `enable_irsa = true` — but you still reference its URL in `irsa.tf`. How do you retrieve that URL from Terraform? (Hint: `module.eks.cluster_oidc_issuer_url`)
- Why is `cluster_endpoint_public_access = true` marked as a production concern in the file?

---

## Step 14 — KMS Auto-Unseal

**Concepts:** AWS KMS customer-managed keys (CMK), key rotation, IAM policy for KMS.

**Exercises:**

1. Open `terraform/kms.tf`. Find `aws_kms_key.vault_unseal`. Look up the resource: [registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key).

2. Find `enable_key_rotation`. What does this do? How often does AWS rotate the key material?

3. Find `deletion_window_in_days`. What is the minimum allowed value? What happens during the deletion window — can the key be recovered?

4. Apply the KMS resources:
   ```bash
   terraform apply -target=aws_kms_key.vault_unseal -target=aws_kms_alias.vault_unseal -target=aws_iam_policy.vault_kms
   ```

5. Verify the key was created:
   ```bash
   aws kms describe-key --key-id alias/vault-unseal
   ```

**Questions to answer before moving on:**
- What is the difference between KMS auto-unseal and Shamir seal (the default in Phase 3)?
  - Shamir: the master key is split into N shares, you need K shares to reconstruct it at startup. You (a human) must present those key shares after every restart.
  - KMS: the master key is encrypted by the KMS key at rest. At startup Vault calls `kms:Decrypt` to unwrap it automatically. No human intervention required.
- If the KMS key is deleted (after the deletion window expires), what happens to all data Vault has ever written? (Hint: it is permanently and irrecoverably encrypted.) Why does this make key lifecycle management critical?
- Look at `aws_iam_policy.vault_kms` in `kms.tf`. Which four KMS actions are granted? Why does Vault need `kms:GenerateDataKey` in addition to `kms:Encrypt`/`kms:Decrypt`?

---

## Step 15 — Vault on EKS

**Concepts:** Helm provider in Terraform, Raft HA, KMS seal configuration, Vault init with auto-unseal.

**Exercises:**

1. Open `terraform/vault-helm.tf`. Find:
   - The `server.serviceAccount.annotations` block — this is the IRSA annotation that causes AWS to inject credentials.
   - The `VAULT_SEAL_TYPE` and `VAULT_AWSKMS_SEAL_KEY_ID` environment variables.
   - The `server.ha.raft` config block — count the `retry_join` stanzas.

2. Look up the Vault Helm chart values reference: [developer.hashicorp.com/vault/docs/platform/k8s/helm/configuration](https://developer.hashicorp.com/vault/docs/platform/k8s/helm/configuration).

3. Apply the Vault Helm release:
   ```bash
   terraform apply -target=helm_release.vault
   ```

4. Watch pods come up:
   ```bash
   kubectl -n vault get pods -w
   ```
   Expect `vault-0`, `vault-1`, `vault-2` to appear. They will show `0/1 Running` initially — this is normal before init.

5. Apply the init step:
   ```bash
   terraform apply -target=null_resource.vault_init
   ```
   Read the warning comment in `vault-init.tf` before doing this.

6. Grab the root token from the init output and export it:
   ```bash
   export VAULT_TOKEN=<root-token>
   export VAULT_ADDR=http://$(kubectl -n vault get svc vault -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'):8200
   vault status
   ```

**Questions to answer before moving on:**
- With KMS auto-unseal, what does `vault operator init` output that is different from Phase 3?
  - Phase 3 (Shamir): outputs 5 unseal key shares + 1 root token.
  - Phase 4 (KMS): outputs only the **root token** and **recovery keys**. Recovery keys are for emergencies (e.g. regenerating the root token) — they do NOT unseal Vault.
- Why does Raft HA require 3 replicas rather than 2? (Hint: quorum = floor(N/2) + 1.)
- Why is `injector.enabled = false`? What was the injector doing, and why is ESO preferred here?

---

## Step 16 — IRSA Authentication

**Concepts:** OIDC trust policy, `sts:AssumeRoleWithWebIdentity`, Vault JWT auth backend.

**Exercises:**

1. Open `terraform/irsa.tf`. Find `aws_iam_role.vault_irsa`. Look at the `assume_role_policy` — specifically the `StringEquals` condition. It constrains the role assumption to a specific OIDC subject (`system:serviceaccount:<namespace>:<service-account-name>`).
   - Reference: [docs.aws.amazon.com/eks/latest/userguide/iam-roles-for-service-accounts.html](https://docs.aws.amazon.com/eks/latest/userguide/iam-roles-for-service-accounts.html)

2. Apply the IRSA roles:
   ```bash
   terraform apply -target=aws_iam_role.vault_irsa -target=aws_iam_role.eso_irsa
   ```

3. Inspect the trust policy AWS created:
   ```bash
   aws iam get-role --role-name vault-irsa | jq '.Role.AssumeRolePolicyDocument'
   ```
   Compare this to what you wrote in `irsa.tf`.

4. Find `vault_jwt_auth_backend.aws` and `vault_jwt_auth_backend_role.eso` in `irsa.tf`. What is `bound_subject` set to? Why does it match the ESO IRSA role ARN rather than a Kubernetes identifier?

5. Apply the Vault JWT auth backend resources:
   ```bash
   terraform apply -target=vault_jwt_auth_backend.aws -target=vault_jwt_auth_backend_role.eso
   ```

**Questions to answer before moving on:**
- What happens if a pod in `namespace: production` tries to assume the `vault-irsa` role, when the trust policy constrains to `namespace: vault`? (AWS STS returns `AccessDenied`.)
- How is IRSA more secure than a static AppRole `secret_id`?
  - AppRole secret_ids are long-lived credentials that must be rotated manually and can leak.
  - IRSA credentials are short-lived (15-minute STS tokens), issued per-pod, tied to the specific pod's identity, and rotate automatically.
- What is `bound_audiences` set to in the ESO JWT role? Why `sts.amazonaws.com`?

---

## Step 17 — ESO on EKS with IRSA

**Concepts:** ExternalSecrets Operator with JWT/IRSA auth, `ClusterSecretStore`, `ExternalSecret`.

**Exercises:**

1. Open `terraform/eso.tf`. Find the `serviceAccount.annotations` set block in `helm_release.external_secrets`. This is the same IRSA annotation pattern as Vault — it causes the ESO pod to receive AWS credentials for `eso_irsa_role`.

2. Find `kubernetes_manifest.cluster_secret_store`. Compare its `auth` stanza to the Phase 3 version (which used Kubernetes auth). In Phase 3:
   ```yaml
   auth:
     kubernetes:
       mountPath: kubernetes
       role: eso-role
       serviceAccountRef:
         name: external-secrets
   ```
   In Phase 4 (JWT/IRSA):
   ```yaml
   auth:
     jwt:
       path: jwt/aws
       role: eso-role
       kubernetesServiceAccountToken:
         serviceAccountRef:
           name: external-secrets
         audiences:
           - sts.amazonaws.com
   ```
   ESO still presents the ServiceAccount JWT — but now the JWT is addressed to `sts.amazonaws.com` (AWS audience), and Vault verifies it via the JWT auth backend (not the Kubernetes auth backend).

3. Apply everything remaining:
   ```bash
   terraform apply
   ```

4. Verify ESO is running:
   ```bash
   kubectl -n external-secrets get pods
   ```

5. Check the ClusterSecretStore status:
   ```bash
   kubectl get clustersecretstore vault-cluster-store -o yaml | grep -A 10 status
   ```
   Look for `Ready: True`.

6. Verify the ExternalSecret synced:
   ```bash
   kubectl get secret myapp-creds -o jsonpath='{.data}' | base64 -d
   ```

**Questions to answer before moving on:**
- In Phase 3, ESO used Kubernetes auth. In Phase 4, it uses JWT auth. What is the difference in how Vault verifies the token in each case?
  - Kubernetes auth: Vault calls the Kubernetes `TokenReview` API to verify the JWT.
  - JWT auth: Vault fetches the OIDC JWKS endpoint (the EKS OIDC provider URL) and verifies the JWT signature locally.
- Why is there no `ClusterRoleBinding` needed for ESO to call Vault in Phase 4, when there was one in Phase 3?
- What `vault_policy` does the ESO JWT role have? Where is that policy defined?

---

## Teardown

Always destroy in reverse dependency order to avoid AWS API errors from dangling resources.

```bash
cd terraform/

# 1. Remove application-layer resources first
terraform destroy -target=helm_release.external_secrets
terraform destroy -target=kubernetes_manifest.cluster_secret_store
terraform destroy -target=kubernetes_manifest.external_secret

# 2. Remove Vault
terraform destroy -target=helm_release.vault

# 3. Remove the EKS cluster (this takes 10-15 minutes)
terraform destroy -target=module.eks

# 4. Destroy everything else (KMS, IAM roles, etc.)
terraform destroy
```

**Estimated AWS cost if left running:**
- EKS control plane: ~$0.10/hr (~$72/month)
- 2x t3.medium nodes: ~$0.0832/hr each (~$0.17/hr combined)
- KMS key: ~$1.00/month + $0.03/10,000 API calls (negligible for learning)
- S3 + DynamoDB (state): < $0.01/month

**Total: ~$0.27/hr. Destroy when not actively working.**

To verify full teardown:
```bash
aws eks list-clusters
aws kms list-aliases | grep vault
aws iam list-roles | grep irsa
```
