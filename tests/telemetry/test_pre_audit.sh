#!/usr/bin/env bash
# Routing telemetry pre-audit.sh breaker/outcome wiring & four-state review-pack test suite
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 1
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/../.." && pwd) || exit 1
cd "$REPO_ROOT" || exit 1

COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
if [ -f "$COMMON_LIB" ]; then
  # shellcheck source=../../lib/workflow-common.sh
  source "$COMMON_LIB"
  PY_BIN=$(wf_python_bin) || exit 1
else
  PY_BIN="python3"
fi

PRE_AUDIT="${REPO_ROOT}/teamwork-workflow/skill/scripts/pre-audit.sh"
CHECK_ARTIFACTS="${REPO_ROOT}/teamwork-workflow/skill/scripts/check-artifacts.sh"
STATE_GATE="${REPO_ROOT}/teamwork-workflow/skill/scripts/l0-state-gate.py"
BREAKER_TRACE_DIR="${REPO_ROOT}/.scratch/circuit-breaker"

SCRATCH_EXISTED=0
if [ -d "${REPO_ROOT}/.scratch" ]; then
  SCRATCH_EXISTED=1
fi
mkdir -p "${REPO_ROOT}/.scratch"
SCRATCH_TMP=$(mktemp -d "${REPO_ROOT}/.scratch/preaudit-telemetry-XXXXXX") || exit 1
TEST_TMPDIR="${SCRATCH_TMP}/tmp"
mkdir -p "$TEST_TMPDIR"

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [ "$SCRATCH_EXISTED" -eq 0 ] && [ -d "${REPO_ROOT}/.scratch" ] && [ -z "$(ls -A "${REPO_ROOT}/.scratch" 2>/dev/null || true)" ]; then
    rmdir "${REPO_ROOT}/.scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

PASS_COUNT=0

pass_msg() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf '[PASS] %s\n' "$1"
}

fail_msg() {
  printf '[FAIL] %s\n' "$1" >&2
  exit 1
}

assert_contains() {
  local label="$1"
  local haystack="$2"
  local needle="$3"
  if ! grep -Fq -- "$needle" <<< "$haystack"; then
    fail_msg "${label}: missing '${needle}'"
  fi
}

sha256_file() {
  "$PY_BIN" -B -c '
import hashlib, pathlib, sys
print(hashlib.sha256(pathlib.Path(sys.argv[1]).read_bytes()).hexdigest())
' "$1"
}

snapshot_dir() {
  "$PY_BIN" -B -c '
import hashlib, pathlib, sys
p = pathlib.Path(sys.argv[1])
if not p.exists():
    print("ABSENT")
else:
    for item in sorted(p.rglob("*")):
        rel = item.relative_to(p).as_posix()
        if item.is_file():
            h = hashlib.sha256(item.read_bytes()).hexdigest()
            print(f"F:{rel}:{h}")
        else:
            print(f"D:{rel}")
' "$1"
}

extract_section() {
  local rp_file="$1"
  local heading="$2"
  "$PY_BIN" -B -c '
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
heading = sys.argv[2]
lines = text.splitlines()
out = []
in_sec = False
for ln in lines:
    if ln.strip() == heading:
        in_sec = True
        out.append(ln)
        continue
    if in_sec:
        if ln.strip() == "<<<審查包結束>>>" or re.match(r"^#{2,3}\s+", ln):
            break
        out.append(ln)
if not out:
    raise SystemExit(1)
sys.stdout.write("\n".join(out) + "\n")
' "$rp_file" "$heading"
}

assert_check_artifacts() {
  local label="$1"
  local rp_file="$2"
  local rc=0 out=""
  out=$(/bin/bash "$CHECK_ARTIFACTS" review-pack "$rp_file" 2>&1) || rc=$?
  if [ "$rc" -ne 0 ]; then
    fail_msg "${label}: check-artifacts.sh review-pack exited ${rc}: ${out}"
  fi
}

assert_confirm_gate_clean() {
  local label="$1"
  local rp_file="$2"
  local prev_audit="$3"
  local rc=0 out=""
  out=$("$PY_BIN" -B "$STATE_GATE" confirm-gate \
    --round 3 \
    --review-pack "$rp_file" \
    --prev-audit "$prev_audit" \
    --confirm-scope "README.md" \
    --workdir "$SYNTH_REPO" \
    --user-authorized 2>&1) || rc=$?
  if [ "$rc" -ne 0 ]; then
    fail_msg "${label}: confirm-gate rejected clean review-pack (rc=${rc}): ${out}"
  fi
}

assert_section_order() {
  local label="$1"
  local rp_file="$2"
  if ! "$PY_BIN" -B -c '
import pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
i_pending = text.index("### 待審知識庫佇列")
i_tel = text.index("### 路由遙測")
i_flags = text.index("## 機械檢查紅旗")
i_end = text.index("<<<審查包結束>>>")
assert i_pending < i_tel < i_flags < i_end, (i_pending, i_tel, i_flags, i_end)
' "$rp_file"; then
    fail_msg "${label}: ### 路由遙測 section order invalid in ${rp_file}"
  fi
}

assert_no_path_leak() {
  local label="$1"
  local rp_file="$2"
  local hb_sec="" tel_sec="" combined=""
  hb_sec=$(extract_section "$rp_file" "### 硬阻塞判定") || fail_msg "${label}: missing ### 硬阻塞判定"
  tel_sec=$(extract_section "$rp_file" "### 路由遙測") || fail_msg "${label}: missing ### 路由遙測"
  combined="${hb_sec}
${tel_sec}"
  if ! printf '%s' "$combined" | "$PY_BIN" -B -c '
import sys
txt = sys.stdin.read()
for bad in ("/Users/", "/home/", "/tmp/", "/private/tmp/", sys.argv[1], sys.argv[2]):
    if bad and bad in txt:
        sys.stderr.write("leaked token: " + bad + "\n")
        raise SystemExit(1)
' "$SCRATCH_TMP" "$REPO_ROOT"; then
    fail_msg "${label}: detected local path leak in review-pack hard-block/telemetry section"
  fi
}

