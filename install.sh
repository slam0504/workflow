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

# shellcheck source=lib/workflow-common.sh
source "$COMMON_LIB"
# shellcheck source=lib/installer-lib.sh
source "$INSTALLER_LIB"

usage() {
  printf 'Usage: %s [OPTIONS]\n' "$0"
  printf '\n'
  printf 'Options:\n'
  printf '  --agents <csv>       Comma-separated agent IDs (e.g. agy,claude,codex)\n'
  printf '  --host <id>          Agent ID for host role\n'
  printf '  --planner <id>       Agent ID for planner role\n'
  printf '  --auditor <id>       Agent ID for auditor role\n'
  printf '  --reviewer <id>      Optional agent ID for reviewer role (defaults to auditor)\n'
  printf '  --skills <csv>       Comma-separated skills (default: %s)\n' "$WF_ALL_SKILLS"
  printf '  --home <dir>         Override home directory for config and skills\n'
  printf '  --config <path>      Override roles.conf path\n'
  printf '  --non-interactive    Run without stdin prompts (requires --agents)\n'
  printf '  --dry-run            Preview planned changes without writing files\n'
  printf '  --backup             Rename conflicting targets to <target>.bak.<epoch>\n'
  printf '  --status             Print current installation config and symlink status\n'
  printf '  -h, --help           Show this help message\n'
}

_trim_ws() {
  local s="${1:-}"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s\n' "$s"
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

run_status() {
  local cfg_path="$1"
  local opt_home="$2"
  local cfg_repo_root cfg_agents cfg_host cfg_planner cfg_auditor cfg_reviewer cfg_skills
  local rest_agents agent rest_skills skill skills_dir src_dir target_path state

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
  printf 'Symlinks:\n'

  if [ -z "$cfg_skills" ]; then
    return 0
  fi

  rest_agents="${cfg_agents},"
  while [ -n "$rest_agents" ]; do
    agent="${rest_agents%%,*}"
    rest_agents="${rest_agents#*,}"
    [ -n "$agent" ] || continue
    skills_dir=$(wf_agent_skills_dir "$agent" "$opt_home") || return 2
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
  return 0
}

opt_agents=""
opt_host=""
opt_planner=""
opt_auditor=""
opt_reviewer=""
opt_skills=""
opt_home=""
opt_config=""
opt_non_interactive=0
opt_dry_run=0
opt_backup=0
opt_status=0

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
      opt_home="$2"
      shift 2
      ;;
    --config)
      [ "$#" -ge 2 ] || { printf 'Error: --config requires a value\n' >&2; exit 1; }
      opt_config="$2"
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

if [ "$opt_status" -eq 1 ]; then
  run_status "$cfg_path" "$opt_home"
  exit $?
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
  printf 'Available AI agents:\n'
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    avail_agents[$idx]="$id"
    idx=$((idx + 1))
    wf_load_agent "$id" || exit 2
    label=$("agent_${id}_label")
    cli_bin=$("agent_${id}_cli_bin")
    if command -v "$cli_bin" >/dev/null 2>&1; then
      cli_state="found"
    else
      cli_state="not found"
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
    printf 'Select agents (comma-separated IDs or numbers, e.g. agy,claude,codex or 1,2,3): '
    if ! IFS= read -r raw_agents; then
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
else
  printf 'Default role assignment: host=%s, planner=%s, auditor=%s\n' "$def_host" "$def_planner" "$def_auditor"
  case "$agents_csv" in
    *,*) ;;
    *)
      printf '[INFO] Single-agent mode (%s): planner/auditor will run in isolated fresh read-only sessions (no session resume).\n' "$agents_csv"
      ;;
  esac

  d_host="${opt_host:-$def_host}"
  d_planner="${opt_planner:-$def_planner}"
  d_auditor="${opt_auditor:-$def_auditor}"

  printf 'Role host [%s]: ' "$d_host"
  IFS= read -r ans_host || true
  ans_host=$(_trim_ws "$ans_host")
  host="${ans_host:-$d_host}"
  _validate_role_in_agents "host" "$host" "$agents_csv" || exit $?

  printf 'Role planner [%s]: ' "$d_planner"
  IFS= read -r ans_planner || true
  ans_planner=$(_trim_ws "$ans_planner")
  planner="${ans_planner:-$d_planner}"
  _validate_role_in_agents "planner" "$planner" "$agents_csv" || exit $?

  printf 'Role auditor [%s]: ' "$d_auditor"
  IFS= read -r ans_auditor || true
  ans_auditor=$(_trim_ws "$ans_auditor")
  auditor="${ans_auditor:-$d_auditor}"
  _validate_role_in_agents "auditor" "$auditor" "$agents_csv" || exit $?

  printf 'Role reviewer [%s, Enter for default]: ' "${opt_reviewer:-$auditor}"
  IFS= read -r ans_reviewer || true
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
  printf 'Available skills: %s\n' "$WF_ALL_SKILLS"
  printf 'Skills to install [%s]: ' "$d_skills"
  IFS= read -r ans_skills || true
  ans_skills=$(_trim_ws "$ans_skills")
  raw_skills="${ans_skills:-$d_skills}"
  skills_csv=$(_normalize_skills_csv "$raw_skills") || exit $?
