#!/usr/bin/env bash
# Automated test suite for lib/wf-dispatch.sh RAG injection & readonly guardrails (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
DISPATCH="${REPO_ROOT}/lib/wf-dispatch.sh"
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

# --- T0: Existence, executability, syntax, no heredoc/herestring, usage ---
if [ ! -x "$DISPATCH" ]; then
  wf_test_fail "T0.1 lib/wf-dispatch.sh exists and is executable" "missing or not executable: ${DISPATCH}"
  wf_test_summary
  exit 1
fi
wf_test_pass "T0.1 lib/wf-dispatch.sh exists and is executable"

rc=0
/bin/bash -n "$DISPATCH" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T0.2 lib/wf-dispatch.sh passes bash -n" 0 "$rc"

if grep -nE '<<' "$DISPATCH" >/dev/null 2>&1; then
  wf_test_fail "T0.3 lib/wf-dispatch.sh contains no here-doc/here-string" "found '<<'"
else
  wf_test_pass "T0.3 lib/wf-dispatch.sh contains no here-doc/here-string"
fi

rc=0
help_out=$(WORKFLOW_LANG=en "$DISPATCH" --help 2>&1) || rc=$?
wf_assert_rc "T0.4 --help exits 0" 0 "$rc" "$help_out"
wf_assert_contains "T0.5 --help lists --rag-db" "$help_out" '  --rag-db '
wf_assert_contains "T0.6 --help lists --rag-harness-root" "$help_out" '  --rag-harness-root '

# --- Test fixtures ---
MOCK_BIN="${WF_TEST_TMP}/mock-bin"
CLEAN_BIN="${WF_TEST_TMP}/clean-bin"
GIT_WORK="${WF_TEST_TMP}/git-work"
OUT_DIR="${WF_TEST_TMP}/out"
PROMPT_FILE="${WF_TEST_TMP}/prompt.txt"
PROMPT_MENTION_FILE="${WF_TEST_TMP}/prompt-mention.txt"
CLAUDE_LOG="${WF_TEST_TMP}/claude-mock.log"
CODEX_LOG="${WF_TEST_TMP}/codex-mock.log"

mkdir -p "$MOCK_BIN" "$CLEAN_BIN" "$GIT_WORK" "$OUT_DIR"
git -C "$GIT_WORK" init -q
printf 'Analyze the target workspace strictly read-only.\n' > "$PROMPT_FILE"
printf 'Check docs mentioning rag_draft, stage_draft, rebuild, --write, and --write=1 safely.\n' > "$PROMPT_MENTION_FILE"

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
  '    for arg in "$@"; do' \
  '      printf '\''ARG=%s\n'\'' "$arg"' \
  '    done' \
  '    while IFS= read -r sline || [ -n "$sline" ]; do' \
  '      printf '\''DATA=%s\n'\'' "$sline"' \
  '    done' \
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
  '    printf '\''ENV_RAG_ROOT=%s\n'\'' "${WORKFLOW_RAG_HARNESS_ROOT:-__UNSET__}"' \
  '    printf '\''ENV_RAG_DB=%s\n'\'' "${WORKFLOW_RAG_DB:-__UNSET__}"' \
  '    for arg in "$@"; do' \
  '      printf '\''ARG=%s\n'\'' "$arg"' \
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

HARNESS_CFG="${WF_TEST_TMP}/harness-cfg"
HARNESS_ENV="${WF_TEST_TMP}/harness-env"
HARNESS_CLI="${WF_TEST_TMP}/harness-cli"
HARNESS_BAD="${WF_TEST_TMP}/harness-missing"
make_fake_harness "$HARNESS_CFG"
make_fake_harness "$HARNESS_ENV"
make_fake_harness "$HARNESS_CLI"
mkdir -p "${HARNESS_BAD}/setup/rag-lib"
printf '# missing tw_adapter.py\n' > "${HARNESS_BAD}/setup/rag-lib/rag_mcp.py"

