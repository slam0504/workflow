#!/usr/bin/env bash
# Interactive and non-interactive workflow skill & role installer (Bash 3.2 & ShellCheck -S warning compatible)
set -euo pipefail

_wf_resolve_self_dir() {
  local target="${BASH_SOURCE[0]}"
  local dir link
  while [ -L "$target" ]; do
    dir=$(cd -P "$(dirname "$target")" && pwd) || return 1
    link=$(readlink "$target") || return 1
    case "$link" in
      /*) target="$link" ;;
      *) target="${dir%/}/${link}" ;;
    esac
  done
  cd -P "$(dirname "$target")" && pwd
}

REPO_ROOT=$(_wf_resolve_self_dir)
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
INSTALLER_LIB="${REPO_ROOT}/lib/installer-lib.sh"
I18N_LIB="${REPO_ROOT}/lib/i18n.sh"
RAG_MCP_LIB="${REPO_ROOT}/lib/rag-mcp-config.sh"
AC_MCP_LIB="${REPO_ROOT}/lib/ac-mcp-config.sh"

# shellcheck source=lib/workflow-common.sh
source "$COMMON_LIB"
# shellcheck source=lib/installer-lib.sh
source "$INSTALLER_LIB"
# shellcheck source=lib/i18n.sh
source "$I18N_LIB"
if [ -n "${WORKFLOW_HOME:-}" ]; then
  WORKFLOW_HOME=$(_wf_norm_win_drive_path "$WORKFLOW_HOME")
fi
if [ -n "${WORKFLOW_CONFIG:-}" ]; then
  WORKFLOW_CONFIG=$(_wf_norm_win_drive_path "$WORKFLOW_CONFIG")
fi
if [ -f "$RAG_MCP_LIB" ]; then
  # shellcheck source=lib/rag-mcp-config.sh
  source "$RAG_MCP_LIB"
fi
if [ -f "$AC_MCP_LIB" ]; then
  # shellcheck source=lib/ac-mcp-config.sh
  source "$AC_MCP_LIB"
fi

usage() {
  wf_msgln install.usage.header "$0"
  printf '\n'
  wf_msgln install.usage.options_title
  wf_msgln install.usage.opt_agents
  wf_msgln install.usage.opt_host
  wf_msgln install.usage.opt_planner
  wf_msgln install.usage.opt_auditor
  wf_msgln install.usage.opt_reviewer
  wf_msgln install.usage.opt_skills "$WF_ALL_SKILLS"
  wf_msgln install.usage.opt_home
  wf_msgln install.usage.opt_project_dir
  wf_msgln install.usage.opt_copy
  wf_msgln install.usage.opt_isolation
  wf_msgln install.usage.opt_config
  wf_msgln install.usage.opt_non_interactive
  wf_msgln install.usage.opt_dry_run
  wf_msgln install.usage.opt_backup
  wf_msgln install.usage.opt_status
  wf_msgln install.usage.opt_with_rag
  wf_msgln install.usage.opt_rag_db
  wf_msgln install.usage.opt_rag_repo_url
  wf_msgln install.usage.opt_ac_root
  wf_msgln install.usage.opt_ac_python
  wf_msgln install.usage.opt_ac_config_dir
  wf_msgln install.usage.opt_ac_local_config
  printf '  --pi-family <family>       Pi underlying model family (claude|openai|gemini|custom)\n'
  printf '  --pi-tier-high <p/m>       Pi model override for high tier (<provider>/<model>)\n'
  printf '  --pi-tier-fast <p/m>       Pi model override for fast tier (<provider>/<model>)\n'
  printf '  --pi-tier-lite <p/m>       Pi model override for lite tier (<provider>/<model>)\n'
  printf '  --link                     Enable cross-tool linking (auto-detect RAG / agent-context)\n'
  printf '  --no-link                  Disable cross-tool linking (standalone mode)\n'
  wf_msgln install.usage.opt_help
}

_trim_ws() {
  local s="${1:-}"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s\n' "$s"
}

_shell_quote() {
  local s="${1-}"
  local sq
  if [ -z "$s" ]; then
    printf "''"
    return 0
  fi
  case "$s" in
    *[!A-Za-z0-9_.,:/=@+-]*)
      sq="'\\''"
      printf "'%s'" "${s//\'/$sq}"
      ;;
    *)
      printf '%s' "$s"
      ;;
  esac
}

_csv_has() {
  local csv="${1:-}"
  local item="${2:-}"
  case ",${csv}," in
    *",${item},"*) return 0 ;;
    *) return 1 ;;
  esac
}

_resolve_cfg_path() {
  local opt_config="${1:-}"
  local opt_home="${2:-}"
  local proj_phys="${3:-}"
  if [ -n "$opt_config" ]; then
    printf '%s\n' "$opt_config"
    return 0
  fi
  if [ -n "${WORKFLOW_CONFIG:-}" ]; then
    printf '%s\n' "$WORKFLOW_CONFIG"
    return 0
  fi
  if [ -n "$proj_phys" ]; then
    printf '%s/.workflow/roles.conf\n' "${proj_phys%/}"
    return 0
  fi
  if [ -n "$opt_home" ]; then
    printf '%s/.config/workflow/roles.conf\n' "${opt_home%/}"
    return 0
  fi
  wf_config_path
}

_normalize_and_validate_agents_csv() {
  local raw_csv="${1:-}"
  local rest token result=""

  if [ -z "$raw_csv" ]; then
    printf 'Error: agents list cannot be empty\n' >&2
    return 2
  fi
  case ",${raw_csv}," in
    *,,*)
      printf 'Error: empty agent entry in "%s"\n' "$raw_csv" >&2
      return 2
      ;;
  esac

  rest="${raw_csv},"
  while [ -n "$rest" ]; do
    token="${rest%%,*}"
    rest="${rest#*,}"
    token=$(_trim_ws "$token")
    if [ -z "$token" ]; then
      printf 'Error: empty agent entry in "%s"\n' "$raw_csv" >&2
      return 2
    fi
    if ! wf_agent_exists "$token"; then
      printf 'Error: unknown or unregistered agent "%s"\n' "$token" >&2
      return 2
    fi
    if ! _csv_has "$result" "$token"; then
      if [ -z "$result" ]; then
        result="$token"
      else
        result="${result},${token}"
      fi
    fi
  done

  if [ -z "$result" ]; then
    printf 'Error: agents list cannot be empty\n' >&2
    return 2
  fi
  printf '%s\n' "$result"
}

_validate_role_in_agents() {
  local role_name="$1"
  local agent_id="$2"
  local agents_csv="$3"

  if [ -z "$agent_id" ]; then
    printf 'Error: role "%s" cannot be empty\n' "$role_name" >&2
    return 2
  fi
  if ! wf_agent_exists "$agent_id"; then
    printf 'Error: unknown agent "%s" for role "%s"\n' "$agent_id" "$role_name" >&2
    return 2
  fi
  if ! _csv_has "$agents_csv" "$agent_id"; then
    printf 'Error: role "%s" agent "%s" is not in selected agents (%s)\n' "$role_name" "$agent_id" "$agents_csv" >&2
    return 2
  fi
  return 0
}

_normalize_skills_csv() {
  local raw_csv="${1:-}"
  local rest token result=""

  if [ -z "$raw_csv" ]; then
    printf 'Error: skills list cannot be empty\n' >&2
    return 2
  fi
  case ",${raw_csv}," in
    *,,*)
      printf 'Error: empty skill entry in "%s"\n' "$raw_csv" >&2
      return 2
      ;;
  esac

  rest="${raw_csv},"
  while [ -n "$rest" ]; do
    token="${rest%%,*}"
    rest="${rest#*,}"
    token=$(_trim_ws "$token")
    if [ -z "$token" ]; then
      printf 'Error: empty skill entry in "%s"\n' "$raw_csv" >&2
      return 2
    fi
    if ! _csv_has "$result" "$token"; then
      if [ -z "$result" ]; then
        result="$token"
      else
        result="${result},${token}"
      fi
    fi
  done

  if ! wf_validate_skills_csv "$REPO_ROOT" "$result"; then
    return 2
  fi
  printf '%s\n' "$result"
}

_validate_rag_repo_url() {
  local url="${1:-}"
  if [ -z "$url" ]; then
    printf 'Error: --rag-repo-url cannot be empty\n' >&2
    return 2
  fi
  case "$url" in
    -*)
      printf 'Error: --rag-repo-url cannot start with "-": %s\n' "$url" >&2
      return 2
      ;;
  esac
  if ! _wf_value_is_safe "$url"; then
    printf 'Error: unsafe character ($ or backtick or CR) in --rag-repo-url\n' >&2
    return 2
  fi
  case "$url" in
    *\"*|*[[:cntrl:]]*)
      printf 'Error: --rag-repo-url contains disallowed characters\n' >&2
      return 2
      ;;
  esac
  case "$url" in
    [A-Za-z]:/*|[A-Za-z]:\\*)
      url=$(wf_norm_path "$url")
      ;;
    *\\*)
      printf 'Error: --rag-repo-url contains disallowed characters\n' >&2
      return 2
      ;;
  esac
  case "$url" in
    https://?*|ssh://?*|git@?*:?*)
      case "$url" in
        *[[:space:]]*)
          printf 'Error: --rag-repo-url cannot contain whitespace\n' >&2
          return 2
          ;;
      esac
      return 0
      ;;
    file://?*|/*)
      return 0
      ;;
    *)
      printf 'Error: invalid --rag-repo-url "%s" (allowed: https://, ssh://, git@, file://, or absolute path)\n' "$url" >&2
      return 2
      ;;
  esac
}

_normalize_and_validate_rag_path() {
  local key="$1"
  local raw="${2:-}"
  local norm

  if [ -z "$raw" ]; then
    printf 'Error: %s cannot be empty\n' "$key" >&2
    return 2
  fi
  case "$raw" in
    -*)
      printf 'Error: %s cannot start with "-": %s\n' "$key" "$raw" >&2
      return 2
      ;;
  esac
  if ! _wf_value_is_safe "$raw"; then
    printf 'Error: unsafe character ($ or backtick or CR) in key "%s"\n' "$key" >&2
    return 2
  fi
  case "$raw" in
    *\"*|*[[:cntrl:]]*)
      printf 'Error: %s contains disallowed characters (quote, backslash, or control char)\n' "$key" >&2
      return 2
      ;;
  esac
  case "$raw" in
    [A-Za-z]:/*|[A-Za-z]:\\*)
      raw=$(wf_norm_path "$raw")
      ;;
    *\\*)
      printf 'Error: %s contains disallowed characters (quote, backslash, or control char)\n' "$key" >&2
      return 2
      ;;
  esac

  case "$raw" in
    /*) norm=$(_wf_lex_norm_path "$raw") ;;
    *) norm=$(_wf_lex_norm_path "${PWD%/}/${raw}") ;;
  esac

  _wf_rag_path_is_valid "$key" "$norm" || return 2
  printf '%s\n' "$norm"
}

_normalize_and_validate_ac_path() {
  local key="$1"
  local raw="${2:-}"
  local norm
  local sq="'"

  if [ -z "$raw" ]; then
    return 0
  fi

  case "$raw" in
    [A-Za-z]:/*|[A-Za-z]:\\*)
      if ! _wf_value_is_safe "$raw"; then
        wf_msgln install.ac.invalid_path "$key" "$raw" >&2
        return 2
      fi
      case "$raw" in
        *\"*|*"$sq"*|*[[:cntrl:]]*)
          wf_msgln install.ac.invalid_path "$key" "$raw" >&2
          return 2
          ;;
      esac
      raw=$(wf_norm_path "$raw")
      ;;
  esac

  if ! _wf_ac_path_is_valid "$key" "$raw" 2>/dev/null; then
    wf_msgln install.ac.invalid_path "$key" "$raw" >&2
    return 2
  fi

  norm=$(_wf_lex_norm_path "$raw")
  if ! _wf_ac_path_is_valid "$key" "$norm" 2>/dev/null; then
    wf_msgln install.ac.invalid_path "$key" "$norm" >&2
    return 2
  fi

  printf '%s\n' "$norm"
}

_dir_is_empty() {
  local d="$1"
  local count
  [ -d "$d" ] || return 1
  count=$(find "$d" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l | tr -d ' ')
  [ "$count" -eq 0 ]
}

run_status() {
  local cfg_path="$1"
  local opt_home="$2"
  local proj_phys="${3:-}"
  local cfg_repo_root cfg_agents cfg_host cfg_planner cfg_auditor cfg_reviewer cfg_skills
  local cfg_isolation cfg_inline_budget
  local cfg_pi_family cfg_pi_tier_high cfg_pi_tier_fast cfg_pi_tier_lite pi_mcp_avail
  local cfg_rag_root cfg_rag_db harness_state rag_mode mcp_state mcp_rc mcp_cfg_path
  local cfg_ac_root cfg_ac_python cfg_ac_config_dir cfg_ac_local_config
  local ac_mcp_state ac_mcp_rc ac_mcp_cfg_path ac_doc_raw ac_doc_state ac_doc_detail
  local rest_agents agent rest_skills skill skills_dir agent_subdir src_dir target_path state

  if [ ! -f "$cfg_path" ]; then
    printf 'Status: not installed (config file missing: %s)\n' "$cfg_path" >&2
    return 2
  fi

  wf_cfg_validate "$cfg_path" || return 2

  cfg_repo_root=$(wf_cfg_get "$cfg_path" repo_root) || return 2
  cfg_agents=$(wf_cfg_get "$cfg_path" agents) || return 2
  cfg_host=$(wf_cfg_get "$cfg_path" role.host) || return 2
  cfg_planner=$(wf_cfg_get "$cfg_path" role.planner) || return 2
  cfg_auditor=$(wf_cfg_get "$cfg_path" role.auditor) || return 2
  cfg_reviewer=$(wf_cfg_get "$cfg_path" role.reviewer || true)
  cfg_skills=$(wf_cfg_get "$cfg_path" skills || true)
  cfg_isolation=$(wf_cfg_get "$cfg_path" isolation || true)
  cfg_inline_budget=$(wf_cfg_get "$cfg_path" inline_budget || true)
  cfg_pi_family=$(wf_cfg_get "$cfg_path" pi_family || true)
  cfg_pi_tier_high=$(wf_cfg_get "$cfg_path" pi_tier_high || true)
  cfg_pi_tier_fast=$(wf_cfg_get "$cfg_path" pi_tier_fast || true)
  cfg_pi_tier_lite=$(wf_cfg_get "$cfg_path" pi_tier_lite || true)
  cfg_rag_root=$(wf_cfg_get "$cfg_path" rag_harness_root || true)
  cfg_rag_db=$(wf_cfg_get "$cfg_path" rag_db_path || true)
  cfg_ac_root=$(wf_cfg_get "$cfg_path" ac_root || true)
  cfg_ac_python=$(wf_cfg_get "$cfg_path" ac_python || true)
  cfg_ac_config_dir=$(wf_cfg_get "$cfg_path" ac_config_dir || true)
  cfg_ac_local_config=$(wf_cfg_get "$cfg_path" ac_local_config || true)

  printf 'Config: %s\n' "$cfg_path"
  printf 'repo_root: %s\n' "$cfg_repo_root"
  printf 'agents: %s\n' "$cfg_agents"
  printf 'role.host: %s\n' "$cfg_host"
  printf 'role.planner: %s\n' "$cfg_planner"
  printf 'role.auditor: %s\n' "$cfg_auditor"
  if [ -n "$cfg_reviewer" ]; then
    printf 'role.reviewer: %s\n' "$cfg_reviewer"
  else
    printf 'role.reviewer: %s (default: same as auditor)\n' "$cfg_auditor"
  fi
  printf 'skills: %s\n' "${cfg_skills:-<none>}"
  if [ -n "$cfg_isolation" ]; then
    printf 'isolation: %s\n' "$cfg_isolation"
  fi
  if [ -n "$cfg_inline_budget" ]; then
    printf 'inline_budget: %s\n' "$cfg_inline_budget"
  fi
  if _csv_has "$cfg_agents" "pi" || [ -n "$cfg_pi_family" ] || [ -n "$cfg_pi_tier_high" ] || [ -n "$cfg_pi_tier_fast" ] || [ -n "$cfg_pi_tier_lite" ]; then
    if [ -n "$cfg_pi_family" ]; then
      printf 'pi_family: %s\n' "$cfg_pi_family"
    elif _csv_has "$cfg_agents" "pi"; then
      printf 'pi_family: claude (default)\n'
    fi
    if [ -n "$cfg_pi_tier_high" ]; then
      printf 'pi_tier_high: %s\n' "$cfg_pi_tier_high"
    fi
    if [ -n "$cfg_pi_tier_fast" ]; then
      printf 'pi_tier_fast: %s\n' "$cfg_pi_tier_fast"
    fi
    if [ -n "$cfg_pi_tier_lite" ]; then
      printf 'pi_tier_lite: %s\n' "$cfg_pi_tier_lite"
    fi
    if _csv_has "$cfg_agents" "pi"; then
      pi_mcp_avail=$(wf_pi_mcp_available "$opt_home" 2>/dev/null || printf '0\n')
      if [ "$pi_mcp_avail" = "1" ]; then
        printf 'pi_mcp_adapter: available\n'
      else
        printf 'pi_mcp_adapter: unavailable (CLI prefetch fallback)\n'
      fi
    fi
  fi
  printf 'Symlinks:\n'

  if [ -n "$cfg_skills" ]; then
    rest_agents="${cfg_agents},"
    while [ -n "$rest_agents" ]; do
      agent="${rest_agents%%,*}"
      rest_agents="${rest_agents#*,}"
      [ -n "$agent" ] || continue
      if [ -n "$proj_phys" ]; then
        wf_load_agent "$agent" || return 2
        agent_subdir=$("agent_${agent}_skills_subdir") || return 2
        agent_subdir="${agent_subdir#/}"
        agent_subdir=$(_wf_strip_trailing_slash "$agent_subdir")
        skills_dir="${proj_phys%/}/${agent_subdir}"
      else
        skills_dir=$(wf_agent_skills_dir "$agent" "$opt_home") || return 2
      fi
      rest_skills="${cfg_skills},"
      while [ -n "$rest_skills" ]; do
        skill="${rest_skills%%,*}"
        rest_skills="${rest_skills#*,}"
        [ -n "$skill" ] || continue
        src_dir="${cfg_repo_root%/}/${skill}/skill"
        target_path="${skills_dir%/}/${skill}"
        state=$(wf_symlink_state "$target_path" "$src_dir")
        printf '  %s/%s: %s (%s)\n' "$agent" "$skill" "$state" "$target_path"
      done
    done
  fi

  if [ -n "$cfg_rag_root" ]; then
    wf_msgln install.rag.status_header
    printf '  rag_harness_root: %s\n' "$cfg_rag_root"
    printf '  rag_db_path: %s\n' "${cfg_rag_db:-<none>}"
    if wf_rag_harness_ok "$cfg_rag_root"; then
      harness_state="ok"
    else
      harness_state="missing"
    fi
    printf '  harness: %s\n' "$harness_state"

    rest_agents="${cfg_agents},"
    while [ -n "$rest_agents" ]; do
      agent="${rest_agents%%,*}"
      rest_agents="${rest_agents#*,}"
      [ -n "$agent" ] || continue
      rag_mode=$(wf_agent_rag_mode "$agent") || return 2
      if [ "$rag_mode" = "mcp" ] && [ -n "$cfg_rag_db" ]; then
        if [ "$(type -t wf_rag_mcp_state 2>/dev/null || true)" = "function" ]; then
          mcp_rc=0
          mcp_state=$(wf_rag_mcp_state "$agent" "$opt_home" "$cfg_rag_root" "$cfg_rag_db" 2>/dev/null) || mcp_rc=$?
          if [ "$mcp_rc" -eq 2 ]; then
            mcp_state="invalid"
          elif [ "$mcp_rc" -ne 0 ]; then
            mcp_state="error"
          fi
          mcp_cfg_path=$(wf_rag_mcp_config_path "$agent" "$opt_home" 2>/dev/null || true)
          printf '  %s: mode=%s, mcp=%s (%s)\n' "$agent" "$rag_mode" "$mcp_state" "${mcp_cfg_path:-<unknown>}"
        else
          printf '  %s: mode=%s, mcp=unavailable\n' "$agent" "$rag_mode"
        fi
      elif [ "$rag_mode" = "mcp" ]; then
        printf '  %s: mode=%s (cli: rag_db_path unset)\n' "$agent" "$rag_mode"
      else
        printf '  %s: mode=%s\n' "$agent" "$rag_mode"
      fi
    done
  fi

  if [ -n "$cfg_ac_root" ]; then
    wf_msgln install.ac.status_header
    printf '  ac_root: %s\n' "$cfg_ac_root"
    printf '  ac_python: %s\n' "${cfg_ac_python:-<none>}"
    if [ -n "$cfg_ac_config_dir" ]; then
      printf '  ac_config_dir: %s\n' "$cfg_ac_config_dir"
    fi
    if [ -n "$cfg_ac_local_config" ]; then
      printf '  ac_local_config: %s\n' "$cfg_ac_local_config"
    fi

    rest_agents="${cfg_agents},"
    while [ -n "$rest_agents" ]; do
      agent="${rest_agents%%,*}"
      rest_agents="${rest_agents#*,}"
      [ -n "$agent" ] || continue
      if [ "$(type -t wf_ac_mcp_status 2>/dev/null || true)" = "function" ]; then
        if [ -z "$cfg_ac_python" ]; then
          printf '  %s: ac-mcp=unconfigured (ac_python unset)\n' "$agent"
        else
          ac_mcp_rc=0
          ac_mcp_state=$(wf_ac_mcp_status "$agent" "$opt_home" "$cfg_ac_root" "$cfg_ac_python" "$cfg_ac_config_dir" "$cfg_ac_local_config" 2>/dev/null) || ac_mcp_rc=$?
          if [ "$ac_mcp_rc" -eq 0 ] && [ "$ac_mcp_state" = "cli" ]; then
            printf '  %s: ac-mcp=cli\n' "$agent"
          else
            if [ "$ac_mcp_rc" -eq 2 ] || [ "$ac_mcp_rc" -eq 3 ]; then
              ac_mcp_state="invalid"
            elif [ "$ac_mcp_rc" -ne 0 ]; then
              ac_mcp_state="error"
            fi
            ac_mcp_cfg_path=$(wf_ac_mcp_config_path "$agent" "$opt_home" 2>/dev/null || true)
            printf '  %s: ac-mcp=%s (%s)\n' "$agent" "$ac_mcp_state" "${ac_mcp_cfg_path:-<unknown>}"
          fi
        fi
      else
        printf '  %s: ac-mcp=unavailable\n' "$agent"
      fi
    done

    ac_doc_raw=$(wf_ac_doctor_status "$cfg_ac_root" "$cfg_ac_python" "$cfg_ac_config_dir" "$cfg_ac_local_config" 2>/dev/null || printf 'unknown|doctor_error\n')
    ac_doc_state="${ac_doc_raw%%|*}"
    ac_doc_detail="${ac_doc_raw#*|}"
    case "$ac_doc_state" in
      clean)
        printf '  index: clean\n'
        ;;
      unknown|timeout)
        printf '  index: %s (%s)\n' "$ac_doc_state" "${ac_doc_detail:-unavailable}"
        wf_msgln install.ac.status_index_hint
        ;;
      "")
        printf '  index: unknown (empty)\n'
        wf_msgln install.ac.status_index_hint
        ;;
      *)
        if [ -n "$ac_doc_detail" ] && [ "$ac_doc_detail" != "ok" ]; then
          printf '  index: %s (%s)\n' "$ac_doc_state" "$ac_doc_detail"
        else
          printf '  index: %s\n' "$ac_doc_state"
        fi
        wf_msgln install.ac.status_index_hint
        ;;
    esac
  fi
  return 0
}

DEFAULT_RAG_REPO_URL="https://github.com/slam0504/rag-harness.git"

opt_agents=""
opt_host=""
opt_planner=""
opt_auditor=""
opt_reviewer=""
opt_skills=""
opt_home=""
opt_project_dir=""
opt_copy=0
opt_isolation=""
opt_config=""
opt_pi_family=""
opt_pi_tier_high=""
opt_pi_tier_fast=""
opt_pi_tier_lite=""
opt_with_rag=""
opt_rag_db=""
opt_rag_repo_url=""
opt_ac_root=""
opt_ac_python=""
opt_ac_config_dir=""
opt_ac_local_config=""
has_opt_home=0
has_opt_project_dir=0
has_opt_isolation=0
has_opt_pi_family=0
has_opt_pi_tier_high=0
has_opt_pi_tier_fast=0
has_opt_pi_tier_lite=0
has_opt_with_rag=0
has_opt_rag_db=0
has_opt_rag_repo_url=0
has_opt_ac_root=0
has_opt_ac_python=0
has_opt_ac_config_dir=0
has_opt_ac_local_config=0
opt_non_interactive=0
opt_dry_run=0
opt_backup=0
opt_status=0
opt_link=0
opt_no_link=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --agents)
      [ "$#" -ge 2 ] || { printf 'Error: --agents requires a value\n' >&2; exit 1; }
      opt_agents="$2"
      shift 2
      ;;
    --host)
      [ "$#" -ge 2 ] || { printf 'Error: --host requires a value\n' >&2; exit 1; }
      opt_host="$2"
      shift 2
      ;;
    --planner)
      [ "$#" -ge 2 ] || { printf 'Error: --planner requires a value\n' >&2; exit 1; }
      opt_planner="$2"
      shift 2
      ;;
    --auditor)
      [ "$#" -ge 2 ] || { printf 'Error: --auditor requires a value\n' >&2; exit 1; }
      opt_auditor="$2"
      shift 2
      ;;
    --reviewer)
      [ "$#" -ge 2 ] || { printf 'Error: --reviewer requires a value\n' >&2; exit 1; }
      opt_reviewer="$2"
      shift 2
      ;;
    --skills)
      [ "$#" -ge 2 ] || { printf 'Error: --skills requires a value\n' >&2; exit 1; }
      opt_skills="$2"
      shift 2
      ;;
    --home)
      [ "$#" -ge 2 ] || { printf 'Error: --home requires a value\n' >&2; exit 1; }
      has_opt_home=1
      opt_home=$(_wf_norm_win_drive_path "$2")
      shift 2
      ;;
    --project-dir)
      [ "$#" -ge 2 ] || { printf 'Error: --project-dir requires a value\n' >&2; exit 2; }
      has_opt_project_dir=1
      opt_project_dir=$(_wf_norm_win_drive_path "$2")
      shift 2
      ;;
    --copy)
      opt_copy=1
      shift
      ;;
    --isolation)
      [ "$#" -ge 2 ] || { printf 'Error: --isolation requires a value\n' >&2; exit 2; }
      has_opt_isolation=1
      opt_isolation="$2"
      shift 2
      ;;
    --config)
      [ "$#" -ge 2 ] || { printf 'Error: --config requires a value\n' >&2; exit 1; }
      opt_config=$(_wf_norm_win_drive_path "$2")
      shift 2
      ;;
    --pi-family)
      [ "$#" -ge 2 ] || { printf 'Error: --pi-family requires a value\n' >&2; exit 2; }
      wf_pi_valid_family "$2" || exit 2
      has_opt_pi_family=1
      opt_pi_family="$2"
      shift 2
      ;;
    --pi-tier-high)
      [ "$#" -ge 2 ] || { printf 'Error: --pi-tier-high requires a value\n' >&2; exit 2; }
      wf_pi_validate_model "$2" || exit 2
      has_opt_pi_tier_high=1
      opt_pi_tier_high="$2"
      shift 2
      ;;
    --pi-tier-fast)
      [ "$#" -ge 2 ] || { printf 'Error: --pi-tier-fast requires a value\n' >&2; exit 2; }
      wf_pi_validate_model "$2" || exit 2
      has_opt_pi_tier_fast=1
      opt_pi_tier_fast="$2"
      shift 2
      ;;
    --pi-tier-lite)
      [ "$#" -ge 2 ] || { printf 'Error: --pi-tier-lite requires a value\n' >&2; exit 2; }
      wf_pi_validate_model "$2" || exit 2
      has_opt_pi_tier_lite=1
      opt_pi_tier_lite="$2"
      shift 2
      ;;
    --with-rag)
      [ "$#" -ge 2 ] || { printf 'Error: --with-rag requires a value\n' >&2; exit 1; }
      has_opt_with_rag=1
      opt_with_rag="$2"
      shift 2
      ;;
    --rag-db)
      [ "$#" -ge 2 ] || { printf 'Error: --rag-db requires a value\n' >&2; exit 1; }
      has_opt_rag_db=1
      opt_rag_db="$2"
      shift 2
      ;;
    --rag-repo-url)
      [ "$#" -ge 2 ] || { printf 'Error: --rag-repo-url requires a value\n' >&2; exit 1; }
      has_opt_rag_repo_url=1
      opt_rag_repo_url="$2"
      shift 2
      ;;
    --ac-root)
      [ "$#" -ge 2 ] || { wf_msgln install.ac.empty_flag "--ac-root" >&2; exit 2; }
      has_opt_ac_root=1
      opt_ac_root="$2"
      shift 2
      ;;
    --ac-python)
      [ "$#" -ge 2 ] || { wf_msgln install.ac.empty_flag "--ac-python" >&2; exit 2; }
      has_opt_ac_python=1
      opt_ac_python="$2"
      shift 2
      ;;
    --ac-config-dir)
      [ "$#" -ge 2 ] || { wf_msgln install.ac.empty_flag "--ac-config-dir" >&2; exit 2; }
      has_opt_ac_config_dir=1
      opt_ac_config_dir="$2"
      shift 2
      ;;
    --ac-local-config)
      [ "$#" -ge 2 ] || { wf_msgln install.ac.empty_flag "--ac-local-config" >&2; exit 2; }
      has_opt_ac_local_config=1
      opt_ac_local_config="$2"
      shift 2
      ;;
    --non-interactive)
      opt_non_interactive=1
      shift
      ;;
    --dry-run)
      opt_dry_run=1
      shift
      ;;
    --backup)
      opt_backup=1
      shift
      ;;
    --status)
      opt_status=1
      shift
      ;;
    --link)
      opt_link=1
      shift
      ;;
    --no-link)
      opt_no_link=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Error: unknown option "%s"\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ "$opt_copy" -eq 1 ] && [ "$has_opt_project_dir" -eq 0 ]; then
  printf 'Error: --copy requires --project-dir <dir>\n' >&2
  exit 2
fi

if [ "$has_opt_project_dir" -eq 1 ] && [ "$has_opt_home" -eq 1 ]; then
  printf 'Error: --project-dir cannot be used together with --home\n' >&2
  exit 2
fi

if [ "$has_opt_isolation" -eq 1 ]; then
  if [ -z "$opt_isolation" ] || ! wf_valid_isolation "$opt_isolation"; then
    printf 'Error: invalid --isolation "%s" (expected auto|external-cli|host-subtask)\n' "$opt_isolation" >&2
    exit 2
  fi
fi

proj_phys=""
if [ "$has_opt_project_dir" -eq 1 ]; then
  if [ -z "$opt_project_dir" ]; then
    printf 'Error: --project-dir cannot be empty\n' >&2
    exit 2
  fi
  if ! _wf_value_is_safe "$opt_project_dir"; then
    printf 'Error: unsafe character ($ or backtick or CR) in --project-dir\n' >&2
    exit 2
  fi
  case "$opt_project_dir" in
    *\"*|*\\*|*[[:cntrl:]]*)
      printf 'Error: --project-dir contains disallowed characters\n' >&2
      exit 2
      ;;
  esac
  if [ "$opt_dry_run" -eq 0 ] && [ "$opt_status" -eq 0 ]; then
    if [ ! -e "$opt_project_dir" ] && [ ! -L "$opt_project_dir" ]; then
      mkdir -p "$opt_project_dir" || exit 1
    elif [ ! -d "$opt_project_dir" ]; then
      printf 'Error: --project-dir is not a directory: %s\n' "$opt_project_dir" >&2
      exit 2
    fi
  fi
  proj_phys=$(_wf_resolve_dir_phys "$opt_project_dir") || {
    printf 'Error: failed to resolve --project-dir "%s"\n' "$opt_project_dir" >&2
    exit 2
  }
  if [ -e "$proj_phys" ] && [ ! -d "$proj_phys" ]; then
    printf 'Error: --project-dir is not a directory: %s\n' "$opt_project_dir" >&2
    exit 2
  fi
fi

cfg_path=$(_resolve_cfg_path "$opt_config" "$opt_home" "$proj_phys")
if [ -n "$cfg_path" ]; then
  cfg_path=$(_wf_strip_trailing_slash "$cfg_path")
fi

if [ "$opt_status" -eq 1 ]; then
  run_status "$cfg_path" "$opt_home" "$proj_phys"
  exit $?
fi

has_explicit_rag_flag=0
if [ "$has_opt_with_rag" -eq 1 ]; then
  case "$opt_with_rag" in
    none|NONE|no|NO|0) ;;
    *) has_explicit_rag_flag=1 ;;
  esac
fi
if [ "$has_opt_rag_db" -eq 1 ] || [ "$has_opt_rag_repo_url" -eq 1 ]; then
  has_explicit_rag_flag=1
fi

has_explicit_ac_flag=0
if [ "$has_opt_ac_root" -eq 1 ] || [ "$has_opt_ac_python" -eq 1 ] \
  || [ "$has_opt_ac_config_dir" -eq 1 ] || [ "$has_opt_ac_local_config" -eq 1 ]; then
  has_explicit_ac_flag=1
fi

has_any_explicit_link_flag=0
if [ "$has_explicit_rag_flag" -eq 1 ] || [ "$has_explicit_ac_flag" -eq 1 ]; then
  has_any_explicit_link_flag=1
fi

if [ "$opt_link" -eq 1 ] && [ "$opt_no_link" -eq 1 ]; then
  printf 'Error: --link and --no-link are mutually exclusive\n' >&2
  exit 2
fi
if [ "$opt_no_link" -eq 1 ] && [ "$has_any_explicit_link_flag" -eq 1 ]; then
  printf 'Error: --no-link cannot be used together with link flags (--with-rag, --rag-db, --ac-*)\n' >&2
  exit 2
fi

if [ "$has_opt_with_rag" -eq 0 ]; then
  if [ "$has_opt_rag_db" -eq 1 ] || [ "$has_opt_rag_repo_url" -eq 1 ]; then
    printf 'Error: --rag-db and --rag-repo-url require --with-rag (RAG enabled)\n' >&2
    exit 2
  fi
fi

if [ "$has_opt_with_rag" -eq 1 ] && [ -z "$opt_with_rag" ]; then
  printf 'Error: --with-rag cannot be empty\n' >&2
  exit 2
fi
if [ "$has_opt_rag_db" -eq 1 ] && [ -z "$opt_rag_db" ]; then
  printf 'Error: --rag-db cannot be empty\n' >&2
  exit 2
fi
if [ "$has_opt_rag_repo_url" -eq 1 ] && [ -z "$opt_rag_repo_url" ]; then
  printf 'Error: --rag-repo-url cannot be empty\n' >&2
  exit 2
fi

if [ "$has_opt_ac_root" -eq 1 ] && [ -z "$opt_ac_root" ]; then
  wf_msgln install.ac.empty_flag "--ac-root" >&2
  exit 2
fi
if [ "$has_opt_ac_python" -eq 1 ] && [ -z "$opt_ac_python" ]; then
  wf_msgln install.ac.empty_flag "--ac-python" >&2
  exit 2
fi
if [ "$has_opt_ac_config_dir" -eq 1 ] && [ -z "$opt_ac_config_dir" ]; then
  wf_msgln install.ac.empty_flag "--ac-config-dir" >&2
  exit 2
fi
if [ "$has_opt_ac_local_config" -eq 1 ] && [ -z "$opt_ac_local_config" ]; then
  wf_msgln install.ac.empty_flag "--ac-local-config" >&2
  exit 2
fi

ac_root=""
ac_python=""
ac_config_dir=""
ac_local_config=""
if [ "$opt_no_link" -eq 0 ] && [ -n "$cfg_path" ] && [ -f "$cfg_path" ] && [ ! -L "$cfg_path" ] && wf_cfg_validate "$cfg_path" >/dev/null 2>&1; then
  ac_root=$(wf_cfg_get "$cfg_path" ac_root 2>/dev/null || true)
  ac_python=$(wf_cfg_get "$cfg_path" ac_python 2>/dev/null || true)
  ac_config_dir=$(wf_cfg_get "$cfg_path" ac_config_dir 2>/dev/null || true)
  ac_local_config=$(wf_cfg_get "$cfg_path" ac_local_config 2>/dev/null || true)
fi

if [ "$has_opt_ac_root" -eq 1 ]; then
  ac_root="$opt_ac_root"
fi
if [ "$has_opt_ac_python" -eq 1 ]; then
  ac_python="$opt_ac_python"
fi
if [ "$has_opt_ac_config_dir" -eq 1 ]; then
  ac_config_dir="$opt_ac_config_dir"
fi
if [ "$has_opt_ac_local_config" -eq 1 ]; then
  ac_local_config="$opt_ac_local_config"
fi

if [ -n "$ac_python" ] || [ -n "$ac_config_dir" ] || [ -n "$ac_local_config" ]; then
  if [ -z "$ac_root" ]; then
    wf_msgln install.ac.missing_root >&2
    exit 2
  fi
fi

ac_root=$(_normalize_and_validate_ac_path "ac_root" "$ac_root") || exit $?
ac_python=$(_normalize_and_validate_ac_path "ac_python" "$ac_python") || exit $?
ac_config_dir=$(_normalize_and_validate_ac_path "ac_config_dir" "$ac_config_dir") || exit $?
ac_local_config=$(_normalize_and_validate_ac_path "ac_local_config" "$ac_local_config") || exit $?

# Non-TTY open idle pipe guard: avoid blocking on read when stdin is not a TTY
# and has no immediately buffered data/EOF (preserves piped-script tests).
_WF_STDIN_TIMED_OUT=0
_wf_read_line() {
  local _var="$1"
  local _val=""
  if [ -t 0 ]; then
    if IFS= read -r _val; then
      printf -v "$_var" '%s' "$_val"
      return 0
    fi
    printf -v "$_var" '%s' ""
    return 1
  fi
  if [ "${_WF_STDIN_TIMED_OUT:-0}" -eq 1 ]; then
    printf -v "$_var" '%s' ""
    return 1
  fi
  if command -v python3 >/dev/null 2>&1; then
    if ! python3 -c 'import select, sys; r, _, _ = select.select([0], [], [], 0.05); sys.exit(0 if r else 1)' 2>/dev/null; then
      _WF_STDIN_TIMED_OUT=1
      printf -v "$_var" '%s' ""
      return 1
    fi
  fi
  local _rc=0
  IFS= read -r -t 1 _val || _rc=$?
  if [ "$_rc" -ne 0 ]; then
    _WF_STDIN_TIMED_OUT=1
    printf -v "$_var" '%s' ""
    return 1
  fi
  printf -v "$_var" '%s' "$_val"
  return 0
}

if [ "$opt_non_interactive" -eq 0 ] && [ ! -t 0 ]; then
  if command -v python3 >/dev/null 2>&1; then
    if ! python3 -c 'import select, sys; r, _, _ = select.select([0], [], [], 0.05); sys.exit(0 if r else 1)' 2>/dev/null; then
      opt_non_interactive=1
    fi
  fi
fi

if [ "$opt_non_interactive" -eq 1 ]; then
  if [ -z "$opt_agents" ]; then
    printf 'Error: --non-interactive requires --agents <csv>\n' >&2
    exit 2
  fi
  agents_csv=$(_normalize_and_validate_agents_csv "$opt_agents") || exit $?
else
  # Interactive mode
  avail_agents=()
  idx=0
  wf_msgln install.prompt.available_agents
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    avail_agents[$idx]="$id"
    idx=$((idx + 1))
    wf_load_agent "$id" || exit 2
    label=$("agent_${id}_label")
    cli_bin=$("agent_${id}_cli_bin")
    if wf_resolve_cli_bin "$cli_bin" >/dev/null 2>&1; then
      cli_state=$(wf_msg install.prompt.cli_found)
    else
      cli_state=$(wf_msg install.prompt.cli_not_found)
    fi
    printf '  %d) %s - %s [cli: %s (%s)]\n' "$idx" "$id" "$label" "$cli_bin" "$cli_state"
  done < <(wf_agent_list)

  if [ "${#avail_agents[@]}" -eq 0 ]; then
    printf 'Error: no registered agents found\n' >&2
    exit 2
  fi

  if [ -n "$opt_agents" ]; then
    agents_csv=$(_normalize_and_validate_agents_csv "$opt_agents") || exit $?
  else
    wf_msg install.prompt.select_agents
    if ! _wf_read_line raw_agents; then
      printf '\nError: failed to read agent selection from stdin\n' >&2
      exit 2
    fi
    raw_agents=$(_trim_ws "$raw_agents")
    if [ -z "$raw_agents" ]; then
      printf 'Error: agent selection cannot be empty\n' >&2
      exit 2
    fi
    case ",${raw_agents}," in
      *,,*)
        printf 'Error: empty agent entry in "%s"\n' "$raw_agents" >&2
        exit 2
        ;;
    esac

    mapped_agents=""
    rest_sel="${raw_agents},"
    while [ -n "$rest_sel" ]; do
      tok="${rest_sel%%,*}"
      rest_sel="${rest_sel#*,}"
      tok=$(_trim_ws "$tok")
      if [ -z "$tok" ]; then
        printf 'Error: empty agent entry in "%s"\n' "$raw_agents" >&2
        exit 2
      fi
      case "$tok" in
        *[!0-9]*)
          mapped_tok="$tok"
          ;;
        *)
          if [ "$tok" -ge 1 ] && [ "$tok" -le "${#avail_agents[@]}" ]; then
            mapped_tok="${avail_agents[$((tok - 1))]}"
          else
            printf 'Error: agent selection number "%s" out of range (1-%d)\n' "$tok" "${#avail_agents[@]}" >&2
            exit 2
          fi
          ;;
      esac
      if [ -z "$mapped_agents" ]; then
        mapped_agents="$mapped_tok"
      else
        mapped_agents="${mapped_agents},${mapped_tok}"
      fi
    done
    agents_csv=$(_normalize_and_validate_agents_csv "$mapped_agents") || exit $?
  fi
fi

assign_out=$(wf_default_assignment "$agents_csv") || exit 2
def_host=$(printf '%s\n' "$assign_out" | sed -n 's/^host=//p')
def_planner=$(printf '%s\n' "$assign_out" | sed -n 's/^planner=//p')
def_auditor=$(printf '%s\n' "$assign_out" | sed -n 's/^auditor=//p')

if ! _csv_has "$agents_csv" "pi"; then
  if [ "$has_opt_pi_family" -eq 1 ] || [ "$has_opt_pi_tier_high" -eq 1 ] || [ "$has_opt_pi_tier_fast" -eq 1 ] || [ "$has_opt_pi_tier_lite" -eq 1 ]; then
    printf 'Error: --pi-family and --pi-tier-* require pi to be included in --agents\n' >&2
    exit 2
  fi
fi

pi_family=""
pi_tier_high=""
pi_tier_fast=""
pi_tier_lite=""
if _csv_has "$agents_csv" "pi"; then
  existing_pi_family=""
  existing_pi_tier_high=""
  existing_pi_tier_fast=""
  existing_pi_tier_lite=""
  if [ -n "$cfg_path" ] && [ -f "$cfg_path" ] && [ ! -L "$cfg_path" ] && wf_cfg_validate "$cfg_path" >/dev/null 2>&1; then
    existing_pi_family=$(wf_cfg_get "$cfg_path" pi_family 2>/dev/null || true)
    existing_pi_tier_high=$(wf_cfg_get "$cfg_path" pi_tier_high 2>/dev/null || true)
    existing_pi_tier_fast=$(wf_cfg_get "$cfg_path" pi_tier_fast 2>/dev/null || true)
    existing_pi_tier_lite=$(wf_cfg_get "$cfg_path" pi_tier_lite 2>/dev/null || true)
  fi

  if [ "$has_opt_pi_family" -eq 1 ]; then
    d_pi_family="$opt_pi_family"
  elif [ -n "${WORKFLOW_PI_FAMILY:-}" ]; then
    wf_pi_valid_family "$WORKFLOW_PI_FAMILY" || exit 2
    d_pi_family="$WORKFLOW_PI_FAMILY"
  elif [ -n "$existing_pi_family" ]; then
    d_pi_family="$existing_pi_family"
  else
    d_pi_family="claude"
  fi

  if [ "$has_opt_pi_tier_high" -eq 1 ]; then
    d_pi_tier_high="$opt_pi_tier_high"
  elif [ -n "${WORKFLOW_PI_TIER_HIGH:-}" ]; then
    wf_pi_validate_model "$WORKFLOW_PI_TIER_HIGH" || exit 2
    d_pi_tier_high="$WORKFLOW_PI_TIER_HIGH"
  else
    d_pi_tier_high="$existing_pi_tier_high"
  fi

  if [ "$has_opt_pi_tier_fast" -eq 1 ]; then
    d_pi_tier_fast="$opt_pi_tier_fast"
  elif [ -n "${WORKFLOW_PI_TIER_FAST:-}" ]; then
    wf_pi_validate_model "$WORKFLOW_PI_TIER_FAST" || exit 2
    d_pi_tier_fast="$WORKFLOW_PI_TIER_FAST"
  else
    d_pi_tier_fast="$existing_pi_tier_fast"
  fi

  if [ "$has_opt_pi_tier_lite" -eq 1 ]; then
    d_pi_tier_lite="$opt_pi_tier_lite"
  elif [ -n "${WORKFLOW_PI_TIER_LITE:-}" ]; then
    wf_pi_validate_model "$WORKFLOW_PI_TIER_LITE" || exit 2
    d_pi_tier_lite="$WORKFLOW_PI_TIER_LITE"
  else
    d_pi_tier_lite="$existing_pi_tier_lite"
  fi
fi

rag_enabled=0
rag_harness_root=""
rag_db_path=""
rag_repo_url="$DEFAULT_RAG_REPO_URL"
if [ "$has_opt_with_rag" -eq 1 ]; then
  rag_enabled=1
  rag_harness_root="$opt_with_rag"
  rag_db_path="$opt_rag_db"
  if [ "$has_opt_rag_repo_url" -eq 1 ]; then
    case "$opt_rag_repo_url" in
      [A-Za-z]:/*|[A-Za-z]:\\*)
        rag_repo_url=$(_wf_norm_win_drive_path "$opt_rag_repo_url")
        ;;
      *)
        rag_repo_url="$opt_rag_repo_url"
        ;;
    esac
  fi
fi

if [ "$opt_non_interactive" -eq 1 ]; then
  host="${opt_host:-$def_host}"
  planner="${opt_planner:-$def_planner}"
  auditor="${opt_auditor:-$def_auditor}"
  reviewer="$opt_reviewer"
  if [ -n "$opt_skills" ]; then
    skills_csv=$(_normalize_skills_csv "$opt_skills") || exit $?
  else
    skills_csv="$WF_ALL_SKILLS"
  fi
  if _csv_has "$agents_csv" "pi"; then
    pi_family="$d_pi_family"
    pi_tier_high="$d_pi_tier_high"
    pi_tier_fast="$d_pi_tier_fast"
    pi_tier_lite="$d_pi_tier_lite"
  fi
else
  wf_msgln install.prompt.default_roles "$def_host" "$def_planner" "$def_auditor"
  case "$agents_csv" in
    *,*) ;;
    *)
      wf_msgln install.prompt.single_agent_notice "$agents_csv"
      ;;
  esac

  d_host="${opt_host:-$def_host}"
  d_planner="${opt_planner:-$def_planner}"
  d_auditor="${opt_auditor:-$def_auditor}"

  wf_msg install.prompt.role_host "$d_host"
  _wf_read_line ans_host || true
  ans_host=$(_trim_ws "$ans_host")
  host="${ans_host:-$d_host}"
  _validate_role_in_agents "host" "$host" "$agents_csv" || exit $?

  wf_msg install.prompt.role_planner "$d_planner"
  _wf_read_line ans_planner || true
  ans_planner=$(_trim_ws "$ans_planner")
  planner="${ans_planner:-$d_planner}"
  _validate_role_in_agents "planner" "$planner" "$agents_csv" || exit $?

  wf_msg install.prompt.role_auditor "$d_auditor"
  _wf_read_line ans_auditor || true
  ans_auditor=$(_trim_ws "$ans_auditor")
  auditor="${ans_auditor:-$d_auditor}"
  _validate_role_in_agents "auditor" "$auditor" "$agents_csv" || exit $?

  wf_msg install.prompt.role_reviewer "${opt_reviewer:-$auditor}"
  _wf_read_line ans_reviewer || true
  ans_reviewer=$(_trim_ws "$ans_reviewer")
  if [ -n "$ans_reviewer" ]; then
    reviewer="$ans_reviewer"
  else
    reviewer="$opt_reviewer"
  fi
  if [ -n "$reviewer" ]; then
    _validate_role_in_agents "reviewer" "$reviewer" "$agents_csv" || exit $?
  fi

  d_skills="${opt_skills:-$WF_ALL_SKILLS}"
  wf_msgln install.prompt.available_skills "$WF_ALL_SKILLS"
  wf_msg install.prompt.select_skills "$d_skills"
  _wf_read_line ans_skills || true
  ans_skills=$(_trim_ws "$ans_skills")
  raw_skills="${ans_skills:-$d_skills}"
  skills_csv=$(_normalize_skills_csv "$raw_skills") || exit $?

  if _csv_has "$agents_csv" "pi"; then
    printf 'Pi model family (1: claude, 2: openai, 3: gemini, 4: custom) [%s]: ' "$d_pi_family"
    ans_pi_family=""
    _wf_read_line ans_pi_family || true
    ans_pi_family=$(_trim_ws "$ans_pi_family")
    case "$ans_pi_family" in
      "") pi_family="$d_pi_family" ;;
      1) pi_family="claude" ;;
      2) pi_family="openai" ;;
      3) pi_family="gemini" ;;
      4) pi_family="custom" ;;
      *) pi_family="$ans_pi_family" ;;
    esac
    wf_pi_valid_family "$pi_family" || exit 2

    _pi_prompt_tier() {
      local t_name="$1"
      local t_def="$2"
      local ans_t=""
      if [ -n "$t_def" ]; then
        printf 'Pi tier %s model [%s] (Enter to keep, - to clear): ' "$t_name" "$t_def" >&2
      elif [ "$pi_family" = "custom" ]; then
        printf 'Pi tier %s model [unset; custom family has no default] (<provider>/<model> or Enter to skip): ' "$t_name" >&2
      else
        printf 'Pi tier %s model [%s default] (Enter for default, or <provider>/<model>): ' "$t_name" "$pi_family" >&2
      fi
      _wf_read_line ans_t || true
      ans_t=$(_trim_ws "$ans_t")
      case "$ans_t" in
        "")
          printf '%s\n' "$t_def"
          ;;
        -|none|NONE)
          printf '\n'
          ;;
        *)
          wf_pi_validate_model "$ans_t" || return 2
          printf '%s\n' "$ans_t"
          ;;
      esac
    }

    pi_tier_high=$(_pi_prompt_tier "high" "$d_pi_tier_high") || exit $?
    pi_tier_fast=$(_pi_prompt_tier "fast" "$d_pi_tier_fast") || exit $?
    pi_tier_lite=$(_pi_prompt_tier "lite" "$d_pi_tier_lite") || exit $?
  fi
fi

# Unified cross-tool linking (docs/link-contract.md)
_link_prompt_val() {
  local label="$1"
  local default_val="${2:-}"
  local raw=""
  if [ -n "$default_val" ]; then
    printf '  %s [%s] (Enter 沿用, - 清除): ' "$label" "$default_val" >&2
  else
    printf '  %s [未設定] (Enter 略過): ' "$label" >&2
  fi
  _wf_read_line raw || true
  raw=$(_trim_ws "$raw")
  case "$raw" in
    "")
      printf '%s\n' "$default_val"
      ;;
    -|none|NONE)
      printf '\n'
      ;;
    *)
      printf '%s\n' "$raw"
      ;;
  esac
}

link_effective_home="${opt_home:-${WORKFLOW_HOME:-${HOME:-}}}"
link_effective_home=$(_wf_strip_trailing_slash "$link_effective_home")
is_tty=0
if [ -t 0 ]; then
  is_tty=1
fi

if [ "$opt_no_link" -eq 1 ]; then
  rag_enabled=0
  rag_harness_root=""
  rag_db_path=""
  ac_root=""
  ac_python=""
  ac_config_dir=""
  ac_local_config=""
elif [ "$opt_non_interactive" -eq 1 ] || [ "$is_tty" -eq 0 ]; then
  if [ "$opt_link" -eq 1 ] || [ "$has_any_explicit_link_flag" -eq 1 ]; then
    det_out=$(wf_link_detect_defaults "$link_effective_home" "$REPO_ROOT" "$cfg_path" "$rag_harness_root" "$rag_db_path" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config")
    d_rag_root=$(printf '%s\n' "$det_out" | sed -n 's/^rag_harness_root=//p' | head -n 1)
    d_rag_db=$(printf '%s\n' "$det_out" | sed -n 's/^rag_db_path=//p' | head -n 1)
    d_ac_root=$(printf '%s\n' "$det_out" | sed -n 's/^ac_root=//p' | head -n 1)
    d_ac_python=$(printf '%s\n' "$det_out" | sed -n 's/^ac_python=//p' | head -n 1)
    d_ac_config_dir=$(printf '%s\n' "$det_out" | sed -n 's/^ac_config_dir=//p' | head -n 1)
    d_ac_local_config=$(printf '%s\n' "$det_out" | sed -n 's/^ac_local_config=//p' | head -n 1)

    if [ "$opt_link" -eq 1 ] || [ "$has_explicit_rag_flag" -eq 1 ]; then
      if [ -z "$rag_harness_root" ] && [ -n "$d_rag_root" ]; then
        rag_harness_root="$d_rag_root"
      fi
      if [ -n "$rag_harness_root" ]; then
        rag_enabled=1
        if [ -z "$rag_db_path" ] && [ -n "$d_rag_db" ]; then
          rag_db_path="$d_rag_db"
        fi
      fi
    fi
    if [ "$opt_link" -eq 1 ] || [ "$has_explicit_ac_flag" -eq 1 ]; then
      if [ -z "$ac_root" ] && [ -n "$d_ac_root" ]; then
        ac_root="$d_ac_root"
      fi
      if [ -n "$ac_root" ]; then
        if [ -z "$ac_python" ] && [ -n "$d_ac_python" ]; then
          ac_python="$d_ac_python"
        fi
        if [ -z "$ac_config_dir" ] && [ -n "$d_ac_config_dir" ]; then
          ac_config_dir="$d_ac_config_dir"
        fi
        if [ -z "$ac_local_config" ] && [ -n "$d_ac_local_config" ]; then
          ac_local_config="$d_ac_local_config"
        fi
      fi
    fi

    if [ "$opt_link" -eq 1 ] && [ -z "$rag_harness_root" ] && [ -z "$ac_root" ]; then
      printf 'Error: --link could not detect rag_harness_root or ac_root; pass explicit flags (--with-rag / --ac-root)\n' >&2
      exit 2
    fi
    if [ -n "$ac_root" ] && [ -z "$ac_python" ]; then
      if [ "$opt_link" -eq 1 ]; then
        printf 'Error: --link detected ac_root (%s) but could not resolve ac_python; pass --ac-python\n' "$ac_root" >&2
      else
        printf 'Error: ac_root (%s) specified but could not resolve ac_python; pass --ac-python\n' "$ac_root" >&2
      fi
      exit 2
    fi

    ac_root=$(_normalize_and_validate_ac_path "ac_root" "$ac_root") || exit $?
    ac_python=$(_normalize_and_validate_ac_path "ac_python" "$ac_python") || exit $?
    ac_config_dir=$(_normalize_and_validate_ac_path "ac_config_dir" "$ac_config_dir") || exit $?
    ac_local_config=$(_normalize_and_validate_ac_path "ac_local_config" "$ac_local_config") || exit $?
  else
    # Strict standalone default in non-interactive / non-TTY mode without link flags.
    rag_enabled=0
    rag_harness_root=""
    rag_db_path=""
    ac_root=""
    ac_python=""
    ac_config_dir=""
    ac_local_config=""
  fi
else
  # Real TTY interactive mode
  want_link=0
  if [ "$opt_link" -eq 1 ] || [ "$has_any_explicit_link_flag" -eq 1 ]; then
    want_link=1
  else
    printf '是否串接其他工具（是／否）[否]: '
    ans_link=""
    _wf_read_line ans_link || true
    ans_link=$(_trim_ws "$ans_link")
    case "$ans_link" in
      是|y|Y|yes|YES|Yes)
        want_link=1
        ;;
      *)
        want_link=0
        ;;
    esac
  fi

  if [ "$want_link" -eq 1 ]; then
    det_out=$(wf_link_detect_defaults "$link_effective_home" "$REPO_ROOT" "$cfg_path" "$rag_harness_root" "$rag_db_path" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config")
    d_rag_root=$(printf '%s\n' "$det_out" | sed -n 's/^rag_harness_root=//p' | head -n 1)
    d_rag_db=$(printf '%s\n' "$det_out" | sed -n 's/^rag_db_path=//p' | head -n 1)
    d_ac_root=$(printf '%s\n' "$det_out" | sed -n 's/^ac_root=//p' | head -n 1)
    d_ac_python=$(printf '%s\n' "$det_out" | sed -n 's/^ac_python=//p' | head -n 1)
    d_ac_config_dir=$(printf '%s\n' "$det_out" | sed -n 's/^ac_config_dir=//p' | head -n 1)
    d_ac_local_config=$(printf '%s\n' "$det_out" | sed -n 's/^ac_local_config=//p' | head -n 1)

    if [ "$has_opt_with_rag" -eq 0 ]; then
      rag_harness_root=$(_link_prompt_val "rag_harness_root" "$d_rag_root")
      case "$rag_harness_root" in
        [A-Za-z]:/*|[A-Za-z]:\\*)
          rag_harness_root=$(_wf_norm_win_drive_path "$rag_harness_root")
          ;;
      esac
    fi
    if [ -n "$rag_harness_root" ]; then
      rag_enabled=1
      if [ "$has_opt_rag_db" -eq 0 ]; then
        if [ -z "$d_rag_db" ] && [ -f "${rag_harness_root%/}/.scratch/generic-rag/index.sqlite" ]; then
          d_rag_db="${rag_harness_root%/}/.scratch/generic-rag/index.sqlite"
        fi
        rag_db_path=$(_link_prompt_val "rag_db_path" "$d_rag_db")
      fi
    else
      rag_enabled=0
      rag_db_path=""
    fi

    if [ "$has_opt_ac_root" -eq 0 ]; then
      ac_root=$(_link_prompt_val "ac_root" "$d_ac_root")
    fi
    if [ -n "$ac_root" ]; then
      if [ "$has_opt_ac_python" -eq 0 ]; then
        if [ -z "$d_ac_python" ]; then
          for _cand_py in "${ac_root%/}/.venv/bin/python" "${ac_root%/}/.venv/bin/python3"; do
            if [ -x "$_cand_py" ] && [ ! -d "$_cand_py" ] && ! _wf_is_system_python "$_cand_py"; then
              d_ac_python="$_cand_py"
              break
            fi
          done
        fi
        ac_python=$(_link_prompt_val "ac_python" "$d_ac_python")
      fi
      if [ "$has_opt_ac_config_dir" -eq 0 ]; then
        if [ -z "$d_ac_config_dir" ] && [ -d "${ac_root%/}/config" ]; then
          d_ac_config_dir="${ac_root%/}/config"
        fi
        ac_config_dir=$(_link_prompt_val "ac_config_dir" "$d_ac_config_dir")
      fi
      if [ "$has_opt_ac_local_config" -eq 0 ]; then
        ac_local_config=$(_link_prompt_val "ac_local_config" "$d_ac_local_config")
      fi
    else
      ac_python=""
      ac_config_dir=""
      ac_local_config=""
    fi

    if [ -n "$ac_python" ] || [ -n "$ac_config_dir" ] || [ -n "$ac_local_config" ]; then
      if [ -z "$ac_root" ]; then
        wf_msgln install.ac.missing_root >&2
        exit 2
      fi
    fi

    if [ -n "$ac_root" ] && [ -z "$ac_python" ]; then
      printf 'Error: ac_root is set (%s) but ac_python could not be resolved; provide --ac-python or enter a valid venv Python path.\n' "$ac_root" >&2
      exit 2
    fi

    ac_root=$(_normalize_and_validate_ac_path "ac_root" "$ac_root") || exit $?
    ac_python=$(_normalize_and_validate_ac_path "ac_python" "$ac_python") || exit $?
    ac_config_dir=$(_normalize_and_validate_ac_path "ac_config_dir" "$ac_config_dir") || exit $?
    ac_local_config=$(_normalize_and_validate_ac_path "ac_local_config" "$ac_local_config") || exit $?
  else
    rag_enabled=0
    rag_harness_root=""
    rag_db_path=""
    ac_root=""
    ac_python=""
    ac_config_dir=""
    ac_local_config=""
  fi
fi

_validate_role_in_agents "host" "$host" "$agents_csv" || exit $?
_validate_role_in_agents "planner" "$planner" "$agents_csv" || exit $?
_validate_role_in_agents "auditor" "$auditor" "$agents_csv" || exit $?
if [ -n "$reviewer" ]; then
  _validate_role_in_agents "reviewer" "$reviewer" "$agents_csv" || exit $?
fi

target_repo_root="$REPO_ROOT"
effective_isolation="${opt_isolation:-}"
effective_inline_budget=""
if [ "$has_opt_project_dir" -eq 1 ] && [ "$opt_copy" -eq 1 ]; then
  target_repo_root="${proj_phys%/}/.workflow"
  effective_isolation="${opt_isolation:-host-subtask}"
  effective_inline_budget="32768"
fi

_check_project_rel_dir_safe() {
  local base_dir="${1%/}"
  local rel_subdir="${2:-}"
  local cur rest part

  rel_subdir="${rel_subdir#/}"
  rel_subdir=$(_wf_strip_trailing_slash "$rel_subdir")
  if [ -z "$rel_subdir" ] || [ "$rel_subdir" = "." ]; then
    return 0
  fi

  cur="$base_dir"
  rest="${rel_subdir}/"
  while [ -n "$rest" ]; do
    part="${rest%%/*}"
    rest="${rest#*/}"
    [ -n "$part" ] || continue
    case "$part" in
      .|..)
        printf 'Error: unsafe relative path segment "%s" in project path "%s"\n' "$part" "${base_dir}/${rel_subdir}" >&2
        return 2
        ;;
    esac
    cur="${cur}/${part}"
    if [ -L "$cur" ]; then
      printf 'Error: unsafe symlink component in project path: %s\n' "$cur" >&2
      return 2
    fi
    if [ -e "$cur" ] && [ ! -d "$cur" ]; then
      printf 'Error: non-directory component blocks project path: %s\n' "$cur" >&2
      return 2
    fi
  done
  return 0
}

