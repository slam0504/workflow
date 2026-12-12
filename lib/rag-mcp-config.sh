#!/usr/bin/env bash
# Safe MCP configuration wrapper for workflow agents (Bash 3.2 & ShellCheck -S warning compatible)
# Defines functions and constants only; no side effects on source.

WF_RAG_MCP_SERVER_NAME="ai-harness-rag"

if [ "$(type -t wf_agent_rag_mode 2>/dev/null || true)" != "function" ]; then
  _wf_rag_mcp_lib_dir=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  # shellcheck source=workflow-common.sh
  source "${_wf_rag_mcp_lib_dir}/workflow-common.sh"
  unset _wf_rag_mcp_lib_dir
fi

if [ "$(type -t wf_next_backup_path 2>/dev/null || true)" != "function" ]; then
  _wf_rag_mcp_lib_dir=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  # shellcheck source=installer-lib.sh
  source "${_wf_rag_mcp_lib_dir}/installer-lib.sh"
  unset _wf_rag_mcp_lib_dir
fi

_wf_rag_mcp_script_path() {
  local repo_root
  repo_root=$(wf_repo_root) || return 1
  printf '%s/lib/rag_mcp_config.py\n' "${repo_root%/}"
}

_wf_rag_mcp_py_path() {
  local rag_root="${1:-}"
  if [ -z "$rag_root" ]; then
    printf '\n'
    return 0
  fi
  rag_root=$(_wf_strip_trailing_slash "$rag_root")
  if [ "$rag_root" = "/" ]; then
    printf '/setup/rag-lib/rag_mcp.py\n'
  else
    printf '%s/setup/rag-lib/rag_mcp.py\n' "$rag_root"
  fi
}

_wf_rag_mcp_is_windows() {
  if [ "${WF_TEST_FORCE_WINDOWS:-0}" = "1" ]; then
    return 0
  fi
  _wf_is_windows
}

_wf_rag_mcp_invoke() {
  local fmt="$1"
  local cfg_path="$2"
  local rag_mcp_py="$3"
  local rag_db="$4"
  local action="$5"
  local py_tool py_bin win_py

  py_tool=$(_wf_rag_mcp_script_path) || return 1
  py_bin=$(wf_python_bin) || return 1

  if _wf_rag_mcp_is_windows; then
    win_py=$(_wf_to_py_path "$py_bin") || return 1
    py_tool=$(_wf_to_py_path "$py_tool") || return 1
    cfg_path=$(_wf_to_py_path "$cfg_path") || return 1
    rag_mcp_py=$(_wf_to_py_path "$rag_mcp_py") || return 1
    rag_db=$(_wf_to_py_path "$rag_db") || return 1
    "$py_bin" -B -I "$py_tool" --python-bin "$win_py" "$fmt" "$cfg_path" "$WF_RAG_MCP_SERVER_NAME" "$rag_mcp_py" "$rag_db" "$action"
  else
    "$py_bin" -B -I "$py_tool" "$fmt" "$cfg_path" "$WF_RAG_MCP_SERVER_NAME" "$rag_mcp_py" "$rag_db" "$action"
  fi
}

wf_rag_mcp_config_path() {
  local agent_id="${1:-}"
  local home_override="${2:-}"
  local effective_home relpath

  relpath=$(wf_agent_mcp_config_relpath "$agent_id") || return 1
  if [ -z "$relpath" ]; then
    return 0
  fi

  effective_home="${home_override:-${WORKFLOW_HOME:-${HOME:-}}}"
  if [ -z "$effective_home" ]; then
    printf 'Error: unable to determine home directory for agent "%s"\n' "$agent_id" >&2
    return 1
  fi
  effective_home=$(_wf_norm_win_drive_path "$effective_home")
  effective_home=$(_wf_strip_trailing_slash "$effective_home")
  relpath="${relpath#/}"
  if [ "$effective_home" = "/" ]; then
    printf '/%s\n' "$relpath"
  else
    printf '%s/%s\n' "$effective_home" "$relpath"
  fi
}