DB_CFG="${WF_TEST_TMP}/db-cfg.sqlite"
DB_ENV="${WF_TEST_TMP}/db-env.sqlite"
DB_CLI="${WF_TEST_TMP}/db-cli.sqlite"

CFG_RAG="${WF_TEST_TMP}/roles-rag.conf"
wf_cfg_write_rag "$CFG_RAG" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "" "teamwork-workflow,git-branch-workflow" "$HARNESS_CFG" "$DB_CFG"

CFG_NORAG="${WF_TEST_TMP}/roles-norag.conf"
wf_cfg_write "$CFG_NORAG" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "teamwork-workflow,git-branch-workflow"

# ============================================================
# Section 1: Env export & prompt guidance injection (planner, auditor, reviewer, CLI-only mode)
# ============================================================
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t1-plan.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1-plan.md" --config "$CFG_RAG" 2>&1) || rc=$?
wf_assert_rc "T1.1 planner with RAG exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T1.2 planner receives WORKFLOW_RAG_HARNESS_ROOT" "$claude_log" "^ENV_RAG_ROOT=${HARNESS_CFG}$"
wf_assert_contains "T1.3 planner receives WORKFLOW_RAG_DB" "$claude_log" "^ENV_RAG_DB=${DB_CFG}$"
wf_assert_contains "T1.4 planner prompt includes rag_query" "$claude_log" 'rag_query'
wf_assert_contains "T1.5 planner prompt includes rag_verify" "$claude_log" 'rag_verify'
wf_assert_contains "T1.6 planner prompt includes tw_adapter.py planner --db" "$claude_log" "tw_adapter\\.py planner --db ${DB_CFG}"

rm -f "$CODEX_LOG" "${OUT_DIR}/t1-audit.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1-audit.md" --config "$CFG_RAG" 2>&1) || rc=$?
wf_assert_rc "T1.7 auditor with RAG exits 0" 0 "$rc" "$out"
codex_log=$(cat "$CODEX_LOG")
wf_assert_contains "T1.8 auditor receives WORKFLOW_RAG_HARNESS_ROOT" "$codex_log" "^ENV_RAG_ROOT=${HARNESS_CFG}$"
wf_assert_contains "T1.9 auditor receives WORKFLOW_RAG_DB" "$codex_log" "^ENV_RAG_DB=${DB_CFG}$"
wf_assert_contains "T1.10 auditor prompt includes tw_adapter.py auditor --db" "$codex_log" "tw_adapter\\.py auditor --db ${DB_CFG}"

rm -f "$CODEX_LOG" "${OUT_DIR}/t1-review.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CODEX_LOG="$CODEX_LOG" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role reviewer --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1-review.md" --config "$CFG_RAG" 2>&1) || rc=$?
wf_assert_rc "T1.11 reviewer with RAG exits 0" 0 "$rc" "$out"
codex_log=$(cat "$CODEX_LOG")
wf_assert_contains "T1.12 reviewer prompt maps to tw_adapter.py auditor --db" "$codex_log" "tw_adapter\\.py auditor --db ${DB_CFG}"

# CLI mode (root only, no db)
CFG_RAG_CLI="${WF_TEST_TMP}/roles-rag-cli.conf"
wf_cfg_write_rag "$CFG_RAG_CLI" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "" "teamwork-workflow" "$HARNESS_CFG" ""
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t1-cli-mode.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t1-cli-mode.md" --config "$CFG_RAG_CLI" 2>&1) || rc=$?
wf_assert_rc "T1.13 planner with root-only RAG (cli mode) exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T1.14 cli mode exports WORKFLOW_RAG_HARNESS_ROOT" "$claude_log" "^ENV_RAG_ROOT=${HARNESS_CFG}$"
wf_assert_contains "T1.15 cli mode leaves WORKFLOW_RAG_DB unset" "$claude_log" '^ENV_RAG_DB=__UNSET__$'
wf_assert_contains "T1.16 cli mode prompt includes tw_adapter.py planner without --db" "$claude_log" "tw_adapter\\.py planner$"

