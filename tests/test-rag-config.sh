#!/usr/bin/env bash
# Automated test suite for M1 RAG config, harness checks, adapter fallbacks, and i18n keys (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
INSTALLER_LIB="${REPO_ROOT}/lib/installer-lib.sh"
I18N_LIB="${REPO_ROOT}/lib/i18n.sh"
LOCALE_EN="${REPO_ROOT}/locales/en.sh"
LOCALE_ZH_TW="${REPO_ROOT}/locales/zh-TW.sh"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"
# shellcheck source=../lib/installer-lib.sh
source "$INSTALLER_LIB"
# shellcheck source=../lib/i18n.sh
source "$I18N_LIB"

# --- 1. Byte-for-byte compatibility between wf_cfg_write and wf_cfg_write_rag ---
cfg_a="${WF_TEST_TMP}/compat-a.conf"
cfg_b="${WF_TEST_TMP}/compat-b.conf"

wf_cfg_write "$cfg_a" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "teamwork-workflow,git-branch-workflow"
wf_cfg_write_rag "$cfg_b" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "" "teamwork-workflow,git-branch-workflow" "" ""
rc=0
cmp -s "$cfg_a" "$cfg_b" || rc=$?
wf_assert_rc "T1a wf_cfg_write 7-arg matches wf_cfg_write_rag with empty rag byte-for-byte" 0 "$rc"

wf_cfg_write "$cfg_a" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "claude" "teamwork-workflow"
wf_cfg_write_rag "$cfg_b" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "claude" "teamwork-workflow" "" ""
rc=0
cmp -s "$cfg_a" "$cfg_b" || rc=$?
wf_assert_rc "T1b wf_cfg_write 8-arg matches wf_cfg_write_rag with empty rag byte-for-byte" 0 "$rc"

# --- 2. Valid rag_harness_root (alone) and rag_harness_root + rag_db_path ---
rag_root="${WF_TEST_TMP}/ai-harness"
rag_db="${WF_TEST_TMP}/rag-store/index.db"
cfg_rag_only="${WF_TEST_TMP}/rag-only.conf"
cfg_rag_both="${WF_TEST_TMP}/rag-both.conf"

rc=0
out=$(wf_cfg_write_rag "$cfg_rag_only" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "" "teamwork-workflow" "$rag_root" "" 2>&1) || rc=$?
wf_assert_rc "T2a write config with rag_harness_root only" 0 "$rc" "$out"

rc=0
out=$(wf_cfg_validate "$cfg_rag_only" 2>&1) || rc=$?
wf_assert_rc "T2b validate config with rag_harness_root only" 0 "$rc" "$out"
wf_assert_eq "T2c get rag_harness_root" "$rag_root" "$(wf_cfg_get "$cfg_rag_only" rag_harness_root)"

db_rc=0
wf_cfg_get "$cfg_rag_only" rag_db_path >/dev/null 2>&1 || db_rc=$?
wf_assert_rc_nonzero "T2d omitted rag_db_path returns non-zero on get" "$db_rc" ""

