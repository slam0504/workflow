#!/usr/bin/env bash
# Automated test suite for lib/workflow-common.sh and agents.d/*.sh (Bash 3.2 compatible)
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

# --- 1. wf_repo_root & symlink resolution ---
actual_root=$(wf_repo_root)
wf_assert_eq "T1a wf_repo_root resolves physical repo root" "$REPO_ROOT" "$actual_root"

sym_root="${WF_TEST_TMP}/repo-link"
wf_test_dir_link "$REPO_ROOT" "$sym_root"
actual_sym_root=$(wf_repo_root "$sym_root")
wf_assert_eq "T1b wf_repo_root resolves symlinked directory" "$REPO_ROOT" "$actual_sym_root"

# --- 2. wf_config_path overrides ---
default_cfg=$(wf_config_path)
wf_assert_eq "T2a default config path uses isolated HOME" "${HOME}/.config/workflow/roles.conf" "$default_cfg"

WORKFLOW_HOME="${WF_TEST_TMP}/wf-home"
export WORKFLOW_HOME
wf_home_cfg=$(wf_config_path)
wf_assert_eq "T2b WORKFLOW_HOME overrides HOME in wf_config_path" "${WORKFLOW_HOME}/.config/workflow/roles.conf" "$wf_home_cfg"

XDG_CONFIG_HOME="${WF_TEST_TMP}/xdg-cfg"
export XDG_CONFIG_HOME
xdg_cfg=$(wf_config_path)
wf_assert_eq "T2c XDG_CONFIG_HOME overrides default config dir" "${XDG_CONFIG_HOME}/workflow/roles.conf" "$xdg_cfg"

WORKFLOW_CONFIG="${WF_TEST_TMP}/env-roles.conf"
export WORKFLOW_CONFIG
env_cfg=$(wf_config_path)
wf_assert_eq "T2d WORKFLOW_CONFIG overrides XDG_CONFIG_HOME and WORKFLOW_HOME" "$WORKFLOW_CONFIG" "$env_cfg"

override_cfg=$(wf_config_path "${WF_TEST_TMP}/arg-roles.conf")
wf_assert_eq "T2e explicit arg overrides WORKFLOW_CONFIG" "${WF_TEST_TMP}/arg-roles.conf" "$override_cfg"

unset WORKFLOW_HOME XDG_CONFIG_HOME WORKFLOW_CONFIG

# --- 3. Default assignment for all 7 agent combinations ---
check_assignment() {
  local label="$1"
  local agents_csv="$2"
  local exp_host="$3"
  local exp_planner="$4"
  local exp_auditor="$5"
  local out got_host got_planner got_auditor

  out=$(wf_default_assignment "$agents_csv")
  got_host=$(printf '%s\n' "$out" | sed -n 's/^host=//p')
  got_planner=$(printf '%s\n' "$out" | sed -n 's/^planner=//p')
  got_auditor=$(printf '%s\n' "$out" | sed -n 's/^auditor=//p')

  wf_assert_eq "${label} (host)" "$exp_host" "$got_host"
  wf_assert_eq "${label} (planner)" "$exp_planner" "$got_planner"
  wf_assert_eq "${label} (auditor)" "$exp_auditor" "$got_auditor"
}

check_assignment "T3a 3-agent agy+claude+codex" "agy,claude,codex" "agy" "claude" "codex"
check_assignment "T3b 3-agent permutation codex+claude+agy" "codex,claude,agy" "agy" "claude" "codex"
check_assignment "T3c 2-agent claude+codex" "claude,codex" "claude" "claude" "codex"
check_assignment "T3d 2-agent agy+codex" "agy,codex" "agy" "agy" "codex"
check_assignment "T3e 2-agent agy+claude" "agy,claude" "agy" "agy" "claude"
check_assignment "T3f 1-agent claude" "claude" "claude" "claude" "claude"
check_assignment "T3g 1-agent codex" "codex" "codex" "codex" "codex"
check_assignment "T3h 1-agent agy" "agy" "agy" "agy" "agy"