# ============================================================
# Section 2: Precedence (CLI > ENV > roles.conf)
# ============================================================
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t2-env.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_RAG_HARNESS_ROOT="$HARNESS_ENV" WORKFLOW_RAG_DB="$DB_ENV" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t2-env.md" --config "$CFG_RAG" 2>&1) || rc=$?
wf_assert_rc "T2.1 env overrides config exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T2.2 env root overrides config root" "$claude_log" "^ENV_RAG_ROOT=${HARNESS_ENV}$"
wf_assert_contains "T2.3 env db overrides config db" "$claude_log" "^ENV_RAG_DB=${DB_ENV}$"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t2-cli.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_RAG_HARNESS_ROOT="$HARNESS_ENV" WORKFLOW_RAG_DB="$DB_ENV" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t2-cli.md" --config "$CFG_RAG" \
  --rag-harness-root "$HARNESS_CLI" --rag-db "$DB_CLI" 2>&1) || rc=$?
wf_assert_rc "T2.4 CLI overrides env and config exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T2.5 CLI root wins over env and config" "$claude_log" "^ENV_RAG_ROOT=${HARNESS_CLI}$"
wf_assert_contains "T2.6 CLI db wins over env and config" "$claude_log" "^ENV_RAG_DB=${DB_CLI}$"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t2-partial.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t2-partial.md" --config "$CFG_RAG" \
  --rag-db "$DB_CLI" 2>&1) || rc=$?
wf_assert_rc "T2.7 partial CLI --rag-db + config root exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T2.8 partial override keeps config root" "$claude_log" "^ENV_RAG_ROOT=${HARNESS_CFG}$"
wf_assert_contains "T2.9 partial override uses CLI db" "$claude_log" "^ENV_RAG_DB=${DB_CLI}$"

# --agent mode ignores roles.conf but honors env/CLI
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t2-agent.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  WORKFLOW_RAG_HARNESS_ROOT="$HARNESS_ENV" WORKFLOW_RAG_DB="$DB_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t2-agent.md" --config "$CFG_RAG" \
  --rag-db "$DB_CLI" 2>&1) || rc=$?
wf_assert_rc "T2.10 --agent mode uses env+CLI exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T2.11 --agent mode gets env root" "$claude_log" "^ENV_RAG_ROOT=${HARNESS_ENV}$"
wf_assert_contains "T2.12 --agent mode CLI db overrides env db" "$claude_log" "^ENV_RAG_DB=${DB_CLI}$"

# ============================================================
# Section 3: Unset RAG preserves prompt, env, and dry-run output
# ============================================================
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t3-norag.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t3-norag.md" --config "$CFG_NORAG" 2>&1) || rc=$?
wf_assert_rc "T3.1 unset RAG exits 0" 0 "$rc" "$out"
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T3.2 unset RAG leaves WORKFLOW_RAG_HARNESS_ROOT unset" "$claude_log" '^ENV_RAG_ROOT=__UNSET__$'
wf_assert_contains "T3.3 unset RAG leaves WORKFLOW_RAG_DB unset" "$claude_log" '^ENV_RAG_DB=__UNSET__$'
actual_prompt=$(sed -n 's/^DATA=//p' "$CLAUDE_LOG")
expected_prompt=$(cat "$PROMPT_FILE")
wf_assert_eq "T3.4 unset RAG preserves exact prompt content" "$expected_prompt" "$actual_prompt"

rc=0
dry_norag=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t3-dry.md" --config "$CFG_NORAG" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.5 unset RAG dry-run (external-cli) exits 0" 0 "$rc" "$dry_norag"
wf_assert_not_contains "T3.6 unset RAG dry-run has no [DRY-RUN] rag:" "$dry_norag" '\[DRY-RUN\] rag:'

