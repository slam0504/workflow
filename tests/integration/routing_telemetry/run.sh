#!/usr/bin/env bash
# End-to-end daily loop integration test for routing-telemetry (init-run -> pre-audit -> record-outcome -> summarize)
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES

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

INIT_RUN="${REPO_ROOT}/teamwork-workflow/skill/scripts/init-run.sh"
PRE_AUDIT="${REPO_ROOT}/teamwork-workflow/skill/scripts/pre-audit.sh"
CHECK_ARTIFACTS="${REPO_ROOT}/teamwork-workflow/skill/scripts/check-artifacts.sh"
STATE_GATE="${REPO_ROOT}/teamwork-workflow/skill/scripts/l0-state-gate.py"
BREAKER_TRACE_DIR="${REPO_ROOT}/.scratch/circuit-breaker"

SCRATCH_EXISTED=0
if [ -d "${REPO_ROOT}/.scratch" ]; then
  SCRATCH_EXISTED=1
fi
mkdir -p "${REPO_ROOT}/.scratch"
SCRATCH_TMP=$(mktemp -d "${REPO_ROOT}/.scratch/rt-e2e-XXXXXX") || exit 1
TEST_TMPDIR="${SCRATCH_TMP}/tmp"
mkdir -p "$TEST_TMPDIR"

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [ "$SCRATCH_EXISTED" -eq 0 ] && [ -d "${REPO_ROOT}/.scratch" ] && [ -z "$(ls -A "${REPO_ROOT}/.scratch" 2>/dev/null || true)" ]; then
    rmdir "${REPO_ROOT}/.scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

fail_msg() {
  printf '[FAIL] %s\n' "$1" >&2
  exit 1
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

SYNTH_REPO="${SCRATCH_TMP}/synth-repo"
mkdir -p "$SYNTH_REPO"
printf '# Synthetic E2E Repo\n' > "${SYNTH_REPO}/README.md"
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SYNTH_REPO" init -q
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SYNTH_REPO" add README.md
GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SYNTH_REPO" \
  -c user.name="Test User" -c user.email="test@example.local" commit -q -m "init"

MILESTONES="${SCRATCH_TMP}/milestones.md"
cat <<'EOF' > "$MILESTONES"
# Synthetic Milestones

### M1: E2E Daily Loop Verification
- **目標**：Verify full routing telemetry daily lifecycle
- **允許修改檔案**：`README.md`
EOF

LOW_JSON="${SCRATCH_TMP}/triage-low.json"
printf '%s\n' '{"changed_files":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"risk_tags":[]}' > "$LOW_JSON"

TRIPPED_JSON="${SCRATCH_TMP}/breaker-tripped.json"
printf '%s\n' '{"state":"closed","consecutive_failures":3,"outcome":"failure"}' > "$TRIPPED_JSON"

RUN_DIR="${SCRATCH_TMP}/run-e2e"
TASK_ID="e2e-task-1"
TEL_FILE="${RUN_DIR}/routing-telemetry.jsonl"
RP_INITIAL="${RUN_DIR}/review-pack.md"
RP_FINAL="${RUN_DIR}/review-pack-final.md"

trace_before=$(snapshot_dir "$BREAKER_TRACE_DIR")

printf '=== 1/6 init-run.sh with --triage-input and upgraded --adopted-route ===\n'
rc=0
/bin/bash "$INIT_RUN" \
  --triage-input "$LOW_JSON" \
  --adopted-route standard \
  "$RUN_DIR" \
  "$TASK_ID" \
  "$SYNTH_REPO" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "step 1: init-run.sh expected exit 0, got ${rc}"
[ -f "${RUN_DIR}/request.md" ] || fail_msg "step 1: missing request.md"
[ -f "${RUN_DIR}/progress.md" ] || fail_msg "step 1: missing progress.md"
[ -f "$TEL_FILE" ] || fail_msg "step 1: missing routing-telemetry.jsonl"
printf '[PASS] step 1: init-run.sh -> exit 0\n'

printf '=== 2/6 pre-audit.sh with tripped breaker (2A recommend-only, non-aborting) ===\n'
rc=0
TMPDIR="$TEST_TMPDIR" /bin/bash "$PRE_AUDIT" \
  --workdir "$SYNTH_REPO" \
  --milestones "$MILESTONES" \
  --milestone M1 \
  --round 1 \
  --verify-cmd "true" \
  --output "$RP_INITIAL" \
  --telemetry-file "$TEL_FILE" \
  --telemetry-allowed-root "$RUN_DIR" \
  --breaker-input "$TRIPPED_JSON" \
  --task-id "$TASK_ID" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "step 2: pre-audit.sh expected exit 0 (2A recommend-only), got ${rc}"
/bin/bash "$CHECK_ARTIFACTS" review-pack "$RP_INITIAL" >/dev/null 2>&1 || fail_msg "step 2: check-artifacts.sh failed on review-pack.md"
printf '[PASS] step 2: pre-audit.sh (tripped breaker) -> exit 0\n'

printf '=== 3/6 l0-state-gate.py telemetry record-outcome (escalated) ===\n'
rc=0
"$PY_BIN" -B "$STATE_GATE" telemetry record-outcome \
  --task-id "$TASK_ID" \
  --result escalated \
  --allowed-root "$RUN_DIR" \
  --file "$TEL_FILE" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "step 3: record-outcome expected exit 0, got ${rc}"
printf '[PASS] step 3: record-outcome -> exit 0\n'

printf '=== 4/6 pre-audit.sh final snapshot & check-artifacts.sh ===\n'
rc=0
TMPDIR="$TEST_TMPDIR" /bin/bash "$PRE_AUDIT" \
  --workdir "$SYNTH_REPO" \
  --milestones "$MILESTONES" \
  --milestone M1 \
  --round 2 \
  --verify-cmd "true" \
  --output "$RP_FINAL" \
  --telemetry-file "$TEL_FILE" \
  --telemetry-allowed-root "$RUN_DIR" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "step 4: pre-audit.sh final snapshot expected exit 0, got ${rc}"
/bin/bash "$CHECK_ARTIFACTS" review-pack "$RP_FINAL" >/dev/null 2>&1 || fail_msg "step 4: check-artifacts.sh failed on review-pack-final.md"
printf '[PASS] step 4: pre-audit.sh final & check-artifacts.sh -> exit 0\n'

printf '=== 5/6 l0-state-gate.py telemetry validate & summarize --json ===\n'
rc=0
"$PY_BIN" -B "$STATE_GATE" telemetry validate \
  --allowed-root "$RUN_DIR" \
  --file "$TEL_FILE" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 0 ] || fail_msg "step 5: validate expected exit 0, got ${rc}"

