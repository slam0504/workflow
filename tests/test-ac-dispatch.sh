#!/usr/bin/env bash
# Automated test suite for lib/wf-dispatch.sh agent-context (AC) injection, guardrails & degradation (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
DISPATCH="${REPO_ROOT}/lib/wf-dispatch.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
SELF_TEST="${SCRIPT_DIR}/test-ac-dispatch.sh"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home
unset WORKFLOW_RAG_HARNESS_ROOT
unset WORKFLOW_RAG_DB
unset WORKFLOW_AC_ROOT
unset WORKFLOW_AC_PYTHON
unset WORKFLOW_AC_CONFIG_DIR
unset WORKFLOW_AC_LOCAL_CONFIG

if [ ! -f "$COMMON_LIB" ]; then
  wf_test_fail "T0 lib/workflow-common.sh exists" "missing: ${COMMON_LIB}"
  wf_test_summary
  exit 1
fi

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

# --- T0: Existence, executability, syntax, no heredoc/herestring ---
if [ ! -x "$DISPATCH" ]; then
  wf_test_fail "T0.1 lib/wf-dispatch.sh exists and is executable" "missing or not executable: ${DISPATCH}"
  wf_test_summary
  exit 1
fi
wf_test_pass "T0.1 lib/wf-dispatch.sh exists and is executable"

rc=0
/bin/bash -n "$DISPATCH" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T0.2 lib/wf-dispatch.sh passes bash -n" 0 "$rc"

if grep -nE '<''<' "$DISPATCH" >/dev/null 2>&1; then
  wf_test_fail "T0.3 lib/wf-dispatch.sh contains no here-doc/here-string" "found here-doc"
else
  wf_test_pass "T0.3 lib/wf-dispatch.sh contains no here-doc/here-string"
fi

if grep -nE '<''<' "$SELF_TEST" >/dev/null 2>&1; then
  wf_test_fail "T0.4 tests/test-ac-dispatch.sh contains no here-doc/here-string" "found here-doc"
else
  wf_test_pass "T0.4 tests/test-ac-dispatch.sh contains no here-doc/here-string"
fi

# --- Test fixtures ---
MOCK_BIN="${WF_TEST_TMP}/mock-bin"
CLEAN_BIN="${WF_TEST_TMP}/clean-bin"
GIT_WORK="${WF_TEST_TMP}/git-work"
OUT_DIR="${WF_TEST_TMP}/out"
PROMPT_FILE="${WF_TEST_TMP}/prompt.txt"
PROMPT_MENTION_FILE="${WF_TEST_TMP}/prompt-mention.txt"
CLAUDE_LOG="${WF_TEST_TMP}/claude-mock.log"
CLAUDE_PROMPT_OUT="${WF_TEST_TMP}/claude-prompt.out"
CODEX_LOG="${WF_TEST_TMP}/codex-mock.log"

mkdir -p "$MOCK_BIN" "$CLEAN_BIN" "$GIT_WORK" "$OUT_DIR"
git -C "$GIT_WORK" init -q
printf 'Analyze the target workspace strictly read-only.\nLine two of base prompt.\n' > "$PROMPT_FILE"
printf 'Check docs mentioning rebuild, reconcile, index, and worker safely.\n' > "$PROMPT_MENTION_FILE"

for tool in bash dirname basename readlink tr grep sed cat mkdir mktemp mv rm git env printf; do
  wf_test_link_tool "$tool" "$CLEAN_BIN"
done

# Mock claude CLI (stdout mode)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'if [ -n "${MOCK_CLAUDE_LOG:-}" ]; then' \
  '  {' \
  '    printf '\''ENV_RAG_ROOT=%s\n'\'' "${WORKFLOW_RAG_HARNESS_ROOT:-__UNSET__}"' \
  '    printf '\''ENV_RAG_DB=%s\n'\'' "${WORKFLOW_RAG_DB:-__UNSET__}"' \
  '    printf '\''ENV_AC_ROOT=%s\n'\'' "${WORKFLOW_AC_ROOT:-__UNSET__}"' \
  '    printf '\''ENV_AC_PYTHON=%s\n'\'' "${WORKFLOW_AC_PYTHON:-__UNSET__}"' \
  '    printf '\''ENV_AC_CONFIG_DIR=%s\n'\'' "${WORKFLOW_AC_CONFIG_DIR:-__UNSET__}"' \
  '    printf '\''ENV_AC_LOCAL_CONFIG=%s\n'\'' "${WORKFLOW_AC_LOCAL_CONFIG:-__UNSET__}"' \
  '    stdin_body=$(cat)' \
  '    if [ -n "${MOCK_CLAUDE_PROMPT:-}" ]; then' \
  '      printf '\''%s\n'\'' "$stdin_body" > "$MOCK_CLAUDE_PROMPT"' \
  '    fi' \
  '    printf '\''%s\n'\'' "$stdin_body"' \
  '  } > "$MOCK_CLAUDE_LOG"' \
  'fi' \
  'printf '\''MOCK_CLAUDE_OK\n'\''' \
  > "${MOCK_BIN}/claude"
chmod +x "${MOCK_BIN}/claude"

# Mock codex CLI (file mode via -o <output>)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'out_file=""' \
  'if [ -n "${MOCK_CODEX_LOG:-}" ]; then' \
  '  {' \
  '    printf '\''ENV_AC_ROOT=%s\n'\'' "${WORKFLOW_AC_ROOT:-__UNSET__}"' \
  '    printf '\''ENV_AC_PYTHON=%s\n'\'' "${WORKFLOW_AC_PYTHON:-__UNSET__}"' \
  '    cat' \
  '  } > "$MOCK_CODEX_LOG"' \
  'fi' \
  'seen_dd=0' \
  'while [ "$#" -gt 0 ]; do' \
  '  if [ "$seen_dd" -eq 0 ]; then' \
  '    if [ "$1" = "--" ]; then' \
  '      seen_dd=1' \
  '      shift' \
  '      continue' \
  '    elif [ "$1" = "-o" ] && [ "$#" -ge 2 ]; then' \
  '      out_file="$2"' \
  '      shift 2' \
  '      continue' \
  '    fi' \
  '  fi' \
  '  shift' \
  'done' \
  'if [ -n "$out_file" ]; then' \
  '  mkdir -p "$(dirname "$out_file")"' \
  '  printf '\''MOCK_CODEX_OK\n'\'' > "$out_file"' \
  'fi' \
  > "${MOCK_BIN}/codex"
chmod +x "${MOCK_BIN}/codex"

MOCK_PATH="${MOCK_BIN}:${CLEAN_BIN}"

make_fake_harness() {
  local root="$1"
  mkdir -p "${root}/setup/rag-lib/teamwork"
  printf '# stub\n' > "${root}/setup/rag-lib/rag_mcp.py"
  printf '# stub\n' > "${root}/setup/rag-lib/teamwork/tw_adapter.py"
}

make_fake_ac_runtime() {
  local root="$1"
  local py="$2"
  mkdir -p "${root}/src/agent_context"
  mkdir -p "$(dirname "$py")"
  printf '# stub\n' > "${root}/src/agent_context/__init__.py"
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    'if [ -n "${AC_SENTINEL_LOG:-}" ]; then' \
    '  printf "EXECUTED %s\n" "$*" >> "$AC_SENTINEL_LOG"' \
    'fi' \
    'exit 99' \
    > "$py"
  chmod +x "$py"
}

HARNESS_CFG="${WF_TEST_TMP}/harness-cfg"
DB_CFG="${WF_TEST_TMP}/db-cfg.sqlite"
make_fake_harness "$HARNESS_CFG"

