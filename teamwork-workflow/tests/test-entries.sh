#!/usr/bin/env bash
# Automated test suite for teamwork-workflow/skill/scripts/invoke-planner.sh and invoke-auditor.sh
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TW_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
REPO_ROOT=$(cd -P "${TW_ROOT}/.." && pwd)
HELPERS="${REPO_ROOT}/tests/helpers.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"

PLANNER="${TW_ROOT}/skill/scripts/invoke-planner.sh"
AUDITOR="${TW_ROOT}/skill/scripts/invoke-auditor.sh"

if [ ! -f "$HELPERS" ]; then
  printf 'Error: missing test helpers: %s\n' "$HELPERS" >&2
  exit 1
fi
# shellcheck source=../../tests/helpers.sh
source "$HELPERS"

wf_test_init_home
unset WORKFLOW_RAG_HARNESS_ROOT
unset WORKFLOW_RAG_DB

if [ ! -f "$COMMON_LIB" ]; then
  wf_test_fail "lib/workflow-common.sh exists" "missing: ${COMMON_LIB}"
  wf_test_summary
  exit 1
fi
# shellcheck source=../../lib/workflow-common.sh
source "$COMMON_LIB"

# --- T0: Entry scripts exist and are executable ---
if [ -x "$PLANNER" ]; then
  wf_test_pass "T0.1 invoke-planner.sh exists and is executable"
else
  wf_test_fail "T0.1 invoke-planner.sh exists and is executable" "missing or not executable: ${PLANNER}"
fi

if [ -x "$AUDITOR" ]; then
  wf_test_pass "T0.2 invoke-auditor.sh exists and is executable"
else
  wf_test_fail "T0.2 invoke-auditor.sh exists and is executable" "missing or not executable: ${AUDITOR}"
fi

if [ ! -x "$PLANNER" ] || [ ! -x "$AUDITOR" ]; then
  wf_test_summary
  exit 1
fi

# --- T8 (static): No here-doc / here-string (<< / <<<) in entry scripts ---
if grep -nE '<<' "$PLANNER" >/dev/null 2>&1; then
  wf_test_fail "T0.3 invoke-planner.sh contains no here-doc or here-string" "found << in $PLANNER"
else
  wf_test_pass "T0.3 invoke-planner.sh contains no here-doc or here-string"
fi

if grep -nE '<<' "$AUDITOR" >/dev/null 2>&1; then
  wf_test_fail "T0.4 invoke-auditor.sh contains no here-doc or here-string" "found << in $AUDITOR"
else
  wf_test_pass "T0.4 invoke-auditor.sh contains no here-doc or here-string"
fi

# --- Fixtures: mock CLIs, clean PATH, workdirs, input docs ---
MOCK_BIN="${WF_TEST_TMP}/mock-bin"
CLEAN_BIN="${WF_TEST_TMP}/clean-bin"
GIT_WORK="${WF_TEST_TMP}/git-work"
NONGIT_WORK="${WF_TEST_TMP}/nongit-work"
OUT_DIR="${WF_TEST_TMP}/out"
CALLER_DIR="${WF_TEST_TMP}/caller"
REQ_FILE="${WF_TEST_TMP}/request.md"
CTX_FILE="${WF_TEST_TMP}/context-map.md"
MS_FILE="${WF_TEST_TMP}/milestones-input.md"
CHK_FILE="${WF_TEST_TMP}/custom-checklist.md"

CLAUDE_LOG="${WF_TEST_TMP}/claude-args.log"
CLAUDE_PROMPT_LOG="${WF_TEST_TMP}/claude-prompt.txt"
CODEX_LOG="${WF_TEST_TMP}/codex-args.log"
CODEX_PROMPT_LOG="${WF_TEST_TMP}/codex-prompt.txt"

mkdir -p "$MOCK_BIN" "$CLEAN_BIN" "$GIT_WORK" "$NONGIT_WORK" "$OUT_DIR" "$CALLER_DIR/inputs"
git -C "$GIT_WORK" init -q

printf '%s\n' \
  "# Request: demo" \
  "## 目標" \
  "Build demo" \
  "## 非目標" \
  "None" \
  "## 邊界條件與限制" \
  "Bash 3.2" \
  "## 可驗證驗收標準" \
  "- AC-1: ok" > "$REQ_FILE"

printf '%s\n' "# Context Map" "- Ready" > "$CTX_FILE"

printf '%s\n' \
  "# Milestones: input" \
  "## 規劃總覽" \
  "Overview" \
  "## 介面契約與共用規範" \
  "Contracts" \
  "## 里程碑清單" \
  "### M1: Base" \
  "- **目標**：Base" \
  "- **子任務**：" \
  "  - [ ] Task 1" \
  "- **自動化驗收指令**：\`echo ok\`" \
  "## 平行工作軌與風險控管" \
  "Risks" > "$MS_FILE"

printf '%s\n' "# Checklist" "- Verify everything" > "$CHK_FILE"

cp "$REQ_FILE" "${CALLER_DIR}/inputs/req.md"
cp "$CTX_FILE" "${CALLER_DIR}/inputs/ctx.md"
cp "$MS_FILE" "${CALLER_DIR}/inputs/ms.md"
cp "$CHK_FILE" "${CALLER_DIR}/inputs/chk.md"

for tool in bash dirname basename readlink tr grep sed cat mkdir mktemp mv rm git env awk tail; do
  wf_test_link_tool "$tool" "$CLEAN_BIN"
done

# Mock claude CLI (stdout mode; supports milestones or audit output)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'if [ -n "${MOCK_CLAUDE_LOG:-}" ]; then' \
  '  {' \
  '    printf '\''PWD=%s\n'\'' "$(pwd)"' \
  '    for arg in "$@"; do' \
  '      printf '\''ARG=%s\n'\'' "$arg"' \
  '    done' \
  '  } > "$MOCK_CLAUDE_LOG"' \
  'fi' \
  'if [ -n "${MOCK_CLAUDE_PROMPT_OUT:-}" ]; then' \
  '  cat > "$MOCK_CLAUDE_PROMPT_OUT"' \
  'else' \
  '  cat >/dev/null' \
  'fi' \
  'if [ -n "${MOCK_CLAUDE_EXIT:-}" ] && [ "$MOCK_CLAUDE_EXIT" -ne 0 ]; then' \
  '  printf '\''mock claude error\n'\'' >&2' \
  '  exit "$MOCK_CLAUDE_EXIT"' \
  'fi' \
  'mode="${MOCK_CLAUDE_MODE:-valid-milestones}"' \
  'case "$mode" in' \
  '  valid-milestones)' \
  '    printf '\''%s\n'\'' "# Milestones: mock" "" "## 規劃總覽" "Mock overview" "" "## 介面契約與共用規範" "Mock contract" "" "## 里程碑清單" "" "### M1: Mock" "- **目標**：Mock" "- **子任務**：" "  - [ ] Mock task" "- **自動化驗收指令**：echo ok" "" "## 平行工作軌與風險控管" "Mock risks"' \
  '    ;;' \
  '  valid-audit)' \
  '    printf '\''%s\n'\'' "# Audit Report" "" "1. Scope: M1" "2. AC: src/app.sh:1" "3. Issues: none" "4. Unverified: none" "" "審計結論：通過"' \
  '    ;;' \
  '  invalid-milestones)' \
  '    printf '\''%s\n'\'' "invalid milestones content"' \
  '    ;;' \
  '  invalid-audit)' \
  '    printf '\''%s\n'\'' "# Audit without verdict"' \
  '    ;;' \
  '  need-clarification)' \
  '    printf '\''%s\n'\'' "" "Need-Clarification: yes" "" "## 缺漏項" "- Missing SLA" "" "## 建議問題" "1. Include 3-year SLA?"' \
  '    ;;' \
  '  need-clarification-no-questions)' \
  '    printf '\''%s\n'\'' "Need-Clarification: yes" "" "## 缺漏項" "- Missing SLA"' \
  '    ;;' \
  '  need-clarification-no-gaps)' \
  '    printf '\''%s\n'\'' "Need-Clarification: yes" "" "## 建議問題" "1. Include 3-year SLA?"' \
  '    ;;' \
  'esac' \
  > "${MOCK_BIN}/claude"
