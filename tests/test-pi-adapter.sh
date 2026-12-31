#!/usr/bin/env bash
# BDD & unit test suite for agents.d/pi.sh and M1 pi model/tier resolution (Bash 3.2 compatible)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home
unset WORKFLOW_SKILLS_DIR_PI WORKFLOW_PI_FAMILY WORKFLOW_PI_TIER_HIGH WORKFLOW_PI_TIER_FAST WORKFLOW_PI_TIER_LITE WORKFLOW_PI_CONFIG

if [ ! -f "$COMMON_LIB" ]; then
  wf_test_fail "T0 lib/workflow-common.sh exists" "missing: ${COMMON_LIB}"
  wf_test_summary
  exit 1
fi

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

reset_pi_env() {
  unset WORKFLOW_PI_FAMILY WORKFLOW_PI_TIER_HIGH WORKFLOW_PI_TIER_FAST WORKFLOW_PI_TIER_LITE WORKFLOW_PI_CONFIG WORKFLOW_CONFIG WORKFLOW_HOME WORKFLOW_SKILLS_DIR_PI
}

assemble_pi_argv() {
  local tier="$1"
  local cli_model="${2:-}"
  local cfg_path="${3:-}"
  local raw="" line="" flag="" resolved=""
  local -a argv=()

  raw=$(agent_pi_readonly_argv) || return 1
  while IFS= read -r line; do
    [ -n "$line" ] && argv+=("$line")
  done < <(printf '%s\n' "$raw")

  resolved=$(wf_pi_resolve_model "$tier" "$cli_model" "$cfg_path") || return 1
  if [ -n "$resolved" ]; then
    flag=$(wf_agent_model_flag pi) || return 1
    argv+=("$flag" "$resolved")
  fi

  printf '%s\n' "${argv[@]}"
}

# ============================================================
# Scenario: Load pi adapter via wf_load_agent and verify C1 contract
# ============================================================
rc=0
wf_load_agent pi >/dev/null 2>&1 || rc=$?
wf_assert_rc "C1.1 wf_load_agent pi succeeds" 0 "$rc"

agent_list=$(wf_agent_list)
wf_assert_contains "C1.2 wf_agent_list discovers pi" "$agent_list" '^pi$'

rc=0
wf_agent_exists pi || rc=$?
wf_assert_rc "C1.3 wf_agent_exists pi returns 0" 0 "$rc"

wf_assert_eq "C1.4 agent_pi_label" "Pi" "$(agent_pi_label)"
wf_assert_eq "C1.5 agent_pi_skills_subdir" ".pi/agent/skills" "$(agent_pi_skills_subdir)"
wf_assert_eq "C1.6 agent_pi_cli_bin" "pi" "$(agent_pi_cli_bin)"
wf_assert_eq "C1.7 agent_pi_readonly_cli" "yes" "$(agent_pi_readonly_cli)"

pi_argv=$(agent_pi_readonly_argv | tr '\n' '|')
wf_assert_eq "C1.8 agent_pi_readonly_argv exact output" "pi|-p|--no-session|--tools|read,grep,find,ls|" "$pi_argv"
wf_assert_not_contains "C1.9 agent_pi_readonly_argv excludes write tools" "$pi_argv" '(^|[|,])(bash|write|edit)([|,]|$)'
wf_assert_not_contains "C1.10 agent_pi_readonly_argv excludes continuation flags" "$pi_argv" '(^|\|)(-c|--continue|-r|--resume|--session|--session-id)(\||$)'

wf_assert_eq "C1.11 agent_pi_model_flag" "--model" "$(wf_agent_model_flag pi)"
wf_assert_eq "C1.12 agent_pi_output_mode" "stdout" "$(wf_agent_output_mode pi)"
wf_assert_eq "C1.13 agent_pi_rag_mode" "mcp" "$(wf_agent_rag_mode pi)"
wf_assert_eq "C1.14 agent_pi_mcp_config_relpath" ".pi/agent/mcp.json" "$(wf_agent_mcp_config_relpath pi)"
wf_assert_eq "C1.15 agent_pi_mcp_config_format" "json" "$(wf_agent_mcp_config_format pi)"

iso_out=$(agent_pi_mcp_isolation_argv 0 0 0)
wf_assert_not_contains "C1.16 agent_pi_mcp_isolation_argv introduces no write tools" "$iso_out" '(bash|write|edit)'