rc=0
out=$(wf_default_assignment "mystery" 2>&1) || rc=$?
wf_assert_rc_nonzero "T3i wf_default_assignment rejects unknown single agent" "$rc" "$out"
wf_assert_not_contains "T3j wf_default_assignment mystery does not emit host=" "$out" "host="

rc=0
out=$(wf_default_assignment "claude,mystery" 2>&1) || rc=$?
wf_assert_rc_nonzero "T3k wf_default_assignment rejects unknown agent in list" "$rc" "$out"
wf_assert_not_contains "T3l wf_default_assignment claude,mystery does not emit host=" "$out" "host="

# --- 4. Config write (atomic + injection protection), get, validate ---
cfg_dir="${WF_TEST_TMP}/cfg"
cfg_file="${cfg_dir}/roles.conf"

wf_cfg_write "$cfg_file" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "teamwork-workflow,git-branch-workflow"
rc=0
out=$(wf_cfg_validate "$cfg_file" 2>&1) || rc=$?
wf_assert_rc "T4a valid 7-arg config passes validation" 0 "$rc" "$out"

wf_assert_eq "T4b get version" "1" "$(wf_cfg_get "$cfg_file" version)"
wf_assert_eq "T4c get repo_root" "$REPO_ROOT" "$(wf_cfg_get "$cfg_file" repo_root)"
wf_assert_eq "T4d get agents" "agy,claude,codex" "$(wf_cfg_get "$cfg_file" agents)"
wf_assert_eq "T4e get role.host" "agy" "$(wf_cfg_get "$cfg_file" role.host)"
wf_assert_eq "T4f get role.planner" "claude" "$(wf_cfg_get "$cfg_file" role.planner)"
wf_assert_eq "T4g get role.auditor" "codex" "$(wf_cfg_get "$cfg_file" role.auditor)"
wf_assert_eq "T4h get skills" "teamwork-workflow,git-branch-workflow" "$(wf_cfg_get "$cfg_file" skills)"

rev_rc=0
wf_cfg_get "$cfg_file" role.reviewer >/dev/null 2>&1 || rev_rc=$?
wf_assert_rc_nonzero "T4i omitted role.reviewer returns non-zero on get" "$rev_rc" ""

# Verify no stray temp files remain
leftover=$(find "$cfg_dir" -maxdepth 1 -name '*.tmp*' | wc -l | tr -d ' ')
wf_assert_eq "T4j atomic write leaves no temp files" "0" "$leftover"

# 8-arg wf_cfg_write with reviewer
wf_cfg_write "$cfg_file" "$REPO_ROOT" "agy,claude,codex" "agy" "claude" "codex" "claude" "teamwork-workflow"
rc=0
out=$(wf_cfg_validate "$cfg_file" 2>&1) || rc=$?
wf_assert_rc "T4k valid 8-arg config with reviewer passes validation" 0 "$rc" "$out"
wf_assert_eq "T4l get role.reviewer" "claude" "$(wf_cfg_get "$cfg_file" role.reviewer)"

# wf_cfg_write rejects $, backtick, newline without corrupting existing file
rc=0
out=$(wf_cfg_write "$cfg_file" "/tmp/\$HOME" "claude" "claude" "claude" "claude" "teamwork-workflow" 2>&1) || rc=$?
wf_assert_rc_nonzero "T4m wf_cfg_write rejects dollar sign" "$rc" "$out"
wf_assert_eq "T4n failed write preserves previous valid config" "agy,claude,codex" "$(wf_cfg_get "$cfg_file" agents)"

rc=0
out=$(wf_cfg_write "$cfg_file" "$REPO_ROOT" "claude" "claude" "claude" "claude" 'skill`id`' 2>&1) || rc=$?
wf_assert_rc_nonzero "T4o wf_cfg_write rejects backtick" "$rc" "$out"

rc=0
out=$(wf_cfg_write "$cfg_file" "${REPO_ROOT}"$'\n'"evil=1" "claude" "claude" "claude" "claude" "teamwork-workflow" 2>&1) || rc=$?
wf_assert_rc_nonzero "T4p wf_cfg_write rejects newline" "$rc" "$out"