chmod +x "${MOCK_BIN}/claude"

# Mock codex CLI (file mode via -o; supports audit or milestones output)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'out_file=""' \
  'if [ -n "${MOCK_CODEX_LOG:-}" ]; then' \
  '  {' \
  '    printf '\''PWD=%s\n'\'' "$(pwd)"' \
  '    for arg in "$@"; do' \
  '      printf '\''ARG=%s\n'\'' "$arg"' \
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
  'if [ -n "${MOCK_CODEX_PROMPT_OUT:-}" ]; then' \
  '  cat > "$MOCK_CODEX_PROMPT_OUT"' \
  'else' \
  '  cat >/dev/null' \
  'fi' \
  'if [ -n "${MOCK_CODEX_EXIT:-}" ] && [ "$MOCK_CODEX_EXIT" -ne 0 ]; then' \
  '  printf '\''mock codex error\n'\'' >&2' \
  '  exit "$MOCK_CODEX_EXIT"' \
  'fi' \
  'if [ -n "$out_file" ]; then' \
  '  mkdir -p "$(dirname "$out_file")"' \
  '  mode="${MOCK_CODEX_MODE:-valid-audit}"' \
  '  case "$mode" in' \
  '    valid-audit)' \
  '      printf '\''%s\n'\'' "# Audit Report" "" "1. Scope: M1" "2. AC: src/app.sh:1" "3. Issues: none" "4. Unverified: none" "" "審計結論：通過" > "$out_file"' \
  '      ;;' \
  '    valid-milestones)' \
  '      printf '\''%s\n'\'' "# Milestones: mock" "" "## 規劃總覽" "Mock overview" "" "## 介面契約與共用規範" "Mock contract" "" "## 里程碑清單" "" "### M1: Mock" "- **目標**：Mock" "- **子任務**：" "  - [ ] Mock task" "- **自動化驗收指令**：echo ok" "" "## 平行工作軌與風險控管" "Mock risks" > "$out_file"' \
  '      ;;' \
  '    invalid-audit)' \
  '      printf '\''%s\n'\'' "# Audit missing verdict" > "$out_file"' \
  '      ;;' \
  '    invalid-milestones)' \
  '      printf '\''%s\n'\'' "invalid milestones" > "$out_file"' \
  '      ;;' \
  '    valid-audit-domain-reminder)' \
  '      printf '\''%s\n'\'' "# Audit Report" "" "1. Scope: M1" "2. AC: src/app.sh:1" "3. Issues:" "- [領域提醒] Confirm 0.85 safety buffer for UPS load." "4. Unverified: none" "" "審計結論：通過" > "$out_file"' \
  '      ;;' \
  '  esac' \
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
  wf_cfg_write "$cfg_path" "$REPO_ROOT" "$agents_csv" "$host" "$planner" "$auditor" "teamwork-workflow"
}

assert_file_missing() {
  local label="$1"
  local path="$2"
  if [ ! -e "$path" ]; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "expected file/dir not to exist: ${path}"
  fi
}

assert_file_nonempty() {
  local label="$1"
  local path="$2"
  if [ -s "$path" ]; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "expected non-empty file: ${path}"
  fi
}

assert_no_temp_prompt_files() {
  local label="$1"
  local output_path="$2"
  local out_dir out_base f found=""
  out_dir=$(dirname "$output_path")
  out_base=$(basename "$output_path")
  if [ -d "$out_dir" ]; then
    for f in "${out_dir}/.${out_base}.prompt."*; do
      if [ -e "$f" ] || [ -L "$f" ]; then
        found="${found}${found:+ }${f}"
      fi
    done
  fi
  if [ -z "$found" ]; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "unexpected leftover temp prompt file(s): ${found}"
  fi
}

extract_retained_prompt_path() {
  local out="$1"
  printf '%s\n' "$out" | sed -n 's/^\[HOST-SUBTASK\] .* prompt retained at: //p' | sed -n '1p'
}

assert_file_exact() {
  local label="$1"
  local path="$2"
  local expected_content="$3"
  local actual_content
  if [ ! -f "$path" ]; then
    wf_test_fail "$label" "missing regular file: ${path}"
    return 0
  fi
  actual_content=$(cat "$path")
  wf_assert_eq "$label" "$expected_content" "$actual_content"
}

assert_is_symlink() {
  local label="$1"
  local path="$2"
  if [ -L "$path" ]; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "expected symlink: ${path}"
  fi
}

# ============================================================
# Section 1: 3-Agent (agy,claude,codex) execution & prompt contracts
# ============================================================
cfg_3="${WF_TEST_TMP}/cfg-3.conf"
write_default_cfg "$cfg_3" "agy,claude,codex"

rm -f "$CLAUDE_LOG" "$CLAUDE_PROMPT_LOG" "${OUT_DIR}/t1-plan.md" "${OUT_DIR}/t1-plan.md.prompt.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" MOCK_CLAUDE_PROMPT_OUT="$CLAUDE_PROMPT_LOG" \
  "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --context "$CTX_FILE" \
  --output "${OUT_DIR}/t1-plan.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1.1 3-agent invoke-planner exits 0" 0 "$rc" "$out"
wf_assert_contains "T1.2 3-agent invoke-planner verifies milestones" "$out" "Milestones plan generated and verified: ${OUT_DIR}/t1-plan\\.md"
assert_file_nonempty "T1.3 3-agent invoke-planner writes milestones output" "${OUT_DIR}/t1-plan.md"
assert_no_temp_prompt_files "T1.4 3-agent invoke-planner removes temporary prompt file on success" "${OUT_DIR}/t1-plan.md"

planner_prompt=$(cat "$CLAUDE_PROMPT_LOG")
wf_assert_contains "T1.5 planner prompt uses neutral Planner role" "$planner_prompt" 'Planner，嚴格唯讀'
wf_assert_not_contains "T1.6 planner prompt contains no Claude/Codex agent name" "$planner_prompt" 'Claude|Codex'
wf_assert_contains "T1.7 planner prompt has section 規劃總覽" "$planner_prompt" '## 規劃總覽'
wf_assert_contains "T1.8 planner prompt has section 介面契約與共用規範" "$planner_prompt" '## 介面契約與共用規範'
wf_assert_contains "T1.9 planner prompt has section 里程碑清單" "$planner_prompt" '## 里程碑清單'
wf_assert_contains "T1.10 planner prompt has section 平行工作軌與風險控管" "$planner_prompt" '## 平行工作軌與風險控管'
wf_assert_contains "T1.11 planner prompt enforces 高風險獨立切片" "$planner_prompt" '高風險獨立切片'
wf_assert_contains "T1.12a planner prompt enforces 半號插隊必補子任務" "$planner_prompt" '半號插隊必補子任務'
wf_assert_contains "T1.12b planner prompt mentions M2.5" "$planner_prompt" 'M2\.5'
wf_assert_contains "T1.13 planner prompt includes 自動化驗收指令 and 對應驗收標準" "$planner_prompt" '自動化驗收指令'
wf_assert_contains "T1.14 planner prompt includes 對應驗收標準" "$planner_prompt" '對應驗收標準'
wf_assert_contains "T1.14a planner prompt includes Use Case" "$planner_prompt" 'Use Case'
wf_assert_contains "T1.14b planner prompt includes DDD Domain" "$planner_prompt" 'DDD Domain'
wf_assert_contains "T1.14c planner prompt includes Clean Architecture" "$planner_prompt" 'Clean Architecture'
wf_assert_contains "T1.14d planner prompt scopes rule to 程式專案規劃時" "$planner_prompt" '程式專案規劃時'
wf_assert_contains "T1.14e planner prompt includes BDD 行為規格與商業邏輯" "$planner_prompt" 'BDD 行為規格與商業邏輯'
wf_assert_contains "T1.14f planner prompt includes 高內聚低耦合" "$planner_prompt" '高內聚低耦合'
wf_assert_contains "T1.14g planner prompt includes 單向依賴" "$planner_prompt" '單向依賴'
wf_assert_contains "T1.15 planner prompt includes context file" "$planner_prompt" "$CTX_FILE"

