#!/usr/bin/env bash
# Runs a CI command, keeps its full output in the job log, and on failure
# re-publishes the relevant error lines as GitHub annotations. Annotations are
# readable through the public API without signing in, unlike raw job logs.
# Usage: scripts/ci/run.sh "<step title>" <command> [args...]
set -uo pipefail
TITLE="$1"; shift
LOG="$(mktemp)"
"$@" 2>&1 | tee "$LOG"
STATUS=${PIPESTATUS[0]}
if [ "$STATUS" -ne 0 ]; then
  # Compiler errors, failing Swift Testing / XCTest cases, xcodebuild and xcodegen failures.
  grep -E "error:|✘|[Ff]ailed|FAILED|fatal|Error:|Fatal error|Assertion" "$LOG" \
    | grep -v "^\s*$" | awk '!seen[$0]++' | head -12 > "$LOG.errors" || true
  if [ ! -s "$LOG.errors" ]; then tail -12 "$LOG" > "$LOG.errors"; fi
  while IFS= read -r line; do
    msg=$(printf '%s' "$line" | sed -e 's/%/%25/g' | tr -d '\r')
    echo "::error title=${TITLE}::${msg:0:900}"
  done < "$LOG.errors"
fi
rm -f "$LOG" "$LOG.errors"
exit "$STATUS"
