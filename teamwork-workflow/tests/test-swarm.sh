#!/usr/bin/env bash
# Automated test suite for teamwork-workflow/skill/scripts/invoke-swarm.sh and invoke-planner.sh --research
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning (no heredocs/herestrings)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TW_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
REPO_ROOT=$(cd -P "${TW_ROOT}/.." && pwd)
HELPERS="${REPO_ROOT}/tests/helpers.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"

SWARM="${TW_ROOT}/skill/scripts/invoke-swarm.sh"
PLANNER="${TW_ROOT}/skill/scripts/invoke-planner.sh"
CHECK_ARTIFACTS="${TW_ROOT}/skill/scripts/check-artifacts.sh"

if [ ! -f "$HELPERS" ]; then
  printf 'Error: missing test helpers: %s\n' "$HELPERS" >&2
  exit 1
fi
# shellcheck source=../../tests/helpers.sh
source "$HELPERS"

wf_test_init_home
unset WORKFLOW_RAG_HARNESS_ROOT WORKFLOW_RAG_DB WORKFLOW_AC_ROOT WORKFLOW_AC_PYTHON WORKFLOW_AC_CONFIG_DIR WORKFLOW_AC_LOCAL_CONFIG
unset WORKFLOW_LANG LC_ALL LC_MESSAGES LANG WORKFLOW_LOCALES_DIR
export PYTHONDONTWRITEBYTECODE=1

if [ ! -f "$COMMON_LIB" ]; then
  wf_test_fail "lib/workflow-common.sh exists" "missing: ${COMMON_LIB}"
  wf_test_summary
  exit 1
fi
# shellcheck source=../../lib/workflow-common.sh
source "$COMMON_LIB"

# --- T0: Existence, executability, syntax, no heredoc/herestring ---
if [ -x "$SWARM" ]; then
  wf_test_pass "T0.1 invoke-swarm.sh exists and is executable"
else
  wf_test_fail "T0.1 invoke-swarm.sh exists and is executable" "missing or not executable: ${SWARM}"
  wf_test_summary
  exit 1
fi

if grep -nE '[<][<]' "$SWARM" >/dev/null 2>&1; then
  wf_test_fail "T0.2 invoke-swarm.sh contains no heredoc or herestring" "found heredoc/herestring"
else
  wf_test_pass "T0.2 invoke-swarm.sh contains no heredoc or herestring"
fi

rc=0
/bin/bash -n "$SWARM" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T0.3 invoke-swarm.sh passes bash -n" 0 "$rc"

# --- Fixtures ---
MOCK_BIN="${WF_TEST_TMP}/mock-bin"
CLEAN_BIN="${WF_TEST_TMP}/clean-bin"
GIT_WORK="${WF_TEST_TMP}/git-work"
CONC_DIR="${WF_TEST_TMP}/conc"
mkdir -p "$MOCK_BIN" "$CLEAN_BIN" "$GIT_WORK" "$CONC_DIR"

printf '# Sample\n' > "${GIT_WORK}/README.md"
git -C "$GIT_WORK" init -q
git -C "$GIT_WORK" -c user.name=Test -c user.email=test@example.com add README.md
git -C "$GIT_WORK" -c user.name=Test -c user.email=test@example.com commit -q -m init

PY_BIN=$(wf_test_python)
for tool in bash sh dirname basename readlink tr grep sed cat mkdir mktemp mv rm rmdir cp ln chmod git env awk tail head wc date sleep sort cut paste find printf python3 python ps kill uname touch; do
  if [ ! -e "${CLEAN_BIN}/${tool}" ]; then
    wf_test_link_tool "$tool" "$CLEAN_BIN"
  fi
done
if [ ! -e "${CLEAN_BIN}/python" ] && [ ! -e "${CLEAN_BIN}/python3" ] && [ -n "$PY_BIN" ]; then
  wf_test_link_tool "$(basename "$PY_BIN")" "$CLEAN_BIN"
fi

CLAUDE_LOG="${WF_TEST_TMP}/claude-args.log"
printf '0\n' > "${CONC_DIR}/active"
printf '0\n' > "${CONC_DIR}/max"

printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'prompt_text=$(cat)' \
  'if [ -n "${MOCK_PROMPT_OUT:-}" ]; then' \
  '  printf "%s" "$prompt_text" > "$MOCK_PROMPT_OUT"' \
  'fi' \
  'if [ -n "${MOCK_PLANNER_MODE:-}" ] && [ "$MOCK_PLANNER_MODE" = "1" ]; then' \
  '  printf "%s\n" "# Milestones: mock" "## 規劃總覽" "Overview" "## 介面契約與共用規範" "Contracts" "## 里程碑清單" "### M1: Mock" "- **目標**：Goal" "- **子任務**：" "  - [ ] Step 1" "- **自動化驗收指令**：true" "## 平行工作軌與風險控管" "Risks"' \
  '  exit 0' \
  'fi' \
  'if [ -n "${MOCK_CONC_DIR:-}" ]; then' \
  '  lock_dir="${MOCK_CONC_DIR}/lock"' \
  '  while ! mkdir "$lock_dir" 2>/dev/null; do sleep 0.02; done' \
  '  cur=$(cat "${MOCK_CONC_DIR}/active")' \
  '  cur=$((cur + 1))' \
  '  printf "%s\n" "$cur" > "${MOCK_CONC_DIR}/active"' \
  '  prev=$(cat "${MOCK_CONC_DIR}/max")' \
  '  if [ "$cur" -gt "$prev" ]; then printf "%s\n" "$cur" > "${MOCK_CONC_DIR}/max"; fi' \
  '  if [ -n "${MOCK_CLAUDE_LOG:-}" ]; then printf "%s\n" "$*" >> "$MOCK_CLAUDE_LOG"; fi' \
  '  rmdir "$lock_dir" 2>/dev/null || true' \
  '  sleep "${MOCK_SLEEP_SEC:-0.25}"' \
  '  while ! mkdir "$lock_dir" 2>/dev/null; do sleep 0.02; done' \
  '  cur=$(cat "${MOCK_CONC_DIR}/active")' \
  '  cur=$((cur - 1))' \
  '  printf "%s\n" "$cur" > "${MOCK_CONC_DIR}/active"' \
  '  rmdir "$lock_dir" 2>/dev/null || true' \
  'else' \
  '  if [ -n "${MOCK_CLAUDE_LOG:-}" ]; then printf "%s\n" "$*" >> "$MOCK_CLAUDE_LOG"; fi' \
  'fi' \
  'printf "## Finding\n%s\n- Evidence: mock readonly\n" "$(printf "%s\n" "$prompt_text" | head -n 4)"' \
  > "${MOCK_BIN}/claude"
chmod +x "${MOCK_BIN}/claude"

MOCK_PATH="${MOCK_BIN}:${CLEAN_BIN}"

CFG_CLAUDE="${WF_TEST_TMP}/roles-claude.conf"
wf_cfg_write "$CFG_CLAUDE" "$GIT_WORK" "claude" "claude" "claude" "claude" "teamwork-workflow"

CFG_AGY="${WF_TEST_TMP}/roles-agy.conf"
wf_cfg_write "$CFG_AGY" "$GIT_WORK" "agy" "agy" "agy" "agy" "teamwork-workflow"

assert_no_leftover_prompts() {
  local label="$1"
  local dir="$2"
  local found=""
  if [ -d "$dir" ]; then
    found=$(find "$dir" -type f \( -name '*.wf-prompt*' -o -name '*.prompt.*' -o -iname '*prompt*' \) 2>/dev/null || true)
  fi
  wf_assert_eq "$label" "" "$found"
}

# --- T1: Plain-text tasks, bounded parallel (--max-parallel 2), default tier fast ---
TASKS_TXT="${WF_TEST_TMP}/tasks.txt"
printf '%s\n' \
  '# comment line' \
  '' \
  'auth | Inspect auth module | src/auth' \
  '   # indented comment' \
  'Inspect storage layer | src/storage' \
  'Check API routes' > "$TASKS_TXT"

T1_OUT="${WF_TEST_TMP}/t1-out"
T1_SYN="${WF_TEST_TMP}/t1-synthesis.md"
rm -f "$CLAUDE_LOG"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CONC_DIR="$CONC_DIR" MOCK_CLAUDE_LOG="$CLAUDE_LOG" MOCK_SLEEP_SEC="0.25" \
  /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TASKS_TXT" --output-dir "$T1_OUT" \
  --output "$T1_SYN" --max-parallel 2 --config "$CFG_CLAUDE" 2>&1) || rc=$?
