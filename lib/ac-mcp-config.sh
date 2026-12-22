#!/usr/bin/env bash
# Safe agent-context MCP configuration wrapper for workflow agents (Bash 3.2 & ShellCheck -S warning compatible)
# Defines functions and constants only; no side effects on source.

WF_AC_MCP_SERVER_NAME="agent-context"

if [ "$(type -t wf_agent_mcp_config_relpath 2>/dev/null || true)" != "function" ]; then
  _wf_ac_mcp_lib_dir=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  # shellcheck source=workflow-common.sh
  source "${_wf_ac_mcp_lib_dir}/workflow-common.sh"
  unset _wf_ac_mcp_lib_dir
fi

if [ "$(type -t wf_next_backup_path 2>/dev/null || true)" != "function" ]; then
  _wf_ac_mcp_lib_dir=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  # shellcheck source=installer-lib.sh
  source "${_wf_ac_mcp_lib_dir}/installer-lib.sh"
  unset _wf_ac_mcp_lib_dir
fi

_wf_ac_mcp_script_path() {
  local repo_root
  repo_root=$(wf_repo_root) || return 1
  printf '%s/lib/ac_mcp_config.py\n' "${repo_root%/}"
}

_wf_ac_mcp_is_windows() {
  if [ "${WF_TEST_FORCE_WINDOWS:-0}" = "1" ]; then
    return 0
  fi
  _wf_is_windows
}

wf_ac_mcp_config_path() {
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

_wf_ac_mcp_invoke() {
  local fmt="$1"
  local cfg_path="$2"
  local ac_root="$3"
  local ac_python="$4"
  local ac_config_dir="$5"
  local ac_local_config="$6"
  shift 6
  local py_tool py_bin

  py_tool=$(_wf_ac_mcp_script_path) || return 1
  py_bin=$(wf_python_bin) || return 1

  if _wf_ac_mcp_is_windows; then
    py_tool=$(_wf_to_py_path "$py_tool") || return 1
    cfg_path=$(_wf_to_py_path "$cfg_path") || return 1
    ac_python=$(_wf_to_py_path "$ac_python") || return 1
    ac_root=$(_wf_to_py_path "$ac_root") || return 1
    if [ -n "$ac_config_dir" ]; then
      ac_config_dir=$(_wf_to_py_path "$ac_config_dir") || return 1
    fi
    if [ -n "$ac_local_config" ]; then
      ac_local_config=$(_wf_to_py_path "$ac_local_config") || return 1
    fi
  fi

  set -- \
    --format "$fmt" \
    --config-path "$cfg_path" \
    --server-name "$WF_AC_MCP_SERVER_NAME" \
    --ac-python "$ac_python" \
    --ac-root "$ac_root" \
    "$@"
  if [ -n "$ac_config_dir" ]; then
    set -- "$@" --ac-config-dir "$ac_config_dir"
  fi
  if [ -n "$ac_local_config" ]; then
    set -- "$@" --ac-local-config "$ac_local_config"
  fi

  "$py_bin" -B -I "$py_tool" "$@"
}

_wf_ac_mcp_python_from_roles_conf() {
  local home_override="${1:-}"
  local explicit_cfg="${2:-}"
  local effective_home cand_cfg val

  if [ -n "$explicit_cfg" ]; then
    cand_cfg="$explicit_cfg"
  elif [ -n "${WORKFLOW_CONFIG:-}" ]; then
    cand_cfg="$WORKFLOW_CONFIG"
  else
    effective_home="${home_override:-${WORKFLOW_HOME:-${HOME:-}}}"
    if [ -z "$effective_home" ]; then
      return 0
    fi
    effective_home=$(_wf_norm_win_drive_path "$effective_home")
    effective_home=$(_wf_strip_trailing_slash "$effective_home")
    if [ "$effective_home" = "/" ]; then
      cand_cfg="/.config/workflow/roles.conf"
    else
      cand_cfg="${effective_home}/.config/workflow/roles.conf"
    fi
  fi

  if [ -f "$cand_cfg" ] && [ ! -L "$cand_cfg" ] && wf_cfg_validate "$cand_cfg" >/dev/null 2>&1; then
    val=$(wf_cfg_get "$cand_cfg" ac_python 2>/dev/null || true)
    if [ -n "$val" ]; then
      printf '%s\n' "$val"
    fi
  fi
  return 0
}

wf_ac_mcp_resolve_python() {
  local explicit_py="${1:-}"
  local home_override="${2:-}"
  local ac_root="${3:-}"
  local explicit_cfg="${4:-}"
  local resolved="" cand

  if [ -n "$explicit_py" ]; then
    printf '%s\n' "$explicit_py"
    return 0
  fi

  resolved=$(_wf_ac_mcp_python_from_roles_conf "$home_override" "$explicit_cfg" 2>/dev/null || true)
  if [ -n "$resolved" ]; then
    printf '%s\n' "$resolved"
    return 0
  fi

  if [ "$(type -t wf_link_probe_mcp 2>/dev/null || true)" = "function" ]; then
    resolved=$(wf_link_probe_mcp "$home_override" 2>/dev/null | sed -n 's/^ac_python=//p' | head -n 1 || true)
    if [ -n "$resolved" ]; then
      printf '%s\n' "$resolved"
      return 0
    fi
  fi

  if [ -n "$ac_root" ]; then
    for cand in "${ac_root%/}/.venv/bin/python" "${ac_root%/}/.venv/bin/python3"; do
      if [ -x "$cand" ] && [ ! -d "$cand" ]; then
        case "$cand" in
          /usr/bin/python|/usr/bin/python3|/bin/python|/bin/python3) ;;
          *)
            printf '%s\n' "$cand"
            return 0
            ;;
        esac
      fi
    done
  fi
  return 0
}

