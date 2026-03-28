# ANSWER KEY — attempt to write this yourself first, then compare.

# ---------------------------------------------------------------------------
# Vault Helm release
# ---------------------------------------------------------------------------
# Chart docs: https://developer.hashicorp.com/vault/docs/platform/k8s/helm/configuration
# Chart source: https://github.com/hashicorp/vault-helm
#
# This deploys Vault in HA mode with Raft integrated storage.
# Three replicas are required for Raft quorum: quorum = floor(N/2) + 1.
# With 3 nodes, quorum = 2. The cluster can tolerate 1 node failure.
# With 2 nodes, quorum = 2, meaning BOTH nodes must be healthy — no fault
# tolerance. Never run a production Raft cluster with an even number of nodes.

resource "helm_release" "vault" {
  name             = "vault"
  repository       = "https://helm.releases.hashicorp.com"
  chart            = "vault"
  namespace        = var.vault_namespace
  create_namespace = true

  # Pin the chart version. Check https://github.com/hashicorp/vault-helm/releases
  # for the latest. Unpinned chart versions can cause unexpected upgrades on
  # re-apply if the upstream chart changes.
  version = "0.28.0"

  values = [<<-YAML
    server:
      serviceAccount:
        annotations:
          # IRSA annotation: this tells the AWS pod identity webhook to inject
          # AWS_ROLE_ARN and AWS_WEB_IDENTITY_TOKEN_FILE into the Vault pods.
          # The Vault process reads these env vars automatically when using the
          # awskms seal stanza.
          eks.amazonaws.com/role-arn: "${aws_iam_role.vault_irsa.arn}"

      extraEnvironmentVars:
        # Tell Vault to use KMS for sealing instead of Shamir (the default).
        VAULT_SEAL_TYPE: awskms
        # The KMS key ID to use for auto-unseal. Using the key ID (not alias)
        # here to avoid an extra API call on every unseal operation.
        VAULT_AWSKMS_SEAL_KEY_ID: "${aws_kms_key.vault_unseal.key_id}"

      ha:
        enabled: true
        # 3 replicas for Raft quorum (see note above).
        replicas: 3

        raft:
          enabled: true
          config: |
            ui = false

            listener "tcp" {
              address     = "0.0.0.0:8200"
              # tls_disable = 1 is acceptable for a learning cluster reached
              # only via kubectl port-forward or an internal load balancer.
              # In production: mount a TLS certificate via a Kubernetes secret
              # and set tls_cert_file / tls_key_file here.
              tls_disable = 1
            }

            storage "raft" {
              path    = "/vault/data"

              # vault-0, vault-1, vault-2 retry_join so each node discovers
              # its peers at startup without manual intervention.
              retry_join {
                leader_api_addr = "http://vault-0.vault-internal:8200"
              }
              retry_join {
                leader_api_addr = "http://vault-1.vault-internal:8200"
              }
              retry_join {
                leader_api_addr = "http://vault-2.vault-internal:8200"
              }
            }

            seal "awskms" {
              region     = "${data.aws_region.current.name}"
              kms_key_id = "${aws_kms_key.vault_unseal.key_id}"
            }

            api_addr     = "http://POD_IP:8200"
            cluster_addr = "http://POD_IP:8201"

    # Disable the Vault Agent Injector — we use External Secrets Operator
    # instead. Running both adds complexity and resource overhead.
    injector:
      enabled: false

    ui:
      enabled: false
  YAML
  ]

  depends_on = [
    aws_iam_role_policy_attachment.vault_irsa_kms,
    aws_kms_key.vault_unseal,
  ]
}
