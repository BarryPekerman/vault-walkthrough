# ANSWER KEY — attempt to write this yourself first, then compare.

# ---------------------------------------------------------------------------
# External Secrets Operator — Helm release
# ---------------------------------------------------------------------------
# Chart docs: https://external-secrets.io/latest/introduction/getting-started/
# Chart source: https://github.com/external-secrets/external-secrets

resource "helm_release" "external_secrets" {
  name             = "external-secrets"
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  namespace        = var.eso_namespace
  create_namespace = true
  version          = "0.9.20"

  # Annotate the ESO service account with the IRSA role ARN.
  # This causes the AWS pod identity webhook to inject:
  #   AWS_ROLE_ARN=<eso_irsa_role_arn>
  #   AWS_WEB_IDENTITY_TOKEN_FILE=/var/run/secrets/eks.amazonaws.com/serviceaccount/token
  # ESO reads AWS_ROLE_ARN and uses it when requesting a projected service
  # account token for the sts.amazonaws.com audience — which it then presents
  # to Vault's JWT auth backend.
  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = aws_iam_role.eso_irsa.arn
  }

  depends_on = [helm_release.vault]
}

# ---------------------------------------------------------------------------
# ClusterSecretStore — points ESO at the Vault cluster using JWT/IRSA auth
# ---------------------------------------------------------------------------
# Compare this to Phase 3 where auth.kubernetes was used.
# Here we use auth.jwt: ESO presents its ServiceAccount token (projected for
# the sts.amazonaws.com audience) to Vault's jwt/aws auth backend.
# Vault verifies the token against the EKS OIDC endpoint and checks that
# the bound_subject matches the ESO IRSA role ARN (see irsa.tf).

resource "kubernetes_manifest" "cluster_secret_store" {
  manifest = {
    apiVersion = "external-secrets.io/v1beta1"
    kind       = "ClusterSecretStore"
    metadata = {
      name = "vault-cluster-store"
    }
    spec = {
      provider = {
        vault = {
          server  = var.vault_addr
          path    = "secret"
          version = "v2"

          auth = {
            jwt = {
              # Path of the JWT auth backend in Vault (configured in irsa.tf).
              path = "jwt/aws"
              # Vault role to authenticate as (vault_jwt_auth_backend_role.eso).
              role = "eso-role"
              # ESO will request a projected token for this service account,
              # addressed to the sts.amazonaws.com audience.
              kubernetesServiceAccountToken = {
                serviceAccountRef = {
                  name      = "external-secrets"
                  namespace = var.eso_namespace
                }
                audiences = ["sts.amazonaws.com"]
              }
            }
          }
        }
      }
    }
  }

  depends_on = [helm_release.external_secrets]
}

# ---------------------------------------------------------------------------
# ExternalSecret — syncs myapp/creds from Vault into a Kubernetes Secret
# ---------------------------------------------------------------------------

resource "kubernetes_manifest" "external_secret" {
  manifest = {
    apiVersion = "external-secrets.io/v1beta1"
    kind       = "ExternalSecret"
    metadata = {
      name      = "myapp-creds"
      namespace = "default"
    }
    spec = {
      refreshInterval = "1h"

      secretStoreRef = {
        name = "vault-cluster-store"
        kind = "ClusterSecretStore"
      }

      target = {
        name           = "myapp-creds"
        creationPolicy = "Owner"
      }

      data = [
        {
          secretKey = "username"
          remoteRef = {
            key      = "myapp/creds"
            property = "username"
          }
        },
        {
          secretKey = "password"
          remoteRef = {
            key      = "myapp/creds"
            property = "password"
          }
        },
      ]
    }
  }

  depends_on = [kubernetes_manifest.cluster_secret_store]
}
