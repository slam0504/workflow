#!/usr/bin/env bash
# Verify 2A recommend-only invariant (never auto-executes abort) (Bash 3.2 compatible)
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
SCRATCH_TMP=".scratch/breaker_recommend_only"
SCRATCH_DEF=".scratch/circuit-breaker"

cleanup() {
  rm -rf "$SCRATCH_TMP" "$SCRATCH_DEF"
  if [ -d ".scratch" ] && [ -z "$(ls -A .scratch 2>/dev/null || true)" ]; then
    rmdir ".scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

mkdir -p "$SCRATCH_TMP"

verify_case() {
  local label="$1"
  local expected_rc="$2"
  local expected_action="$3"
  shift 3

  local rc=0
  local out=""
  out=$("$py_bin" -B "$BREAKER" "$@") || rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    printf '[FAIL] %s: expected exit %s, got %s, out=%s\n' "$label" "$expected_rc" "$rc" "$out" >&2
    exit 1
  fi

  "$py_bin" -B -c '
import json, sys
data = json.loads(sys.argv[1])
label = sys.argv[2]
expected_action = sys.argv[3]
actual_action = data.get("recommended_action")
assert data.get("executed_abort") is False, f"{label}: executed_abort must be False, got {data!r}"
assert actual_action == expected_action, (
    f"{label}: expected recommended_action={expected_action!r}, got {actual_action!r}"
)
' "$out" "$label" "$expected_action"

  printf '[PASS] %s -> exit=%s action=%s executed_abort=false\n' "$label" "$rc" "$expected_action"
}

verify_case "abort_replan_on_3_failures" 1 "abort_replan" --input "${FIX_DIR}/trip_3_failures.json" --trace-out "${SCRATCH_TMP}/t1.json"
verify_case "escalate_mcts_on_scope_traversal" 1 "escalate_mcts" --input "${FIX_DIR}/scope_traversal_bypass.json" --trace-out "${SCRATCH_TMP}/t2.json"
verify_case "escalate_mcts_on_half_open_fail" 1 "escalate_mcts" --input "${FIX_DIR}/half_open_fail.json" --trace-out "${SCRATCH_TMP}/t3.json"
verify_case "continue_on_reset" 0 "continue" --input "${FIX_DIR}/reset_after_success.json"
verify_case "continue_on_half_open_recover" 0 "continue" --input "${FIX_DIR}/half_open_recover.json"
verify_case "continue_on_batch_pass" 0 "continue" --batch "${FIX_DIR}/offline_benchmark_pass.json"

printf '[PASS] tests/breaker/test_recommend_only.sh verified 2A recommend-only invariant\n'
