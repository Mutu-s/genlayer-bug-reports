# The validator judge path does not run the GenVM text filters

**Component:** GenVM — LLM module config scripts (`genvm-llm-default.lua`, `genvm-llm-greybox.lua`) and `lib-llm.lua`
**Version observed:** genvm `v0.6.0-rc17` (node `v0.6.1`, network `clarke`); the same shape is present on `genvm-manager` `main`.
**Type:** consensus-integrity / input-sanitization inconsistency (security-adjacent)
**Severity:** medium — not remote code execution, but it weakens the equivalence-principle check that consensus depends on, and it is a silent asymmetry an operator cannot see.

## Summary

A GenVM node sanitizes the text a contract sends to `gl.nondet.exec_prompt(...)` — the
`ExecPrompt` entry point runs `filter_text` with `NFKC`, `RmZeroWidth`, `NormalizeWS`
before the model sees it. The **judge path** used by the equivalence principle
(`ExecPromptTemplate`, i.e. the `EqComparative` / `EqNonComparativeValidator` /
`EqNonComparativeLeader` templates that every validator runs to agree on a
non-deterministic result) **does not call `filter_text` at all**. So the exact same
untrusted bytes — a web page a leader fetched, or a leader's free-text answer — are
cleaned when a contract feeds them to a model, but pass through **unfiltered** when the
platform feeds them to the built-in judge during consensus.

The judge is the one place where cross-validator determinism matters most, and the
documented purpose of the filters ("normalize inputs across validators … can improve
consensus") is an argument *for* running them on the judge path, not against.

## Why `escape_html` does not cover this

`lib-llm.lua :: exec_prompt_template_transform` does HTML-escape template variables, but:

- only for two of the three templates — `escape = true` for `EqComparative` and
  `EqNonComparativeValidator`, but **`escape = false` for `EqNonComparativeLeader`**
  (`lib-llm.lua:266-268`); and
- `escape_html` only stops a value from closing the XML tags that wrap it. It does
  **not** remove zero-width characters (U+200B, U+200C/D, U+FEFF), bidi controls
  (U+202A-E, U+2066-9), or combining marks that NFKC would fold. Those are exactly what
  `RmZeroWidth` / `NFKC` exist to strip, and they reach the judge model unchanged.

So "the judge is HTML-escaped" is true but does not close this gap.

## Impact

- **Consensus robustness.** Two validators that normalize inputs differently (e.g. one
  pastes a page with a stray bidi/zero-width run) are more likely to diverge on a judge
  verdict than on a contract `exec_prompt` call that *was* normalized. The feature meant
  to "improve consensus" is absent from the path where disagreement triggers appeals.
- **Attack surface.** Invisible characters (zero-width, bidi, blank-interleave such as
  U+115F / U+2800) that the filters would remove on the contract path survive on the
  judge path. Combined with a model that follows injected text, this widens the
  grey-box surface of the equivalence check. (The model-following behavior itself is a
  separate, model-level concern; this report is only about the missing platform filter.)
- **Operator-invisible asymmetry.** Nothing in the config or logs tells an operator that
  the two prompt paths sanitize differently.

## Reproduction

Static, zero-cost, deterministic — reads the shipped scripts and shows `filter_text` is
called from `ExecPrompt` but never from `ExecPromptTemplate`:

```bash
repro/repro-01-judge-path-filter-gap.sh /path/to/opt/genvm/<ver>/config
```

Observed on `v0.6.0-rc17`:

```
## genvm-llm-default.lua
   ExecPrompt         at line 493
   ExecPromptTemplate at line 520
   -> filter_text calls in ExecPrompt:         1
   -> filter_text calls in ExecPromptTemplate:  0
   RESULT: CONFIRMED — contract prompt path is filtered, judge path is not.
## genvm-llm-greybox.lua  … same result (ExecPrompt 183 / ExecPromptTemplate 198)
```

Runtime confirmation (version-stamped) in
[`evidence/real-runtime-check.json`](evidence/real-runtime-check.json): against the real
`genvm-modules` binary, the stock script's **judge template path** sends tag characters
and zero-width characters to the model unchanged
(`stock_script_template.zero_width_reaches_model: true`), while its `ExecPrompt` path
cleans `a<ZWSP>b <tag>c` to `ab c` (`stock_script_prompt.sent: "ab c"`).

### Exact code pointers (`v0.6.0-rc17`)

- `config/genvm-llm-default.lua:501` — `ExecPrompt` calls `lib.rs.filter_text(args.prompt, {"NFKC","RmZeroWidth","NormalizeWS"})`.
- `config/genvm-llm-default.lua:520-531` — `ExecPromptTemplate` body: no `filter_text`.
- `config/genvm-llm-greybox.lua:187` vs `:198-204` — same asymmetry.
- `lib/genvm-lua/lib-llm.lua:262-313` — `exec_prompt_template_transform`; escape map at `:266-268` (`EqNonComparativeLeader` escape=false).

## Suggested fix

In `exec_prompt_template_transform` (or in each `ExecPromptTemplate`), run the same
`filter_text` recipe over every substituted scalar value before it is placed in the
template — i.e. filter the *values*, not the template's own system/wrapper text — so the
contract path and the judge path sanitize untrusted text identically. Keep the
HTML-escape, and extend `escape` to the leader template too. This is a small, local
change and does not alter the template wording or the consensus protocol.

Happy to open a PR if useful.