wf_assert_eq "C1.17 wf_agent_skills_dir pi default" "${HOME}/.pi/agent/skills" "$(wf_agent_skills_dir pi)"
WORKFLOW_SKILLS_DIR_PI="${WF_TEST_TMP}/custom-pi-skills"
export WORKFLOW_SKILLS_DIR_PI
wf_assert_eq "C1.18 WORKFLOW_SKILLS_DIR_PI override" "$WORKFLOW_SKILLS_DIR_PI" "$(wf_agent_skills_dir pi)"
reset_pi_env

# ============================================================
# Scenario: Layer 6 built-in family defaults (claude/openai/gemini) and default tier
# ============================================================
wf_assert_eq "C2-L6a built-in default family high" "anthropic/claude-opus-4-5" "$(wf_tier_model pi high)"
wf_assert_eq "C2-L6b built-in default family fast" "anthropic/claude-sonnet-4-5" "$(wf_tier_model pi fast)"
wf_assert_eq "C2-L6c built-in default family lite" "anthropic/claude-haiku-4-5" "$(wf_tier_model pi lite)"
wf_assert_eq "C2-L6d tier default returns empty" "" "$(wf_tier_model pi default)"

WORKFLOW_PI_FAMILY="openai"
export WORKFLOW_PI_FAMILY
wf_assert_eq "C2-L4-openai high" "openai/gpt-5.4" "$(wf_tier_model pi high)"
wf_assert_eq "C2-L4-openai fast" "openai/gpt-5-mini" "$(wf_tier_model pi fast)"
wf_assert_eq "C2-L4-openai lite" "openai/gpt-5-nano" "$(wf_tier_model pi lite)"

WORKFLOW_PI_FAMILY="gemini"
export WORKFLOW_PI_FAMILY
wf_assert_eq "C2-L4-gemini high" "google/gemini-2.5-pro" "$(wf_tier_model pi high)"
wf_assert_eq "C2-L4-gemini fast" "google/gemini-2.5-flash" "$(wf_tier_model pi fast)"
wf_assert_eq "C2-L4-gemini lite" "google/gemini-2.5-flash-lite" "$(wf_tier_model pi lite)"
reset_pi_env

# ============================================================
# Scenario: 6-layer precedence verification (CLI > env tier > conf tier > env family > conf family > built-in)
# ============================================================
cfg_prec="${WF_TEST_TMP}/prec-roles.conf"
wf_cfg_write "$cfg_prec" "$REPO_ROOT" "pi" "pi" "pi" "pi" "teamwork-workflow"
wf_cfg_set_pi_options "$cfg_prec" "openai" "" "" ""

# Layer 5: roles.conf pi_family overrides built-in default (claude)
wf_assert_eq "C2-L5 roles.conf pi_family=openai overrides built-in default" "openai/gpt-5.4" "$(wf_tier_model pi high "$cfg_prec")"

# Layer 4: WORKFLOW_PI_FAMILY overrides roles.conf pi_family
WORKFLOW_PI_FAMILY="gemini"
export WORKFLOW_PI_FAMILY
wf_assert_eq "C2-L4 WORKFLOW_PI_FAMILY=gemini overrides roles.conf pi_family=openai" "google/gemini-2.5-pro" "$(wf_tier_model pi high "$cfg_prec")"

# Layer 3: roles.conf pi_tier_high overrides WORKFLOW_PI_FAMILY and roles.conf pi_family
wf_cfg_set_pi_options "$cfg_prec" "openai" "custom-conf/high-model" "custom-conf/fast-model" "custom-conf/lite-model"
wf_assert_eq "C2-L3 roles.conf pi_tier_high overrides WORKFLOW_PI_FAMILY" "custom-conf/high-model" "$(wf_tier_model pi high "$cfg_prec")"
wf_assert_eq "C2-L3 roles.conf pi_tier_fast overrides WORKFLOW_PI_FAMILY" "custom-conf/fast-model" "$(wf_tier_model pi fast "$cfg_prec")"
wf_assert_eq "C2-L3 roles.conf pi_tier_lite overrides WORKFLOW_PI_FAMILY" "custom-conf/lite-model" "$(wf_tier_model pi lite "$cfg_prec")"

