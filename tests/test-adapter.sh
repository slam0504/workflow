#!/usr/bin/env bash
# Automated test suite for lib/wf-dispatch.sh (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
DISPATCH="${REPO_ROOT}/lib/wf-dispatch.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home

if [ ! -f "$COMMON_LIB" ]; then
  wf_test_fail "lib/workflow-common.sh exists" "missing: ${COMMON_LIB}"
  wf_test_summary
  exit 1
fi

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

if [ ! -x "$DISPATCH" ]; then
  wf_test_fail "lib/wf-dispatch.sh exists and is executable" "missing or not executable: ${DISPATCH}"
  wf_test_summary
  exit 1
fi
wf_test_pass "T0 lib/wf-dispatch.sh exists and is executable"

# --- Test fixtures: mock CLIs, clean PATH, workdirs, prompt ---
MOCK_BIN="${WF_TEST_TMP}/mock-bin"
CLEAN_BIN="${WF_TEST_TMP}/clean-bin"
GIT_WORK="${WF_TEST_TMP}/git-work"
NONGIT_WORK="${WF_TEST_TMP}/nongit-work"
OUT_DIR="${WF_TEST_TMP}/out"
PROMPT_FILE="${WF_TEST_TMP}/prompt.txt"
CLAUDE_LOG="${WF_TEST_TMP}/claude-mock.log"
CODEX_LOG="${WF_TEST_TMP}/codex-mock.log"

mkdir -p "$MOCK_BIN" "$CLEAN_BIN" "$GIT_WORK" "$NONGIT_WORK" "$OUT_DIR"
git -C "$GIT_WORK" init -q
printf 'Review the target workspace strictly read-only.\n' > "$PROMPT_FILE"

# Build deterministic clean PATH without claude/codex
for tool in bash dirname basename readlink tr grep sed cat mkdir mktemp mv rm git env uname; do
  wf_test_link_tool "$tool" "$CLEAN_BIN"
done

# Mock claude CLI (stdout mode)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'for arg in "$@"; do' \
  '  if [ "$arg" = "--continue" ] || [ "$arg" = "--help" ]; then' \
  '    printf '\''mock claude rejected option in argv: %s\n'\'' "$arg" >&2' \
  '    exit 64' \
  '  fi' \
  'done' \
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
  'printf '\''MOCK_CLAUDE_OK\n'\''' \
  > "${MOCK_BIN}/claude"
chmod +x "${MOCK_BIN}/claude"

# Mock codex CLI (file mode via -o <output>)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'out_file=""' \
  'for arg in "$@"; do' \
  '  if [ "$arg" = "--continue" ] || [ "$arg" = "--help" ]; then' \
  '    printf '\''mock codex rejected option in argv: %s\n'\'' "$arg" >&2' \
  '    exit 64' \
  '  fi' \
  'done' \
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
  'if [ "${MOCK_CODEX_NO_FILE:-0}" -eq 1 ]; then' \
  '  exit 0' \
  'fi' \
  'if [ -n "$out_file" ]; then' \
  '  mkdir -p "$(dirname "$out_file")"' \
  '  if [ "${MOCK_CODEX_EMPTY:-0}" -eq 1 ]; then' \
  '    : > "$out_file"' \
  '  else' \
  '    printf '\''MOCK_CODEX_OK\n'\'' > "$out_file"' \
  '  fi' \
  'fi' \
  > "${MOCK_BIN}/codex"
chmod +x "${MOCK_BIN}/codex"

MOCK_PATH="${MOCK_BIN}:${CLEAN_BIN}"

write_default_cfg() {
  local cfg_path="$1"
  local agents_csv="$2"
  local assign host planner auditor
  assign=$(wf_default_assignment "$agents_csv")
  host=$(printf '%s\n' "$assign" | sed -n 's/^host=//p')
  planner=$(printf '%s\n' "$assign" | sed -n 's/^planner=//p')
  auditor=$(printf '%s\n' "$assign" | sed -n 's/^auditor=//p')
  wf_cfg_write "$cfg_path" "$REPO_ROOT" "$agents_csv" "$host" "$planner" "$auditor" "teamwork-workflow,git-branch-workflow"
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

# ============================================================
# Section 1: All 7 Agent Combinations (3 / 2x3 / 1x3)
# ============================================================

# --- T1a: 3-Agent (agy,claude,codex): host=agy, planner=claude, auditor=codex ---
cfg_3="${WF_TEST_TMP}/cfg-3.conf"
write_default_cfg "$cfg_3" "agy,claude,codex"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t1a-plan.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1a-plan.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1a.1 3-agent planner dispatches to claude" 0 "$rc" "$out"
wf_assert_eq "T1a.2 3-agent planner output content" "MOCK_CLAUDE_OK" "$(cat "${OUT_DIR}/t1a-plan.md")"
claude_args=$(cat "$CLAUDE_LOG")
wf_assert_contains "T1a.3 3-agent planner uses --permission-mode plan" "$claude_args" '^ARG=--permission-mode$'
wf_assert_contains "T1a.4 3-agent planner has plan mode value" "$claude_args" '^ARG=plan$'
wf_assert_contains "T1a.5 3-agent planner uses --no-session-persistence" "$claude_args" '^ARG=--no-session-persistence$'
wf_assert_not_contains "T1a.5b 3-agent planner does not pass -- in argv" "$claude_args" '^ARG=--$'
wf_assert_contains "T1a.5c 3-agent planner passes prompt via stdin" "$claude_args" '^DATA=Review the target workspace strictly read-only\.$'
assert_no_continuation_flags "T1a.6 3-agent planner" "$claude_args"

rm -f "$CODEX_LOG" "${OUT_DIR}/t1a-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1a-audit.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1a.7 3-agent auditor dispatches to codex" 0 "$rc" "$out"
wf_assert_eq "T1a.8 3-agent auditor output content" "MOCK_CODEX_OK" "$(cat "${OUT_DIR}/t1a-audit.md")"
codex_args=$(cat "$CODEX_LOG")
wf_assert_contains "T1a.9 3-agent auditor uses -s read-only" "$codex_args" '^ARG=read-only$'
wf_assert_not_contains "T1a.9b 3-agent auditor does not pass -- in argv" "$codex_args" '^ARG=--$'
wf_assert_contains "T1a.9c 3-agent auditor passes prompt via stdin" "$codex_args" '^DATA=Review the target workspace strictly read-only\.$'
assert_no_continuation_flags "T1a.10 3-agent auditor" "$codex_args"

rm -f "$CODEX_LOG" "${OUT_DIR}/t1a-review.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role reviewer --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1a-review.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1a.11 3-agent reviewer falls back to role.auditor (codex)" 0 "$rc" "$out"
wf_assert_eq "T1a.12 3-agent reviewer output content" "MOCK_CODEX_OK" "$(cat "${OUT_DIR}/t1a-review.md")"

# --- T1b: 2-Agent (claude,codex): host=claude, planner=claude, auditor=codex ---
cfg_2cc="${WF_TEST_TMP}/cfg-2cc.conf"
write_default_cfg "$cfg_2cc" "claude,codex"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t1b-plan.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1b-plan.md" --config "$cfg_2cc" 2>&1) || rc=$?
wf_assert_rc "T1b.1 2-agent claude+codex planner dispatches to claude" 0 "$rc" "$out"
assert_no_continuation_flags "T1b.2 2-agent claude+codex planner" "$(cat "$CLAUDE_LOG")"

rm -f "$CODEX_LOG" "${OUT_DIR}/t1b-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1b-audit.md" --config "$cfg_2cc" 2>&1) || rc=$?
wf_assert_rc "T1b.3 2-agent claude+codex auditor dispatches to codex" 0 "$rc" "$out"
wf_assert_eq "T1b.4 2-agent claude+codex auditor output" "MOCK_CODEX_OK" "$(cat "${OUT_DIR}/t1b-audit.md")"