# Build install plan and run full pre-flight check before any writes
plan_sources=()
plan_targets=()
plan_link_targets=()
plan_count=0
protected_skills_dirs_nl=""

rest_agents="${agents_csv},"
while [ -n "$rest_agents" ]; do
  agent="${rest_agents%%,*}"
  rest_agents="${rest_agents#*,}"
  [ -n "$agent" ] || continue
  agent_subdir=""
  if [ "$has_opt_project_dir" -eq 1 ]; then
    wf_load_agent "$agent" || exit 2
    agent_subdir=$("agent_${agent}_skills_subdir") || exit 2
    agent_subdir="${agent_subdir#/}"
    agent_subdir=$(_wf_strip_trailing_slash "$agent_subdir")
    _check_project_rel_dir_safe "$proj_phys" "$agent_subdir" || exit 2
    skills_dir="${proj_phys%/}/${agent_subdir}"
    if ! wf_path_within_dir "$proj_phys" "$skills_dir"; then
      printf 'Error: skills directory escapes project directory: %s\n' "$skills_dir" >&2
      exit 2
    fi
  else
    skills_dir=$(wf_agent_skills_dir "$agent" "$opt_home") || exit 2
  fi
  if [ -z "$protected_skills_dirs_nl" ]; then
    protected_skills_dirs_nl="$skills_dir"
  else
    protected_skills_dirs_nl="${protected_skills_dirs_nl}"$'\n'"${skills_dir}"
  fi

  rest_skills="${skills_csv},"
  while [ -n "$rest_skills" ]; do
    skill="${rest_skills%%,*}"
    rest_skills="${rest_skills#*,}"
    [ -n "$skill" ] || continue
    repo_src_dir=$(wf_skill_source_dir "$REPO_ROOT" "$skill") || exit 2
    target_path="${skills_dir%/}/${skill}"
    if ! wf_path_within_dir "$skills_dir" "$target_path"; then
      printf 'Error: target path escapes skills directory: %s\n' "$target_path" >&2
      exit 2
    fi
    if [ "$has_opt_project_dir" -eq 1 ]; then
      if ! wf_path_within_dir "$proj_phys" "$skills_dir" || ! wf_path_within_dir "$proj_phys" "$target_path"; then
        printf 'Error: target path escapes project directory: %s\n' "$target_path" >&2
        exit 2
      fi
    fi
    if [ "$has_opt_project_dir" -eq 1 ] && [ "$opt_copy" -eq 1 ]; then
      src_dir="${target_repo_root}/${skill}/skill"
      rel_target=$(wf_rel_workflow_skill_target "$agent_subdir" "$skill")
    else
      src_dir="$repo_src_dir"
      rel_target=""
    fi
    plan_sources[$plan_count]="$src_dir"
    plan_targets[$plan_count]="$target_path"
    plan_link_targets[$plan_count]="$rel_target"
    plan_count=$((plan_count + 1))
  done
