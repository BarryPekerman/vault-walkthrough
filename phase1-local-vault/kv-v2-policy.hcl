# Policy for KV v2 versioning demo.
# Grants full CRUD + patch on secret/myapp/*, plus access to the metadata,
# delete, undelete, and destroy sub-paths that KV v2 uses internally.

# Read and write secret data
path "secret/data/myapp/*" {
  capabilities = ["create", "read", "update", "patch", "delete"]
}

# Read version metadata (vault kv metadata get)
path "secret/metadata/myapp/*" {
  capabilities = ["read", "list"]
}

# Soft-delete a version (vault kv delete)
path "secret/delete/myapp/*" {
  capabilities = ["update"]
}

# Restore a soft-deleted version (vault kv undelete)
path "secret/undelete/myapp/*" {
  capabilities = ["update"]
}

# Permanently destroy a version (vault kv destroy)
path "secret/destroy/myapp/*" {
  capabilities = ["update"]
}
