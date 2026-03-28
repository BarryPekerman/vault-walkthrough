#!/usr/bin/env bash
# policy-demo.sh — Phase 1 Step 2: policies and tokens
# Prerequisite: vault server -dev -dev-root-token-id="root" running in another terminal

set -euo pipefail

export VAULT_ADDR='http://127.0.0.1:8200'
export VAULT_TOKEN='root'

# --- Setup: ensure the secret from demo.sh exists ---
echo "==> Writing test secret (as root)"
vault kv put secret/myapp/creds password=supersecret

# --- Step 1: Load the policy ---
echo ""
echo "==> Writing policy: myapp-read-only"
vault policy write myapp-read-only policy.hcl

echo ""
echo "==> Policy contents:"
vault policy read myapp-read-only

# --- Step 2: Create a token with that policy attached ---
echo ""
echo "==> Creating restricted token"
RESTRICTED_TOKEN=$(vault token create \
  -policy=myapp-read-only \
  -ttl=10m \
  -field=token)
echo "Token: ${RESTRICTED_TOKEN}"

# --- Step 3: Test what the restricted token can do ---
echo ""
echo "==> Switching to restricted token"
export VAULT_TOKEN="${RESTRICTED_TOKEN}"

echo ""
echo "==> [SHOULD SUCCEED] Reading secret/myapp/creds"
vault kv get secret/myapp/creds

echo ""
echo "==> [SHOULD FAIL] Writing to secret/myapp/creds"
if vault kv put secret/myapp/creds password=hacked 2>&1; then
  echo "ERROR: write should have been denied"
  exit 1
else
  echo "Denied as expected"
fi

echo ""
echo "==> [SHOULD FAIL] Reading a path outside the policy"
if vault kv get secret/otherapp/creds 2>&1; then
  echo "ERROR: read should have been denied"
  exit 1
else
  echo "Denied as expected"
fi

echo ""
echo "All policy checks passed."