fi

_validate_role_in_agents "host" "$host" "$agents_csv" || exit $?
_validate_role_in_agents "planner" "$planner" "$agents_csv" || exit $?
_validate_role_in_agents "auditor" "$auditor" "$agents_csv" || exit $?
if [ -n "$reviewer" ]; then
  _validate_role_in_agents "reviewer" "$reviewer" "$agents_csv" || exit $?
fi

# Build install plan and run full pre-flight check before any writes
plan_sources=()
plan_targets=()
plan_count=0

rest_agents="${agents_csv},"
while [ -n "$rest_agents" ]; do
  agent="${rest_agents%%,*}"
  rest_agents="${rest_agents#*,}"
  [ -n "$agent" ] || continue
  skills_dir=$(wf_agent_skills_dir "$agent" "$opt_home") || exit 2

  rest_skills="${skills_csv},"
  while [ -n "$rest_skills" ]; do
    skill="${rest_skills%%,*}"
    rest_skills="${rest_skills#*,}"
    [ -n "$skill" ] || continue
    src_dir=$(wf_skill_source_dir "$REPO_ROOT" "$skill") || exit 2
    target_path="${skills_dir%/}/${skill}"
    if ! wf_path_within_dir "$skills_dir" "$target_path"; then
      printf 'Error: target path escapes skills directory: %s\n' "$target_path" >&2
      exit 2
    fi
    plan_sources[$plan_count]="$src_dir"
    plan_targets[$plan_count]="$target_path"
    plan_count=$((plan_count + 1))
  done
done

_print_dry_run_config() {
  printf '[DRY-RUN] Config path: %s\n' "$cfg_path"
  printf '[DRY-RUN] Config contents:\n'
  printf '  version=1\n'
  printf '  repo_root=%s\n' "$REPO_ROOT"
  printf '  agents=%s\n' "$agents_csv"
  printf '  role.host=%s\n' "$host"
  printf '  role.planner=%s\n' "$planner"
  printf '  role.auditor=%s\n' "$auditor"
  if [ -n "$reviewer" ]; then
    printf '  role.reviewer=%s\n' "$reviewer"
  fi
  printf '  skills=%s\n' "$skills_csv"
}

_write_resolved_cfg() {
  if [ -n "$reviewer" ]; then
    wf_cfg_write "$cfg_path" "$REPO_ROOT" "$agents_csv" "$host" "$planner" "$auditor" "$reviewer" "$skills_csv"
  else
    wf_cfg_write "$cfg_path" "$REPO_ROOT" "$agents_csv" "$host" "$planner" "$auditor" "$skills_csv"
  fi
}

has_conflict=0
idx=0
while [ "$idx" -lt "$plan_count" ]; do
  st=$(wf_symlink_state "${plan_targets[$idx]}" "${plan_sources[$idx]}")
  if [ "$st" = "conflict-file" ] || [ "$st" = "conflict-foreign-link" ]; then
    if [ "$opt_backup" -ne 1 ]; then
      printf 'Error: conflict (%s) at %s\n' "$st" "${plan_targets[$idx]}" >&2
      has_conflict=1
    fi
  fi
  idx=$((idx + 1))
done

cfg_state=$(wf_config_state "$cfg_path" "$REPO_ROOT" "$agents_csv" "$host" "$planner" "$auditor" "$reviewer" "$skills_csv")
if [ "$cfg_state" = "conflict-file" ] || [ "$cfg_state" = "conflict-foreign-link" ]; then
  if [ "$opt_backup" -ne 1 ]; then
    printf 'Error: conflict (%s) at %s\n' "$cfg_state" "$cfg_path" >&2
    has_conflict=1
  fi
fi

if [ "$has_conflict" -eq 1 ]; then
  printf 'Error: aborted before writing any files due to conflicts (use --backup to rename existing targets)\n' >&2
  exit 1
fi

if [ "$opt_dry_run" -eq 1 ]; then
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

  idx=0
  while [ "$idx" -lt "$plan_count" ]; do
    wf_install_skill_link "${plan_sources[$idx]}" "${plan_targets[$idx]}" 1 "$opt_backup" || exit 1
    idx=$((idx + 1))
  done
  exit 0
fi

idx=0
while [ "$idx" -lt "$plan_count" ]; do
  wf_install_skill_link "${plan_sources[$idx]}" "${plan_targets[$idx]}" 0 "$opt_backup" || exit 1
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
exit 0