# Layer 2: WORKFLOW_PI_TIER_* overrides roles.conf pi_tier_*
WORKFLOW_PI_TIER_HIGH="env-prov/env-high:v1"
WORKFLOW_PI_TIER_FAST="env-prov/env-fast"
WORKFLOW_PI_TIER_LITE="env-prov/env-lite"
export WORKFLOW_PI_TIER_HIGH WORKFLOW_PI_TIER_FAST WORKFLOW_PI_TIER_LITE
wf_assert_eq "C2-L2 WORKFLOW_PI_TIER_HIGH overrides roles.conf pi_tier_high" "env-prov/env-high:v1" "$(wf_tier_model pi high "$cfg_prec")"
wf_assert_eq "C2-L2 WORKFLOW_PI_TIER_FAST overrides roles.conf pi_tier_fast" "env-prov/env-fast" "$(wf_tier_model pi fast "$cfg_prec")"
wf_assert_eq "C2-L2 WORKFLOW_PI_TIER_LITE overrides roles.conf pi_tier_lite" "env-prov/env-lite" "$(wf_tier_model pi lite "$cfg_prec")"

# Layer 1: --model CLI overrides WORKFLOW_PI_TIER_* and all lower layers
cli_resolved=$(wf_pi_resolve_model high "cli-prov/cli-override:latest" "$cfg_prec")
wf_assert_eq "C2-L1 --model CLI overrides WORKFLOW_PI_TIER_HIGH" "cli-prov/cli-override:latest" "$cli_resolved"
reset_pi_env

# ============================================================
# Scenario: custom family without tier override fails loud; succeeds with override
# ============================================================
WORKFLOW_PI_FAMILY="custom"
export WORKFLOW_PI_FAMILY
rc=0
out=$(wf_tier_model pi high 2>&1) || rc=$?
wf_assert_rc_nonzero "C2-custom1 WORKFLOW_PI_FAMILY=custom without tier fails loud" "$rc" "$out"
wf_assert_contains "C2-custom2 error message explains missing custom tier" "$out" 'custom.*tier'

WORKFLOW_PI_TIER_HIGH="local/my-custom:v2"
export WORKFLOW_PI_TIER_HIGH
wf_assert_eq "C2-custom3 WORKFLOW_PI_FAMILY=custom with WORKFLOW_PI_TIER_HIGH succeeds" "local/my-custom:v2" "$(wf_tier_model pi high)"
reset_pi_env

cfg_custom="${WF_TEST_TMP}/custom-roles.conf"
wf_cfg_write "$cfg_custom" "$REPO_ROOT" "pi" "pi" "pi" "pi" "teamwork-workflow"
wf_cfg_set_pi_options "$cfg_custom" "custom" "" "" ""
rc=0
out=$(wf_tier_model pi fast "$cfg_custom" 2>&1) || rc=$?
wf_assert_rc_nonzero "C2-custom4 roles.conf pi_family=custom without pi_tier_fast fails loud" "$rc" "$out"

cli_custom=$(wf_pi_resolve_model fast "local/custom-cli" "$cfg_custom")
wf_assert_eq "C2-custom5 roles.conf pi_family=custom with CLI --model succeeds" "local/custom-cli" "$cli_custom"

WORKFLOW_PI_FAMILY="bogus_family"
export WORKFLOW_PI_FAMILY
rc=0
out=$(wf_tier_model pi high 2>&1) || rc=$?
wf_assert_rc_nonzero "C2-custom6 unknown WORKFLOW_PI_FAMILY fails loud" "$rc" "$out"
reset_pi_env

# ============================================================
# Scenario: Invalid --model format is rejected and valid formats are accepted
# ============================================================
for good_m in \
  "anthropic/claude-sonnet-5-5" \
  "openai/gpt-5.4" \
  "ollama/llama3.2:latest" \
  "my_prov-1/model.v2:beta"; do
  rc=0
  out=$(wf_pi_resolve_model high "$good_m" 2>&1) || rc=$?
  wf_assert_rc "C2-val-good accepts ${good_m}" 0 "$rc" "$out"
done

for bad_m in \
  "opus" \
  "/claude-opus" \
  "anthropic/" \
  "a/b/c" \
  "anthropic/claude opus" \
  "anthropic/claude;rm" \
  'anthropic/claude$HOME' \
  'anthropic/claude`id`' \
  "-anthropic/claude" \
  "-s"; do
  rc=0
  out=$(wf_pi_resolve_model high "$bad_m" 2>&1) || rc=$?
  wf_assert_rc_nonzero "C2-val-bad rejects ${bad_m}" "$rc" "$out"
done

bad_nl=$'anthropic/claude\nop'
rc=0
out=$(wf_pi_resolve_model high "$bad_nl" 2>&1) || rc=$?
wf_assert_rc_nonzero "C2-val-bad rejects newline in model" "$rc" "$out"

