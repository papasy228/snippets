# Archestra + OpenAPPA guardrails for a Hermes agent

Companion snippets for the post **[Enterprise Guardrails for AI Agents: Deterministic Data-Flow Control with Archestra and OpenAPPA](https://papasy.me/posts/enterprise-guardrails-ai-agents/)**.

The post describes the layers; this folder is the deployable version:

```text
shim/         session shim: copies Hermes' session into X-Appa-Session-ID
policy/       focused Hermes/OpenAPPA policy for the guardrails
manifests/    Cilium L3/L4 policy for the sandbox and the shim
values/       Hermes/NemoClaw values: model route + NemoClaw L7 policy
archestra/    quickstart: install Archestra and the shim
scripts/      small helpers for an existing Hermes sandbox
```

All names are placeholders (`agent-demo`, `example.com`, `OpenRouter`). No
secrets are included.

## The layers

```text
Hermes dashboard / TUI
  -> OpenShell supervisor inside the sandbox
  -> https://inference.local/v1
  -> appa-session-shim        (adds X-Appa-Session-ID)
  -> Archestra LLM proxy
  -> OpenAPPA policy          (trust / audience / rules)
  -> OpenRouter -> model
```

- **Cilium** (`manifests/network-policy.yaml`) is the L3/L4 boundary: DNS,
  gateway and shim only, default-deny egress.
- **OpenShell + NemoClaw** (`values/hermes-values.yaml`) is the L7 boundary:
  endpoint and binary allow-lists enforced by the supervisor.
- **The shim** (`shim/`) is the identity bridge: OpenShell strips caller
  headers, so the session comes from the Hermes system prompt, and a call
  without a session is refused.
- **Archestra + OpenAPPA** (`policy/`) is the data-flow boundary: reading
  narrows the session's audience, and a tool rule decides whether a call may
  move the data.

## Quickstart

See [`archestra/README.md`](archestra/README.md). In short:

```sh
cd archestra
./quickstart.sh
```

Then in the Archestra UI:

1. Add the OpenRouter provider and create a virtual key.
2. Put the virtual key in the agent namespace as `model-api-key`.
3. Apply `values/hermes-values.yaml` to the existing Hermes/NemoClaw release
   and restart the sandbox.
4. Load `policy/hermes-policy.toml` in Guardrails; start in Observe.

## Notes

- The sandbox must be able to reach the shim. The Cilium policy in
  `manifests/` allows the sandbox → shim path; the OpenShell supervisor makes
  that connection from inside the sandbox pod, not the gateway.
- `scripts/set-hermes-model.sh` keeps the Hermes model config aligned with the
  OpenShell route and disables the toolsets that try to install packages into
  the image's read-only, root-owned venv.
- The guardrail policy runs before a tool call executes. Observe records the
  decision; Enforce denies it or asks for human approval.