AC_ROOT_CFG="${WF_TEST_TMP}/ac-cfg-repo"
AC_PY_CFG="${WF_TEST_TMP}/ac-cfg-venv/bin/python"
AC_CFG_DIR_CFG="${WF_TEST_TMP}/ac-cfg-dir"
AC_LOC_CFG_CFG="${WF_TEST_TMP}/ac-cfg-local/config.toml"
make_fake_ac_runtime "$AC_ROOT_CFG" "$AC_PY_CFG"

AC_ROOT_ENV="${WF_TEST_TMP}/ac-env-repo"
AC_PY_ENV="${WF_TEST_TMP}/ac-env-venv/bin/python"
AC_CFG_DIR_ENV="${WF_TEST_TMP}/ac-env-dir"
AC_LOC_CFG_ENV="${WF_TEST_TMP}/ac-env-local/config.toml"
make_fake_ac_runtime "$AC_ROOT_ENV" "$AC_PY_ENV"

AC_ROOT_NO_MOD="${WF_TEST_TMP}/ac-missing-mod"
AC_PY_NO_MOD="${WF_TEST_TMP}/ac-nomod-venv/bin/python"
mkdir -p "${AC_ROOT_NO_MOD}/src"
mkdir -p "$(dirname "$AC_PY_NO_MOD")"
printf '#!/usr/bin/env bash\nexit 99\n' > "$AC_PY_NO_MOD"
chmod +x "$AC_PY_NO_MOD"

AC_PY_NONEXEC="${WF_TEST_TMP}/ac-nonexec-venv/bin/python"
mkdir -p "$(dirname "$AC_PY_NONEXEC")"
printf '#!/usr/bin/env bash\nexit 99\n' > "$AC_PY_NONEXEC"
chmod 644 "$AC_PY_NONEXEC"

CFG_BASE="${WF_TEST_TMP}/roles-base.conf"
wf_cfg_write "$CFG_BASE" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "teamwork-workflow,git-branch-workflow"

CFG_RAG_ONLY="${WF_TEST_TMP}/roles-rag-only.conf"
wf_cfg_write_rag "$CFG_RAG_ONLY" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "codex" "teamwork-workflow" "$HARNESS_CFG" "$DB_CFG"

CFG_AC_ONLY="${WF_TEST_TMP}/roles-ac-only.conf"
wf_cfg_write_rag_ac "$CFG_AC_ONLY" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "codex" "teamwork-workflow" "" "" "$AC_ROOT_CFG" "$AC_PY_CFG" "$AC_CFG_DIR_CFG" "$AC_LOC_CFG_CFG"

CFG_BOTH="${WF_TEST_TMP}/roles-both.conf"
wf_cfg_write_rag_ac "$CFG_BOTH" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "codex" "teamwork-workflow" "$HARNESS_CFG" "$DB_CFG" "$AC_ROOT_CFG" "$AC_PY_CFG" "$AC_CFG_DIR_CFG" "$AC_LOC_CFG_CFG"

# Baseline prompt for byte-for-byte comparison
BASE_PROMPT_SNAP="${WF_TEST_TMP}/base-prompt.snap"
cp "$PROMPT_FILE" "$BASE_PROMPT_SNAP"

# ============================================================
# T1: Unset AC preserves prompt byte-for-byte, env, and dry-run/host-subtask
# ============================================================
rm -f "$CLAUDE_LOG" "$CLAUDE_PROMPT_OUT" "${OUT_DIR}/t1-noac.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" MOCK_CLAUDE_PROMPT="$CLAUDE_PROMPT_OUT" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1-noac.md" --config "$CFG_BASE" 2>&1) || rc=$?
wf_assert_rc "T1.1 unset AC without RAG exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T1.2 unset AC leaves WORKFLOW_AC_ROOT unset" "$claude_log" '^ENV_AC_ROOT=__UNSET__$'
wf_assert_contains "T1.3 unset AC leaves WORKFLOW_AC_PYTHON unset" "$claude_log" '^ENV_AC_PYTHON=__UNSET__$'
wf_assert_contains "T1.4 unset AC leaves WORKFLOW_AC_CONFIG_DIR unset" "$claude_log" '^ENV_AC_CONFIG_DIR=__UNSET__$'
wf_assert_contains "T1.5 unset AC leaves WORKFLOW_AC_LOCAL_CONFIG unset" "$claude_log" '^ENV_AC_LOCAL_CONFIG=__UNSET__$'
rc=0
cmp -s "$BASE_PROMPT_SNAP" "$CLAUDE_PROMPT_OUT" || rc=$?
wf_assert_rc "T1.6 unset AC preserves prompt byte-for-byte" 0 "$rc"
wf_assert_not_contains "T1.7 unset AC omits Read-Only Local Memory Context Guidance" "$claude_log" 'Read-Only Local Memory Context Guidance:'

rc=0
dry_noac=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1-dry.md" --config "$CFG_BASE" --dry-run 2>&1) || rc=$?
wf_assert_rc "T1.8 unset AC external-cli dry-run exits 0" 0 "$rc" "$dry_noac"
wf_assert_not_contains "T1.9 unset AC external-cli dry-run omits [DRY-RUN] ac:" "$dry_noac" '\[DRY-RUN\] ac:'
wf_assert_not_contains "T1.9b unset AC external-cli dry-run omits [DRY-RUN] ac-guidance-begin" "$dry_noac" '\[DRY-RUN\] ac-guidance-begin'

rc=0
dry_host_noac=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1-host-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T1.10 unset AC host-subtask dry-run exits 0" 0 "$rc" "$dry_host_noac"
wf_assert_not_contains "T1.11 unset AC host-subtask dry-run omits [DRY-RUN] ac:" "$dry_host_noac" '\[DRY-RUN\] ac:'
wf_assert_not_contains "T1.11b unset AC host-subtask dry-run omits [DRY-RUN] ac-guidance-begin" "$dry_host_noac" '\[DRY-RUN\] ac-guidance-begin'

rc=0
host_noac=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1-host.md" 2>&1) || rc=$?
wf_assert_rc "T1.12 unset AC host-subtask exits 5" 5 "$rc" "$host_noac"
wf_assert_not_contains "T1.13 unset AC host-subtask omits [HOST-SUBTASK] ac:" "$host_noac" '\[HOST-SUBTASK\] ac:'

# ============================================================
# T2: RAG-only mode unaffected
# ============================================================
rm -f "$CLAUDE_LOG" "$CLAUDE_PROMPT_OUT" "${OUT_DIR}/t2-rag.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" MOCK_CLAUDE_PROMPT="$CLAUDE_PROMPT_OUT" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t2-rag.md" --config "$CFG_RAG_ONLY" 2>&1) || rc=$?
wf_assert_rc "T2.1 RAG-only exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T2.2 RAG-only exports WORKFLOW_RAG_HARNESS_ROOT" "$claude_log" "^ENV_RAG_ROOT=${HARNESS_CFG}$"
wf_assert_contains "T2.3 RAG-only leaves WORKFLOW_AC_ROOT unset" "$claude_log" '^ENV_AC_ROOT=__UNSET__$'
wf_assert_contains "T2.4 RAG-only leaves WORKFLOW_AC_PYTHON unset" "$claude_log" '^ENV_AC_PYTHON=__UNSET__$'
wf_assert_contains "T2.5 RAG-only includes RAG guidance" "$claude_log" 'Read-Only RAG Context Guidance:'
wf_assert_not_contains "T2.6 RAG-only omits AC guidance" "$claude_log" 'Read-Only Local Memory Context Guidance:'

