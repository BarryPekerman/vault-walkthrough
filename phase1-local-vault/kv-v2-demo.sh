#!/usr/bin/env bash
# kv-v2-demo.sh — Phase 1 Step 4: KV v2 versioning, CAS, patch, soft-delete, destroy
#
# ANSWER KEY — work through phase1-local-vault/README.md Step 4 manually first.
# Run this only to verify your results or if you get stuck.
#
# Prerequisite: vault server -dev -dev-root-token-id="root" running in another terminal

set -euo pipefail

export VAULT_ADDR='http://127.0.0.1:8200'
export VAULT_TOKEN='root'

# --- Step 1: Write version 1 ---
echo "==> Writing version 1"
vault kv put secret/myapp/versioning-test username=alice password=v1

# --- Step 2: Write version 2 ---
echo ""
echo "==> Writing version 2 (overwrites v1)"
vault kv put secret/myapp/versioning-test username=alice password=v2

# --- Step 3: Read current version ---
echo ""
echo "==> Reading current version — note 'version: 2' in the metadata header"
vault kv get secret/myapp/versioning-test

# --- Step 4: Read a previous version explicitly ---
echo ""
echo "==> Reading version 1 explicitly"
vault kv get -version=1 secret/myapp/versioning-test

# --- Step 5: Inspect metadata (all versions) ---
echo ""
echo "==> Metadata — lists all versions with creation times and deletion status"
vault kv metadata get secret/myapp/versioning-test

# --- Step 6: Check-and-set (CAS) — succeeds ---
echo ""
echo "==> CAS write: -cas=2 succeeds because current version is 2"
vault kv put -cas=2 secret/myapp/versioning-test username=alice password=v3

# --- Step 7: Check-and-set (CAS) — fails ---
echo ""
echo "==> [SHOULD FAIL] CAS write: -cas=2 fails because current version is now 3"
if vault kv put -cas=2 secret/myapp/versioning-test username=alice password=bad 2>&1; then
  echo "ERROR: CAS conflict should have been rejected"
  exit 1
else
  echo "CAS conflict detected as expected — prevents lost-update races"
fi

# --- Step 8: Patch a single field ---
echo ""
echo "==> Patching only the 'password' field — 'username' must remain 'alice'"
vault kv patch secret/myapp/versioning-test password=patched

echo ""
echo "==> Reading after patch — username should still be 'alice'"
vault kv get secret/myapp/versioning-test

# --- Step 9: Soft-delete the current version ---
echo ""
echo "==> Soft-deleting current version (data gone, metadata retained)"
vault kv delete secret/myapp/versioning-test

echo ""
echo "==> Reading after soft-delete — shows deletion_time, data is absent"
vault kv get secret/myapp/versioning-test || true  # exits non-zero when deleted; that is expected

echo ""
echo "==> Metadata still shows all versions — soft-delete is not permanent"
vault kv metadata get secret/myapp/versioning-test

# --- Step 10: Undelete (restore a soft-deleted version) ---
echo ""
echo "==> Undeleting version 4 (the patched version)"
vault kv undelete -versions=4 secret/myapp/versioning-test

echo ""
echo "==> Reading after undelete — data is restored"
vault kv get secret/myapp/versioning-test

# --- Step 11: Permanently destroy a version ---
echo ""
echo "==> Destroying version 1 permanently — data and metadata for that version are gone"
vault kv destroy -versions=1 secret/myapp/versioning-test

echo ""
echo "==> Metadata after destroy — version 1 shows 'destroyed: true'"
vault kv metadata get secret/myapp/versioning-test

echo ""
echo "All KV v2 versioning checks passed."
# --- Concepts covered ---
# versions:     each kv put creates a new numbered version; old versions are kept by default
# -version:     read any past version by number
# metadata:     always retained even after soft-delete or destroy
# CAS:          -cas=N rejects the write if the current version is not N; prevents races
# patch:        merges new fields into the latest version instead of replacing all fields
# soft-delete:  vault kv delete — marks version deleted, data unreadable, recoverable
# undelete:     restores a soft-deleted version
# destroy:      permanent — data and that version's content are gone, metadata shows destroyed
# max_versions: configurable via metadata; limits how many versions are retained
