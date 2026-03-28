# ANSWER KEY — attempt to write this yourself first, then compare.

# ---------------------------------------------------------------------------
# Local values: OIDC provider details derived from the EKS module
# ---------------------------------------------------------------------------

locals {
  # The full OIDC issuer URL, e.g.:
  # https://oidc.eks.us-east-1.amazonaws.com/id/EXAMPLED539D4633E53DE1B71EXAMPLE
  oidc_issuer_url = module.eks.cluster_oidc_issuer_url

  # Strip the "https://" prefix — IAM trust policy conditions use the bare URL
  oidc_issuer_host = trimprefix(local.oidc_issuer_url, "https://")
}

# ---------------------------------------------------------------------------
# IRSA role for the Vault server pods
# ---------------------------------------------------------------------------
# This role grants the Vault server the KMS permissions it needs for auto-unseal.
#
# Trust policy breakdown:
#   Principal: the OIDC provider federated identity
#   Action: sts:AssumeRoleWithWebIdentity
#   Condition (StringEquals): aud = sts.amazonaws.com
#                              sub = system:serviceaccount:<namespace>:<sa-name>
#
# The StringEquals condition on the subject (sub) is the security constraint:
# ONLY the service account named "vault" in the "vault" namespace can assume
# this role. A pod in any other namespace or with any other service account
# name will receive AccessDenied from STS, even if it runs on the same cluster.

resource "aws_iam_role" "vault_irsa" {
  name = var.vault_irsa_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Federated = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/${local.oidc_issuer_host}" }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${local.oidc_issuer_host}:aud" = "sts.amazonaws.com"
            # Only the "vault" service account in the vault namespace may assume this role.
            "${local.oidc_issuer_host}:sub" = "system:serviceaccount:${var.vault_namespace}:vault"
          }
        }
      }
    ]
  })

  tags = {
    Project   = "vault-learning"
    ManagedBy = "terraform"
  }
}

# Attach the KMS policy defined in kms.tf to the Vault IRSA role.
resource "aws_iam_role_policy_attachment" "vault_irsa_kms" {
  role       = aws_iam_role.vault_irsa.name
  policy_arn = aws_iam_policy.vault_kms.arn
}

# ---------------------------------------------------------------------------
# IRSA role for the External Secrets Operator
# ---------------------------------------------------------------------------
# ESO does NOT need any AWS permissions directly — it only calls the Vault API.
# This role exists purely so that ESO can authenticate to Vault using the JWT
# auth method: ESO presents its ServiceAccount JWT (addressed to sts.amazonaws.com)
# to Vault, and Vault verifies it against the OIDC endpoint.
#
# No aws_iam_policy is attached — the role has zero AWS permissions.
# All access control is handled by Vault policies on the Vault side.

resource "aws_iam_role" "eso_irsa" {
  name = var.eso_irsa_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Federated = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/${local.oidc_issuer_host}" }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${local.oidc_issuer_host}:aud" = "sts.amazonaws.com"
            # Only the "external-secrets" service account in the eso namespace.
            "${local.oidc_issuer_host}:sub" = "system:serviceaccount:${var.eso_namespace}:external-secrets"
          }
        }
      }
    ]
  })

  tags = {
    Project   = "vault-learning"
    ManagedBy = "terraform"
  }
}

# ---------------------------------------------------------------------------
# Vault JWT auth backend for IRSA
# ---------------------------------------------------------------------------
# This configures Vault to trust JWTs issued by the EKS cluster's OIDC provider.
# The bound_issuer tells Vault which OIDC issuer to accept tokens from.
#
# Path is "jwt/aws" to distinguish this JWT backend (for IRSA) from any other
# JWT backends you might add later (e.g. for GitHub Actions OIDC).
#
# Docs: https://developer.hashicorp.com/vault/docs/auth/jwt

resource "vault_jwt_auth_backend" "aws" {
  path         = "jwt/aws"
  bound_issuer = local.oidc_issuer_url

  # Vault fetches the JWKS (public keys) from this URL to verify JWT signatures.
  # For EKS, the OIDC discovery document is at <issuer_url>/.well-known/openid-configuration
  # and Vault will autodiscover the jwks_uri from it.
  oidc_discovery_url = local.oidc_issuer_url

  depends_on = [module.eks]
}

# ---------------------------------------------------------------------------
# Vault JWT role for ESO
# ---------------------------------------------------------------------------
# This role maps an incoming JWT (from ESO's service account) to a set of
# Vault policies.
#
# bound_audiences: The JWT must contain "sts.amazonaws.com" in its "aud" claim.
#   EKS sets this when the service account has the IRSA annotation and the
#   pod requests a token projected for the sts.amazonaws.com audience.
#
# bound_subject: The JWT's "sub" claim must exactly match the ESO IRSA role ARN.
#   AWS sets the sub claim to the assumed role ARN when a projected service
#   account token is exchanged with STS. This ties the Vault role to the
#   specific IAM role — not just any pod on the cluster.
#
# token_policies: The "myapp-read-only" policy is defined in vault-config.tf.
# token_ttl: 3600 seconds (1 hour). ESO will re-authenticate before expiry.

resource "vault_jwt_auth_backend_role" "eso" {
  backend   = vault_jwt_auth_backend.aws.path
  role_name = "eso-role"
  role_type = "jwt"

  bound_audiences = ["sts.amazonaws.com"]
  # bound_subject must exactly match the ARN of the ESO IRSA role.
  bound_subject = aws_iam_role.eso_irsa.arn

  token_policies = ["myapp-read-only"]
  token_ttl      = 3600
}