# ============================================================
# T3: AC-only mode (with and without optional config fields) & neutrality
# ============================================================
rm -f "$CLAUDE_LOG" "$CLAUDE_PROMPT_OUT" "${OUT_DIR}/t3-ac-full.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" MOCK_CLAUDE_PROMPT="$CLAUDE_PROMPT_OUT" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t3-ac-full.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T3.1 AC-only (all 4 fields) exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T3.2 AC-only exports WORKFLOW_AC_ROOT" "$claude_log" "^ENV_AC_ROOT=${AC_ROOT_CFG}$"
wf_assert_contains "T3.3 AC-only exports WORKFLOW_AC_PYTHON" "$claude_log" "^ENV_AC_PYTHON=${AC_PY_CFG}$"
wf_assert_contains "T3.4 AC-only exports WORKFLOW_AC_CONFIG_DIR" "$claude_log" "^ENV_AC_CONFIG_DIR=${AC_CFG_DIR_CFG}$"
wf_assert_contains "T3.5 AC-only exports WORKFLOW_AC_LOCAL_CONFIG" "$claude_log" "^ENV_AC_LOCAL_CONFIG=${AC_LOC_CFG_CFG}$"
wf_assert_contains "T3.6 AC-only leaves WORKFLOW_RAG_HARNESS_ROOT unset" "$claude_log" '^ENV_RAG_ROOT=__UNSET__$'
wf_assert_contains "T3.7 AC-only leaves WORKFLOW_RAG_DB unset" "$claude_log" '^ENV_RAG_DB=__UNSET__$'
wf_assert_not_contains "T3.8 AC-only omits RAG guidance" "$claude_log" 'Read-Only RAG Context Guidance:'
wf_assert_contains "T3.9 AC-only includes AC guidance header" "$claude_log" '^Read-Only Local Memory Context Guidance:$'
wf_assert_contains "T3.10 AC-only includes WORKFLOW_AC_ROOT line" "$claude_log" "^- WORKFLOW_AC_ROOT: ${AC_ROOT_CFG}$"
wf_assert_contains "T3.11 AC-only includes WORKFLOW_AC_PYTHON line" "$claude_log" "^- WORKFLOW_AC_PYTHON: ${AC_PY_CFG}$"
wf_assert_contains "T3.12 AC-only includes WORKFLOW_AC_CONFIG_DIR line" "$claude_log" "^- WORKFLOW_AC_CONFIG_DIR: ${AC_CFG_DIR_CFG}$"
wf_assert_contains "T3.13 AC-only includes WORKFLOW_AC_LOCAL_CONFIG line" "$claude_log" "^- WORKFLOW_AC_LOCAL_CONFIG: ${AC_LOC_CFG_CFG}$"
wf_assert_contains "T3.14 AC-only includes MCP tools line" "$claude_log" '^- Allowed read-only MCP tools: search_context, get_context$'
wf_assert_contains "T3.15 AC-only includes CLI line with --config-dir and --local-config" "$claude_log" "^- Allowed read-only CLI: PYTHONPATH=${AC_ROOT_CFG}/src ${AC_PY_CFG} -B -m agent_context\\.cli workflow planner --text TEXT --config-dir ${AC_CFG_DIR_CFG} --local-config ${AC_LOC_CFG_CFG}$"
wf_assert_contains "T3.16 AC-only includes strictly read-only line" "$claude_log" '^- Strictly read-only: any write-back or state-modifying operation is forbidden\.$'

ac_block_lower=$(sed -n '/^Read-Only Local Memory Context Guidance:/,$p' "$CLAUDE_PROMPT_OUT" | tr '[:upper:]' '[:lower:]')
wf_assert_not_contains "T3.17 AC guidance block contains none of the 11 forbidden neutrality words" "$ac_block_lower" '(^|[^a-z0-9_])(claude|codex|antigravity|agy|opus|sonnet|haiku|flash_lite|flash|gemini|pro)([^a-z0-9_]|$)'

# AC-only without optional config_dir / local_config
rm -f "$CLAUDE_LOG" "$CLAUDE_PROMPT_OUT" "${OUT_DIR}/t3-ac-min.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" MOCK_CLAUDE_PROMPT="$CLAUDE_PROMPT_OUT" \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t3-ac-min.md" 2>&1) || rc=$?
wf_assert_rc "T3.18 AC-only (no optional fields) exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T3.19 AC-only (no optional fields) leaves WORKFLOW_AC_CONFIG_DIR unset" "$claude_log" '^ENV_AC_CONFIG_DIR=__UNSET__$'
wf_assert_contains "T3.20 AC-only (no optional fields) leaves WORKFLOW_AC_LOCAL_CONFIG unset" "$claude_log" '^ENV_AC_LOCAL_CONFIG=__UNSET__$'
wf_assert_not_contains "T3.21 AC-only (no optional fields) omits WORKFLOW_AC_CONFIG_DIR line" "$claude_log" 'WORKFLOW_AC_CONFIG_DIR:'
wf_assert_not_contains "T3.22 AC-only (no optional fields) omits WORKFLOW_AC_LOCAL_CONFIG line" "$claude_log" 'WORKFLOW_AC_LOCAL_CONFIG:'
wf_assert_contains "T3.23 AC-only (no optional fields) omits --config-dir and --local-config from CLI" "$claude_log" "^- Allowed read-only CLI: PYTHONPATH=${AC_ROOT_ENV}/src ${AC_PY_ENV} -B -m agent_context\\.cli workflow planner --text TEXT$"

# ============================================================
# T4: Dual-layer RAG + AC coexistence & order (RAG first, AC second)
# ============================================================
rm -f "$CLAUDE_LOG" "$CLAUDE_PROMPT_OUT" "${OUT_DIR}/t4-both.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" MOCK_CLAUDE_PROMPT="$CLAUDE_PROMPT_OUT" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t4-both.md" --config "$CFG_BOTH" 2>&1) || rc=$?
wf_assert_rc "T4.1 dual-layer RAG+AC exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T4.2 dual-layer exports WORKFLOW_RAG_HARNESS_ROOT" "$claude_log" "^ENV_RAG_ROOT=${HARNESS_CFG}$"
wf_assert_contains "T4.3 dual-layer exports WORKFLOW_AC_ROOT" "$claude_log" "^ENV_AC_ROOT=${AC_ROOT_CFG}$"
wf_assert_contains "T4.4 dual-layer exports WORKFLOW_AC_PYTHON" "$claude_log" "^ENV_AC_PYTHON=${AC_PY_CFG}$"
wf_assert_contains "T4.5 dual-layer prompt includes RAG guidance" "$claude_log" '^Read-Only RAG Context Guidance:$'
wf_assert_contains "T4.6 dual-layer prompt includes AC guidance" "$claude_log" '^Read-Only Local Memory Context Guidance:$'
rag_line=$(grep -nF 'Read-Only RAG Context Guidance:' "$CLAUDE_PROMPT_OUT" | head -n 1 | cut -d: -f1 || true)
ac_line=$(grep -nF 'Read-Only Local Memory Context Guidance:' "$CLAUDE_PROMPT_OUT" | head -n 1 | cut -d: -f1 || true)
order_ok=0
if [ -n "$rag_line" ] && [ -n "$ac_line" ] && [ "$rag_line" -lt "$ac_line" ]; then
  order_ok=1
fi
wf_assert_eq "T4.7 dual-layer places RAG guidance strictly before AC guidance" "1" "$order_ok"