rc=0
dry_host_norag=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t3-host-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T3.7 unset RAG dry-run (host-subtask) exits 0" 0 "$rc" "$dry_host_norag"
wf_assert_not_contains "T3.8 unset RAG host-subtask dry-run has no [DRY-RUN] rag:" "$dry_host_norag" '\[DRY-RUN\] rag:'

rc=0
host_norag=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" \
  --output "${OUT_DIR}/t3-host.md" 2>&1) || rc=$?
wf_assert_rc "T3.9 unset RAG host-subtask exits 5" 5 "$rc" "$host_norag"
wf_assert_not_contains "T3.10 unset RAG host-subtask has no [HOST-SUBTASK] rag:" "$host_norag" '\[HOST-SUBTASK\] rag:'

# ============================================================
# Section 4: Writable RAG keywords & invalid input guardrails (exit 4)
# ============================================================
for bad_val in \
  "/tmp/rag_draft.db" \
  "/tmp/stage_draft/x.db" \
  "/tmp/rebuild/x.db" \
  "/tmp/--write/x.db" \
  "--write" \
  "--write=1" \
  "-bad" \
  "relative/path.db" \
  '/tmp/bad"quote.db' \
  '/tmp/bad\slash.db' \
  '/tmp/bad$var.db'; do
  rc=0
  out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-db.md" \
    --rag-harness-root "$HARNESS_CLI" --rag-db "$bad_val" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T4.1 rejects invalid/writable --rag-db (${bad_val}) with exit 4" 4 "$rc" "$out"
done

for bad_root in \
  "/tmp/rag_draft" \
  "/tmp/stage_draft" \
  "/tmp/rebuild" \
  "--write" \
  "-root" \
  "relative/root"; do
  rc=0
  out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-root.md" \
    --rag-harness-root "$bad_root" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T4.2 rejects invalid/writable --rag-harness-root (${bad_root}) with exit 4" 4 "$rc" "$out"
done

# Env var writable keyword rejected (exit 4)
rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_RAG_HARNESS_ROOT="$HARNESS_ENV" WORKFLOW_RAG_DB="/tmp/rag_draft.db" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-env.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.3 rejects writable WORKFLOW_RAG_DB with exit 4" 4 "$rc" "$out"

# Config file writable keyword rejected (exit 4)
CFG_BAD_KW="${WF_TEST_TMP}/roles-bad-kw.conf"
wf_cfg_write_rag "$CFG_BAD_KW" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "" "teamwork-workflow" "$HARNESS_CFG" "/tmp/stage_draft/db.sqlite"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-cfg.md" --config "$CFG_BAD_KW" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.4 rejects writable rag_db_path in config with exit 4" 4 "$rc" "$out"

# rag_db without rag_harness_root rejected (exit 4)
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-noroot.md" --rag-db "$DB_CLI" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.5 rejects --rag-db without rag_harness_root with exit 4" 4 "$rc" "$out"

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_RAG_DB="$DB_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-noroot-env.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T4.6 rejects WORKFLOW_RAG_DB without WORKFLOW_RAG_HARNESS_ROOT with exit 4" 4 "$rc" "$out"

# Tampered adapter readonly_argv containing writable RAG flags/scripts -> exit 4
BAD_AGENTS_DIR="${WF_TEST_TMP}/bad-agents.d"
mkdir -p "$BAD_AGENTS_DIR"
cp "${REPO_ROOT}/agents.d/"*.sh "$BAD_AGENTS_DIR/"

make_tampered_rag_adapter() {
  local id="$1"
  local argv_body="$2"
  printf '%s\n' \
    "#!/usr/bin/env bash" \
    "agent_${id}_label() { printf '%s\\n' \"Tampered ${id}\"; }" \
    "agent_${id}_skills_subdir() { printf '%s\\n' \".${id}/skills\"; }" \
    "agent_${id}_cli_bin() { printf '%s\\n' \"claude\"; }" \
    "agent_${id}_readonly_cli() { printf '%s\\n' \"yes\"; }" \
    "agent_${id}_readonly_argv() {" \
    "${argv_body}" \
    "}" \
    "agent_${id}_tier_model() { return 0; }" \
    "agent_${id}_model_flag() { printf '%s\\n' \"--model\"; }" \
    "agent_${id}_output_mode() { printf '%s\\n' \"stdout\"; }" \
    > "${BAD_AGENTS_DIR}/${id}.sh"
}

