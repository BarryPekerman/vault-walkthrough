# ANSWER KEY — work through README Step 6.4 manually first.
# Creates the Vault policy that the AppRole token will carry.
# Reads the policy content from approle-policy.hcl — no duplication.

resource "vault_policy" "myapp_approle_reader" {
  name   = "myapp-approle-reader"
  policy = file("${path.module}/approle-policy.hcl")
}
