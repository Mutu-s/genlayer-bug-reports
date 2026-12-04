# The node reports `genvm.llm` healthy forever: the LLM/web backend is only probed at startup

**Component:** GenLayer node — health/ops endpoint (`/health`, conditions `genvm.llm`, `genvm.web`)
**Version observed:** node `v0.6.1`, genvm `v0.6.0-rc17`, network `clarke`
**Type:** monitoring / observability bug
**Severity:** medium — a validator can keep answering a stale "healthy" while its configured judge model is unreachable, with no signal to the operator.

## Summary

The node's ops `/health` endpoint exposes per-subsystem conditions. Liveness conditions
such as `chain.rpc`, `chain.sync`, `chain.websocket`, `consensus.*`, `node.disk` carry a
fresh `updated_at`/`last_ok` on every cycle. But `genvm.llm` and `genvm.web` are probed
**once, at process startup, and never refreshed.** Their `updated_at` stays frozen at the
start time, and the condition stays `healthy` indefinitely — even if the configured LLM
provider/model later returns 404/503 for the rest of the node's uptime.

An operator watching `/health` (or alerting on `status: healthy`) therefore gets no
warning when the backend that the equivalence-principle judge depends on goes away after
boot. The failure only surfaces when a transaction actually needs the model, or on the
next restart.

## Evidence (live, read-only)

From this node on 2026-12-04 (full snapshot in
[`evidence/live-health-genvm-llm-stale.json`](evidence/live-health-genvm-llm-stale.json),
operator identity redacted):

```
node status        : healthy
genvm.llm state    : healthy
chain.sync updated : 2026-12-04T05:23:39Z   (refreshed each cycle)
genvm.llm  updated : 2026-11-27T11:50:48Z   (frozen at startup)
genvm.web  updated : 2026-11-27T11:50:48Z   (frozen at startup)
gap (llm vs live)  : 161.5 h stale
```

`genvm.llm.last_ok == genvm.llm.since == genvm.llm.updated_at`, all equal to the boot
time ~6.7 days ago, while `chain.*` advanced to the current minute.

Independent corroboration: a side tool that reproduces the node's *effective* LLM chain
from its own config and compares each model with the provider's public model list found a
configured text-chain model (`qwen/qwen3-235b-a22b`, priority 2 of the default chain) no
longer listed by the provider, while `genvm.llm` still read `healthy`. (That tool's
own output labels the node condition stale: `node's own genvm.llm condition says
'healthy' but was last checked …(startup only)`.)

## Reproduction

```bash
repro/repro-02-genvm-llm-health-stale.sh [http://127.0.0.1:9153/health]
```

It reads `/health` and compares `genvm.llm.updated_at` against a liveness condition that
is refreshed each cycle (`chain.sync`); a gap of more than an hour reproduces the bug.
Read-only, no spend.

## Impact

- A single-provider validator (common) whose model is removed or rate-limited after boot
  shows `healthy` until restart; it may be re-derive/vote-failing on judge calls without
  the health surface reflecting it.
- Dashboards and alerts built on `/health` inherit a false negative for the two GenVM
  subsystems.

## Suggested fix

Re-probe `genvm.llm` and `genvm.web` on the same cadence as the liveness conditions (a
cheap reachability/model-list check, not a paid completion), and let the condition go
`degraded`/`unhealthy` with `occurrences`/`consecutive_failures` when the configured
model is no longer served. Even a periodic "config vs provider model list" check (no
token spend) would catch the most common case.