make_tampered_rag_adapter "bad_rag_draft" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "rag_draft.py"'
make_tampered_rag_adapter "bad_stage_draft" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "/opt/stage_draft"'
make_tampered_rag_adapter "bad_rebuild" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "rebuild"'
make_tampered_rag_adapter "bad_write_flag" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--write"'
make_tampered_rag_adapter "bad_write_eq" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--write=1"'
make_tampered_rag_adapter "bad_model_rebuild" 'printf "%s\n" "claude" "-p" "--permission-mode" "plan" "--model" "rebuild"'

for bad_id in bad_rag_draft bad_stage_draft bad_rebuild bad_write_flag bad_write_eq bad_model_rebuild; do
  rc=0
  out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$MOCK_PATH" \
    "$DISPATCH" --role planner --agent "$bad_id" --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-${bad_id}.md" 2>&1) || rc=$?
  wf_assert_rc "T4.7 tampered adapter ${bad_id} rejected with exit 4" 4 "$rc" "$out"
done

# ============================================================
# Section 5: Negative test — prompt content mentioning writable keywords is NOT rejected
# ============================================================
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t5-mention-norag.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_MENTION_FILE" \
  --output "${OUT_DIR}/t5-mention-norag.md" --config "$CFG_NORAG" 2>&1) || rc=$?
wf_assert_rc "T5.1 prompt mentioning rag_draft/stage_draft/rebuild/--write passes without RAG (exit 0)" 0 "$rc" "$out"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t5-mention-rag.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --workdir "$GIT_WORK" --prompt-file "$PROMPT_MENTION_FILE" \
  --output "${OUT_DIR}/t5-mention-rag.md" --config "$CFG_RAG" 2>&1) || rc=$?
wf_assert_rc "T5.2 prompt mentioning rag_draft/stage_draft/rebuild/--write passes with RAG (exit 0)" 0 "$rc" "$out"

# ============================================================
# Section 6: Missing harness files degrade gracefully (warn, no export, no injection, exit 0)
# ============================================================
rm -f "$CLAUDE_LOG" "${OUT_DIR}/t6-degrade.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" WORKFLOW_LANG=en \
  WORKFLOW_RAG_HARNESS_ROOT="$HARNESS_BAD" WORKFLOW_RAG_DB="$DB_ENV" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-degrade.md" 2>&1) || rc=$?
wf_assert_rc "T6.1 missing harness degrades without aborting (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T6.2 missing harness emits warning" "$out" 'Warning: RAG harness files missing'
claude_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T6.3 missing harness does not leak WORKFLOW_RAG_HARNESS_ROOT" "$claude_log" '^ENV_RAG_ROOT=__UNSET__$'
wf_assert_contains "T6.4 missing harness does not leak WORKFLOW_RAG_DB" "$claude_log" '^ENV_RAG_DB=__UNSET__$'
actual_prompt=$(sed -n 's/^DATA=//p' "$CLAUDE_LOG")
wf_assert_eq "T6.5 missing harness does not inject RAG guidance" "$expected_prompt" "$actual_prompt"

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_LANG=en \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t6-degrade-dry.md" \
  --rag-harness-root "$HARNESS_BAD" --rag-db "$DB_CLI" --dry-run 2>&1) || rc=$?
wf_assert_rc "T6.6 missing harness dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T6.7 missing harness dry-run emits warning" "$out" 'Warning: RAG harness files missing'
wf_assert_not_contains "T6.8 missing harness dry-run omits [DRY-RUN] rag:" "$out" '\[DRY-RUN\] rag:'