# --- T1c: 2-Agent (agy,codex): host=agy, planner=agy, auditor=codex ---
cfg_2ax="${WF_TEST_TMP}/cfg-2ax.conf"
write_default_cfg "$cfg_2ax" "agy,codex"

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1c-plan.md" --config "$cfg_2ax" --dry-run 2>&1) || rc=$?
wf_assert_rc "T1c.1 2-agent agy+codex planner dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T1c.2 2-agent agy+codex planner dry-run reports host-subtask" "$out" '\[DRY-RUN\] isolation: host-subtask'
wf_assert_contains "T1c.3 2-agent agy+codex planner dry-run reports agent agy" "$out" '\[DRY-RUN\] agent: agy'

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1c-plan.md" --config "$cfg_2ax" 2>&1) || rc=$?
wf_assert_rc "T1c.4 2-agent agy+codex planner non-dry-run exits 5" 5 "$rc" "$out"
wf_assert_contains "T1c.5 agy exit 5 includes prompt-file path" "$out" "prompt\.txt"
wf_assert_contains "T1c.6 agy exit 5 includes output path" "$out" "t1c-plan\.md"
wf_assert_contains "T1c.7 agy exit 5 explains host-subtask isolation" "$out" "host"

rm -f "$CODEX_LOG" "${OUT_DIR}/t1c-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1c-audit.md" --config "$cfg_2ax" 2>&1) || rc=$?
wf_assert_rc "T1c.8 2-agent agy+codex auditor dispatches to codex" 0 "$rc" "$out"

# --- T1d: 2-Agent (agy,claude): host=agy, planner=agy, auditor=claude ---
cfg_2ac="${WF_TEST_TMP}/cfg-2ac.conf"
write_default_cfg "$cfg_2ac" "agy,claude"

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1d-plan.md" --config "$cfg_2ac" 2>&1) || rc=$?
wf_assert_rc "T1d.1 2-agent agy+claude planner exits 5" 5 "$rc" "$out"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t1d-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1d-audit.md" --config "$cfg_2ac" 2>&1) || rc=$?
wf_assert_rc "T1d.2 2-agent agy+claude auditor dispatches to claude" 0 "$rc" "$out"
wf_assert_eq "T1d.3 2-agent agy+claude auditor output" "MOCK_CLAUDE_OK" "$(cat "${OUT_DIR}/t1d-audit.md")"

# --- T1e: 1-Agent (claude) — auditor == host anti-self-review ---
cfg_1c="${WF_TEST_TMP}/cfg-1c.conf"
write_default_cfg "$cfg_1c" "claude"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t1e-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1e-audit.md" --config "$cfg_1c" 2>&1) || rc=$?
wf_assert_rc "T1e.1 1-agent claude auditor (host==auditor) runs fresh process" 0 "$rc" "$out"
claude_args=$(cat "$CLAUDE_LOG")
wf_assert_contains "T1e.2 1-agent claude auditor has --permission-mode" "$claude_args" '^ARG=--permission-mode$'
wf_assert_contains "T1e.3 1-agent claude auditor has plan" "$claude_args" '^ARG=plan$'
wf_assert_contains "T1e.4 1-agent claude auditor has --no-session-persistence" "$claude_args" '^ARG=--no-session-persistence$'
wf_assert_not_contains "T1e.4b 1-agent claude auditor does not pass -- in argv" "$claude_args" '^ARG=--$'
wf_assert_contains "T1e.4c 1-agent claude auditor passes prompt via stdin" "$claude_args" '^DATA=Review the target workspace strictly read-only\.$'
assert_no_continuation_flags "T1e.5 1-agent claude auditor" "$claude_args"

# --- T1f: 1-Agent (codex) — auditor == host anti-self-review ---
cfg_1x="${WF_TEST_TMP}/cfg-1x.conf"
write_default_cfg "$cfg_1x" "codex"

rm -f "$CODEX_LOG" "${OUT_DIR}/t1f-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1f-audit.md" --config "$cfg_1x" 2>&1) || rc=$?
wf_assert_rc "T1f.1 1-agent codex auditor (host==auditor) runs fresh process" 0 "$rc" "$out"
codex_args=$(cat "$CODEX_LOG")
wf_assert_contains "T1f.2 1-agent codex auditor has -s" "$codex_args" '^ARG=-s$'
wf_assert_contains "T1f.3 1-agent codex auditor has read-only" "$codex_args" '^ARG=read-only$'
wf_assert_not_contains "T1f.3b 1-agent codex auditor does not pass -- in argv" "$codex_args" '^ARG=--$'
wf_assert_contains "T1f.3c 1-agent codex auditor passes prompt via stdin" "$codex_args" '^DATA=Review the target workspace strictly read-only\.$'
assert_no_continuation_flags "T1f.4 1-agent codex auditor" "$codex_args"

# --- T1g: 1-Agent (agy) ---
cfg_1a="${WF_TEST_TMP}/cfg-1a.conf"
write_default_cfg "$cfg_1a" "agy"

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1g-audit.md" --config "$cfg_1a" --dry-run 2>&1) || rc=$?
wf_assert_rc "T1g.1 1-agent agy auditor dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T1g.2 1-agent agy auditor dry-run isolation: host-subtask" "$out" '\[DRY-RUN\] isolation: host-subtask'

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1g-audit.md" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T1g.3 1-agent agy auditor non-dry-run exits 5" 5 "$rc" "$out"

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role reviewer --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1g-review.md" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T1g.4 1-agent agy reviewer non-dry-run exits 5" 5 "$rc" "$out"