done

if [ "$has_opt_project_dir" -eq 1 ] && [ "$opt_copy" -eq 0 ] && [ -n "$cfg_path" ]; then
  case "$cfg_path" in
    /*) cfg_abs="$cfg_path" ;;
    *) cfg_abs="${PWD%/}/${cfg_path}" ;;
  esac
  cfg_abs=$(_wf_lex_norm_path "$cfg_abs")
  cfg_parent_dir=$(dirname "$cfg_abs")
  cfg_rel_parent=""
  case "$cfg_parent_dir" in
    "${proj_phys%/}")
      cfg_rel_parent="."
      ;;
    "${proj_phys%/}/"*)
      cfg_rel_parent="${cfg_parent_dir#"${proj_phys%/}/"}"
      ;;
    *)
      case "$opt_project_dir" in
        /*) opt_proj_abs="$opt_project_dir" ;;
        *) opt_proj_abs="${PWD%/}/${opt_project_dir}" ;;
      esac
      opt_proj_norm=$(_wf_lex_norm_path "$opt_proj_abs")
      case "$cfg_parent_dir" in
        "${opt_proj_norm%/}")
          cfg_rel_parent="."
          ;;
        "${opt_proj_norm%/}/"*)
          cfg_rel_parent="${cfg_parent_dir#"${opt_proj_norm%/}/"}"
          ;;
      esac
      ;;
  esac
  if [ -n "$cfg_rel_parent" ] && [ "$cfg_rel_parent" != "." ]; then
    _check_project_rel_dir_safe "$proj_phys" "$cfg_rel_parent" || exit 2
  fi
  if [ -n "$cfg_rel_parent" ] && ! wf_path_within_dir "$proj_phys" "$cfg_abs"; then
    printf 'Error: config path escapes project directory: %s\n' "$cfg_path" >&2
    exit 2
  fi
fi

# Deduplicate plan entries by target_path (keep first occurrence; Bash 3.2 compatible)
dedup_sources=()
dedup_targets=()
dedup_link_targets=()
dedup_count=0
idx=0
while [ "$idx" -lt "$plan_count" ]; do
  cand_target="${plan_targets[$idx]}"
  cand_source="${plan_sources[$idx]}"
  cand_link_target="${plan_link_targets[$idx]}"
  is_dup=0
  dup_idx=0
  while [ "$dup_idx" -lt "$dedup_count" ]; do
    if [ "${dedup_targets[$dup_idx]}" = "$cand_target" ]; then
      is_dup=1
      break
    fi
    dup_idx=$((dup_idx + 1))
  done
  if [ "$is_dup" -eq 0 ]; then
    dedup_sources[$dedup_count]="$cand_source"
    dedup_targets[$dedup_count]="$cand_target"
    dedup_link_targets[$dedup_count]="$cand_link_target"
    dedup_count=$((dedup_count + 1))
  fi
  idx=$((idx + 1))
done
if [ "$dedup_count" -gt 0 ]; then
  plan_sources=("${dedup_sources[@]}")
  plan_targets=("${dedup_targets[@]}")
  plan_link_targets=("${dedup_link_targets[@]}")
else
  plan_sources=()
  plan_targets=()
  plan_link_targets=()
fi
plan_count="$dedup_count"

_print_dry_run_config() {
  printf '[DRY-RUN] Config path: %s\n' "$cfg_path"
  printf '[DRY-RUN] Config contents:\n'
  printf '  version=1\n'
  printf '  repo_root=%s\n' "$target_repo_root"
  printf '  agents=%s\n' "$agents_csv"
  printf '  role.host=%s\n' "$host"
  printf '  role.planner=%s\n' "$planner"
  printf '  role.auditor=%s\n' "$auditor"
  if [ -n "$reviewer" ]; then
    printf '  role.reviewer=%s\n' "$reviewer"
  fi
  printf '  skills=%s\n' "$skills_csv"
  if [ -n "$effective_isolation" ]; then
    printf '  isolation=%s\n' "$effective_isolation"
  fi
  if [ -n "$effective_inline_budget" ]; then
    printf '  inline_budget=%s\n' "$effective_inline_budget"
  fi
  if [ -n "$rag_harness_root" ]; then
    printf '  rag_harness_root=%s\n' "$rag_harness_root"
  fi
  if [ -n "$rag_db_path" ]; then
    printf '  rag_db_path=%s\n' "$rag_db_path"
  fi
  if [ -n "$ac_root" ]; then
    printf '  ac_root=%s\n' "$ac_root"
  fi
  if [ -n "$ac_python" ]; then
    printf '  ac_python=%s\n' "$ac_python"
  fi
  if [ -n "$ac_config_dir" ]; then
    printf '  ac_config_dir=%s\n' "$ac_config_dir"
  fi
  if [ -n "$ac_local_config" ]; then
    printf '  ac_local_config=%s\n' "$ac_local_config"
  fi
  if [ -n "$pi_family" ]; then
    printf '  pi_family=%s\n' "$pi_family"
  fi
  if [ -n "$pi_tier_high" ]; then
    printf '  pi_tier_high=%s\n' "$pi_tier_high"
  fi
  if [ -n "$pi_tier_fast" ]; then
    printf '  pi_tier_fast=%s\n' "$pi_tier_fast"
  fi
  if [ -n "$pi_tier_lite" ]; then
    printf '  pi_tier_lite=%s\n' "$pi_tier_lite"
  fi
}

_install_cfg_state() {
  local expected_content actual_content p_cfg
  p_cfg=$(_wf_strip_trailing_slash "$cfg_path")
  if [ -z "$p_cfg" ]; then
    printf '%s\n' "missing"
    return 0
  fi
  if [ -L "$p_cfg" ]; then
    printf '%s\n' "conflict-foreign-link"
    return 0
  fi
  if [ ! -e "$p_cfg" ]; then
    printf '%s\n' "missing"
    return 0
  fi
  if [ ! -f "$p_cfg" ]; then
    printf '%s\n' "conflict-file"
    return 0
  fi
  if expected_content=$({
      wf_format_cfg_content_full "$target_repo_root" "$agents_csv" "$host" "$planner" "$auditor" "$reviewer" "$skills_csv" "$rag_harness_root" "$rag_db_path" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config" "$effective_isolation" "$effective_inline_budget"
      if [ -n "$pi_family" ]; then
        printf 'pi_family=%s\n' "$pi_family"
      fi
      if [ -n "$pi_tier_high" ]; then
        printf 'pi_tier_high=%s\n' "$pi_tier_high"
      fi
      if [ -n "$pi_tier_fast" ]; then
        printf 'pi_tier_fast=%s\n' "$pi_tier_fast"
      fi
      if [ -n "$pi_tier_lite" ]; then
        printf 'pi_tier_lite=%s\n' "$pi_tier_lite"
      fi
    } && printf 'X') \
    && actual_content=$(tr -d '\r' < "$p_cfg" && printf 'X') \
    && [ "$expected_content" = "$actual_content" ] \
    && wf_cfg_validate "$p_cfg" >/dev/null 2>&1; then
    printf '%s\n' "ok"
  else
    printf '%s\n' "conflict-file"
  fi
}

_write_resolved_cfg() {
  wf_cfg_write_full "$cfg_path" "$target_repo_root" "$agents_csv" "$host" "$planner" "$auditor" "$reviewer" "$skills_csv" "$rag_harness_root" "$rag_db_path" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config" "$effective_isolation" "$effective_inline_budget" "$pi_family" "$pi_tier_high" "$pi_tier_fast" "$pi_tier_lite"
}

_collect_tree_items() {
  local src_dir="$1"
  local dst_dir="$2"
  local entry name

  copy_dirs[$copy_dir_count]="$dst_dir"
  copy_dir_count=$((copy_dir_count + 1))

  for entry in "${src_dir}/"* "${src_dir}/".*; do
    [ -e "$entry" ] || continue
    name=$(basename "$entry")
    case "$name" in
      .|..|__pycache__|*.pyc) continue ;;
    esac
    if [ -d "$entry" ]; then
      _collect_tree_items "$entry" "${dst_dir}/${name}"
    elif [ -f "$entry" ]; then
      copy_src_files[$copy_file_count]="$entry"
      copy_dst_files[$copy_file_count]="${dst_dir}/${name}"
      copy_file_count=$((copy_file_count + 1))
    fi
  done
}

_collect_copy_runtime_plan() {
  local dst_root="$1"
  local selected_skills="$2"
  local f base rest_s s

  copy_dirs=()
  copy_dir_count=0
  copy_src_files=()
  copy_dst_files=()
  copy_file_count=0

  if wf_paths_equivalent "$REPO_ROOT" "$dst_root"; then
    return 0
  fi

  copy_dirs[$copy_dir_count]="${dst_root}"
  copy_dir_count=$((copy_dir_count + 1))
  copy_dirs[$copy_dir_count]="${dst_root}/lib"
  copy_dir_count=$((copy_dir_count + 1))
  copy_dirs[$copy_dir_count]="${dst_root}/agents.d"
  copy_dir_count=$((copy_dir_count + 1))
  copy_dirs[$copy_dir_count]="${dst_root}/locales"
  copy_dir_count=$((copy_dir_count + 1))

  for f in "${REPO_ROOT}/lib/"*; do
    [ -f "$f" ] || continue
    base=$(basename "$f")
    case "$base" in
      __pycache__|*.pyc) continue ;;
    esac
    copy_src_files[$copy_file_count]="$f"
    copy_dst_files[$copy_file_count]="${dst_root}/lib/${base}"
    copy_file_count=$((copy_file_count + 1))
  done
  for f in "${REPO_ROOT}/agents.d/"*.sh; do
    [ -f "$f" ] || continue
    base=$(basename "$f")
    copy_src_files[$copy_file_count]="$f"
    copy_dst_files[$copy_file_count]="${dst_root}/agents.d/${base}"
    copy_file_count=$((copy_file_count + 1))
  done
  for f in "${REPO_ROOT}/locales/"*.sh; do
    [ -f "$f" ] || continue
    base=$(basename "$f")
    copy_src_files[$copy_file_count]="$f"
    copy_dst_files[$copy_file_count]="${dst_root}/locales/${base}"
    copy_file_count=$((copy_file_count + 1))
  done
  if [ -f "${REPO_ROOT}/install.sh" ]; then
    copy_src_files[$copy_file_count]="${REPO_ROOT}/install.sh"
    copy_dst_files[$copy_file_count]="${dst_root}/install.sh"
    copy_file_count=$((copy_file_count + 1))
  fi
  if [ -f "${REPO_ROOT}/uninstall.sh" ]; then
    copy_src_files[$copy_file_count]="${REPO_ROOT}/uninstall.sh"
    copy_dst_files[$copy_file_count]="${dst_root}/uninstall.sh"
    copy_file_count=$((copy_file_count + 1))
  fi

  rest_s="${selected_skills},"
  while [ -n "$rest_s" ]; do
    s="${rest_s%%,*}"
    rest_s="${rest_s#*,}"
    [ -n "$s" ] || continue
    case "$s" in
      teamwork-workflow)
        copy_dirs[$copy_dir_count]="${dst_root}/teamwork-workflow"
        copy_dir_count=$((copy_dir_count + 1))
        _collect_tree_items "${REPO_ROOT}/teamwork-workflow/skill" "${dst_root}/teamwork-workflow/skill"
        if [ -f "${REPO_ROOT}/teamwork-workflow/teamwork-spec.md" ]; then
          copy_src_files[$copy_file_count]="${REPO_ROOT}/teamwork-workflow/teamwork-spec.md"
          copy_dst_files[$copy_file_count]="${dst_root}/teamwork-workflow/teamwork-spec.md"
          copy_file_count=$((copy_file_count + 1))
        fi
        if [ -f "${REPO_ROOT}/teamwork-workflow/README.md" ]; then
          copy_src_files[$copy_file_count]="${REPO_ROOT}/teamwork-workflow/README.md"
          copy_dst_files[$copy_file_count]="${dst_root}/teamwork-workflow/README.md"
          copy_file_count=$((copy_file_count + 1))
        fi
        ;;
      git-branch-workflow)
        copy_dirs[$copy_dir_count]="${dst_root}/git-branch-workflow"
        copy_dir_count=$((copy_dir_count + 1))
        _collect_tree_items "${REPO_ROOT}/git-branch-workflow/skill" "${dst_root}/git-branch-workflow/skill"
        if [ -f "${REPO_ROOT}/git-branch-workflow/git-branch-workflow-draft.md" ]; then
          copy_src_files[$copy_file_count]="${REPO_ROOT}/git-branch-workflow/git-branch-workflow-draft.md"
          copy_dst_files[$copy_file_count]="${dst_root}/git-branch-workflow/git-branch-workflow-draft.md"
          copy_file_count=$((copy_file_count + 1))
        fi
        if [ -f "${REPO_ROOT}/git-branch-workflow/trial-templates.md" ]; then
          copy_src_files[$copy_file_count]="${REPO_ROOT}/git-branch-workflow/trial-templates.md"
          copy_dst_files[$copy_file_count]="${dst_root}/git-branch-workflow/trial-templates.md"
          copy_file_count=$((copy_file_count + 1))
        fi
        ;;
      bdd-acceptance)
        copy_dirs[$copy_dir_count]="${dst_root}/bdd-acceptance"
        copy_dir_count=$((copy_dir_count + 1))
        _collect_tree_items "${REPO_ROOT}/bdd-acceptance/skill" "${dst_root}/bdd-acceptance/skill"
        _collect_tree_items "${REPO_ROOT}/bdd-acceptance/templates" "${dst_root}/bdd-acceptance/templates"
        copy_dirs[$copy_dir_count]="${dst_root}/bdd-acceptance/tools"
        copy_dir_count=$((copy_dir_count + 1))
        for f in "${REPO_ROOT}/bdd-acceptance/tools/"*.py "${REPO_ROOT}/bdd-acceptance/tools/"*.md; do
          [ -f "$f" ] || continue
          base=$(basename "$f")
          copy_src_files[$copy_file_count]="$f"
          copy_dst_files[$copy_file_count]="${dst_root}/bdd-acceptance/tools/${base}"
          copy_file_count=$((copy_file_count + 1))
        done
        ;;
    esac
  done
  return 0
}

_is_under_copy_dir_conflict() {
  local p="$1"
  local i=0 cdir
  while [ "$i" -lt "$copy_dir_conflict_count" ]; do
    cdir="${copy_dir_conflict_paths[$i]}"
    case "$p" in
      "$cdir"|"${cdir%/}/"*) return 0 ;;
    esac
    i=$((i + 1))
  done
  return 1
}

_wf_copy_check_dir() {
  local d="$1"
  local norm_d cur="" part rest
  if [ -L "$d" ]; then
    printf 'conflict-foreign-link|%s\n' "$d"
    return 0
  fi
  if [ -e "$d" ] && [ ! -d "$d" ]; then
    printf 'conflict-file|%s\n' "$d"
    return 0
  fi
  if wf_path_has_unsafe_symlink_component "$d"; then
    norm_d=$(_wf_lex_norm_path "$d")
    rest="${norm_d#/}"
    while [ -n "$rest" ]; do
      case "$rest" in
        */*)
          part="${rest%%/*}"
          rest="${rest#*/}"
          ;;
        *)
          part="$rest"
          rest=""
          ;;
      esac
      [ -n "$part" ] || continue
      cur="${cur}/${part}"
      if [ -L "$cur" ] && ! _wf_is_macos_system_symlink "$cur"; then
        printf 'conflict-foreign-link|%s\n' "$cur"
        return 0
      fi
    done
    printf 'conflict-foreign-link|%s\n' "$d"
    return 0
  fi
  return 1
}

