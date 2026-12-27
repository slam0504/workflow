#!/usr/bin/env bash
# Integration test suite for l0-state-gate triage/circuit-breaker wiring and pre-audit --fixture-only
# Bash 3.2 compatible; no /tmp writes; PYTHONDONTWRITEBYTECODE=1
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 1
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/../../.." && pwd) || exit 1
cd "$REPO_ROOT" || exit 1

COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
if [ -f "$COMMON_LIB" ]; then
  # shellcheck source=../../../lib/workflow-common.sh
  source "$COMMON_LIB"
  PY_BIN=$(wf_python_bin) || exit 1
else
  PY_BIN="python3"
fi

STATE_GATE="teamwork-workflow/skill/scripts/l0-state-gate.py"
PRE_AUDIT="teamwork-workflow/skill/scripts/pre-audit.sh"
TRIAGE_FIX_DIR="tests/fixtures/triage"
BREAKER_FIX_DIR="tests/fixtures/breaker"

mkdir -p ".scratch"
SCRATCH_TMP=$(mktemp -d ".scratch/triage-breaker-int-XXXXXX")

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [ -d ".scratch" ] && [ -z "$(ls -A .scratch 2>/dev/null || true)" ]; then
    rmdir ".scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

assert_cmd_rc() {
  local label="$1"
  local expected_rc="$2"
  shift 2
  local rc=0
  local out=""
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    printf '[FAIL] %s: expected exit %s, got %s\nOutput: %s\n' \
      "$label" "$expected_rc" "$rc" "$out" >&2
    exit 1
  fi
  printf '[PASS] %s -> exit %s\n' "$label" "$rc"
}

assert_json_check() {
  local label="$1"
  local expected_rc="$2"
  local py_expr="$3"
  shift 3
  local rc=0
  local out=""
  out=$("$@") || rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    printf '[FAIL] %s: expected exit %s, got %s\nStdout: %s\n' \
      "$label" "$expected_rc" "$rc" "$out" >&2
    exit 1
  fi
  if ! printf '%s' "$out" | "$PY_BIN" -B -c "import json, sys; data = json.loads(sys.stdin.read()); assert (${py_expr}), data" ; then
    printf '[FAIL] %s: JSON assertion failed (%s)\nStdout: %s\n' \
      "$label" "$py_expr" "$out" >&2
    exit 1
  fi
  printf '[PASS] %s -> exit %s (%s)\n' "$label" "$rc" "$py_expr"
}

printf '=== 1/4 Testing l0-state-gate.py triage wiring ===\n'
printf '{"task_id":"INT-LOW-1","changed_files":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.0,"coverage_gap":0.0,"risk_tags":[]}' \
  > "${SCRATCH_TMP}/triage_low.json"
printf '{"task_id":"INT-HIGH-1","changed_files":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.0,"coverage_gap":0.0,"risk_tags":["payment"]}' \
  > "${SCRATCH_TMP}/triage_high.json"

assert_json_check \
  "triage_low_fast" \
  0 \
  "data.get('ok') is True and data.get('route') == 'fast' and data.get('risk_level') == 'low'" \
  "$PY_BIN" -B "$STATE_GATE" triage --input "${SCRATCH_TMP}/triage_low.json"

assert_json_check \
  "triage_high_risk_no_downgrade" \
  0 \
  "data.get('ok') is True and data.get('risk_level') == 'high' and data.get('route') == 'mcts'" \
  "$PY_BIN" -B "$STATE_GATE" triage --input "${SCRATCH_TMP}/triage_high.json"

assert_json_check \
  "triage_illegal_downgrade_rejected" \
  2 \
  "data.get('ok') is False" \
  "$PY_BIN" -B "$STATE_GATE" triage --input "${SCRATCH_TMP}/triage_high.json" --force-route fast

assert_json_check \
  "triage_missing_input_arg_json_error" \
  2 \
  "data.get('gate') == 'l0-triage' and data.get('ok') is False and bool(data.get('reason'))" \
  "$PY_BIN" -B "$STATE_GATE" triage --input

assert_json_check \
  "triage_batch_benchmark_pass" \
  0 \
  "data.get('ok') is True" \
  "$PY_BIN" -B "$STATE_GATE" triage --batch "${TRIAGE_FIX_DIR}/benchmark_pass.json"

printf '=== 2/4 Testing l0-state-gate.py circuit-breaker wiring ===\n'
assert_json_check \
  "breaker_not_tripped" \
  0 \
  "data.get('ok') is True and data.get('should_trip') is False and data.get('executed_abort') is False" \
  "$PY_BIN" -B "$STATE_GATE" circuit-breaker --input "${BREAKER_FIX_DIR}/reset_after_success.json"

assert_json_check \
  "breaker_trip_3_failures" \
  1 \
  "data.get('ok') is False and data.get('should_trip') is True and data.get('executed_abort') is False and data.get('recommended_action') == 'abort_replan'" \
  "$PY_BIN" -B "$STATE_GATE" circuit-breaker --input "${BREAKER_FIX_DIR}/trip_3_failures.json" --trace-out "${SCRATCH_TMP}/trip_trace.json"

if [ ! -f "${SCRATCH_TMP}/trip_trace.json" ]; then
  printf '[FAIL] expected trace file in .scratch was not created\n' >&2
  exit 1
