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

# --- 8. agent-context (ac_*) config write, validate, get, and byte compatibility ---
ac_root="${WF_TEST_TMP}/ac-repo"
ac_python="${WF_TEST_TMP}/ac-venv/bin/python"
ac_config_dir="${WF_TEST_TMP}/ac-cfg"
ac_local_config="${WF_TEST_TMP}/ac-local/config.toml"
cfg_ac_compat_a="${WF_TEST_TMP}/ac-compat-a.conf"
cfg_ac_compat_b="${WF_TEST_TMP}/ac-compat-b.conf"
cfg_ac_only="${WF_TEST_TMP}/ac-only.conf"
cfg_ac_all="${WF_TEST_TMP}/ac-all.conf"

wf_cfg_write "$cfg_ac_compat_a" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "teamwork-workflow,git-branch-workflow"
wf_cfg_write_rag_ac "$cfg_ac_compat_b" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "" "teamwork-workflow,git-branch-workflow" "" "" "" "" "" ""
rc=0
cmp -s "$cfg_ac_compat_a" "$cfg_ac_compat_b" || rc=$?
wf_assert_rc "T8a wf_cfg_write 7-arg matches wf_cfg_write_rag_ac with empty rag and ac byte-for-byte" 0 "$rc"

wf_cfg_write_rag "$cfg_ac_compat_a" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db"
wf_cfg_write_rag_ac "$cfg_ac_compat_b" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" "" "" "" ""
rc=0
cmp -s "$cfg_ac_compat_a" "$cfg_ac_compat_b" || rc=$?
wf_assert_rc "T8b wf_cfg_write_rag matches wf_cfg_write_rag_ac with empty ac byte-for-byte" 0 "$rc"