# ============================================================
# Section 7: host-subtask (agy) & external-cli dry-run/exit 5 with RAG enabled
# ============================================================
HOST_PROMPT_DRY="${WF_TEST_TMP}/host-prompt-dry.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_DRY"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_DRY" --output "${OUT_DIR}/t7-agy-dry.md" \
  --rag-harness-root "$HARNESS_CLI" --rag-db "$DB_CLI" --dry-run 2>&1) || rc=$?
wf_assert_rc "T7.1 agy host-subtask dry-run with RAG exits 0" 0 "$rc" "$out"
wf_assert_contains "T7.2 agy dry-run displays [DRY-RUN] rag: root & db" "$out" "\\[DRY-RUN\\] rag: root=${HARNESS_CLI} db=${DB_CLI}"
wf_assert_eq "T7.2b agy host-subtask dry-run does not modify prompt file" "$expected_prompt" "$(cat "$HOST_PROMPT_DRY")"

HOST_PROMPT_EXEC="${WF_TEST_TMP}/host-prompt-exec.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_EXEC"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_EXEC" --output "${OUT_DIR}/t7-agy-exec.md" \
  --rag-harness-root "$HARNESS_CLI" --rag-db "$DB_CLI" 2>&1) || rc=$?
wf_assert_rc "T7.3 agy host-subtask with RAG exits 5" 5 "$rc" "$out"
wf_assert_contains "T7.4 agy exit 5 displays [HOST-SUBTASK] rag: root & db" "$out" "\\[HOST-SUBTASK\\] rag: root=${HARNESS_CLI} db=${DB_CLI}"
host_exec_prompt=$(cat "$HOST_PROMPT_EXEC")
wf_assert_contains "T7.4a agy exit 5 prompt includes Read-Only RAG Context Guidance" "$host_exec_prompt" 'Read-Only RAG Context Guidance:'
wf_assert_contains "T7.4b agy exit 5 prompt includes WORKFLOW_RAG_HARNESS_ROOT" "$host_exec_prompt" "WORKFLOW_RAG_HARNESS_ROOT: ${HARNESS_CLI}"
wf_assert_contains "T7.4c agy exit 5 prompt includes WORKFLOW_RAG_DB" "$host_exec_prompt" "WORKFLOW_RAG_DB: ${DB_CLI}"
wf_assert_contains "T7.4d agy exit 5 prompt includes rag_query" "$host_exec_prompt" 'rag_query'
wf_assert_contains "T7.4e agy exit 5 prompt includes rag_verify" "$host_exec_prompt" 'rag_verify'
wf_assert_contains "T7.4f agy exit 5 prompt includes tw_adapter.py planner --db" "$host_exec_prompt" "tw_adapter\\.py planner --db ${DB_CLI}"
wf_assert_contains "T7.4g agy exit 5 prompt includes strictly read-only restriction" "$host_exec_prompt" 'Strictly read-only:.*forbidden'
wf_assert_not_contains "T7.4j writable prompt host-subtask omits rag-guidance-begin on stderr" "$out" '^\[HOST-SUBTASK\] rag-guidance-begin$'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_EXEC" --output "${OUT_DIR}/t7-agy-exec-rerun.md" \
  --rag-harness-root "$HARNESS_CLI" --rag-db "$DB_CLI" 2>&1) || rc=$?
wf_assert_rc "T7.4h agy host-subtask rerun exits 5" 5 "$rc" "$out"
wf_assert_eq "T7.4i agy host-subtask rerun does not duplicate RAG guidance" "1" "$(grep -cF 'Read-Only RAG Context Guidance:' "$HOST_PROMPT_EXEC")"

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t7-agy-cli-dry.md" \
  --rag-harness-root "$HARNESS_CLI" --dry-run 2>&1) || rc=$?
wf_assert_rc "T7.5 agy dry-run CLI mode (no db) exits 0" 0 "$rc" "$out"
wf_assert_contains "T7.6 agy dry-run CLI mode displays mode=cli" "$out" "\\[DRY-RUN\\] rag: root=${HARNESS_CLI} mode=cli"

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t7-ext-dry.md" \
  --config "$CFG_RAG" --dry-run 2>&1) || rc=$?