_preflight_copy_runtime_conflicts() {
  local dst_root="$1"
  local selected_skills="$2"
  local idx d check_res cstate cpath src_f dst_f fstate

  copy_dir_conflict_paths=()
  copy_dir_conflict_states=()
  copy_dir_conflict_count=0
  copy_file_conflict_paths=()
  copy_file_conflict_states=()
  copy_file_conflict_count=0
  copy_dst_root_conflict=0

  _collect_copy_runtime_plan "$dst_root" "$selected_skills" || return 1

  idx=0
  while [ "$idx" -lt "$copy_dir_count" ]; do
    d="${copy_dirs[$idx]}"
    idx=$((idx + 1))
    if _is_under_copy_dir_conflict "$d"; then
      continue
    fi
    if check_res=$(_wf_copy_check_dir "$d"); then
      cstate="${check_res%%|*}"
      cpath="${check_res#*|}"
      copy_dir_conflict_paths[$copy_dir_conflict_count]="$cpath"
      copy_dir_conflict_states[$copy_dir_conflict_count]="$cstate"
      copy_dir_conflict_count=$((copy_dir_conflict_count + 1))
      if [ "$cpath" = "$dst_root" ] || [ "$d" = "$dst_root" ]; then
        copy_dst_root_conflict=1
      fi
    fi
  done

  idx=0
  while [ "$idx" -lt "$copy_file_count" ]; do
    src_f="${copy_src_files[$idx]}"
    dst_f="${copy_dst_files[$idx]}"
    idx=$((idx + 1))
    if _is_under_copy_dir_conflict "$dst_f"; then
      continue
    fi
    fstate=""
    if [ -L "$dst_f" ]; then
      fstate="conflict-foreign-link"
    elif [ -d "$dst_f" ]; then
      fstate="conflict-file"
    elif [ -e "$dst_f" ]; then
      if ! cmp -s "$src_f" "$dst_f"; then
        fstate="conflict-file"
      fi
    fi
    if [ -n "$fstate" ]; then
      copy_file_conflict_paths[$copy_file_conflict_count]="$dst_f"
      copy_file_conflict_states[$copy_file_conflict_count]="$fstate"
      copy_file_conflict_count=$((copy_file_conflict_count + 1))
    fi
  done
  return 0
}