# ============================================================
# Scenario: roles.conf validation rejects invalid pi_family and pi_tier_* with exit 2
# ============================================================
bad_pi_cfg="${WF_TEST_TMP}/bad-pi-family.conf"
printf '%s\n' \
  "version=1" \
  "repo_root=${REPO_ROOT}" \
  "agents=pi" \
  "role.host=pi" \
  "role.planner=pi" \
  "role.auditor=pi" \
  "pi_family=unknown_vendor" \
  > "$bad_pi_cfg"
rc=0
out=$(wf_cfg_validate "$bad_pi_cfg" 2>&1) || rc=$?
wf_assert_rc "C2-cfg1 invalid pi_family returns exit 2" 2 "$rc" "$out"

bad_tier_cfg="${WF_TEST_TMP}/bad-pi-tier.conf"
printf '%s\n' \
  "version=1" \
  "repo_root=${REPO_ROOT}" \
  "agents=pi" \
  "role.host=pi" \
  "role.planner=pi" \
  "role.auditor=pi" \
  "pi_family=custom" \
  "pi_tier_high=bad model;1" \
  > "$bad_tier_cfg"
rc=0
out=$(wf_cfg_validate "$bad_tier_cfg" 2>&1) || rc=$?
wf_assert_rc "C2-cfg2 invalid pi_tier_high returns exit 2" 2 "$rc" "$out"

# ============================================================
# Scenario: roles.conf persistence and post-restart argv reconstruction match
# ============================================================
persist_dir="${WF_TEST_TMP}/persist"
mkdir -p "$persist_dir"
persist_cfg="${persist_dir}/roles.conf"
wf_cfg_write "$persist_cfg" "$REPO_ROOT" "pi,claude" "claude" "pi" "pi" "teamwork-workflow"
wf_cfg_set_pi_options "$persist_cfg" "openai" "openai/gpt-5.4" "custom-open/fast-1:v2" "openai/gpt-5-nano"

leftover_tmp=$(find "$persist_dir" -maxdepth 1 -name '*.tmp*' | wc -l | tr -d ' ')
wf_assert_eq "C2-persist1 atomic write leaves no temp files" "0" "$leftover_tmp"

wf_assert_eq "C2-persist2 stored pi_family" "openai" "$(wf_cfg_get "$persist_cfg" pi_family)"
wf_assert_eq "C2-persist3 stored pi_tier_fast" "custom-open/fast-1:v2" "$(wf_cfg_get "$persist_cfg" pi_tier_fast)"

expected_argv=$(assemble_pi_argv fast "" "$persist_cfg" | tr '\n' '|')
wf_assert_eq "C2-persist4 initial argv matches expected" "pi|-p|--no-session|--tools|read,grep,find,ls|--model|custom-open/fast-1:v2|" "$expected_argv"

# Simulate fresh process restart with clean env reading persisted roles.conf
reloaded_argv=$(
  env -i PATH="$PATH" HOME="$HOME" WORKFLOW_CONFIG="$persist_cfg" \
    /bin/bash -c '
      source "$1"
      wf_load_agent pi
      raw=$(agent_pi_readonly_argv)
      flag=$(wf_agent_model_flag pi)
      model=$(wf_tier_model pi fast)
      {
        printf "%s\n" "$raw"
        if [ -n "$model" ]; then
          printf "%s\n%s\n" "$flag" "$model"
        fi
      } | tr "\n" "|"
    ' _ "$COMMON_LIB"
)
wf_assert_eq "C2-persist5 reloaded argv after fresh restart matches initial argv" "$expected_argv" "$reloaded_argv"

# ============================================================
# Scenario: Neutrality guard on lib/workflow-common.sh & wf_default_assignment with pi
# ============================================================
if grep -qE 'anthropic/|openai/|google/' "$COMMON_LIB"; then
  wf_test_fail "C8.1 lib/workflow-common.sh contains no concrete model strings" "found concrete provider/model string in ${COMMON_LIB}"
else
  wf_test_pass "C8.1 lib/workflow-common.sh contains no concrete model strings"
fi

pi_only_assign=$(wf_default_assignment "pi")
wf_assert_contains "C8.2 wf_default_assignment pi sets host=pi" "$pi_only_assign" '^host=pi$'
wf_assert_contains "C8.3 wf_default_assignment pi sets auditor=pi" "$pi_only_assign" '^auditor=pi$'

wf_test_summary 68