# Build synthetic git repo, milestones, and clean prev-audit fixture inside .scratch
SYNTH_REPO="${SCRATCH_TMP}/synth-repo"
mkdir -p "$SYNTH_REPO"
printf '# Synthetic Repo\n' > "${SYNTH_REPO}/README.md"
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SYNTH_REPO" init -q
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SYNTH_REPO" add README.md
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SYNTH_REPO" \
  -c user.name="Test User" -c user.email="test@example.local" commit -q -m "init"

MILESTONES="${SCRATCH_TMP}/milestones.md"
cat <<'EOF' > "$MILESTONES"
# Synthetic Milestones

### M1: Pre-audit Telemetry Verification
- **目標**：Verify pre-audit.sh routing telemetry integration
- **允許修改檔案**：`README.md`
EOF

CLEAN_PREV_AUDIT="${SCRATCH_TMP}/prev-audit.md"
cat <<'EOF' > "$CLEAN_PREV_AUDIT"
# Audit Report

## 1. 審查範圍與依據
- M1

## 2. 驗收標準逐項核對
- README.md:1 已核對

## 3. 問題清單
- [建議] README.md:1 補充說明

## 4. 未驗證項目與原因
- 無

審計結論：需修正
EOF

BRK_OK="${SCRATCH_TMP}/breaker-ok.json"
printf '%s\n' '{"state":"closed","consecutive_failures":0,"outcome":"success"}' > "$BRK_OK"

BRK_TRIP="${SCRATCH_TMP}/breaker-trip.json"
printf '%s\n' '{"state":"closed","consecutive_failures":3,"outcome":"failure"}' > "$BRK_TRIP"

BRK_BAD="${SCRATCH_TMP}/breaker-bad.json"
printf '%s\n' '{"unexpected_key":"secret","state":"closed"}' > "$BRK_BAD"

run_pre_audit() {
  TMPDIR="$TEST_TMPDIR" /bin/bash "$PRE_AUDIT" \
    --workdir "$SYNTH_REPO" \
    --milestones "$MILESTONES" \
    --milestone M1 \
    --round 1 \
    --verify-cmd "true" \
    "$@"
}

printf '=== 1/10 Omitted telemetry flags (unavailable, backward compat) ===\n'
RUN1="${SCRATCH_TMP}/run1"
mkdir -p "$RUN1"
RP1="${RUN1}/review-pack.md"
rc=0
run_pre_audit --output "$RP1" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case1: expected exit 0, got ${rc}"
assert_check_artifacts "case1" "$RP1"
assert_section_order "case1" "$RP1"
assert_confirm_gate_clean "case1" "$RP1" "$CLEAN_PREV_AUDIT"
sec1=$(extract_section "$RP1" "### 路由遙測")
assert_contains "case1" "$sec1" "- state: unavailable"
pass_msg "case1: omitted telemetry flags -> unavailable, exit 0, check-artifacts & confirm-gate clean"

printf '=== 2/10 Missing telemetry file (--opt=val, unavailable, no empty file created) ===\n'
RUN2="${SCRATCH_TMP}/run2"
mkdir -p "$RUN2"
RP2="${RUN2}/review-pack.md"
MISSING_TEL="${RUN2}/nonexistent.jsonl"
rc=0
run_pre_audit \
  --output "$RP2" \
  "--telemetry-file=${MISSING_TEL}" \
  "--telemetry-allowed-root=${RUN2}" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case2: expected exit 0, got ${rc}"
[ ! -e "$MISSING_TEL" ] || fail_msg "case2: must not create missing telemetry file"
assert_check_artifacts "case2" "$RP2"
assert_section_order "case2" "$RP2"
assert_confirm_gate_clean "case2" "$RP2" "$CLEAN_PREV_AUDIT"
sec2=$(extract_section "$RP2" "### 路由遙測")
assert_contains "case2" "$sec2" "- state: unavailable"
pass_msg "case2: nonexistent telemetry file -> unavailable, exit 0, file not created"

printf '=== 3/10 Empty telemetry file (zero state) ===\n'
RUN3="${SCRATCH_TMP}/run3"
mkdir -p "$RUN3"
RP3="${RUN3}/review-pack.md"
EMPTY_TEL="${RUN3}/empty.jsonl"
: > "$EMPTY_TEL"
rc=0
run_pre_audit \
  --output "$RP3" \
  --telemetry-file "$EMPTY_TEL" \
  --telemetry-allowed-root "$RUN3" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case3: expected exit 0, got ${rc}"
assert_check_artifacts "case3" "$RP3"
assert_section_order "case3" "$RP3"
assert_confirm_gate_clean "case3" "$RP3" "$CLEAN_PREV_AUDIT"
sec3=$(extract_section "$RP3" "### 路由遙測")
for expected_line in \
  "- state: zero" \
  "- event_count: 0" \
  "- task_count: 0" \
  "- triage_count: 0" \
  "- breaker_event_count: 0" \
  "- outcome_count: 0" \
  "- l0_route_distribution: fast=0, standard=0, mcts=0" \
  "- adopted_route_distribution: fast=0, standard=0, mcts=0" \
  "- breaker_recommend_count: 0" \
  "- downgrade_violations: 0" \
  "- executed_abort_all_false: true"
