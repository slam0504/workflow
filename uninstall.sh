#!/usr/bin/env bash
# Safe workflow skill & config uninstaller (Bash 3.2 & ShellCheck -S warning compatible)
# Preview-only by default; requires --yes to remove validated repo symlinks and --purge-config for roles.conf.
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

usage() {
  wf_msgln uninstall.usage.header "$0"
  printf '\n'
  wf_msgln uninstall.usage.desc1
  wf_msgln uninstall.usage.desc2
  printf '\n'
  wf_msgln uninstall.usage.options_title
  wf_msgln uninstall.usage.opt_home
  wf_msgln uninstall.usage.opt_config
  wf_msgln uninstall.usage.opt_yes
  wf_msgln uninstall.usage.opt_purge_config
  wf_msgln uninstall.usage.opt_dry_run
  wf_msgln uninstall.usage.opt_help
}

_resolve_cfg_path() {
  local opt_config="${1:-}"
  local opt_home="${2:-}"
  if [ -n "$opt_config" ]; then
    printf '%s\n' "$opt_config"
    return 0
  fi
  if [ -n "${WORKFLOW_CONFIG:-}" ]; then
    printf '%s\n' "$WORKFLOW_CONFIG"
    return 0
  fi
  if [ -n "$opt_home" ]; then
    printf '%s/.config/workflow/roles.conf\n' "${opt_home%/}"
    return 0
  fi
  wf_config_path
}

_csv_has() {
  local csv="${1:-}"
  local item="${2:-}"
  case ",${csv}," in
    *",${item},"*) return 0 ;;
    *) return 1 ;;
  esac
}

_dedup_csv() {
  local raw_csv="${1:-}"
  local rest token result=""

  if [ -z "$raw_csv" ]; then
    printf '\n'
    return 0
  fi

  rest="${raw_csv},"
  while [ -n "$rest" ]; do
    token="${rest%%,*}"
    rest="${rest#*,}"
    [ -n "$token" ] || continue
    if ! _csv_has "$result" "$token"; then
      if [ -z "$result" ]; then
        result="$token"
      else
        result="${result},${token}"
      fi
    fi
  done
  printf '%s\n' "$result"
}

_is_macos_system_symlink() {
  local p="${1:-}"
  local phys=""
  case "$p" in
    /tmp|/var|/etc)
      if [ -L "$p" ]; then
        phys=$(cd -P "$p" 2>/dev/null && pwd || true)
        if [ "$phys" = "/private${p}" ]; then
          return 0
        fi
      fi
      ;;
  esac
  return 1
}

