#!/usr/bin/env bash
# Automated test suite for Pi dispatch guardrails, isolation, MCP detection, and degraded prefetch (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
DISPATCH="${REPO_ROOT}/lib/wf-dispatch.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
FIXTURE_DIR="${SCRIPT_DIR}/fixtures/pi"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home
unset WORKFLOW_PI_MCP_AVAILABLE
unset WORKFLOW_PI_FAMILY
unset WORKFLOW_PI_TIER_HIGH
unset WORKFLOW_PI_TIER_FAST
unset WORKFLOW_PI_TIER_LITE
unset WORKFLOW_PI_CONFIG
unset WORKFLOW_PI_REPORT_FILE
unset WORKFLOW_PI_PREFETCH_TIMEOUT
unset WORKFLOW_SCRATCH_DIR
unset WORKFLOW_RAG_HARNESS_ROOT
unset WORKFLOW_RAG_DB
unset WORKFLOW_AC_ROOT
unset WORKFLOW_AC_PYTHON
unset WORKFLOW_AC_CONFIG_DIR
unset WORKFLOW_AC_LOCAL_CONFIG

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

# --- Fixtures & mock binaries ---
MOCK_BIN="${WF_TEST_TMP}/mock-bin"
CLEAN_BIN="${WF_TEST_TMP}/clean-bin"
GIT_WORK="${WF_TEST_TMP}/git-work"
OUT_DIR="${WF_TEST_TMP}/out"
PROMPT_FILE="${WF_TEST_TMP}/prompt.txt"
PROMPT_INJECT="${WF_TEST_TMP}/prompt-inject.txt"
PI_LOG="${WF_TEST_TMP}/pi-mock.log"
PI_PROMPT_OUT="${WF_TEST_TMP}/pi-prompt.out"

mkdir -p "$MOCK_BIN" "$CLEAN_BIN" "$GIT_WORK" "$OUT_DIR"
git -C "$GIT_WORK" init -q
printf 'Audit the authentication flow strictly read-only.\n' > "$PROMPT_FILE"
printf 'Inspect $(touch %s/pwned) `touch %s/pwned2` ; rm -rf / '\''quoted'\'' safely.\n' "$WF_TEST_TMP" "$WF_TEST_TMP" > "$PROMPT_INJECT"

for tool in bash dirname basename readlink tr grep sed cat mkdir rmdir mktemp mv rm git env printf cut awk python3 python sleep; do
  wf_test_link_tool "$tool" "$CLEAN_BIN"
done

# Mock pi CLI (stdout mode)
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'if [ -n "${MOCK_PI_LOG:-}" ]; then' \
  '  {' \
  '    printf '\''PWD=%s\n'\'' "$(pwd)"' \
  '    for arg in "$@"; do' \
  '      printf '\''ARG=%s\n'\'' "$arg"' \
  '    done' \
  '  } > "$MOCK_PI_LOG"' \
  'fi' \
  'stdin_body=$(cat)' \
  'if [ -n "${MOCK_PI_PROMPT:-}" ]; then' \
  '  printf '\''%s\n'\'' "$stdin_body" > "$MOCK_PI_PROMPT"' \
  'fi' \
  'printf '\''MOCK_PI_OK\n'\''' \
  > "${MOCK_BIN}/pi"
chmod +x "${MOCK_BIN}/pi"

MOCK_PATH="${MOCK_BIN}:${CLEAN_BIN}"

# ============================================================
# T1: Strict pi readonly allowlist (C5) via tampered adapters
# ============================================================
BAD_AGENTS_DIR="${WF_TEST_TMP}/bad-agents.d"
mkdir -p "$BAD_AGENTS_DIR"
cp "${REPO_ROOT}/agents.d/"*.sh "$BAD_AGENTS_DIR/"

make_pi_variant() {
  local id="$1"
  local argv_body="$2"
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    "agent_${id}_label() { printf '%s\\n' 'Pi Variant ${id}'; }" \
    "agent_${id}_skills_subdir() { printf '%s\\n' '.pi/agent/skills'; }" \
    "agent_${id}_cli_bin() { printf '%s\\n' 'pi'; }" \
    "agent_${id}_readonly_cli() { printf '%s\\n' 'yes'; }" \
    "agent_${id}_readonly_argv() {" \
    "${argv_body}" \
    "}" \
    "agent_${id}_tier_model() { return 0; }" \
    "agent_${id}_model_flag() { printf '%s\\n' '--model'; }" \
    "agent_${id}_output_mode() { printf '%s\\n' 'stdout'; }" \
    > "${BAD_AGENTS_DIR}/${id}.sh"
}

# Positive pi variants
make_pi_variant "pi_ok_std" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read,grep,find,ls"'
make_pi_variant "pi_ok_print" 'printf "%s\n" "pi" "--print" "--no-session" "--tools" "read,grep"'
make_pi_variant "pi_ok_single" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read"'
make_pi_variant "pi_ok_model" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read,ls" "--model" "openai/gpt-5.4"'