rc=0
out=$(wf_cfg_write_rag "$cfg_rag_both" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" 2>&1) || rc=$?
wf_assert_rc "T2e write config with rag_harness_root and rag_db_path" 0 "$rc" "$out"

rc=0
out=$(wf_cfg_validate "$cfg_rag_both" 2>&1) || rc=$?
wf_assert_rc "T2f validate config with both rag keys" 0 "$rc" "$out"
wf_assert_eq "T2g get rag_harness_root" "$rag_root" "$(wf_cfg_get "$cfg_rag_both" rag_harness_root)"
wf_assert_eq "T2h get rag_db_path" "$rag_db" "$(wf_cfg_get "$cfg_rag_both" rag_db_path)"

skills_line=$(grep -n '^skills=' "$cfg_rag_both" | cut -d: -f1)
root_line=$(grep -n '^rag_harness_root=' "$cfg_rag_both" | cut -d: -f1)
db_line=$(grep -n '^rag_db_path=' "$cfg_rag_both" | cut -d: -f1)
wf_assert_eq "T2i rag_harness_root follows skills and precedes rag_db_path" "1" "$([ "$skills_line" -lt "$root_line" ] && [ "$root_line" -lt "$db_line" ] && echo 1 || echo 0)"

# --- 3. Reject unsafe rag values and missing root when db is set ---
assert_bad_rag_cfg() {
  local label="$1"
  local extra_lines="$2"
  local bad_file="${WF_TEST_TMP}/bad-rag.conf"
  local rc=0 out=""

  printf 'version=1\nrepo_root=%s\nagents=claude\nrole.host=claude\nrole.planner=claude\nrole.auditor=claude\nskills=teamwork-workflow\n%s\n' \
    "$REPO_ROOT" "$extra_lines" > "$bad_file"
  out=$(wf_cfg_validate "$bad_file" 2>&1) || rc=$?
  wf_assert_rc "$label (exit 2)" 2 "$rc" "$out"
}

assert_bad_rag_cfg "T3a relative rag_harness_root" "rag_harness_root=relative/harness"
assert_bad_rag_cfg "T3b relative rag_db_path" "rag_harness_root=${rag_root}"$'\n'"rag_db_path=relative/db.sqlite"
assert_bad_rag_cfg "T3c double-quote in rag_harness_root" 'rag_harness_root=/tmp/bad"dir'
assert_bad_rag_cfg "T3d backslash in rag_db_path" "rag_harness_root=${rag_root}"$'\n''rag_db_path=/tmp/bad\db.sqlite'
assert_bad_rag_cfg "T3e dollar sign in rag_harness_root" 'rag_harness_root=/tmp/$HOME/harness'
assert_bad_rag_cfg "T3f control char (tab) in rag_db_path" "rag_harness_root=${rag_root}"$'\n'"rag_db_path=/tmp/bad"$'\t'"db.sqlite"
assert_bad_rag_cfg "T3g rag_db_path without rag_harness_root" "rag_db_path=${rag_db}"

# wf_cfg_write_rag rejects unsafe values and preserves existing valid file
rc=0
out=$(wf_cfg_write_rag "$cfg_rag_both" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" 'relative/path' "$rag_db" 2>&1) || rc=$?
wf_assert_rc "T3h wf_cfg_write_rag rejects relative rag_root (exit 2)" 2 "$rc" "$out"
wf_assert_eq "T3i failed write preserves previous rag_harness_root" "$rag_root" "$(wf_cfg_get "$cfg_rag_both" rag_harness_root)"

rc=0
out=$(wf_cfg_write_rag "$cfg_rag_both" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "" "$rag_db" 2>&1) || rc=$?
wf_assert_rc "T3j wf_cfg_write_rag rejects rag_db without rag_root (exit 2)" 2 "$rc" "$out"

# --- 4. wf_format_cfg_content and wf_config_state with rag ---
fmt_no_rag=$(wf_format_cfg_content "$REPO_ROOT" "claude" "claude" "claude" "claude" "" "teamwork-workflow")
fmt_empty_rag=$(wf_format_cfg_content "$REPO_ROOT" "claude" "claude" "claude" "claude" "" "teamwork-workflow" "" "")
wf_assert_eq "T4a wf_format_cfg_content 7-arg equals 9-arg with empty rag" "$fmt_no_rag" "$fmt_empty_rag"

wf_assert_eq "T4b wf_config_state ok without rag" "ok" \
  "$(wf_config_state "$cfg_a" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "claude" "teamwork-workflow")"

wf_assert_eq "T4c wf_config_state ok with rag_root only" "ok" \
  "$(wf_config_state "$cfg_rag_only" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "" "teamwork-workflow" "$rag_root" "")"

wf_assert_eq "T4d wf_config_state ok with rag_root and rag_db" "ok" \
  "$(wf_config_state "$cfg_rag_both" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db")"

wf_assert_eq "T4e wf_config_state conflict-file when expected rag off but file has rag" "conflict-file" \
  "$(wf_config_state "$cfg_rag_both" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow")"

wf_assert_eq "T4f wf_config_state conflict-file when expected rag on but file has no rag" "conflict-file" \
  "$(wf_config_state "$cfg_a" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "claude" "teamwork-workflow" "$rag_root" "$rag_db")"

wf_assert_eq "T4g wf_config_state missing for nonexistent path" "missing" \
  "$(wf_config_state "${WF_TEST_TMP}/nonexistent-rag.conf" "$REPO_ROOT" "claude" "claude" "claude" "claude" "" "teamwork-workflow" "$rag_root" "$rag_db")"