# ============================================================
# Section 2: Explicit role.reviewer overrides fallback
# ============================================================
cfg_rev="${WF_TEST_TMP}/cfg-rev.conf"
wf_cfg_write "$cfg_rev" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "claude" "teamwork-workflow"

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role reviewer --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t2-review.md" --config "$cfg_rev" --dry-run 2>&1) || rc=$?
wf_assert_rc "T2.1 explicit role.reviewer dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T2.2 explicit role.reviewer resolves to claude instead of auditor codex" "$out" '\[DRY-RUN\] agent: claude'

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t2-review.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role reviewer --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t2-review.md" --config "$cfg_rev" 2>&1) || rc=$?
wf_assert_rc "T2.3 explicit role.reviewer executes claude" 0 "$rc" "$out"
wf_assert_eq "T2.4 explicit role.reviewer output content" "MOCK_CLAUDE_OK" "$(cat "${OUT_DIR}/t2-review.md")"

# ============================================================
# Section 3: Explicit --agent mode (no config file required)
# ============================================================
rm -f "${OUT_DIR}/t3-plan.md" "${OUT_DIR}/t3-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t3-plan.md" 2>&1) || rc=$?
wf_assert_rc "T3.1 --agent claude works without config file" 0 "$rc" "$out"
wf_assert_eq "T3.2 --agent claude output content" "MOCK_CLAUDE_OK" "$(cat "${OUT_DIR}/t3-plan.md")"

rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t3-audit.md" 2>&1) || rc=$?
wf_assert_rc "T3.3 --agent codex works without config file" 0 "$rc" "$out"
wf_assert_eq "T3.4 --agent codex output content" "MOCK_CODEX_OK" "$(cat "${OUT_DIR}/t3-audit.md")"

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role auditor --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t3-agy.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.5 --agent agy --dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T3.6 --agent agy --dry-run shows host-subtask" "$out" '\[DRY-RUN\] isolation: host-subtask'

