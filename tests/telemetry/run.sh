#!/usr/bin/env bash
# Routing telemetry pure-domain, read/write CLI, path-isolation & downgrade test suite (Bash 3.2 compatible)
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

printf '=== 1/8 Running telemetry pure-domain unit & AST tests ===\n'
"$py_bin" -B -m unittest discover -s tests/telemetry -p "test_domain.py" -v

printf '=== 2/8 Running telemetry validate/summarize CLI boundary tests ===\n'
"$py_bin" -B -m unittest discover -s tests/telemetry -p "test_summarize.py" -v

printf '=== 3/8 Running telemetry record-* write CLI tests ===\n'
"$py_bin" -B -m unittest discover -s tests/telemetry -p "test_record.py" -v

printf '=== 4/8 Running telemetry path-isolation & symlink tests ===\n'
"$py_bin" -B -m unittest discover -s tests/telemetry -p "test_path_isolation.py" -v

printf '=== 5/8 Running telemetry full route downgrade matrix tests ===\n'
"$py_bin" -B -m unittest discover -s tests/telemetry -p "test_downgrade.py" -v

printf '=== 6/8 Running l0-state-gate telemetry write & read CLI smoke checks ===\n'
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
TRIAGE_IN="${SCRATCH_TMP}/triage.json"
TRIAGE_HIGH_IN="${SCRATCH_TMP}/triage-high.json"
BREAKER_OK_IN="${SCRATCH_TMP}/breaker-ok.json"
BREAKER_TRIP_IN="${SCRATCH_TMP}/breaker-trip.json"

: > "$EMPTY_FILE"
printf '%s\n' '{"changed_files":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"risk_tags":[],"force_route":"mcts"}' > "$TRIAGE_IN"
printf '%s\n' '{"changed_files":2,"cross_module_edges":1,"similar_failure_count":0,"spec_ambiguity":0.2,"coverage_gap":0.1,"risk_tags":["security_boundary"]}' > "$TRIAGE_HIGH_IN"
printf '%s\n' '{"state":"closed","consecutive_failures":0,"outcome":"success"}' > "$BREAKER_OK_IN"
printf '%s\n' '{"state":"closed","consecutive_failures":2,"outcome":"failure","changed_files":["outside/secret.py"],"allowed_files":["teamwork-workflow/skill/scripts/"]}' > "$BREAKER_TRIP_IN"

run_expect "record_triage_upgrade" 0 record-triage --input "$TRIAGE_IN" --task-id "a..b" --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "record_triage_downgrade_rejected" 2 record-triage --input "$TRIAGE_HIGH_IN" --adopted-route "standard" --task-id "a..b" --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "record_breaker_closed" 0 record-breaker --input "$BREAKER_OK_IN" --task-id "a..b" --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "record_breaker_tripped" 1 record-breaker --input "$BREAKER_TRIP_IN" --task-id "a..b" --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "record_outcome_passed" 0 record-outcome --task-id "a..b" --result "passed" --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "validate_recorded_sample" 0 validate --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "summarize_recorded_sample_json" 0 summarize --json --allowed-root "$SCRATCH_TMP" --file "$SAMPLE_FILE"
run_expect "validate_empty" 0 validate --allowed-root "$SCRATCH_TMP" --file "$EMPTY_FILE"
run_expect "summarize_empty_json" 0 summarize --json --allowed-root "$SCRATCH_TMP" --file "$EMPTY_FILE"
run_expect "summarize_missing_unavailable" 0 summarize --json --allowed-root "$SCRATCH_TMP" --file "$MISSING_FILE"
run_expect "validate_missing_fail_closed" 2 validate --allowed-root "$SCRATCH_TMP" --file "$MISSING_FILE"
run_expect "tmp_path_rejected" 2 record-outcome --task-id "a..b" --result "passed" --allowed-root "$SCRATCH_TMP" --file "/tmp/forbidden.jsonl"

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

printf '=== 7/8 Running init-run.sh triage telemetry & path-isolation integration tests ===\n'
/bin/bash tests/telemetry/test_init_run.sh

printf '=== 8/8 Running pre-audit.sh breaker/outcome & four-state review-pack tests ===\n'
/bin/bash tests/telemetry/test_pre_audit.sh

printf '[PASS] tests/telemetry/run.sh completed successfully\n'
