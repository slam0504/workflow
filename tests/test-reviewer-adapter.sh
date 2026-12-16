#!/usr/bin/env bash
# Automated test suite for git-branch-workflow/skill/scripts/invoke-reviewer.sh (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
INVOKE="${REPO_ROOT}/git-branch-workflow/skill/scripts/invoke-reviewer.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home
unset WORKFLOW_RAG_HARNESS_ROOT
unset WORKFLOW_RAG_DB

if [ ! -f "$COMMON_LIB" ]; then
  wf_test_fail "T0 lib/workflow-common.sh exists" "missing: ${COMMON_LIB}"
  wf_test_summary
  exit 1
fi

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

# --- T0: Existence, executability, syntax, no here-doc/here-string ---
if [ ! -x "$INVOKE" ]; then
  wf_test_fail "T0.1 invoke-reviewer.sh exists and is executable" "missing or not executable: ${INVOKE}"
  wf_test_summary
  exit 1
fi
wf_test_pass "T0.1 invoke-reviewer.sh exists and is executable"

rc=0
/bin/bash -n "$INVOKE" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T0.2 invoke-reviewer.sh passes bash -n" 0 "$rc"

if grep -nE '<<' "$INVOKE" >/dev/null 2>&1; then
  wf_test_fail "T0.3 invoke-reviewer.sh contains no here-doc/here-string" "found '<<' in ${INVOKE}"
else
  wf_test_pass "T0.3 invoke-reviewer.sh contains no here-doc/here-string"
fi

# --- Test fixtures: mock CLIs, clean PATH, workdir, handoff ---
MOCK_BIN="${WF_TEST_TMP}/mock-bin"
CLEAN_BIN="${WF_TEST_TMP}/clean-bin"
WORK_DIR="${WF_TEST_TMP}/stage-work"
OUT_DIR="${WF_TEST_TMP}/records/demo-topic"
HANDOFF_FILE="${OUT_DIR}/handoff-p1.md"
CLAUDE_LOG="${WF_TEST_TMP}/claude-mock.log"
CODEX_LOG="${WF_TEST_TMP}/codex-mock.log"

mkdir -p "$MOCK_BIN" "$CLEAN_BIN" "$WORK_DIR" "$OUT_DIR"
git -C "$WORK_DIR" init -q
printf '# Handoff p1\n目前狀態：完成實作\n' > "$HANDOFF_FILE"

for tool in bash dirname basename readlink tr grep sed awk cat mkdir mktemp mv rm git env printf tail wc uname; do
  wf_test_link_tool "$tool" "$CLEAN_BIN"
done

# Mock claude CLI (stdout mode)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'if [ -n "${MOCK_CLAUDE_LOG:-}" ]; then' \
  '  {' \
  '    printf '\''PWD=%s\n'\'' "$(pwd)"' \
  '    for arg in "$@"; do' \
  '      printf '\''ARG=%s\n'\'' "$arg"' \
  '      printf '\''OPT=%s\n'\'' "$arg"' \
  '    done' \
  '    while IFS= read -r sline || [ -n "$sline" ]; do' \
  '      printf '\''DATA=%s\n'\'' "$sline"' \
  '    done' \
  '  } > "$MOCK_CLAUDE_LOG"' \
  'fi' \
  'if [ -n "${MOCK_CLAUDE_EXIT:-}" ] && [ "$MOCK_CLAUDE_EXIT" -ne 0 ]; then' \
  '  printf '\''mock claude forced error\n'\'' >&2' \
  '  exit "$MOCK_CLAUDE_EXIT"' \
  'fi' \
  'if [ "${MOCK_CLAUDE_EMPTY:-0}" -eq 1 ]; then' \
  '  exit 0' \
  'fi' \
  'if [ -n "${MOCK_CLAUDE_OUTPUT_TEXT:-}" ]; then' \
  '  printf '\''%s\n'\'' "$MOCK_CLAUDE_OUTPUT_TEXT"' \
  'else' \
  '  printf '\''基準 SHA：1111111111111111111111111111111111111111\n受審 SHA：2222222222222222222222222222222222222222\n驗證結果：src/app.sh:1\n未驗證項目：無\n審查結論：通過\n'\''' \
  'fi' \
  > "${MOCK_BIN}/claude"
chmod +x "${MOCK_BIN}/claude"

