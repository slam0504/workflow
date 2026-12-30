#!/usr/bin/env bash
# Integration tests for init-run.sh triage telemetry & backward compatibility (Bash 3.2 compatible)
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 1
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/../.." && pwd) || exit 1
cd "$REPO_ROOT" || exit 1

COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
if [[ -f "$COMMON_LIB" ]]; then
  # shellcheck source=../../lib/workflow-common.sh
  source "$COMMON_LIB"
  py_bin=$(wf_python_bin) || exit 1
else
  py_bin="python3"
fi

INIT_RUN="${REPO_ROOT}/teamwork-workflow/skill/scripts/init-run.sh"
CHECK_ARTIFACTS="${REPO_ROOT}/teamwork-workflow/skill/scripts/check-artifacts.sh"
STATE_GATE="${REPO_ROOT}/teamwork-workflow/skill/scripts/l0-state-gate.py"

SCRATCH_EXISTED=0
if [[ -d ".scratch" ]]; then
  SCRATCH_EXISTED=1
fi
mkdir -p ".scratch"
SCRATCH_TMP=$(mktemp -d ".scratch/init-run-test-XXXXXX")

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [[ "$SCRATCH_EXISTED" -eq 0 ]] && [[ -d ".scratch" ]] && [[ -z "$(ls -A .scratch 2>/dev/null || true)" ]]; then
    rmdir ".scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

PASS=0
FAIL=0

pass() {
  printf '[PASS] %s\n' "$1"
  PASS=$((PASS + 1))
}

fail() {
  printf '[FAIL] %s\n' "$1" >&2
  FAIL=$((FAIL + 1))
}

assert_file_exists() {
  local label="$1"
  local path="$2"
  if [[ -f "$path" ]]; then
    pass "$label"
  else
    fail "$label (missing file: $path)"
  fi
}

assert_not_exists() {
  local label="$1"
  local path="$2"
  if [[ ! -e "$path" ]]; then
    pass "$label"
  else
    fail "$label (unexpected file exists: $path)"
  fi
}

assert_nonzero_no_telemetry() {
  local label="$1"
  local run_dir="$2"
  shift 2
  local rc=0
  local out=""
  out=$(/bin/bash "$INIT_RUN" "$@" 2>&1) || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    fail "$label (expected non-zero exit, got 0; out=$out)"
  else
    pass "$label (exit $rc)"
  fi
  assert_not_exists "${label}: no routing-telemetry.jsonl" "${run_dir}/routing-telemetry.jsonl"
}

assert_exit_code_no_path() {
  local label="$1"
  local expected_rc="$2"
  local check_absent_path="$3"
  shift 3
  local rc=0
  local out=""
  out=$(/bin/bash "$INIT_RUN" "$@" 2>&1) || rc=$?
  if [[ "$rc" -eq "$expected_rc" ]]; then
    pass "$label (exit $rc)"
  else
    fail "$label (expected exit $expected_rc, got $rc; out=$out)"
  fi
  assert_not_exists "${label}: no side-effect at ${check_absent_path}" "$check_absent_path"
}

TARGET_REPO="${SCRATCH_TMP}/target-repo"
mkdir -p "$TARGET_REPO"

LOW_JSON="${SCRATCH_TMP}/triage-low.json"
HIGH_JSON="${SCRATCH_TMP}/triage-high.json"
CORRUPT_JSON="${SCRATCH_TMP}/triage-corrupt.json"
PROMPT_JSON="${SCRATCH_TMP}/triage-prompt.json"

printf '%s\n' '{"changed_files":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"risk_tags":[]}' > "$LOW_JSON"
printf '%s\n' '{"changed_files":2,"cross_module_edges":1,"similar_failure_count":0,"spec_ambiguity":0.2,"coverage_gap":0.1,"risk_tags":["security_boundary"]}' > "$HIGH_JSON"
printf '%s\n' '{corrupt' > "$CORRUPT_JSON"
printf '%s\n' '{"changed_files":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"risk_tags":[],"prompt":"secret prompt"}' > "$PROMPT_JSON"