rc=0
out=$(PATH="$MOCK_PATH" "$DISPATCH" --role auditor --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t3-agy.md" 2>&1) || rc=$?
wf_assert_rc "T3.7 --agent agy non-dry-run exits 5" 5 "$rc" "$out"

# ============================================================
# Section 4: --model > --tier > omitted precedence & invalid --tier
# ============================================================
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.1 claude no tier/model dry-run succeeds without CLI in PATH" 0 "$rc" "$out"
wf_assert_contains "T4.2 dry-run shows isolation: external-cli" "$out" '\[DRY-RUN\] isolation: external-cli'
wf_assert_contains "T4.2b claude dry-run command ends with < <prompt>" "$out" '^\[DRY-RUN\] command:.* < <prompt>$'
wf_assert_not_contains "T4.3 claude omitted tier/model has no --model flag" "$out" '[[:space:]]--model([[:space:]]|$)'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --tier default --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.4 claude --tier default dry-run exits 0" 0 "$rc" "$out"
wf_assert_not_contains "T4.5 claude --tier default omits --model" "$out" '[[:space:]]--model([[:space:]]|$)'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --tier high --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.6 claude --tier high dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T4.7 claude --tier high adds --model opus" "$out" '[[:space:]]--model opus([[:space:]]|$)'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --tier fast --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.8 claude --tier fast dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T4.9 claude --tier fast adds --model sonnet" "$out" '[[:space:]]--model sonnet([[:space:]]|$)'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --tier lite --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.10 claude --tier lite dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T4.11 claude --tier lite adds --model haiku" "$out" '[[:space:]]--model haiku([[:space:]]|$)'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --tier high --model custom-x --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.12 --model overrides --tier high" 0 "$rc" "$out"
wf_assert_contains "T4.13 --model custom-x present" "$out" '[[:space:]]--model custom-x([[:space:]]|$)'
wf_assert_not_contains "T4.14 --tier high model opus not present when --model set" "$out" 'opus'

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --tier high --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.15 codex --tier high dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T4.15b codex dry-run command ends with < <prompt>" "$out" '^\[DRY-RUN\] command:.* < <prompt>$'
wf_assert_not_contains "T4.16 codex empty tier_model omits -m" "$out" ' -m '

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --tier high --model o3-mini --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.17 codex --model o3-mini dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T4.18 codex --model adds -m o3-mini" "$out" ' -m o3-mini'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --tier ultra --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.19 invalid --tier returns exit 1" 1 "$rc" "$out"

# ============================================================
# Section 5: Negative cases — Exit 1, Exit 2, Exit 3
# ============================================================

# Exit 1: usage / argument errors
rc=0
out=$("$DISPATCH" --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/x.md" 2>&1) || rc=$?
wf_assert_rc "T5.1 missing --role returns exit 1" 1 "$rc" "$out"

rc=0
out=$("$DISPATCH" --role invalid --agent claude --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/x.md" 2>&1) || rc=$?
wf_assert_rc "T5.2 invalid --role returns exit 1" 1 "$rc" "$out"

rc=0
out=$("$DISPATCH" --role planner --agent claude --workdir "${WF_TEST_TMP}/no-such-dir" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/x.md" 2>&1) || rc=$?
wf_assert_rc "T5.3 nonexistent workdir returns exit 1" 1 "$rc" "$out"

rc=0
out=$("$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" --prompt-file "${WF_TEST_TMP}/no-such-prompt.txt" --output "${OUT_DIR}/x.md" 2>&1) || rc=$?
wf_assert_rc "T5.4 nonexistent prompt-file returns exit 1" 1 "$rc" "$out"

rc=0
out=$("$DISPATCH" --bogus-flag 2>&1) || rc=$?
wf_assert_rc "T5.5 unknown option returns exit 1" 1 "$rc" "$out"

# Exit 2: config missing (default path & explicit --config) / invalid / unknown agent
rc=0
out=$("$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/x.md" 2>&1) || rc=$?
wf_assert_rc "T5.6a missing default config file returns exit 2" 2 "$rc" "$out"
wf_assert_contains "T5.6b missing default config points to install.sh" "$out" 'install\.sh'

rc=0
out=$("$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/x.md" --config "${WF_TEST_TMP}/missing-roles.conf" 2>&1) || rc=$?
wf_assert_rc "T5.6 missing --config file returns exit 2" 2 "$rc" "$out"
wf_assert_contains "T5.7 missing --config message points to install.sh" "$out" 'install\.sh'

# WORKFLOW_CONFIG env var pickup when --config is omitted
rc=0
out=$(WORKFLOW_CONFIG="$cfg_3" PATH="$CLEAN_BIN" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t5-envcfg.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T5.7b WORKFLOW_CONFIG env var resolves config when --config omitted" 0 "$rc" "$out"
wf_assert_contains "T5.7c WORKFLOW_CONFIG resolves planner to claude" "$out" '\[DRY-RUN\] agent: claude'

bad_cfg="${WF_TEST_TMP}/bad-roles.conf"
printf '%s\n' \
  "version=1" \
  "repo_root=${REPO_ROOT}" \
  "agents=claude" \
  "role.host=claude" \
  "role.planner=claude" \
  "skills=teamwork-workflow" \
  > "$bad_cfg"
rc=0
out=$("$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/x.md" --config "$bad_cfg" 2>&1) || rc=$?
wf_assert_rc "T5.8 invalid config (missing role.auditor) returns exit 2" 2 "$rc" "$out"

rc=0
out=$("$DISPATCH" --role auditor --agent unregistered_bot --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/x.md" 2>&1) || rc=$?
wf_assert_rc "T5.9 unknown --agent returns exit 2" 2 "$rc" "$out"

# Exit 3: CLI binary missing in PATH
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t5-nocli-c.md" 2>&1) || rc=$?
wf_assert_rc "T5.10 missing claude CLI returns exit 3" 3 "$rc" "$out"
wf_assert_contains "T5.11 missing claude CLI message mentions claude" "$out" 'claude'

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t5-nocli-x.md" 2>&1) || rc=$?
wf_assert_rc "T5.12 missing codex CLI returns exit 3" 3 "$rc" "$out"
wf_assert_contains "T5.13 missing codex CLI message mentions codex" "$out" 'codex'

# ============================================================
# Section 6: Guardrail violations — Exit 4 (tampered adapters)
# ============================================================
BAD_AGENTS_DIR="${WF_TEST_TMP}/bad-agents.d"
mkdir -p "$BAD_AGENTS_DIR"
cp "${REPO_ROOT}/agents.d/"*.sh "$BAD_AGENTS_DIR/"

make_tampered_adapter() {
  local id="$1"
  local readonly_cli="$2"
  local argv_body="$3"
  local cli_bin="claude"
  local model_flag="--model"
  local tier_body="return 0"
  if [ "$#" -ge 4 ] && [ -n "$4" ]; then
    cli_bin="$4"
  fi
  if [ "$#" -ge 5 ]; then
    model_flag="$5"
  fi
  if [ "$#" -ge 6 ] && [ -n "$6" ]; then
    tier_body="$6"
  fi
  printf '%s\n' \
    "#!/usr/bin/env bash" \
    "agent_${id}_label() { printf '%s\\n' \"Tampered ${id}\"; }" \
    "agent_${id}_skills_subdir() { printf '%s\\n' \".${id}/skills\"; }" \
    "agent_${id}_cli_bin() { printf '%s\\n' \"${cli_bin}\"; }" \
    "agent_${id}_readonly_cli() { printf '%s\\n' \"${readonly_cli}\"; }" \
    "agent_${id}_readonly_argv() {" \
    "${argv_body}" \
    "}" \
    "agent_${id}_tier_model() { ${tier_body}; }" \
    "agent_${id}_model_flag() { printf '%s\\n' \"${model_flag}\"; }" \
    "agent_${id}_output_mode() { printf '%s\\n' \"stdout\"; }" \
    > "${BAD_AGENTS_DIR}/${id}.sh"
}

make_tampered_adapter "bad_resume" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--resume" "sess-1"'
make_tampered_adapter "bad_resume_eq" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--resume=sess-1"'
make_tampered_adapter "bad_shortr" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "-r" "session-1"'
make_tampered_adapter "bad_shortr_eq" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "-r=session-1"'
make_tampered_adapter "bad_continue" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--continue"'
make_tampered_adapter "bad_continue_eq" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--continue=1"'
make_tampered_adapter "bad_shortc" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "-c"'
make_tampered_adapter "bad_session" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--session-id=1234"'
make_tampered_adapter "bad_fork_session" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--fork-session"'
make_tampered_adapter "bad_from_pr" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--from-pr" "42"'
make_tampered_adapter "bad_codex_resume" "yes" 'printf "%s\n" "codex" "exec" "resume" "-s" "read-only"' "codex"
make_tampered_adapter "bad_codex_fork" "yes" 'printf "%s\n" "codex" "exec" "fork" "-s" "read-only"' "codex"
make_tampered_adapter "bad_claude_attach" "yes" 'printf "%s\n" "claude" "attach" "sess-1" "--permission-mode" "plan"'
make_tampered_adapter "bad_claude_respawn" "yes" 'printf "%s\n" "claude" "respawn" "--permission-mode" "plan"'
make_tampered_adapter "bad_teleport" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--teleport" "session-1"'
make_tampered_adapter "bad_teleport_eq" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--teleport=session-1"'
make_tampered_adapter "bad_cloud" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--cloud" "sess-1"'
make_tampered_adapter "bad_cloud_eq" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--cloud=sess-1"'
make_tampered_adapter "bad_remote" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--remote" "http://localhost"' "codex"
make_tampered_adapter "bad_remote_eq" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--remote=http://localhost"' "codex"
make_tampered_adapter "bad_remote_ctrl" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--remote-control" "ctrl-1"'
make_tampered_adapter "bad_remote_ctrl_eq" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--remote-control=ctrl-1"'
make_tampered_adapter "bad_config_sb" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--config" "sandbox_permissions=workspace-write"' "codex"
make_tampered_adapter "bad_config_eq" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--config=sandbox_permissions=workspace-write"' "codex"
make_tampered_adapter "bad_codex_shortc" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "-c" "sandbox_permissions=workspace-write"' "codex"
make_tampered_adapter "bad_codex_shortc_attached" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "-csandbox_permissions=workspace-write"' "codex"
make_tampered_adapter "bad_bypass_sandbox" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--dangerously-bypass-approvals-and-sandbox"' "codex"
make_tampered_adapter "bad_bypass_hook_trust" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--dangerously-bypass-hook-trust"' "codex"
make_tampered_adapter "bad_approve_for_me" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--approve-for-me"' "codex"
make_tampered_adapter "bad_trust" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--trust"' "codex"
make_tampered_adapter "bad_add_dir" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--add-dir" "/tmp"'
make_tampered_adapter "bad_add_dir_eq" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--add-dir=/tmp"' "codex"
make_tampered_adapter "bad_optval_teleport" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "-o" "--teleport"' "codex"
make_tampered_adapter "bad_override_s_attached" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "-sother-mode"' "codex"
make_tampered_adapter "bad_skip_perms" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--dangerously-skip-permissions"'
make_tampered_adapter "bad_allow_skip_perms" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--allow-dangerously-skip-permissions"'
make_tampered_adapter "bad_full_auto" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--full-auto"' "codex"
make_tampered_adapter "bad_yolo" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--yolo"' "codex"
make_tampered_adapter "bad_noro" "yes" 'printf "%s\n" "claude" "-p" "--tools" "Read,Glob,Grep"'
make_tampered_adapter "bad_write_sb" "yes" 'printf "%s\n" "claude" "exec" "-s" "workspace-write"'
make_tampered_adapter "bad_dual_sb" "yes" 'printf "%s\n" "claude" "exec" "-s" "read-only" "-s" "workspace-write"'
make_tampered_adapter "bad_override_sb" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--sandbox" "workspace-write"' "codex"
make_tampered_adapter "bad_override_sb_eq" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--sandbox=workspace-write"' "codex"
make_tampered_adapter "bad_override_s_eq" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "-s=danger-full-access"' "codex"
make_tampered_adapter "bad_danger_sb" "yes" 'printf "%s\n" "claude" "exec" "--sandbox=danger-full-access"'
make_tampered_adapter "bad_perm" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "bypassPermissions"'
make_tampered_adapter "bad_override_perm" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--permission-mode" "bypassPermissions"'
make_tampered_adapter "bad_override_perm_eq" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--permission-mode=acceptEdits"'
make_tampered_adapter "bad_bin" "yes" 'printf "%s\n" "otherbin" "-p" "--permission-mode" "plan"'
make_tampered_adapter "bad_empty_argv" "yes" 'return 0'
make_tampered_adapter "bad_ro_mode" "no" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan"'
make_tampered_adapter "bad_dd_smuggle" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--" "--continue"'
make_tampered_adapter "bad_dd_only" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--"' "codex"
make_tampered_adapter "bad_dd_optval" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "-o" "--"' "codex"

for bad_id in \
  bad_resume bad_resume_eq bad_shortr bad_shortr_eq bad_continue bad_continue_eq \
  bad_shortc bad_session bad_fork_session bad_from_pr bad_codex_resume \
  bad_codex_fork bad_claude_attach bad_claude_respawn bad_teleport bad_teleport_eq \
  bad_cloud bad_cloud_eq bad_remote bad_remote_eq bad_remote_ctrl bad_remote_ctrl_eq \
  bad_config_sb bad_config_eq bad_codex_shortc bad_codex_shortc_attached \
  bad_bypass_sandbox bad_bypass_hook_trust bad_approve_for_me bad_trust \
  bad_add_dir bad_add_dir_eq bad_optval_teleport bad_override_s_attached \
  bad_skip_perms bad_allow_skip_perms bad_full_auto bad_yolo \
  bad_noro bad_write_sb bad_dual_sb bad_override_sb bad_override_sb_eq \
  bad_override_s_eq bad_danger_sb bad_perm bad_override_perm bad_override_perm_eq \
  bad_bin bad_empty_argv bad_ro_mode \
  bad_dd_smuggle bad_dd_only bad_dd_optval; do
  rc=0
  out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$MOCK_PATH" \
    "$DISPATCH" --role auditor --agent "$bad_id" --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-${bad_id}.md" 2>&1) || rc=$?
  wf_assert_rc "T6 guardrail rejects ${bad_id} with exit 4" 4 "$rc" "$out"
done

# Malicious model_flag and model value injection tests (B2)
make_tampered_adapter "bad_mflag_sandbox" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only"' "codex" "--sandbox"
make_tampered_adapter "bad_mflag_perm" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan"' "claude" "--permission-mode"
make_tampered_adapter "bad_mflag_short_s" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only"' "codex" "-s"
make_tampered_adapter "bad_tier_inject" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan"' "claude" "--model" 'printf "%s\n" "-s"'

rc=0
out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$MOCK_PATH" \
  "$DISPATCH" --role auditor --agent bad_mflag_sandbox --model workspace-write --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-mflag-sb.md" 2>&1) || rc=$?
wf_assert_rc "T6.12 malicious model_flag=--sandbox with --model workspace-write exits 4" 4 "$rc" "$out"

rc=0
out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$CLEAN_BIN" \
  "$DISPATCH" --role auditor --agent bad_mflag_sandbox --model workspace-write --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-mflag-sb-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.13 malicious model_flag=--sandbox also exits 4 on --dry-run" 4 "$rc" "$out"

rc=0
out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$MOCK_PATH" \
  "$DISPATCH" --role auditor --agent bad_mflag_perm --model bypassPermissions --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-mflag-perm.md" 2>&1) || rc=$?
wf_assert_rc "T6.14 malicious model_flag=--permission-mode exits 4" 4 "$rc" "$out"

rc=0
out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$MOCK_PATH" \
  "$DISPATCH" --role auditor --agent bad_mflag_short_s --model workspace-write --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-mflag-s.md" 2>&1) || rc=$?
wf_assert_rc "T6.15 malicious model_flag=-s exits 4" 4 "$rc" "$out"

rc=0
out=$(PATH="$MOCK_PATH" \
  "$DISPATCH" --role planner --agent claude --model -s --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-model-inject.md" 2>&1) || rc=$?
wf_assert_rc "T6.16 --model -s flag injection exits 4" 4 "$rc" "$out"

rc=0
out=$(PATH="$CLEAN_BIN" \
  "$DISPATCH" --role planner --agent claude --model -s --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-model-inject-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.17 --model -s flag injection also exits 4 on --dry-run" 4 "$rc" "$out"

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --model --dangerously-bypass-approvals-and-sandbox --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-model-inject-x.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.18 --model starting with -- on codex exits 4" 4 "$rc" "$out"

rc=0
out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$CLEAN_BIN" \
  "$DISPATCH" --role auditor --agent bad_tier_inject --tier high --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-tier-inject.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.19 adapter tier_model returning -s exits 4" 4 "$rc" "$out"

# Valid third-party adapters using --read-only / --readonly and known option values pass guardrails
make_tampered_adapter "good_ro_dash" "yes" 'printf "%s\n" "claude" "--read-only"'
make_tampered_adapter "good_ro_plain" "yes" 'printf "%s\n" "claude" "--readonly"'
make_tampered_adapter "good_optval_subcmd" "yes" 'printf "%s\n" "codex" "exec" "-C" "fork" "-s" "read-only" "-o" "resume"' "codex"
make_tampered_adapter "good_claude_optval" "yes" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--tools" "attach" "--output-format" "respawn"'

for good_id in good_ro_dash good_ro_plain good_optval_subcmd good_claude_optval; do
  rc=0
  out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$CLEAN_BIN" \
    "$DISPATCH" --role auditor --agent "$good_id" --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-${good_id}.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T6 valid readonly adapter ${good_id} passes guardrails" 0 "$rc" "$out"
done

# Guardrail also blocks tampered adapter during --dry-run
rc=0
out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$CLEAN_BIN" \
  "$DISPATCH" --role auditor --agent bad_resume --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.11 guardrail also rejects tampered adapter on --dry-run (exit 4)" 4 "$rc" "$out"

rc=0
out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$CLEAN_BIN" \
  "$DISPATCH" --role auditor --agent bad_teleport --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-dry-teleport.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.20 guardrail also rejects tampered --teleport adapter on --dry-run (exit 4)" 4 "$rc" "$out"

rc=0
out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$CLEAN_BIN" \
  "$DISPATCH" --role auditor --agent bad_dd_smuggle --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-dry-dd.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.21 guardrail also rejects tampered -- adapter on --dry-run (exit 4)" 4 "$rc" "$out"

# ============================================================
# Section 7: Symlink invocation (R10)
# ============================================================
SYM_DIR="${WF_TEST_TMP}/sym-bin"
mkdir -p "$SYM_DIR"
ln -s "$DISPATCH" "${SYM_DIR}/wf-dispatch-link"
ln -s "${SYM_DIR}/wf-dispatch-link" "${SYM_DIR}/wf-dispatch-chain"

rm -f "${OUT_DIR}/t7-sym.md"
rc=0
out=$(PATH="$MOCK_PATH" "${SYM_DIR}/wf-dispatch-chain" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t7-sym.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.1 chained symlink invocation resolves repo root and succeeds" 0 "$rc" "$out"
wf_assert_eq "T7.2 chained symlink invocation writes output" "MOCK_CLAUDE_OK" "$(cat "${OUT_DIR}/t7-sym.md")"

# ============================================================
# Section 8: Non-git workdir + GIT_CEILING_DIRECTORIES (codex)
# ============================================================
rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$NONGIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-nongit.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.1 codex non-git dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T8.2 codex non-git adds --skip-git-repo-check" "$out" '[[:space:]]--skip-git-repo-check([[:space:]]|$)'

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-git.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.3 codex git dry-run exits 0" 0 "$rc" "$out"
wf_assert_not_contains "T8.4 codex git omits --skip-git-repo-check" "$out" '[[:space:]]--skip-git-repo-check([[:space:]]|$)'

rm -f "$CODEX_LOG" "${OUT_DIR}/t8-exec.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$NONGIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-exec.md" 2>&1) || rc=$?
wf_assert_rc "T8.5 codex non-git execution succeeds" 0 "$rc" "$out"
wf_assert_contains "T8.6 codex non-git execution passes --skip-git-repo-check" "$(cat "$CODEX_LOG")" '^ARG=--skip-git-repo-check$'

# ============================================================
# Section 9: Execution error handling & workdir cwd
# ============================================================
rm -f "${OUT_DIR}/t9-fail.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_EXIT=7 \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t9-fail.md" 2>&1) || rc=$?
wf_assert_rc "T9.1 stdout mode propagates CLI exit code" 7 "$rc" "$out"
if [ ! -e "${OUT_DIR}/t9-fail.md" ]; then
  wf_test_pass "T9.2 failed stdout execution does not create output file"
else
  wf_test_fail "T9.2 failed stdout execution does not create output file" "file exists"
fi

rm -f "${OUT_DIR}/t9-empty.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_EMPTY=1 \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t9-empty.md" 2>&1) || rc=$?
wf_assert_rc_nonzero "T9.3 empty stdout fails non-zero" "$rc" "$out"
if [ ! -e "${OUT_DIR}/t9-empty.md" ]; then
  wf_test_pass "T9.4 empty stdout does not create output file"
else
  wf_test_fail "T9.4 empty stdout does not create output file" "file exists"
fi

leftover_tmp=$(find "$OUT_DIR" -maxdepth 1 -name '*tmp*' | wc -l | tr -d ' ')
wf_assert_eq "T9.5 failed/empty stdout executions leave no temp files" "0" "$leftover_tmp"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t9-cwd.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t9-cwd.md" 2>&1) || rc=$?
wf_assert_rc "T9.6 stdout execution runs successfully for cwd check" 0 "$rc" "$out"
expected_git_pwd=$(cd -P "$GIT_WORK" && pwd)
actual_claude_pwd=$(sed -n 's/^PWD=//p' "$CLAUDE_LOG")
actual_claude_pwd_phys=$(cd -P "$actual_claude_pwd" && pwd)
wf_assert_eq "T9.7 stdout mode executes inside workdir" "$expected_git_pwd" "$actual_claude_pwd_phys"

rm -f "${OUT_DIR}/t9-codex-fail.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_EXIT=9 GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t9-codex-fail.md" 2>&1) || rc=$?
wf_assert_rc "T9.8 file mode propagates CLI exit code" 9 "$rc" "$out"

for retry in MOCK_CODEX_EXIT=9 MOCK_CODEX_NO_FILE=1 MOCK_CODEX_EMPTY=1; do
  retry_file="${OUT_DIR}/retry.md"
  printf 'original\n' > "$retry_file"
  rc=0
  out=$(env PATH="$MOCK_PATH" "$retry" "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "$retry_file" 2>&1) || rc=$?
  wf_assert_rc_nonzero "Retry with $retry fails" "$rc" "$out"
  wf_assert_eq "Retry with $retry preserves report" "original" "$(cat "$retry_file" 2>/dev/null || true)"
done

# S1: file mode CLI exits 0 without creating file or creating empty file -> exit 1
rm -f "${OUT_DIR}/t9-codex-nofile.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_NO_FILE=1 GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t9-codex-nofile.md" 2>&1) || rc=$?
wf_assert_rc "T9.8a file mode CLI exit 0 without output file returns exit 1" 1 "$rc" "$out"
wf_assert_contains "T9.8b file mode missing output reports error" "$out" 'missing or empty output file'
if [ ! -e "${OUT_DIR}/t9-codex-nofile.md" ]; then
  wf_test_pass "T9.8c file mode missing output leaves no output file"
else
  wf_test_fail "T9.8c file mode missing output leaves no output file" "file exists"
fi

rm -f "${OUT_DIR}/t9-codex-empty.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_EMPTY=1 GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t9-codex-empty.md" 2>&1) || rc=$?
wf_assert_rc "T9.8d file mode CLI exit 0 with empty output file returns exit 1" 1 "$rc" "$out"
wf_assert_contains "T9.8e file mode empty output reports error" "$out" 'missing or empty output file'
if [ ! -e "${OUT_DIR}/t9-codex-empty.md" ]; then
  wf_test_pass "T9.8f file mode empty output cleans up empty file"