# Mock codex CLI (file mode via -o <output>)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'out_file=""' \
  'if [ -n "${MOCK_CODEX_LOG:-}" ]; then' \
  '  {' \
  '    printf '\''PWD=%s\n'\'' "$(pwd)"' \
  '    for arg in "$@"; do' \
  '      printf '\''ARG=%s\n'\'' "$arg"' \
  '      printf '\''OPT=%s\n'\'' "$arg"' \
  '    done' \
  '    while IFS= read -r sline || [ -n "$sline" ]; do' \
  '      printf '\''DATA=%s\n'\'' "$sline"' \
  '    done' \
  '  } > "$MOCK_CODEX_LOG"' \
  'fi' \
  'while [ "$#" -gt 0 ]; do' \
  '  if [ "$1" = "-o" ] && [ "$#" -ge 2 ]; then' \
  '    out_file="$2"' \
  '    shift 2' \
  '    continue' \
  '  fi' \
  '  shift' \
  'done' \
  'if [ -n "${MOCK_CODEX_EXIT:-}" ] && [ "$MOCK_CODEX_EXIT" -ne 0 ]; then' \
  '  printf '\''mock codex forced error\n'\'' >&2' \
  '  exit "$MOCK_CODEX_EXIT"' \
  'fi' \
  'if [ -n "$out_file" ]; then' \
  '  mkdir -p "$(dirname "$out_file")"' \
  '  if [ "${MOCK_CODEX_EMPTY:-0}" -eq 1 ]; then' \
  '    : > "$out_file"' \
  '  elif [ -n "${MOCK_CODEX_OUTPUT_TEXT:-}" ]; then' \
  '    printf '\''%s\n'\'' "$MOCK_CODEX_OUTPUT_TEXT" > "$out_file"' \
  '  else' \
  '    printf '\''基準 SHA：1111111111111111111111111111111111111111\n受審 SHA：2222222222222222222222222222222222222222\n驗證結果：src/app.sh:1\n未驗證項目：無\n審查結論：通過\n'\'' > "$out_file"' \
  '  fi' \
  'fi' \
  > "${MOCK_BIN}/codex"
chmod +x "${MOCK_BIN}/codex"

MOCK_PATH="${MOCK_BIN}:${CLEAN_BIN}"
BASE_SHA="1111111111111111111111111111111111111111"
REVIEW_SHA="2222222222222222222222222222222222222222"

write_default_cfg() {
  local cfg_path="$1"
  local agents_csv="$2"
  local reviewer="${3:-}"
  local assign host planner auditor
  assign=$(wf_default_assignment "$agents_csv")
  host=$(printf '%s\n' "$assign" | sed -n 's/^host=//p')
  planner=$(printf '%s\n' "$assign" | sed -n 's/^planner=//p')
  auditor=$(printf '%s\n' "$assign" | sed -n 's/^auditor=//p')
  wf_cfg_write "$cfg_path" "$REPO_ROOT" "$agents_csv" "$host" "$planner" "$auditor" "$reviewer" "git-branch-workflow"
}

