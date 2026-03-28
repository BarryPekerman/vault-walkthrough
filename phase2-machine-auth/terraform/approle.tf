# ANSWER KEY — work through README Step 6.5 manually first.
# Enables the AppRole auth method and creates the myapp-role role.

resource "vault_auth_backend" "approle" {
  type = "approle"
}

resource "vault_approle_auth_backend_role" "myapp_role" {
  backend        = vault_auth_backend.approle.path
  role_name      = "myapp-role"
  token_policies = [vault_policy.myapp_approle_reader.name]

  # 1 hour in seconds
  token_ttl = 3600

  # 4 hours in seconds
  token_max_ttl = 14400
}