wf_rag_mcp_state() {
  local agent_id="${1:-}"
  local home_override="${2:-}"
  local rag_root="${3:-}"
  local rag_db="${4:-}"
  local rag_mode fmt cfg_path rag_mcp_py

  rag_mode=$(wf_agent_rag_mode "$agent_id") || return 1
  if [ "$rag_mode" != "mcp" ]; then
    printf '%s\n' "cli"
    return 0
  fi

  fmt=$(wf_agent_mcp_config_format "$agent_id") || return 1
  cfg_path=$(wf_rag_mcp_config_path "$agent_id" "$home_override") || return 1
  if [ -z "$fmt" ] || [ -z "$cfg_path" ]; then
    printf 'Error: agent "%s" declares mcp mode without config format or path\n' "$agent_id" >&2
    return 1
  fi

  rag_mcp_py=$(_wf_rag_mcp_py_path "$rag_root")
  _wf_rag_mcp_invoke "$fmt" "$cfg_path" "$rag_mcp_py" "$rag_db" check
}

wf_rag_mcp_apply() {
  local agent_id="${1:-}"
  local home_override="${2:-}"
  local rag_root="${3:-}"
  local rag_db="${4:-}"
  local dry_run="${5:-0}"
  local backup="${6:-0}"
  local rag_mode fmt cfg_path rag_mcp_py state apply_state bak_dest rc

  rag_mode=$(wf_agent_rag_mode "$agent_id") || return 1
  if [ "$rag_mode" != "mcp" ]; then
    if [ "$dry_run" -eq 1 ]; then
      printf '[DRY-RUN] mcp (%s): cli (skipped)\n' "$agent_id"
    else
      printf '[INFO] RAG for %s uses CLI mode (no MCP config file written).\n' "$agent_id"
    fi
    return 0
  fi

  fmt=$(wf_agent_mcp_config_format "$agent_id") || return 1
  cfg_path=$(wf_rag_mcp_config_path "$agent_id" "$home_override") || return 1
  if [ -z "$fmt" ] || [ -z "$cfg_path" ]; then
    printf 'Error: agent "%s" declares mcp mode without config format or path\n' "$agent_id" >&2
    return 1
  fi

  rag_mcp_py=$(_wf_rag_mcp_py_path "$rag_root")

  rc=0
  state=$(_wf_rag_mcp_invoke "$fmt" "$cfg_path" "$rag_mcp_py" "$rag_db" check) || rc=$?
  if [ "$rc" -ne 0 ]; then
    return "$rc"
  fi

  if [ "$dry_run" -eq 1 ]; then
    case "$state" in
      unchanged)
        printf '[DRY-RUN] mcp (%s): unchanged %s\n' "$agent_id" "$cfg_path"
        ;;
      missing)
        if [ "$backup" -eq 1 ] && [ -e "$cfg_path" ]; then
          bak_dest=$(wf_next_backup_path "$cfg_path") || return 1
          printf '[DRY-RUN] cp -p %s %s\n' "$cfg_path" "$bak_dest"
        fi
        printf '[DRY-RUN] mcp (%s): created %s\n' "$agent_id" "$cfg_path"
        ;;
      mismatch)
        if [ "$backup" -eq 1 ] && [ -e "$cfg_path" ]; then
          bak_dest=$(wf_next_backup_path "$cfg_path") || return 1
          printf '[DRY-RUN] cp -p %s %s\n' "$cfg_path" "$bak_dest"
        fi
        printf '[DRY-RUN] mcp (%s): updated %s\n' "$agent_id" "$cfg_path"
        ;;
      *)
        printf 'Error: unexpected MCP config state "%s" for %s\n' "$state" "$cfg_path" >&2
        return 1
        ;;
    esac
    return 0
  fi

  if [ "$state" = "unchanged" ]; then
    printf '[OK] (unchanged) mcp (%s): %s\n' "$agent_id" "$cfg_path"
    return 0
  fi

  if [ "$backup" -eq 1 ] && [ -e "$cfg_path" ]; then
    bak_dest=$(wf_next_backup_path "$cfg_path") || return 1
    if ! cp -p "$cfg_path" "$bak_dest"; then
      printf 'Error: failed to copy backup %s to %s\n' "$cfg_path" "$bak_dest" >&2
      return 1
    fi
    printf '[BACKUP] cp -p %s %s\n' "$cfg_path" "$bak_dest"
  fi

  rc=0
  apply_state=$(_wf_rag_mcp_invoke "$fmt" "$cfg_path" "$rag_mcp_py" "$rag_db" apply) || rc=$?
  if [ "$rc" -ne 0 ]; then
    return "$rc"
  fi
  printf '[OK] mcp (%s): %s %s\n' "$agent_id" "$apply_state" "$cfg_path"
  return 0
}