# 1. Compliant: --triage-input only (defaults adopted_route to l0_route=mcts)
RUN_DEFAULT="${SCRATCH_TMP}/run-default"
rc=0
/bin/bash "$INIT_RUN" --triage-input "$HIGH_JSON" "$RUN_DEFAULT" "demo-default" "$TARGET_REPO" >/dev/null || rc=$?
if [[ "$rc" -eq 0 ]]; then
  pass "compliant --triage-input only exits 0"
else
  fail "compliant --triage-input only failed (exit $rc)"
fi
assert_file_exists "default: request.md exists" "${RUN_DEFAULT}/request.md"
assert_file_exists "default: progress.md exists" "${RUN_DEFAULT}/progress.md"
assert_file_exists "default: routing-telemetry.jsonl exists" "${RUN_DEFAULT}/routing-telemetry.jsonl"
if /bin/bash "$CHECK_ARTIFACTS" request "${RUN_DEFAULT}/request.md" >/dev/null 2>&1; then
  pass "default: check-artifacts request passes"
else
  fail "default: check-artifacts request failed"
fi
if "$py_bin" -B "$STATE_GATE" telemetry validate --allowed-root "$RUN_DEFAULT" --file "${RUN_DEFAULT}/routing-telemetry.jsonl" >/dev/null; then
  pass "default: telemetry validate passes"
else
  fail "default: telemetry validate failed"
fi
SUM_DEFAULT=$("$py_bin" -B "$STATE_GATE" telemetry summarize --json --allowed-root "$RUN_DEFAULT" --file "${RUN_DEFAULT}/routing-telemetry.jsonl")
if "$py_bin" -B -c '
import json, sys
s = json.loads(sys.argv[1])
assert s["state"] == "available", s
assert s["event_count"] == 1, s
assert s["task_count"] == 1, s
assert s["triage_count"] == 1, s
assert s["l0_route_distribution"] == {"fast": 0, "standard": 0, "mcts": 1}, s
assert s["adopted_route_distribution"] == {"fast": 0, "standard": 0, "mcts": 1}, s
assert s["downgrade_violations"] == 0, s
assert s["executed_abort_all_false"] is True, s
' "$SUM_DEFAULT"; then
  pass "default: summarize --json matches expected mcts distribution"
else
  fail "default: summarize --json mismatch: $SUM_DEFAULT"
fi

# 2. Compliant: --triage-input + --adopted-route (legal upgrade fast -> standard, space form)
RUN_UPGRADE="${SCRATCH_TMP}/run-upgrade"
rc=0
/bin/bash "$INIT_RUN" --triage-input "$LOW_JSON" --adopted-route "standard" "$RUN_UPGRADE" "demo-upgrade" "$TARGET_REPO" >/dev/null || rc=$?
if [[ "$rc" -eq 0 ]]; then
  pass "compliant --triage-input + --adopted-route upgrade exits 0"
else
  fail "compliant --triage-input + --adopted-route upgrade failed (exit $rc)"
fi
if "$py_bin" -B "$STATE_GATE" telemetry validate --allowed-root "$RUN_UPGRADE" --file "${RUN_UPGRADE}/routing-telemetry.jsonl" >/dev/null; then
  pass "upgrade: telemetry validate passes"
else
  fail "upgrade: telemetry validate failed"
fi
SUM_UPGRADE=$("$py_bin" -B "$STATE_GATE" telemetry summarize --json --allowed-root "$RUN_UPGRADE" --file "${RUN_UPGRADE}/routing-telemetry.jsonl")
if "$py_bin" -B -c '
import json, sys
s = json.loads(sys.argv[1])
assert s["state"] == "available", s
assert s["event_count"] == 1, s
assert s["l0_route_distribution"] == {"fast": 1, "standard": 0, "mcts": 0}, s
assert s["adopted_route_distribution"] == {"fast": 0, "standard": 1, "mcts": 0}, s
assert s["downgrade_violations"] == 0, s
' "$SUM_UPGRADE"; then
  pass "upgrade: summarize --json shows l0=fast, adopted=standard"
