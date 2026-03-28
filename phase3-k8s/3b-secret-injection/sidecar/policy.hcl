# ANSWER KEY — work through README manually first.

# This is the same policy that was attached to the myapp Kubernetes auth role in 3a.
# It is kept here so that the sidecar sub-directory is self-contained — you can
# re-apply it without having to look back at 3a.
#
# To load it:
#   vault policy write myapp-read-only policy.hcl

path "secret/data/myapp/*" {
  capabilities = ["read"]
}
