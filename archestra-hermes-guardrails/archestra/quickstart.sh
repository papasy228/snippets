#!/usr/bin/env bash
#
# Companion quickstart: install Archestra and the session shim, then print the
# steps that connect an existing Hermes/NemoClaw agent to it.
#
# Prerequisites: kubectl, helm, an existing Hermes/NemoClaw agent.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCHESTRA_NS="${ARCHESTRA_NS:-archestra}"
AGENT_NS="${AGENT_NS:-agent-demo}"

gen() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -base64 32 | tr -d '\n'
  else
    head -c 32 /dev/urandom | base64 | tr -d '\n'
  fi
}

echo "==> namespaces"
kubectl create namespace "${ARCHESTRA_NS}" --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace "${AGENT_NS}" --dry-run=client -o yaml | kubectl apply -f -

echo "==> Archestra secrets"
kubectl -n "${ARCHESTRA_NS}" create secret generic archestra-platform-auth \
  --from-literal=ARCHESTRA_AUTH_SECRET="$(gen)" \
  --from-literal=ARCHESTRA_AUTH_SESSION_SECRET="$(gen)" \
  --from-literal=ARCHESTRA_SECRETS_ENCRYPTION_SECRET="$(gen)" \
  --from-literal=ARCHESTRA_OPENAPPA_OFFER_SIGNING_SECRET="$(gen)" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n "${ARCHESTRA_NS}" create secret generic archestra-platform-postgresql \
  --from-literal=postgres-password="$(gen)" \
  --from-literal=password="$(gen)" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "==> Archestra platform"
helm upgrade --install archestra-platform \
  oci://ghcr.io/archestra-ai/helm-charts/archestra-platform \
  --version 1.5.2 \
  --namespace "${ARCHESTRA_NS}" \
  -f "${ROOT}/values.yaml" \
  --wait

echo "==> session shim"
kubectl apply -k "${ROOT}/../shim"

cat <<EOF

Archestra and the session shim are installed.

Next:
  1. Reach the Archestra UI:
       kubectl -n ${ARCHESTRA_NS} port-forward svc/archestra-platform 3000:3000
       open http://localhost:3000
  2. In the UI, add the OpenRouter provider and create a virtual key.
  3. Put the virtual key in the agent namespace:
       kubectl -n ${AGENT_NS} create secret generic model-api-key \\
         --from-literal=api-key=<virtual-key>
  4. Point the existing Hermes/NemoClaw release at the shim by applying
     values/hermes-values.yaml, then restart the sandbox.
  5. Load policy/hermes-policy.toml in Archestra's Guardrails page. Start in
     Observe, then switch to Enforce when the trace looks right.
EOF
