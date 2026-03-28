# ANSWER KEY — work through README manually first.

# Read-only policy for the myapp secret path.
# This is the same policy as phase1-local-vault/policy.hcl and 3b/sidecar/policy.hcl.
# It is kept here so that 3b/vso is self-contained — you can work through this
# sub-directory without needing to reference files from earlier phases.
#
# To load it:
#   vault policy write myapp-read-only policy.hcl

path "secret/data/myapp/*" {
  capabilities = ["read"]
}