_backup_copy_runtime_conflicts() {
  local dry_run="$1"
  local idx cpath bak

  idx=0
  while [ "$idx" -lt "$copy_dir_conflict_count" ]; do
    cpath="${copy_dir_conflict_paths[$idx]}"
    if [ "$dry_run" -eq 1 ]; then
      bak=$(wf_next_backup_path "$cpath") || return 1
      printf '[DRY-RUN] mv %s %s\n' "$cpath" "$bak"
    elif [ -e "$cpath" ] || [ -L "$cpath" ]; then
      bak=$(wf_backup_path "$cpath") || return 1
      printf '[BACKUP] mv %s %s\n' "$cpath" "$bak"
    fi
    idx=$((idx + 1))
  done

  idx=0
  while [ "$idx" -lt "$copy_file_conflict_count" ]; do
    cpath="${copy_file_conflict_paths[$idx]}"
    if [ "$dry_run" -eq 1 ]; then
      bak=$(wf_next_backup_path "$cpath") || return 1
      printf '[DRY-RUN] mv %s %s\n' "$cpath" "$bak"
    elif [ -e "$cpath" ] || [ -L "$cpath" ]; then
      bak=$(wf_backup_path "$cpath") || return 1
      printf '[BACKUP] mv %s %s\n' "$cpath" "$bak"
    fi
    idx=$((idx + 1))
  done
  return 0
}

