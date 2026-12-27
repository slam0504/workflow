#!/usr/bin/env bash
# Four-state non-blocking contract verification for pre-audit-pending.sh (Bash 3.2 compatible)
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

PENDING_SCRIPT="teamwork-workflow/skill/scripts/pre-audit-pending.sh"
MOCK_PY="tests/fixtures/pending/mock_rag_queue.py"

if [ ! -f "$PENDING_SCRIPT" ]; then
  printf '[FAIL] missing script: %s\n' "$PENDING_SCRIPT" >&2
  exit 1
fi

unset WORKFLOW_RAG_QUEUE_SCRIPT WORKFLOW_RAG_HARNESS_ROOT WORKFLOW_RAG_STAGING_DIR WORKFLOW_RAG_PROFILE WORKFLOW_RAG_CORPUS_ROOT WORKFLOW_PENDING_TIMEOUT_SECONDS MOCK_PENDING_MODE

mkdir -p ".scratch"
SCRATCH_TMP=$(mktemp -d ".scratch/pending-four-XXXXXX")

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [ -d ".scratch" ] && [ -z "$(ls -A .scratch 2>/dev/null || true)" ]; then
    rmdir ".scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

assert_state_case() {
  local label="$1"
  local mock_mode="$2"
  local expected_state="$3"
  local expected_line="$4"
  local expected_count="$5"
  local expect_reason="$6"
  shift 6

  local rc_text=0
  local out_text=""
  if [ -n "$mock_mode" ]; then
    out_text=$(MOCK_PENDING_MODE="$mock_mode" /bin/bash "$PENDING_SCRIPT" "$@") || rc_text=$?
  else
    out_text=$(/bin/bash "$PENDING_SCRIPT" "$@") || rc_text=$?
  fi
  if [ "$rc_text" -ne 0 ]; then
    printf '[FAIL] %s (text): expected exit 0, got %s, out=%s\n' "$label" "$rc_text" "$out_text" >&2
    exit 1
  fi

  local rc_json=0
  local out_json=""
  if [ -n "$mock_mode" ]; then
    out_json=$(MOCK_PENDING_MODE="$mock_mode" /bin/bash "$PENDING_SCRIPT" --json "$@") || rc_json=$?
  else
    out_json=$(/bin/bash "$PENDING_SCRIPT" --json "$@") || rc_json=$?
  fi
  if [ "$rc_json" -ne 0 ]; then
    printf '[FAIL] %s (json): expected exit 0, got %s, out=%s\n' "$label" "$rc_json" "$out_json" >&2
    exit 1
  fi

  "$py_bin" -B -c '
import json
import sys

label = sys.argv[1]
expected_state = sys.argv[2]
expected_line = sys.argv[3]
expected_count = sys.argv[4]
expect_reason = sys.argv[5] == "1"
out_text = sys.argv[6]
out_json = sys.argv[7]

text_lines = out_text.splitlines()
assert len(text_lines) == 1, f"{label}: text output must be single line, got {out_text!r}"
text_line = text_lines[0]

if expected_state == "unknown":
    assert text_line.startswith("Pending RAG Approvals: unknown (") and text_line.endswith(")"), (
        f"{label}: expected unknown (<reason>), got {text_line!r}"
    )
    inner = text_line[len("Pending RAG Approvals: unknown ("):-1]
    assert len(inner.strip()) > 0, f"{label}: unknown reason must be non-empty"
else:
    assert text_line == expected_line, f"{label}: expected {expected_line!r}, got {text_line!r}"

if expected_state != "zero":
    assert text_line != "Pending RAG Approvals: 0", f"{label}: must NEVER collapse to 0!"

json_lines = out_json.splitlines()
assert len(json_lines) == 1, f"{label}: json output must be single line, got {out_json!r}"
data = json.loads(json_lines[0])
assert isinstance(data, dict), f"{label}: json must be object"
assert data.get("gate") == "pending-surface", f"{label}: bad gate {data!r}"
assert data.get("ok") is True, f"{label}: ok must be True, got {data!r}"
assert data.get("state") == expected_state, f"{label}: expected state={expected_state}, got {data!r}"
json_line = data.get("line")
assert json_line == text_line, f"{label}: json line {json_line!r} != text {text_line!r}"

if expected_count == "null":
    assert data.get("pending_count") is None, f"{label}: pending_count must be null, got {data!r}"
else:
    cnt = data.get("pending_count")
    assert type(cnt) is int and cnt == int(expected_count), f"{label}: bad pending_count {data!r}"

if expect_reason:
    r = data.get("reason")
    assert isinstance(r, str) and len(r) > 0, f"{label}: reason must be non-empty str, got {data!r}"
else:
    assert data.get("reason") is None, f"{label}: reason must be None, got {data!r}"
' "$label" "$expected_state" "$expected_line" "$expected_count" "$expect_reason" "$out_text" "$out_json"

  printf '[PASS] %s -> %s (exit 0)\n' "$label" "$out_text"
}

