#!/usr/bin/env bash
# demo.sh — Vault local dev steps 3-6
# Prerequisite: vault server -dev -dev-root-token-id="root" running in another terminal

set -euo pipefail

# --- Step 3: Set environment variables ---
export VAULT_ADDR='http://127.0.0.1:8200'
export VAULT_TOKEN='root'

echo "==> Server status"
vault status

# --- Step 4: Verify KV secrets engine ---
echo ""
echo "==> Mounted secrets engines"
vault secrets list

# --- Step 5: Write the secret ---
echo ""
echo "==> Writing secret to secret/myapp/creds"
vault kv put secret/myapp/creds password=supersecret

# --- Step 6: Read it back ---
echo ""
echo "==> Full secret"
vault kv get secret/myapp/creds

echo ""
echo "==> Single field (password only)"
vault kv get -field=password secret/myapp/creds