_copy_workflow_runtime() {
  local dst_root="$1"
  local selected_skills="$2"
  local idx d src_f dst_f

  if wf_paths_equivalent "$REPO_ROOT" "$dst_root"; then
    return 0
  fi

  _collect_copy_runtime_plan "$dst_root" "$selected_skills" || return 1

  idx=0
  while [ "$idx" -lt "$copy_dir_count" ]; do
    d="${copy_dirs[$idx]}"
    mkdir -p "$d" || return 1
    idx=$((idx + 1))
  done

  idx=0
  while [ "$idx" -lt "$copy_file_count" ]; do
    src_f="${copy_src_files[$idx]}"
    dst_f="${copy_dst_files[$idx]}"
    if [ -f "$dst_f" ] && [ ! -L "$dst_f" ] && cmp -s "$src_f" "$dst_f"; then
      idx=$((idx + 1))
      continue
    fi
    cp -p "$src_f" "$dst_f" || return 1
    idx=$((idx + 1))
  done

  chmod +x "${dst_root}/install.sh" "${dst_root}/uninstall.sh" "${dst_root}/lib/wf-dispatch.sh" 2>/dev/null || true
  return 0
}

_build_rerun_cmd() {
  local override_rag_db="${1:-}"
  local effective_rag_db cmd
  cmd="./install.sh --non-interactive"
  cmd="${cmd} --agents $(_shell_quote "$agents_csv")"
  cmd="${cmd} --host $(_shell_quote "$host")"
  cmd="${cmd} --planner $(_shell_quote "$planner")"
  cmd="${cmd} --auditor $(_shell_quote "$auditor")"
  if [ -n "$reviewer" ]; then
    cmd="${cmd} --reviewer $(_shell_quote "$reviewer")"
  fi
  cmd="${cmd} --skills $(_shell_quote "$skills_csv")"
  if [ -n "$opt_home" ]; then
    cmd="${cmd} --home $(_shell_quote "$opt_home")"
  fi
  if [ "$has_opt_project_dir" -eq 1 ] && [ -n "$opt_project_dir" ]; then
    cmd="${cmd} --project-dir $(_shell_quote "$opt_project_dir")"
  fi
  if [ "$opt_copy" -eq 1 ]; then
    cmd="${cmd} --copy"
  fi
  if [ "$has_opt_isolation" -eq 1 ] && [ -n "$opt_isolation" ]; then
    cmd="${cmd} --isolation $(_shell_quote "$opt_isolation")"
  fi
  if [ -n "$opt_config" ]; then
    cmd="${cmd} --config $(_shell_quote "$opt_config")"
  fi
  if [ "$rag_enabled" -eq 1 ]; then
    cmd="${cmd} --with-rag $(_shell_quote "$rag_harness_root")"
    effective_rag_db="${override_rag_db:-$rag_db_path}"
    if [ -n "$effective_rag_db" ]; then
      cmd="${cmd} --rag-db $(_shell_quote "$effective_rag_db")"
    fi
    if [ "$has_opt_rag_repo_url" -eq 1 ] && [ -n "$opt_rag_repo_url" ]; then
      cmd="${cmd} --rag-repo-url $(_shell_quote "$opt_rag_repo_url")"
    fi
  fi
  if [ -n "$ac_root" ]; then
    cmd="${cmd} --ac-root $(_shell_quote "$ac_root")"
    if [ -n "$ac_python" ]; then
      cmd="${cmd} --ac-python $(_shell_quote "$ac_python")"
    fi
    if [ -n "$ac_config_dir" ]; then
      cmd="${cmd} --ac-config-dir $(_shell_quote "$ac_config_dir")"
    fi
    if [ -n "$ac_local_config" ]; then
      cmd="${cmd} --ac-local-config $(_shell_quote "$ac_local_config")"
    fi
  fi
  if [ -n "$pi_family" ]; then
    cmd="${cmd} --pi-family $(_shell_quote "$pi_family")"
  fi
  if [ -n "$pi_tier_high" ]; then
    cmd="${cmd} --pi-tier-high $(_shell_quote "$pi_tier_high")"
  fi
  if [ -n "$pi_tier_fast" ]; then
    cmd="${cmd} --pi-tier-fast $(_shell_quote "$pi_tier_fast")"
  fi
  if [ -n "$pi_tier_lite" ]; then
    cmd="${cmd} --pi-tier-lite $(_shell_quote "$pi_tier_lite")"
  fi
  cmd="${cmd} --backup"
  printf '%s\n' "$cmd"
}

