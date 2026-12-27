#!/usr/bin/env bash
# Metrics BDD/TDD acceptance suite (Bash 3.2 compatible)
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

RUNNER="teamwork-workflow/skill/scripts/metrics/runner.py"
FIX_DIR="tests/fixtures/metrics"

printf '=== 1/2 Running Python BDD/TDD unit & AST tests ===\n'
"$py_bin" -B -m unittest tests/metrics/test_metrics_runner.py -v

printf '=== 2/2 Running CLI smoke checks ===\n'
for pair in \
  "triage_misroute_rate:${FIX_DIR}/triage_pass.json:0" \
  "triage_misroute_rate:${FIX_DIR}/triage_fail_misroute.json:1" \
  "triage_misroute_rate:${FIX_DIR}/triage_fail_high_risk_downgrade.json:1" \
  "circuit_breaker_false_positive_rate:${FIX_DIR}/breaker_pass.json:0" \
  "circuit_breaker_false_positive_rate:${FIX_DIR}/breaker_fail.json:1" \
  "approval_queue_surface_rate:${FIX_DIR}/queue_pass.json:0" \
  "approval_queue_surface_rate:${FIX_DIR}/queue_fail.json:1" \
  "stale_conflict_detection_recall:${FIX_DIR}/memory_consolidate_stale_pass.json:0" \
  "draft_candidate_valid_rate:${FIX_DIR}/memory_consolidate_draft_pass.json:0"
do
  metric="${pair%%:*}"
  rest="${pair#*:}"
  fixture="${rest%%:*}"
  expected_rc="${rest#*:}"
  rc=0
  out=$("$py_bin" -B "$RUNNER" --metric "$metric" --fixture "$fixture") || rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    printf '[FAIL] %s (%s): expected exit %s, got %s, out=%s\n' \
      "$metric" "$fixture" "$expected_rc" "$rc" "$out" >&2
    exit 1
  fi
  printf '[PASS] %s (%s) -> exit %s\n' "$metric" "$fixture" "$rc"
done

printf '[PASS] tests/metrics/run.sh completed successfully\n'