do
  assert_contains "case3" "$sec3" "$expected_line"
done
pass_msg "case3: empty telemetry file -> zero state with all zero counters, exit 0"

printf '=== 4/10 Valid file + untripped breaker (should_trip=false) ===\n'
RUN4="${SCRATCH_TMP}/run4"
mkdir -p "$RUN4"
RP4="${RUN4}/review-pack.md"
TEL4="${RUN4}/routing-telemetry.jsonl"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"triage","task_id":"T-closed-1","ts":"2026-12-30T12:00:00Z","features":{"changed_files_count":3,"cross_module_edges":1,"similar_failure_count":0,"spec_ambiguity":0.2,"coverage_gap":0.1,"matched_risk_tags":[]},"score":0.45,"risk_level":"medium","l0_route":"standard","adopted_route":"mcts"}' > "$TEL4"
trace_before=$(snapshot_dir "$BREAKER_TRACE_DIR")
rc=0
run_pre_audit \
  --output "$RP4" \
  --telemetry-file "$TEL4" \
  --telemetry-allowed-root "$RUN4" \
  --breaker-input "$BRK_OK" \
  --task-id "T-closed-1" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case4: expected exit 0, got ${rc}"
trace_after=$(snapshot_dir "$BREAKER_TRACE_DIR")
[ "$trace_before" = "$trace_after" ] || fail_msg "case4: unexpected .scratch/circuit-breaker trace side effect"
assert_check_artifacts "case4" "$RP4"
assert_section_order "case4" "$RP4"
assert_confirm_gate_clean "case4" "$RP4" "$CLEAN_PREV_AUDIT"
sec4=$(extract_section "$RP4" "### 路由遙測")
for expected_line in \
  "- state: available" \
  "- event_count: 2" \
  "- task_count: 1" \
  "- triage_count: 1" \
  "- breaker_event_count: 1" \
  "- outcome_count: 0" \
  "- l0_route_distribution: fast=0, standard=1, mcts=0" \
  "- adopted_route_distribution: fast=0, standard=0, mcts=1" \
  "- breaker_recommend_count: 0" \
  "- downgrade_violations: 0" \
  "- executed_abort_all_false: true"
do
  assert_contains "case4" "$sec4" "$expected_line"
done
pass_msg "case4: valid file + untripped breaker -> available, exit 0, zero trace side effect"

printf '=== 5/10 Valid file + tripped breaker (should_trip=true) + --record-outcome ===\n'
RUN5="${SCRATCH_TMP}/run5"
mkdir -p "$RUN5"
RP5="${RUN5}/review-pack.md"
TEL5="${RUN5}/routing-telemetry.jsonl"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"triage","task_id":"T-trip-1","ts":"2026-12-30T12:00:00Z","features":{"changed_files_count":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.0,"matched_risk_tags":[]},"score":0.1,"risk_level":"low","l0_route":"fast","adopted_route":"standard"}' > "$TEL5"
trace_before=$(snapshot_dir "$BREAKER_TRACE_DIR")
rc=0
run_pre_audit \
  --output "$RP5" \
  --telemetry-file "$TEL5" \
  --telemetry-allowed-root "$RUN5" \
  "--breaker-input=${BRK_TRIP}" \
  "--task-id=T-trip-1" \
  "--record-outcome=escalated" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case5: expected exit 0 even when breaker trips (2A recommend-only), got ${rc}"