_print_next_steps() {
  local suggested_db upgrade_cmd rest_a a rag_m mcp_agents_csv ac_mcp_agents_csv ac_fmt ac_rel
  local printed_restart=0
  wf_msgln install.next.header
  wf_msgln install.next.status
  if [ "$rag_enabled" -eq 1 ]; then
    if [ -z "$rag_db_path" ]; then
      wf_msgln install.next.rag_cli_intro
      suggested_db="${rag_harness_root%/}/.scratch/generic-rag/index.sqlite"
      wf_msgln install.next.rag_cli_index "$(_shell_quote "${rag_harness_root%/}/setup/rag-lib/rag.py")" "$(_shell_quote "$suggested_db")"
      upgrade_cmd=$(_build_rerun_cmd "$suggested_db")
      wf_msgln install.next.rag_cli_upgrade "$upgrade_cmd"
    else
      mcp_agents_csv=""
      rest_a="${agents_csv},"
      while [ -n "$rest_a" ]; do
        a="${rest_a%%,*}"
        rest_a="${rest_a#*,}"
        [ -n "$a" ] || continue
        rag_m=$(wf_agent_rag_mode "$a") || return 2
        if [ "$rag_m" = "mcp" ]; then
          if [ -z "$mcp_agents_csv" ]; then
            mcp_agents_csv="$a"
          else
            mcp_agents_csv="${mcp_agents_csv},${a}"
          fi
        fi
      done
      if [ -n "$mcp_agents_csv" ]; then
        wf_msgln install.next.rag_mcp_done "$mcp_agents_csv"
        wf_msgln install.next.rag_mcp_restart
        printed_restart=1
      fi
    fi
  fi
  if [ -n "$ac_root" ] && [ -n "$ac_python" ]; then
    ac_mcp_agents_csv=""
    rest_a="${agents_csv},"
    while [ -n "$rest_a" ]; do
      a="${rest_a%%,*}"
      rest_a="${rest_a#*,}"
      [ -n "$a" ] || continue
      ac_fmt=$(wf_agent_mcp_config_format "$a" 2>/dev/null || true)
      ac_rel=$(wf_agent_mcp_config_relpath "$a" 2>/dev/null || true)
      if [ -n "$ac_fmt" ] && [ -n "$ac_rel" ]; then
        if [ -z "$ac_mcp_agents_csv" ]; then
          ac_mcp_agents_csv="$a"
        else
          ac_mcp_agents_csv="${ac_mcp_agents_csv},${a}"
        fi
      fi
    done
    if [ -n "$ac_mcp_agents_csv" ]; then
      wf_msgln install.next.ac_mcp_done "$ac_mcp_agents_csv"
      if [ "$printed_restart" -eq 0 ]; then
        wf_msgln install.next.rag_mcp_restart
      fi
    fi
  fi
}

_rag_mcp_has_existing_entry() {
  local fmt="$1"
  local cfg_path="$2"
  local server_name="$3"
  local py_bin rag_mod py_cfg py_mod

  [ -e "$cfg_path" ] || return 1
  py_bin=$(wf_python_bin 2>/dev/null) || return 1
  rag_mod="${REPO_ROOT%/}/lib/rag_mcp_config.py"
  py_cfg="$cfg_path"
  py_mod="$rag_mod"
  if _wf_is_windows || [ "${WF_TEST_FORCE_WINDOWS:-0}" = "1" ]; then
    py_cfg=$(_wf_to_py_path "$cfg_path") || return 1
    py_mod=$(_wf_to_py_path "$rag_mod") || return 1
  fi

  "$py_bin" -B -I -c '
import importlib.util
import json
import os
import sys

fmt, cfg_path, server_name, mod_path = sys.argv[1:5]
real_path = os.path.realpath(cfg_path)
if not os.path.isfile(real_path):
    sys.exit(1)

if fmt == "json":
    with open(real_path, "r", encoding="utf-8") as f:
        raw = f.read()
    if not raw.strip():
        sys.exit(1)
    data = json.loads(raw)
    servers = data.get("mcpServers") if isinstance(data, dict) else None
    sys.exit(0 if isinstance(servers, dict) and server_name in servers else 1)

if fmt == "toml":
    data = None
    has_section = False
    try:
        import tomllib
        with open(real_path, "rb") as f:
            data = tomllib.load(f)
    except ImportError:
        if os.path.isfile(mod_path):
            spec = importlib.util.spec_from_file_location("_wf_rag_mod", mod_path)
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            raw = mod.read_target_text(real_path)
            if raw is None or not raw.strip():
                sys.exit(1)
            parser = mod._TomlParser(raw)
            parser.parse()
            data = parser.root
            target_path = ("mcp_servers", server_name)
            has_section = any(sec.path[:2] == target_path for sec in parser.sections)
    if has_section:
        sys.exit(0)
    if isinstance(data, dict):
        servers = data.get("mcp_servers")
        if isinstance(servers, dict) and server_name in servers:
            sys.exit(0)
    sys.exit(1)

sys.exit(1)
' "$fmt" "$py_cfg" "$server_name" "$py_mod" 2>/dev/null
}

_apply_rag_mcp_for_agents() {
  local dry_run="$1"
  local rest_a a rag_m rc
  rest_a="${agents_csv},"
  while [ -n "$rest_a" ]; do
    a="${rest_a%%,*}"
    rest_a="${rest_a#*,}"
    [ -n "$a" ] || continue
    if [ -n "$rag_db_path" ]; then
      rag_m=$(wf_agent_rag_mode "$a") || return 2
      if [ "$rag_m" = "mcp" ]; then
        if [ "$(type -t wf_rag_mcp_apply 2>/dev/null || true)" != "function" ]; then
          printf 'Error: lib/rag-mcp-config.sh is required for MCP registration\n' >&2
          return 2
        fi
        rc=0
        wf_rag_mcp_apply "$a" "$opt_home" "$rag_harness_root" "$rag_db_path" "$dry_run" "$opt_backup" || rc=$?
        if [ "$rc" -ne 0 ]; then
          return "$rc"
        fi
      else
        wf_msgln install.rag.cli_fallback "$a"
      fi
    else
      wf_msgln install.rag.cli_fallback "$a"
    fi
  done
  return 0
}

