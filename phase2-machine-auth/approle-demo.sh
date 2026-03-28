#!/usr/bin/env bash
# ANSWER KEY — work through README Step 5 manually first.
# Demonstrates the full AppRole auth flow end-to-end:
#   enable approle -> write policy -> create role -> fetch role_id ->
#   generate secret_id -> login -> test allowed read -> test denied write

set -euo pipefail

# --- Environment ---
export VAULT_ADDR='http://127.0.0.1:8200'
export VAULT_TOKEN='root'

echo "==> Vault status"
vault status

# --- Step 1: Enable AppRole (idempotent) ---
echo ""
echo "==> Enabling AppRole auth method"
if vault auth list 2>/dev/null | grep -q '^approle/'; then
  echo "AppRole already enabled, skipping"
else
  vault auth enable approle
  echo "AppRole enabled"
fi

# --- Step 2: Write the policy ---
echo ""
echo "==> Writing policy: myapp-approle-reader"
vault policy write myapp-approle-reader terraform/approle-policy.hcl

echo ""
echo "==> Policy contents:"
vault policy read myapp-approle-reader

# --- Step 3: Create the AppRole role ---
echo ""
echo "==> Creating role: myapp-role"
vault write auth/approle/role/myapp-role \
  token_policies="myapp-approle-reader" \
  token_ttl=1h \
  token_max_ttl=4h

# --- Step 4: Fetch the role_id ---
echo ""
echo "==> Reading role_id"
ROLE_ID=$(vault read -field=role_id auth/approle/role/myapp-role/role-id)
echo "role_id: ${ROLE_ID}"

# --- Step 5: Generate a secret_id ---
echo ""
echo "==> Generating secret_id"
SECRET_ID=$(vault write -f -field=secret_id auth/approle/role/myapp-role/secret-id)
echo "secret_id: (captured, not printed)"

# --- Step 6: Login and capture the app token ---
echo ""
echo "==> Logging in with role_id + secret_id"
APP_TOKEN=$(vault write -field=token auth/approle/login \
  role_id="${ROLE_ID}" \
  secret_id="${SECRET_ID}")
echo "App token: (captured)"

echo ""
echo "==> Token metadata:"
VAULT_TOKEN="${APP_TOKEN}" vault token lookup self

# --- Step 7: Ensure test secret exists ---
echo ""
echo "==> Writing test secret as root"
vault kv put secret/myapp/creds username=app password=s3cr3t

# --- Step 8: Use the app token — allowed read ---
echo ""
echo "==> [SHOULD SUCCEED] Reading secret/myapp/creds with app token"
VAULT_TOKEN="${APP_TOKEN}" vault kv get secret/myapp/creds

# --- Step 9: Use the app token — denied write ---
echo ""
echo "==> [SHOULD FAIL] Writing secret/myapp/creds with app token"
if VAULT_TOKEN="${APP_TOKEN}" vault kv put secret/myapp/creds password=hacked 2>&1; then
  echo "ERROR: write should have been denied"
  exit 1
else
  echo "Denied as expected"
fi

# --- Step 10: Summary ---
echo ""
echo "==> Summary"
echo "  role_id:    ${ROLE_ID}"
echo "  secret_id:  consumed (single-use by default; generate a new one to authenticate again)"
TOKEN_TTL=$(VAULT_TOKEN="${APP_TOKEN}" vault token lookup -field=ttl self)
echo "  token TTL:  ${TOKEN_TTL}s"
echo ""
echo "AppRole demo complete."