# ============================================================
# T5: Role mapping (auditor -> auditor, reviewer -> auditor)
# ============================================================
rm -f "$CODEX_LOG" "${OUT_DIR}/t5-auditor.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t5-auditor.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T5.1 auditor role exits 0" 0 "$rc" "$out"
codex_log=$(cat "$CODEX_LOG")
wf_assert_contains "T5.2 auditor CLI role is auditor" "$codex_log" " -m agent_context\\.cli workflow auditor --report FILE --config-dir"

rm -f "$CODEX_LOG" "${OUT_DIR}/t5-reviewer.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role reviewer --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t5-reviewer.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T5.3 reviewer role exits 0" 0 "$rc" "$out"
codex_log=$(cat "$CODEX_LOG")
wf_assert_contains "T5.4 reviewer CLI role maps to auditor" "$codex_log" " -m agent_context\\.cli workflow auditor --report FILE --config-dir"

# ============================================================
# T6: Guardrail matrix (exit 4)
# ============================================================
bad_ac_vals=(
  "relative/ac"
  "-bad/ac"
  '/tmp/bad$var/ac'
  '/tmp/bad`id`/ac'
  '/tmp/bad"quote/ac'
  "/tmp/bad'sq/ac"
  '/tmp/bad\slash/ac'
  "/tmp/bad"$'\t'"tab/ac"
  "/tmp/bad"$'\n'"nl/ac"
  "/tmp/bad"$'\r'"cr/ac"
  "/tmp/rebuild/ac"
  "/tmp/reconcile/ac"
  "/tmp/my-index/ac"
  "/tmp/worker-dir/ac"
)

for bad_val in "${bad_ac_vals[@]}"; do
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$bad_val" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-root.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T6.1 rejects invalid WORKFLOW_AC_ROOT with exit 4" 4 "$rc" "$out"
done

for bad_py in "relative/py" "/tmp/reconcile/py" "/tmp/bad"$'\t'"py"; do
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$bad_py" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-py.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T6.2 rejects invalid WORKFLOW_AC_PYTHON with exit 4" 4 "$rc" "$out"
done

for bad_cfg in "-bad/cfg" "/tmp/my-index/cfg" '/tmp/bad"cfg'; do
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" WORKFLOW_AC_CONFIG_DIR="$bad_cfg" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-cfg.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T6.3 rejects invalid WORKFLOW_AC_CONFIG_DIR with exit 4" 4 "$rc" "$out"
done

for bad_loc in "/tmp/bad'sq/loc" "/tmp/worker/loc" '/tmp/bad\loc'; do
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" WORKFLOW_AC_LOCAL_CONFIG="$bad_loc" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-loc.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T6.4 rejects invalid WORKFLOW_AC_LOCAL_CONFIG with exit 4" 4 "$rc" "$out"
done

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-nopy.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.5 rejects WORKFLOW_AC_PYTHON without WORKFLOW_AC_ROOT (exit 4)" 4 "$rc" "$out"

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_CONFIG_DIR="$AC_CFG_DIR_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-nocfg.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.6 rejects WORKFLOW_AC_CONFIG_DIR without WORKFLOW_AC_ROOT (exit 4)" 4 "$rc" "$out"

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_LOCAL_CONFIG="$AC_LOC_CFG_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-noloc.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.7 rejects WORKFLOW_AC_LOCAL_CONFIG without WORKFLOW_AC_ROOT (exit 4)" 4 "$rc" "$out"

for bad_cfg_root in "/tmp/rebuild/ac" "/tmp/my-index/ac" "relative/ac"; do
  CFG_BAD_AC="${WF_TEST_TMP}/roles-bad-ac.conf"
  printf '%s\n' \
    "version=1" \
    "repo_root=${REPO_ROOT}" \
    "agents=agy,claude,codex" \
    "role.host=agy" \
    "role.planner=claude" \
    "role.auditor=codex" \
    "ac_root=${bad_cfg_root}" \
    "ac_python=${AC_PY_CFG}" \
    > "$CFG_BAD_AC"
  rc=0
  out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-cfg-root.md" --config "$CFG_BAD_AC" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T6.8 rejects invalid ac_root in roles.conf (${bad_cfg_root}) with exit 4" 4 "$rc" "$out"
done

CFG_BAD_AC_PY="${WF_TEST_TMP}/roles-bad-ac-py.conf"
printf '%s\n' \
  "version=1" \
  "repo_root=${REPO_ROOT}" \
  "agents=agy,claude,codex" \
  "role.host=agy" \
  "role.planner=claude" \
  "role.auditor=codex" \
  "ac_python=${AC_PY_CFG}" \
  > "$CFG_BAD_AC_PY"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-cfg-nopy.md" --config "$CFG_BAD_AC_PY" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.9 rejects ac_python without ac_root in roles.conf with exit 4" 4 "$rc" "$out"

CFG_BAD_VER="${WF_TEST_TMP}/roles-bad-ver.conf"
printf '%s\n' \
  "repo_root=${REPO_ROOT}" \
  "agents=agy,claude,codex" \
  "role.host=agy" \
  "role.planner=claude" \
  "role.auditor=codex" \
  > "$CFG_BAD_VER"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-cfg-ver.md" --config "$CFG_BAD_VER" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.10 preserves exit 2 for non-AC config error (missing version)" 2 "$rc" "$out"

CFG_BAD_AC_CR="${WF_TEST_TMP}/roles-bad-ac-cr.conf"
printf 'version=1\nrepo_root=%s\nagents=agy,claude,codex\nrole.host=agy\nrole.planner=claude\nrole.auditor=codex\nac_root=%s\r/sub\n' \
  "$REPO_ROOT" "$AC_ROOT_CFG" > "$CFG_BAD_AC_CR"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-cfg-cr.md" --config "$CFG_BAD_AC_CR" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.11 rejects embedded CR in roles.conf ac_root with exit 4" 4 "$rc" "$out"

# ============================================================
# T7: Negative test — prompt content mentioning rebuild/reconcile/index/worker is NOT rejected
# ============================================================
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t7-mention-noac.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_MENTION_FILE" \
  --output "${OUT_DIR}/t7-mention-noac.md" --config "$CFG_BASE" 2>&1) || rc=$?
wf_assert_rc "T7.1 prompt with forbidden words passes without AC (exit 0)" 0 "$rc" "$out"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t7-mention-ac.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_MENTION_FILE" \
  --output "${OUT_DIR}/t7-mention-ac.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T7.2 prompt with forbidden words passes with AC (exit 0)" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T7.3 prompt with forbidden words + AC still injects AC guidance" "$claude_log" 'Read-Only Local Memory Context Guidance:'