rm -f "$CODEX_LOG" "$CODEX_PROMPT_LOG" "${OUT_DIR}/t1-audit-m1.md" "${OUT_DIR}/t1-audit-m1.md.prompt.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" MOCK_CODEX_PROMPT_OUT="$CODEX_PROMPT_LOG" \
  GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$AUDITOR" --mode milestone --milestone M1 --round 1 \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t1-audit-m1.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1.16 3-agent invoke-auditor milestone exits 0" 0 "$rc" "$out"
wf_assert_contains "T1.17 3-agent invoke-auditor verifies audit report" "$out" "Audit report verified: ${OUT_DIR}/t1-audit-m1\\.md \\(審計結論：通過\\)"
assert_file_nonempty "T1.18 3-agent invoke-auditor writes audit output" "${OUT_DIR}/t1-audit-m1.md"
assert_no_temp_prompt_files "T1.19 3-agent invoke-auditor removes temporary prompt file on success" "${OUT_DIR}/t1-audit-m1.md"

auditor_prompt=$(cat "$CODEX_PROMPT_LOG")
wf_assert_contains "T1.20 auditor prompt uses neutral Auditor role" "$auditor_prompt" '獨立審計者（Auditor，嚴格唯讀）'
wf_assert_not_contains "T1.21 auditor prompt contains no Codex/Claude agent name" "$auditor_prompt" 'Codex|Claude'
wf_assert_contains "T1.22 auditor prompt keeps literal <命令> guidance" "$auditor_prompt" '`<命令>`'
wf_assert_contains "T1.23 auditor prompt includes verdict keywords" "$auditor_prompt" '審計結論：通過.*審計結論：需修正'
wf_assert_contains "T1.24 auditor prompt uses default checklist path" "$auditor_prompt" 'audit-checklist\.md'

# Confirm-round 3C prompt contract
rm -f "$CODEX_PROMPT_LOG" "${OUT_DIR}/t1-audit-3c-blocked.md" "${OUT_DIR}/t1-audit-3c-blocked.md.prompt.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_PROMPT_OUT="$CODEX_PROMPT_LOG" \
  GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$AUDITOR" --mode milestone --milestone M1 --round 3 \
  --confirm-round --confirm-scope "abc123..def456" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --checklist "$CHK_FILE" --output "${OUT_DIR}/t1-audit-3c-blocked.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1.24a 3-agent invoke-auditor confirm-round 3C defaults to confirm-gate exit 1" 1 "$rc" "$out"
assert_file_missing "T1.24b 3-agent invoke-auditor blocked 3C creates no output" "${OUT_DIR}/t1-audit-3c-blocked.md"

rm -f "$CODEX_PROMPT_LOG" "${OUT_DIR}/t1-audit-3c.md" "${OUT_DIR}/t1-audit-3c.md.prompt.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_PROMPT_OUT="$CODEX_PROMPT_LOG" \
  GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$AUDITOR" --mode milestone --milestone M1 --round 3 \
  --confirm-round --confirm-scope "abc123..def456" --no-enforce-3c-gate \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --checklist "$CHK_FILE" --output "${OUT_DIR}/t1-audit-3c.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1.25 3-agent invoke-auditor confirm-round 3C exits 0" 0 "$rc" "$out"

auditor_3c_prompt=$(cat "$CODEX_PROMPT_LOG")
wf_assert_contains "T1.26 3C prompt includes 確認輪 3C" "$auditor_3c_prompt" '確認輪 3C'
wf_assert_contains "T1.27 3C prompt restricts to 第 3 輪修正 diff" "$auditor_3c_prompt" '第 3 輪修正 diff'
wf_assert_contains "T1.28 3C prompt enforces 第一層硬阻塞" "$auditor_3c_prompt" '第一層硬阻塞'
wf_assert_contains "T1.29 3C prompt includes exact confirm-scope" "$auditor_3c_prompt" 'abc123\.\.def456'
wf_assert_not_contains "T1.30 3C prompt contains no Codex" "$auditor_3c_prompt" 'Codex'

# Final mode
rm -f "$CODEX_PROMPT_LOG" "${OUT_DIR}/t1-audit-final.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_PROMPT_OUT="$CODEX_PROMPT_LOG" \
  GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t1-audit-final.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T1.31 3-agent invoke-auditor final exits 0" 0 "$rc" "$out"
wf_assert_contains "T1.32 final prompt mentions Final Success Audit" "$(cat "$CODEX_PROMPT_LOG")" 'Final Success Audit'

# ============================================================
# Section 2: 2-Agent and 1-Agent configurations (including AGY host-subtask exit 5)
# ============================================================
cfg_2cc="${WF_TEST_TMP}/cfg-2cc.conf"
write_default_cfg "$cfg_2cc" "claude,codex"
rm -f "${OUT_DIR}/t2cc-plan.md" "${OUT_DIR}/t2cc-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t2cc-plan.md" --config "$cfg_2cc" 2>&1) || rc=$?
wf_assert_rc "T2.1 2-agent (claude,codex) planner exits 0" 0 "$rc" "$out"
rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t2cc-audit.md" --config "$cfg_2cc" 2>&1) || rc=$?
wf_assert_rc "T2.2 2-agent (claude,codex) auditor exits 0" 0 "$rc" "$out"

cfg_2ax="${WF_TEST_TMP}/cfg-2ax.conf"
write_default_cfg "$cfg_2ax" "agy,codex"
rm -f "${OUT_DIR}/t2ax-plan.md" "${OUT_DIR}/t2ax-plan.md.prompt.md" "${OUT_DIR}/t2ax-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t2ax-plan.md" --config "$cfg_2ax" 2>&1) || rc=$?
wf_assert_rc "T2.3 2-agent (agy,codex) planner returns exit 5 (host-subtask)" 5 "$rc" "$out"
t2ax_prompt=$(extract_retained_prompt_path "$out")
assert_file_nonempty "T2.4 2-agent (agy,codex) planner keeps unique prompt file" "$t2ax_prompt"
wf_assert_contains "T2.5 agy planner exit 5 notice mentions check-artifacts.sh milestones" "$out" 'check-artifacts\.sh milestones'
rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t2ax-audit.md" --config "$cfg_2ax" 2>&1) || rc=$?
wf_assert_rc "T2.6 2-agent (agy,codex) auditor exits 0" 0 "$rc" "$out"

cfg_2ac="${WF_TEST_TMP}/cfg-2ac.conf"
write_default_cfg "$cfg_2ac" "agy,claude"
rm -f "${OUT_DIR}/t2ac-plan.md.prompt.md" "${OUT_DIR}/t2ac-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t2ac-plan.md" --config "$cfg_2ac" 2>&1) || rc=$?
wf_assert_rc "T2.7 2-agent (agy,claude) planner returns exit 5" 5 "$rc" "$out"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_MODE=valid-audit "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t2ac-audit.md" --config "$cfg_2ac" 2>&1) || rc=$?
wf_assert_rc "T2.8 2-agent (agy,claude) auditor dispatches to claude and exits 0" 0 "$rc" "$out"

# 1-Agent: claude only
cfg_1c="${WF_TEST_TMP}/cfg-1c.conf"
write_default_cfg "$cfg_1c" "claude"
rm -f "${OUT_DIR}/t2c-plan.md" "${OUT_DIR}/t2c-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t2c-plan.md" --config "$cfg_1c" 2>&1) || rc=$?
wf_assert_rc "T2.9 1-agent (claude) planner exits 0" 0 "$rc" "$out"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_MODE=valid-audit "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t2c-audit.md" --config "$cfg_1c" 2>&1) || rc=$?
wf_assert_rc "T2.10 1-agent (claude) auditor exits 0" 0 "$rc" "$out"

# 1-Agent: codex only
cfg_1x="${WF_TEST_TMP}/cfg-1x.conf"
write_default_cfg "$cfg_1x" "codex"
rm -f "${OUT_DIR}/t2x-plan.md" "${OUT_DIR}/t2x-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_MODE=valid-milestones GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t2x-plan.md" --config "$cfg_1x" 2>&1) || rc=$?
wf_assert_rc "T2.11 1-agent (codex) planner exits 0" 0 "$rc" "$out"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_MODE=valid-audit GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t2x-audit.md" --config "$cfg_1x" 2>&1) || rc=$?
wf_assert_rc "T2.12 1-agent (codex) auditor exits 0" 0 "$rc" "$out"