else
  fail "upgrade: summarize --json mismatch: $SUM_UPGRADE"
fi

# 3. Compliant: --opt=val syntax + symlinked init-run.sh invocation
SYM_BIN="${SCRATCH_TMP}/init-run-link.sh"
ln -s "$INIT_RUN" "$SYM_BIN"
RUN_EQ="${SCRATCH_TMP}/run-eq-symlink"
rc=0
/bin/bash "$SYM_BIN" "--triage-input=${LOW_JSON}" "--adopted-route=mcts" "$RUN_EQ" "demo-eq" "$TARGET_REPO" >/dev/null || rc=$?
if [[ "$rc" -eq 0 ]]; then
  pass "symlink + --opt=val form exits 0"
else
  fail "symlink + --opt=val form failed (exit $rc)"
fi
if "$py_bin" -B "$STATE_GATE" telemetry validate --allowed-root "$RUN_EQ" --file "${RUN_EQ}/routing-telemetry.jsonl" >/dev/null; then
  pass "symlink + --opt=val: telemetry validate passes"
else
  fail "symlink + --opt=val: telemetry validate failed"
fi

# 4. Option error boundaries: --adopted-route alone & missing option values
assert_nonzero_no_telemetry "adopted-route without triage-input rejected" "${SCRATCH_TMP}/run-no-triage" \
  --adopted-route standard "${SCRATCH_TMP}/run-no-triage" "bad-no-triage" "$TARGET_REPO"

assert_nonzero_no_telemetry "missing --triage-input value rejected" "${SCRATCH_TMP}/run-missing-val" \
  --triage-input

assert_nonzero_no_telemetry "empty --triage-input= rejected" "${SCRATCH_TMP}/run-empty-triage" \
  --triage-input= "${SCRATCH_TMP}/run-empty-triage" "bad-empty-triage" "$TARGET_REPO"

assert_nonzero_no_telemetry "empty --adopted-route= rejected" "${SCRATCH_TMP}/run-empty-route" \
  --triage-input "$LOW_JSON" --adopted-route= "${SCRATCH_TMP}/run-empty-route" "bad-empty-route" "$TARGET_REPO"

# 5. Rejected inputs: downgrade, corrupt JSON, non-whitelist prompt key, invalid topic, /tmp run-dir
assert_nonzero_no_telemetry "downgrade mcts->standard rejected" "${SCRATCH_TMP}/run-bad-downgrade" \
  --triage-input "$HIGH_JSON" --adopted-route standard "${SCRATCH_TMP}/run-bad-downgrade" "bad-downgrade" "$TARGET_REPO"

assert_nonzero_no_telemetry "corrupt JSON rejected" "${SCRATCH_TMP}/run-bad-corrupt" \
  --triage-input "$CORRUPT_JSON" "${SCRATCH_TMP}/run-bad-corrupt" "bad-corrupt" "$TARGET_REPO"

assert_nonzero_no_telemetry "forbidden prompt key rejected" "${SCRATCH_TMP}/run-bad-prompt" \
  --triage-input "$PROMPT_JSON" "${SCRATCH_TMP}/run-bad-prompt" "bad-prompt" "$TARGET_REPO"

assert_nonzero_no_telemetry "invalid topic traversal rejected" "${SCRATCH_TMP}/run-bad-topic" \
  --triage-input "$LOW_JSON" "${SCRATCH_TMP}/run-bad-topic" "../bad-topic" "$TARGET_REPO"

