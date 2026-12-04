#!/usr/bin/env bash
# Repro for finding #1: the validator judge path (ExecPromptTemplate) does not
# run the GenVM text filters that the contract prompt path (ExecPrompt) runs.
#
# This is a static, zero-cost proof: it reads the shipped GenVM config scripts
# and shows that `filter_text` is called from ExecPrompt but never from
# ExecPromptTemplate. No LLM calls, no spend, no network.
#
# Usage:  repro-01-judge-path-filter-gap.sh [GENVM_CONFIG_DIR]
# Default dir is the released layout: .../opt/genvm/<ver>/config
set -euo pipefail

DIR="${1:-}"
if [ -z "$DIR" ]; then
  # try to locate a shipped config dir under common roots
  DIR="$(find / -type d -path '*/opt/genvm/*/config' 2>/dev/null | head -1 || true)"
fi
[ -n "$DIR" ] && [ -d "$DIR" ] || { echo "give the genvm config dir as \$1 (contains genvm-llm-default.lua)"; exit 2; }

echo "# genvm config dir: $DIR"
echo

for script in genvm-llm-default.lua genvm-llm-greybox.lua; do
  f="$DIR/$script"
  [ -f "$f" ] || { echo "skip (not present): $script"; continue; }
  echo "## $script"

  ep_start=$(grep -n '^function ExecPrompt(' "$f" | head -1 | cut -d: -f1 || true)
  et_start=$(grep -n '^function ExecPromptTemplate(' "$f" | head -1 | cut -d: -f1 || true)
  echo "   ExecPrompt         at line ${ep_start:-?}"
  echo "   ExecPromptTemplate at line ${et_start:-?}"

  # Count filter_text calls inside each function body (up to the next 'function' or 'end' at col 0).
  body_of () { # $1=start line -> prints the function body
    awk -v s="$1" 'NR>s && /^function /{exit} NR>=s{print}' "$f"
  }
  ep_filters=$(body_of "$ep_start" | grep -c 'filter_text' || true)
  et_filters=$(body_of "$et_start" | grep -c 'filter_text' || true)

  echo "   -> filter_text calls in ExecPrompt:         $ep_filters   (expect >=1: NFKC/RmZeroWidth/NormalizeWS)"
  echo "   -> filter_text calls in ExecPromptTemplate:  $et_filters   (observed 0: the judge path is NOT filtered)"
  if [ "$et_filters" = "0" ] && [ "$ep_filters" != "0" ]; then
    echo "   RESULT: CONFIRMED — contract prompt path is filtered, judge path is not."
  else
    echo "   RESULT: not reproduced in this build (filter_text found in the judge path, or absent everywhere)."
  fi
  echo
done

echo "## Also: lib-llm.lua escapes only 2 of 3 judge templates, and escape != filter"
LIB="$(find "$(dirname "$DIR")" -name lib-llm.lua 2>/dev/null | head -1 || true)"
if [ -n "$LIB" ] && [ -f "$LIB" ]; then
  echo "   $LIB"
  grep -nE 'Eq(Comparative|NonComparative(Validator|Leader))\s*=.*escape' "$LIB" || true
  echo "   (escape=false on EqNonComparativeLeader; escape_html stops tag-closing only,"
  echo "    it does not remove zero-width / bidi / unnormalized combining marks.)"
fi