# wf_cfg_write fails cleanly on read-only target directory without corrupting existing file or leaving temp files
ro_dir="${WF_TEST_TMP}/ro-cfg"
ro_file="${ro_dir}/roles.conf"
mkdir -p "$ro_dir"
wf_cfg_write "$ro_file" "$REPO_ROOT" "claude" "claude" "claude" "claude" "teamwork-workflow"
chmod 555 "$ro_dir"
rc=0
out=$(wf_cfg_write "$ro_file" "$REPO_ROOT" "codex" "codex" "codex" "codex" "teamwork-workflow" 2>&1) || rc=$?
chmod 755 "$ro_dir"
wf_assert_rc_nonzero "T4q wf_cfg_write fails on read-only target directory" "$rc" "$out"
wf_assert_eq "T4r failed write on read-only dir preserves existing config" "claude" "$(wf_cfg_get "$ro_file" agents)"
ro_leftover=$(find "$ro_dir" -maxdepth 1 -name '*.tmp*' | wc -l | tr -d ' ')
wf_assert_eq "T4s failed write on read-only dir leaves no temp files" "0" "$ro_leftover"

# --- 5. Invalid config validation (all must return exit 2) ---
assert_invalid_cfg() {
  local label="$1"
  local content="$2"
  local pattern="$3"
  local bad_file="${WF_TEST_TMP}/bad.conf"
  local rc=0 out=""
  printf '%s\n' "$content" > "$bad_file"
  out=$(wf_cfg_validate "$bad_file" 2>&1) || rc=$?
  wf_assert_rc "$label (exit 2)" 2 "$rc" "$out"
  wf_assert_contains "$label (error msg)" "$out" "$pattern"
}

rc=0
out=$(wf_cfg_validate "${WF_TEST_TMP}/nonexistent.conf" 2>&1) || rc=$?
wf_assert_rc "T5a missing config file returns exit 2" 2 "$rc" "$out"

assert_invalid_cfg "T5b missing role.planner" "version=1
repo_root=${REPO_ROOT}
agents=claude,codex
role.host=claude
role.auditor=codex
skills=teamwork-workflow" "planner"

assert_invalid_cfg "T5c missing role.auditor" "version=1
repo_root=${REPO_ROOT}
agents=claude,codex
role.host=claude
role.planner=claude
skills=teamwork-workflow" "auditor"

assert_invalid_cfg "T5d missing role.host" "version=1
repo_root=${REPO_ROOT}
agents=claude,codex
role.planner=claude
role.auditor=codex
skills=teamwork-workflow" "host"

assert_invalid_cfg "T5e unknown agent in agents" "version=1
repo_root=${REPO_ROOT}
agents=claude,mystery
role.host=claude
role.planner=claude
role.auditor=claude
skills=teamwork-workflow" "mystery|unknown|registered"

assert_invalid_cfg "T5f role not in agents" "version=1
repo_root=${REPO_ROOT}
agents=claude
role.host=claude
role.planner=claude
role.auditor=codex
skills=teamwork-workflow" "auditor|agents"

assert_invalid_cfg "T5g optional role.reviewer not in agents" "version=1
repo_root=${REPO_ROOT}
agents=agy,claude
role.host=agy
role.planner=agy
role.auditor=claude
role.reviewer=codex
skills=teamwork-workflow" "reviewer|agents"

assert_invalid_cfg "T5h dollar sign injection in value" 'version=1
repo_root=/tmp/$(whoami)
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude
skills=teamwork-workflow' 'unsafe|invalid|\$'

assert_invalid_cfg "T5i backtick injection in value" 'version=1
repo_root=/tmp/test
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude
skills=`id`' 'unsafe|invalid|backtick'

assert_invalid_cfg "T5j invalid version" "version=2
repo_root=${REPO_ROOT}
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude
skills=teamwork-workflow" "version"

assert_invalid_cfg "T5k relative repo_root" "version=1
repo_root=relative/path
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude
skills=teamwork-workflow" "repo_root"

# --- 6. Tier model mapping ---
wf_assert_eq "T6a claude high" "opus" "$(wf_tier_model claude high)"
wf_assert_eq "T6b claude default" "" "$(wf_tier_model claude default)"
wf_assert_eq "T6c claude fast" "sonnet" "$(wf_tier_model claude fast)"
wf_assert_eq "T6d claude lite" "haiku" "$(wf_tier_model claude lite)"