trace_after=$(snapshot_dir "$BREAKER_TRACE_DIR")
[ "$trace_before" = "$trace_after" ] || fail_msg "case5: unexpected .scratch/circuit-breaker trace side effect"
assert_check_artifacts "case5" "$RP5"
assert_section_order "case5" "$RP5"
assert_confirm_gate_clean "case5" "$RP5" "$CLEAN_PREV_AUDIT"
sec5=$(extract_section "$RP5" "### 路由遙測")
sum5=$("$PY_BIN" -B "$STATE_GATE" telemetry summarize --json --allowed-root "$RUN5" --file "$TEL5")
if ! "$PY_BIN" -B -c '
import json, pathlib, sys
jsonl_lines = [ln for ln in pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").splitlines() if ln.strip()]
events = [json.loads(ln) for ln in jsonl_lines]
assert len(events) == 3, events
brk = [e for e in events if e["event_type"] == "breaker"]
out = [e for e in events if e["event_type"] == "outcome"]
assert len(brk) == 1 and brk[0]["should_trip"] is True and brk[0]["executed_abort"] is False, brk
assert len(out) == 1 and out[0]["result"] == "escalated", out
summary = json.loads(sys.argv[2])
sec = sys.argv[3]
expected = [
    "- state: " + str(summary["state"]),
    "- event_count: " + str(summary["event_count"]),
    "- task_count: " + str(summary["task_count"]),
    "- triage_count: " + str(summary["triage_count"]),
    "- breaker_event_count: " + str(summary["breaker_event_count"]),
    "- outcome_count: " + str(summary["outcome_count"]),
    "- l0_route_distribution: fast=1, standard=0, mcts=0",
    "- adopted_route_distribution: fast=0, standard=1, mcts=0",
    "- breaker_recommend_count: " + str(summary["breaker_recommend_count"]),
    "- downgrade_violations: " + str(summary["downgrade_violations"]),
    "- executed_abort_all_false: true",
]
for item in expected:
    assert item in sec, f"missing {item!r} in:\n{sec}"
assert summary["event_count"] == 3
assert summary["breaker_recommend_count"] == 1
' "$TEL5" "$sum5" "$sec5"; then
  fail_msg "case5: review-pack telemetry summary inconsistent with JSONL/summarize"
fi
pass_msg "case5: tripped breaker + outcome -> exit 0, zero trace side effect, exact JSONL parity"

printf '=== 6/10 Default allowed-root boundary when --telemetry-allowed-root is omitted ===\n'
RUN6="${SCRATCH_TMP}/run6"
mkdir -p "$RUN6"
RP6A="${RUN6}/review-pack-inside.md"
TEL6_INSIDE="${RUN6}/inside-default-scratch.jsonl"
rc=0
run_pre_audit \
  --output "$RP6A" \
  --telemetry-file "$TEL6_INSIDE" \
  --task-id "T-default-root" \
  --record-outcome "passed" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case6a: file inside default .scratch without --telemetry-allowed-root expected exit 0, got ${rc}"
assert_check_artifacts "case6a" "$RP6A"
sec6a=$(extract_section "$RP6A" "### 路由遙測")
assert_contains "case6a" "$sec6a" "- outcome_count: 1"

RP6B="${RUN6}/review-pack-outside.md"
OUTSIDE_TEL="${REPO_ROOT}/tests/telemetry/should-never-exist-outside-scratch.jsonl"
rc=0
run_pre_audit \
  --output "$RP6B" \
  --telemetry-file "$OUTSIDE_TEL" \
  --task-id "T-oob" \
  --record-outcome "passed" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case6b: file outside default .scratch without --telemetry-allowed-root must fail-closed exit 2, got ${rc}"
[ ! -e "$OUTSIDE_TEL" ] || fail_msg "case6b: out-of-bounds telemetry file must not be created"
assert_check_artifacts "case6b" "$RP6B"
assert_no_path_leak "case6b" "$RP6B"
pass_msg "case6: omitted --telemetry-allowed-root enforces default .scratch boundary (inside=0, outside=2)"

printf '=== 7/10 Fail-closed invalid telemetry targets (corrupt/dotdot/tmp/symlink/downgrade/abort/oversize/bad-breaker) ===\n'
RUN7="${SCRATCH_TMP}/run7"
mkdir -p "$RUN7"

CORRUPT_TEL="${RUN7}/corrupt.jsonl"
printf '{not-valid-json\n' > "$CORRUPT_TEL"
corrupt_sha_before=$(sha256_file "$CORRUPT_TEL")
RP7A="${RUN7}/rp-corrupt.md"
rc=0
run_pre_audit \
  --output "$RP7A" \
  --telemetry-file "$CORRUPT_TEL" \
  --telemetry-allowed-root "$RUN7" \
  --breaker-input "$BRK_OK" \
  --task-id "T-corrupt" \
  --record-outcome "passed" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case7a: corrupt jsonl expected exit 2, got ${rc}"
[ "$(sha256_file "$CORRUPT_TEL")" = "$corrupt_sha_before" ] || fail_msg "case7a: corrupt file was mutated"
assert_check_artifacts "case7a" "$RP7A"
assert_no_path_leak "case7a" "$RP7A"

RP7B="${RUN7}/rp-dotdot.md"
rc=0
run_pre_audit \
  --output "$RP7B" \
  --telemetry-file "${RUN7}/../escape-dotdot.jsonl" \
  --telemetry-allowed-root "$RUN7" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case7b: dotdot escape expected exit 2, got ${rc}"
[ ! -e "${SCRATCH_TMP}/escape-dotdot.jsonl" ] || fail_msg "case7b: escape-dotdot.jsonl created"
assert_check_artifacts "case7b" "$RP7B"
assert_no_path_leak "case7b" "$RP7B"

RP7C="${RUN7}/rp-tmp.md"
TMP_FORBIDDEN="/""tmp/preaudit-forbidden-telemetry.jsonl"
rc=0
run_pre_audit \
  --output "$RP7C" \
  --telemetry-file "$TMP_FORBIDDEN" \
  --telemetry-allowed-root "$RUN7" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case7c: tmp escape expected exit 2, got ${rc}"
assert_check_artifacts "case7c" "$RP7C"
assert_no_path_leak "case7c" "$RP7C"

VALID_TARGET="${RUN7}/valid-target.jsonl"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"T-sym","ts":"2026-12-30T12:00:00Z","result":"passed"}' > "$VALID_TARGET"
valid_target_sha=$(sha256_file "$VALID_TARGET")
SYMLINK_TEL="${RUN7}/symlink-tel.jsonl"
ln -s "$VALID_TARGET" "$SYMLINK_TEL"
RP7D="${RUN7}/rp-symlink.md"
rc=0
run_pre_audit \
  --output "$RP7D" \
  --telemetry-file "$SYMLINK_TEL" \
  --telemetry-allowed-root "$RUN7" \
  --task-id "T-sym" \
  --record-outcome "failed" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case7d: symlink telemetry expected exit 2, got ${rc}"
[ "$(sha256_file "$VALID_TARGET")" = "$valid_target_sha" ] || fail_msg "case7d: symlink target was mutated"
assert_check_artifacts "case7d" "$RP7D"
assert_no_path_leak "case7d" "$RP7D"

DOWNGRADE_TEL="${RUN7}/downgrade.jsonl"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"triage","task_id":"T-dg","ts":"2026-12-30T12:00:00Z","features":{"changed_files_count":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.0,"coverage_gap":0.0,"matched_risk_tags":[]},"score":0.8,"risk_level":"high","l0_route":"mcts","adopted_route":"fast"}' > "$DOWNGRADE_TEL"
dg_sha=$(sha256_file "$DOWNGRADE_TEL")
RP7E="${RUN7}/rp-downgrade.md"
rc=0
run_pre_audit \
  --output "$RP7E" \
  --telemetry-file "$DOWNGRADE_TEL" \
  --telemetry-allowed-root "$RUN7" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case7e: downgrade record expected exit 2, got ${rc}"