# Returns 0 if dir_path is unsafe (empty, root, contains .. traversal, is a symlink,
# or has any non-OS-canonical symlink path component); returns 1 if safe.
_path_has_symlink_component() {
  local raw_dir="${1:-}"
  local norm_dir cur="" part rest

  if [ -z "$raw_dir" ]; then
    return 0
  fi

  raw_dir=$(_wf_norm_win_drive_path "$raw_dir")
  raw_dir=$(_wf_strip_trailing_slash "$raw_dir")

  case "/${raw_dir}/" in
    */../*) return 0 ;;
  esac

  case "$raw_dir" in
    /*) ;;
    *) raw_dir="${PWD%/}/${raw_dir}" ;;
  esac

  if [ -L "$raw_dir" ]; then
    return 0
  fi

  norm_dir=$(_wf_lex_norm_path "$raw_dir")
  if [ "$norm_dir" = "/" ]; then
    return 0
  fi

  rest="${norm_dir#/}"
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
    if [ -L "$cur" ]; then
      if [ "$cur" = "$norm_dir" ]; then
        return 0
      fi
      if _is_macos_system_symlink "$cur"; then
        continue
      fi
      return 0
    fi
  done

  return 1
}

opt_home=""
opt_config=""
opt_yes=0
opt_purge_config=0
opt_dry_run=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --home)
      [ "$#" -ge 2 ] || { printf 'Error: --home requires a value\n' >&2; exit 1; }
      opt_home=$(_wf_norm_win_drive_path "$2")
      shift 2
      ;;
    --config)
      [ "$#" -ge 2 ] || { printf 'Error: --config requires a value\n' >&2; exit 1; }
      opt_config=$(_wf_norm_win_drive_path "$2")
      shift 2
      ;;
    --yes)
      opt_yes=1
      shift
      ;;
    --purge-config)
      opt_purge_config=1
      shift
      ;;
    --dry-run)
      opt_dry_run=1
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

cfg_path=$(_resolve_cfg_path "$opt_config" "$opt_home")
if [ -n "$cfg_path" ]; then
  cfg_path=$(_wf_strip_trailing_slash "$cfg_path")
fi
if [ -z "$cfg_path" ]; then
  printf 'Error: unable to determine config path\n' >&2
  exit 2
fi

# Reject symlink config paths before existence check (catches broken symlinks too)
if [ -L "$cfg_path" ]; then
  printf 'Error: refusing symlink config path: %s\n' "$cfg_path" >&2
  exit 2
fi

# Missing config is idempotent (e.g. repeated uninstall after --purge-config)
if [ ! -e "$cfg_path" ]; then
  printf '[INFO] Config file not found (%s); nothing to uninstall.\n' "$cfg_path"
  exit 0
fi

# Must be a regular file
if [ ! -f "$cfg_path" ]; then
  printf 'Error: config path is not a regular file: %s\n' "$cfg_path" >&2
  exit 2
fi

# Validate config structure, agents, roles, and character safety
wf_cfg_validate "$cfg_path" || exit 2

cfg_repo_root=$(wf_cfg_get "$cfg_path" repo_root) || exit 2
cfg_repo_root=$(wf_norm_path "$cfg_repo_root")
case "/${cfg_repo_root}/" in
  */../*|*/./*)
    printf 'Error: unsafe repo_root path traversal in config: %s\n' "$cfg_repo_root" >&2
    exit 2
    ;;
esac

cfg_repo_root_clean=$(_wf_strip_trailing_slash "$cfg_repo_root")
if [ -L "$cfg_repo_root_clean" ] || [ ! -d "$cfg_repo_root_clean" ]; then
  printf 'Error: config repo_root is not a valid repository directory: %s\n' "$cfg_repo_root" >&2
  exit 2
fi

cfg_repo_root_phys=$(cd -P "$cfg_repo_root_clean" 2>/dev/null && pwd || true)
if [ -z "$cfg_repo_root_phys" ] || [ "$cfg_repo_root_phys" != "$REPO_ROOT" ]; then
  printf 'Error: config repo_root (%s) does not match this repository (%s)\n' "$cfg_repo_root" "$REPO_ROOT" >&2
  exit 2
fi

cfg_agents=$(wf_cfg_get "$cfg_path" agents) || exit 2
if ! cfg_skills=$(wf_cfg_get "$cfg_path" skills); then
  printf 'Error: missing "skills" key in config: %s\n' "$cfg_path" >&2
  exit 2
fi
wf_validate_skills_csv "$REPO_ROOT" "$cfg_skills" || exit 2

unique_agents=$(_dedup_csv "$cfg_agents")
unique_skills=$(_dedup_csv "$cfg_skills")
if [ -z "$unique_skills" ]; then
  printf 'Error: empty skills list in config: %s\n' "$cfg_path" >&2
  exit 2
fi

is_dry_run=1
if [ "$opt_yes" -eq 1 ] && [ "$opt_dry_run" -eq 0 ]; then
  is_dry_run=0
fi

# Pre-flight validation across all target skills directories and paths before any removal
plan_agents=()
plan_skills=()
plan_sources=()
plan_targets=()
plan_count=0
has_unsafe=0

if [ -n "$unique_skills" ]; then
  rest_agents="${unique_agents},"
  while [ -n "$rest_agents" ]; do
    agent="${rest_agents%%,*}"
    rest_agents="${rest_agents#*,}"
    [ -n "$agent" ] || continue

    skills_dir=$(wf_agent_skills_dir "$agent" "$opt_home") || exit 2
    if _path_has_symlink_component "$skills_dir"; then
      printf 'Error: refusing unsafe or symlinked skills directory for %s: %s (skipped)\n' "$agent" "$skills_dir" >&2
      has_unsafe=1
      continue
    fi
    if [ -e "$skills_dir" ] && [ ! -d "$skills_dir" ]; then
      printf 'Error: skills path for %s is not a directory: %s (skipped)\n' "$agent" "$skills_dir" >&2
      has_unsafe=1
      continue
    fi

    rest_skills="${unique_skills},"
    while [ -n "$rest_skills" ]; do
      skill="${rest_skills%%,*}"
      rest_skills="${rest_skills#*,}"
      [ -n "$skill" ] || continue

      src_dir=$(wf_skill_source_dir "$REPO_ROOT" "$skill") || exit 2
      target_path="${skills_dir%/}/${skill}"
      if ! wf_path_within_dir "$skills_dir" "$target_path"; then
        printf 'Error: target path escapes skills directory: %s (skipped)\n' "$target_path" >&2
        has_unsafe=1
        continue
      fi

      plan_agents[$plan_count]="$agent"
      plan_skills[$plan_count]="$skill"
      plan_sources[$plan_count]="$src_dir"
      plan_targets[$plan_count]="$target_path"
      plan_count=$((plan_count + 1))
    done
  done
fi

legacy_agy_status="skip-not-agy"
legacy_agy_dir=""
if _csv_has "$unique_agents" "agy"; then
  agy_actual_dir=$(wf_agent_skills_dir "agy" "$opt_home" 2>/dev/null || true)
  legacy_agy_dir=$(wf_legacy_agy_skills_dir "$opt_home" 2>/dev/null || true)
  if [ -n "$legacy_agy_dir" ] && [ -n "$agy_actual_dir" ] && wf_paths_equivalent "$agy_actual_dir" "$legacy_agy_dir"; then
    legacy_agy_status="skip-equivalent"
  elif [ -n "$legacy_agy_dir" ] && _path_has_symlink_component "$legacy_agy_dir"; then
    legacy_agy_status="unsafe-symlink"
    printf 'Error: refusing unsafe or symlinked legacy agy skills directory: %s (skipped)\n' "$legacy_agy_dir" >&2
    has_unsafe=1
  else
    legacy_agy_status=$(wf_legacy_agy_cleanup_status "$opt_home")
    case "$legacy_agy_status" in
      unsafe-symlink)
        printf 'Error: refusing unsafe or symlinked legacy agy skills directory: %s (skipped)\n' "${legacy_agy_dir:-<unknown>}" >&2
        has_unsafe=1
        ;;
      not-a-dir)
        printf 'Error: legacy agy skills path is not a directory: %s (skipped)\n' "${legacy_agy_dir:-<unknown>}" >&2
        has_unsafe=1
        ;;
      ready|skip-equivalent|absent)
        ;;
      *)
        printf 'Error: unexpected legacy agy skills status "%s" for %s\n' "$legacy_agy_status" "${legacy_agy_dir:-<unknown>}" >&2
        has_unsafe=1
        ;;
    esac
  fi
fi

if [ "$has_unsafe" -ne 0 ]; then
  printf 'Error: aborted before removing any files due to unsafe directory or path checks\n' >&2
  exit 2
fi

# Deduplicate plan entries by target_path string (keep first occurrence)
dedup_agents=()
dedup_skills=()
dedup_sources=()
dedup_targets=()
dedup_count=0
idx=0
while [ "$idx" -lt "$plan_count" ]; do
  cand_target="${plan_targets[$idx]}"
  is_dup=0
  dedup_i=0
  while [ "$dedup_i" -lt "$dedup_count" ]; do
    if [ "${dedup_targets[$dedup_i]}" = "$cand_target" ]; then
      is_dup=1
      break
    fi
    dedup_i=$((dedup_i + 1))
  done
  if [ "$is_dup" -eq 0 ]; then
    dedup_agents[$dedup_count]="${plan_agents[$idx]}"
    dedup_skills[$dedup_count]="${plan_skills[$idx]}"
    dedup_sources[$dedup_count]="${plan_sources[$idx]}"
    dedup_targets[$dedup_count]="$cand_target"
    dedup_count=$((dedup_count + 1))
  fi
  idx=$((idx + 1))
done

idx=0
while [ "$idx" -lt "$dedup_count" ]; do
  p_agent="${dedup_agents[$idx]}"
  p_skill="${dedup_skills[$idx]}"
  p_src="${dedup_sources[$idx]}"
  p_target="${dedup_targets[$idx]}"
  state=$(wf_symlink_state "$p_target" "$p_src")

  case "$state" in
    ok)
      if [ "$is_dry_run" -eq 1 ]; then
        printf '[DRY-RUN] remove symlink %s/%s: %s -> %s\n' "$p_agent" "$p_skill" "$p_target" "$p_src"
      else
        if [ ! -L "$p_target" ]; then
          printf '[KEEP] %s/%s: target changed to non-symlink, preserved (%s)\n' "$p_agent" "$p_skill" "$p_target"
        else
          if ! rm -f "$p_target" 2>/dev/null; then
            rmdir "$p_target"
          fi
          printf '[REMOVED] %s/%s (%s)\n' "$p_agent" "$p_skill" "$p_target"
        fi
      fi
      ;;
    missing)
      printf '[SKIP] %s/%s: missing (%s)\n' "$p_agent" "$p_skill" "$p_target"
      ;;
    conflict-file)
      if [ -d "$p_target" ]; then
        printf '[KEEP] %s/%s: directory preserved (%s)\n' "$p_agent" "$p_skill" "$p_target"
      else
        printf '[KEEP] %s/%s: regular file preserved (%s)\n' "$p_agent" "$p_skill" "$p_target"
      fi
      ;;
    conflict-foreign-link)
      printf '[KEEP] %s/%s: foreign or broken symlink preserved (%s)\n' "$p_agent" "$p_skill" "$p_target"
      ;;
    *)
      printf '[KEEP] %s/%s: unexpected state "%s" preserved (%s)\n' "$p_agent" "$p_skill" "$state" "$p_target"
      ;;
  esac
  idx=$((idx + 1))
done

if [ "$legacy_agy_status" = "ready" ]; then
  wf_cleanup_legacy_agy_skills "$REPO_ROOT" "$opt_home" "$is_dry_run" 1 "$WF_ALL_SKILLS" || exit $?
fi

if [ "$opt_purge_config" -eq 1 ]; then
  if [ "$is_dry_run" -eq 1 ]; then
    printf '[DRY-RUN] remove config %s\n' "$cfg_path"
  else
    if [ -L "$cfg_path" ] || [ ! -f "$cfg_path" ]; then
      printf 'Error: refusing to remove non-regular or symlink config: %s\n' "$cfg_path" >&2
      exit 2
    fi
    rm -f "$cfg_path"
    printf '[REMOVED] config %s\n' "$cfg_path"
  fi
else
  if [ "$is_dry_run" -eq 1 ]; then
    printf '[DRY-RUN] keep config %s (pass --purge-config to also remove it)\n' "$cfg_path"
  else
    printf '[KEEP] config preserved: %s (pass --purge-config to also remove it)\n' "$cfg_path"
  fi
fi

if [ "$is_dry_run" -eq 1 ]; then
  if [ "$opt_yes" -eq 0 ]; then
    printf '[DRY-RUN] Preview only: no files or symlinks were removed. Re-run with --yes to execute.\n'
  else
    printf '[DRY-RUN] --dry-run specified: no files or symlinks were removed.\n'
  fi
fi

exit 0
