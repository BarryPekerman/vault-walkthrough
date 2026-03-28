#!/usr/bin/env bash
# ANSWER KEY — work through README manually first.
set -euo pipefail

# --- Start minikube if not already running ---
echo "==> Checking minikube status..."
if minikube status | grep -q "Running"; then
  echo "==> minikube already running, skipping start."
else
  echo "==> Starting minikube..."
  minikube start
fi

# --- Add HashiCorp Helm repo ---
echo "==> Adding HashiCorp Helm repo..."
helm repo add hashicorp https://helm.releases.hashicorp.com
helm repo update

# --- Install Vault via Helm ---
echo "==> Installing Vault via Helm (namespace: vault)..."
if helm status vault -n vault &>/dev/null; then
  echo "==> Vault Helm release already exists, skipping install."
else
  helm install vault hashicorp/vault \
    -n vault \
    --create-namespace \
    -f "$(dirname "$0")/vault-values.yaml"
fi

# --- Wait for the vault-0 pod to be running (not yet ready — not yet initialized) ---
echo "==> Waiting for vault-0 pod to reach Running phase..."
kubectl -n vault wait pod/vault-0 \
  --for=condition=Initialized \
  --timeout=120s

# Give the container a moment to fully start before we exec into it
sleep 5

# --- Initialize Vault ---
echo "==> Initializing Vault (1 key share, threshold 1)..."
INIT_OUTPUT=$(kubectl -n vault exec vault-0 -- vault operator init \
  -key-shares=1 \
  -key-threshold=1 \
  -format=json)

UNSEAL_KEY=$(echo "$INIT_OUTPUT" | grep -o '"unseal_keys_b64":\["[^"]*"' | grep -o '"[^"]*"$' | tr -d '"')
ROOT_TOKEN=$(echo "$INIT_OUTPUT" | grep -o '"root_token":"[^"]*"' | cut -d'"' -f4)

echo "==> Unseal key: $UNSEAL_KEY"
echo "==> Root token: $ROOT_TOKEN"
echo ""
echo "  WARNING: In production, never print unseal keys or root tokens to stdout."
echo "  Use PGP-encrypted shares or an auto-unseal backend (AWS KMS, GCP CKMS, etc.)."
echo ""

# --- Unseal Vault ---
echo "==> Unsealing Vault..."
kubectl -n vault exec vault-0 -- vault operator unseal "$UNSEAL_KEY"

# --- Wait for vault-0 to become ready (readiness probe passes once unsealed) ---
echo "==> Waiting for vault-0 to become ready..."
kubectl -n vault wait pod/vault-0 \
  --for=condition=Ready \
  --timeout=60s

# --- Port-forward in background ---
echo "==> Starting port-forward vault:8200 -> localhost:8200 in background..."
kubectl -n vault port-forward svc/vault 8200:8200 &
PF_PID=$!
# Give the port-forward a moment to establish
sleep 3

export VAULT_ADDR='http://127.0.0.1:8200'
export VAULT_TOKEN="$ROOT_TOKEN"

echo "==> VAULT_ADDR=$VAULT_ADDR"
echo "==> Verifying Vault is reachable..."
vault status

# --- Enable Kubernetes auth method ---
echo "==> Enabling Kubernetes auth method..."
if vault auth list | grep -q "kubernetes/"; then
  echo "==> Kubernetes auth method already enabled, skipping."
else
  vault auth enable kubernetes
fi

# --- Configure Kubernetes auth method ---
echo "==> Configuring Kubernetes auth method..."
K8S_HOST="https://$(kubectl get svc kubernetes -o jsonpath='{.spec.clusterIP}'):443"
echo "==> Kubernetes API host: $K8S_HOST"
vault write auth/kubernetes/config \
  kubernetes_host="$K8S_HOST"

# --- Seed a test secret ---
echo "==> Seeding secret at secret/myapp/creds..."
vault kv put secret/myapp/creds username=alice password=supersecret

# --- Write read-only policy ---
echo "==> Writing myapp-read-only policy..."
vault policy write myapp-read-only - <<'EOF'
path "secret/data/myapp/*" {
  capabilities = ["read"]
}
EOF

# --- Create Kubernetes auth role ---
echo "==> Writing Kubernetes auth role: myapp..."
vault write auth/kubernetes/role/myapp \
  bound_service_account_names=myapp-sa \
  bound_service_account_namespaces=default \
  policies=myapp-read-only \
  ttl=1h

# --- Create ServiceAccount ---
echo "==> Creating ServiceAccount myapp-sa in namespace default..."
if kubectl get serviceaccount myapp-sa &>/dev/null; then
  echo "==> ServiceAccount myapp-sa already exists, skipping."
else
  kubectl create serviceaccount myapp-sa
fi

# --- Summary ---
echo ""
echo "==> Setup complete. Summary of what was configured:"
echo ""
echo "  Vault address:        $VAULT_ADDR"
echo "  Vault root token:     $ROOT_TOKEN  (save this — you will need it for 3b/3c)"
echo "  Unseal key:           $UNSEAL_KEY  (save this — needed every time Vault restarts)"
echo ""
echo "  Secret seeded:        secret/myapp/creds  (username=alice, password=supersecret)"
echo "  Policy:               myapp-read-only  -> read secret/data/myapp/*"
echo "  K8s auth role:        myapp -> SA: myapp-sa, namespace: default, TTL: 1h"
echo "  ServiceAccount:       myapp-sa (namespace: default)"
echo ""
echo "  Port-forward PID:     $PF_PID  (kill it with: kill $PF_PID)"
echo ""
echo "  Next step: proceed to 3b-secret-injection or 3c-eso"