wf_ac_mcp_check() {
  local agent_id="${1:-}"
  local home_override="${2:-}"
  local ac_root="${3:-}"
  local ac_python="${4:-}"
  local ac_config_dir="${5:-}"
  local ac_local_config="${6:-}"
  local fmt cfg_path

  if [ -z "$ac_python" ] && [ -n "$ac_root" ]; then
    ac_python=$(_wf_ac_mcp_python_from_roles_conf "$home_override" 2>/dev/null || true)
  fi

  fmt=$(wf_agent_mcp_config_format "$agent_id") || return 1
  cfg_path=$(wf_ac_mcp_config_path "$agent_id" "$home_override") || return 1
  if [ -z "$fmt" ] || [ -z "$cfg_path" ]; then
    printf '%s\n' "cli"
    return 0
  fi

  _wf_ac_mcp_invoke "$fmt" "$cfg_path" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config" --check
}

wf_ac_mcp_status() {
  local agent_id="${1:-}"
  local home_override="${2:-}"
  local ac_root="${3:-}"
  local ac_python="${4:-}"
  local ac_config_dir="${5:-}"
  local ac_local_config="${6:-}"

  if [ -z "$ac_python" ] && [ -n "$ac_root" ]; then
    ac_python=$(_wf_ac_mcp_python_from_roles_conf "$home_override" 2>/dev/null || true)
  fi

  if [ -z "$ac_root" ] && [ -z "$ac_python" ]; then
    printf '%s\n' "unconfigured"
    return 0
  fi

  wf_ac_mcp_check "$agent_id" "$home_override" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config"
}

wf_ac_mcp_apply() {
  local agent_id="${1:-}"
  local home_override="${2:-}"
  local ac_root="${3:-}"
  local ac_python="${4:-}"
  local ac_config_dir="${5:-}"
  local ac_local_config="${6:-}"
  local dry_run="${7:-0}"
  local backup="${8:-0}"
  local fmt cfg_path state apply_state bak_dest rc

  if [ -z "$ac_python" ] && [ -n "$ac_root" ]; then
    ac_python=$(_wf_ac_mcp_python_from_roles_conf "$home_override" 2>/dev/null || true)
  fi

  fmt=$(wf_agent_mcp_config_format "$agent_id") || return 1
  cfg_path=$(wf_ac_mcp_config_path "$agent_id" "$home_override") || return 1
  if [ -z "$fmt" ] || [ -z "$cfg_path" ]; then
    if [ "$dry_run" -eq 1 ]; then
      printf '[DRY-RUN] ac-mcp (%s): cli (skipped)\n' "$agent_id"
    else
      printf '[INFO] AC MCP for %s uses CLI mode (no MCP config file written).\n' "$agent_id"
    fi
    return 0
  fi

  rc=0
  state=$(_wf_ac_mcp_invoke "$fmt" "$cfg_path" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config" --check) || rc=$?
  if [ "$rc" -ne 0 ]; then
    return "$rc"
  fi

  if [ "$state" = "conflict" ] && [ "$backup" -ne 1 ]; then
    printf 'Error: conflict: existing %s entry in %s differs from expected configuration\n' "$WF_AC_MCP_SERVER_NAME" "$cfg_path" >&2
    return 4
  fi

  if [ "$dry_run" -eq 1 ]; then
    case "$state" in
      unchanged)
        printf '[DRY-RUN] ac-mcp (%s): unchanged %s\n' "$agent_id" "$cfg_path"
        ;;
      config-absent)
        printf '[DRY-RUN] ac-mcp (%s): created %s\n' "$agent_id" "$cfg_path"
        ;;
      missing|conflict)
        if [ "$backup" -eq 1 ] && [ -e "$cfg_path" ]; then
          bak_dest=$(wf_next_backup_path "$cfg_path") || return 1
          printf '[DRY-RUN] cp -p %s %s\n' "$cfg_path" "$bak_dest"
        fi
        printf '[DRY-RUN] ac-mcp (%s): updated %s\n' "$agent_id" "$cfg_path"
        ;;
      *)
        printf 'Error: unexpected AC MCP config state "%s" for %s\n' "$state" "$cfg_path" >&2
        return 1
        ;;
    esac
    return 0
  fi

  if [ "$state" = "unchanged" ]; then
    printf '[OK] (unchanged) ac-mcp (%s): %s\n' "$agent_id" "$cfg_path"
    return 0
  fi

  rc=0
  if [ "$backup" -eq 1 ]; then
    apply_state=$(_wf_ac_mcp_invoke "$fmt" "$cfg_path" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config" --backup) || rc=$?
  else
    apply_state=$(_wf_ac_mcp_invoke "$fmt" "$cfg_path" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config") || rc=$?
  fi
  if [ "$rc" -ne 0 ]; then
    return "$rc"
  fi
  printf '[OK] ac-mcp (%s): %s %s\n' "$agent_id" "$apply_state" "$cfg_path"
  return 0
}