# 1-Agent: agy only (host-subtask exit 5, preserves prompt.md + guidance)
cfg_1a="${WF_TEST_TMP}/cfg-1a.conf"
write_default_cfg "$cfg_1a" "agy"
rm -f "${OUT_DIR}/t2a-plan.md" "${OUT_DIR}/t2a-plan.md.prompt.md" "${OUT_DIR}/t2a-audit.md" "${OUT_DIR}/t2a-audit.md.prompt.md"
rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t2a-plan.md" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T2.13 1-agent (agy) planner returns exit 5" 5 "$rc" "$out"
t2a_plan_prompt=$(extract_retained_prompt_path "$out")
assert_file_nonempty "T2.14 1-agent (agy) planner retains unique prompt file" "$t2a_plan_prompt"
wf_assert_contains "T2.15 agy planner prompt file contains contract keywords" "$(cat "$t2a_plan_prompt")" '高風險獨立切片'
wf_assert_contains "T2.16 agy planner exit 5 output includes unique prompt path" "$out" "${OUT_DIR}/\\.t2a-plan\\.md\\.prompt\\."
wf_assert_contains "T2.17 agy planner exit 5 output includes output path" "$out" "${OUT_DIR}/t2a-plan\\.md"
wf_assert_contains "T2.18 agy planner exit 5 output includes check-artifacts.sh milestones" "$out" 'check-artifacts\.sh milestones'