# State 1: count (N > 0)
assert_state_case "state_count_3" "count_3" "count" "Pending RAG Approvals: 3" "3" "0" --rag-queue "$MOCK_PY"

# State 2: zero (strictly exit 0 + ok=true + pending_count==0)
assert_state_case "state_zero" "zero" "zero" "Pending RAG Approvals: 0" "0" "0" --rag-queue "$MOCK_PY"

# State 3: unavailable (unset, missing script, explicit empty, STAGING_DIR_UNAVAILABLE)
assert_state_case "state_unavailable_unset" "" "unavailable" "Pending RAG Approvals: unavailable" "null" "1"
assert_state_case "state_unavailable_missing_file" "" "unavailable" "Pending RAG Approvals: unavailable" "null" "1" --rag-queue "tests/fixtures/pending/does_not_exist.py"
assert_state_case "state_unavailable_explicit_empty" "" "unavailable" "Pending RAG Approvals: unavailable" "null" "1" --rag-queue ""
assert_state_case "state_unavailable_staging_err" "staging_unavailable" "unavailable" "Pending RAG Approvals: unavailable" "null" "1" --rag-queue "$MOCK_PY"

# State 4: unknown (<reason>) — must NEVER collapse to 0
assert_state_case "state_unknown_query_fail_with_zero" "query_fail_with_zero" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_exit_2" "exit_2_fail" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_ok_false_zero" "ok_false_zero" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_malformed_json" "malformed_json" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_empty_output" "empty_out" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_missing_count" "missing_count" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_null_count" "null_count" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_bool_count" "bool_count" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_float_count" "float_count" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_str_count" "str_count" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"
assert_state_case "state_unknown_negative_count" "negative_count" "unknown" "" "null" "1" --rag-queue "$MOCK_PY"

SLOW_MOCK="${SCRATCH_TMP}/slow_rag_queue.py"
cat <<'EOF' > "$SLOW_MOCK"
#!/usr/bin/env python3
import sys
import time
time.sleep(5)
sys.stdout.write('{"ok": true, "role": "queue", "payload": {"pending_count": 0}}\n')
EOF
WORKFLOW_PENDING_TIMEOUT_SECONDS="0.2" assert_state_case "state_unknown_timeout" "" "unknown" "" "null" "1" --rag-queue "$SLOW_MOCK"
timeout_exact=$(WORKFLOW_PENDING_TIMEOUT_SECONDS="0.2" /bin/bash "$PENDING_SCRIPT" --rag-queue "$SLOW_MOCK")
if [ "$timeout_exact" != "Pending RAG Approvals: unknown (timeout)" ]; then
  printf '[FAIL] state_unknown_timeout exact line mismatch: %s\n' "$timeout_exact" >&2
  exit 1
fi

printf '[PASS] tests/pending/test_four_states.sh completed successfully\n'