[ "$(sha256_file "$DOWNGRADE_TEL")" = "$dg_sha" ] || fail_msg "case7e: downgrade file mutated"
assert_check_artifacts "case7e" "$RP7E"
assert_no_path_leak "case7e" "$RP7E"

ABORT_TEL="${RUN7}/abort-true.jsonl"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"breaker","task_id":"T-ab","ts":"2026-12-30T12:00:00Z","state":"open","should_trip":true,"recommended_action":"escalate_mcts","executed_abort":true,"consecutive_failures":3,"reason_codes":["consecutive_failures_threshold_reached"]}' > "$ABORT_TEL"
ab_sha=$(sha256_file "$ABORT_TEL")
RP7F="${RUN7}/rp-abort.md"
rc=0
run_pre_audit \
  --output "$RP7F" \
  --telemetry-file "$ABORT_TEL" \
  --telemetry-allowed-root "$RUN7" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case7f: executed_abort=true expected exit 2, got ${rc}"
[ "$(sha256_file "$ABORT_TEL")" = "$ab_sha" ] || fail_msg "case7f: abort file mutated"
assert_check_artifacts "case7f" "$RP7F"
assert_no_path_leak "case7f" "$RP7F"

OVERSIZE_TEL="${RUN7}/oversize.jsonl"
"$PY_BIN" -B -c '
import pathlib, sys
line = "{\"schema\":\"routing-telemetry/1\",\"event_type\":\"outcome\",\"task_id\":\"T-big\",\"ts\":\"2026-12-30T12:00:00Z\",\"result\":\"passed\"}\n"
pathlib.Path(sys.argv[1]).write_text(line * 11000, encoding="utf-8")
' "$OVERSIZE_TEL"
RP7G="${RUN7}/rp-oversize.md"
rc=0
run_pre_audit \
  --output "$RP7G" \
  --telemetry-file "$OVERSIZE_TEL" \
  --telemetry-allowed-root "$RUN7" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case7g: oversize file expected exit 2, got ${rc}"
assert_check_artifacts "case7g" "$RP7G"
assert_no_path_leak "case7g" "$RP7G"
grep -Fq "file_too_large" "$RP7G" || fail_msg "case7g: expected file_too_large reason in review-pack"

RP7H="${RUN7}/rp-bad-breaker.md"
rc=0
run_pre_audit \
  --output "$RP7H" \
  --telemetry-file "$VALID_TARGET" \
  --telemetry-allowed-root "$RUN7" \
  --breaker-input "$BRK_BAD" \
  --task-id "T-bad-brk" \
  --record-outcome "passed" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case7h: invalid breaker input expected exit 2, got ${rc}"
[ "$(sha256_file "$VALID_TARGET")" = "$valid_target_sha" ] || fail_msg "case7h: target file mutated when breaker failed"
assert_check_artifacts "case7h" "$RP7H"
assert_no_path_leak "case7h" "$RP7H"
pass_msg "case7: all 8 fail-closed invalid telemetry cases exited 2 with zero mutation and zero path leak"

printf '=== 8/10 Invalid CLI flag values & combinations (fail-closed exit 2) ===\n'
RUN8="${SCRATCH_TMP}/run8"
mkdir -p "$RUN8"
RP8="${RUN8}/rp-invalid-args.md"
TEL8="${RUN8}/valid8.jsonl"
cp "$VALID_TARGET" "$TEL8"
tel8_sha=$(sha256_file "$TEL8")

expect_exit_2() {
  local label="$1"
  shift
  local rc=0
  run_pre_audit --output "$RP8" "$@" >/dev/null 2>&1 || rc=$?
  if [ "$rc" -ne 2 ]; then
    fail_msg "case8 (${label}): expected exit 2, got ${rc}"
  fi
}

expect_exit_2 "missing_telemetry_file_val" --telemetry-file
expect_exit_2 "empty_telemetry_file_eq" --telemetry-file=
expect_exit_2 "missing_allowed_root_val" --telemetry-allowed-root
expect_exit_2 "empty_allowed_root_eq" --telemetry-allowed-root=
expect_exit_2 "missing_breaker_input_val" --breaker-input
expect_exit_2 "empty_breaker_input_eq" --breaker-input=
expect_exit_2 "missing_task_id_val" --task-id
expect_exit_2 "empty_task_id_eq" --task-id=
expect_exit_2 "missing_record_outcome_val" --record-outcome
expect_exit_2 "empty_record_outcome_eq" --record-outcome=
expect_exit_2 "swallowed_next_flag" --telemetry-file --task-id "T1"
expect_exit_2 "allowed_root_without_file" --telemetry-allowed-root "$RUN8"
expect_exit_2 "breaker_without_file" --breaker-input "$BRK_OK" --task-id "T1"
expect_exit_2 "breaker_without_task_id" --telemetry-file "$TEL8" --telemetry-allowed-root "$RUN8" --breaker-input "$BRK_OK"
expect_exit_2 "outcome_without_file" --record-outcome "passed" --task-id "T1"
expect_exit_2 "outcome_without_task_id" --telemetry-file "$TEL8" --telemetry-allowed-root "$RUN8" --record-outcome "passed"
expect_exit_2 "invalid_outcome_enum" --telemetry-file "$TEL8" --telemetry-allowed-root "$RUN8" --breaker-input "$BRK_OK" --task-id "T1" --record-outcome "bogus"
[ "$(sha256_file "$TEL8")" = "$tel8_sha" ] || fail_msg "case8: telemetry file mutated on invalid CLI combo"
pass_msg "case8: all 17 invalid flag value & combination checks exited 2 with zero file mutation"