# ============================================================
# T8: Graceful degradation
# ============================================================
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t8-nodir.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_AC_ROOT="${WF_TEST_TMP}/nonexistent-ac-root" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  WORKFLOW_AC_CONFIG_DIR="$AC_CFG_DIR_ENV" WORKFLOW_AC_LOCAL_CONFIG="$AC_LOC_CFG_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-nodir.md" 2>&1) || rc=$?
wf_assert_rc "T8.1 missing ac_root dir degrades (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T8.2 missing ac_root dir emits warning" "$out" 'Warning:'
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T8.3 missing ac_root dir leaves WORKFLOW_AC_ROOT unset" "$claude_log" '^ENV_AC_ROOT=__UNSET__$'
wf_assert_contains "T8.4 missing ac_root dir leaves WORKFLOW_AC_PYTHON unset" "$claude_log" '^ENV_AC_PYTHON=__UNSET__$'
wf_assert_contains "T8.5 missing ac_root dir leaves WORKFLOW_AC_CONFIG_DIR unset" "$claude_log" '^ENV_AC_CONFIG_DIR=__UNSET__$'
wf_assert_contains "T8.6 missing ac_root dir leaves WORKFLOW_AC_LOCAL_CONFIG unset" "$claude_log" '^ENV_AC_LOCAL_CONFIG=__UNSET__$'
wf_assert_not_contains "T8.7 missing ac_root dir omits AC guidance" "$claude_log" 'Read-Only Local Memory Context Guidance:'

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t8-nonexec.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_NONEXEC" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-nonexec.md" 2>&1) || rc=$?
wf_assert_rc "T8.8 non-executable ac_python degrades (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T8.9 non-executable ac_python emits warning" "$out" 'Warning:'
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T8.10 non-executable ac_python leaves WORKFLOW_AC_ROOT unset" "$claude_log" '^ENV_AC_ROOT=__UNSET__$'
wf_assert_not_contains "T8.11 non-executable ac_python omits AC guidance" "$claude_log" 'Read-Only Local Memory Context Guidance:'

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t8-nomod.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_NO_MOD" WORKFLOW_AC_PYTHON="$AC_PY_NO_MOD" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-nomod.md" 2>&1) || rc=$?
wf_assert_rc "T8.12 missing src/agent_context degrades (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T8.13 missing src/agent_context emits warning" "$out" 'Warning:'
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T8.14 missing src/agent_context leaves WORKFLOW_AC_ROOT unset" "$claude_log" '^ENV_AC_ROOT=__UNSET__$'
wf_assert_not_contains "T8.15 missing src/agent_context omits AC guidance" "$claude_log" 'Read-Only Local Memory Context Guidance:'

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t8-emptypy.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-emptypy.md" 2>&1) || rc=$?
wf_assert_rc "T8.16 empty ac_python degrades (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T8.17 empty ac_python emits warning" "$out" 'Warning:'
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T8.18 empty ac_python leaves WORKFLOW_AC_ROOT unset" "$claude_log" '^ENV_AC_ROOT=__UNSET__$'

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_NO_MOD" WORKFLOW_AC_PYTHON="$AC_PY_NO_MOD" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T8.19 degraded AC dry-run exits 0" 0 "$rc" "$out"
wf_assert_not_contains "T8.20 degraded AC dry-run omits [DRY-RUN] ac:" "$out" '\[DRY-RUN\] ac:'
wf_assert_not_contains "T8.20b degraded AC dry-run omits [DRY-RUN] ac-guidance-begin" "$out" '\[DRY-RUN\] ac-guidance-begin'

HOST_PROMPT_BAD="${WF_TEST_TMP}/host-prompt-bad.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_BAD"
rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_NO_MOD" WORKFLOW_AC_PYTHON="$AC_PY_NO_MOD" \
  "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_BAD" --output "${OUT_DIR}/t8-host-bad.md" 2>&1) || rc=$?
wf_assert_rc "T8.21 degraded AC host-subtask exits 5" 5 "$rc" "$out"
wf_assert_eq "T8.22 degraded AC host-subtask leaves prompt file unmodified" "$(cat "$PROMPT_FILE")" "$(cat "$HOST_PROMPT_BAD")"

# ============================================================
# T9: roles.conf vs WORKFLOW_AC_* env precedence & --agent mode
# ============================================================
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t9-cfg.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t9-cfg.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T9.1 roles.conf AC config works (exit 0)" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T9.2 roles.conf ac_root exported" "$claude_log" "^ENV_AC_ROOT=${AC_ROOT_CFG}$"
wf_assert_contains "T9.3 roles.conf ac_python exported" "$claude_log" "^ENV_AC_PYTHON=${AC_PY_CFG}$"
wf_assert_contains "T9.4 roles.conf ac_config_dir exported" "$claude_log" "^ENV_AC_CONFIG_DIR=${AC_CFG_DIR_CFG}$"
wf_assert_contains "T9.5 roles.conf ac_local_config exported" "$claude_log" "^ENV_AC_LOCAL_CONFIG=${AC_LOC_CFG_CFG}$"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t9-env.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  WORKFLOW_AC_CONFIG_DIR="$AC_CFG_DIR_ENV" WORKFLOW_AC_LOCAL_CONFIG="$AC_LOC_CFG_ENV" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t9-env.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T9.6 env overrides roles.conf (exit 0)" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T9.7 env WORKFLOW_AC_ROOT overrides config" "$claude_log" "^ENV_AC_ROOT=${AC_ROOT_ENV}$"
wf_assert_contains "T9.8 env WORKFLOW_AC_PYTHON overrides config" "$claude_log" "^ENV_AC_PYTHON=${AC_PY_ENV}$"
wf_assert_contains "T9.9 env WORKFLOW_AC_CONFIG_DIR overrides config" "$claude_log" "^ENV_AC_CONFIG_DIR=${AC_CFG_DIR_ENV}$"
wf_assert_contains "T9.10 env WORKFLOW_AC_LOCAL_CONFIG overrides config" "$claude_log" "^ENV_AC_LOCAL_CONFIG=${AC_LOC_CFG_ENV}$"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t9-partial.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_AC_CONFIG_DIR="$AC_CFG_DIR_ENV" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t9-partial.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T9.11 partial env override keeps config ac_root/ac_python (exit 0)" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T9.12 partial override retains config ac_root" "$claude_log" "^ENV_AC_ROOT=${AC_ROOT_CFG}$"
wf_assert_contains "T9.13 partial override applies env ac_config_dir" "$claude_log" "^ENV_AC_CONFIG_DIR=${AC_CFG_DIR_ENV}$"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t9-agent-noenv.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t9-agent-noenv.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T9.14 --agent mode ignores roles.conf ac_* (exit 0)" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T9.15 --agent mode leaves WORKFLOW_AC_ROOT unset when env unset" "$claude_log" '^ENV_AC_ROOT=__UNSET__$'

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t9-agent-env.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t9-agent-env.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T9.16 --agent mode honors WORKFLOW_AC_* env vars (exit 0)" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T9.17 --agent mode exports env WORKFLOW_AC_ROOT" "$claude_log" "^ENV_AC_ROOT=${AC_ROOT_ENV}$"

# ============================================================
# T10: dry-run, host-subtask (writable, rerun, read-only), and space-path quoting
# ============================================================
EXT_PROMPT_DRY="${WF_TEST_TMP}/ext-prompt-dry.txt"
cp "$PROMPT_FILE" "$EXT_PROMPT_DRY"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$EXT_PROMPT_DRY" --output "${OUT_DIR}/t10-ext-dry.md" \
  --config "$CFG_BOTH" --dry-run 2>&1) || rc=$?
wf_assert_rc "T10.1 external-cli dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T10.2 external-cli dry-run displays [DRY-RUN] ac:" "$out" "\\[DRY-RUN\\] ac: root=${AC_ROOT_CFG}"
wf_assert_contains "T10.2a external-cli dry-run displays [DRY-RUN] ac-guidance-begin" "$out" '^\[DRY-RUN\] ac-guidance-begin$'
wf_assert_contains "T10.2b external-cli dry-run displays [DRY-RUN] ac-guidance-end" "$out" '^\[DRY-RUN\] ac-guidance-end$'
wf_assert_contains "T10.2c external-cli dry-run includes Read-Only Local Memory Context Guidance" "$out" 'Read-Only Local Memory Context Guidance:'
wf_assert_contains "T10.2d external-cli dry-run includes search_context, get_context" "$out" 'search_context, get_context'
wf_assert_eq "T10.2e external-cli dry-run does not modify prompt file" "$(cat "$PROMPT_FILE")" "$(cat "$EXT_PROMPT_DRY")"