rc=0
/bin/bash "$INIT_RUN" --triage-input "$LOW_JSON" "/tmp/wfrt-forbidden-run" "bad-tmp" "$TARGET_REPO" >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]] && [[ ! -e "/tmp/wfrt-forbidden-run/routing-telemetry.jsonl" ]]; then
  pass "forbidden /tmp run-dir rejected without creating telemetry"
else
  fail "forbidden /tmp run-dir check failed (rc=$rc)"
fi

# 5b. Path isolation & zero-side-effect directory regression tests
OUTSIDE_TARGET="${SCRATCH_TMP}/outside_target"
mkdir -p "$OUTSIDE_TARGET"
LINK_PARENT="${SCRATCH_TMP}/link_parent"
ln -s "$OUTSIDE_TARGET" "$LINK_PARENT"

# 5b-1: Symlink parent must exit 2 and create zero directories inside outside_target
assert_exit_code_no_path "symlink parent rejected with zero directory side effect" 2 \
  "${OUTSIDE_TARGET}/nested" \
  --triage-input "$LOW_JSON" "${LINK_PARENT}/nested/subrun" "bad-symlink-parent" "$TARGET_REPO"

# 5b-2: Symlink run-dir itself (and trailing-slash variant) must exit 2 with zero telemetry/artifacts
assert_exit_code_no_path "symlink run-dir rejected without writing telemetry" 2 \
  "${OUTSIDE_TARGET}/routing-telemetry.jsonl" \
  --triage-input "$LOW_JSON" "$LINK_PARENT" "bad-symlink-rundir" "$TARGET_REPO"
assert_not_exists "symlink run-dir: no request.md" "${OUTSIDE_TARGET}/request.md"
assert_not_exists "symlink run-dir: no progress.md" "${OUTSIDE_TARGET}/progress.md"

assert_exit_code_no_path "symlink run-dir with trailing slash rejected without writing telemetry" 2 \
  "${OUTSIDE_TARGET}/routing-telemetry.jsonl" \
  --triage-input "$LOW_JSON" "${LINK_PARENT}/" "bad-symlink-rundir-slash" "$TARGET_REPO"

# 5b-3: Multi-level non-existent run-dir with downgrade or corrupt JSON must exit 2 and leave zero top-level directory
assert_exit_code_no_path "nested non-existent run-dir downgrade leaves zero top-level dir" 2 \
  "${SCRATCH_TMP}/no_side_effect_downgrade" \
  --triage-input "$HIGH_JSON" --adopted-route "standard" "${SCRATCH_TMP}/no_side_effect_downgrade/mid/leaf" "bad-nested-downgrade" "$TARGET_REPO"

assert_exit_code_no_path "nested non-existent run-dir corrupt JSON leaves zero top-level dir" 2 \
  "${SCRATCH_TMP}/no_side_effect_corrupt" \
  --triage-input "$CORRUPT_JSON" "${SCRATCH_TMP}/no_side_effect_corrupt/mid/leaf" "bad-nested-corrupt" "$TARGET_REPO"

# 5b-4: Multi-level non-existent run-dir with valid input succeeds and validates cleanly
RUN_NESTED_OK="${SCRATCH_TMP}/nested_ok/mid/leaf"
rc=0
/bin/bash "$INIT_RUN" --triage-input "$LOW_JSON" "$RUN_NESTED_OK" "demo-nested-ok" "$TARGET_REPO" >/dev/null || rc=$?
if [[ "$rc" -eq 0 ]]; then
  pass "nested non-existent run-dir with valid input exits 0"
else
  fail "nested non-existent run-dir with valid input failed (exit $rc)"
fi
assert_file_exists "nested ok: request.md exists" "${RUN_NESTED_OK}/request.md"
assert_file_exists "nested ok: progress.md exists" "${RUN_NESTED_OK}/progress.md"
assert_file_exists "nested ok: routing-telemetry.jsonl exists" "${RUN_NESTED_OK}/routing-telemetry.jsonl"
if /bin/bash "$CHECK_ARTIFACTS" request "${RUN_NESTED_OK}/request.md" >/dev/null 2>&1; then
  pass "nested ok: check-artifacts request passes"