assert_no_continuation_flags() {
  local label="$1"
  local text="$2"
  local filtered
  filtered=$(printf '%s\n' "$text" | awk '
    { lines[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (lines[i] == "ARG=--config" && i + 1 <= NR && lines[i + 1] == "ARG=windows.sandbox=\"unelevated\"") {
          i += 1
          continue
        }
        if (lines[i] == "ARG=--config" && i + 3 <= NR && lines[i + 1] == "OPT=--config" && lines[i + 2] == "ARG=windows.sandbox=\"unelevated\"" && lines[i + 3] == "OPT=windows.sandbox=\"unelevated\"") {
          i += 3
          continue
        }
        print lines[i]
      }
    }
  ')
  wf_assert_not_contains "${label} (no continuation flags)" "$filtered" '(^|=| )(-r|--resume|--resume-session|-c|--continue|--config|--session|--session-id|--fork-session|--from-pr|--teleport|--cloud|--remote|--remote-control|resume|fork|attach|respawn)( |=|$)'
}

assert_prompt_neutral() {
  local label="$1"
  local text="$2"
  local lc
  lc=$(printf '%s\n' "$text" | tr '[:upper:]' '[:lower:]')
  wf_assert_not_contains "${label} (agent-neutral prompt)" "$lc" '(^|[^a-z0-9_])(claude|codex|antigravity|agy|opus|sonnet|haiku|flash_lite|flash|gemini|pro)([^a-z0-9_]|$)'
}

# ============================================================
# Section 1: 3-Agent (fallback to auditor vs explicit reviewer)
# ============================================================
cfg_3="${WF_TEST_TMP}/cfg-3.conf"
write_default_cfg "$cfg_3" "agy,claude,codex"

dry_out_file="${WF_TEST_TMP}/dry-unused/review-p1-r1.md"
rc=0
out=$(PATH="$CLEAN_BIN" "$INVOKE" \
  --workdir "$WORK_DIR" \
  --base-sha "$BASE_SHA" \
  --review-sha "$REVIEW_SHA" \
  --topic "demo" \
  --phase "p1" \
  --round "1" \
  --handoff "$HANDOFF_FILE" \
  --output "$dry_out_file" \
  --config "$cfg_3" \
  --dry-run 2>&1) || rc=$?
wf_assert_rc "T1.1 3-agent dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T1.2 dry-run shows workdir" "$out" '\[DRY-RUN\] workdir:'
wf_assert_contains "T1.3 dry-run shows base-sha" "$out" "\[DRY-RUN\] base-sha: ${BASE_SHA}"
wf_assert_contains "T1.4 dry-run shows review-sha" "$out" "\[DRY-RUN\] review-sha: ${REVIEW_SHA}"
wf_assert_contains "T1.5 dry-run shows output" "$out" '\[DRY-RUN\] output:'
wf_assert_contains "T1.6 dry-run shows agent codex" "$out" '\[DRY-RUN\] agent: codex'
wf_assert_contains "T1.7 dry-run shows isolation external-cli" "$out" '\[DRY-RUN\] isolation: external-cli'
wf_assert_contains "T1.8 dry-run shows command with -s read-only" "$out" '\[DRY-RUN\] command:.*-s read-only'
if [ ! -e "$dry_out_file" ] && [ ! -e "${dry_out_file}.prompt.md" ] && [ ! -d "$(dirname "$dry_out_file")" ]; then
  wf_test_pass "T1.9 dry-run writes no output, prompt, or parent dir"
else
  wf_test_fail "T1.9 dry-run writes no output, prompt, or parent dir" "unexpected file or dir created"
fi

rev_1="${OUT_DIR}/review-p1-r1.md"
rm -f "$CODEX_LOG" "$rev_1" "${rev_1}.prompt.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$INVOKE" \
  --workdir "$WORK_DIR" \
  --base-sha "$BASE_SHA" \
  --review-sha "$REVIEW_SHA" \
  --topic "demo" \
  --phase "p1" \
  --round "1" \
  --handoff "$HANDOFF_FILE" \
  --output "$rev_1" \
  --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1.10 3-agent fallback reviewer (codex) exits 0" 0 "$rc" "$out"
wf_assert_contains "T1.11 output confirms passed verdict" "$out" '審查結論：通過'
if [ ! -e "${rev_1}.prompt.md" ]; then
  wf_test_pass "T1.12 prompt file cleaned up after exit 0"
else
  wf_test_fail "T1.12 prompt file cleaned up after exit 0" "leftover: ${rev_1}.prompt.md"
fi

codex_args=$(cat "$CODEX_LOG")
wf_assert_contains "T1.13 codex invoked with -s" "$codex_args" '^ARG=-s$'
wf_assert_contains "T1.14 codex invoked with read-only" "$codex_args" '^ARG=read-only$'
wf_assert_not_contains "T1.15 codex invoked without -- separator (stdin mode)" "$codex_args" '^ARG=--$'
assert_no_continuation_flags "T1.16 3-agent codex reviewer" "$codex_args"

prompt_data=$(sed -n '/^DATA=/,$p' "$CODEX_LOG")
wf_assert_contains "T1.17 prompt contains base SHA" "$prompt_data" "$BASE_SHA"
wf_assert_contains "T1.18 prompt contains review SHA" "$prompt_data" "$REVIEW_SHA"
wf_assert_contains "T1.19 prompt contains handoff path" "$prompt_data" "handoff-p1\.md"
wf_assert_contains "T1.20 prompt references 4.4 and dual-layer blocking" "$prompt_data" '4\.4'
wf_assert_contains "T1.21 prompt enforces dual-layer blocking" "$prompt_data" '雙層阻塞'
wf_assert_contains "T1.22 prompt enforces strict verdict line" "$prompt_data" '審查結論：通過.*審查結論：需修正'
wf_assert_contains "T1.22a prompt preserves backticked command" "$prompt_data" '`命令` exit'
assert_prompt_neutral "T1.23 3-agent prompt" "$prompt_data"

# Explicit role.reviewer=claude overrides role.auditor=codex
cfg_3_rev="${WF_TEST_TMP}/cfg-3-rev.conf"
write_default_cfg "$cfg_3_rev" "agy,claude,codex" "claude"

rev_1b="${OUT_DIR}/review-p1-r2.md"
rm -f "$CLAUDE_LOG" "$rev_1b" "${rev_1b}.prompt.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  MOCK_CLAUDE_OUTPUT_TEXT="基準 SHA：$BASE_SHA
受審 SHA：$REVIEW_SHA
[阻塞] 發現第一層硬阻塞 src/app.sh:2
驗證結果：失敗
未驗證項目：無
審查結論：需修正" \
  "$INVOKE" \
  --workdir "$WORK_DIR" \
  --base-sha "$BASE_SHA" \
  --review-sha "$REVIEW_SHA" \
  --topic "demo" \
  --phase "p1" \
  --round "2" \
  --output "$rev_1b" \
  --config "$cfg_3_rev" 2>&1) || rc=$?
wf_assert_rc "T1.24 explicit role.reviewer=claude exits 0 on 需修正 verdict" 0 "$rc" "$out"
wf_assert_contains "T1.25 output confirms 需修正 verdict" "$out" '審查結論：需修正'
claude_args=$(cat "$CLAUDE_LOG")
wf_assert_contains "T1.26 claude uses --permission-mode" "$claude_args" '^ARG=--permission-mode$'
wf_assert_contains "T1.27 claude uses plan" "$claude_args" '^ARG=plan$'
wf_assert_contains "T1.28 claude uses --no-session-persistence" "$claude_args" '^ARG=--no-session-persistence$'
wf_assert_not_contains "T1.29 claude uses stdin without -- separator" "$claude_args" '^ARG=--$'
assert_no_continuation_flags "T1.30 explicit claude reviewer" "$claude_args"

# ============================================================
# Section 2: 2-Agent & 1-Agent Combinations (incl. AGY host-subtask)
# ============================================================
cfg_2cc="${WF_TEST_TMP}/cfg-2cc.conf"
write_default_cfg "$cfg_2cc" "claude,codex"
rev_2cc="${OUT_DIR}/review-2cc.md"
rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$rev_2cc" --config "$cfg_2cc" 2>&1) || rc=$?
wf_assert_rc "T2.1 2-agent claude+codex reviewer (codex) exits 0" 0 "$rc" "$out"

cfg_2ac="${WF_TEST_TMP}/cfg-2ac.conf"
write_default_cfg "$cfg_2ac" "agy,claude"
rev_2ac="${OUT_DIR}/review-2ac.md"
rc=0
out=$(PATH="$MOCK_PATH" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$rev_2ac" --config "$cfg_2ac" 2>&1) || rc=$?
wf_assert_rc "T2.2 2-agent agy+claude reviewer (claude) exits 0" 0 "$rc" "$out"

cfg_2ax="${WF_TEST_TMP}/cfg-2ax.conf"
write_default_cfg "$cfg_2ax" "agy,codex"
rc=0
out=$(PATH="$CLEAN_BIN" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/review-2ax.md" --config "$cfg_2ax" --dry-run 2>&1) || rc=$?
wf_assert_rc "T2.3 2-agent agy+codex dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T2.4 2-agent agy+codex resolves to codex" "$out" '\[DRY-RUN\] agent: codex'

# 1-Agent (claude)
cfg_1c="${WF_TEST_TMP}/cfg-1c.conf"
write_default_cfg "$cfg_1c" "claude"
rev_1c="${OUT_DIR}/review-1c.md"
rm -f "$CLAUDE_LOG"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$rev_1c" --config "$cfg_1c" 2>&1) || rc=$?
wf_assert_rc "T2.5 1-agent claude reviewer exits 0 (fresh process)" 0 "$rc" "$out"
assert_no_continuation_flags "T2.6 1-agent claude reviewer" "$(cat "$CLAUDE_LOG")"

# 1-Agent (codex)
cfg_1x="${WF_TEST_TMP}/cfg-1x.conf"
write_default_cfg "$cfg_1x" "codex"
rev_1x="${OUT_DIR}/review-1x.md"
rm -f "$CODEX_LOG"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$rev_1x" --config "$cfg_1x" 2>&1) || rc=$?
wf_assert_rc "T2.7 1-agent codex reviewer exits 0 (fresh process)" 0 "$rc" "$out"
assert_no_continuation_flags "T2.8 1-agent codex reviewer" "$(cat "$CODEX_LOG")"

# 1-Agent (agy) -> host-subtask
cfg_1a="${WF_TEST_TMP}/cfg-1a.conf"
write_default_cfg "$cfg_1a" "agy"
rev_1a="${OUT_DIR}/review-1a.md"
rc=0
out=$(PATH="$CLEAN_BIN" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$rev_1a" --config "$cfg_1a" --dry-run 2>&1) || rc=$?
wf_assert_rc "T2.9 1-agent agy dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T2.10 1-agent agy dry-run reports host-subtask" "$out" '\[DRY-RUN\] isolation: host-subtask'
if [ ! -e "$rev_1a" ] && [ ! -e "${rev_1a}.prompt.md" ]; then
  wf_test_pass "T2.11 agy dry-run creates no prompt/output files"
else
  wf_test_fail "T2.11 agy dry-run creates no prompt/output files" "unexpected file exists"
fi

rc=0
out=$(PATH="$CLEAN_BIN" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$rev_1a" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T2.12 1-agent agy non-dry-run exits 5" 5 "$rc" "$out"
if [ -s "${rev_1a}.prompt.md" ]; then
  wf_test_pass "T2.13 agy exit 5 preserves non-empty prompt file"
else
  wf_test_fail "T2.13 agy exit 5 preserves non-empty prompt file" "missing or empty: ${rev_1a}.prompt.md"
fi
wf_assert_contains "T2.14 agy exit 5 prints prompt path" "$out" "review-1a\.md\.prompt\.md"
wf_assert_contains "T2.15 agy exit 5 prints output path" "$out" "review-1a\.md"
wf_assert_contains "T2.16 agy exit 5 warns against self-review" "$out" '自我審查'
assert_prompt_neutral "T2.17 agy preserved prompt" "$(cat "${rev_1a}.prompt.md")"

# ============================================================
# The fallback has the same validator as the external CLI. A prior output
# cannot be mistaken for the new candidate.
wf_assert_contains "T2.18 host validates both revisions" "$out" 'verify-trailers.sh --review-response .*pending.* --expected-base-sha .* --expected-sha .* && mv '
pending=$(printf '%s\n' "$out" | sed -n 's/^\[HOST-SUBTASK\] output: //p' | tail -n 1)
wf_assert_eq "T2.19 fallback uses an empty candidate" "" "$(cat "$pending")"
verify=("${REPO_ROOT}/git-branch-workflow/skill/scripts/verify-trailers.sh"
        --review-response "$pending" --expected-base-sha "$BASE_SHA" --expected-sha "$REVIEW_SHA")
sed "s/$REVIEW_SHA/$BASE_SHA/" "$rev_1" > "$pending"
rc=0
out=$("${verify[@]}" 2>&1) || rc=$?
wf_assert_rc "T2.20 fallback rejects wrong SHA" 1 "$rc" "$out"
cp "$rev_1b" "$pending"
rc=0
out=$("${verify[@]}" 2>&1) || rc=$?
wf_assert_rc "T2.21 fallback accepts valid correction request" 0 "$rc" "$out"
rc=0
out=$("${REPO_ROOT}/git-branch-workflow/skill/scripts/verify-trailers.sh" --review-report "$pending" --expected-sha "$REVIEW_SHA" 2>&1) || rc=$?
wf_assert_rc "T2.22 correction request does not authorize merge" 1 "$rc" "$out"

# Only the current round's fields may establish the requested revisions.
for prefix in "前輪基準 SHA" "非基準 SHA" "Main-Base-SHA"; do
  printf '%s：%s\n受審 SHA：%s\nsrc/app.sh:1\n審查結論：通過\n' "$prefix" "$BASE_SHA" "$REVIEW_SHA" > "$pending"
  rc=0
  out=$("${verify[@]}" 2>&1) || rc=$?
  wf_assert_rc "Reject substitute field: $prefix" 1 "$rc" "$out"
done
printf '基準 SHA：%s\n前輪受審 SHA：%s\nsrc/app.sh:1\n審查結論：通過\n' "$BASE_SHA" "$REVIEW_SHA" > "$pending"
rc=0
out=$("${verify[@]}" 2>&1) || rc=$?
wf_assert_rc "Reject a previous review as the current reviewed SHA" 1 "$rc" "$out"
printf '%s\n' "- **基準 SHA**：\`$BASE_SHA\`" "| Reviewed-SHA | $REVIEW_SHA |" "src/app.sh:1" "審查結論：通過" > "$pending"
rc=0
out=$("${verify[@]}" 2>&1) || rc=$?
wf_assert_rc "Accept Markdown fields for the current round" 0 "$rc" "$out"

# Section 3: --diff-range, --extra-instruction, --agent/--tier/--model, WORKFLOW_CONFIG, Symlink
# ============================================================
rm -f "$CLAUDE_LOG"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$INVOKE" \
  --workdir "$WORK_DIR" \
  --diff-range "${BASE_SHA}..${REVIEW_SHA}" \
  --topic "demo" \
  --phase "p2" \
  --round "3C" \
  --extra-instruction "聚焦權限邊界檢查" \
  --agent claude \
  --tier high \
  --model custom-rev-model \
  --output "${OUT_DIR}/review-p2-r3c.md" \
  --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.1 --diff-range + --agent/--tier/--model dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T3.2 --diff-range sets base-sha" "$out" "\[DRY-RUN\] base-sha: ${BASE_SHA}"
wf_assert_contains "T3.3 --diff-range sets review-sha" "$out" "\[DRY-RUN\] review-sha: ${REVIEW_SHA}"
wf_assert_contains "T3.4 --model overrides --tier" "$out" '[[:space:]]--model custom-rev-model([[:space:]]|$)'
wf_assert_not_contains "T3.5 --tier high model opus overridden" "$out" 'opus'

rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$INVOKE" \
  --workdir "$WORK_DIR" \
  --diff-range "${BASE_SHA}..${REVIEW_SHA}" \
  --topic "demo" \
  --phase "p2" \
  --round "3C" \
  --extra-instruction "聚焦權限邊界檢查" \
  --agent claude \
  --output "${OUT_DIR}/review-p2-r3c.md" 2>&1) || rc=$?
wf_assert_rc "T3.6 --diff-range real run exits 0" 0 "$rc" "$out"
wf_assert_contains "T3.7 extra instruction included in prompt" "$(cat "$CLAUDE_LOG")" '聚焦權限邊界檢查'

# WORKFLOW_CONFIG env var
rc=0
out=$(WORKFLOW_CONFIG="$cfg_3" PATH="$CLEAN_BIN" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/env-cfg.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.8 WORKFLOW_CONFIG env var works" 0 "$rc" "$out"
wf_assert_contains "T3.9 WORKFLOW_CONFIG resolves codex" "$out" '\[DRY-RUN\] agent: codex'

# Symlink invocation (directory symlink simulating install.sh + direct script symlink)
SYM_SKILLS="${WF_TEST_TMP}/sym-home/.claude/skills"
mkdir -p "$SYM_SKILLS" "${WF_TEST_TMP}/sym-bin"
wf_test_dir_link "${REPO_ROOT}/git-branch-workflow/skill" "${SYM_SKILLS}/git-branch-workflow"
ln -s "$INVOKE" "${WF_TEST_TMP}/sym-bin/invoke-reviewer"

rc=0
out=$(PATH="$CLEAN_BIN" "${SYM_SKILLS}/git-branch-workflow/scripts/invoke-reviewer.sh" \
  --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/sym1.md" \
  --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.10 symlinked skill dir invocation exits 0" 0 "$rc" "$out"
wf_assert_contains "T3.11 symlinked skill dir resolves repo root & codex" "$out" '\[DRY-RUN\] agent: codex'

rc=0
out=$(PATH="$CLEAN_BIN" "${WF_TEST_TMP}/sym-bin/invoke-reviewer" \
  --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/sym2.md" \
  --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.12 direct script symlink invocation exits 0" 0 "$rc" "$out"
wf_assert_contains "T3.13 direct script symlink resolves repo root & codex" "$out" '\[DRY-RUN\] agent: codex'

# ============================================================
# Section 4: Negative tests (exit 1, 2, 3, invalid verdict)
# ============================================================
# Missing required flags -> exit 1
rc=0
out=$("$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/neg1.md" 2>&1) || rc=$?
wf_assert_rc "T4.1 missing --review-sha returns exit 1" 1 "$rc" "$out"

rc=0
out=$("$INVOKE" --workdir "$WORK_DIR" --diff-range "bad-range" --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/neg1b.md" 2>&1) || rc=$?
wf_assert_rc "T4.2 malformed --diff-range returns exit 1" 1 "$rc" "$out"

rc=0
out=$("$INVOKE" --workdir "${WF_TEST_TMP}/no-such-dir" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/neg1c.md" 2>&1) || rc=$?
wf_assert_rc "T4.3 nonexistent workdir returns exit 1" 1 "$rc" "$out"

rc=0
out=$("$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" --topic "demo" --phase "p1" --round "1" --handoff "${WF_TEST_TMP}/missing-handoff.md" --output "${OUT_DIR}/neg1d.md" 2>&1) || rc=$?
wf_assert_rc "T4.4 nonexistent handoff returns exit 1" 1 "$rc" "$out"

# Missing config -> exit 2 (prompt file cleaned up)
neg_cfg_out="${OUT_DIR}/neg-cfg.md"
rc=0
out=$(PATH="$MOCK_PATH" "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$neg_cfg_out" --config "${WF_TEST_TMP}/missing.conf" 2>&1) || rc=$?
wf_assert_rc "T4.5 missing config returns exit 2" 2 "$rc" "$out"
if [ ! -e "${neg_cfg_out}.prompt.md" ]; then
  wf_test_pass "T4.6 prompt file cleaned up on exit 2"
else
  wf_test_fail "T4.6 prompt file cleaned up on exit 2" "leftover: ${neg_cfg_out}.prompt.md"
fi

# Missing CLI -> exit 3 (prompt file cleaned up)
neg_cli_out="${OUT_DIR}/neg-cli.md"
rc=0
out=$(PATH="$CLEAN_BIN" "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$neg_cli_out" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T4.7 missing CLI returns exit 3" 3 "$rc" "$out"
if [ ! -e "${neg_cli_out}.prompt.md" ]; then
  wf_test_pass "T4.8 prompt file cleaned up on exit 3"
else
  wf_test_fail "T4.8 prompt file cleaned up on exit 3" "leftover: ${neg_cli_out}.prompt.md"
fi

# Underlying CLI non-zero exit preserved + prompt file cleaned up
neg_rc_out="${OUT_DIR}/neg-rc.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_EXIT=17 GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$neg_rc_out" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T4.9 underlying CLI exit 17 preserved" 17 "$rc" "$out"
if [ ! -e "${neg_rc_out}.prompt.md" ]; then
  wf_test_pass "T4.10 prompt file cleaned up on CLI error"
else
  wf_test_fail "T4.10 prompt file cleaned up on CLI error" "leftover: ${neg_rc_out}.prompt.md"
fi

# A retry must not replace the previously verified report.
prior="${OUT_DIR}/prior.md"
cp "$rev_1" "$prior"
for bad in "基準 SHA：$BASE_SHA
受審 SHA：$BASE_SHA" "基準 SHA：$REVIEW_SHA
受審 SHA：$REVIEW_SHA" "受審 SHA：$REVIEW_SHA" "基準 SHA：$BASE_SHA
受審 SHA：$REVIEW_SHA
受審 SHA：$REVIEW_SHA" "基準 SHA：$BASE_SHA
受審 SHA：$REVIEW_SHA
- [阻塞] src/app.sh:1"; do
  rc=0
  out=$(PATH="$MOCK_PATH" MOCK_CODEX_OUTPUT_TEXT="$bad
驗證結果：src/app.sh:1
未驗證項目：無
審查結論：通過" "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
    --topic demo --phase p1 --round 1 --output "$rev_1" --config "$cfg_3" 2>&1) || rc=$?
  wf_assert_rc "Invalid review response rejected" 1 "$rc" "$out"
  cmp "$prior" "$rev_1" || wf_test_fail "Preserve previous report" "$bad"
done

# Invalid verdict line (anti-fake-pass) -> exit 1
neg_v1="${OUT_DIR}/neg-verdict1.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_OUTPUT_TEXT=$'審查完成\n審查結論：通過。' GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$neg_v1" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T4.11 verdict with trailing punctuation returns exit 1" 1 "$rc" "$out"

neg_v2="${OUT_DIR}/neg-verdict2.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_OUTPUT_TEXT=$'審查結論：通過\n補充說明在最後一行' GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$neg_v2" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T4.12 verdict not on last non-empty line returns exit 1" 1 "$rc" "$out"

neg_v3="${OUT_DIR}/neg-verdict3.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_OUTPUT_TEXT="   " GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$INVOKE" --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "$neg_v3" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T4.13 whitespace-only output returns exit 1" 1 "$rc" "$out"

# ============================================================
# Section 5: RAG flag pass-through (--rag-db, --rag-harness-root)
# ============================================================
RAG_ROOT="${WF_TEST_TMP}/rag-harness"
RAG_DB_PATH="${WF_TEST_TMP}/rag.sqlite"
mkdir -p "${RAG_ROOT}/setup/rag-lib/teamwork"
printf '# stub\n' > "${RAG_ROOT}/setup/rag-lib/rag_mcp.py"
printf '# stub\n' > "${RAG_ROOT}/setup/rag-lib/teamwork/tw_adapter.py"

rc=0
out=$(WORKFLOW_LANG=en "$INVOKE" --help 2>&1) || rc=$?
wf_assert_rc "T5.1 --help exits 0" 0 "$rc" "$out"
wf_assert_contains "T5.2 --help lists --rag-db" "$out" '  --rag-db '
wf_assert_contains "T5.3 --help lists --rag-harness-root" "$out" '  --rag-harness-root '

rc=0
out=$(PATH="$CLEAN_BIN" "$INVOKE" \
  --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/t5-rag-dry.md" \
  --config "$cfg_3" --rag-harness-root "$RAG_ROOT" --rag-db "$RAG_DB_PATH" --dry-run 2>&1) || rc=$?
wf_assert_rc "T5.4 --dry-run with RAG flags exits 0" 0 "$rc" "$out"
wf_assert_contains "T5.5 --dry-run prints [DRY-RUN] rag with db" "$out" "^\\[DRY-RUN\\] rag: root=${RAG_ROOT} db=${RAG_DB_PATH}\$"

rc=0
out=$(PATH="$CLEAN_BIN" "$INVOKE" \
  --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/t5-rag-cli-dry.md" \
  --config "$cfg_3" --rag-harness-root "$RAG_ROOT" --dry-run 2>&1) || rc=$?
wf_assert_rc "T5.6 --dry-run with root-only RAG exits 0" 0 "$rc" "$out"
wf_assert_contains "T5.7 --dry-run prints [DRY-RUN] rag cli mode" "$out" "^\\[DRY-RUN\\] rag: root=${RAG_ROOT} mode=cli\$"

rm -f "$CODEX_LOG" "${OUT_DIR}/t5-rag-real.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$INVOKE" \
  --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/t5-rag-real.md" \
  --config "$cfg_3" --rag-harness-root "$RAG_ROOT" --rag-db "$RAG_DB_PATH" 2>&1) || rc=$?
wf_assert_rc "T5.8 real run with RAG flags exits 0" 0 "$rc" "$out"
t5_prompt=$(sed -n '/^DATA=/,$p' "$CODEX_LOG")
wf_assert_contains "T5.9 prompt receives tw_adapter.py auditor --db" "$t5_prompt" "tw_adapter\\.py auditor --db ${RAG_DB_PATH}"
wf_assert_contains "T5.10 prompt receives Read-Only RAG Context Guidance" "$t5_prompt" 'Read-Only RAG Context Guidance:'

# Missing value errors -> exit 1
rc=0
out=$("$INVOKE" --rag-db 2>&1) || rc=$?
wf_assert_rc "T5.11 --rag-db missing value exits 1" 1 "$rc" "$out"

rc=0
out=$("$INVOKE" --rag-db "" 2>&1) || rc=$?
wf_assert_rc "T5.12 --rag-db empty value exits 1" 1 "$rc" "$out"

rc=0
out=$("$INVOKE" --rag-harness-root 2>&1) || rc=$?
wf_assert_rc "T5.13 --rag-harness-root missing value exits 1" 1 "$rc" "$out"

rc=0
out=$("$INVOKE" --rag-harness-root "" 2>&1) || rc=$?
wf_assert_rc "T5.14 --rag-harness-root empty value exits 1" 1 "$rc" "$out"

# Unchanged behavior without RAG flags
rc=0
out=$(PATH="$CLEAN_BIN" "$INVOKE" \
  --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/t5-norag-dry.md" \
  --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T5.15 --dry-run without RAG flags exits 0" 0 "$rc" "$out"
wf_assert_not_contains "T5.16 --dry-run without RAG flags omits [DRY-RUN] rag" "$out" '^\[DRY-RUN\] rag:'

rm -f "$CODEX_LOG" "${OUT_DIR}/t5-norag-real.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$INVOKE" \
  --workdir "$WORK_DIR" --base-sha "$BASE_SHA" --review-sha "$REVIEW_SHA" \
  --topic "demo" --phase "p1" --round "1" --output "${OUT_DIR}/t5-norag-real.md" \
  --config "$cfg_3" 2>&1) || rc=$?
wf_assert_not_contains "T5.17 prompt without RAG flags omits RAG guidance" "$(sed -n '/^DATA=/,$p' "$CODEX_LOG")" 'Read-Only RAG Context Guidance:|tw_adapter\.py'

wf_test_summary 109