else
  wf_test_fail "T9.8f file mode empty output cleans up empty file" "file exists"
fi

# Workdir containing spaces stays a single argv element + nested output dir creation
SPACE_WORK="${WF_TEST_TMP}/dir with spaces"
mkdir -p "$SPACE_WORK"
rm -f "$CODEX_LOG"
rm -rf "${OUT_DIR}/nested"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$SPACE_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/nested/deep/t9-space.md" 2>&1) || rc=$?
wf_assert_rc "T9.9 workdir with spaces and nested output dir succeeds" 0 "$rc" "$out"
wf_assert_contains "T9.10 workdir with spaces preserved as single arg" "$(cat "$CODEX_LOG")" "ARG=.*/dir with spaces$"
wf_assert_eq "T9.11 nested output dir file created" "MOCK_CODEX_OK" "$(cat "${OUT_DIR}/nested/deep/t9-space.md")"

# ============================================================
# Section 10: Prompt option-terminator (--) safety (B1 r3)
# ============================================================
PROMPT_CONTINUE="${WF_TEST_TMP}/prompt-continue.txt"
PROMPT_HELP="${WF_TEST_TMP}/prompt-help.txt"
printf '%s\n' '--continue' > "$PROMPT_CONTINUE"
printf '%s\n' '--help' > "$PROMPT_HELP"