wf_assert_eq "T6e agy high" "pro" "$(wf_tier_model agy high)"
wf_assert_eq "T6f agy default" "" "$(wf_tier_model agy default)"
wf_assert_eq "T6g agy fast" "flash" "$(wf_tier_model agy fast)"
wf_assert_eq "T6h agy lite" "flash_lite" "$(wf_tier_model agy lite)"

rc=0
out=$(wf_tier_model codex default) || rc=$?
wf_assert_rc "T6i codex default succeeds" 0 "$rc" "$out"
wf_assert_eq "T6j codex default empty" "" "$out"

rc=0
out=$(wf_tier_model claude ultra 2>&1) || rc=$?
wf_assert_rc_nonzero "T6k invalid tier fails" "$rc" "$out"

rc=0
out=$(wf_tier_model unknown_agent fast 2>&1) || rc=$?
wf_assert_rc_nonzero "T6l unknown agent in wf_tier_model fails" "$rc" "$out"

# --- 7. Skills dir & overrides ---
wf_assert_eq "T7a agy default skills dir" "${HOME}/.gemini/config/skills" "$(wf_agent_skills_dir agy)"
wf_assert_eq "T7b claude default skills dir" "${HOME}/.claude/skills" "$(wf_agent_skills_dir claude)"
wf_assert_eq "T7c codex default skills dir" "${HOME}/.agents/skills" "$(wf_agent_skills_dir codex)"

WORKFLOW_HOME="${WF_TEST_TMP}/override-home"
export WORKFLOW_HOME
wf_assert_eq "T7d WORKFLOW_HOME overrides skills dir" "${WORKFLOW_HOME}/.claude/skills" "$(wf_agent_skills_dir claude)"
wf_assert_eq "T7e home_override param overrides WORKFLOW_HOME" "${WF_TEST_TMP}/arg-home/.agents/skills" "$(wf_agent_skills_dir codex "${WF_TEST_TMP}/arg-home")"

WORKFLOW_SKILLS_DIR_AGY="${WF_TEST_TMP}/custom-agy-skills"
WORKFLOW_SKILLS_DIR_CLAUDE="${WF_TEST_TMP}/custom-claude-skills"
WORKFLOW_SKILLS_DIR_CODEX="${WF_TEST_TMP}/custom-codex-skills"
export WORKFLOW_SKILLS_DIR_AGY WORKFLOW_SKILLS_DIR_CLAUDE WORKFLOW_SKILLS_DIR_CODEX
wf_assert_eq "T7f WORKFLOW_SKILLS_DIR_AGY override" "$WORKFLOW_SKILLS_DIR_AGY" "$(wf_agent_skills_dir agy)"
wf_assert_eq "T7g WORKFLOW_SKILLS_DIR_CLAUDE override" "$WORKFLOW_SKILLS_DIR_CLAUDE" "$(wf_agent_skills_dir claude)"
wf_assert_eq "T7h WORKFLOW_SKILLS_DIR_CODEX override" "$WORKFLOW_SKILLS_DIR_CODEX" "$(wf_agent_skills_dir codex)"
unset WORKFLOW_HOME WORKFLOW_SKILLS_DIR_AGY WORKFLOW_SKILLS_DIR_CLAUDE WORKFLOW_SKILLS_DIR_CODEX

# --- 8. Agent metadata & readonly_argv ---
wf_load_agent claude
wf_load_agent codex
wf_load_agent agy

wf_assert_eq "T8a claude readonly_cli" "yes" "$(agent_claude_readonly_cli)"
wf_assert_eq "T8b claude model_flag" "--model" "$(agent_claude_model_flag)"
wf_assert_eq "T8c claude output_mode" "stdout" "$(agent_claude_output_mode)"

claude_argv=$(agent_claude_readonly_argv planner "$REPO_ROOT" "${WF_TEST_TMP}/out.md" | tr '\n' '|')
wf_assert_eq "T8d claude readonly_argv" "claude|-p|--permission-mode|plan|--tools|Read,Glob,Grep|--output-format|text|--no-session-persistence|" "$claude_argv"

