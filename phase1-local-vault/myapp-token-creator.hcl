# ANSWER KEY — write this file yourself before comparing.
# Extends myapp-read-only with the ability to create child tokens.
# Required for the parent-child revocation exercise in Step 8.

path "secret/data/myapp/*" {
  capabilities = ["read"]
}

# Allows this token to create child tokens.
# Without this, vault token create returns 403 — token creation is
# a privileged operation that must be explicitly granted.
path "auth/token/create" {
  capabilities = ["create", "update"]
}