# Verify mock CLIs themselves reject unescaped --continue / --help before --
rc=0
out=$("${MOCK_BIN}/claude" -p --continue 2>&1) || rc=$?
wf_assert_rc_nonzero "T10.1 mock claude rejects unescaped --continue without --" "$rc" "$out"

rc=0
out=$("${MOCK_BIN}/claude" -p --help 2>&1) || rc=$?
wf_assert_rc_nonzero "T10.2 mock claude rejects unescaped --help without --" "$rc" "$out"

rc=0
out=$("${MOCK_BIN}/codex" exec --continue 2>&1) || rc=$?
wf_assert_rc_nonzero "T10.3 mock codex rejects unescaped --continue without --" "$rc" "$out"

rc=0
out=$("${MOCK_BIN}/codex" exec --help 2>&1) || rc=$?
wf_assert_rc_nonzero "T10.4 mock codex rejects unescaped --help without --" "$rc" "$out"

# stdout mode (claude) with --continue prompt
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t10-claude-continue.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_CONTINUE" --output "${OUT_DIR}/t10-claude-continue.md" 2>&1) || rc=$?
wf_assert_rc "T10.5 stdout mode (claude) with --continue prompt exits 0" 0 "$rc" "$out"
wf_assert_eq "T10.6 stdout mode (claude) with --continue prompt writes output" "MOCK_CLAUDE_OK" "$(cat "${OUT_DIR}/t10-claude-continue.md")"
claude_args=$(cat "$CLAUDE_LOG")
wf_assert_not_contains "T10.7 claude --continue prompt does not pass -- in argv" "$claude_args" '^ARG=--$'
wf_assert_not_contains "T10.8 claude --continue prompt has no --continue in argv" "$claude_args" '^OPT=--continue$'
wf_assert_contains "T10.9 claude --continue prompt passes --continue via stdin" "$claude_args" '^DATA=--continue$'
wf_assert_not_contains "T10.10 claude --continue prompt never places --continue in ARG" "$claude_args" '^ARG=--continue$'