wf_assert_eq "T8e codex readonly_cli" "yes" "$(agent_codex_readonly_cli)"
wf_assert_eq "T8f codex model_flag" "-m" "$(agent_codex_model_flag)"
wf_assert_eq "T8g codex output_mode" "file" "$(agent_codex_output_mode)"

git_repo_dir="${WF_TEST_TMP}/git-work"
mkdir -p "$git_repo_dir"
git -C "$git_repo_dir" init -q
codex_git_argv=$(GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" agent_codex_readonly_argv auditor "$git_repo_dir" "${WF_TEST_TMP}/audit.md" | tr '\n' '|')
wf_assert_eq "T8h codex readonly_argv inside git repo" "codex|exec|-C|${git_repo_dir}|-s|read-only|-o|${WF_TEST_TMP}/audit.md|" "$codex_git_argv"

nongit_dir="${WF_TEST_TMP}/non-git"
mkdir -p "$nongit_dir"
codex_nongit_argv=$(GIT_CEILING_DIRECTORIES="$WF_TEST_TMP" agent_codex_readonly_argv auditor "$nongit_dir" "${WF_TEST_TMP}/audit.md" | tr '\n' '|')
wf_assert_eq "T8i codex readonly_argv outside git repo adds --skip-git-repo-check" "codex|exec|-C|${nongit_dir}|-s|read-only|-o|${WF_TEST_TMP}/audit.md|--skip-git-repo-check|" "$codex_nongit_argv"

wf_assert_eq "T8j agy readonly_cli" "unverified" "$(agent_agy_readonly_cli)"
wf_assert_eq "T8k agy model_flag" "" "$(agent_agy_model_flag)"
wf_assert_eq "T8l agy output_mode" "none" "$(agent_agy_output_mode)"
wf_assert_eq "T8m wf_agent_model_flag claude" "--model" "$(wf_agent_model_flag claude)"
wf_assert_eq "T8n wf_agent_output_mode claude" "stdout" "$(wf_agent_output_mode claude)"
wf_assert_eq "T8o wf_agent_model_flag codex" "-m" "$(wf_agent_model_flag codex)"
wf_assert_eq "T8p wf_agent_output_mode codex" "file" "$(wf_agent_output_mode codex)"
wf_assert_eq "T8q wf_agent_model_flag agy" "" "$(wf_agent_model_flag agy)"
wf_assert_eq "T8r wf_agent_output_mode agy" "none" "$(wf_agent_output_mode agy)"

# --- 9. agents.d extensibility (dynamic discovery without hardcoded list) ---
ext_agents_dir="${WF_TEST_TMP}/agents.d"
mkdir -p "$ext_agents_dir"
cp "${REPO_ROOT}/agents.d/"*.sh "$ext_agents_dir/"
cat > "${ext_agents_dir}/dummy.sh" <<'EOF'
#!/usr/bin/env bash
agent_dummy_label() { printf '%s\n' "Dummy Agent"; }
agent_dummy_skills_subdir() { printf '%s\n' ".dummy/skills"; }
agent_dummy_cli_bin() { printf '%s\n' "dummy"; }
agent_dummy_readonly_cli() { printf '%s\n' "yes"; }
agent_dummy_readonly_argv() {
  printf '%s\n' "dummy" "--read-only" "-C" "$2" "-o" "$3"
}
agent_dummy_tier_model() {
  case "$1" in
    high) printf '%s\n' "dummy-pro" ;;
    default) return 0 ;;
    fast) printf '%s\n' "dummy-fast" ;;
    lite) printf '%s\n' "dummy-lite" ;;
    *) return 1 ;;
  esac
}
agent_dummy_model_flag() { printf '%s\n' "--model"; }
agent_dummy_output_mode() { printf '%s\n' "file"; }
EOF

WORKFLOW_AGENTS_DIR="$ext_agents_dir"
export WORKFLOW_AGENTS_DIR

agent_list_out=$(wf_agent_list)
wf_assert_contains "T9a wf_agent_list dynamically discovers dummy" "$agent_list_out" "^dummy$"
rc=0
wf_agent_exists dummy || rc=$?
wf_assert_rc "T9b wf_agent_exists finds dummy" 0 "$rc"
wf_assert_eq "T9c dummy skills dir" "${HOME}/.dummy/skills" "$(wf_agent_skills_dir dummy)"