SUM_JSON=""
rc=0
SUM_JSON=$("$PY_BIN" -B "$STATE_GATE" telemetry summarize --json \
  --allowed-root "$RUN_DIR" \
  --file "$TEL_FILE") || rc=$?
[ "$rc" -eq 0 ] || fail_msg "step 5: summarize expected exit 0, got ${rc}"
printf '[PASS] step 5: validate & summarize --json -> exit 0\n'

printf '=== 6/6 Strict parity check across JSONL, review-pack-final.md, summarize --json & zero trace side effect ===\n'
trace_after=$(snapshot_dir "$BREAKER_TRACE_DIR")
[ "$trace_before" = "$trace_after" ] || fail_msg "step 6: unexpected .scratch/circuit-breaker trace side effect"

"$PY_BIN" -B -c '
import json, pathlib, re, sys

tel_path = pathlib.Path(sys.argv[1])
rp_path = pathlib.Path(sys.argv[2])
summary = json.loads(sys.argv[3])
expected_task_id = sys.argv[4]

raw_lines = [ln for ln in tel_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
events = [json.loads(ln) for ln in raw_lines]
assert len(events) == 3, f"expected 3 events, got {len(events)}: {events}"
assert [e["event_type"] for e in events] == ["triage", "breaker", "outcome"], events
assert all(e["task_id"] == expected_task_id for e in events), events
assert events[0]["l0_route"] == "fast" and events[0]["adopted_route"] == "standard", events[0]
assert events[1]["should_trip"] is True and events[1]["executed_abort"] is False, events[1]
assert events[2]["result"] == "escalated", events[2]

# Recompute all 10 summary values directly from JSONL events
routes = ("fast", "standard", "mcts")
l0_dist = {r: 0 for r in routes}
adopted_dist = {r: 0 for r in routes}
triage_cnt = 0
breaker_cnt = 0
outcome_cnt = 0
brk_rec_cnt = 0
downgrade_cnt = 0
rank = {"fast": 0, "standard": 1, "mcts": 2}
all_abort_false = True
for e in events:
    et = e["event_type"]
    if et == "triage":
        triage_cnt += 1
        l0_dist[e["l0_route"]] += 1
        adopted_dist[e["adopted_route"]] += 1
        if rank[e["adopted_route"]] < rank[e["l0_route"]]:
            downgrade_cnt += 1
    elif et == "breaker":
        breaker_cnt += 1
        if e["recommended_action"] != "continue":
            brk_rec_cnt += 1
        if e["executed_abort"] is not False:
            all_abort_false = False
    elif et == "outcome":
        outcome_cnt += 1

from_jsonl = {
    "state": "available" if len(events) > 0 else "zero",
    "event_count": len(events),
    "task_count": len({e["task_id"] for e in events}),
    "triage_count": triage_cnt,
    "breaker_event_count": breaker_cnt,
    "outcome_count": outcome_cnt,
    "l0_route_distribution": l0_dist,
    "adopted_route_distribution": adopted_dist,
    "breaker_recommend_count": brk_rec_cnt,
    "downgrade_violations": downgrade_cnt,
    "executed_abort_all_false": all_abort_false,
}

# Assert summarize --json matches JSONL exactly on all 10 numeric/boolean fields + state
expected_exact = {
    "state": "available",
    "event_count": 3,
    "task_count": 1,
    "triage_count": 1,
    "breaker_event_count": 1,
    "outcome_count": 1,
    "l0_route_distribution": {"fast": 1, "standard": 0, "mcts": 0},
    "adopted_route_distribution": {"fast": 0, "standard": 1, "mcts": 0},
    "breaker_recommend_count": 1,
    "downgrade_violations": 0,
    "executed_abort_all_false": True,
}
for k, v in expected_exact.items():
    assert from_jsonl[k] == v, f"JSONL mismatch for {k}: {from_jsonl[k]} != {v}"
    assert summary.get(k) == v, f"summarize --json mismatch for {k}: {summary.get(k)} != {v}"

# Parse ### 路由遙測 section from review-pack-final.md and compare all 10 fields + state
rp_text = rp_path.read_text(encoding="utf-8")
end_marker = "<<<審查包結束>>>"
heading = "### 路由遙測"
assert heading in rp_text and end_marker in rp_text
h_idx = rp_text.index(heading)
e_idx = rp_text.index(end_marker)
assert h_idx < e_idx
sec_lines = [heading]
for ln in rp_text[h_idx:e_idx].splitlines()[1:]:
    if re.match(r"^#{2,3}\s+", ln):
        break
    sec_lines.append(ln)

parsed_rp = {}
for ln in sec_lines[1:]:
    m = re.match(r"^-\s+([a-z0-9_]+):\s+(.+)$", ln.strip())
    if m:
        parsed_rp[m.group(1)] = m.group(2).strip()

def parse_dist(raw: str) -> dict:
    out = {}
    for part in raw.split(","):
        k, v = part.strip().split("=", 1)
        out[k.strip()] = int(v.strip())
    return out

from_rp = {
    "state": parsed_rp["state"],
    "event_count": int(parsed_rp["event_count"]),
    "task_count": int(parsed_rp["task_count"]),
    "triage_count": int(parsed_rp["triage_count"]),
    "breaker_event_count": int(parsed_rp["breaker_event_count"]),
    "outcome_count": int(parsed_rp["outcome_count"]),
    "l0_route_distribution": parse_dist(parsed_rp["l0_route_distribution"]),
    "adopted_route_distribution": parse_dist(parsed_rp["adopted_route_distribution"]),
    "breaker_recommend_count": int(parsed_rp["breaker_recommend_count"]),
    "downgrade_violations": int(parsed_rp["downgrade_violations"]),
    "executed_abort_all_false": (
        True if parsed_rp["executed_abort_all_false"] == "true"
        else (False if parsed_rp["executed_abort_all_false"] == "false" else parsed_rp["executed_abort_all_false"])
    ),
}
assert from_rp == from_jsonl, f"review-pack mismatch:\nRP={from_rp}\nJSONL={from_jsonl}"
assert from_rp == {k: summary[k] for k in from_rp}, f"review-pack vs summarize mismatch"
' "$TEL_FILE" "$RP_FINAL" "$SUM_JSON" "$TASK_ID"

printf '[PASS] step 6: 3-way snapshot parity verified (10/10 fields + state, zero trace side effect)\n'
printf '[PASS] tests/integration/routing_telemetry/run.sh completed successfully\n'
