# ANSWER KEY — write this file yourself before comparing.
# Grants read-only access to secrets under secret/myapp/.
# Used by the Kubernetes auth role in step 15 and carried forward into 3b.

path "secret/data/myapp/*" {
  capabilities = ["read"]
}