WORKFLOW_SKILLS_DIR_DUMMY="${WF_TEST_TMP}/custom-dummy"
export WORKFLOW_SKILLS_DIR_DUMMY
wf_assert_eq "T9d WORKFLOW_SKILLS_DIR_DUMMY override" "$WORKFLOW_SKILLS_DIR_DUMMY" "$(wf_agent_skills_dir dummy)"
unset WORKFLOW_SKILLS_DIR_DUMMY

wf_assert_eq "T9e dummy tier model fast" "dummy-fast" "$(wf_tier_model dummy fast)"

ext_cfg="${WF_TEST_TMP}/ext-roles.conf"
wf_cfg_write "$ext_cfg" "$REPO_ROOT" "dummy,claude" "dummy" "dummy" "claude" "teamwork-workflow"
rc=0
out=$(wf_cfg_validate "$ext_cfg" 2>&1) || rc=$?
wf_assert_rc "T9f config with dynamically registered dummy agent validates" 0 "$rc" "$out"

# Minimal 6-function third-party adapter (no model_flag or output_mode)
cat > "${ext_agents_dir}/minimal.sh" <<'EOF'
#!/usr/bin/env bash
agent_minimal_label() { printf '%s\n' "Minimal Agent"; }
agent_minimal_skills_subdir() { printf '%s\n' ".minimal/skills"; }
agent_minimal_cli_bin() { printf '%s\n' "minimal"; }
agent_minimal_readonly_cli() { printf '%s\n' "yes"; }
agent_minimal_readonly_argv() {
  printf '%s\n' "minimal" "--readonly"
}
agent_minimal_tier_model() {
  case "$1" in
    high|default|fast|lite) return 0 ;;
    *) return 1 ;;
  esac
}
EOF

rc=0
out=$(wf_load_agent minimal 2>&1) || rc=$?
wf_assert_rc "T9g minimal 6-function adapter loads cleanly" 0 "$rc" "$out"
wf_assert_eq "T9h minimal adapter defaults model_flag to empty" "" "$(wf_agent_model_flag minimal)"
wf_assert_eq "T9i minimal adapter defaults output_mode to stdout" "stdout" "$(wf_agent_output_mode minimal)"

min_cfg="${WF_TEST_TMP}/minimal-roles.conf"
wf_cfg_write "$min_cfg" "$REPO_ROOT" "minimal,claude" "minimal" "minimal" "claude" "teamwork-workflow"
rc=0
out=$(wf_cfg_validate "$min_cfg" 2>&1) || rc=$?
wf_assert_rc "T9j config with minimal 6-function adapter validates" 0 "$rc" "$out"

unset WORKFLOW_AGENTS_DIR

# --- 10. wf_resolve_cli_bin PATH order & Windows .cmd resolution ---
cli_dir1="${WF_TEST_TMP}/cli-dir1"
cli_dir2="${WF_TEST_TMP}/cli-dir2"
cli_dir_both="${WF_TEST_TMP}/cli-dir-both"
cli_dir_bad="${WF_TEST_TMP}/cli-dir-bad"
mkdir -p "$cli_dir1" "$cli_dir2" "$cli_dir_both" "$cli_dir_bad"

printf '@echo off\r\n' > "${cli_dir1}/codex.cmd"
printf '#!/usr/bin/env bash\nexit 0\n' > "${cli_dir2}/codex"
chmod +x "${cli_dir2}/codex"

printf '#!/usr/bin/env bash\nexit 0\n' > "${cli_dir_both}/codex"
chmod +x "${cli_dir_both}/codex"
printf '@echo off\r\n' > "${cli_dir_both}/codex.cmd"

mkdir -p "${cli_dir_bad}/codex" "${cli_dir_bad}/codex.cmd"