_apply_ac_mcp_for_agents() {
  local dry_run="$1"
  local rest_a a rc
  rest_a="${agents_csv},"
  while [ -n "$rest_a" ]; do
    a="${rest_a%%,*}"
    rest_a="${rest_a#*,}"
    [ -n "$a" ] || continue
    if [ "$(type -t wf_ac_mcp_apply 2>/dev/null || true)" != "function" ]; then
      printf 'Error: lib/ac-mcp-config.sh is required for agent-context MCP registration\n' >&2
      return 2
    fi
    rc=0
    wf_ac_mcp_apply "$a" "$opt_home" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config" "$dry_run" "$opt_backup" || rc=$?
    if [ "$rc" -ne 0 ]; then
      return "$rc"
    fi
  done
  return 0
}

rag_mcp_conflict=0
rag_mcp_conflict_target=""
need_rag_clone=0
if [ "$rag_enabled" -eq 1 ]; then
  rag_harness_root=$(_normalize_and_validate_rag_path "rag_harness_root" "$rag_harness_root") || exit $?
  if [ -n "$rag_db_path" ]; then
    rag_db_path=$(_normalize_and_validate_rag_path "rag_db_path" "$rag_db_path") || exit $?
  fi
  _validate_rag_repo_url "$rag_repo_url" || exit $?

  if wf_rag_harness_ok "$rag_harness_root"; then
    need_rag_clone=0
  elif [ ! -e "$rag_harness_root" ] && [ ! -L "$rag_harness_root" ]; then
    need_rag_clone=1
  elif [ -d "$rag_harness_root" ] && [ ! -L "$rag_harness_root" ] && _dir_is_empty "$rag_harness_root"; then
    need_rag_clone=1
  else
    wf_msgln install.rag.harness_missing "$rag_harness_root" >&2
    exit 2
  fi

  if [ -n "$rag_db_path" ]; then
    rest_agents="${agents_csv},"
    while [ -n "$rest_agents" ]; do
      agent="${rest_agents%%,*}"
      rest_agents="${rest_agents#*,}"
      [ -n "$agent" ] || continue
      rag_mode=$(wf_agent_rag_mode "$agent") || exit 2
      if [ "$rag_mode" = "mcp" ]; then
        if [ "$(type -t wf_rag_mcp_state 2>/dev/null || true)" != "function" ]; then
          printf 'Error: lib/rag-mcp-config.sh is required for MCP registration\n' >&2
          exit 2
        fi
        mcp_rc=0
        rag_mcp_state=$(wf_rag_mcp_state "$agent" "$opt_home" "$rag_harness_root" "$rag_db_path") || mcp_rc=$?
        if [ "$mcp_rc" -ne 0 ]; then
          exit "$mcp_rc"
        fi
        if [ "$rag_mcp_state" = "mismatch" ] && [ "$rag_mcp_conflict" -eq 0 ]; then
          rag_mcp_fmt=$(wf_agent_mcp_config_format "$agent" 2>/dev/null || true)
          rag_mcp_cfg=$(wf_rag_mcp_config_path "$agent" "$opt_home" 2>/dev/null || true)
          if [ -n "$rag_mcp_fmt" ] && [ -n "$rag_mcp_cfg" ] \
            && _rag_mcp_has_existing_entry "$rag_mcp_fmt" "$rag_mcp_cfg" "$WF_RAG_MCP_SERVER_NAME"; then
            rag_mcp_conflict=1
            rag_mcp_conflict_target="$rag_mcp_cfg"
          fi
        fi
      fi
    done
  fi
fi

ac_mcp_conflict=0
ac_mcp_conflict_target=""
if [ -n "$ac_root" ] && [ -n "$ac_python" ]; then
  rest_agents="${agents_csv},"
  while [ -n "$rest_agents" ]; do
    agent="${rest_agents%%,*}"
    rest_agents="${rest_agents#*,}"
    [ -n "$agent" ] || continue
    if [ "$(type -t wf_ac_mcp_check 2>/dev/null || true)" != "function" ] \
      || [ "$(type -t wf_ac_mcp_apply 2>/dev/null || true)" != "function" ]; then
      printf 'Error: lib/ac-mcp-config.sh is required for agent-context MCP registration\n' >&2
      exit 2
    fi
    ac_mcp_rc=0
    ac_mcp_state=$(wf_ac_mcp_check "$agent" "$opt_home" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config") || ac_mcp_rc=$?
    if [ "$ac_mcp_rc" -ne 0 ]; then
      exit "$ac_mcp_rc"
    fi
    if [ "$ac_mcp_state" = "conflict" ] && [ "$ac_mcp_conflict" -eq 0 ]; then
      ac_mcp_conflict=1
      ac_mcp_conflict_target=$(wf_ac_mcp_config_path "$agent" "$opt_home" 2>/dev/null || true)
      if [ -z "$ac_mcp_conflict_target" ]; then
        ac_mcp_conflict_target="$agent"
      fi
    fi
  done
fi

has_conflict=0
idx=0
while [ "$idx" -lt "$plan_count" ]; do
  check_src="${plan_sources[$idx]}"
  if [ -n "${plan_link_targets[$idx]:-}" ] && [ ! -d "$check_src" ]; then
    check_src="${plan_link_targets[$idx]}"
  fi
  st=$(wf_symlink_state "${plan_targets[$idx]}" "$check_src")
  if [ "$st" = "conflict-file" ] || [ "$st" = "conflict-foreign-link" ]; then
    if [ "$opt_backup" -ne 1 ]; then
      printf 'Error: conflict (%s) at %s\n' "$st" "${plan_targets[$idx]}" >&2
      has_conflict=1
    fi
  fi
  idx=$((idx + 1))
done

copy_dir_conflict_paths=()
copy_dir_conflict_states=()
copy_dir_conflict_count=0
copy_file_conflict_paths=()
copy_file_conflict_states=()
copy_file_conflict_count=0
copy_dst_root_conflict=0
if [ "$has_opt_project_dir" -eq 1 ] && [ "$opt_copy" -eq 1 ]; then
  _preflight_copy_runtime_conflicts "$target_repo_root" "$skills_csv" || exit 1
  if [ "$opt_backup" -ne 1 ]; then
    idx=0
    while [ "$idx" -lt "$copy_dir_conflict_count" ]; do
      printf 'Error: conflict (%s) at %s\n' "${copy_dir_conflict_states[$idx]}" "${copy_dir_conflict_paths[$idx]}" >&2
      has_conflict=1
      idx=$((idx + 1))
    done
    idx=0
    while [ "$idx" -lt "$copy_file_conflict_count" ]; do
      printf 'Error: conflict (%s) at %s\n' "${copy_file_conflict_states[$idx]}" "${copy_file_conflict_paths[$idx]}" >&2
      has_conflict=1
      idx=$((idx + 1))
    done
  fi
fi

if [ "$copy_dst_root_conflict" -eq 1 ]; then
  case "$cfg_path" in
    "${target_repo_root%/}"|"${target_repo_root%/}/"*)
      cfg_state="missing"
      ;;
    *)
      cfg_state=$(_install_cfg_state)
      ;;
  esac
else
  cfg_state=$(_install_cfg_state)
fi
if [ "$cfg_state" = "conflict-file" ] || [ "$cfg_state" = "conflict-foreign-link" ]; then
  if [ "$opt_backup" -ne 1 ]; then
    printf 'Error: conflict (%s) at %s\n' "$cfg_state" "$cfg_path" >&2
    has_conflict=1
  fi
fi

if [ "$has_conflict" -eq 1 ] && [ "$opt_non_interactive" -eq 0 ] && [ "$opt_dry_run" -eq 0 ] && [ "$opt_backup" -eq 0 ]; then
  wf_msg install.prompt.conflict_backup
  ans_conflict_bak=""
  if ! _wf_read_line ans_conflict_bak; then
    ans_conflict_bak=""
  fi
  ans_conflict_bak=$(_trim_ws "$ans_conflict_bak")
  case "$ans_conflict_bak" in
    y|Y|yes|YES|Yes)
      opt_backup=1
      has_conflict=0
      ;;
  esac
fi

if [ "$has_conflict" -eq 1 ]; then
  printf 'Error: aborted before writing any files due to conflicts (use --backup to rename existing targets)\n' >&2
  rerun_cmd=$(_build_rerun_cmd)
  wf_msgln install.conflict.rerun_hint "$rerun_cmd" >&2
  exit 1
fi

if [ "$rag_mcp_conflict" -eq 1 ] && [ "$opt_backup" -ne 1 ]; then
  printf 'Error: conflict: existing %s entry in %s differs from expected configuration (use --backup to back up and update)\n' "$WF_RAG_MCP_SERVER_NAME" "$rag_mcp_conflict_target" >&2
  exit 4
fi

if [ "$ac_mcp_conflict" -eq 1 ] && [ "$opt_backup" -ne 1 ]; then
  printf 'Error: conflict: existing %s entry in %s differs from expected configuration\n' "$WF_AC_MCP_SERVER_NAME" "$ac_mcp_conflict_target" >&2
  exit 4
fi

if [ "$opt_dry_run" -eq 1 ]; then
  if [ "$need_rag_clone" -eq 1 ]; then
    wf_msgln install.rag.clone_dry_run "$rag_repo_url" "$rag_harness_root"
  fi

  if [ "$cfg_state" = "ok" ]; then
    printf '[DRY-RUN] Config unchanged: %s\n' "$cfg_path"
  elif [ "$cfg_state" = "missing" ] || [ "$cfg_state" = "conflict-file" ] || [ "$cfg_state" = "conflict-foreign-link" ]; then
    if [ "$cfg_state" != "missing" ]; then
      bak_cfg=$(wf_next_backup_path "$cfg_path") || exit 1
      printf '[DRY-RUN] backup %s -> %s\n' "$cfg_path" "$bak_cfg"
    fi
    _print_dry_run_config
  else
    printf 'Error: unexpected config state "%s" for %s\n' "$cfg_state" "$cfg_path" >&2
    exit 1
  fi

  if [ "$has_opt_project_dir" -eq 1 ] && [ "$opt_copy" -eq 1 ]; then
    if [ "$opt_backup" -eq 1 ]; then
      _backup_copy_runtime_conflicts 1 || exit 1
    fi
    printf '[DRY-RUN] copy workflow runtime to %s\n' "$target_repo_root"
  fi

  idx=0
  while [ "$idx" -lt "$plan_count" ]; do
    wf_install_skill_link "${plan_sources[$idx]}" "${plan_targets[$idx]}" 1 "$opt_backup" "${plan_link_targets[$idx]}" || exit 1
    idx=$((idx + 1))
  done

  if [ "$has_opt_project_dir" -eq 0 ] && _csv_has "$agents_csv" "agy"; then
    wf_cleanup_legacy_agy_skills "$REPO_ROOT" "$opt_home" 1 0 "$WF_ALL_SKILLS" "$protected_skills_dirs_nl" || exit 1
  fi

  if [ "$rag_enabled" -eq 1 ]; then
    _apply_rag_mcp_for_agents 1 || exit $?
  fi
  if [ -n "$ac_root" ] && [ -n "$ac_python" ]; then
    _apply_ac_mcp_for_agents 1 || exit $?
  fi
  exit 0
fi

if [ "$need_rag_clone" -eq 1 ]; then
  rag_parent=$(dirname "$rag_harness_root")
  if ! mkdir -p "$rag_parent"; then
    printf 'Error: failed to create parent directory for %s\n' "$rag_harness_root" >&2
    exit 1
  fi
  wf_msgln install.rag.cloning "$rag_repo_url" "$rag_harness_root"
  if ! git clone -- "$rag_repo_url" "$rag_harness_root"; then
    wf_msgln install.rag.clone_failed "$rag_repo_url" "$rag_harness_root" >&2
    exit 1
  fi
  if ! wf_rag_harness_ok "$rag_harness_root"; then
    wf_msgln install.rag.harness_missing "$rag_harness_root" >&2
    exit 2
  fi
fi

if [ "$has_opt_project_dir" -eq 1 ] && [ "$opt_copy" -eq 1 ]; then
  if [ "$opt_backup" -eq 1 ]; then
    _backup_copy_runtime_conflicts 0 || exit 1
  fi
  _copy_workflow_runtime "$target_repo_root" "$skills_csv" || exit 1
  printf '[OK] Copied workflow runtime: %s\n' "$target_repo_root"
fi

idx=0
while [ "$idx" -lt "$plan_count" ]; do
  wf_install_skill_link "${plan_sources[$idx]}" "${plan_targets[$idx]}" 0 "$opt_backup" "${plan_link_targets[$idx]}" || exit 1
  idx=$((idx + 1))
done

if [ "$cfg_state" = "ok" ]; then
  printf '[OK] (unchanged) config %s\n' "$cfg_path"
elif [ "$cfg_state" = "missing" ] || [ "$cfg_state" = "conflict-file" ] || [ "$cfg_state" = "conflict-foreign-link" ]; then
  if [ "$cfg_state" != "missing" ]; then
    bak_cfg=$(wf_backup_path "$cfg_path") || exit 1
    printf '[BACKUP] mv %s %s\n' "$cfg_path" "$bak_cfg"
  fi
  _write_resolved_cfg || exit $?
  printf '[OK] Wrote config: %s\n' "$cfg_path"
else
  printf 'Error: unexpected config state "%s" for %s\n' "$cfg_state" "$cfg_path" >&2
  exit 1
fi

if [ "$has_opt_project_dir" -eq 0 ] && _csv_has "$agents_csv" "agy"; then
  wf_cleanup_legacy_agy_skills "$REPO_ROOT" "$opt_home" 0 0 "$WF_ALL_SKILLS" "$protected_skills_dirs_nl" || exit 1
fi

if [ "$rag_enabled" -eq 1 ]; then
  _apply_rag_mcp_for_agents 0 || exit $?
fi
if [ -n "$ac_root" ] && [ -n "$ac_python" ]; then
  _apply_ac_mcp_for_agents 0 || exit $?
fi
_print_next_steps
exit 0
