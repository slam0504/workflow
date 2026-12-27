#!/usr/bin/env bash
# Triage BDD/TDD acceptance suite (Bash 3.2 compatible, no /tmp writes)
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 1
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/../.." && pwd) || exit 1
cd "$REPO_ROOT" || exit 1

COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
if [ -f "$COMMON_LIB" ]; then
  # shellcheck source=../../lib/workflow-common.sh
  source "$COMMON_LIB"
  py_bin=$(wf_python_bin) || exit 1
else
  py_bin="python3"
fi

TRIAGE_SCRIPT="teamwork-workflow/skill/scripts/l0-triage.py"
METRICS_RUNNER="teamwork-workflow/skill/scripts/metrics/runner.py"
FIX_DIR="tests/fixtures/triage"

printf '=== 1/3 Running Python BDD/TDD & AST tests ===\n'
"$py_bin" -B -m unittest tests/triage/test_triage.py -v

printf '=== 2/3 Running l0-triage batch CLI smoke checks ===\n'
for pair in \
  "${FIX_DIR}/benchmark_pass.json:0" \
  "${FIX_DIR}/benchmark_boundary_pass.json:0" \
  "${FIX_DIR}/benchmark_fail_misroute.json:1" \
  "${FIX_DIR}/benchmark_fail_downgrade.json:1" \
  "${FIX_DIR}/empty.json:1"
do
  fixture="${pair%%:*}"
  expected_rc="${pair#*:}"
  rc=0
  out=$("$py_bin" -B "$TRIAGE_SCRIPT" --batch "$fixture") || rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    printf '[FAIL] l0-triage --batch %s: expected exit %s, got %s, out=%s\n' \
      "$fixture" "$expected_rc" "$rc" "$out" >&2
    exit 1
  fi
  printf '[PASS] l0-triage --batch %s -> exit %s\n' "$fixture" "$rc"
done

printf '=== 3/3 Verifying M1 metrics/runner.py parity on benchmark_pass.json ===\n'
rc=0
m1_out=$("$py_bin" -B "$METRICS_RUNNER" --metric triage_misroute_rate --fixture "${FIX_DIR}/benchmark_pass.json") || rc=$?
if [ "$rc" -ne 0 ]; then
  printf '[FAIL] metrics/runner.py failed on benchmark_pass.json (exit %s): %s\n' "$rc" "$m1_out" >&2
  exit 1
fi
printf '[PASS] metrics/runner.py benchmark_pass.json -> exit 0: %s\n' "$m1_out"

printf '[PASS] tests/triage/run.sh completed successfully\n'