HOST_PROMPT_DRY="${WF_TEST_TMP}/host-prompt-dry.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_DRY"
rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_DRY" --output "${OUT_DIR}/t10-host-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T10.3 host-subtask dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T10.4 host-subtask dry-run displays [DRY-RUN] ac:" "$out" "\\[DRY-RUN\\] ac: root=${AC_ROOT_ENV}"
wf_assert_contains "T10.4a host-subtask dry-run displays [DRY-RUN] ac-guidance-begin" "$out" '^\[DRY-RUN\] ac-guidance-begin$'
wf_assert_contains "T10.4b host-subtask dry-run displays [DRY-RUN] ac-guidance-end" "$out" '^\[DRY-RUN\] ac-guidance-end$'
wf_assert_contains "T10.4c host-subtask dry-run includes Read-Only Local Memory Context Guidance" "$out" 'Read-Only Local Memory Context Guidance:'
wf_assert_contains "T10.4d host-subtask dry-run includes search_context, get_context" "$out" 'search_context, get_context'
wf_assert_eq "T10.5 host-subtask dry-run does not modify prompt file" "$(cat "$PROMPT_FILE")" "$(cat "$HOST_PROMPT_DRY")"

HOST_PROMPT_EXEC="${WF_TEST_TMP}/host-prompt-exec.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_EXEC"
rc=0
out=$(PATH="$CLEAN_BIN" \
  WORKFLOW_RAG_HARNESS_ROOT="$HARNESS_CFG" WORKFLOW_RAG_DB="$DB_CFG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  WORKFLOW_AC_CONFIG_DIR="$AC_CFG_DIR_ENV" WORKFLOW_AC_LOCAL_CONFIG="$AC_LOC_CFG_ENV" \
  "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_EXEC" --output "${OUT_DIR}/t10-host-exec.md" 2>&1) || rc=$?
wf_assert_rc "T10.6 host-subtask (RAG+AC) writable prompt exits 5" 5 "$rc" "$out"
wf_assert_contains "T10.7 host-subtask stderr displays [HOST-SUBTASK] rag:" "$out" "\\[HOST-SUBTASK\\] rag: root=${HARNESS_CFG} db=${DB_CFG}"
wf_assert_contains "T10.8 host-subtask stderr displays [HOST-SUBTASK] ac:" "$out" "\\[HOST-SUBTASK\\] ac: root=${AC_ROOT_ENV}"
host_exec_prompt=$(cat "$HOST_PROMPT_EXEC")
wf_assert_contains "T10.9 host-subtask writable prompt includes AC guidance" "$host_exec_prompt" 'Read-Only Local Memory Context Guidance:'
rag_line=$(grep -nF 'Read-Only RAG Context Guidance:' "$HOST_PROMPT_EXEC" | head -n 1 | cut -d: -f1 || true)
ac_line=$(grep -nF 'Read-Only Local Memory Context Guidance:' "$HOST_PROMPT_EXEC" | head -n 1 | cut -d: -f1 || true)
host_order_ok=0
if [ -n "$rag_line" ] && [ -n "$ac_line" ] && [ "$rag_line" -lt "$ac_line" ]; then
  host_order_ok=1
fi
wf_assert_eq "T10.10 host-subtask places RAG guidance before AC guidance" "1" "$host_order_ok"
wf_assert_not_contains "T10.11 host-subtask writable omits ac-guidance-begin on stderr" "$out" '^\[HOST-SUBTASK\] ac-guidance-begin$'

rc=0
out=$(PATH="$CLEAN_BIN" \
  WORKFLOW_RAG_HARNESS_ROOT="$HARNESS_CFG" WORKFLOW_RAG_DB="$DB_CFG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_EXEC" --output "${OUT_DIR}/t10-host-rerun.md" 2>&1) || rc=$?
wf_assert_rc "T10.12 host-subtask rerun exits 5" 5 "$rc" "$out"
wf_assert_eq "T10.13 host-subtask rerun does not duplicate AC guidance" "1" "$(grep -cF 'Read-Only Local Memory Context Guidance:' "$HOST_PROMPT_EXEC")"

HOST_PROMPT_RO="${WF_TEST_TMP}/host-prompt-ro.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_RO"
chmod 444 "$HOST_PROMPT_RO"
rc=0
out=$(PATH="$CLEAN_BIN" \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  WORKFLOW_AC_CONFIG_DIR="$AC_CFG_DIR_ENV" WORKFLOW_AC_LOCAL_CONFIG="$AC_LOC_CFG_ENV" \
  "$DISPATCH" --role reviewer --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_RO" --output "${OUT_DIR}/t10-host-ro.md" 2>&1) || rc=$?
wf_assert_rc "T10.14 host-subtask read-only prompt exits 5" 5 "$rc" "$out"
wf_assert_eq "T10.15 host-subtask read-only prompt remains unmodified" "$(cat "$PROMPT_FILE")" "$(cat "$HOST_PROMPT_RO")"
wf_assert_contains "T10.16 host-subtask read-only emits ac-guidance-begin" "$out" '^\[HOST-SUBTASK\] ac-guidance-begin$'
wf_assert_contains "T10.17 host-subtask read-only emits ac-guidance-end" "$out" '^\[HOST-SUBTASK\] ac-guidance-end$'
wf_assert_contains "T10.18 host-subtask read-only stderr includes AC guidance" "$out" 'Read-Only Local Memory Context Guidance:'
chmod 644 "$HOST_PROMPT_RO"

# Space-containing AC paths safely shell-quoted
AC_ROOT_SPACE="${WF_TEST_TMP}/ac with spaces"
AC_PY_SPACE="${WF_TEST_TMP}/py with spaces/bin/python"
AC_CFG_SPACE="${WF_TEST_TMP}/cfg with spaces"
AC_LOC_SPACE="${WF_TEST_TMP}/loc with spaces/config.toml"
make_fake_ac_runtime "$AC_ROOT_SPACE" "$AC_PY_SPACE"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t10-space.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_SPACE" WORKFLOW_AC_PYTHON="$AC_PY_SPACE" \
  WORKFLOW_AC_CONFIG_DIR="$AC_CFG_SPACE" WORKFLOW_AC_LOCAL_CONFIG="$AC_LOC_SPACE" \
  "$DISPATCH" --role reviewer --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t10-space.md" 2>&1) || rc=$?
wf_assert_rc "T10.19 spaces in AC paths quoted properly (exit 0)" 0 "$rc" "$out"
claude_space_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T10.20 spaces in AC paths shell-quoted in CLI guidance" "$claude_space_log" "PYTHONPATH='${AC_ROOT_SPACE}/src' '${AC_PY_SPACE}' -B -m agent_context\\.cli workflow auditor --report FILE --config-dir '${AC_CFG_SPACE}' --local-config '${AC_LOC_SPACE}'"

# ============================================================
# T11: Dispatcher never executes ac_python (verified via sentinel script)
# ============================================================
SENTINEL_LOG="${WF_TEST_TMP}/ac-python-sentinel.log"
rm -f "$SENTINEL_LOG" "$CLAUDE_LOG" "${OUT_DIR}/t11-ext.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" AC_SENTINEL_LOG="$SENTINEL_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t11-ext.md" --config "$CFG_AC_ONLY" 2>&1) || rc=$?
wf_assert_rc "T11.1 external-cli with sentinel ac_python exits 0" 0 "$rc" "$out"
wf_assert_eq "T11.2 external-cli never executed ac_python" "0" "$([ -e "$SENTINEL_LOG" ] && echo 1 || echo 0)"