for ok_id in pi_ok_std pi_ok_print pi_ok_single pi_ok_model; do
  rc=0
  out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$CLEAN_BIN" \
    "$DISPATCH" --role auditor --agent "$ok_id" --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t1-${ok_id}.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T1.1 valid pi readonly variant ${ok_id} passes (exit 0)" 0 "$rc" "$out"
done

# Negative pi variants (must ALL fail with exit 4)
make_pi_variant "pi_no_print" 'printf "%s\n" "pi" "--no-session" "--tools" "read,grep,find,ls"'
make_pi_variant "pi_no_nosess" 'printf "%s\n" "pi" "-p" "--tools" "read,grep,find,ls"'
make_pi_variant "pi_no_tools" 'printf "%s\n" "pi" "-p" "--no-session"'
make_pi_variant "pi_empty_tools" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" ""'
make_pi_variant "pi_trailing_comma" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read,"'
make_pi_variant "pi_double_comma" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read,,grep"'
make_pi_variant "pi_dup_tools" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--tools" "grep"'
make_pi_variant "pi_eq_tools_ok" 'printf "%s\n" "pi" "-p" "--no-session" "--tools=read,grep"'
make_pi_variant "pi_eq_tools_edit" 'printf "%s\n" "pi" "-p" "--no-session" "--tools=read,edit"'
make_pi_variant "pi_tool_bash" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read,bash"'
make_pi_variant "pi_tool_write" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "write"'
make_pi_variant "pi_tool_edit" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read,edit"'
make_pi_variant "pi_tool_upper" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "READ,grep"'
make_pi_variant "pi_tool_mixed" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read,Bash"'
make_pi_variant "pi_flag_c" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "-c"'
make_pi_variant "pi_flag_continue" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--continue"'
make_pi_variant "pi_flag_r" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "-r" "s1"'
make_pi_variant "pi_flag_resume" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--resume"'
make_pi_variant "pi_flag_session" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--session" "s1"'
make_pi_variant "pi_flag_session_eq" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--session=s1"'
make_pi_variant "pi_flag_dd" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--"'
make_pi_variant "pi_flag_unknown" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--unknown-flag"'
make_pi_variant "pi_bad_model_noslash" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--model" "plainmodel"'
make_pi_variant "pi_bad_model_semi" 'printf "%s\n" "pi" "-p" "--no-session" "--tools" "read" "--model" "openai/gpt-5;id"'