rc=0
resolved_win_cmd=$(WF_TEST_FORCE_WINDOWS=1 PATH="${cli_dir1}:${cli_dir2}" wf_resolve_cli_bin codex 2>&1) || rc=$?
wf_assert_rc "T10a Windows PATH order resolves earlier .cmd (rc 0)" 0 "$rc" "$resolved_win_cmd"
wf_assert_eq "T10b Windows PATH order prefers earlier .cmd over later extensionless bin" "${cli_dir1}/codex.cmd" "$resolved_win_cmd"

rc=0
resolved_win_both=$(WF_TEST_FORCE_WINDOWS=1 PATH="${cli_dir_both}:${cli_dir2}" wf_resolve_cli_bin codex 2>&1) || rc=$?
wf_assert_rc "T10c Windows same dir with both bin and .cmd succeeds" 0 "$rc" "$resolved_win_both"
wf_assert_eq "T10d Windows same dir prefers extensionless executable over .cmd" "${cli_dir_both}/codex" "$resolved_win_both"

rc=0
resolved_win_dir=$(WF_TEST_FORCE_WINDOWS=1 PATH="${cli_dir_bad}:${cli_dir1}:${cli_dir2}" wf_resolve_cli_bin codex 2>&1) || rc=$?
wf_assert_rc "T10e Windows skips directory entries named bin or bin.cmd" 0 "$rc" "$resolved_win_dir"
wf_assert_eq "T10f Windows resolves next dir .cmd after skipping directory entries" "${cli_dir1}/codex.cmd" "$resolved_win_dir"

rc=0
resolved_win_slash=$(WF_TEST_FORCE_WINDOWS=1 wf_resolve_cli_bin "${cli_dir2}/codex" 2>&1) || rc=$?
wf_assert_rc "T10g Windows slash path resolves via command -v" 0 "$rc" "$resolved_win_slash"
wf_assert_eq "T10h Windows slash path matches exact binary" "${cli_dir2}/codex" "$resolved_win_slash"

# --- 11. wf_cfg_validate Windows drive path normalize-then-validate ---
win_bs_cfg="${WF_TEST_TMP}/win-bs-roles.conf"
printf 'version=1\r\nrepo_root=C:\\Gas\\workflow\r\nagents=claude,codex\r\nrole.host=claude\r\nrole.planner=claude\r\nrole.auditor=codex\r\nskills=teamwork-workflow\r\nrag_harness_root=C:\\Gas\\rag\r\nrag_db_path=C:\\Gas\\rag\\index.db\r\nac_root=C:\\Gas\\ac\r\nac_python=C:\\Gas\\venv\\Scripts\\python.exe\r\nac_config_dir=C:\\Gas\\cfg\r\nac_local_config=C:\\Gas\\local\\config.toml\r\n' \
  > "$win_bs_cfg"
rc=0
out=$(wf_cfg_validate "$win_bs_cfg" 2>&1) || rc=$?
wf_assert_rc "T11a wf_cfg_validate accepts Windows backslash drive paths in repo_root, rag_*, ac_*" 0 "$rc" "$out"

assert_invalid_cfg "T11b wf_cfg_validate rejects non-drive backslash ac_root" "version=1
repo_root=${REPO_ROOT}
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude
ac_root=/tmp/bad\\ac" "disallowed|backslash"

assert_invalid_cfg "T11c wf_cfg_validate rejects relative backslash ac_root" "version=1
repo_root=${REPO_ROOT}
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude
ac_root=foo\\bar" "absolute path"

assert_invalid_cfg "T11d wf_cfg_validate rejects double quote in Windows drive ac_root" "version=1
repo_root=${REPO_ROOT}
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude
ac_root=C:\\Gas\"dq\\ac" "disallowed|quote"

assert_invalid_cfg "T11e wf_cfg_validate rejects single quote in Windows drive ac_root" "version=1
repo_root=${REPO_ROOT}
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude
ac_root=C:\\Gas'sq\\ac" "single quote"

assert_invalid_cfg "T11f wf_cfg_validate rejects non-drive backslash repo_root" "version=1
repo_root=/tmp/bad\\repo
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude" "disallowed|backslash"

assert_invalid_cfg "T11g wf_cfg_validate rejects relative backslash repo_root" "version=1
repo_root=foo\\bar
agents=claude
role.host=claude
role.planner=claude
role.auditor=claude" "repo_root"

wf_test_summary 144
