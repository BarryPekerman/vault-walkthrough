# ANSWER KEY — attempt to write this yourself first, then compare.

# ---------------------------------------------------------------------------
# KMS key for Vault auto-unseal
# ---------------------------------------------------------------------------
# Vault uses this key to wrap/unwrap its master encryption key at startup.
# As long as this key exists and Vault's IAM role can call kms:Decrypt,
# Vault unseals automatically after any restart — no human intervention needed.
#
# CRITICAL: If this key is deleted (after the deletion window), all data
# Vault has ever written becomes permanently unrecoverable. The key is the
# root of Vault's encryption hierarchy. Treat its lifecycle with the same
# care as a CA private key.

resource "aws_kms_key" "vault_unseal" {
  description = "Vault auto-unseal key — do not delete while Vault cluster is active"

  # enable_key_rotation = true:
  #   AWS rotates the underlying key material annually. Importantly, AWS keeps
  #   all previous key versions so existing ciphertext remains decryptable.
  #   This limits the blast radius of any single key version being compromised
  #   without requiring re-encryption of existing data.
  enable_key_rotation = true

  # deletion_window_in_days:
  #   AWS enforces a minimum of 7 days. During this window the key is disabled
  #   but not yet destroyed — you can cancel the deletion with
  #   `aws kms cancel-key-deletion`. After the window, deletion is irreversible.
  #   Set to 30 days in production to give time to catch accidental deletions.
  deletion_window_in_days = 7

  tags = {
    Project   = "vault-learning"
    ManagedBy = "terraform"
  }
}

resource "aws_kms_alias" "vault_unseal" {
  name          = var.vault_kms_key_alias
  target_key_id = aws_kms_key.vault_unseal.key_id
}

# ---------------------------------------------------------------------------
# IAM policy granting Vault the KMS permissions it needs for auto-unseal
# ---------------------------------------------------------------------------
# This policy is attached to the Vault IRSA role in irsa.tf.
#
# Why each action:
#   kms:Encrypt          — wrap the Vault master key before writing it to storage
#   kms:Decrypt          — unwrap the Vault master key at startup (unseal)
#   kms:DescribeKey      — verify the key exists and is enabled before using it
#   kms:GenerateDataKey  — used by the AWS Encryption SDK path; some Vault
#                          versions use this during seal migration

resource "aws_iam_policy" "vault_kms" {
  name        = "vault-kms-unseal"
  description = "Allows Vault to use the KMS auto-unseal key"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:DescribeKey",
          "kms:GenerateDataKey",
        ]
        Resource = aws_kms_key.vault_unseal.arn
      }
    ]
  })
}