fi

assert_json_check \
  "breaker_tmp_trace_rejected" \
  2 \
  "data.get('ok') is False" \
  "$PY_BIN" -B "$STATE_GATE" circuit-breaker --input "${BREAKER_FIX_DIR}/trip_3_failures.json" --trace-out "/tmp/m4_forbidden_trace.json"

assert_json_check \
  "breaker_missing_input_arg_json_error" \
  2 \
  "data.get('gate') == 'l0-circuit-breaker' and data.get('ok') is False and bool(data.get('reasons'))" \
  "$PY_BIN" -B "$STATE_GATE" circuit-breaker --input

assert_json_check \
  "breaker_batch_benchmark_pass" \
  0 \
  "data.get('ok') is True and data.get('should_trip') is False" \
  "$PY_BIN" -B "$STATE_GATE" circuit-breaker --batch "${BREAKER_FIX_DIR}/offline_benchmark_pass.json"

printf '=== 3/4 Testing pre-audit.sh --fixture-only ===\n'
assert_cmd_rc \
  "pre_audit_fixture_only_pass" \
  0 \
  /bin/bash "$PRE_AUDIT" --fixture-only

mkdir -p "${SCRATCH_TMP}/empty_repo"
assert_cmd_rc \
  "pre_audit_fixture_only_missing_fixtures_exit_2" \
  2 \
  /bin/bash "$PRE_AUDIT" --fixture-only --workdir "${SCRATCH_TMP}/empty_repo"

printf '=== 4/4 Testing existing route-plan & pre-audit hard-block non-regression ===\n'
printf '%s\n' \
  '# Milestones' \
  '' \
  '### M1: Init' \
  '- 前置依賴：無' \
  '' \
  '### M2: Bad Dep' \
  '- 前置依賴：M1, invalid-dep-token' \
  > "${SCRATCH_TMP}/bad_dep_milestones.md"

assert_cmd_rc \
  "route_plan_rejects_non_id_dependency" \
  2 \
  "$PY_BIN" -B "$STATE_GATE" route-plan --milestones "${SCRATCH_TMP}/bad_dep_milestones.md"

# Isolated temp git repo inside .scratch to verify pre-audit.sh normal hard-block (exit 2)
ISOLATED_REPO="${SCRATCH_TMP}/repo"
mkdir -p "${ISOLATED_REPO}/src" "${ISOLATED_REPO}/config"
git -C "$ISOLATED_REPO" init -q
git -C "$ISOLATED_REPO" config user.name "Test User"
git -C "$ISOLATED_REPO" config user.email "test@example.com"
printf '#!/usr/bin/env bash\necho ok\n' > "${ISOLATED_REPO}/src/app.sh"
printf 'mode=prod\n' > "${ISOLATED_REPO}/config/prod.conf"
git -C "$ISOLATED_REPO" add .
git -C "$ISOLATED_REPO" commit -q -m "init"
printf 'mode=hacked\n' >> "${ISOLATED_REPO}/config/prod.conf"

printf '%s\n' \
  '# Milestones: M4 regression' \
  '' \
  '### M1: Core' \
  '- **目標**：Edit src/app.sh only' \
  '- **允許修改檔案**：`src/app.sh`' \
  '- **禁止修改檔案**：`config/prod.conf`' \
  '- **自動化驗收指令**：`echo verify-ok`' \
  > "${SCRATCH_TMP}/repo_milestones.md"

TMP_SUBDIR="${REPO_ROOT}/${SCRATCH_TMP}/preaudit-tmp"
mkdir -p "$TMP_SUBDIR"

assert_cmd_rc \
  "pre_audit_normal_hard_block_exit_2" \
  2 \
  env TMPDIR="$TMP_SUBDIR" /bin/bash "$PRE_AUDIT" \
    --workdir "$ISOLATED_REPO" \
    --milestones "${SCRATCH_TMP}/repo_milestones.md" \
    --milestone "M1" \
    --round "1" \
    --output "${SCRATCH_TMP}/review-pack.md" \
    --log-dir "${SCRATCH_TMP}/logs" \
    --verify-cmd "echo verify-ok"

REVIEW_PACK="${SCRATCH_TMP}/review-pack.md"
if [ ! -f "$REVIEW_PACK" ]; then
  printf '[FAIL] expected review-pack not created: %s\n' "$REVIEW_PACK" >&2
  exit 1
fi
if ! grep -q '\[硬阻塞:越界修改\].*config/prod.conf' "$REVIEW_PACK"; then
  printf '[FAIL] review-pack missing out-of-scope hard-block message for config/prod.conf\n' >&2
  exit 1
fi
if ! grep -q '驗收指令：已跳過（前置檢查未通過）' "$REVIEW_PACK"; then
  printf '[FAIL] review-pack did not record skipped verify command\n' >&2
  exit 1
fi
if [ -e "${SCRATCH_TMP}/logs/m1-r1-verify.log" ]; then
  printf '[FAIL] verify log must not exist when pre-audit hard-blocks\n' >&2
  exit 1
fi
printf '[PASS] pre_audit_normal_hard_block_details (out-of-scope blocker + verify skipped)\n'

printf '[PASS] tests/integration/triage_breaker/run.sh completed successfully\n'
