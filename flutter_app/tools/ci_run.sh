#!/usr/bin/env bash
# Runs a command; on failure publishes the relevant output as one readable
# GitHub annotation (visible on the run page and via the checks API).
# usage: tools/ci_run.sh <label> <command...>
label="$1"; shift
out="$(mktemp)"
"$@" > "$out" 2>&1
code=$?
cat "$out"
if [ $code -ne 0 ]; then
  {
    grep -E "^\s*(error|warning)\s|Error:|error:|FAILED|Exception|e: |Could not|What went wrong|\[E\]" "$out" | head -60
    echo "--- tail ---"
    tail -n 25 "$out"
  } | tr -d '\r' | sed -e 's/%/%25/g' | awk '{printf "%s%%0A", $0}' > "$out.msg"
  echo "::error title=${label} failed::$(cat "$out.msg" | cut -c1-60000)"
fi
exit $code
