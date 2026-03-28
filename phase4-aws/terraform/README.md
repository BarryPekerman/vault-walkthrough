# Terraform Workspace Reference — Phase 4 AWS

This directory is the answer key for Phase 4. Read `../README.md` first and attempt to write these files yourself before reading this directory.

---

## Module Layout

One resource type per file. This convention makes it easy to:
- Find the definition of any resource by file name (`kms.tf` = all KMS resources, `irsa.tf` = all IAM roles)
- Apply a specific layer in isolation with `-target` during learning
- Review diffs: a change to `eso.tf` only touches ESO resources

| File | Contents |
|---|---|
| `main.tf` | Provider config, backend, data sources |
| `variables.tf` | All input variables |
| `outputs.tf` | All outputs |
| `eks.tf` | EKS cluster module |
| `kms.tf` | KMS key + alias + KMS IAM policy |
| `irsa.tf` | IAM roles for service accounts + Vault JWT auth backend |
| `vault-helm.tf` | Vault Helm release |
| `vault-init.tf` | One-time Vault init (null_resource) |
| `eso.tf` | ESO Helm release + ClusterSecretStore + ExternalSecret |
| `vault-config.tf` | Vault KV mount, policy, and seed secret |

---

## Apply Run Order

These steps have hard dependency chains. Apply them in order; some groups can run in parallel.

```
1. module.eks
       |
       +---> 2a. aws_kms_key.vault_unseal + aws_iam_role.vault_irsa (parallel)
       |
       +---> 2b. vault_jwt_auth_backend.aws (requires EKS OIDC issuer URL)
                  |
                  v
             3. helm_release.vault
                  |
                  v
             4. null_resource.vault_init   (one-time, see warning in vault-init.tf)
                  |
                  v
             5. helm_release.external_secrets
                  |
                  v
             6. kubernetes_manifest.cluster_secret_store
                  |
                  v
             7. kubernetes_manifest.external_secret + vault_kv_secret_v2.test_creds
```

In practice, run:
```bash
terraform apply -target=module.eks
terraform apply -target=aws_kms_key.vault_unseal -target=aws_kms_alias.vault_unseal -target=aws_iam_policy.vault_kms -target=aws_iam_role.vault_irsa -target=aws_iam_role.eso_irsa
terraform apply -target=vault_jwt_auth_backend.aws -target=vault_jwt_auth_backend_role.eso
terraform apply -target=helm_release.vault
terraform apply -target=null_resource.vault_init   # read warning first
terraform apply
```

---

## Required IAM Permissions for the Deploying Principal

The AWS IAM user or role running `terraform apply` needs the following. For a learning account, `AdministratorAccess` is simplest. For a scoped policy:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "eks:*",
        "ec2:Describe*",
        "ec2:CreateSecurityGroup",
        "ec2:AuthorizeSecurityGroupIngress",
        "ec2:RevokeSecurityGroupIngress",
        "ec2:DeleteSecurityGroup"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "kms:CreateKey",
        "kms:CreateAlias",
        "kms:DeleteAlias",
        "kms:DescribeKey",
        "kms:PutKeyPolicy",
        "kms:ScheduleKeyDeletion",
        "kms:ListAliases"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "iam:CreateRole",
        "iam:DeleteRole",
        "iam:GetRole",
        "iam:PassRole",
        "iam:AttachRolePolicy",
        "iam:DetachRolePolicy",
        "iam:CreatePolicy",
        "iam:DeletePolicy",
        "iam:GetPolicy",
        "iam:GetPolicyVersion",
        "iam:ListAttachedRolePolicies",
        "iam:CreateOpenIDConnectProvider",
        "iam:DeleteOpenIDConnectProvider",
        "iam:GetOpenIDConnectProvider"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "s3:CreateBucket",
        "s3:DeleteBucket",
        "s3:PutObject",
        "s3:GetObject",
        "s3:ListBucket",
        "s3:DeleteObject",
        "s3:PutBucketVersioning"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "dynamodb:CreateTable",
        "dynamodb:DeleteTable",
        "dynamodb:DescribeTable",
        "dynamodb:PutItem",
        "dynamodb:GetItem",
        "dynamodb:DeleteItem"
      ],
      "Resource": "*"
    }
  ]
}
```

---

## How to Pass Variables

**Never hardcode values in `.tf` files.** Use `terraform.tfvars`:

```hcl
# terraform/terraform.tfvars  — this file is gitignored
aws_region                = "us-east-1"
cluster_name              = "vault-learning"
vault_kms_key_alias       = "alias/vault-unseal"
vault_namespace           = "vault"
eso_namespace             = "external-secrets"
vault_irsa_role_name      = "vault-irsa"
eso_irsa_role_name        = "eso-vault-irsa"

# Fill these in after vault-init step:
vault_addr  = "http://<vault-lb-hostname>:8200"
vault_token = "<root-token>"   # sensitive — consider using TF_VAR_vault_token env var instead
```

For the `vault_token` variable (sensitive), prefer an environment variable to avoid it appearing in shell history:
```bash
export TF_VAR_vault_token="<root-token>"
terraform apply
```

---

## Verifying Each Step

### After Step 13 (EKS)
```bash
aws eks list-clusters
aws eks describe-cluster --name vault-learning --query 'cluster.status'
kubectl get nodes -o wide
# Verify OIDC provider exists:
aws iam list-open-id-connect-providers
```

### After Step 14 (KMS)
```bash
aws kms describe-key --key-id alias/vault-unseal
aws kms get-key-rotation-status --key-id alias/vault-unseal
```

### After Step 15 (Vault)
```bash
kubectl -n vault get pods
kubectl -n vault get svc vault
vault status   # VAULT_ADDR must be set
```

### After Step 16 (IRSA)
```bash
aws iam get-role --role-name vault-irsa | jq '.Role.AssumeRolePolicyDocument'
aws iam get-role --role-name eso-vault-irsa
vault auth list   # should show jwt/ enabled
vault read auth/jwt/aws/role/eso-role
```

### After Step 17 (ESO)
```bash
kubectl -n external-secrets get pods
kubectl get clustersecretstore vault-cluster-store -o yaml
kubectl get externalsecret -A
kubectl get secret myapp-creds -o jsonpath='{.data.username}' | base64 -d
```
