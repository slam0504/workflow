#!/usr/bin/env bash
# Execute a command and scan stdout/stderr for Bash 3.2 quiet-errors (mirrors CI logic)
set -euo pipefail

if [ "$#" -lt 1 ]; then
  printf 'Usage: %s <command> [args...]\n' "$0" >&2
  exit 1
fi

quiet_pat='bad substitution|syntax error|unbound variable|command not found|invalid arithmetic operator'
label="$*"

tmp_base="${WORKFLOW_TEST_TMP:-$PWD}"
log_dir=$(mktemp -d "${tmp_base}/.tmp-scan-quiet.XXXXXX") || exit 1
cleanup() {
  rm -rf "$log_dir"
}
trap cleanup EXIT

out_log="${log_dir}/cmd.out"
err_log="${log_dir}/cmd.err"

rc=0
"$@" > "$out_log" 2> "$err_log" || rc=$?

cat "$out_log"
if [ -s "$err_log" ]; then
  cat "$err_log" >&2
fi

if [ "$rc" -ne 0 ]; then
  printf 'ERROR: %s failed (exit %d)\n' "$label" "$rc" >&2
  exit "$rc"
fi

if grep -iE "$quiet_pat" "$err_log" >/dev/null 2>&1; then
  printf 'ERROR: detected bash 3.2 quiet-error in stderr of %s\n' "$label" >&2
  grep -inE "$quiet_pat" "$err_log" >&2 || true
  exit 1
fi

if grep -vE '^(\[PASS\] |  PASS: )' "$out_log" | grep -iE "$quiet_pat" >/dev/null 2>&1; then
  printf 'ERROR: detected bash 3.2 quiet-error in stdout of %s\n' "$label" >&2
  grep -vE '^(\[PASS\] |  PASS: )' "$out_log" | grep -inE "$quiet_pat" >&2 || true
  exit 1
fi