printf '=== 9/10 Internal probe degradation (unknown) & --fixture-only regression ===\n'
RUN9="${SCRATCH_TMP}/run9"
SIM_MISSING_DIR="${RUN9}/sim-missing"
SIM_EXIT3_DIR="${RUN9}/sim-exit3"
mkdir -p "$SIM_MISSING_DIR" "$SIM_EXIT3_DIR"
cp "$PRE_AUDIT" "${SIM_MISSING_DIR}/pre-audit.sh"
cp "$PRE_AUDIT" "${SIM_EXIT3_DIR}/pre-audit.sh"
cat <<'EOF' > "${SIM_EXIT3_DIR}/l0-state-gate.py"
#!/usr/bin/env python3
raise SystemExit(3)
EOF
chmod +x "${SIM_MISSING_DIR}/pre-audit.sh" "${SIM_EXIT3_DIR}/pre-audit.sh" "${SIM_EXIT3_DIR}/l0-state-gate.py"

RP9A="${RUN9}/rp-unknown-missing-gate.md"
rc=0
TMPDIR="$TEST_TMPDIR" /bin/bash "${SIM_MISSING_DIR}/pre-audit.sh" \
  --workdir "$SYNTH_REPO" \
  --milestones "$MILESTONES" \
  --milestone M1 \
  --round 1 \
  --verify-cmd "true" \
  --output "$RP9A" \
  --telemetry-file "$VALID_TARGET" \
  --telemetry-allowed-root "$RUN7" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case9a: missing_state_gate probe should degrade non-blocking exit 0, got ${rc}"
assert_check_artifacts "case9a" "$RP9A"
assert_confirm_gate_clean "case9a" "$RP9A" "$CLEAN_PREV_AUDIT"
sec9a=$(extract_section "$RP9A" "### 路由遙測")
assert_contains "case9a" "$sec9a" "- state: unknown (missing_state_gate)"

RP9B="${RUN9}/rp-unknown-exit3.md"
rc=0
TMPDIR="$TEST_TMPDIR" /bin/bash "${SIM_EXIT3_DIR}/pre-audit.sh" \
  --workdir "$SYNTH_REPO" \
  --milestones "$MILESTONES" \
  --milestone M1 \
  --round 1 \
  --verify-cmd "true" \
  --output "$RP9B" \
  --telemetry-file "$VALID_TARGET" \
  --telemetry-allowed-root "$RUN7" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case9b: probe_exit_3 should degrade non-blocking exit 0, got ${rc}"
assert_check_artifacts "case9b" "$RP9B"
assert_confirm_gate_clean "case9b" "$RP9B" "$CLEAN_PREV_AUDIT"
sec9b=$(extract_section "$RP9B" "### 路由遙測")
assert_contains "case9b" "$sec9b" "- state: unknown (probe_exit_3)"

# Existing hard block must NOT be overwritten when telemetry probe degrades to unknown
RP9C="${RUN9}/rp-unknown-preserves-hardblock.md"
rc=0
TMPDIR="$TEST_TMPDIR" /bin/bash "${SIM_EXIT3_DIR}/pre-audit.sh" \
  --workdir "$SYNTH_REPO" \
  --milestones "$MILESTONES" \
  --milestone M1 \
  --round 1 \
  --verify-cmd "false" \
  --output "$RP9C" \
  --telemetry-file "$VALID_TARGET" \
  --telemetry-allowed-root "$RUN7" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case9c: hard block must be preserved (exit 2) when probe degrades, got ${rc}"
assert_check_artifacts "case9c" "$RP9C"

# Regression: pre-audit.sh --fixture-only
rc=0
/bin/bash "$PRE_AUDIT" --fixture-only >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case9d: --fixture-only expected exit 0, got ${rc}"

# Verify zero __pycache__ created
pycache_hits=$("$PY_BIN" -B -c '
import os
hits = []
for base in ("teamwork-workflow", "tests"):
    for root, dirs, _files in os.walk(base):
        if "__pycache__" in dirs:
            hits.append(os.path.join(root, "__pycache__"))
print("\n".join(hits))
')
[ -z "$pycache_hits" ] || fail_msg "case9e: unexpected __pycache__ directories: ${pycache_hits}"

pass_msg "case9: internal probe unknown degradation, hard-block preservation, --fixture-only, and zero __pycache__"

printf '=== 10/10 Reject --output / verify log overlapping --telemetry-file (B1 fail-closed) ===\n'
RUN10="${SCRATCH_TMP}/run10"
mkdir -p "$RUN10"
TEL10="${RUN10}/routing-telemetry.jsonl"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"triage","task_id":"T-b1-1","ts":"2026-12-30T12:00:00Z","features":{"changed_files_count":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.0,"matched_risk_tags":[]},"score":0.1,"risk_level":"low","l0_route":"fast","adopted_route":"standard"}' > "$TEL10"
tel10_sha=$(sha256_file "$TEL10")

assert_tel10_intact() {
  local label="$1"
  local expected_count="$2"
  local sum_json=""
  [ "$(sha256_file "$TEL10")" = "$tel10_sha" ] || fail_msg "${label}: TEL10 was mutated"
  sum_json=$("$PY_BIN" -B "$STATE_GATE" telemetry summarize --json --allowed-root "$RUN10" --file "$TEL10") || fail_msg "${label}: summarize failed"
  "$PY_BIN" -B -c '
import json, sys
data = json.loads(sys.argv[1])
assert data["state"] == "available", data
assert data["event_count"] == int(sys.argv[2]), data
' "$sum_json" "$expected_count" || fail_msg "${label}: unexpected summarize output: ${sum_json}"
}

