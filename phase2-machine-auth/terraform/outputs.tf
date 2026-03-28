# ANSWER KEY — work through README Step 6.6 manually first.
# Outputs the role_id so it can be retrieved after apply without
# needing to query Vault directly.

output "role_id" {
  description = "The AppRole role_id for myapp-role. Safe to store in config — it is not a secret."
  value       = vault_approle_auth_backend_role.myapp_role.role_id
}