wf_assert_rc "T7.7 external-cli dry-run with RAG exits 0" 0 "$rc" "$out"
wf_assert_contains "T7.8 external-cli dry-run displays [DRY-RUN] rag:" "$out" "\\[DRY-RUN\\] rag: root=${HARNESS_CFG} db=${DB_CFG}"
wf_assert_eq "T7.9 external-cli runs do not modify original prompt file" "$expected_prompt" "$(cat "$PROMPT_FILE")"

HOST_PROMPT_NORAG="${WF_TEST_TMP}/host-prompt-norag.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_NORAG"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_NORAG" --output "${OUT_DIR}/t7-agy-norag.md" 2>&1) || rc=$?
wf_assert_rc "T7.10 unset RAG host-subtask exits 5" 5 "$rc" "$out"
wf_assert_eq "T7.11 unset RAG host-subtask does not modify prompt file" "$expected_prompt" "$(cat "$HOST_PROMPT_NORAG")"

HOST_PROMPT_BAD="${WF_TEST_TMP}/host-prompt-bad.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_BAD"
rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_LANG=en "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_BAD" --output "${OUT_DIR}/t7-agy-bad.md" \
  --rag-harness-root "$HARNESS_BAD" --rag-db "$DB_CLI" 2>&1) || rc=$?
wf_assert_rc "T7.12 degraded RAG host-subtask exits 5" 5 "$rc" "$out"
wf_assert_eq "T7.13 degraded RAG host-subtask does not modify prompt file" "$expected_prompt" "$(cat "$HOST_PROMPT_BAD")"

HOST_PROMPT_RO="${WF_TEST_TMP}/host-prompt-ro.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_RO"
chmod 444 "$HOST_PROMPT_RO"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_RO" --output "${OUT_DIR}/t7-agy-ro.md" \
  --rag-harness-root "$HARNESS_CLI" --rag-db "$DB_CLI" 2>&1) || rc=$?
wf_assert_rc "T7.14 read-only prompt file host-subtask exits 5 cleanly" 5 "$rc" "$out"
wf_assert_eq "T7.15 read-only prompt file remains unmodified" "$expected_prompt" "$(cat "$HOST_PROMPT_RO")"
wf_assert_contains "T7.15a read-only prompt host-subtask outputs [HOST-SUBTASK] rag: root & db" "$out" "\\[HOST-SUBTASK\\] rag: root=${HARNESS_CLI} db=${DB_CLI}"
wf_assert_contains "T7.15b read-only prompt host-subtask outputs rag-guidance-begin marker" "$out" '^\[HOST-SUBTASK\] rag-guidance-begin$'
wf_assert_contains "T7.15c read-only prompt host-subtask outputs rag-guidance-end marker" "$out" '^\[HOST-SUBTASK\] rag-guidance-end$'
wf_assert_contains "T7.15d read-only prompt handoff includes Read-Only RAG Context Guidance" "$out" 'Read-Only RAG Context Guidance:'
wf_assert_contains "T7.15e read-only prompt handoff includes WORKFLOW_RAG_HARNESS_ROOT" "$out" "WORKFLOW_RAG_HARNESS_ROOT: ${HARNESS_CLI}"
wf_assert_contains "T7.15f read-only prompt handoff includes WORKFLOW_RAG_DB" "$out" "WORKFLOW_RAG_DB: ${DB_CLI}"
wf_assert_contains "T7.15g read-only prompt handoff includes rag_query" "$out" 'rag_query'
wf_assert_contains "T7.15h read-only prompt handoff includes rag_verify" "$out" 'rag_verify'
wf_assert_contains "T7.15i read-only prompt handoff includes tw_adapter.py planner --db" "$out" "tw_adapter\\.py planner --db ${DB_CLI}"
wf_assert_contains "T7.15j read-only prompt handoff includes strictly read-only restriction" "$out" 'Strictly read-only:.*forbidden'
chmod 644 "$HOST_PROMPT_RO"

