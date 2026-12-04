#!/usr/bin/env bash
# Repro for finding #2: the node's `genvm.llm` (and `genvm.web`) health condition
# is probed once at startup and never refreshed, so the node reports the LLM
# backend "healthy" indefinitely even after the configured model goes away.
#
# It reads the node ops /health endpoint and compares the `updated_at` of the
# LLM condition with that of a liveness condition that IS refreshed each cycle
# (chain.sync). A large gap is the bug. Read-only, no spend.
#
# Usage:  repro-02-genvm-llm-health-stale.sh [HEALTH_URL]
set -euo pipefail
URL="${1:-http://127.0.0.1:9153/health}"
HERE="$(cd "$(dirname "$0")" && pwd)"
curl -s --max-time 5 "$URL" | python3 -I "$HERE/_health_gap.py"