# --- 5. wf_rag_harness_ok positive and negative cases ---
rc=0
wf_rag_harness_ok "" || rc=$?
wf_assert_rc_nonzero "T5a wf_rag_harness_ok rejects empty root" "$rc"

rc=0
wf_rag_harness_ok "${WF_TEST_TMP}/does-not-exist" || rc=$?
wf_assert_rc_nonzero "T5b wf_rag_harness_ok rejects missing directory" "$rc"

partial_harness="${WF_TEST_TMP}/partial-harness"
mkdir -p "${partial_harness}/setup/rag-lib/teamwork"
: > "${partial_harness}/setup/rag-lib/rag_mcp.py"
rc=0
wf_rag_harness_ok "$partial_harness" || rc=$?
wf_assert_rc_nonzero "T5c wf_rag_harness_ok rejects missing tw_adapter.py" "$rc"

partial_harness2="${WF_TEST_TMP}/partial-harness2"
mkdir -p "${partial_harness2}/setup/rag-lib/teamwork"
: > "${partial_harness2}/setup/rag-lib/teamwork/tw_adapter.py"
rc=0
wf_rag_harness_ok "$partial_harness2" || rc=$?
wf_assert_rc_nonzero "T5d wf_rag_harness_ok rejects missing rag_mcp.py" "$rc"

dir_instead_of_file="${WF_TEST_TMP}/dir-harness"
mkdir -p "${dir_instead_of_file}/setup/rag-lib/rag_mcp.py" "${dir_instead_of_file}/setup/rag-lib/teamwork"
: > "${dir_instead_of_file}/setup/rag-lib/teamwork/tw_adapter.py"
rc=0
wf_rag_harness_ok "$dir_instead_of_file" || rc=$?
wf_assert_rc_nonzero "T5e wf_rag_harness_ok rejects directory instead of regular file" "$rc"

good_harness="${WF_TEST_TMP}/good-harness"
mkdir -p "${good_harness}/setup/rag-lib/teamwork"
: > "${good_harness}/setup/rag-lib/rag_mcp.py"
: > "${good_harness}/setup/rag-lib/teamwork/tw_adapter.py"
rc=0
wf_rag_harness_ok "$good_harness" || rc=$?
wf_assert_rc "T5f wf_rag_harness_ok accepts valid harness root" 0 "$rc"

rc=0
wf_rag_harness_ok "${good_harness}/" || rc=$?
wf_assert_rc "T5g wf_rag_harness_ok accepts valid harness root with trailing slash" 0 "$rc"

# --- 6. Adapter RAG wrapper fallbacks and overrides ---
custom_agents="${WF_TEST_TMP}/custom-agents"
mkdir -p "$custom_agents"
printf '%s\n' \
  'agent_minimal6_label() { printf "%s\n" "Minimal6"; }' \
  'agent_minimal6_skills_subdir() { printf "%s\n" ".min6/skills"; }' \
  'agent_minimal6_cli_bin() { printf "%s\n" "min6"; }' \
  'agent_minimal6_readonly_cli() { printf "%s\n" "yes"; }' \
  'agent_minimal6_readonly_argv() { printf "%s\n" "min6"; }' \
  'agent_minimal6_tier_model() { printf "%s\n" ""; }' \
  > "${custom_agents}/minimal6.sh"

printf '%s\n' \
  'agent_mcpagent_label() { printf "%s\n" "McpAgent"; }' \
  'agent_mcpagent_skills_subdir() { printf "%s\n" ".mcp/skills"; }' \
  'agent_mcpagent_cli_bin() { printf "%s\n" "mcpagent"; }' \
  'agent_mcpagent_readonly_cli() { printf "%s\n" "yes"; }' \
  'agent_mcpagent_readonly_argv() { printf "%s\n" "mcpagent"; }' \
  'agent_mcpagent_tier_model() { printf "%s\n" ""; }' \
  'agent_mcpagent_rag_mode() { printf "%s\n" "mcp"; }' \
  'agent_mcpagent_mcp_config_relpath() { printf "%s\n" ".mcp/config.json"; }' \
  'agent_mcpagent_mcp_config_format() { printf "%s\n" "json"; }' \
  > "${custom_agents}/mcpagent.sh"