rm -f "$SENTINEL_LOG"
rc=0
out=$(PATH="$CLEAN_BIN" AC_SENTINEL_LOG="$SENTINEL_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t11-ext-dry.md" --config "$CFG_AC_ONLY" --dry-run 2>&1) || rc=$?
wf_assert_rc "T11.3 external-cli dry-run with sentinel ac_python exits 0" 0 "$rc" "$out"
wf_assert_eq "T11.4 external-cli dry-run never executed ac_python" "0" "$([ -e "$SENTINEL_LOG" ] && echo 1 || echo 0)"

HOST_PROMPT_T11="${WF_TEST_TMP}/host-prompt-t11.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_T11"
rm -f "$SENTINEL_LOG"
rc=0
out=$(PATH="$CLEAN_BIN" AC_SENTINEL_LOG="$SENTINEL_LOG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_CFG" WORKFLOW_AC_PYTHON="$AC_PY_CFG" \
  "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_T11" --output "${OUT_DIR}/t11-host.md" 2>&1) || rc=$?
wf_assert_rc "T11.5 host-subtask with sentinel ac_python exits 5" 5 "$rc" "$out"
wf_assert_eq "T11.6 host-subtask never executed ac_python" "0" "$([ -e "$SENTINEL_LOG" ] && echo 1 || echo 0)"

