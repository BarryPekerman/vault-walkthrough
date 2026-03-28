#!/usr/bin/env bash
# ttl-lease-demo.sh — Phase 1 Step 3: token TTLs and lease management
#
# ANSWER KEY — work through phase1-local-vault/README.md Step 3 manually first.
# Run this only to verify your results or if you get stuck.
#
# Prerequisite: vault server -dev -dev-root-token-id="root" running in another terminal
#               policy-demo.sh must have been run first (creates myapp-read-only policy)

set -euo pipefail

export VAULT_ADDR='http://127.0.0.1:8200'
export VAULT_TOKEN='root'

# --- Step 1: Create a short-lived token ---
echo "==> Creating token with 2m TTL and myapp-read-only policy"
SHORT_TOKEN=$(vault token create \
  -policy=myapp-read-only \
  -ttl=2m \
  -field=token)
echo "Token: ${SHORT_TOKEN}"

# --- Step 2: Inspect the token ---
echo ""
echo "==> Token lookup — note expire_time, ttl, policies"
vault token lookup "${SHORT_TOKEN}"

# --- Step 3: Renew the token (resets TTL back to the original value) ---
echo ""
echo "==> Renewing token (resets TTL to original 2m)"
vault token renew "${SHORT_TOKEN}"

# --- Step 4: Renew with an explicit increment ---
echo ""
echo "==> Renewing with -increment=3m (adds 3 minutes to current TTL)"
vault token renew -increment=3m "${SHORT_TOKEN}"

echo ""
echo "==> Token lookup after increment — ttl should be ~3m"
vault token lookup "${SHORT_TOKEN}"

# --- Step 5: Revoke the token immediately ---
echo ""
echo "==> Revoking token"
vault token revoke "${SHORT_TOKEN}"

# --- Step 6: Confirm the token is dead ---
echo ""
echo "==> [SHOULD FAIL] Looking up revoked token"
if VAULT_TOKEN="${SHORT_TOKEN}" vault token lookup self 2>&1; then
  echo "ERROR: revoked token should have been rejected"
  exit 1
else
  echo "Token correctly rejected — revocation is immediate and irreversible"
fi

# --- Step 7: Demonstrate parent-child revocation ---
echo ""
echo "==> Creating a parent token with 5m TTL"
PARENT_TOKEN=$(vault token create \
  -policy=myapp-read-only \
  -ttl=5m \
  -field=token)

echo "==> Creating a child token under the parent"
CHILD_TOKEN=$(VAULT_TOKEN="${PARENT_TOKEN}" vault token create \
  -policy=myapp-read-only \
  -ttl=5m \
  -field=token)
echo "Parent: ${PARENT_TOKEN}"
echo "Child:  ${CHILD_TOKEN}"

echo ""
echo "==> Revoking parent token"
vault token revoke "${PARENT_TOKEN}"

echo ""
echo "==> [SHOULD FAIL] Looking up child token — child is revoked with parent"
if VAULT_TOKEN="${CHILD_TOKEN}" vault token lookup self 2>&1; then
  echo "ERROR: child token should have been revoked with its parent"
  exit 1
else
  echo "Child token correctly rejected — token trees are revoked together"
fi

echo ""
echo "All TTL and lease checks passed."
# --- Concepts covered ---
# renew (no flag):    resets TTL back to the token's original creation TTL
# renew -increment:   sets TTL to the given duration from now (capped by max_ttl)
# revoke:             immediate, irreversible; cascades to all child tokens
# token hierarchy:    tokens created by a token become its children;
#                     revoking a parent revokes the entire subtree
