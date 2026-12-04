# GenLayer bug reports

Two reproducible findings on a live GenLayer validator (node `v0.6.1`, genvm
`v0.6.0-rc17`, network `clarke`), each with a zero-/low-cost repro and
version-stamped evidence. Both were confirmed on 2026-12-04 against the installed
release, not inferred from documentation.

| # | Finding | Component | Severity | Repro |
|---|---------|-----------|----------|-------|
| 1 | [The validator judge path does not run the GenVM text filters](finding-01-judge-path-filter-gap.md) — `ExecPrompt` filters untrusted text (NFKC/RmZeroWidth/NormalizeWS) but `ExecPromptTemplate` (the equivalence-principle judge) does not, so zero-width/bidi/unnormalized input reaches the judge model unchanged. | GenVM LLM scripts + `lib-llm.lua` | medium (consensus-integrity) | [`repro/repro-01-judge-path-filter-gap.sh`](repro/repro-01-judge-path-filter-gap.sh) — static, no spend |
| 2 | [The node reports `genvm.llm` healthy forever](finding-02-genvm-llm-health-startup-only.md) — the LLM/web backend condition is probed once at startup and never refreshed, so `/health` stays `healthy` after the configured model goes away. | GenLayer node `/health` | medium (observability) | [`repro/repro-02-genvm-llm-health-stale.sh`](repro/repro-02-genvm-llm-health-stale.sh) — read-only, no spend |

## Layout

```
finding-01-judge-path-filter-gap.md        full report, impact, fix
finding-02-genvm-llm-health-startup-only.md
repro/repro-01-judge-path-filter-gap.sh    static proof against shipped scripts
repro/repro-02-genvm-llm-health-stale.sh   live /health gap check
repro/_health_gap.py                        helper for repro-02
evidence/real-runtime-check.json            v0.6.0-rc17 runtime check (finding 1)
evidence/live-health-genvm-llm-stale.json   live /health snapshot (finding 2, redacted)
```

## Running the repros

```bash
# Finding 1 — point at the shipped genvm config dir (contains genvm-llm-default.lua)
repro/repro-01-judge-path-filter-gap.sh /path/to/opt/genvm/<ver>/config

# Finding 2 — point at the node ops health endpoint
repro/repro-02-genvm-llm-health-stale.sh http://127.0.0.1:9153/health
```

## Responsible disclosure

Finding 1 touches the consensus judge path. It is reported as a class of problem with a
code-level repro and a suggested fix, not as a weaponized exploit. If GenLayer would
prefer these filed privately first, say so and treat this repository as the private
write-up; the author can open issues or a PR on request.

## Where these came from

Both were discovered while building earlier validator contributions (grey-box analysis of
the judge path; a validator health/ops tool). This repo repackages them as standalone,
independently reproducible bug reports.

License: MIT.