wf_assert_rc "T1.1 plain-text bounded parallel exits 0" 0 "$rc" "$out"

max_active=$(cat "${CONC_DIR}/max")
if [ "$max_active" -le 2 ] && [ "$max_active" -ge 2 ]; then
  wf_test_pass "T1.2 concurrency stayed bounded at max-parallel=2 (max=${max_active})"
else
  wf_test_fail "T1.2 concurrency stayed bounded at max-parallel=2" "got max=${max_active}"
fi
wf_assert_contains "T1.3 default tier fast passes sonnet" "$(cat "$CLAUDE_LOG")" 'sonnet'
wf_assert_eq "T1.4 3 subreports created" "3" "$(find "$T1_OUT" -maxdepth 1 -type f -name 'task-*.md' | wc -l | tr -d ' ')"

rc=0
chk_out=$(/bin/bash "$CHECK_ARTIFACTS" research-synthesis "$T1_SYN" 2>&1) || rc=$?
wf_assert_rc "T1.5 synthesized report passes check-artifacts" 0 "$rc" "$chk_out"
assert_no_leftover_prompts "T1.6 temp prompts cleaned after exit 0" "$T1_OUT"
wf_assert_eq "T1.7 git workdir stays clean" "" "$(git -C "$GIT_WORK" status --porcelain --untracked-files=all)"

# --- T2: JSON array & object parsing + --tier lite ---
TASKS_JSON_ARR="${WF_TEST_TMP}/tasks-arr.json"
printf '%s\n' '[{"id":"api","goal":"Inspect API","scope":"api/"},{"id":"db","goal":"Inspect DB","scope":"db/"}]' > "$TASKS_JSON_ARR"
T2A_OUT="${WF_TEST_TMP}/t2a-out"
T2A_SYN="${WF_TEST_TMP}/t2a-syn.md"
rm -f "$CLAUDE_LOG"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TASKS_JSON_ARR" --output-dir "$T2A_OUT" \
  --output "$T2A_SYN" --tier lite --config "$CFG_CLAUDE" 2>&1) || rc=$?
wf_assert_rc "T2.1 JSON array + --tier lite exits 0" 0 "$rc" "$out"
wf_assert_contains "T2.2 --tier lite resolves haiku" "$(cat "$CLAUDE_LOG")" 'haiku'