rc=0
out=$(wf_cfg_write_rag_ac "$cfg_ac_compat_b" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" 2>&1) || rc=$?
wf_assert_rc "T8c wf_cfg_write_rag_ac rejects wrong arg count (exit 1)" 1 "$rc" "$out"

rc=0
out=$(wf_cfg_write_rag_ac "$cfg_ac_all" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config" 2>&1) || rc=$?
wf_assert_rc "T8d write config with all four ac_* keys" 0 "$rc" "$out"

rc=0
out=$(wf_cfg_validate "$cfg_ac_all" 2>&1) || rc=$?
wf_assert_rc "T8e validate config with all four ac_* keys" 0 "$rc" "$out"

wf_assert_eq "T8f get ac_root" "$ac_root" "$(wf_cfg_get "$cfg_ac_all" ac_root)"
wf_assert_eq "T8g get ac_python" "$ac_python" "$(wf_cfg_get "$cfg_ac_all" ac_python)"
wf_assert_eq "T8h get ac_config_dir" "$ac_config_dir" "$(wf_cfg_get "$cfg_ac_all" ac_config_dir)"
wf_assert_eq "T8i get ac_local_config" "$ac_local_config" "$(wf_cfg_get "$cfg_ac_all" ac_local_config)"

db_line=$(grep -n '^rag_db_path=' "$cfg_ac_all" | cut -d: -f1)
ac_root_line=$(grep -n '^ac_root=' "$cfg_ac_all" | cut -d: -f1)
ac_py_line=$(grep -n '^ac_python=' "$cfg_ac_all" | cut -d: -f1)
ac_cfg_line=$(grep -n '^ac_config_dir=' "$cfg_ac_all" | cut -d: -f1)
ac_loc_line=$(grep -n '^ac_local_config=' "$cfg_ac_all" | cut -d: -f1)
wf_assert_eq "T8j ac_* keys follow rag_db_path in expected order" "1" "$([ "$db_line" -lt "$ac_root_line" ] && [ "$ac_root_line" -lt "$ac_py_line" ] && [ "$ac_py_line" -lt "$ac_cfg_line" ] && [ "$ac_cfg_line" -lt "$ac_loc_line" ] && echo 1 || echo 0)"

rc=0
out=$(wf_cfg_write_rag_ac "$cfg_ac_only" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "" "teamwork-workflow" "" "" "$ac_root" "" "" "" 2>&1) || rc=$?
wf_assert_rc "T8k write config with ac_root only" 0 "$rc" "$out"

rc=0
out=$(wf_cfg_validate "$cfg_ac_only" 2>&1) || rc=$?
wf_assert_rc "T8l validate config with ac_root only" 0 "$rc" "$out"
wf_assert_eq "T8m get ac_root from ac_root-only config" "$ac_root" "$(wf_cfg_get "$cfg_ac_only" ac_root)"

ac_rc=0
wf_cfg_get "$cfg_ac_only" ac_python >/dev/null 2>&1 || ac_rc=$?
wf_assert_rc_nonzero "T8n omitted ac_python returns non-zero on get" "$ac_rc" ""

ac_rc=0
wf_cfg_get "$cfg_ac_only" ac_config_dir >/dev/null 2>&1 || ac_rc=$?
wf_assert_rc_nonzero "T8o omitted ac_config_dir returns non-zero on get" "$ac_rc" ""

ac_rc=0
wf_cfg_get "$cfg_ac_only" ac_local_config >/dev/null 2>&1 || ac_rc=$?
wf_assert_rc_nonzero "T8p omitted ac_local_config returns non-zero on get" "$ac_rc" ""

# --- 9. Reject unsafe ac_* values, forbidden keywords, and missing ac_root ---
assert_bad_rag_cfg "T9a relative ac_root" "ac_root=relative/ac"
assert_bad_rag_cfg "T9b leading dash ac_root" "ac_root=-bad/ac"
assert_bad_rag_cfg "T9c relative ac_python" "ac_root=${ac_root}"$'\n'"ac_python=relative/python"
assert_bad_rag_cfg "T9d dollar sign in ac_root" 'ac_root=/tmp/$HOME/ac'
assert_bad_rag_cfg "T9e backtick in ac_python" "ac_root=${ac_root}"$'\n''ac_python=/tmp/`id`/python'
assert_bad_rag_cfg "T9f double-quote in ac_config_dir" "ac_root=${ac_root}"$'\n''ac_config_dir=/tmp/bad"cfg'
assert_bad_rag_cfg "T9g single-quote in ac_local_config" "ac_root=${ac_root}"$'\n'"ac_local_config=/tmp/bad'local"
assert_bad_rag_cfg "T9h backslash in ac_root" 'ac_root=/tmp/bad\ac'
assert_bad_rag_cfg "T9i control char (tab) in ac_python" "ac_root=${ac_root}"$'\n'"ac_python=/tmp/bad"$'\t'"python"
assert_bad_rag_cfg "T9j forbidden keyword rebuild in ac_root" "ac_root=/tmp/rebuild/ac"
assert_bad_rag_cfg "T9k forbidden keyword reconcile in ac_python" "ac_root=${ac_root}"$'\n'"ac_python=/tmp/reconcile/python"
assert_bad_rag_cfg "T9l forbidden keyword index in ac_config_dir" "ac_root=${ac_root}"$'\n'"ac_config_dir=/tmp/ac-index/cfg"
assert_bad_rag_cfg "T9m forbidden keyword worker in ac_local_config" "ac_root=${ac_root}"$'\n'"ac_local_config=/tmp/worker/local.toml"
assert_bad_rag_cfg "T9n ac_python without ac_root" "ac_python=${ac_python}"
assert_bad_rag_cfg "T9o ac_config_dir without ac_root" "ac_config_dir=${ac_config_dir}"
assert_bad_rag_cfg "T9p ac_local_config without ac_root" "ac_local_config=${ac_local_config}"

rc=0
out=$(wf_cfg_write_rag_ac "$cfg_ac_all" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" "/tmp/bad-index/ac" "$ac_python" "$ac_config_dir" "$ac_local_config" 2>&1) || rc=$?
wf_assert_rc "T9q wf_cfg_write_rag_ac rejects forbidden keyword index (exit 2)" 2 "$rc" "$out"
wf_assert_eq "T9r failed ac write preserves previous ac_root" "$ac_root" "$(wf_cfg_get "$cfg_ac_all" ac_root)"

rc=0
out=$(wf_cfg_write_rag_ac "$cfg_ac_all" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" "" "$ac_python" "" "" 2>&1) || rc=$?
wf_assert_rc "T9s wf_cfg_write_rag_ac rejects ac_python without ac_root (exit 2)" 2 "$rc" "$out"

# --- 10. wf_format_cfg_content_ac and wf_config_state_ac ---
fmt_rag_9=$(wf_format_cfg_content "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db")
fmt_ac_13_empty=$(wf_format_cfg_content_ac "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" "" "" "" "")
wf_assert_eq "T10a wf_format_cfg_content 9-arg equals wf_format_cfg_content_ac with empty ac" "$fmt_rag_9" "$fmt_ac_13_empty"

fmt_ac_file="${WF_TEST_TMP}/fmt-ac-empty.conf"
wf_format_cfg_content_ac "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" "" "" "" "" > "$fmt_ac_file"
rc=0
cmp -s "$fmt_ac_file" "$cfg_rag_both" || rc=$?
wf_assert_rc "T10b wf_format_cfg_content_ac with empty ac matches cfg_rag_both byte-for-byte" 0 "$rc"

wf_assert_eq "T10c wf_config_state_ac ok with all four ac_* keys" "ok" \
  "$(wf_config_state_ac "$cfg_ac_all" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config")"

wf_assert_eq "T10d wf_config_state_ac ok with ac_root only" "ok" \
  "$(wf_config_state_ac "$cfg_ac_only" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "" "teamwork-workflow" "" "" "$ac_root" "" "" "")"

wf_assert_eq "T10e wf_config_state 10-arg ok without ac" "ok" \
  "$(wf_config_state "$cfg_rag_both" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db")"

wf_assert_eq "T10f wf_config_state conflict-file when expected ac off but file has ac" "conflict-file" \
  "$(wf_config_state "$cfg_ac_all" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db")"

wf_assert_eq "T10g wf_config_state_ac conflict-file when expected ac on but file has no ac" "conflict-file" \
  "$(wf_config_state_ac "$cfg_rag_both" "$REPO_ROOT" "claude,codex" "claude" "claude" "codex" "codex" "teamwork-workflow" "$rag_root" "$rag_db" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config")"

wf_assert_eq "T10h wf_config_state_ac missing for nonexistent path" "missing" \
  "$(wf_config_state_ac "${WF_TEST_TMP}/nonexistent-ac.conf" "$REPO_ROOT" "claude" "claude" "claude" "claude" "" "teamwork-workflow" "" "" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config")"

wf_test_summary 128