# stdout mode (claude) with --help prompt
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t10-claude-help.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_HELP" --output "${OUT_DIR}/t10-claude-help.md" 2>&1) || rc=$?
wf_assert_rc "T10.11 stdout mode (claude) with --help prompt exits 0" 0 "$rc" "$out"
wf_assert_eq "T10.12 stdout mode (claude) with --help prompt writes output" "MOCK_CLAUDE_OK" "$(cat "${OUT_DIR}/t10-claude-help.md")"
claude_args=$(cat "$CLAUDE_LOG")
wf_assert_not_contains "T10.13 claude --help prompt does not pass -- in argv" "$claude_args" '^ARG=--$'
wf_assert_not_contains "T10.14 claude --help prompt has no --help in argv" "$claude_args" '^OPT=--help$'
wf_assert_contains "T10.15 claude --help prompt passes --help via stdin" "$claude_args" '^DATA=--help$'

# file mode (codex) with --continue prompt
rm -f "$CODEX_LOG" "${OUT_DIR}/t10-codex-continue.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_CONTINUE" --output "${OUT_DIR}/t10-codex-continue.md" 2>&1) || rc=$?
wf_assert_rc "T10.16 file mode (codex) with --continue prompt exits 0" 0 "$rc" "$out"
wf_assert_eq "T10.17 file mode (codex) with --continue prompt writes output" "MOCK_CODEX_OK" "$(cat "${OUT_DIR}/t10-codex-continue.md")"
codex_args=$(cat "$CODEX_LOG")
wf_assert_not_contains "T10.18 codex --continue prompt does not pass -- in argv" "$codex_args" '^ARG=--$'
wf_assert_not_contains "T10.19 codex --continue prompt has no --continue in argv" "$codex_args" '^OPT=--continue$'
wf_assert_contains "T10.20 codex --continue prompt passes --continue via stdin" "$codex_args" '^DATA=--continue$'
wf_assert_not_contains "T10.21 codex --continue prompt never places --continue in ARG" "$codex_args" '^ARG=--continue$'

# file mode (codex) with --help prompt
rm -f "$CODEX_LOG" "${OUT_DIR}/t10-codex-help.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_HELP" --output "${OUT_DIR}/t10-codex-help.md" 2>&1) || rc=$?
wf_assert_rc "T10.22 file mode (codex) with --help prompt exits 0" 0 "$rc" "$out"
wf_assert_eq "T10.23 file mode (codex) with --help prompt writes output" "MOCK_CODEX_OK" "$(cat "${OUT_DIR}/t10-codex-help.md")"
codex_args=$(cat "$CODEX_LOG")
wf_assert_not_contains "T10.24 codex --help prompt does not pass -- in argv" "$codex_args" '^ARG=--$'
wf_assert_not_contains "T10.25 codex --help prompt has no --help in argv" "$codex_args" '^OPT=--help$'
wf_assert_contains "T10.26 codex --help prompt passes --help via stdin" "$codex_args" '^DATA=--help$'

