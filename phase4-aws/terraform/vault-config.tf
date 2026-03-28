# ANSWER KEY — attempt to write this yourself first, then compare.

# ---------------------------------------------------------------------------
# Vault configuration — applied AFTER vault-init completes
# ---------------------------------------------------------------------------
# This file codifies the manual Vault configuration from Phase 1 as Terraform
# resources, now targeting the EKS-hosted Vault cluster.
#
# PREREQUISITE: vault_addr and vault_token must be set before applying these
# resources. The vault_token should be the root token obtained from the
# vault-init step. See variables.tf for how to supply these values.
#
# After seeding the initial configuration, rotate the root token:
#   vault token revoke <root-token>
# Then generate a narrowly-scoped token for ongoing Terraform runs.
#
# Docs:
#   vault_mount:          https://registry.terraform.io/providers/hashicorp/vault/latest/docs/resources/mount
#   vault_policy:         https://registry.terraform.io/providers/hashicorp/vault/latest/docs/resources/policy
#   vault_kv_secret_v2:   https://registry.terraform.io/providers/hashicorp/vault/latest/docs/resources/kv_secret_v2

# ---------------------------------------------------------------------------
# KV v2 secrets engine
# ---------------------------------------------------------------------------

resource "vault_mount" "kv" {
  path        = "secret"
  type        = "kv"
  description = "KV v2 secrets engine for application secrets"

  options = {
    version = "2"
  }
}

# ---------------------------------------------------------------------------
# Policy: read-only access to myapp secrets
# ---------------------------------------------------------------------------
# Grants list + read on secret/data/myapp/* and secret/metadata/myapp/*.
# The ESO JWT role (in irsa.tf) references this policy by name.

resource "vault_policy" "myapp_reader" {
  name = "myapp-read-only"

  policy = <<-HCL
    # Allow ESO to read any secret under the myapp/ prefix.
    path "secret/data/myapp/*" {
      capabilities = ["read"]
    }

    # Allow ESO to list secrets so it can discover available keys.
    path "secret/metadata/myapp/*" {
      capabilities = ["list", "read"]
    }
  HCL
}

# ---------------------------------------------------------------------------
# Seed secret: myapp/creds
# ---------------------------------------------------------------------------
# This is the test secret that ESO will sync into the Kubernetes cluster.
# In a real project, seed secrets this way once, then manage rotation
# through a separate process (e.g. AWS Secrets Manager rotation Lambda
# writing to Vault via API).
#
# WARNING: data_json is stored in Terraform state. For a learning cluster
# this is acceptable. For production, use vault_kv_secret_v2 with
# data_json read from an external source (e.g. aws_ssm_parameter) so the
# plaintext never appears in state.

resource "vault_kv_secret_v2" "test_creds" {
  mount = vault_mount.kv.path
  name  = "myapp/creds"

  data_json = jsonencode({
    username = "alice"
    password = "supersecret"
  })

  depends_on = [vault_mount.kv]
}
