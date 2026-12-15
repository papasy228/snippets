#!/usr/bin/env bash
#
# POC-only: make the sandboxed Hermes agent use the same model identifier the
# OpenShell inference route is configured for.
#
# Why this exists:
#   The NemoClaw managed image bakes
#     model.default: nvidia/nemotron-3-super-120b-a12b
#   into /sandbox/.hermes/config.yaml. The chart's agent.model.name configures
#   the OpenShell provider/route, not Hermes' own config. OpenShell rewrites the
#   outgoing model field to the route's model, but keeping Hermes' config in
#   sync avoids a mismatched model picker, context window and provider metadata.
#
#   The POC uses OpenRouter's Auto Router (openrouter/auto). Set MODEL to a
#   concrete slug to bypass the router.
#
# Run this after every sandbox creation/recreation. The sandbox filesystem is
# ephemeral, so the change does not survive a new sandbox.
#
# Usage:
#   ./set-hermes-model.sh
#   MODEL=openrouter/auto ./set-hermes-model.sh
#
set -euo pipefail

NAMESPACE="${NAMESPACE:-agent-demo}"
POD="${POD:-default--agent-demo-hermes}"
CONTAINER="${CONTAINER:-agent}"
HERMES_HOME="${HERMES_HOME:-/sandbox/.hermes}"
MODEL="${MODEL:-openrouter/auto}"

if ! kubectl -n "$NAMESPACE" get pod "$POD" >/dev/null 2>&1; then
  echo "sandbox pod $NAMESPACE/$POD not found; create it with the chart bootstrap Job first" >&2
  exit 1
fi

kubectl -n "$NAMESPACE" wait --for=condition=Ready "pod/$POD" --timeout=300s

run_hermes() {
  kubectl -n "$NAMESPACE" exec "$POD" -c "$CONTAINER" -- \
    su node -s /bin/sh -c "HOME=/sandbox HERMES_HOME=$HERMES_HOME /usr/local/bin/hermes $*"
}

echo "setting Hermes model to $MODEL"
run_hermes config set model.default "$MODEL"
run_hermes config set providers.custom.default_model "$MODEL"
run_hermes config set custom_providers.0.default_model "$MODEL"
# NemoClaw's own bookkeeping key; harmless if absent.
run_hermes config set _nemoclaw_upstream.model "$MODEL" 2>/dev/null || true

# The POC does not use voice/audio, and the image's venv (/opt/hermes/.venv)
# is root:root 0755 while Hermes runs as node. Lazy installs of edge-tts /
# faster-whisper therefore fail under uid 1000 and block the first agent build
# long enough to miss the UI's websocket/heartbeat deadlines. Prune the toolsets
# globally (agent.disabled_toolsets is applied last for every platform).
echo "disabling voice/audio toolsets (root-owned venv blocks lazy installs)"
kubectl -n "$NAMESPACE" exec "$POD" -c "$CONTAINER" -- \
  su node -s /bin/sh -c \
  'HOME=/sandbox HERMES_HOME=/sandbox/.hermes /usr/local/bin/hermes config set agent.disabled_toolsets "[\"audio\",\"tts\",\"stt\"]"'

echo "restarting the Hermes gateway"
# A normal `hermes gateway restart` inherits the OpenShell supervisor identity
# variables and is refused by Hermes' secret-boundary check. A clean
# environment is enough for the restart handshake.
kubectl -n "$NAMESPACE" exec "$POD" -c "$CONTAINER" -- \
  su node -s /bin/sh -c \
  'env -i HOME=/sandbox HERMES_HOME=/sandbox/.hermes PATH=/usr/local/bin:/usr/bin:/bin /usr/local/bin/hermes gateway restart'

echo
echo "current model config:"
kubectl -n "$NAMESPACE" exec "$POD" -c "$CONTAINER" -- \
  grep -nE '^_nemoclaw_upstream:|^  model:|^model:|default:|default_model:' "$HERMES_HOME/config.yaml" || true