# ============================================================
# Section 11: Windows Codex sandbox --config allowlist (M8.5)
# ============================================================
is_win_host=0
case "$(uname -s 2>/dev/null || true)" in
  MINGW*|MSYS*|CYGWIN*) is_win_host=1 ;;
esac

rc=0
out=$(PATH="$CLEAN_BIN" WF_TEST_FORCE_WINDOWS=0 GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t11-posix.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T11.1 codex dry-run exits 0" 0 "$rc" "$out"
if [ "$is_win_host" -eq 0 ]; then
  wf_assert_not_contains "T11.2 non-Windows codex dry-run omits --config" "$out" '[[:space:]]--config([[:space:]]|$)'
else
  wf_assert_contains "T11.2 Windows codex dry-run includes --config windows.sandbox=unelevated" "$out" '[[:space:]]--config[[:space:]]+.*windows\.sandbox=.*unelevated'
fi

rc=0
out=$(PATH="$CLEAN_BIN" WF_TEST_FORCE_WINDOWS=1 GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t11-win-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T11.3 WF_TEST_FORCE_WINDOWS=1 codex dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T11.4 WF_TEST_FORCE_WINDOWS=1 codex dry-run includes --config" "$out" '[[:space:]]--config[[:space:]]'
wf_assert_contains "T11.5 WF_TEST_FORCE_WINDOWS=1 codex dry-run includes windows.sandbox=unelevated" "$out" '[[:space:]]--config[[:space:]]+.*windows\.sandbox=.*unelevated'

rm -f "$CODEX_LOG" "${OUT_DIR}/t11-win-exec.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" WF_TEST_FORCE_WINDOWS=1 GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t11-win-exec.md" 2>&1) || rc=$?
wf_assert_rc "T11.6 WF_TEST_FORCE_WINDOWS=1 codex execution exits 0" 0 "$rc" "$out"
codex_args=$(cat "$CODEX_LOG")
wf_assert_contains "T11.7 WF_TEST_FORCE_WINDOWS=1 codex argv passes --config" "$codex_args" '^ARG=--config$'
wf_assert_contains "T11.8 WF_TEST_FORCE_WINDOWS=1 codex argv passes windows.sandbox=\"unelevated\"" "$codex_args" '^ARG=windows\.sandbox="unelevated"$'

# Guardrail still rejects non-allowlisted --config values, --config=..., -c ..., missing arg, and missing -s read-only
make_tampered_adapter "bad_config_win_off" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--config" "windows.sandbox=\"off\""' "codex"
make_tampered_adapter "bad_config_approval" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--config" "approval_policy=\"never\""' "codex"
make_tampered_adapter "bad_config_win_eq" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--config=windows.sandbox=\"unelevated\""' "codex"
make_tampered_adapter "bad_codex_shortc_win" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "-c" "windows.sandbox=\"unelevated\""' "codex"
make_tampered_adapter "bad_config_missing_val" "yes" 'printf "%s\n" "codex" "exec" "-s" "read-only" "--config"' "codex"
make_tampered_adapter "bad_config_win_noro" "yes" 'printf "%s\n" "codex" "exec" "--config" "windows.sandbox=\"unelevated\""' "codex"

for bad_win_id in \
  bad_config_win_off bad_config_approval bad_config_win_eq \
  bad_codex_shortc_win bad_config_missing_val bad_config_win_noro; do
  rc=0
  out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$MOCK_PATH" \
    "$DISPATCH" --role auditor --agent "$bad_win_id" --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t11-${bad_win_id}.md" 2>&1) || rc=$?
  wf_assert_rc "T11.9 guardrail rejects ${bad_win_id} with exit 4" 4 "$rc" "$out"
done

win_allowed_log=$(printf '%s\n' 'ARG=exec' 'ARG=-s' 'ARG=read-only' 'ARG=--config' 'ARG=windows.sandbox="unelevated"')
assert_no_continuation_flags "T11.10 assert_no_continuation_flags allows Windows sandbox pair" "$win_allowed_log"
assert_no_continuation_flags "T11.10b assert_no_continuation_flags allows WF_TEST_FORCE_WINDOWS=1 mock codex log" "$codex_args"

rc=0
neg_out=$(
  win_bad_log=$(printf '%s\n' 'ARG=exec' 'ARG=-s' 'ARG=read-only' 'ARG=--config' 'ARG=approval_policy="never"')
  assert_no_continuation_flags "neg-approval" "$win_bad_log" 2>&1
  wf_test_summary >/dev/null
) || rc=$?
wf_assert_rc_nonzero "T11.11 assert_no_continuation_flags rejects ARG=--config + ARG=approval_policy=\"never\"" "$rc" "$neg_out"
wf_assert_contains "T11.12 assert_no_continuation_flags reports failure on non-allowlisted --config" "$neg_out" '^\[FAIL\] neg-approval'

rc=0
neg_eof_out=$(
  win_eof_log=$(printf '%s\n' 'ARG=exec' 'ARG=-s' 'ARG=read-only' 'ARG=--config')
  assert_no_continuation_flags "neg-eof" "$win_eof_log" 2>&1
  wf_test_summary >/dev/null
) || rc=$?
wf_assert_rc_nonzero "T11.13 assert_no_continuation_flags rejects trailing ARG=--config at EOF" "$rc" "$neg_eof_out"

# ============================================================
# Section 12: Pi adapter registration & host-subtask dispatch (M1)
# ============================================================
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role auditor --agent pi --isolation host-subtask \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-pi.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T12.1 --agent pi --isolation host-subtask --dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T12.2 --agent pi --isolation host-subtask --dry-run reports agent: pi" "$out" '\[DRY-RUN\] agent: pi'
wf_assert_contains "T12.3 --agent pi --isolation host-subtask --dry-run reports host-subtask" "$out" '\[DRY-RUN\] isolation: host-subtask'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role auditor --agent pi --isolation host-subtask \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-pi.md" 2>&1) || rc=$?
wf_assert_rc "T12.4 --agent pi --isolation host-subtask non-dry-run exits 5" 5 "$rc" "$out"

cfg_pi="${WF_TEST_TMP}/cfg-pi.conf"
write_default_cfg "$cfg_pi" "pi"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role auditor --isolation host-subtask \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-pi-cfg.md" --config "$cfg_pi" --dry-run 2>&1) || rc=$?
wf_assert_rc "T12.5 config with agents=pi host-subtask dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T12.6 config with agents=pi reports agent: pi" "$out" '\[DRY-RUN\] agent: pi'

wf_test_summary 249