else
  fail "nested ok: check-artifacts request failed"
fi
if "$py_bin" -B "$STATE_GATE" telemetry validate --allowed-root "$RUN_NESTED_OK" --file "${RUN_NESTED_OK}/routing-telemetry.jsonl" >/dev/null; then
  pass "nested ok: telemetry validate passes"
else
  fail "nested ok: telemetry validate failed"
fi
SUM_NESTED=$("$py_bin" -B "$STATE_GATE" telemetry summarize --json --allowed-root "$RUN_NESTED_OK" --file "${RUN_NESTED_OK}/routing-telemetry.jsonl")
if "$py_bin" -B -c '
import json, sys
s = json.loads(sys.argv[1])
assert s["state"] == "available", s
assert s["event_count"] == 1, s
assert s["task_count"] == 1, s
assert s["triage_count"] == 1, s
assert s["l0_route_distribution"] == {"fast": 1, "standard": 0, "mcts": 0}, s
assert s["adopted_route_distribution"] == {"fast": 1, "standard": 0, "mcts": 0}, s
assert s["downgrade_violations"] == 0, s
assert s["executed_abort_all_false"] is True, s
' "$SUM_NESTED"; then
  pass "nested ok: summarize --json matches expected fast distribution"
else
  fail "nested ok: summarize --json mismatch: $SUM_NESTED"
fi

# 6. Backward compatibility: no new flags (plain and --with-domain-review)
RUN_COMPAT_PLAIN="${SCRATCH_TMP}/run-compat-plain"
rc=0
/bin/bash "$INIT_RUN" "$RUN_COMPAT_PLAIN" "compat-plain" "$TARGET_REPO" >/dev/null || rc=$?
if [[ "$rc" -eq 0 ]]; then
  pass "backward compat plain exits 0"
else
  fail "backward compat plain failed (exit $rc)"
fi
assert_file_exists "compat plain: request.md exists" "${RUN_COMPAT_PLAIN}/request.md"
assert_file_exists "compat plain: progress.md exists" "${RUN_COMPAT_PLAIN}/progress.md"
assert_not_exists "compat plain: no routing-telemetry.jsonl" "${RUN_COMPAT_PLAIN}/routing-telemetry.jsonl"
if /bin/bash "$CHECK_ARTIFACTS" request "${RUN_COMPAT_PLAIN}/request.md" >/dev/null 2>&1; then
  pass "compat plain: check-artifacts request passes"
else
  fail "compat plain: check-artifacts request failed"
fi

RUN_COMPAT_DOMAIN="${SCRATCH_TMP}/run-compat-domain"
rc=0
/bin/bash "$INIT_RUN" --with-domain-review "$RUN_COMPAT_DOMAIN" "compat-domain" "$TARGET_REPO" >/dev/null || rc=$?
if [[ "$rc" -eq 0 ]]; then
  pass "backward compat --with-domain-review exits 0"
else
  fail "backward compat --with-domain-review failed (exit $rc)"
fi
assert_file_exists "compat domain: request.md exists" "${RUN_COMPAT_DOMAIN}/request.md"
assert_file_exists "compat domain: progress.md exists" "${RUN_COMPAT_DOMAIN}/progress.md"
assert_not_exists "compat domain: no routing-telemetry.jsonl" "${RUN_COMPAT_DOMAIN}/routing-telemetry.jsonl"
if grep -Fq "## 領域隱性前提與盲點確認" "${RUN_COMPAT_DOMAIN}/request.md"; then
  pass "compat domain: domain review section present"
else
  fail "compat domain: missing domain review section"
fi

printf 'Summary: %d passed, %d failed\n' "$PASS" "$FAIL"
if [[ "$FAIL" -ne 0 ]]; then
  exit 1
fi
exit 0