TASKS_JSON_OBJ="${WF_TEST_TMP}/tasks-obj.json"
printf '%s\n' '{"tasks":[{"id":"ui","goal":"Inspect UI","scope":"ui/"}]}' > "$TASKS_JSON_OBJ"
T2B_OUT="${WF_TEST_TMP}/t2b-out"
T2B_SYN="${WF_TEST_TMP}/t2b-syn.md"
rc=0
out=$(PATH="$MOCK_PATH" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TASKS_JSON_OBJ" \
  --output-dir "$T2B_OUT" --output "$T2B_SYN" --tier lite --config "$CFG_CLAUDE" 2>&1) || rc=$?
wf_assert_rc "T2.3 JSON object {tasks:[...]} exits 0" 0 "$rc" "$out"
wf_assert_eq "T2.4 no __pycache__ created in workdir" "" "$(find "$GIT_WORK" -name '__pycache__' 2>/dev/null || true)"

# --- T3: --dry-run zero disk, invalid inputs (exit 1), missing cfg (exit 2), missing CLI (exit 3) ---
DRY_OUT="${WF_TEST_TMP}/never-created-dir"
DRY_SYN="${WF_TEST_TMP}/never-created-syn/syn.md"
rc=0
dry_out=$(PATH="$CLEAN_BIN" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TASKS_TXT" \
  --output-dir "$DRY_OUT" --output "$DRY_SYN" --max-parallel 2 --tier fast --config "$CFG_CLAUDE" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.1 --dry-run exits 0 without external CLI" 0 "$rc" "$dry_out"
wf_assert_contains "T3.2 --dry-run prints [DRY-RUN]" "$dry_out" '\[DRY-RUN\]'
if [ ! -e "$DRY_OUT" ] && [ ! -e "$(dirname "$DRY_SYN")" ]; then
  wf_test_pass "T3.3 --dry-run writes nothing to disk"
else
  wf_test_fail "T3.3 --dry-run writes nothing to disk" "unexpectedly created output dirs"
fi

TWO_COL_PATH="${WF_TEST_TMP}/two-col-path.txt"
printf 'src/auth | src/auth\n' > "$TWO_COL_PATH"
rc=0
two_col_out=$(PATH="$CLEAN_BIN" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TWO_COL_PATH" \
  --output-dir "$DRY_OUT" --output "$DRY_SYN" --config "$CFG_CLAUDE" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.3b two-column spaceless path goal parses under --dry-run" 0 "$rc" "$two_col_out"
wf_assert_contains "T3.3c two-column spaceless path goal keeps goal=src/auth" "$two_col_out" 'task\[01\]: goal=src/auth \| scope=src/auth'

EMPTY_TXT="${WF_TEST_TMP}/empty.txt"
printf '# comment only\n\n' > "$EMPTY_TXT"
BAD_TRAV="${WF_TEST_TMP}/bad-trav.txt"
printf '../evil | Escape | src/\n' > "$BAD_TRAV"
BAD_SLASH="${WF_TEST_TMP}/bad-slash.txt"
printf 'a/b | Slash | src/\n' > "$BAD_SLASH"
DUP_TXT="${WF_TEST_TMP}/dup.txt"
printf 'dup | First | src/\ndup | Second | api/\n' > "$DUP_TXT"

for spec in \
  "empty_tasks|${EMPTY_TXT}|2" \
  "zero_parallel|${TASKS_TXT}|0" \
  "nonint_parallel|${TASKS_TXT}|abc" \
  "traversal_dotdot|${BAD_TRAV}|2" \
  "traversal_slash|${BAD_SLASH}|2" \
  "duplicate_id|${DUP_TXT}|2"; do
  lbl="${spec%%|*}"
  rest="${spec#*|}"
  tf="${rest%%|*}"
  mp="${rest#*|}"
  rc=0
  out=$(PATH="$CLEAN_BIN" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$tf" \
    --output-dir "${WF_TEST_TMP}/err-out" --max-parallel "$mp" --config "$CFG_CLAUDE" 2>&1) || rc=$?
  wf_assert_rc "T3.4 ${lbl} exits 1" 1 "$rc" "$out"
done

rc=0
out=$(PATH="$CLEAN_BIN" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TASKS_TXT" \
  --output-dir "${WF_TEST_TMP}/err-out" --config "${WF_TEST_TMP}/missing-roles.conf" 2>&1) || rc=$?
wf_assert_rc "T3.5 missing roles.conf exits 2" 2 "$rc" "$out"

rc=0
out=$(PATH="$CLEAN_BIN" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TASKS_TXT" \
  --output-dir "${WF_TEST_TMP}/err-out" --config "$CFG_CLAUDE" 2>&1) || rc=$?
wf_assert_rc "T3.6 missing external CLI exits 3" 3 "$rc" "$out"

# --- T4: Guardrail exit 4 (CLI flags & custom WORKFLOW_AGENTS_DIR adapters) ---
for bad_flag in --allow-write --full-auto --yolo --dangerously-skip-permissions --resume --continue -r -c --permission-mode --sandbox -s; do
  rc=0
  out=$(PATH="$MOCK_PATH" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TASKS_TXT" \
    --output-dir "${WF_TEST_TMP}/guard-${bad_flag}" --config "$CFG_CLAUDE" "$bad_flag" 2>&1) || rc=$?
  wf_assert_rc "T4.1 CLI guardrail blocks ${bad_flag} with exit 4" 4 "$rc" "$out"
done

rc=0
out=$(PATH="$MOCK_PATH" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$TASKS_TXT" \
  --output-dir "${WF_TEST_TMP}/guard-model" --config "$CFG_CLAUDE" --model "-bad" 2>&1) || rc=$?
wf_assert_rc "T4.2 CLI guardrail blocks --model -bad with exit 4" 4 "$rc" "$out"

BAD_AGENTS="${WF_TEST_TMP}/bad-agents.d"
mkdir -p "$BAD_AGENTS"
printf '#!/usr/bin/env bash\nexit 0\n' > "${CLEAN_BIN}/fakecli"
chmod +x "${CLEAN_BIN}/fakecli"

for spec in \
  'badfullauto|"fakecli" "--full-auto" "--read-only"' \
  'badws|"fakecli" "-s" "workspace-write"' \
  'badresume|"fakecli" "--read-only" "--resume"'; do
  aid="${spec%%|*}"
  aexpr="${spec#*|}"
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    "agent_${aid}_label() { printf '%s\\n' '${aid}'; }" \
    "agent_${aid}_skills_subdir() { printf '%s\\n' '.${aid}/skills'; }" \
    "agent_${aid}_cli_bin() { printf '%s\\n' 'fakecli'; }" \
    "agent_${aid}_readonly_cli() { printf '%s\\n' 'yes'; }" \
    "agent_${aid}_readonly_argv() { printf '%s\\n' ${aexpr}; }" \
    "agent_${aid}_tier_model() { printf '%s\\n' 'm1'; }" > "${BAD_AGENTS}/${aid}.sh"
  acfg="${WF_TEST_TMP}/cfg-${aid}.conf"
  WORKFLOW_AGENTS_DIR="$BAD_AGENTS" wf_cfg_write "$acfg" "$GIT_WORK" "$aid" "$aid" "$aid" "$aid" "teamwork-workflow"
  aout="${WF_TEST_TMP}/aout-${aid}"
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AGENTS_DIR="$BAD_AGENTS" /bin/bash "$SWARM" \
    --workdir "$GIT_WORK" --tasks "$TASKS_TXT" --output-dir "$aout" --config "$acfg" 2>&1) || rc=$?
  wf_assert_rc "T4.3 adapter guardrail ${aid} exits 4" 4 "$rc" "$out"
  assert_no_leftover_prompts "T4.4 adapter guardrail ${aid} cleans temp prompts" "$aout"
done
wf_assert_eq "T4.5 git workdir clean after guardrails" "" "$(git -C "$GIT_WORK" status --porcelain --untracked-files=all)"

# --- T5: exit 5 (readonly_cli=unverified), symlink preservation, --synthesize-only ---
AGY_TASKS="${WF_TEST_TMP}/agy-tasks.txt"
printf 't1 | Inspect auth | auth/\nt2 | Inspect billing | billing/\n' > "$AGY_TASKS"
AGY_OUT="${WF_TEST_TMP}/agy-out"
mkdir -p "$AGY_OUT"
printf 'KEEP_REG\n' > "${AGY_OUT}/keep.md"
SYM_TARGET="${WF_TEST_TMP}/sym-target.txt"
printf 'KEEP_SYM\n' > "$SYM_TARGET"
ln -s "$SYM_TARGET" "${AGY_OUT}/keep-link.md"
AGY_SYN="${WF_TEST_TMP}/agy-syn.md"

rc=0
agy_out=$(PATH="$CLEAN_BIN" /bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$AGY_TASKS" \
  --output-dir "$AGY_OUT" --output "$AGY_SYN" --config "$CFG_AGY" 2>&1) || rc=$?
wf_assert_rc "T5.1 readonly_cli=unverified exits 5" 5 "$rc" "$agy_out"
wf_assert_contains "T5.2 exit 5 mentions task-t1.md" "$agy_out" 'task-t1\.md'
wf_assert_contains "T5.3 exit 5 mentions task-t2.md" "$agy_out" 'task-t2\.md'
wf_assert_contains "T5.4 exit 5 mentions --synthesize-only" "$agy_out" '[-]-synthesize-only'
wf_assert_eq "T5.5 pre-existing regular file preserved" "KEEP_REG" "$(cat "${AGY_OUT}/keep.md")"
wf_assert_eq "T5.6 pre-existing symlink target preserved" "KEEP_SYM" "$(cat "$SYM_TARGET")"

printf '## Finding\nAuth detail.\n' > "${AGY_OUT}/task-t1.md"
rc=0
out=$(/bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$AGY_TASKS" --output-dir "$AGY_OUT" --output "$AGY_SYN" --synthesize-only 2>&1) || rc=$?
wf_assert_rc "T5.7 --synthesize-only rejects missing task-t2.md with exit 1" 1 "$rc" "$out"

: > "${AGY_OUT}/task-t2.md"
rc=0
out=$(/bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$AGY_TASKS" --output-dir "$AGY_OUT" --output "$AGY_SYN" --synthesize-only 2>&1) || rc=$?
wf_assert_rc "T5.8 --synthesize-only rejects empty task-t2.md with exit 1" 1 "$rc" "$out"

printf '## Finding\nBilling detail.\n' > "${AGY_OUT}/task-t2.md"
rc=0
out=$(/bin/bash "$SWARM" --workdir "$GIT_WORK" --tasks "$AGY_TASKS" --output-dir "$AGY_OUT" --output "$AGY_SYN" --synthesize-only 2>&1) || rc=$?
wf_assert_rc "T5.9 --synthesize-only succeeds when all subreports non-empty" 0 "$rc" "$out"

# --- T6: i18n --help & unknown option ---
rc=0
help_zh=$(WORKFLOW_LANG="zh-TW" /bin/bash "$SWARM" --help 2>&1) || rc=$?
wf_assert_rc "T6.1 zh-TW --help exits 0" 0 "$rc" "$help_zh"
wf_assert_contains "T6.2 zh-TW --help contains 用法" "$help_zh" '用法'
wf_assert_not_contains "T6.3 zh-TW --help omits Usage:" "$help_zh" 'Usage:'

rc=0
help_en=$(WORKFLOW_LANG="en" /bin/bash "$SWARM" --help 2>&1) || rc=$?
wf_assert_rc "T6.4 en --help exits 0" 0 "$rc" "$help_en"
wf_assert_contains "T6.5 en --help contains Usage:" "$help_en" 'Usage:'
wf_assert_not_contains "T6.6 en --help omits 用法" "$help_en" '用法'

rc=0
unk_zh=$(WORKFLOW_LANG="zh-TW" /bin/bash "$SWARM" --unknown-opt 2>&1) || rc=$?
wf_assert_rc "T6.7 --unknown-opt exits 1" 1 "$rc" "$unk_zh"
wf_assert_contains "T6.8 --unknown-opt zh-TW prints 用法" "$unk_zh" '用法'

# --- T7: invoke-planner.sh --research handoff ---
REQ_FILE="${WF_TEST_TMP}/req.md"
CTX_FILE="${WF_TEST_TMP}/ctx.md"
MS_OUT="${WF_TEST_TMP}/ms.md"
printf '## 目標\n- Build\n## 非目標\n- None\n## 邊界條件與限制\n- Safe\n## 可驗證驗收標準\n- AC-1\n' > "$REQ_FILE"
printf '# Context Map\n- ready\n' > "$CTX_FILE"

rc=0
dry_p=$(PATH="$CLEAN_BIN" /bin/bash "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" \
  --context "$CTX_FILE" --research "$AGY_SYN" --output "$MS_OUT" --config "$CFG_CLAUDE" --dry-run 2>&1) || rc=$?
wf_assert_rc "T7.1 planner --research --dry-run exits 0" 0 "$rc" "$dry_p"
wf_assert_contains "T7.2 planner --research --dry-run prints [DRY-RUN] research:" "$dry_p" '\[DRY-RUN\] research:'

PLANNER_PROMPT="${WF_TEST_TMP}/planner-prompt.txt"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_PLANNER_MODE=1 MOCK_PROMPT_OUT="$PLANNER_PROMPT" \
  /bin/bash "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --context "$CTX_FILE" \
  --research "$AGY_SYN" --output "$MS_OUT" --config "$CFG_CLAUDE" 2>&1) || rc=$?
wf_assert_rc "T7.3 planner --research exits 0" 0 "$rc" "$out"
p_txt=$(cat "$PLANNER_PROMPT")
wf_assert_contains "T7.4 planner prompt includes research synthesis path" "$p_txt" 'agy-syn\.md'
wf_assert_contains "T7.5 planner prompt includes 獨立裁定" "$p_txt" '獨立裁定'
wf_assert_contains "T7.6 planner prompt preserves --context" "$p_txt" 'ctx\.md'

# --- T8: Symlinked skill directory invocation ---
SYM_SKILLS="${WF_TEST_TMP}/sym-skills"
mkdir -p "$SYM_SKILLS"
wf_test_dir_link "${TW_ROOT}/skill" "${SYM_SKILLS}/teamwork-workflow"
rc=0
sym_out=$(PATH="$CLEAN_BIN" /bin/bash "${SYM_SKILLS}/teamwork-workflow/scripts/invoke-swarm.sh" \
  --workdir "$GIT_WORK" --tasks "$TASKS_TXT" --output-dir "${WF_TEST_TMP}/sym-dry" --config "$CFG_CLAUDE" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.1 symlinked invoke-swarm.sh --dry-run exits 0" 0 "$rc" "$sym_out"

wf_test_summary