rm -f "$SENTINEL_LOG"
rc=0
out=$(PATH="$CLEAN_BIN" AC_SENTINEL_LOG="$SENTINEL_LOG" \
  WORKFLOW_AC_ROOT="$AC_ROOT_CFG" WORKFLOW_AC_PYTHON="$AC_PY_CFG" \
  "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_T11" --output "${OUT_DIR}/t11-host-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T11.7 host-subtask dry-run with sentinel ac_python exits 0" 0 "$rc" "$out"
wf_assert_eq "T11.8 host-subtask dry-run never executed ac_python" "0" "$([ -e "$SENTINEL_LOG" ] && echo 1 || echo 0)"

# ============================================================
# T12: D3 read-only regression (wf_validate_readonly_cmd & _wf_validate_ac_value reject write subcommands)
# ============================================================
TAMPER_AGENTS_D3="${WF_TEST_TMP}/tamper-agents-d3"
mkdir -p "$TAMPER_AGENTS_D3"
for subcmd in rebuild --write --write=1; do
  safe_tag=$(printf '%s' "$subcmd" | tr -c 'a-z0-9' '_')
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    "agent_tamper_${safe_tag}_label() { printf '%s\n' 'Tamper'; }" \
    "agent_tamper_${safe_tag}_skills_subdir() { printf '%s\n' '.tamper/skills'; }" \
    "agent_tamper_${safe_tag}_cli_bin() { printf '%s\n' 'tamper'; }" \
    "agent_tamper_${safe_tag}_readonly_cli() { printf '%s\n' 'yes'; }" \
    "agent_tamper_${safe_tag}_readonly_argv() { printf '%s\n' 'tamper' '--read-only' '${subcmd}'; }" \
    "agent_tamper_${safe_tag}_tier_model() { return 0; }" \
    > "${TAMPER_AGENTS_D3}/tamper_${safe_tag}.sh"
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AGENTS_DIR="$TAMPER_AGENTS_D3" \
    "$DISPATCH" --role planner --agent "tamper_${safe_tag}" --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-${safe_tag}.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T12.1 wf_validate_readonly_cmd rejects ${subcmd} (exit 4)" 4 "$rc" "$out"
done

for ac_kw in rebuild reconcile index worker; do
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="/tmp/${ac_kw}/ac" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-env-root-${ac_kw}.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T12.2 _wf_validate_ac_value rejects WORKFLOW_AC_ROOT with ${ac_kw} (exit 4)" 4 "$rc" "$out"

  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="/tmp/${ac_kw}/py" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-env-py-${ac_kw}.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T12.3 _wf_validate_ac_value rejects WORKFLOW_AC_PYTHON with ${ac_kw} (exit 4)" 4 "$rc" "$out"

  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" WORKFLOW_AC_CONFIG_DIR="/tmp/${ac_kw}/cfg" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-env-cfg-${ac_kw}.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T12.4 _wf_validate_ac_value rejects WORKFLOW_AC_CONFIG_DIR with ${ac_kw} (exit 4)" 4 "$rc" "$out"

  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" WORKFLOW_AC_LOCAL_CONFIG="/tmp/${ac_kw}/loc.toml" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-env-loc-${ac_kw}.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T12.5 _wf_validate_ac_value rejects WORKFLOW_AC_LOCAL_CONFIG with ${ac_kw} (exit 4)" 4 "$rc" "$out"
done

rc=0
d3_dry_plan=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t12-plan.md" --config "$CFG_AC_ONLY" --dry-run 2>&1) || rc=$?
wf_assert_rc "T12.6 D3 planner dry-run exits 0" 0 "$rc" "$d3_dry_plan"
d3_ac_block=$(printf '%s\n' "$d3_dry_plan" | sed -n '/^\[DRY-RUN\] ac-guidance-begin$/,/^\[DRY-RUN\] ac-guidance-end$/p')
wf_assert_not_contains "T12.7 D3 AC guidance forbids write subcommands" "$d3_ac_block" 'agent_context\.cli[[:space:]]+(rebuild|reconcile|index|worker)'

# ============================================================
# T13: Windows CRLF roles.conf, C:/ drive path normalization, and .. traversal guardrails
# ============================================================
CFG_CRLF_OK="${WF_TEST_TMP}/roles-crlf-ok.conf"
printf 'version=1\r\nrepo_root=%s\r\nagents=agy,claude,codex\r\nrole.host=agy\r\nrole.planner=claude\r\nrole.auditor=codex\r\nrole.reviewer=codex\r\nskills=teamwork-workflow\r\nac_root=%s\r\nac_python=%s\r\nac_config_dir=%s\r\nac_local_config=%s\r\n' \
  "$REPO_ROOT" "$AC_ROOT_CFG" "$AC_PY_CFG" "$AC_CFG_DIR_CFG" "$AC_LOC_CFG_CFG" > "$CFG_CRLF_OK"
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t13-crlf-ok.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t13-crlf-ok.md" --config "$CFG_CRLF_OK" 2>&1) || rc=$?
wf_assert_rc "T13.1 valid CRLF roles.conf with ac_* exits 0" 0 "$rc" "$out"
claude_crlf_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T13.2 CRLF roles.conf exports WORKFLOW_AC_ROOT" "$claude_crlf_log" "^ENV_AC_ROOT=${AC_ROOT_CFG}$"
wf_assert_contains "T13.3 CRLF roles.conf exports WORKFLOW_AC_PYTHON" "$claude_crlf_log" "^ENV_AC_PYTHON=${AC_PY_CFG}$"
wf_assert_contains "T13.4 CRLF roles.conf exports WORKFLOW_AC_LOCAL_CONFIG" "$claude_crlf_log" "^ENV_AC_LOCAL_CONFIG=${AC_LOC_CFG_CFG}$"
wf_assert_contains "T13.5 CRLF roles.conf injects AC guidance" "$claude_crlf_log" 'Read-Only Local Memory Context Guidance:'

CFG_CRLF_DOLLAR="${WF_TEST_TMP}/roles-crlf-dollar.conf"
printf 'version=1\r\nrepo_root=%s\r\nagents=agy,claude,codex\r\nrole.host=agy\r\nrole.planner=claude\r\nrole.auditor=codex\r\nac_root=/tmp/bad$(id)\r\nac_python=%s\r\n' \
  "$REPO_ROOT" "$AC_PY_CFG" > "$CFG_CRLF_DOLLAR"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-crlf-dollar.md" --config "$CFG_CRLF_DOLLAR" --dry-run 2>&1) || rc=$?
wf_assert_rc "T13.6 CRLF roles.conf with dollar injection in ac_root exits 4" 4 "$rc" "$out"

CFG_CRLF_BT="${WF_TEST_TMP}/roles-crlf-bt.conf"
printf 'version=1\r\nrepo_root=%s\r\nagents=agy,claude,codex\r\nrole.host=agy\r\nrole.planner=claude\r\nrole.auditor=codex\r\nac_root=/tmp/bad`id`\r\nac_python=%s\r\n' \
  "$REPO_ROOT" "$AC_PY_CFG" > "$CFG_CRLF_BT"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-crlf-bt.md" --config "$CFG_CRLF_BT" --dry-run 2>&1) || rc=$?
wf_assert_rc "T13.7 CRLF roles.conf with backtick injection in ac_root exits 4" 4 "$rc" "$out"

CFG_CRLF_DOUBLE_CR="${WF_TEST_TMP}/roles-crlf-double-cr.conf"
printf 'version=1\r\nrepo_root=%s\r\nagents=agy,claude,codex\r\nrole.host=agy\r\nrole.planner=claude\r\nrole.auditor=codex\r\nac_root=%s\r\r\nac_python=%s\r\n' \
  "$REPO_ROOT" "$AC_ROOT_CFG" "$AC_PY_CFG" > "$CFG_CRLF_DOUBLE_CR"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-crlf-dcr.md" --config "$CFG_CRLF_DOUBLE_CR" --dry-run 2>&1) || rc=$?
wf_assert_rc "T13.8 CRLF roles.conf with double CR in ac_root exits 4" 4 "$rc" "$out"

CFG_WIN_DRIVE="${WF_TEST_TMP}/roles-win-drive.conf"
printf 'version=1\r\nrepo_root=C:/Gas/win-repo\r\nagents=agy,claude,codex\r\nrole.host=agy\r\nrole.planner=claude\r\nrole.auditor=codex\r\nskills=teamwork-workflow\r\nac_root=C:/Gas/ac-repo\r\nac_python=C:/Gas/venv/python.exe\r\nac_config_dir=C:/Gas/ac-cfg\r\nac_local_config=C:/Gas/ac-local/config.toml\r\n' \
  > "$CFG_WIN_DRIVE"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-win-drive.md" --config "$CFG_WIN_DRIVE" --dry-run 2>&1) || rc=$?
wf_assert_rc "T13.9 roles.conf with C:/ ac_root passes guardrail validation (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T13.10 roles.conf C:/ ac_root normalized via wf_norm_path" "$out" 'root=/c/Gas/ac-repo'

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="D:/Gas/ac-env" WORKFLOW_AC_PYTHON="D:/Gas/venv/python.exe" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-env-drive.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T13.11 env WORKFLOW_AC_ROOT with D:/ passes guardrail validation (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T13.12 env WORKFLOW_AC_ROOT D:/ normalized via wf_norm_path" "$out" 'root=/d/Gas/ac-env'

for bad_trav in "C:/Gas/../escape" 'C:\Gas\..\escape' 'C:\Gas\..' "C:/Gas/.." "/tmp/../etc"; do
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$bad_trav" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-trav.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T13.13 rejects .. traversal (${bad_trav}) with exit 4" 4 "$rc" "$out"
done

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT='C:\Gas\ac' WORKFLOW_AC_PYTHON='C:\Gas\venv\Scripts\python.exe' \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-env-win-bs.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T13.14 env WORKFLOW_AC_ROOT with C:\\ passes guardrail validation (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T13.15 env WORKFLOW_AC_ROOT C:\\ normalized via wf_norm_path" "$out" 'root=/c/Gas/ac'

CFG_WIN_DRIVE_BS="${WF_TEST_TMP}/roles-win-drive-bs.conf"
printf 'version=1\r\nrepo_root=C:\\Gas\\workflow\r\nagents=agy,claude,codex\r\nrole.host=agy\r\nrole.planner=claude\r\nrole.auditor=codex\r\nskills=teamwork-workflow\r\nac_root=C:\\Gas\\ac\r\nac_python=C:\\Gas\\venv\\Scripts\\python.exe\r\nac_config_dir=C:\\Gas\\cfg\r\nac_local_config=C:\\Gas\\local\\config.toml\r\n' \
  > "$CFG_WIN_DRIVE_BS"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-cfg-win-bs.md" --config "$CFG_WIN_DRIVE_BS" --dry-run 2>&1) || rc=$?
wf_assert_rc "T13.16 roles.conf with C:\\ ac_root passes guardrail validation (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T13.17 roles.conf C:\\ ac_root normalized via wf_norm_path" "$out" 'root=/c/Gas/ac'

for bad_bs in '/tmp/bad\ac' 'foo\bar'; do
  rc=0
  out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="$bad_bs" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
    "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-bad-bs.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T13.18 rejects non-drive backslash (${bad_bs}) in WORKFLOW_AC_ROOT with exit 4" 4 "$rc" "$out"
done

for bad_cfg_win in '/tmp/bad\ac' 'foo\bar' 'C:\Gas\..\escape'; do
  CFG_BAD_WIN="${WF_TEST_TMP}/roles-bad-win.conf"
  printf 'version=1\r\nrepo_root=C:\\Gas\\workflow\r\nagents=agy,claude,codex\r\nrole.host=agy\r\nrole.planner=claude\r\nrole.auditor=codex\r\nac_root=%s\r\nac_python=%s\r\n' \
    "$bad_cfg_win" "$AC_PY_CFG" > "$CFG_BAD_WIN"
  rc=0
  out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-cfg-bad-win.md" --config "$CFG_BAD_WIN" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T13.19 rejects invalid roles.conf ac_root (${bad_cfg_win}) with exit 4" 4 "$rc" "$out"
done

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_AC_ROOT="C:\\Gas'sq\\ac" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t13-win-sq.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T13.20 rejects single quote inside Windows drive WORKFLOW_AC_ROOT with exit 4" 4 "$rc" "$out"

# ============================================================
# T14: Pi agent AC dry-run & MCP status regression
# ============================================================
rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_PI_MCP_AVAILABLE=1 \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  "$DISPATCH" --role planner --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t14-pi-mcp.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T14.1 pi external-cli dry-run with AC (MCP available) exits 0" 0 "$rc" "$out"
wf_assert_contains "T14.2 pi dry-run reports pi-mcp: available" "$out" '\[DRY-RUN\] pi-mcp: available'
wf_assert_contains "T14.3 pi dry-run includes [DRY-RUN] ac:" "$out" "\\[DRY-RUN\\] ac: root=${AC_ROOT_ENV}"

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_PI_MCP_AVAILABLE=0 \
  WORKFLOW_AC_ROOT="$AC_ROOT_ENV" WORKFLOW_AC_PYTHON="$AC_PY_ENV" \
  "$DISPATCH" --role reviewer --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t14-pi-nomcp.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T14.4 pi external-cli dry-run with AC (MCP unavailable) exits 0" 0 "$rc" "$out"
wf_assert_contains "T14.5 pi dry-run reports pi-mcp: unavailable (degraded-prefetch)" "$out" '\[DRY-RUN\] pi-mcp: unavailable \(degraded-prefetch\)'

wf_test_summary 224