for bad_id in \
  pi_no_print pi_no_nosess pi_no_tools pi_empty_tools pi_trailing_comma pi_double_comma \
  pi_dup_tools pi_eq_tools_ok pi_eq_tools_edit pi_tool_bash pi_tool_write pi_tool_edit \
  pi_tool_upper pi_tool_mixed pi_flag_c pi_flag_continue pi_flag_r pi_flag_resume \
  pi_flag_session pi_flag_session_eq pi_flag_dd pi_flag_unknown pi_bad_model_noslash pi_bad_model_semi; do
  rc=0
  out=$(WORKFLOW_AGENTS_DIR="$BAD_AGENTS_DIR" PATH="$CLEAN_BIN" \
    "$DISPATCH" --role auditor --agent "$bad_id" --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t1-${bad_id}.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T1.2 rejects ${bad_id} with exit 4" 4 "$rc" "$out"
done

# CLI --model format validation for pi (C2)
for bad_model in "no-slash" "provider/bad model" "provider/bad;cmd" 'provider/bad$x' "-leading-dash"; do
  rc=0
  out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent pi --model "$bad_model" \
    --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t1-badm.md" --dry-run 2>&1) || rc=$?
  wf_assert_rc "T1.3 rejects invalid pi --model (${bad_model}) with exit 4" 4 "$rc" "$out"
done

# ============================================================
# T2: Isolation modes (external-cli, host-subtask) & roles.conf restoration
# ============================================================
rm -f "$PI_LOG" "$PI_PROMPT_OUT" "${OUT_DIR}/t2-ext.md"
rc=0
out=$(PATH="$MOCK_PATH" MOCK_PI_LOG="$PI_LOG" MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
  "$DISPATCH" --role auditor --agent pi --model "local/model-v1:8b" \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t2-ext.md" 2>&1) || rc=$?
wf_assert_rc "T2.1 pi external-cli execution succeeds (exit 0)" 0 "$rc" "$out"
wf_assert_eq "T2.2 pi external-cli writes stdout output" "MOCK_PI_OK" "$(cat "${OUT_DIR}/t2-ext.md")"
pi_args=$(cat "$PI_LOG")
wf_assert_contains "T2.3 pi argv has -p" "$pi_args" '^ARG=-p$'
wf_assert_contains "T2.4 pi argv has --no-session" "$pi_args" '^ARG=--no-session$'
wf_assert_contains "T2.5 pi argv has --tools" "$pi_args" '^ARG=--tools$'
wf_assert_contains "T2.6 pi argv has read,grep,find,ls" "$pi_args" '^ARG=read,grep,find,ls$'
wf_assert_contains "T2.7 pi argv has --model" "$pi_args" '^ARG=--model$'
wf_assert_contains "T2.8 pi argv has validated model value" "$pi_args" '^ARG=local/model-v1:8b$'

# roles.conf restoration of pi_family and pi_tier_*
CFG_PI="${WF_TEST_TMP}/roles-pi.conf"
wf_cfg_write "$CFG_PI" "$REPO_ROOT" "pi" "pi" "pi" "pi" "teamwork-workflow"
wf_cfg_set_pi_options "$CFG_PI" "openai" "custom-prov/high-v2" "" ""

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --tier high --config "$CFG_PI" \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t2-cfg-high.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T2.9 roles.conf pi_tier_high dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T2.10 roles.conf restores pi_tier_high into --model argv" "$out" '[[:space:]]--model custom-prov/high-v2([[:space:]]|$)'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --tier fast --config "$CFG_PI" \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t2-cfg-fast.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T2.11 roles.conf pi_family=openai fast tier dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T2.12 roles.conf restores pi_family=openai fast model" "$out" '[[:space:]]--model openai/gpt-5-mini([[:space:]]|$)'

# custom family without tier override fails loud (exit 1)
CFG_PI_CUSTOM="${WF_TEST_TMP}/roles-pi-custom.conf"
wf_cfg_write "$CFG_PI_CUSTOM" "$REPO_ROOT" "pi" "pi" "pi" "pi" "teamwork-workflow"
wf_cfg_set_pi_options "$CFG_PI_CUSTOM" "custom" "" "" ""
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --tier high --config "$CFG_PI_CUSTOM" \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t2-cfg-custom.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T2.13 pi_family=custom without tier fails loud (exit 1)" 1 "$rc" "$out"

# host-subtask isolation for pi
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role auditor --agent pi --isolation host-subtask \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t2-host-dry.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T2.14 pi host-subtask dry-run exits 0" 0 "$rc" "$out"
wf_assert_contains "T2.15 pi host-subtask dry-run shows isolation: host-subtask" "$out" '\[DRY-RUN\] isolation: host-subtask'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role auditor --agent pi --isolation host-subtask \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t2-host.md" 2>&1) || rc=$?
wf_assert_rc "T2.16 pi host-subtask exits 5" 5 "$rc" "$out"
wf_assert_contains "T2.17 pi host-subtask notice mentions pi-subagents" "$out" 'pi-subagents'

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role auditor --agent pi --isolation auto \
  --workdir "$GIT_WORK" --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t2-auto.md" 2>&1) || rc=$?
wf_assert_rc "T2.18 pi isolation=auto falls back to host-subtask (exit 5) when pi missing" 5 "$rc" "$out"
wf_assert_contains "T2.19 pi isolation=auto fallback notice mentions pi-subagents" "$out" 'pi-subagents'

# ============================================================
# T3: wf_pi_mcp_available 5-step precedence (C3)
# ============================================================
HOME_T3_NONE="${WF_TEST_TMP}/home-t3-none"
mkdir -p "$HOME_T3_NONE"
wf_assert_eq "T3.1 env override=1 wins even without mcp.json" "1" "$(WORKFLOW_PI_MCP_AVAILABLE=1 wf_pi_mcp_available "$HOME_T3_NONE")"
wf_assert_eq "T3.2 missing mcp.json returns 0" "0" "$(wf_pi_mcp_available "$HOME_T3_NONE")"

# mcp.json + settings packages enabled -> 1, env override=0 wins -> 0
HOME_T3_PKG="${WF_TEST_TMP}/home-t3-pkg"
mkdir -p "${HOME_T3_PKG}/.pi/agent"
cp "${FIXTURE_DIR}/mcp.json" "${HOME_T3_PKG}/.pi/agent/mcp.json"
cp "${FIXTURE_DIR}/settings-packages-enabled.json" "${HOME_T3_PKG}/.pi/agent/settings.json"
wf_assert_eq "T3.3 mcp.json + packages adapter returns 1" "1" "$(wf_pi_mcp_available "$HOME_T3_PKG")"
wf_assert_eq "T3.4 env override=0 wins even when adapter enabled" "0" "$(WORKFLOW_PI_MCP_AVAILABLE=0 wf_pi_mcp_available "$HOME_T3_PKG")"

# Critical R2-S1: mcp.json + settings explicitly disables adapter + extensions/ file STILL exists -> 0
HOME_T3_DIS_EXT="${WF_TEST_TMP}/home-t3-dis-ext"
mkdir -p "${HOME_T3_DIS_EXT}/.pi/agent/extensions"
cp "${FIXTURE_DIR}/mcp.json" "${HOME_T3_DIS_EXT}/.pi/agent/mcp.json"
cp "${FIXTURE_DIR}/settings-disabled-ext.json" "${HOME_T3_DIS_EXT}/.pi/agent/settings.json"
printf '// adapter still on disk\n' > "${HOME_T3_DIS_EXT}/.pi/agent/extensions/pi-mcp-adapter.ts"
wf_assert_eq "T3.5 settings disabledExtensions returns 0 even when extensions/ file remains" "0" "$(wf_pi_mcp_available "$HOME_T3_DIS_EXT")"

HOME_T3_DIS_FLAG="${WF_TEST_TMP}/home-t3-dis-flag"
mkdir -p "${HOME_T3_DIS_FLAG}/.pi/agent/extensions"
cp "${FIXTURE_DIR}/mcp.json" "${HOME_T3_DIS_FLAG}/.pi/agent/mcp.json"
cp "${FIXTURE_DIR}/settings-disabled-flag.json" "${HOME_T3_DIS_FLAG}/.pi/agent/settings.json"
printf '// adapter still on disk\n' > "${HOME_T3_DIS_FLAG}/.pi/agent/extensions/pi-mcp-adapter.ts"
wf_assert_eq "T3.6 settings mcpAdapter=false returns 0 even when extensions/ file remains" "0" "$(wf_pi_mcp_available "$HOME_T3_DIS_FLAG")"

# extensions/ only (no disable in settings) -> 1
HOME_T3_EXT_ONLY="${WF_TEST_TMP}/home-t3-ext-only"
mkdir -p "${HOME_T3_EXT_ONLY}/.pi/agent/extensions"
cp "${FIXTURE_DIR}/mcp.json" "${HOME_T3_EXT_ONLY}/.pi/agent/mcp.json"
printf '// adapter installed\n' > "${HOME_T3_EXT_ONLY}/.pi/agent/extensions/pi-mcp-adapter.ts"
wf_assert_eq "T3.7 mcp.json + extensions/ adapter returns 1" "1" "$(wf_pi_mcp_available "$HOME_T3_EXT_ONLY")"

# mcp.json present but no adapter -> 0
HOME_T3_NO_ADAPTER="${WF_TEST_TMP}/home-t3-no-adapter"
mkdir -p "${HOME_T3_NO_ADAPTER}/.pi/agent"
cp "${FIXTURE_DIR}/mcp.json" "${HOME_T3_NO_ADAPTER}/.pi/agent/mcp.json"
cp "${FIXTURE_DIR}/settings-no-adapter.json" "${HOME_T3_NO_ADAPTER}/.pi/agent/settings.json"
wf_assert_eq "T3.8 mcp.json without adapter returns 0" "0" "$(wf_pi_mcp_available "$HOME_T3_NO_ADAPTER")"

# corrupt settings.json -> fail-closed 0
HOME_T3_CORRUPT="${WF_TEST_TMP}/home-t3-corrupt"
mkdir -p "${HOME_T3_CORRUPT}/.pi/agent/extensions"
cp "${FIXTURE_DIR}/mcp.json" "${HOME_T3_CORRUPT}/.pi/agent/mcp.json"
cp "${FIXTURE_DIR}/settings-corrupt.json" "${HOME_T3_CORRUPT}/.pi/agent/settings.json"
printf '// adapter on disk\n' > "${HOME_T3_CORRUPT}/.pi/agent/extensions/pi-mcp-adapter.ts"
wf_assert_eq "T3.9 corrupt settings.json fails closed (returns 0)" "0" "$(wf_pi_mcp_available "$HOME_T3_CORRUPT")"

# ============================================================
# T4: Degraded prefetch (C4) — role mapping, injection, error/timeout/missing-report, shell safety
# ============================================================
wf_assert_eq "T4.1 role map explorer->explorer" "explorer" "$(wf_pi_prefetch_map_role explorer)"
wf_assert_eq "T4.2 role map planner->planner" "planner" "$(wf_pi_prefetch_map_role planner)"
wf_assert_eq "T4.3 role map swarm->explorer" "explorer" "$(wf_pi_prefetch_map_role swarm)"
wf_assert_eq "T4.4 role map auditor->auditor" "auditor" "$(wf_pi_prefetch_map_role auditor)"
wf_assert_eq "T4.5 role map reviewer->auditor" "auditor" "$(wf_pi_prefetch_map_role reviewer)"

# Mock RAG harness + mock AC python for end-to-end prefetch execution
MOCK_RAG_ROOT="${WF_TEST_TMP}/mock-rag"
MOCK_RAG_DB="${WF_TEST_TMP}/mock-rag.sqlite"
MOCK_RAG_LOG="${WF_TEST_TMP}/mock-rag-calls.log"
mkdir -p "${MOCK_RAG_ROOT}/setup/rag-lib/teamwork"
printf '# stub\n' > "${MOCK_RAG_ROOT}/setup/rag-lib/rag_mcp.py"
printf '%s\n' \
  'import os, sys, time' \
  'log_path = os.environ.get("MOCK_RAG_CALL_LOG", "")' \
  'if log_path:' \
  '    with open(log_path, "a", encoding="utf-8") as f:' \
  '        f.write("RAG_DONT_WRITE_BYTECODE=" + str(int(bool(sys.flags.dont_write_bytecode))) + "\n")' \
  '        f.write("RAG_ARGV=" + " | ".join(sys.argv[1:]) + "\n")' \
  'if os.environ.get("MOCK_RAG_SLEEP"):' \
  '    time.sleep(float(os.environ["MOCK_RAG_SLEEP"]))' \
  'if os.environ.get("MOCK_RAG_FAIL") == "1":' \
  '    sys.stderr.write("simulated rag failure\n")' \
  '    sys.exit(17)' \
  'sys.stdout.write("{\"role\": \"" + (sys.argv[1] if len(sys.argv) > 1 else "") + "\", \"ok\": true, \"hits\": [\"doc-1\"]}\n")' \
  > "${MOCK_RAG_ROOT}/setup/rag-lib/teamwork/tw_adapter.py"

MOCK_AC_ROOT="${WF_TEST_TMP}/mock-ac"
MOCK_AC_PY="${WF_TEST_TMP}/mock-ac-venv/bin/python"
MOCK_AC_LOG="${WF_TEST_TMP}/mock-ac-calls.log"
mkdir -p "${MOCK_AC_ROOT}/src/agent_context" "$(dirname "$MOCK_AC_PY")"
printf '# stub\n' > "${MOCK_AC_ROOT}/src/agent_context/__init__.py"
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'if [ -n "${MOCK_AC_CALL_LOG:-}" ]; then' \
  '  printf "AC_ARGV=%s\n" "$*" >> "$MOCK_AC_CALL_LOG"' \
  'fi' \
  'if [ "${MOCK_AC_FAIL:-0}" = "1" ]; then' \
  '  printf "simulated ac failure\n" >&2' \
  '  exit 23' \
  'fi' \
  'printf '\''{"role":"ok","memory":"prefetched-ac-item"}\n'\''' \
  > "$MOCK_AC_PY"
chmod +x "$MOCK_AC_PY"

# T4.6: Planner with MCP unavailable prefetches both RAG & AC and preserves guidance
rm -f "$MOCK_RAG_LOG" "$MOCK_AC_LOG" "$PI_LOG" "$PI_PROMPT_OUT" "${OUT_DIR}/t4-plan.md"
rc=0
out=$(PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
  MOCK_PI_LOG="$PI_LOG" MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
  MOCK_RAG_CALL_LOG="$MOCK_RAG_LOG" MOCK_AC_CALL_LOG="$MOCK_AC_LOG" \
  WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
  WORKFLOW_AC_ROOT="$MOCK_AC_ROOT" WORKFLOW_AC_PYTHON="$MOCK_AC_PY" \
  "$DISPATCH" --role planner --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-plan.md" 2>&1) || rc=$?
wf_assert_rc "T4.6 pi planner degraded prefetch exits 0" 0 "$rc" "$out"
plan_prompt=$(cat "$PI_PROMPT_OUT")
wf_assert_contains "T4.7 planner preserves RAG guidance" "$plan_prompt" 'Read-Only RAG Context Guidance:'
wf_assert_contains "T4.8 planner injects prefetched RAG context" "$plan_prompt" 'Read-Only Prefetched RAG Context \(pi MCP unavailable\):'
wf_assert_contains "T4.9 planner includes RAG prefetch payload" "$plan_prompt" '"hits": \["doc-1"\]'
wf_assert_contains "T4.10 planner preserves AC guidance" "$plan_prompt" 'Read-Only Local Memory Context Guidance:'
wf_assert_contains "T4.11 planner injects prefetched AC context" "$plan_prompt" 'Read-Only Prefetched Local Memory Context \(pi MCP unavailable\):'
wf_assert_contains "T4.12 planner includes AC prefetch payload" "$plan_prompt" 'prefetched-ac-item'
wf_assert_contains "T4.13 planner RAG call used planner --db ... --text" "$(cat "$MOCK_RAG_LOG")" "RAG_ARGV=planner \| --db \| ${MOCK_RAG_DB} \| --text \|"
wf_assert_contains "T4.14 planner AC call used workflow planner --text" "$(cat "$MOCK_AC_LOG")" 'workflow planner --text'

# T4.15: Auditor/reviewer with MCP unavailable uses --report and NEVER --text
rm -f "$MOCK_RAG_LOG" "$MOCK_AC_LOG" "$PI_PROMPT_OUT" "${OUT_DIR}/t4-aud.md"
rc=0
out=$(PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
  MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
  MOCK_RAG_CALL_LOG="$MOCK_RAG_LOG" MOCK_AC_CALL_LOG="$MOCK_AC_LOG" \
  WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
  WORKFLOW_AC_ROOT="$MOCK_AC_ROOT" WORKFLOW_AC_PYTHON="$MOCK_AC_PY" \
  "$DISPATCH" --role reviewer --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-aud.md" 2>&1) || rc=$?
wf_assert_rc "T4.15 pi reviewer degraded prefetch exits 0" 0 "$rc" "$out"
rag_aud_call=$(cat "$MOCK_RAG_LOG")
ac_aud_call=$(cat "$MOCK_AC_LOG")
wf_assert_contains "T4.16 reviewer RAG call maps to auditor --report" "$rag_aud_call" "RAG_ARGV=auditor \| --db \| ${MOCK_RAG_DB} \| --report \| ${PROMPT_FILE}$"
wf_assert_not_contains "T4.17 reviewer RAG call NEVER passes --text" "$rag_aud_call" '(^|[|[:space:]])--text([|[:space:]]|$)'
wf_assert_contains "T4.18 reviewer AC call maps to workflow auditor --report" "$ac_aud_call" "workflow auditor --report ${PROMPT_FILE}"
wf_assert_not_contains "T4.19 reviewer AC call NEVER passes --text" "$ac_aud_call" '(^|[[:space:]])--text([[:space:]]|$)'

# T4.20: Auditor with missing report file skips prefetch and injects warning without aborting
rm -f "$MOCK_RAG_LOG" "$MOCK_AC_LOG" "$PI_PROMPT_OUT" "${OUT_DIR}/t4-norep.md"
rc=0
out=$(PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
  MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
  MOCK_RAG_CALL_LOG="$MOCK_RAG_LOG" MOCK_AC_CALL_LOG="$MOCK_AC_LOG" \
  WORKFLOW_PI_REPORT_FILE="" \
  WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
  WORKFLOW_AC_ROOT="$MOCK_AC_ROOT" WORKFLOW_AC_PYTHON="$MOCK_AC_PY" \
  "$DISPATCH" --role auditor --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-norep.md" 2>&1) || rc=$?
wf_assert_rc "T4.20 auditor without report file still exits 0" 0 "$rc" "$out"
norep_prompt=$(cat "$PI_PROMPT_OUT")
wf_assert_contains "T4.21 auditor without report injects RAG skip warning" "$norep_prompt" 'Warning: RAG prefetch skipped'
wf_assert_contains "T4.22 auditor without report injects AC skip warning" "$norep_prompt" 'Warning: Local memory prefetch skipped'
wf_assert_eq "T4.23 auditor without report does not invoke RAG script" "0" "$([ -e "$MOCK_RAG_LOG" ] && echo 1 || echo 0)"
wf_assert_eq "T4.24 auditor without report does not invoke AC script" "0" "$([ -e "$MOCK_AC_LOG" ] && echo 1 || echo 0)"

# T4.25: Prefetch failure injects failure summary and does NOT abort dispatch
rm -f "$PI_PROMPT_OUT" "${OUT_DIR}/t4-fail.md"
rc=0
out=$(PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
  MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
  MOCK_RAG_FAIL=1 MOCK_AC_FAIL=1 \
  WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
  WORKFLOW_AC_ROOT="$MOCK_AC_ROOT" WORKFLOW_AC_PYTHON="$MOCK_AC_PY" \
  "$DISPATCH" --role planner --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-fail.md" 2>&1) || rc=$?
wf_assert_rc "T4.25 prefetch failure does not abort dispatch (exit 0)" 0 "$rc" "$out"
fail_prompt=$(cat "$PI_PROMPT_OUT")
wf_assert_contains "T4.26 RAG failure block includes exit code & summary" "$fail_prompt" 'Warning: RAG prefetch failed \(exit=17\): simulated rag failure'
wf_assert_contains "T4.27 AC failure block includes exit code & summary" "$fail_prompt" 'Warning: Local memory prefetch failed \(exit=23\): simulated ac failure'

# T4.28: Prefetch timeout injects timeout block and does NOT abort dispatch
rm -f "$PI_PROMPT_OUT" "${OUT_DIR}/t4-timeout.md"
rc=0
out=$(PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
  MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
  MOCK_RAG_SLEEP=3 WORKFLOW_PI_PREFETCH_TIMEOUT=1 \
  WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
  "$DISPATCH" --role planner --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-timeout.md" 2>&1) || rc=$?
wf_assert_rc "T4.28 prefetch timeout does not abort dispatch (exit 0)" 0 "$rc" "$out"
wf_assert_contains "T4.29 timeout block reports exit=124" "$(cat "$PI_PROMPT_OUT")" 'Warning: RAG prefetch failed \(exit=124\):.*timed out'

# T4.30: Shell metacharacters in prompt are never executed during prefetch
rm -f "${WF_TEST_TMP}/pwned" "${WF_TEST_TMP}/pwned2" "$PI_PROMPT_OUT" "${OUT_DIR}/t4-inject.md"
rc=0
out=$(PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
  MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
  WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
  "$DISPATCH" --role planner --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_INJECT" --output "${OUT_DIR}/t4-inject.md" 2>&1) || rc=$?
wf_assert_rc "T4.30 shell metacharacter prompt exits 0" 0 "$rc" "$out"
wf_assert_eq 'T4.31 $(...) was not executed' "0" "$([ -e "${WF_TEST_TMP}/pwned" ] && echo 1 || echo 0)"
wf_assert_eq "T4.32 backticks were not executed" "0" "$([ -e "${WF_TEST_TMP}/pwned2" ] && echo 1 || echo 0)"

# T4.33: When pi MCP IS available, no prefetch is executed
rm -f "$MOCK_RAG_LOG" "$MOCK_AC_LOG" "$PI_PROMPT_OUT" "${OUT_DIR}/t4-mcp-ok.md"
rc=0
out=$(PATH="$MOCK_PATH" HOME="$HOME_T3_PKG" \
  MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
  MOCK_RAG_CALL_LOG="$MOCK_RAG_LOG" MOCK_AC_CALL_LOG="$MOCK_AC_LOG" \
  WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
  WORKFLOW_AC_ROOT="$MOCK_AC_ROOT" WORKFLOW_AC_PYTHON="$MOCK_AC_PY" \
  "$DISPATCH" --role planner --agent pi --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-mcp-ok.md" 2>&1) || rc=$?
wf_assert_rc "T4.33 pi with MCP available exits 0" 0 "$rc" "$out"
wf_assert_eq "T4.34 pi with MCP available skips RAG prefetch" "0" "$([ -e "$MOCK_RAG_LOG" ] && echo 1 || echo 0)"
wf_assert_eq "T4.35 pi with MCP available skips AC prefetch" "0" "$([ -e "$MOCK_AC_LOG" ] && echo 1 || echo 0)"
wf_assert_not_contains "T4.36 pi with MCP available omits prefetched block" "$(cat "$PI_PROMPT_OUT")" 'Read-Only Prefetched'

# T4.37-T4.49: C8 scratch isolation (never /tmp) & RAG -B bytecode suppression
rag_argv_raw=$(wf_pi_build_rag_prefetch_argv planner "$MOCK_RAG_ROOT" "$MOCK_RAG_DB" "check auth" "")
wf_assert_contains "T4.37 RAG prefetch argv includes -B flag" "$rag_argv_raw" '^-B$'

SCRATCH_CWD="${WF_TEST_TMP}/scratch-cwd"
RO_WORKDIR="${WF_TEST_TMP}/ro-workdir"
mkdir -p "$SCRATCH_CWD" "$RO_WORKDIR"
chmod 555 "$RO_WORKDIR"
rm -f "$MOCK_RAG_LOG" "$MOCK_AC_LOG" "$PI_PROMPT_OUT" "${OUT_DIR}/t4-scratch.md"
rc=0
out=$(
  cd "$SCRATCH_CWD"
  TMPDIR="/nonexistent-tmp-blocked" PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
    MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
    MOCK_RAG_CALL_LOG="$MOCK_RAG_LOG" MOCK_AC_CALL_LOG="$MOCK_AC_LOG" \
    WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
    WORKFLOW_AC_ROOT="$MOCK_AC_ROOT" WORKFLOW_AC_PYTHON="$MOCK_AC_PY" \
    "$DISPATCH" --role planner --agent pi --workdir "$RO_WORKDIR" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-scratch.md" 2>&1
) || rc=$?
chmod 755 "$RO_WORKDIR"
wf_assert_rc "T4.38 prefetch succeeds with TMPDIR=/nonexistent-tmp-blocked and readonly workdir" 0 "$rc" "$out"
wf_assert_contains "T4.39 RAG prefetch runtime enforces dont_write_bytecode=1" "$(cat "$MOCK_RAG_LOG" 2>/dev/null || true)" 'RAG_DONT_WRITE_BYTECODE=1'
wf_assert_eq "T4.40 RAG prefetch does not create __pycache__" "0" "$([ -d "${MOCK_RAG_ROOT}/setup/rag-lib/teamwork/__pycache__" ] && echo 1 || echo 0)"
scratch_prompt=$(cat "$PI_PROMPT_OUT")
wf_assert_contains "T4.41 blocked TMPDIR run still injects RAG prefetch" "$scratch_prompt" '"hits": \["doc-1"\]'
wf_assert_contains "T4.42 blocked TMPDIR run still injects AC prefetch" "$scratch_prompt" 'prefetched-ac-item'
wf_assert_eq "T4.43 newly created ./.scratch/pi-prefetch is cleaned up" "0" "$([ -e "${SCRATCH_CWD}/.scratch/pi-prefetch" ] && echo 1 || echo 0)"
wf_assert_eq "T4.44 newly created empty ./.scratch is cleaned up" "0" "$([ -e "${SCRATCH_CWD}/.scratch" ] && echo 1 || echo 0)"

# Pre-existing ./.scratch file is preserved while pi-prefetch temp dir is cleaned
mkdir -p "${SCRATCH_CWD}/.scratch"
printf 'keep\n' > "${SCRATCH_CWD}/.scratch/keep"
rm -f "$PI_PROMPT_OUT" "${OUT_DIR}/t4-scratch-keep.md"
rc=0
out=$(
  cd "$SCRATCH_CWD"
  TMPDIR="/nonexistent-tmp-blocked" PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
    MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
    WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
    WORKFLOW_AC_ROOT="$MOCK_AC_ROOT" WORKFLOW_AC_PYTHON="$MOCK_AC_PY" \
    "$DISPATCH" --role planner --agent pi --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-scratch-keep.md" 2>&1
) || rc=$?
wf_assert_rc "T4.45 prefetch succeeds with pre-existing ./.scratch" 0 "$rc" "$out"
wf_assert_eq "T4.46 pi-prefetch subdir is cleaned up when ./.scratch pre-existed" "0" "$([ -e "${SCRATCH_CWD}/.scratch/pi-prefetch" ] && echo 1 || echo 0)"
wf_assert_eq "T4.47 pre-existing ./.scratch/keep is preserved" "1" "$([ -f "${SCRATCH_CWD}/.scratch/keep" ] && echo 1 || echo 0)"

# WORKFLOW_SCRATCH_DIR override works when TMPDIR is blocked
CUSTOM_SCRATCH="${WF_TEST_TMP}/custom-scratch"
mkdir -p "$CUSTOM_SCRATCH"
rm -f "$PI_PROMPT_OUT" "${OUT_DIR}/t4-custom-scratch.md"
rc=0
out=$(
  TMPDIR="/nonexistent-tmp-blocked" WORKFLOW_SCRATCH_DIR="$CUSTOM_SCRATCH" \
    PATH="$MOCK_PATH" HOME="$HOME_T3_NONE" \
    MOCK_PI_PROMPT="$PI_PROMPT_OUT" \
    WORKFLOW_RAG_HARNESS_ROOT="$MOCK_RAG_ROOT" WORKFLOW_RAG_DB="$MOCK_RAG_DB" \
    WORKFLOW_AC_ROOT="$MOCK_AC_ROOT" WORKFLOW_AC_PYTHON="$MOCK_AC_PY" \
    "$DISPATCH" --role planner --agent pi --workdir "$GIT_WORK" \
    --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t4-custom-scratch.md" 2>&1
) || rc=$?
wf_assert_rc "T4.48 WORKFLOW_SCRATCH_DIR override succeeds with blocked TMPDIR" 0 "$rc" "$out"
wf_assert_eq "T4.49 WORKFLOW_SCRATCH_DIR/pi-prefetch is cleaned up" "0" "$([ -e "${CUSTOM_SCRATCH}/pi-prefetch" ] && echo 1 || echo 0)"

# ============================================================
# T5: Regression — claude / codex / agy dry-run unchanged
# ============================================================
rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role planner --agent claude --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t5-claude.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T5.1 claude dry-run regression passes" 0 "$rc" "$out"
wf_assert_not_contains "T5.2 claude dry-run omits pi-mcp line" "$out" '\[DRY-RUN\] pi-mcp:'

rc=0
out=$(PATH="$CLEAN_BIN" GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" \
  "$DISPATCH" --role auditor --agent codex --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t5-codex.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "T5.3 codex dry-run regression passes" 0 "$rc" "$out"

rc=0
out=$(PATH="$CLEAN_BIN" "$DISPATCH" --role auditor --agent agy --workdir "$GIT_WORK" \
  --prompt-file "$PROMPT_FILE" --output "${OUT_DIR}/t5-agy.md" 2>&1) || rc=$?
wf_assert_rc "T5.4 agy host-subtask regression exits 5" 5 "$rc" "$out"
wf_assert_not_contains "T5.5 agy host-subtask does not mention pi-subagents" "$out" 'pi-subagents'

wf_test_summary 115
