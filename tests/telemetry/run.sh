#!/usr/bin/env bash
# Routing telemetry pure-domain and read-only CLI test suite (Bash 3.2 compatible)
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

STATE_GATE="teamwork-workflow/skill/scripts/l0-state-gate.py"
SCRATCH_EXISTED=0
if [ -d ".scratch" ]; then
  SCRATCH_EXISTED=1
fi
mkdir -p ".scratch"
SCRATCH_TMP=$(mktemp -d ".scratch/telemetry-run-XXXXXX")

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [ "$SCRATCH_EXISTED" -eq 0 ] && [ -d ".scratch" ] && [ -z "$(ls -A .scratch 2>/dev/null || true)" ]; then
    rmdir ".scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

printf '=== 1/3 Running telemetry pure-domain unit & AST tests ===\n'
"$py_bin" -B -m unittest discover -s tests/telemetry -p "test_domain.py" -v

printf '=== 2/3 Running telemetry validate/summarize CLI boundary tests ===\n'
"$py_bin" -B -m unittest discover -s tests/telemetry -p "test_summarize.py" -v

printf '=== 3/3 Running l0-state-gate telemetry CLI smoke checks ===\n'
run_expect() {
  local label="$1"
  local expected_rc="$2"
  shift 2
  local rc=0
  local out=""
  out=$("$py_bin" -B "$STATE_GATE" telemetry "$@" 2>&1) || rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    printf '[FAIL] %s: expected exit %s, got %s, out=%s\n' \
      "$label" "$expected_rc" "$rc" "$out" >&2
    exit 1
  fi
  printf '[PASS] %s -> exit %s\n' "$label" "$rc"
}

SAMPLE_FILE="${SCRATCH_TMP}/sample.jsonl"
EMPTY_FILE="${SCRATCH_TMP}/empty.jsonl"
MISSING_FILE="${SCRATCH_TMP}/missing.jsonl"

printf '%s\n' \
  '{"schema":"routing-telemetry/1","event_type":"triage","task_id":"a..b","ts":"2026-12-30T12:00:00Z","features":{"changed_files_count":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"matched_risk_tags":["security_boundary"]},"score":0.85,"risk_level":"high","l0_route":"mcts","adopted_route":"mcts"}' \
  '{"schema":"routing-telemetry/1","event_type":"breaker","task_id":"a..b","ts":"2026-12-30T12:01:00Z","state":"closed","should_trip":false,"recommended_action":"continue","executed_abort":false,"consecutive_failures":0,"reason_codes":[]}' \
  '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"a..b","ts":"2026-12-30T12:02:00Z","result":"passed"}' \
  > "$SAMPLE_FILE"
: > "$EMPTY_FILE"

run_expect "validate_sample" 0 validate --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "summarize_sample_json" 0 summarize --json --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "validate_empty" 0 validate --allowed-root "$SCRATCH_TMP" --file "$EMPTY_FILE"
run_expect "summarize_empty_json" 0 summarize --json --allowed-root "$SCRATCH_TMP" --file "$EMPTY_FILE"
run_expect "summarize_missing_unavailable" 0 summarize --json --allowed-root "$SCRATCH_TMP" --file "$MISSING_FILE"
run_expect "validate_missing_fail_closed" 2 validate --allowed-root "$SCRATCH_TMP" --file "$MISSING_FILE"
run_expect "tmp_path_rejected" 2 validate --allowed-root "$SCRATCH_TMP" --file "/tmp/forbidden.jsonl"

PROBE_SUBCMD="/""Users/example/test"
bad_rc=0
bad_out=$("$py_bin" -B "$STATE_GATE" telemetry "$PROBE_SUBCMD" 2>&1) || bad_rc=$?
if [ "$bad_rc" -ne 2 ]; then
  printf '[FAIL] invalid_subcommand_no_leak: expected exit 2, got %s, out=%s\n' "$bad_rc" "$bad_out" >&2
  exit 1
fi
case "$bad_out" in
  *"Users/example"*)
    printf '[FAIL] invalid_subcommand_no_leak: leaked path in output: %s\n' "$bad_out" >&2
    exit 1
    ;;
esac
printf '[PASS] invalid_subcommand_no_leak -> exit %s\n' "$bad_rc"

printf '[PASS] tests/telemetry/run.sh completed successfully\n'