# 10a: Direct same path
rc=0
err10a=$(run_pre_audit \
  --output "$TEL10" \
  --telemetry-file "$TEL10" \
  --telemetry-allowed-root "$RUN10" 2>&1) || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case10a: expected exit 2, got ${rc}"
assert_contains "case10a" "$err10a" "Error: --output must not overlap --telemetry-file"
assert_tel10_intact "case10a" 1

# 10b: Same path with write flags (--breaker-input + --record-outcome) must block BEFORE writing
rc=0
err10b=$(run_pre_audit \
  --output "$TEL10" \
  --telemetry-file "$TEL10" \
  --telemetry-allowed-root "$RUN10" \
  --breaker-input "$BRK_OK" \
  --task-id "T-b1-1" \
  --record-outcome "passed" 2>&1) || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case10b: expected exit 2, got ${rc}"
assert_contains "case10b" "$err10b" "Error: --output must not overlap --telemetry-file"
assert_tel10_intact "case10b" 1

# 10c: Non-canonical path, symlink alias, and hardlink alias
rc=0
run_pre_audit \
  --output "${RUN10}/./sub/../routing-telemetry.jsonl" \
  --telemetry-file "$TEL10" \
  --telemetry-allowed-root "$RUN10" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case10c_noncanon: expected exit 2, got ${rc}"
assert_tel10_intact "case10c_noncanon" 1

RP10_SYMLINK="${RUN10}/rp-link.md"
ln -s "$TEL10" "$RP10_SYMLINK"
rc=0
run_pre_audit \
  --output "$RP10_SYMLINK" \
  --telemetry-file "$TEL10" \
  --telemetry-allowed-root "$RUN10" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case10c_symlink: expected exit 2, got ${rc}"
[ -L "$RP10_SYMLINK" ] || fail_msg "case10c_symlink: symlink was replaced"
assert_tel10_intact "case10c_symlink" 1

RP10_HARDLINK="${RUN10}/rp-hardlink.md"
ln "$TEL10" "$RP10_HARDLINK"
rc=0
run_pre_audit \
  --output "$RP10_HARDLINK" \
  --telemetry-file "$TEL10" \
  --telemetry-allowed-root "$RUN10" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case10c_hardlink: expected exit 2, got ${rc}"
assert_tel10_intact "case10c_hardlink" 1

# 10d: Non-existent telemetry target + --breaker-input must not create the file
NEW_TEL10="${RUN10}/new-tel.jsonl"
[ ! -e "$NEW_TEL10" ] || fail_msg "case10d: fixture already exists"
rc=0
run_pre_audit \
  --output "$NEW_TEL10" \
  --telemetry-file "$NEW_TEL10" \
  --telemetry-allowed-root "$RUN10" \
  --breaker-input "$BRK_OK" \
  --task-id "T-b1-new" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case10d: expected exit 2, got ${rc}"
[ ! -e "$NEW_TEL10" ] || fail_msg "case10d: nonexistent telemetry file must not be created"

# 10e: VERIFY_LOG collision rejected (exit 2), while legitimate --log-dir "$RUN10" succeeds (exit 0)
mkdir -p "${RUN10}/logs"
VLOG_TEL10="${RUN10}/logs/m1-r1-verify.log"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"T-b1-vlog","ts":"2026-12-30T12:00:00Z","result":"passed"}' > "$VLOG_TEL10"
vlog_tel10_sha=$(sha256_file "$VLOG_TEL10")
RP10_VLOG_COLLIDE="${RUN10}/rp-vlog-collide.md"
rc=0
run_pre_audit \
  --output "$RP10_VLOG_COLLIDE" \
  --telemetry-file "$VLOG_TEL10" \
  --telemetry-allowed-root "$RUN10" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail_msg "case10e_collide: expected exit 2, got ${rc}"
[ "$(sha256_file "$VLOG_TEL10")" = "$vlog_tel10_sha" ] || fail_msg "case10e_collide: VLOG_TEL10 was mutated"
[ ! -e "$RP10_VLOG_COLLIDE" ] || fail_msg "case10e_collide: review-pack should not be created on early exit 2"

RP10_OK="${RUN10}/rp-ok.md"
rc=0
run_pre_audit \
  --output "$RP10_OK" \
  --log-dir "$RUN10" \
  --telemetry-file "$TEL10" \
  --telemetry-allowed-root "$RUN10" \
  --breaker-input "$BRK_OK" \
  --task-id "T-b1-1" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "case10e_ok: legitimate --log-dir <run-dir> expected exit 0, got ${rc}"
assert_check_artifacts "case10e_ok" "$RP10_OK"
assert_confirm_gate_clean "case10e_ok" "$RP10_OK" "$CLEAN_PREV_AUDIT"
[ -f "${RUN10}/m1-r1-verify.log" ] || fail_msg "case10e_ok: expected verify log not created"
sec10e=$(extract_section "$RP10_OK" "### 路由遙測")
assert_contains "case10e_ok" "$sec10e" "- event_count: 2"

