# ANSWER KEY — attempt to write this yourself first, then compare.

# ---------------------------------------------------------------------------
# IMPORTANT: Read before applying this resource.
# ---------------------------------------------------------------------------
#
# null_resource.vault_init runs `vault operator init` exactly once via a
# local-exec provisioner. Provisioners only run when the resource is first
# created (or when `terraform taint null_resource.vault_init` is run manually).
#
# Known limitations:
#
# 1. ONE-TIME OPERATION: If Vault is already initialized, the init command will
#    return a non-zero exit code and Terraform will mark this resource as failed.
#    If you re-run apply after a successful init, import or remove this resource:
#      terraform state rm null_resource.vault_init
#
# 2. CREDENTIALS IN LOCAL LOGS: The init output contains the root token and
#    recovery keys. They will appear in your terminal. They are NOT stored in
#    Terraform state (null_resource captures no output), but they ARE visible
#    in your shell history and CI/CD logs.
#
#    Immediately after running this step:
#    a. Copy the root token to AWS SSM Parameter Store (SecureString):
#         aws ssm put-parameter \
#           --name /vault/root-token \
#           --value "<root-token>" \
#           --type SecureString
#    b. Store recovery keys similarly in SSM or AWS Secrets Manager.
#    c. Set vault_token in terraform.tfvars (or TF_VAR_vault_token) so
#       vault-config.tf can run against the live cluster.
#
# ALTERNATIVE (recommended for real teams):
#   Skip this resource entirely. After `helm_release.vault` is applied,
#   initialize Vault manually:
#     kubectl exec -n vault vault-0 -- vault operator init -format=json
#   Store the output in SSM yourself, never let it touch Terraform state.
#   Comment out or delete this null_resource before your next apply.
#
# ---------------------------------------------------------------------------

resource "null_resource" "vault_init" {
  # Re-run this resource if the Vault Helm release is replaced.
  triggers = {
    vault_helm_release = helm_release.vault.id
  }

  provisioner "local-exec" {
    # Wait up to 120 seconds for vault-0 to be Running before attempting init.
    # Adjust the sleep if your cluster provisions nodes slowly.
    command = <<-SHELL
      echo "Waiting for vault-0 to be ready..."
      kubectl wait pod/vault-0 \
        --namespace=${var.vault_namespace} \
        --for=condition=Ready \
        --timeout=120s

      echo "Running vault operator init..."
      kubectl exec vault-0 \
        --namespace=${var.vault_namespace} \
        -- vault operator init -format=json

      echo ""
      echo "=== ACTION REQUIRED ==="
      echo "Copy the root_token and recovery_keys above to AWS SSM Parameter Store."
      echo "Do NOT commit them to version control."
    SHELL
  }

  depends_on = [helm_release.vault]
}