WORKFLOW_AGENTS_DIR="$custom_agents"
export WORKFLOW_AGENTS_DIR

rc=0
wf_load_agent minimal6 >/dev/null 2>&1 || rc=$?
wf_assert_rc "T6a wf_load_agent still succeeds for 6-function adapter" 0 "$rc"

rc=0
out=$(wf_agent_rag_mode minimal6 2>&1) || rc=$?
wf_assert_rc "T6b wf_agent_rag_mode fallback exit 0" 0 "$rc" "$out"
wf_assert_eq "T6c wf_agent_rag_mode fallback returns cli" "cli" "$out"

rc=0
out=$(wf_agent_mcp_config_relpath minimal6 2>&1) || rc=$?
wf_assert_rc "T6d wf_agent_mcp_config_relpath fallback exit 0" 0 "$rc" "$out"
wf_assert_eq "T6e wf_agent_mcp_config_relpath fallback returns empty" "" "$out"

rc=0
out=$(wf_agent_mcp_config_format minimal6 2>&1) || rc=$?
wf_assert_rc "T6f wf_agent_mcp_config_format fallback exit 0" 0 "$rc" "$out"
wf_assert_eq "T6g wf_agent_mcp_config_format fallback returns empty" "" "$out"

wf_assert_eq "T6h wf_agent_rag_mode returns declared mcp" "mcp" "$(wf_agent_rag_mode mcpagent)"
wf_assert_eq "T6i wf_agent_mcp_config_relpath returns declared relpath" ".mcp/config.json" "$(wf_agent_mcp_config_relpath mcpagent)"
wf_assert_eq "T6j wf_agent_mcp_config_format returns declared format" "json" "$(wf_agent_mcp_config_format mcpagent)"

rc=0
wf_agent_rag_mode nonexistent >/dev/null 2>&1 || rc=$?
wf_assert_rc_nonzero "T6k wf_agent_rag_mode rejects unknown agent" "$rc"

unset WORKFLOW_AGENTS_DIR

# --- 7. Locale en and zh-TW key set parity and M1 keys ---
en_keys="${WF_TEST_TMP}/en.keys"
zh_keys="${WF_TEST_TMP}/zh.keys"
sed -n 's/^[[:space:]]*\([a-zA-Z0-9_.]*\)) printf.*/\1/p' "$LOCALE_EN" | LC_ALL=C sort > "$en_keys"
sed -n 's/^[[:space:]]*\([a-zA-Z0-9_.]*\)) printf.*/\1/p' "$LOCALE_ZH_TW" | LC_ALL=C sort > "$zh_keys"

rc=0
diff_out=$(diff -u "$en_keys" "$zh_keys" 2>&1) || rc=$?
wf_assert_rc "T7a en and zh-TW have identical key sets" 0 "$rc" "$diff_out"

m1_keys=(
  install.usage.opt_with_rag
  install.usage.opt_rag_db
  install.usage.opt_rag_repo_url
  install.prompt.enable_rag
  install.prompt.rag_root
  install.prompt.rag_db
  install.rag.cloning
  install.rag.clone_dry_run
  install.rag.clone_failed
  install.rag.harness_missing
  install.rag.cli_fallback
  install.rag.status_header
  dispatch.usage.opt_rag_db
  dispatch.usage.opt_rag_harness_root
  dispatch.rag.missing_harness_warn
  planner.usage.opt_rag_db
  planner.usage.opt_rag_harness_root
  auditor.usage.opt_rag_db
  auditor.usage.opt_rag_harness_root
)

for k in "${m1_keys[@]}"; do
  out_en=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG=en /bin/bash -c "source \"${I18N_LIB}\" && wf_msg \"${k}\" a b" 2>&1)
  wf_assert_ne "T7b en resolves ${k}" "$k" "$out_en"
  out_zh=$(env -u LC_ALL -u LC_MESSAGES -u LANG WORKFLOW_LANG=zh-TW /bin/bash -c "source \"${I18N_LIB}\" && wf_msg \"${k}\" a b" 2>&1)
  wf_assert_ne "T7c zh-TW resolves ${k}" "$k" "$out_zh"
done

wf_test_summary 85
