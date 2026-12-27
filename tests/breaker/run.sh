#!/usr/bin/env bash
# Circuit breaker BDD/TDD acceptance suite (Bash 3.2 compatible)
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

BREAKER="teamwork-workflow/skill/scripts/l0-circuit-breaker.py"
FIX_DIR="tests/fixtures/breaker"
mkdir -p ".scratch"
SCRATCH_TMP=$(mktemp -d ".scratch/circuit-breaker-run-XXXXXX")

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [ -d ".scratch" ] && [ -z "$(ls -A .scratch 2>/dev/null || true)" ]; then
    rmdir ".scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

printf '=== 1/2 Running Python BDD/TDD unit & AST tests ===\n'
"$py_bin" -B -m unittest tests/breaker/test_breaker.py -v

printf '=== 2/2 Running CLI smoke checks ===\n'
run_expect() {
  local label="$1"
  local expected_rc="$2"
  shift 2
  local rc=0
  local out=""
  out=$("$py_bin" -B "$BREAKER" "$@") || rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    printf '[FAIL] %s: expected exit %s, got %s, out=%s\n' "$label" "$expected_rc" "$rc" "$out" >&2
    exit 1
  fi
  printf '[PASS] %s -> exit %s\n' "$label" "$rc"
}

run_expect "trip_3_failures" 1 --input "${FIX_DIR}/trip_3_failures.json" --trace-out "${SCRATCH_TMP}/trip.json"
run_expect "reset_after_success" 0 --input "${FIX_DIR}/reset_after_success.json"
run_expect "thresholds_override_5" 0 --input "${FIX_DIR}/trip_3_failures.json" --thresholds "${FIX_DIR}/thresholds_override_5.json"
run_expect "scope_traversal_bypass" 1 --input "${FIX_DIR}/scope_traversal_bypass.json" --trace-out "${SCRATCH_TMP}/scope.json"
run_expect "scope_valid_normalized" 0 --input "${FIX_DIR}/scope_valid_normalized.json"
run_expect "trace_out_tmp_rejected" 2 --input "${FIX_DIR}/trip_3_failures.json" --trace-out "/tmp/breaker_forbidden_trace.json"
run_expect "offline_benchmark_pass" 0 --batch "${FIX_DIR}/offline_benchmark_pass.json"
run_expect "empty_batch_fail_closed" 1 --batch "${FIX_DIR}/empty_batch.json"
run_expect "missing_observation_thresholds_only" 1 --input "${FIX_DIR}/thresholds_override_2.json"

printf '{}' > "${SCRATCH_TMP}/empty_obj.json"
printf '{"events":[{}]}' > "${SCRATCH_TMP}/empty_ev.json"
printf '{"sequence_id":"SMK-SPACE","consecutive_failures":0,"changed_files":[" tests/breaker/a.py"],"allowed_files":["tests/breaker/**"]}' > "${SCRATCH_TMP}/leading_space.json"

run_expect "missing_observation_empty_obj" 1 --input "${SCRATCH_TMP}/empty_obj.json"
run_expect "missing_observation_empty_event" 1 --input "${SCRATCH_TMP}/empty_ev.json"
run_expect "leading_space_scope_rejected" 1 --input "${SCRATCH_TMP}/leading_space.json" --trace-out "${SCRATCH_TMP}/leading_space_trace.json"

printf '[PASS] tests/breaker/run.sh completed successfully\n'
