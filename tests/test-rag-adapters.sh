#!/usr/bin/env bash
# Automated test suite for M2 agent adapter RAG declarations and cli fallback (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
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

# --- 1. Built-in adapters: agy, claude, codex RAG declarations ---
assert_adapter_rag_decl() {
  local id="$1"
  local expected_mode="$2"
  local expected_relpath="$3"
  local expected_format="$4"
  local rc out

  rc=0
  out=$(wf_agent_rag_mode "$id" 2>&1) || rc=$?
  wf_assert_rc "${id}: wf_agent_rag_mode exit 0" 0 "$rc" "$out"
  wf_assert_eq "${id}: wf_agent_rag_mode value" "$expected_mode" "$out"

  rc=0
  out=$(wf_agent_mcp_config_relpath "$id" 2>&1) || rc=$?
  wf_assert_rc "${id}: wf_agent_mcp_config_relpath exit 0" 0 "$rc" "$out"
  wf_assert_eq "${id}: wf_agent_mcp_config_relpath value" "$expected_relpath" "$out"

  rc=0
  out=$(wf_agent_mcp_config_format "$id" 2>&1) || rc=$?
  wf_assert_rc "${id}: wf_agent_mcp_config_format exit 0" 0 "$rc" "$out"
  wf_assert_eq "${id}: wf_agent_mcp_config_format value" "$expected_format" "$out"
}

assert_adapter_rag_decl "agy" "mcp" ".gemini/config/mcp_config.json" "json"
assert_adapter_rag_decl "claude" "mcp" ".claude.json" "json"
assert_adapter_rag_decl "codex" "mcp" ".codex/config.toml" "toml"

# --- 2. wf_agent_list and built-in adapter loading ---
rc=0
agents_out=$(wf_agent_list 2>&1) || rc=$?
wf_assert_rc "wf_agent_list exit 0" 0 "$rc" "$agents_out"
wf_assert_contains "wf_agent_list includes agy" "$agents_out" '^agy$'
wf_assert_contains "wf_agent_list includes claude" "$agents_out" '^claude$'
wf_assert_contains "wf_agent_list includes codex" "$agents_out" '^codex$'

for id in agy claude codex; do
  rc=0
  wf_load_agent "$id" >/dev/null 2>&1 || rc=$?
  wf_assert_rc "wf_load_agent ${id} succeeds" 0 "$rc"
done

# --- 3. 6-function legacy adapter fallback in temp WORKFLOW_AGENTS_DIR ---
CUSTOM_AGENTS_DIR="${WF_TEST_TMP}/agents-legacy"
mkdir -p "$CUSTOM_AGENTS_DIR"

printf '%s\n' \
  '#!/usr/bin/env bash' \
  'agent_legacy6_label() { printf "%s\n" "Legacy 6"; }' \
  'agent_legacy6_skills_subdir() { printf "%s\n" ".legacy6/skills"; }' \
  'agent_legacy6_cli_bin() { printf "%s\n" "legacy6"; }' \
  'agent_legacy6_readonly_cli() { printf "%s\n" "yes"; }' \
  'agent_legacy6_readonly_argv() { printf "%s\n" "legacy6"; }' \
  'agent_legacy6_tier_model() { return 0; }' \
  > "${CUSTOM_AGENTS_DIR}/legacy6.sh"

printf '%s\n' \
  '#!/usr/bin/env bash' \
  'agent_broken5_label() { printf "%s\n" "Broken 5"; }' \
  'agent_broken5_skills_subdir() { printf "%s\n" ".broken5/skills"; }' \
  'agent_broken5_cli_bin() { printf "%s\n" "broken5"; }' \
  'agent_broken5_readonly_cli() { printf "%s\n" "yes"; }' \
  'agent_broken5_readonly_argv() { printf "%s\n" "broken5"; }' \
  > "${CUSTOM_AGENTS_DIR}/broken5.sh"

WORKFLOW_AGENTS_DIR="$CUSTOM_AGENTS_DIR"
export WORKFLOW_AGENTS_DIR

rc=0
wf_load_agent legacy6 >/dev/null 2>&1 || rc=$?
wf_assert_rc "wf_load_agent accepts 6-function adapter" 0 "$rc"

rc=0
wf_load_agent broken5 >/dev/null 2>&1 || rc=$?
wf_assert_rc_nonzero "wf_load_agent rejects 5-function adapter missing tier_model" "$rc"

assert_adapter_rag_decl "legacy6" "cli" "" ""

rc=0
custom_list=$(wf_agent_list 2>&1) || rc=$?
wf_assert_rc "wf_agent_list with temp WORKFLOW_AGENTS_DIR exit 0" 0 "$rc" "$custom_list"
wf_assert_contains "wf_agent_list includes legacy6" "$custom_list" '^legacy6$'
wf_assert_not_contains "wf_agent_list excludes broken5" "$custom_list" '^broken5$'

unset WORKFLOW_AGENTS_DIR

wf_test_summary 36