rc=0
out=$(PATH="$CLEAN_BIN" "$AUDITOR" --mode milestone --milestone M2 --round 1 \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t2a-audit.md" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T2.19 1-agent (agy) auditor returns exit 5" 5 "$rc" "$out"
t2a_audit_prompt=$(extract_retained_prompt_path "$out")
assert_file_nonempty "T2.20 1-agent (agy) auditor retains unique prompt file" "$t2a_audit_prompt"
wf_assert_contains "T2.21 agy auditor prompt file contains neutral Auditor role" "$(cat "$t2a_audit_prompt")" '獨立審計者（Auditor，嚴格唯讀）'
wf_assert_contains "T2.22 agy auditor exit 5 output includes unique prompt path" "$out" "${OUT_DIR}/\\.t2a-audit\\.md\\.prompt\\."
wf_assert_contains "T2.23 agy auditor exit 5 output includes output path" "$out" "${OUT_DIR}/t2a-audit\\.md"
wf_assert_contains "T2.24 agy auditor exit 5 output includes check-artifacts.sh audit" "$out" 'check-artifacts\.sh audit'

# ============================================================
# Section 3: --dry-run prefixes, path normalization, zero file creation, non-git check
# ============================================================
ABS_GIT_WORK=$(cd "$GIT_WORK" && pwd)
ABS_CALLER_DIR=$(cd "$CALLER_DIR" && pwd)

rc=0
planner_dry=$(cd "$CALLER_DIR" && PATH="$CLEAN_BIN" "$PLANNER" \
  --workdir ../git-work \
  --request inputs/req.md \
  --context inputs/ctx.md \
  --output dry-out/sub/milestones.md \
  --config "$cfg_3" \
  --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.1 planner --dry-run exits 0 even without CLI in PATH" 0 "$rc" "$planner_dry"
wf_assert_contains "T3.2 planner --dry-run prints normalized workdir" "$planner_dry" "^\\[DRY-RUN\\] workdir: ${ABS_GIT_WORK}\$"
wf_assert_contains "T3.3 planner --dry-run prints normalized request" "$planner_dry" "^\\[DRY-RUN\\] request: ${ABS_CALLER_DIR}/inputs/req\\.md\$"
wf_assert_contains "T3.4 planner --dry-run prints normalized context" "$planner_dry" "^\\[DRY-RUN\\] context: ${ABS_CALLER_DIR}/inputs/ctx\\.md\$"
wf_assert_contains "T3.5 planner --dry-run prints normalized output" "$planner_dry" "^\\[DRY-RUN\\] output:  ${ABS_CALLER_DIR}/dry-out/sub/milestones\\.md\$"
wf_assert_contains "T3.6 planner --dry-run prints agent" "$planner_dry" '^\[DRY-RUN\] agent: claude$'
wf_assert_contains "T3.7 planner --dry-run prints isolation" "$planner_dry" '^\[DRY-RUN\] isolation: external-cli$'
wf_assert_contains "T3.8 planner --dry-run prints readonly command" "$planner_dry" '^\[DRY-RUN\] command: claude -p --permission-mode plan'
wf_assert_not_contains "T3.9 planner --dry-run contains no .. segment" "$planner_dry" '\.\.'
assert_file_missing "T3.10 planner --dry-run creates no output directory" "${CALLER_DIR}/dry-out"
assert_no_temp_prompt_files "T3.11 planner --dry-run creates no temp prompt file" "${CALLER_DIR}/dry-out/sub/milestones.md"

rc=0
auditor_dry_m=$(cd "$CALLER_DIR" && PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" \
  --mode milestone --milestone M1 --round 3 --confirm-round --confirm-scope "abc123..def456" \
  --workdir ../git-work \
  --request inputs/req.md \
  --milestones inputs/ms.md \
  --checklist inputs/chk.md \
  --output dry-out/sub/audit.md \
  --config "$cfg_3" \
  --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.12 auditor milestone+3C --dry-run exits 0" 0 "$rc" "$auditor_dry_m"
wf_assert_contains "T3.13 auditor --dry-run prints mode" "$auditor_dry_m" '^\[DRY-RUN\] mode:       milestone$'
wf_assert_contains "T3.14 auditor --dry-run prints confirm-round: 1" "$auditor_dry_m" '^\[DRY-RUN\] confirm-round: 1$'
wf_assert_contains "T3.15 auditor --dry-run prints confirm-scope" "$auditor_dry_m" '^\[DRY-RUN\] confirm-scope: abc123\.\.def456$'
wf_assert_contains "T3.16 auditor --dry-run prints workdir" "$auditor_dry_m" "^\\[DRY-RUN\\] workdir:    ${ABS_GIT_WORK}\$"
wf_assert_contains "T3.17 auditor --dry-run prints request" "$auditor_dry_m" "^\\[DRY-RUN\\] request:    ${ABS_CALLER_DIR}/inputs/req\\.md\$"
wf_assert_contains "T3.18 auditor --dry-run prints milestones" "$auditor_dry_m" "^\\[DRY-RUN\\] milestones: ${ABS_CALLER_DIR}/inputs/ms\\.md\$"
wf_assert_contains "T3.19 auditor --dry-run prints checklist" "$auditor_dry_m" "^\\[DRY-RUN\\] checklist:  ${ABS_CALLER_DIR}/inputs/chk\\.md\$"
wf_assert_contains "T3.20 auditor --dry-run prints output" "$auditor_dry_m" "^\\[DRY-RUN\\] output:     ${ABS_CALLER_DIR}/dry-out/sub/audit\\.md\$"
wf_assert_contains "T3.21 auditor --dry-run prints agent" "$auditor_dry_m" '^\[DRY-RUN\] agent: codex$'
wf_assert_contains "T3.22 auditor --dry-run prints isolation" "$auditor_dry_m" '^\[DRY-RUN\] isolation: external-cli$'
wf_assert_contains "T3.23 auditor --dry-run prints readonly command" "$auditor_dry_m" '^\[DRY-RUN\] command: codex exec -C '
wf_assert_not_contains "T3.24 auditor git workdir omits --skip-git-repo-check" "$auditor_dry_m" '[[:space:]]--skip-git-repo-check([[:space:]]|$)'
assert_file_missing "T3.25 auditor --dry-run creates no output directory" "${CALLER_DIR}/dry-out"

# Final mode dry-run + non-git workdir with GIT_CEILING_DIRECTORIES
rc=0
auditor_dry_nongit=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" \
  --mode final --workdir "$NONGIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/dry-nongit/audit.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.26 auditor final non-git --dry-run exits 0" 0 "$rc" "$auditor_dry_nongit"
wf_assert_contains "T3.27 auditor final --dry-run prints confirm-round: 0" "$auditor_dry_nongit" '^\[DRY-RUN\] confirm-round: 0$'
wf_assert_contains "T3.28 auditor non-git adds --skip-git-repo-check" "$auditor_dry_nongit" '[[:space:]]--skip-git-repo-check([[:space:]]|$)'
assert_file_missing "T3.29 auditor non-git --dry-run creates no output dir" "${OUT_DIR}/dry-nongit"

# AGY dry-run (host-subtask)
rc=0
agy_dry=$(PATH="$CLEAN_BIN" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" \
  --output "${OUT_DIR}/dry-agy/milestones.md" --config "$cfg_1a" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.30 agy planner --dry-run exits 0" 0 "$rc" "$agy_dry"
wf_assert_contains "T3.31 agy planner --dry-run prints isolation: host-subtask" "$agy_dry" '^\[DRY-RUN\] isolation: host-subtask$'
assert_file_missing "T3.32 agy planner --dry-run creates no output dir" "${OUT_DIR}/dry-agy"

# Missing config in --dry-run still exits 2
ro_dry_dir="${WF_TEST_TMP}/ro-dry"
mkdir -p "$ro_dry_dir"
chmod 555 "$ro_dry_dir"
rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" \
  --output "${ro_dry_dir}/sub/milestones.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.33 planner --dry-run succeeds under read-only output parent" 0 "$rc" "$out"

rc=0
out=$(PATH="$CLEAN_BIN" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${ro_dry_dir}/sub/audit.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.34 auditor --dry-run succeeds under read-only output parent" 0 "$rc" "$out"
chmod 755 "$ro_dry_dir"

rc=0
out=$(WORKFLOW_CONFIG="${WF_TEST_TMP}/no-such.conf" PATH="$CLEAN_BIN" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" \
  --output "${OUT_DIR}/dry-miss.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.35 planner --dry-run with missing config exits 2" 2 "$rc" "$out"

rc=0
out=$(WORKFLOW_CONFIG="${WF_TEST_TMP}/no-such.conf" PATH="$CLEAN_BIN" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/dry-miss-a.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.36 auditor --dry-run with missing config exits 2" 2 "$rc" "$out"

# ============================================================
# Section 4: Invalid --confirm-round / --confirm-scope / --mode combinations (all exit 1)
# ============================================================
rc=0
out=$("$AUDITOR" --mode milestone --round 1 --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/err1.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.1 milestone without --milestone exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --mode milestone --milestone M1 --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/err2.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.2 milestone without --round exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --mode milestone --milestone M1 --round 3 --confirm-round --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/err3.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.3 --confirm-round without --confirm-scope exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --mode milestone --milestone M1 --round 3 --confirm-round --confirm-scope "" --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/err4.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.4 --confirm-round with empty --confirm-scope exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --mode milestone --milestone M1 --round 3 --confirm-scope "abc..def" --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/err5.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.5 --confirm-scope without --confirm-round exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --mode final --confirm-round --confirm-scope "abc..def" --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/err6.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.6 --mode final with --confirm-round + --confirm-scope exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --mode final --confirm-round --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/err7.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.7 --mode final with --confirm-round exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --mode final --confirm-scope "abc..def" --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/err8.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.8 --mode final with --confirm-scope exits 1" 1 "$rc" "$out"

# ============================================================
# Section 5: Exact exit code propagation, --agent/--tier, and check-artifacts gate
# ============================================================
missing_cfg="${WF_TEST_TMP}/does-not-exist.conf"

rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" \
  "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t5-miss-p.md" 2>&1) || rc=$?
wf_assert_rc "T5.1 planner missing config exits 2" 2 "$rc" "$out"
assert_no_temp_prompt_files "T5.2 planner missing config cleans up temp prompt file" "${OUT_DIR}/t5-miss-p.md"

rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" \
  "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t5-miss-a.md" 2>&1) || rc=$?
wf_assert_rc "T5.3 auditor missing config exits 2" 2 "$rc" "$out"
assert_no_temp_prompt_files "T5.4 auditor missing config cleans up temp prompt file" "${OUT_DIR}/t5-miss-a.md"

# Missing CLI -> exit 3
rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t5-nocli-p.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T5.5 planner missing CLI exits 3" 3 "$rc" "$out"
assert_no_temp_prompt_files "T5.6 planner missing CLI cleans up temp prompt file" "${OUT_DIR}/t5-nocli-p.md"

rc=0
out=$(PATH="$CLEAN_BIN" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t5-nocli-a.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T5.7 auditor missing CLI exits 3" 3 "$rc" "$out"
assert_no_temp_prompt_files "T5.8 auditor missing CLI cleans up temp prompt file" "${OUT_DIR}/t5-nocli-a.md"

# CLI runtime failure -> propagates exit code and cleans temp prompt file
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_EXIT=7 "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t5-fail-p.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T5.9 planner propagates CLI exit 7" 7 "$rc" "$out"
assert_no_temp_prompt_files "T5.10 planner cleans up temp prompt file on CLI failure" "${OUT_DIR}/t5-fail-p.md"

# Invalid output blocked by check-artifacts.sh
rm -f "${OUT_DIR}/t5-bad-p.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_MODE=invalid-milestones "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t5-bad-p.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc_nonzero "T5.11 planner rejects invalid milestones via check-artifacts.sh" "$rc" "$out"

printf 'prior\n' > "${OUT_DIR}/t5-bad-a.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_MODE=invalid-audit GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t5-bad-a.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc_nonzero "T5.12 auditor rejects invalid audit via check-artifacts.sh" "$rc" "$out"

wf_assert_eq "T5.12a invalid audit preserves prior report" "prior" "$(cat "${OUT_DIR}/t5-bad-a.md")"

# --agent + --tier pass-through without config file (supports M6 wrapper reuse)
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t5-agent-p.md"
rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$PLANNER" --agent claude --tier fast --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t5-agent-p.md" 2>&1) || rc=$?
wf_assert_rc "T5.13 planner --agent claude --tier fast works without config" 0 "$rc" "$out"
wf_assert_contains "T5.14 planner --tier fast resolves sonnet model" "$(cat "$CLAUDE_LOG")" '^ARG=sonnet$'

rm -f "$CODEX_LOG" "${OUT_DIR}/t5-agent-a.md"
rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$AUDITOR" --agent codex --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t5-agent-a.md" 2>&1) || rc=$?
wf_assert_rc "T5.15 auditor --agent codex works without config" 0 "$rc" "$out"

# ============================================================
# Section 6: Symlinked skill directory invocation (cd -P resolution)
# ============================================================
SYM_SKILLS="${WF_TEST_TMP}/skills"
mkdir -p "$SYM_SKILLS"
wf_test_dir_link "${TW_ROOT}/skill" "${SYM_SKILLS}/teamwork-workflow"

rm -f "${OUT_DIR}/t6-sym-plan.md" "${OUT_DIR}/t6-sym-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" "${SYM_SKILLS}/teamwork-workflow/scripts/invoke-planner.sh" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t6-sym-plan.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T6.1 symlinked invoke-planner.sh resolves repo root and succeeds" 0 "$rc" "$out"

rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "${SYM_SKILLS}/teamwork-workflow/scripts/invoke-auditor.sh" \
  --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${OUT_DIR}/t6-sym-audit.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T6.2 symlinked invoke-auditor.sh resolves repo root and succeeds" 0 "$rc" "$out"

# ============================================================
# Section 7: B1 preservation tests (pre-existing file, symlink, overlapping --request)
# ============================================================
B1_DIR="${WF_TEST_TMP}/b1-preserve"
mkdir -p "$B1_DIR"

PREEXIST_CONTENT="DO_NOT_OVERWRITE_OR_DELETE_REGULAR_FILE"
SYMLINK_CONTENT="DO_NOT_OVERWRITE_SYMLINK_TARGET"
OVERLAP_REQ_CONTENT=$(cat "$REQ_FILE")

# --- 7A: Planner preservation across exit 0, exit 2, exit 5 ---
# 7A-1: Pre-existing regular file at ${OUTPUT}.prompt.md
p_reg_out="${B1_DIR}/p-reg.md"
printf '%s\n' "$PREEXIST_CONTENT" > "${p_reg_out}.prompt.md"

rc=0
out=$(PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "$p_reg_out" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.1 planner exit 0 with pre-existing .prompt.md succeeds" 0 "$rc" "$out"
assert_file_exact "T7.2 planner exit 0 preserves pre-existing .prompt.md content" "${p_reg_out}.prompt.md" "$PREEXIST_CONTENT"
assert_no_temp_prompt_files "T7.3 planner exit 0 cleans up unique temp prompt file" "$p_reg_out"

rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "$p_reg_out" 2>&1) || rc=$?
wf_assert_rc "T7.4 planner exit 2 with pre-existing .prompt.md exits 2" 2 "$rc" "$out"
assert_file_exact "T7.5 planner exit 2 preserves pre-existing .prompt.md content" "${p_reg_out}.prompt.md" "$PREEXIST_CONTENT"
assert_no_temp_prompt_files "T7.6 planner exit 2 cleans up unique temp prompt file" "$p_reg_out"

rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "$p_reg_out" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T7.7 planner exit 5 with pre-existing .prompt.md returns 5" 5 "$rc" "$out"
assert_file_exact "T7.8 planner exit 5 preserves pre-existing .prompt.md content" "${p_reg_out}.prompt.md" "$PREEXIST_CONTENT"
p_reg_unique=$(extract_retained_prompt_path "$out")
wf_assert_ne "T7.9 planner exit 5 retained prompt differs from ${p_reg_out}.prompt.md" "${p_reg_out}.prompt.md" "$p_reg_unique"
assert_file_nonempty "T7.10 planner exit 5 retains new unique prompt file" "$p_reg_unique"

# 7A-2: Pre-existing symlink at ${OUTPUT}.prompt.md pointing to target file
p_sym_out="${B1_DIR}/p-sym.md"
p_sym_target="${B1_DIR}/p-sym-target.txt"
printf '%s\n' "$SYMLINK_CONTENT" > "$p_sym_target"
ln -s "$p_sym_target" "${p_sym_out}.prompt.md"

rc=0
out=$(PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "$p_sym_out" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.11 planner exit 0 with symlink .prompt.md succeeds" 0 "$rc" "$out"
assert_is_symlink "T7.12 planner exit 0 keeps symlink intact" "${p_sym_out}.prompt.md"
assert_file_exact "T7.13 planner exit 0 preserves symlink target content" "$p_sym_target" "$SYMLINK_CONTENT"
assert_no_temp_prompt_files "T7.14 planner exit 0 cleans up unique temp prompt file (symlink case)" "$p_sym_out"

rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "$p_sym_out" 2>&1) || rc=$?
wf_assert_rc "T7.15 planner exit 2 with symlink .prompt.md exits 2" 2 "$rc" "$out"
assert_is_symlink "T7.16 planner exit 2 keeps symlink intact" "${p_sym_out}.prompt.md"
assert_file_exact "T7.17 planner exit 2 preserves symlink target content" "$p_sym_target" "$SYMLINK_CONTENT"

rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "$p_sym_out" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T7.18 planner exit 5 with symlink .prompt.md returns 5" 5 "$rc" "$out"
assert_is_symlink "T7.19 planner exit 5 keeps symlink intact" "${p_sym_out}.prompt.md"
assert_file_exact "T7.20 planner exit 5 preserves symlink target content" "$p_sym_target" "$SYMLINK_CONTENT"
p_sym_unique=$(extract_retained_prompt_path "$out")
wf_assert_ne "T7.21 planner exit 5 retained prompt differs from symlink path" "${p_sym_out}.prompt.md" "$p_sym_unique"
assert_file_nonempty "T7.22 planner exit 5 retains new unique prompt file (symlink case)" "$p_sym_unique"

# 7A-3: Overlapping --request named ${OUTPUT}.prompt.md
p_ov_out="${B1_DIR}/p-overlap.md"
p_ov_req="${p_ov_out}.prompt.md"
printf '%s\n' "$OVERLAP_REQ_CONTENT" > "$p_ov_req"

rc=0
out=$(PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$p_ov_req" --output "$p_ov_out" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.23 planner exit 0 with overlapping --request succeeds" 0 "$rc" "$out"
assert_file_exact "T7.24 planner exit 0 preserves overlapping --request file" "$p_ov_req" "$OVERLAP_REQ_CONTENT"
assert_no_temp_prompt_files "T7.25 planner exit 0 cleans up unique temp prompt file (overlap case)" "$p_ov_out"

rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$p_ov_req" --output "$p_ov_out" 2>&1) || rc=$?
wf_assert_rc "T7.26 planner exit 2 with overlapping --request exits 2" 2 "$rc" "$out"
assert_file_exact "T7.27 planner exit 2 preserves overlapping --request file" "$p_ov_req" "$OVERLAP_REQ_CONTENT"

rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" --workdir "$GIT_WORK" --request "$p_ov_req" --output "$p_ov_out" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T7.28 planner exit 5 with overlapping --request returns 5" 5 "$rc" "$out"
assert_file_exact "T7.29 planner exit 5 preserves overlapping --request file" "$p_ov_req" "$OVERLAP_REQ_CONTENT"
p_ov_unique=$(extract_retained_prompt_path "$out")
wf_assert_ne "T7.30 planner exit 5 retained prompt differs from overlapping --request" "$p_ov_req" "$p_ov_unique"
assert_file_nonempty "T7.31 planner exit 5 retains new unique prompt file (overlap case)" "$p_ov_unique"
wf_assert_contains "T7.32 planner exit 5 retained prompt references overlapping --request" "$(cat "$p_ov_unique")" "$p_ov_req"

# --- 7B: Auditor preservation across exit 0, exit 2, exit 5 ---
# 7B-1: Pre-existing regular file at ${OUTPUT}.prompt.md
a_reg_out="${B1_DIR}/a-reg.md"
printf '%s\n' "$PREEXIST_CONTENT" > "${a_reg_out}.prompt.md"

rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "$a_reg_out" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.33 auditor exit 0 with pre-existing .prompt.md succeeds" 0 "$rc" "$out"
assert_file_exact "T7.34 auditor exit 0 preserves pre-existing .prompt.md content" "${a_reg_out}.prompt.md" "$PREEXIST_CONTENT"
assert_no_temp_prompt_files "T7.35 auditor exit 0 cleans up unique temp prompt file" "$a_reg_out"

rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "$a_reg_out" 2>&1) || rc=$?
wf_assert_rc "T7.36 auditor exit 2 with pre-existing .prompt.md exits 2" 2 "$rc" "$out"
assert_file_exact "T7.37 auditor exit 2 preserves pre-existing .prompt.md content" "${a_reg_out}.prompt.md" "$PREEXIST_CONTENT"
assert_no_temp_prompt_files "T7.38 auditor exit 2 cleans up unique temp prompt file" "$a_reg_out"

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "$a_reg_out" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T7.39 auditor exit 5 with pre-existing .prompt.md returns 5" 5 "$rc" "$out"
assert_file_exact "T7.40 auditor exit 5 preserves pre-existing .prompt.md content" "${a_reg_out}.prompt.md" "$PREEXIST_CONTENT"
a_reg_unique=$(extract_retained_prompt_path "$out")
wf_assert_ne "T7.41 auditor exit 5 retained prompt differs from ${a_reg_out}.prompt.md" "${a_reg_out}.prompt.md" "$a_reg_unique"
assert_file_nonempty "T7.42 auditor exit 5 retains new unique prompt file" "$a_reg_unique"

# 7B-2: Pre-existing symlink at ${OUTPUT}.prompt.md pointing to target file
a_sym_out="${B1_DIR}/a-sym.md"
a_sym_target="${B1_DIR}/a-sym-target.txt"
printf '%s\n' "$SYMLINK_CONTENT" > "$a_sym_target"
ln -s "$a_sym_target" "${a_sym_out}.prompt.md"

rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "$a_sym_out" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.43 auditor exit 0 with symlink .prompt.md succeeds" 0 "$rc" "$out"
assert_is_symlink "T7.44 auditor exit 0 keeps symlink intact" "${a_sym_out}.prompt.md"
assert_file_exact "T7.45 auditor exit 0 preserves symlink target content" "$a_sym_target" "$SYMLINK_CONTENT"
assert_no_temp_prompt_files "T7.46 auditor exit 0 cleans up unique temp prompt file (symlink case)" "$a_sym_out"

rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "$a_sym_out" 2>&1) || rc=$?
wf_assert_rc "T7.47 auditor exit 2 with symlink .prompt.md exits 2" 2 "$rc" "$out"
assert_is_symlink "T7.48 auditor exit 2 keeps symlink intact" "${a_sym_out}.prompt.md"
assert_file_exact "T7.49 auditor exit 2 preserves symlink target content" "$a_sym_target" "$SYMLINK_CONTENT"

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "$a_sym_out" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T7.50 auditor exit 5 with symlink .prompt.md returns 5" 5 "$rc" "$out"
assert_is_symlink "T7.51 auditor exit 5 keeps symlink intact" "${a_sym_out}.prompt.md"
assert_file_exact "T7.52 auditor exit 5 preserves symlink target content" "$a_sym_target" "$SYMLINK_CONTENT"
a_sym_unique=$(extract_retained_prompt_path "$out")
wf_assert_ne "T7.53 auditor exit 5 retained prompt differs from symlink path" "${a_sym_out}.prompt.md" "$a_sym_unique"
assert_file_nonempty "T7.54 auditor exit 5 retains new unique prompt file (symlink case)" "$a_sym_unique"

# 7B-3: Overlapping --request named ${OUTPUT}.prompt.md
a_ov_out="${B1_DIR}/a-overlap.md"
a_ov_req="${a_ov_out}.prompt.md"
printf '%s\n' "$OVERLAP_REQ_CONTENT" > "$a_ov_req"

rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$a_ov_req" --milestones "$MS_FILE" --output "$a_ov_out" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.55 auditor exit 0 with overlapping --request succeeds" 0 "$rc" "$out"
assert_file_exact "T7.56 auditor exit 0 preserves overlapping --request file" "$a_ov_req" "$OVERLAP_REQ_CONTENT"
assert_no_temp_prompt_files "T7.57 auditor exit 0 cleans up unique temp prompt file (overlap case)" "$a_ov_out"

rc=0
out=$(WORKFLOW_CONFIG="$missing_cfg" PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$a_ov_req" --milestones "$MS_FILE" --output "$a_ov_out" 2>&1) || rc=$?
wf_assert_rc "T7.58 auditor exit 2 with overlapping --request exits 2" 2 "$rc" "$out"
assert_file_exact "T7.59 auditor exit 2 preserves overlapping --request file" "$a_ov_req" "$OVERLAP_REQ_CONTENT"

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$a_ov_req" --milestones "$MS_FILE" --output "$a_ov_out" --config "$cfg_1a" 2>&1) || rc=$?
wf_assert_rc "T7.60 auditor exit 5 with overlapping --request returns 5" 5 "$rc" "$out"
assert_file_exact "T7.61 auditor exit 5 preserves overlapping --request file" "$a_ov_req" "$OVERLAP_REQ_CONTENT"
a_ov_unique=$(extract_retained_prompt_path "$out")
wf_assert_ne "T7.62 auditor exit 5 retained prompt differs from overlapping --request" "$a_ov_req" "$a_ov_unique"
assert_file_nonempty "T7.63 auditor exit 5 retains new unique prompt file (overlap case)" "$a_ov_unique"
wf_assert_contains "T7.64 auditor exit 5 retained prompt references overlapping --request" "$(cat "$a_ov_unique")" "$a_ov_req"

# 7C: mktemp failure under read-only output directory exits 1 cleanly
ro_b1_dir="${B1_DIR}/ro-out"
mkdir -p "$ro_b1_dir"
chmod 555 "$ro_b1_dir"

rc=0
out=$(PATH="$MOCK_PATH" "$PLANNER" --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${ro_b1_dir}/plan.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.65 planner mktemp failure under read-only dir exits 1" 1 "$rc" "$out"

rc=0
out=$(PATH="$MOCK_PATH" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" --output "${ro_b1_dir}/audit.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T7.66 auditor mktemp failure under read-only dir exits 1" 1 "$rc" "$out"

chmod 755 "$ro_b1_dir"

# ============================================================
# Section 8: RAG flag pass-through (--rag-db, --rag-harness-root)
# ============================================================
RAG_ROOT="${WF_TEST_TMP}/rag-harness"
RAG_DB_PATH="${WF_TEST_TMP}/rag.sqlite"
mkdir -p "${RAG_ROOT}/setup/rag-lib/teamwork"
printf '# stub\n' > "${RAG_ROOT}/setup/rag-lib/rag_mcp.py"
printf '# stub\n' > "${RAG_ROOT}/setup/rag-lib/teamwork/tw_adapter.py"

rc=0
out=$(WORKFLOW_LANG=en "$PLANNER" --help 2>&1) || rc=$?
wf_assert_rc "T8.1 planner --help exits 0" 0 "$rc" "$out"
wf_assert_contains "T8.2 planner --help lists --rag-db" "$out" '  --rag-db '
wf_assert_contains "T8.3 planner --help lists --rag-harness-root" "$out" '  --rag-harness-root '

rc=0
out=$(WORKFLOW_LANG=en "$AUDITOR" --help 2>&1) || rc=$?
wf_assert_rc "T8.4 auditor --help exits 0" 0 "$rc" "$out"
wf_assert_contains "T8.5 auditor --help lists --rag-db" "$out" '  --rag-db '
wf_assert_contains "T8.6 auditor --help lists --rag-harness-root" "$out" '  --rag-harness-root '

rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t8-p-dry.md" \
  --config "$cfg_3" --rag-harness-root "$RAG_ROOT" --rag-db "$RAG_DB_PATH" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.7 planner --dry-run with RAG flags exits 0" 0 "$rc" "$out"
wf_assert_contains "T8.8 planner --dry-run prints [DRY-RUN] rag with db" "$out" "^\\[DRY-RUN\\] rag: root=${RAG_ROOT} db=${RAG_DB_PATH}\$"

rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t8-p-cli-dry.md" \
  --config "$cfg_3" --rag-harness-root "$RAG_ROOT" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.9 planner --dry-run with root-only RAG exits 0" 0 "$rc" "$out"
wf_assert_contains "T8.10 planner --dry-run prints [DRY-RUN] rag cli mode" "$out" "^\\[DRY-RUN\\] rag: root=${RAG_ROOT} mode=cli\$"

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" \
  --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t8-a-dry.md" --config "$cfg_3" \
  --rag-harness-root "$RAG_ROOT" --rag-db "$RAG_DB_PATH" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.11 auditor --dry-run with RAG flags exits 0" 0 "$rc" "$out"
wf_assert_contains "T8.12 auditor --dry-run prints [DRY-RUN] rag with db" "$out" "^\\[DRY-RUN\\] rag: root=${RAG_ROOT} db=${RAG_DB_PATH}\$"

rm -f "$CLAUDE_PROMPT_LOG" "${OUT_DIR}/t8-p-real.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_PROMPT_OUT="$CLAUDE_PROMPT_LOG" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t8-p-real.md" \
  --config "$cfg_3" --rag-harness-root "$RAG_ROOT" --rag-db "$RAG_DB_PATH" 2>&1) || rc=$?
wf_assert_rc "T8.13 planner real run with RAG flags exits 0" 0 "$rc" "$out"
t8_p_prompt=$(cat "$CLAUDE_PROMPT_LOG")
wf_assert_contains "T8.14 planner prompt receives tw_adapter.py planner --db" "$t8_p_prompt" "tw_adapter\\.py planner --db ${RAG_DB_PATH}"
wf_assert_contains "T8.15 planner prompt receives Read-Only RAG Context Guidance" "$t8_p_prompt" 'Read-Only RAG Context Guidance:'

rm -f "$CODEX_PROMPT_LOG" "${OUT_DIR}/t8-a-real.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_PROMPT_OUT="$CODEX_PROMPT_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" \
  --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t8-a-real.md" --config "$cfg_3" \
  --rag-harness-root "$RAG_ROOT" --rag-db "$RAG_DB_PATH" 2>&1) || rc=$?
wf_assert_rc "T8.16 auditor real run with RAG flags exits 0" 0 "$rc" "$out"
t8_a_prompt=$(cat "$CODEX_PROMPT_LOG")
wf_assert_contains "T8.17 auditor prompt receives tw_adapter.py auditor --db" "$t8_a_prompt" "tw_adapter\\.py auditor --db ${RAG_DB_PATH}"
wf_assert_contains "T8.18 auditor prompt receives Read-Only RAG Context Guidance" "$t8_a_prompt" 'Read-Only RAG Context Guidance:'

# Missing value errors -> exit 1
rc=0
out=$("$PLANNER" --rag-db 2>&1) || rc=$?
wf_assert_rc "T8.19 planner --rag-db missing value exits 1" 1 "$rc" "$out"

rc=0
out=$("$PLANNER" --rag-db "" 2>&1) || rc=$?
wf_assert_rc "T8.20 planner --rag-db empty value exits 1" 1 "$rc" "$out"

rc=0
out=$("$PLANNER" --rag-harness-root 2>&1) || rc=$?
wf_assert_rc "T8.21 planner --rag-harness-root missing value exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --rag-db 2>&1) || rc=$?
wf_assert_rc "T8.22 auditor --rag-db missing value exits 1" 1 "$rc" "$out"

rc=0
out=$("$AUDITOR" --rag-harness-root "" 2>&1) || rc=$?
wf_assert_rc "T8.23 auditor --rag-harness-root empty value exits 1" 1 "$rc" "$out"

# Unchanged behavior without RAG flags
rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t8-p-norag-dry.md" \
  --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.24 planner --dry-run without RAG flags exits 0" 0 "$rc" "$out"
wf_assert_not_contains "T8.25 planner --dry-run without RAG flags omits [DRY-RUN] rag" "$out" '^\[DRY-RUN\] rag:'

rm -f "$CLAUDE_PROMPT_LOG" "${OUT_DIR}/t8-p-norag.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_PROMPT_OUT="$CLAUDE_PROMPT_LOG" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t8-p-norag.md" \
  --config "$cfg_3" 2>&1) || rc=$?
wf_assert_not_contains "T8.26 planner prompt without RAG flags omits RAG guidance" "$(cat "$CLAUDE_PROMPT_LOG")" 'Read-Only RAG Context Guidance:|tw_adapter\.py'

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" \
  --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t8-a-norag-dry.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.27 auditor --dry-run without RAG flags exits 0" 0 "$rc" "$out"
wf_assert_not_contains "T8.28 auditor --dry-run without RAG flags omits [DRY-RUN] rag" "$out" '^\[DRY-RUN\] rag:'

rm -f "$CODEX_PROMPT_LOG" "${OUT_DIR}/t8-a-norag.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_PROMPT_OUT="$CODEX_PROMPT_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" \
  --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t8-a-norag.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_not_contains "T8.29 auditor prompt without RAG flags omits RAG guidance" "$(cat "$CODEX_PROMPT_LOG")" 'Read-Only RAG Context Guidance:|tw_adapter\.py'

# ============================================================
# Section 9: Proactive Domain Review contracts (M4)
# ============================================================

# Default inline-budget (Planner=16384, Auditor=8192) and manual override
rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t9-p-dry.md" \
  --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_contains "T9.1 planner --dry-run default inline-budget is 16384" "$out" '^\[DRY-RUN\] inline-budget: 16384$'

rc=0
out=$(PATH="$CLEAN_BIN" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t9-p-dry-override.md" \
  --inline-budget 4096 --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_contains "T9.2 planner --dry-run manual --inline-budget override works" "$out" '^\[DRY-RUN\] inline-budget: 4096$'

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" \
  --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t9-a-dry.md" --config "$cfg_3" --dry-run 2>&1) || rc=$?
wf_assert_contains "T9.3 auditor --dry-run default inline-budget remains 8192" "$out" '^\[DRY-RUN\] inline-budget: 8192$'

# Localized --help shows 16384 and exit code 6
help_en=$(WORKFLOW_LANG=en "$PLANNER" --help 2>&1) || true
wf_assert_contains "T9.4 planner --help (en) shows default 16384" "$help_en" 'default: 16384'
wf_assert_contains "T9.5 planner --help (en) documents exit 6 Need-Clarification" "$help_en" '6.*Need-Clarification'

help_zh=$(WORKFLOW_LANG=zh-TW "$PLANNER" --help 2>&1) || true
wf_assert_contains "T9.6 planner --help (zh-TW) shows default 16384" "$help_zh" '預設：16384'
wf_assert_contains "T9.7 planner --help (zh-TW) documents exit 6 Need-Clarification" "$help_zh" '6.*Need-Clarification'

# Planner prompt contains Proactive Domain Review contracts alongside 4 headings
wf_assert_contains "T9.8 planner prompt includes Need-Clarification: yes" "$planner_prompt" 'Need-Clarification: yes'
wf_assert_contains "T9.9 planner prompt includes ## 缺漏項 and ## 建議問題" "$planner_prompt" '## 缺漏項.*## 建議問題'
wf_assert_contains "T9.10 planner prompt includes 1-round clarification limit" "$planner_prompt" '上限 1 輪'
wf_assert_contains "T9.11 planner prompt includes read-only >300 lines Grep <=150 lines rule" "$planner_prompt" '300 行.*Grep.*150 行'

# Planner Need-Clarification dispatch handling (exit 6 on valid, exit 1 on missing heading)
rm -f "${OUT_DIR}/t9-nc-ok.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_MODE="need-clarification" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t9-nc-ok.md" \
  --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T9.12 planner valid Need-Clarification exits 6" 6 "$rc" "$out"
wf_assert_contains "T9.13 planner valid Need-Clarification reports clarification" "$out" 'Need-Clarification: yes'
assert_file_nonempty "T9.14 planner valid Need-Clarification preserves output file" "${OUT_DIR}/t9-nc-ok.md"
assert_no_temp_prompt_files "T9.15 planner valid Need-Clarification removes temp prompt file" "${OUT_DIR}/t9-nc-ok.md"

rm -f "${OUT_DIR}/t9-nc-noq.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_MODE="need-clarification-no-questions" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t9-nc-noq.md" \
  --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T9.16 planner Need-Clarification missing ## 建議問題 exits 1" 1 "$rc" "$out"

rm -f "${OUT_DIR}/t9-nc-nog.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_MODE="need-clarification-no-gaps" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t9-nc-nog.md" \
  --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T9.17 planner Need-Clarification missing ## 缺漏項 exits 1" 1 "$rc" "$out"

rm -f "${OUT_DIR}/t9-normal.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_MODE="valid-milestones" "$PLANNER" \
  --workdir "$GIT_WORK" --request "$REQ_FILE" --output "${OUT_DIR}/t9-normal.md" \
  --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T9.18 planner normal milestones output path unchanged (exits 0)" 0 "$rc" "$out"

# Auditor prompt domain blind-spot check contract
wf_assert_contains "T9.19 auditor prompt includes 領域盲點檢查 section" "$auditor_prompt" '領域盲點檢查'
wf_assert_contains "T9.20 auditor prompt respects [非目標]/[略過]/豁免：" "$auditor_prompt" '\[非目標\].*\[略過\].*豁免：'
wf_assert_contains "T9.21 auditor prompt includes 重大三條件 blocking criterion" "$auditor_prompt" '重大三條件'
wf_assert_contains "T9.22 auditor prompt includes [領域提醒] tag" "$auditor_prompt" '\[領域提醒\]'
wf_assert_contains "T9.23 auditor prompt includes 避免靜默放行" "$auditor_prompt" '避免靜默放行'

# Auditor report containing [領域提醒] passes check-artifacts.sh audit
rm -f "${OUT_DIR}/t9-audit-reminder.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_MODE="valid-audit-domain-reminder" \
  GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" "$AUDITOR" \
  --mode final --workdir "$GIT_WORK" --request "$REQ_FILE" --milestones "$MS_FILE" \
  --output "${OUT_DIR}/t9-audit-reminder.md" --config "$cfg_3" 2>&1) || rc=$?
wf_assert_rc "T9.24 auditor report with [領域提醒] exits 0 and passes check-artifacts" 0 "$rc" "$out"
wf_assert_contains "T9.25 auditor report with [領域提醒] prints verified message" "$out" "Audit report verified: ${OUT_DIR}/t9-audit-reminder\\.md \\(審計結論：通過\\)"

wf_test_summary 252