# ============================================================
# Section 8: Safe shell quoting for RAG paths containing spaces
# ============================================================
HARNESS_SPACE="${WF_TEST_TMP}/harness with spaces"
DB_SPACE="${WF_TEST_TMP}/db with spaces.sqlite"
make_fake_harness "$HARNESS_SPACE"

rm -f "$CLAUDE_LOG" "${OUT_DIR}/t8-space-ext.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_CLAUDE_LOG="$CLAUDE_LOG" \
  "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t8-space-ext.md" \
  --rag-harness-root "$HARNESS_SPACE" --rag-db "$DB_SPACE" 2>&1) || rc=$?
wf_assert_rc "T8.1 external-cli with spaces in RAG paths exits 0" 0 "$rc" "$out"
claude_space_log=$(cat "$CLAUDE_LOG")
wf_assert_contains "T8.2 external-cli quotes adapter path with spaces" "$claude_space_log" "python3 '${HARNESS_SPACE}/setup/rag-lib/teamwork/tw_adapter\\.py' planner --db '${DB_SPACE}'"

HOST_PROMPT_SPACE="${WF_TEST_TMP}/host-prompt-space.txt"
cp "$PROMPT_FILE" "$HOST_PROMPT_SPACE"
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role reviewer --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$HOST_PROMPT_SPACE" --output "${OUT_DIR}/t8-space-host.md" \
  --rag-harness-root "$HARNESS_SPACE" --rag-db "$DB_SPACE" 2>&1) || rc=$?
wf_assert_rc "T8.3 host-subtask with spaces in RAG paths exits 5" 5 "$rc" "$out"
host_space_prompt=$(cat "$HOST_PROMPT_SPACE")
wf_assert_contains "T8.4 host-subtask prompt includes space-containing root" "$host_space_prompt" "WORKFLOW_RAG_HARNESS_ROOT: ${HARNESS_SPACE}"
wf_assert_contains "T8.5 host-subtask prompt includes space-containing db" "$host_space_prompt" "WORKFLOW_RAG_DB: ${DB_SPACE}"
wf_assert_contains "T8.6 host-subtask prompt quotes CLI paths with spaces (reviewer->auditor)" "$host_space_prompt" "python3 '${HARNESS_SPACE}/setup/rag-lib/teamwork/tw_adapter\\.py' auditor --db '${DB_SPACE}'"

# ============================================================
# Section 9: Pi agent RAG dry-run & MCP status regression
# ============================================================
rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_PI_MCP_AVAILABLE=1 "$DISPATCH" --role planner --agent pi \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t9-pi-mcp.md" \
  --rag-harness-root "$HARNESS_CLI" --rag-db "$DB_CLI" --dry-run 2>&1) || rc=$?
wf_assert_rc "T9.1 pi external-cli dry-run with RAG (MCP available) exits 0" 0 "$rc" "$out"
wf_assert_contains "T9.2 pi dry-run reports pi-mcp: available" "$out" '\[DRY-RUN\] pi-mcp: available'
wf_assert_contains "T9.3 pi dry-run includes [DRY-RUN] rag:" "$out" "\\[DRY-RUN\\] rag: root=${HARNESS_CLI} db=${DB_CLI}"

rc=0
out=$(PATH="$CLEAN_BIN" WORKFLOW_PI_MCP_AVAILABLE=0 "$DISPATCH" --role auditor --agent pi \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t9-pi-nomcp.md" \
  --rag-harness-root "$HARNESS_CLI" --rag-db "$DB_CLI" --dry-run 2>&1) || rc=$?
wf_assert_rc "T9.4 pi external-cli dry-run with RAG (MCP unavailable) exits 0" 0 "$rc" "$out"
wf_assert_contains "T9.5 pi dry-run reports pi-mcp: unavailable (degraded-prefetch)" "$out" '\[DRY-RUN\] pi-mcp: unavailable \(degraded-prefetch\)'

wf_test_summary 128
