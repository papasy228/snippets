# Archestra quickstart

This is the shortest path from nothing to an Archestra LLM proxy that an
existing Hermes/NemoClaw agent can talk to through the session shim.

## 1. Install Archestra and the shim

```sh
./quickstart.sh
```

The script creates the `archestra` and `agent-demo` namespaces, generates the
Archestra auth and Postgres Secrets, installs the `archestra-platform` Helm
chart (1.5.2), and applies the shim from `../shim`.

## 2. Reach the UI

```sh
kubectl -n archestra port-forward svc/archestra-platform 3000:3000
# open http://localhost:3000
```

## 3. Add the model provider and a virtual key

In the Archestra UI:

1. Add an **OpenRouter** provider (base URL `https://openrouter.ai/api/v1`,
   your OpenRouter API key).
2. Create a **virtual key** for the Hermes agent.
3. Copy the virtual key into the agent namespace:

```sh
kubectl -n agent-demo create secret generic model-api-key \
  --from-literal=api-key=<virtual-key>
```

The OpenShell provider record uses that virtual key as its credential. The
credential stays in the gateway; the sandbox only sees the shim URL.

## 4. Point Hermes at the shim

Apply `../values/hermes-values.yaml` to the existing Hermes/NemoClaw release.
The important values are:

- `HERMES_TUI_PASS_SESSION_ID=1` so Hermes renders the session line;
- `agent.model.baseUrl` pointing at
  `http://appa-session-shim.agent-demo.svc.cluster.local:8080/v1/openrouter`;
- the `provider_shim` entry in `agent.policy.networkPolicies` so the sandbox
  supervisor can reach the shim;
- the NemoClaw/Cilium manifests in `../manifests/` if your cluster does not
  already allow the sandbox → shim path.

Restart the sandbox after the values change.

## 5. Load the policy

Open **Guardrails** in Archestra and load `../policy/hermes-policy.toml`, or
copy its tool rules into your policy. Start in **Observe**; the trace shows the
labels and decisions without blocking. Switch to **Enforce** when the policy
looks right.

## Verify

- The shim logs each forwarded request with `session_id`.
- Archestra's LLM Proxy trace shows the same session ID, the tool calls and
  the guardrail events.
- A model call with no session is refused by the shim with HTTP 400.
