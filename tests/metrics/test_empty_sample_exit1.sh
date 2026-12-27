#!/usr/bin/env bash
# Empty-sample fail-closed exit 1 verification across all 12 metrics (Bash 3.2 compatible)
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
EMPTY_FIXTURE="tests/fixtures/metrics/empty.json"

if [ ! -f "$RUNNER" ]; then
  printf '[FAIL] missing runner: %s\n' "$RUNNER" >&2
  exit 1
fi

if [ ! -f "$EMPTY_FIXTURE" ]; then
  printf '[FAIL] missing empty fixture: %s\n' "$EMPTY_FIXTURE" >&2
  exit 1
fi

metrics=(
  "triage_misroute_rate"
  "circuit_breaker_false_positive_rate"
  "approval_queue_surface_rate"
  "multi_corpus_rebuild_integrity"
  "stale_conflict_detection_recall"
  "draft_candidate_valid_rate"
  "ece_calibrated"
  "abstain_rate"
  "system1_calls_after_rollback"
  "shadow_obs_persistence_rate"
  "distill_bridge_schema_pass_rate"
  "split_zero_leakage"
)

for metric in "${metrics[@]}"; do
  rc=0
  out=$("$py_bin" -B "$RUNNER" --metric "$metric" --fixture "$EMPTY_FIXTURE") || rc=$?
  if [ "$rc" -ne 1 ]; then
    printf '[FAIL] %s on empty.json: expected exit 1, got %s, out=%s\n' \
      "$metric" "$rc" "$out" >&2
    exit 1
  fi
  case "$out" in
    *'"ok": false'*| *'"ok":false'*)
      ;;
    *)
      printf '[FAIL] %s on empty.json: expected ok=false in JSON, got %s\n' "$metric" "$out" >&2
      exit 1
      ;;
  esac
  printf '[PASS] %s empty sample -> fail-closed exit 1\n' "$metric"
done

printf '[PASS] all %d metrics failed closed (exit 1) on empty sample\n' "${#metrics[@]}"