# 10f: Case-insensitive filesystem alias tests (non-existent targets, existing target, verify-log alias, non-colliding uppercase)
is_ci_fs10=$("$PY_BIN" -B -c '
import os, sys
p = os.path.abspath(sys.argv[1])
parent, name = os.path.split(p)
alt = os.path.join(parent, name.swapcase())
try:
    print("1" if (alt != p and os.path.samefile(p, alt)) else "0")
except (FileNotFoundError, NotADirectoryError):
    print("0")
' "$RUN10")

if [ "$is_ci_fs10" = "1" ]; then
  # 10f-1: Both paths non-existent, differing only in case + --breaker-input + --task-id
  NEW_TEL10_UPPER="${RUN10}/NEW-TEL-CASE.JSONL"
  NEW_TEL10_LOWER="${RUN10}/new-tel-case.jsonl"
  [ ! -e "$NEW_TEL10_UPPER" ] || fail_msg "case10f_new_alias: upper path already exists"
  [ ! -e "$NEW_TEL10_LOWER" ] || fail_msg "case10f_new_alias: lower path already exists"
  rc=0
  err10f1=$(run_pre_audit \
    --output "$NEW_TEL10_UPPER" \
    --telemetry-file "$NEW_TEL10_LOWER" \
    --telemetry-allowed-root "$RUN10" \
    --breaker-input "$BRK_OK" \
    --task-id "T-b1-case-new" 2>&1) || rc=$?
  [ "$rc" -eq 2 ] || fail_msg "case10f_new_alias: expected exit 2, got ${rc}"
  assert_contains "case10f_new_alias" "$err10f1" "Error: --output must not overlap --telemetry-file"
  [ ! -e "$NEW_TEL10_UPPER" ] || fail_msg "case10f_new_alias: upper output must not be created"
  [ ! -e "$NEW_TEL10_LOWER" ] || fail_msg "case10f_new_alias: lower telemetry file must not be created"
  "$PY_BIN" -B -c '
import os, sys
for entry in os.scandir(sys.argv[1]):
    if entry.name.casefold() == "new-tel-case.jsonl":
        raise SystemExit(1)
' "$RUN10" || fail_msg "case10f_new_alias: case-insensitive scan found unexpected new-tel-case.jsonl artifact"

  # 10f-2: Case alias of existing telemetry file + --breaker-input + --record-outcome
  tel10_sha=$(sha256_file "$TEL10")
  rc=0
  err10f2=$(run_pre_audit \
    --output "${RUN10}/ROUTING-TELEMETRY.JSONL" \
    --telemetry-file "$TEL10" \
    --telemetry-allowed-root "$RUN10" \
    --breaker-input "$BRK_OK" \
    --task-id "T-b1-1" \
    --record-outcome "passed" 2>&1) || rc=$?
  [ "$rc" -eq 2 ] || fail_msg "case10f_existing_alias: expected exit 2, got ${rc}"
  assert_contains "case10f_existing_alias" "$err10f2" "Error: --output must not overlap --telemetry-file"
  assert_tel10_intact "case10f_existing_alias" 2

  # 10f-3: Case alias of non-existent expected VERIFY_LOG
  rm -rf "${RUN10}/logs"
  VLOG_TEL10_UPPER="${RUN10}/LOGS/M1-R1-VERIFY.LOG"
  VLOG_TEL10_LOWER="${RUN10}/logs/m1-r1-verify.log"
  RP10_CASE_LOG="${RUN10}/rp-case-log.md"
  [ ! -e "$VLOG_TEL10_LOWER" ] || fail_msg "case10f_vlog_alias: lower verify log already exists"
  [ ! -e "$RP10_CASE_LOG" ] || fail_msg "case10f_vlog_alias: review-pack already exists"
  rc=0
  err10f3=$(run_pre_audit \
    --output "$RP10_CASE_LOG" \
    --telemetry-file "$VLOG_TEL10_UPPER" \
    --telemetry-allowed-root "$RUN10" \
    --verify-cmd "true" 2>&1) || rc=$?
  [ "$rc" -eq 2 ] || fail_msg "case10f_vlog_alias: expected exit 2, got ${rc}"
  assert_contains "case10f_vlog_alias" "$err10f3" "Error: verify log or --log-dir must not overlap --telemetry-file"
  [ ! -e "$VLOG_TEL10_LOWER" ] || fail_msg "case10f_vlog_alias: lower verify log must not be created"
  [ ! -e "$VLOG_TEL10_UPPER" ] || fail_msg "case10f_vlog_alias: upper telemetry file must not be created"
  [ ! -e "$RP10_CASE_LOG" ] || fail_msg "case10f_vlog_alias: review-pack must not be created"

  # 10f-4: Distinct filename in uppercase must not be falsely rejected
  RP10_UPPER_OK="${RUN10}/REVIEW-PACK-UPPER.MD"
  rc=0
  run_pre_audit \
    --output "$RP10_UPPER_OK" \
    --telemetry-file "$TEL10" \
    --telemetry-allowed-root "$RUN10" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail_msg "case10f_upper_ok: expected exit 0, got ${rc}"
  [ -f "$RP10_UPPER_OK" ] || fail_msg "case10f_upper_ok: expected review-pack not created"
  assert_check_artifacts "case10f_upper_ok" "$RP10_UPPER_OK"
  assert_confirm_gate_clean "case10f_upper_ok" "$RP10_UPPER_OK" "$CLEAN_PREV_AUDIT"
  assert_tel10_intact "case10f_upper_ok" 2
fi

pass_msg "case10: overlap guard rejects direct/write/noncanon/symlink/hardlink/new/verify-log/case-alias collisions (exit 2) while allowing valid --log-dir <run-dir> and distinct uppercase paths (exit 0)"
printf '[PASS] tests/telemetry/test_pre_audit.sh completed (%s groups passed)\n' "$PASS_COUNT"
