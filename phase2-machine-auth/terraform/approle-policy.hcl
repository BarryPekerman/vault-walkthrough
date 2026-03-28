# ANSWER KEY — work through README Step 5.2 manually first.
# Grants read-only access to secrets under secret/myapp/.
# This mirrors phase1-local-vault/policy.hcl — AppRole attaches policies the same way
# vault token create -policy=... does. The auth method changes; the policy mechanism does not.

path "secret/data/myapp/*" {
  capabilities = ["read"]
}
