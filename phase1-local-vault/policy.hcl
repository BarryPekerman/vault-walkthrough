# Allows reading secrets under secret/myapp/ only.
# No write, delete, or access to any other path.

path "secret/data/myapp/*" {
  capabilities = ["read"]
}
