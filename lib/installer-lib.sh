#!/usr/bin/env bash
# Shared installer/uninstaller helpers (Bash 3.2 & ShellCheck -S warning compatible)
# Defines functions and constants only; no side effects on source.

WF_ALL_SKILLS="teamwork-workflow,git-branch-workflow,bdd-acceptance"

if [ "$(type -t wf_agent_skills_dir 2>/dev/null || true)" != "function" ]; then
  _wf_installer_lib_dir=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  # shellcheck source=workflow-common.sh
  source "${_wf_installer_lib_dir}/workflow-common.sh"
  unset _wf_installer_lib_dir
fi

_wf_is_windows() {
  case "$(uname -s 2>/dev/null || true)" in
    MINGW*|MSYS*|CYGWIN*) return 0 ;;
    *) return 1 ;;
  esac
}

_wf_to_win_path() {
  local p="${1:-}"
  local drive rest
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -w "$p"
    return $?
  fi
  case "$p" in
    /[A-Za-z]/*)
      drive=$(printf '%s' "${p#/}" | cut -c1 | tr '[:lower:]' '[:upper:]')
      rest="${p#/?/}"
      rest=$(printf '%s' "$rest" | tr '/' '\\')
      printf '%s:\\%s\n' "$drive" "$rest"
      ;;
    /[A-Za-z])
      drive=$(printf '%s' "${p#/}" | tr '[:lower:]' '[:upper:]')
      printf '%s:\\\n' "$drive"
      ;;
    *)
      printf '%s\n' "$p" | tr '/' '\\'
      ;;
  esac
}

_wf_norm_win_drive_path() {
  local p="${1:-}"
  if [ -z "$p" ]; then
    printf '\n'
    return 0
  fi
  case "$p" in
    [A-Za-z]:/*|[A-Za-z]:\\*|[A-Za-z]:)
      if _wf_value_is_safe "$p"; then
        case "$p" in
          *\"*|*[[:cntrl:]]*)
            printf '%s\n' "$p"
            ;;
          *)
            wf_norm_path "$p"
            ;;
        esac
      else
        printf '%s\n' "$p"
      fi
      ;;
    *)
      printf '%s\n' "$p"
      ;;
  esac
}

_wf_to_py_path() {
  local p="${1:-}"
  local drive rest
  if [ -z "$p" ]; then
    printf '\n'
    return 0
  fi
  if [ "${WF_TEST_FORCE_WINDOWS:-0}" != "1" ] && ! _wf_is_windows; then
    printf '%s\n' "$p"
    return 0
  fi
  case "$p" in
    [A-Za-z]:/*|[A-Za-z]:\\*)
      if command -v cygpath >/dev/null 2>&1; then
        cygpath -m "$p"
        return $?
      fi
      printf '%s\n' "$p" | tr '\\' '/'
      return 0
      ;;
    *\\*)
      printf '%s\n' "$p"
      return 0
      ;;
  esac
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$p"
    return $?
  fi
  case "$p" in
    /[A-Za-z]/*)
      drive=$(printf '%s' "${p#/}" | cut -c1 | tr '[:lower:]' '[:upper:]')
      rest="${p#/?/}"
      printf '%s:/%s\n' "$drive" "$rest"
      ;;
    /[A-Za-z])
      drive=$(printf '%s' "${p#/}" | tr '[:lower:]' '[:upper:]')
      printf '%s:/\n' "$drive"
      ;;
    *)
      printf '%s\n' "$p"
      ;;
  esac
}

wf_create_dir_link() {
  local source_dir="${1:-}"
  local target_path="${2:-}"
  local win_source win_target

  if [ -z "$source_dir" ] || [ -z "$target_path" ]; then
    printf 'Error: wf_create_dir_link requires source_dir and target_path\n' >&2
    return 1
  fi

  if _wf_is_windows; then
    win_target=$(_wf_to_win_path "$target_path") || return 1
    win_source=$(_wf_to_win_path "$source_dir") || return 1
    MSYS2_ARG_CONV_EXCL="/J" cmd //c mklink /J "$win_target" "$win_source" >/dev/null
    return $?
  fi

  ln -s "$source_dir" "$target_path"
}

_wf_is_dir_link() {
  local p="${1:-}"
  [ -n "$p" ] && [ -L "$p" ]
}

_wf_remove_dir_link() {
  local target_path="${1:-}"
  if [ -z "$target_path" ] || ! _wf_is_dir_link "$target_path"; then
    return 1
  fi
  if ! rm -f "$target_path" 2>/dev/null; then
    rmdir "$target_path"
  fi
}

_wf_is_macos_system_symlink() {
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
wf_path_has_unsafe_symlink_component() {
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
      if _wf_is_macos_system_symlink "$cur"; then
        continue
      fi
      return 0
    fi
  done

  return 1
}

wf_legacy_agy_skills_dir() {
  local home_override="${1:-}"
  local effective_home

  effective_home="${home_override:-${WORKFLOW_HOME:-${HOME:-}}}"
  effective_home=$(_wf_norm_win_drive_path "$effective_home")
  effective_home=$(_wf_strip_trailing_slash "$effective_home")
  if [ -z "$effective_home" ]; then
    return 1
  fi
  if [ "$effective_home" = "/" ]; then
    printf '/.gemini/config/skills\n'
  else
    printf '%s/.gemini/config/skills\n' "$effective_home"
  fi
}

wf_paths_equivalent() {
  local p1="${1:-}"
  local p2="${2:-}"
  local n1 n2 phys1 phys2

  if [ -z "$p1" ] || [ -z "$p2" ]; then
    return 1
  fi

  p1=$(_wf_norm_win_drive_path "$p1")
  p2=$(_wf_norm_win_drive_path "$p2")
  p1=$(_wf_strip_trailing_slash "$p1")
  p2=$(_wf_strip_trailing_slash "$p2")

  case "$p1" in
    /*) ;;
    *) p1="${PWD%/}/${p1}" ;;
  esac
  case "$p2" in
    /*) ;;
    *) p2="${PWD%/}/${p2}" ;;
  esac

  n1=$(_wf_lex_norm_path "$p1")
  n2=$(_wf_lex_norm_path "$p2")
  if [ "$n1" = "$n2" ]; then
    return 0
  fi

  if [ -d "$p1" ]; then
    phys1=$(cd -P "$p1" 2>/dev/null && pwd || true)
  else
    phys1=$(_wf_resolve_dir_phys "$p1" 2>/dev/null || true)
  fi
  if [ -d "$p2" ]; then
    phys2=$(cd -P "$p2" 2>/dev/null && pwd || true)
  else
    phys2=$(_wf_resolve_dir_phys "$p2" 2>/dev/null || true)
  fi

  if [ -n "$phys1" ] && [ -n "$phys2" ] && [ "$phys1" = "$phys2" ]; then
    return 0
  fi

  return 1
}

_wf_legacy_msg() {
  local key="$1"
  local fallback_fmt="$2"
  shift 2
  if [ "$(type -t wf_msgln 2>/dev/null || true)" = "function" ]; then
    wf_msgln "$key" "$@"
  else
    # shellcheck disable=SC2059
    printf "${fallback_fmt}\n" "$@"
  fi
}

# Inspects legacy agy skills directory (~/.gemini/config/skills) relative to
# active agy skills directory and any additional protected active-agent skills
# directories (newline-separated string and/or extra positional args). Outputs one of:
#   skip-equivalent  (active agy or any protected agent dir equals legacy dir; skip cleanup)
#   absent           (legacy dir does not exist and is not a symlink)
#   unsafe-symlink   (legacy dir or an ancestor is a non-OS symlink or contains ..)
#   not-a-dir        (legacy path exists but is not a directory)
#   ready            (safe real directory ready for repo-symlink cleanup)
wf_legacy_agy_cleanup_status() {
  local home_override="${1:-}"
  local legacy_dir agy_dir nl arg rest_prot prot_dir
  if [ "$#" -gt 0 ]; then
    shift
  fi

  legacy_dir=$(wf_legacy_agy_skills_dir "$home_override") || {
    printf 'absent\n'
    return 0
  }

  agy_dir=$(wf_agent_skills_dir "agy" "$home_override" 2>/dev/null || true)
  if [ -n "$agy_dir" ] && wf_paths_equivalent "$agy_dir" "$legacy_dir"; then
    printf 'skip-equivalent\n'
    return 0
  fi

  if [ "$#" -gt 0 ]; then
    nl=$'\n'
    for arg in "$@"; do
      [ -n "$arg" ] || continue
      rest_prot="${arg}${nl}"
      while [ -n "$rest_prot" ]; do
        prot_dir="${rest_prot%%"$nl"*}"
        rest_prot="${rest_prot#*"$nl"}"
        [ -n "$prot_dir" ] || continue
        if wf_paths_equivalent "$prot_dir" "$legacy_dir"; then
          printf 'skip-equivalent\n'
          return 0
        fi
      done
    done
  fi

  if [ ! -e "$legacy_dir" ] && [ ! -L "$legacy_dir" ]; then
    printf 'absent\n'
    return 0
  fi

  if wf_path_has_unsafe_symlink_component "$legacy_dir"; then
    printf 'unsafe-symlink\n'
    return 0
  fi

  if [ ! -d "$legacy_dir" ]; then
    printf 'not-a-dir\n'
    return 0
  fi

  printf 'ready\n'
  return 0
}

# Safely cleans repo-owned symlinks under ~/.gemini/config/skills/<skill>.
# Args: <repo_root> <home_override> [dry_run=0] [strict_unsafe=0] [skills_csv=$WF_ALL_SKILLS] [protected_dirs_nl...]
# Never deletes the legacy directory itself, mcp_config.json, or any non-repo entry.
wf_cleanup_legacy_agy_skills() {
  local repo_root="${1:-}"
  local home_override="${2:-}"
  local dry_run="${3:-0}"
  local strict_unsafe="${4:-0}"
  local skills_csv="${5:-$WF_ALL_SKILLS}"
  local status legacy_dir rest_skills skill src_dir legacy_target state

  if [ "$#" -ge 5 ]; then
    shift 5
  else
    set --
  fi

  if [ -z "$repo_root" ] || [ ! -d "$repo_root" ]; then
    printf 'Error: invalid repo_root "%s"\n' "$repo_root" >&2
    return 1
  fi

  if [ "$#" -gt 0 ]; then
    status=$(wf_legacy_agy_cleanup_status "$home_override" "$@")
  else
    status=$(wf_legacy_agy_cleanup_status "$home_override")
  fi
  case "$status" in
    skip-equivalent|absent)
      return 0
      ;;
    unsafe-symlink)
      legacy_dir=$(wf_legacy_agy_skills_dir "$home_override" 2>/dev/null || true)
      if [ "$strict_unsafe" -eq 1 ]; then
        printf 'Error: refusing unsafe or symlinked legacy agy skills directory: %s\n' "${legacy_dir:-<unknown>}" >&2
        return 2
      fi
      _wf_legacy_msg "install.legacy_cleanup.skip_unsafe" \
        "[WARN] skipped legacy skills cleanup: unsafe or symlinked path (%s)" \
        "${legacy_dir:-<unknown>}" >&2
      return 0
      ;;
    not-a-dir)
      legacy_dir=$(wf_legacy_agy_skills_dir "$home_override" 2>/dev/null || true)
      if [ "$strict_unsafe" -eq 1 ]; then
        printf 'Error: legacy agy skills path is not a directory: %s\n' "${legacy_dir:-<unknown>}" >&2
        return 2
      fi
      return 0
      ;;
    ready)
      ;;
    *)
      return 1
      ;;
  esac

  legacy_dir=$(wf_legacy_agy_skills_dir "$home_override") || return 0

  rest_skills="${skills_csv},"
  while [ -n "$rest_skills" ]; do
    skill="${rest_skills%%,*}"
    rest_skills="${rest_skills#*,}"
    [ -n "$skill" ] || continue

    src_dir=$(wf_skill_source_dir "$repo_root" "$skill" 2>/dev/null) || continue
    legacy_target="${legacy_dir%/}/${skill}"

    if ! wf_path_within_dir "$legacy_dir" "$legacy_target"; then
      continue
    fi
    if ! _wf_is_dir_link "$legacy_target"; then
      continue
    fi

    state=$(wf_symlink_state "$legacy_target" "$src_dir")
    if [ "$state" != "ok" ]; then
      continue
    fi

    if [ "$dry_run" -eq 1 ]; then
      _wf_legacy_msg "install.legacy_cleanup.dry_run_remove" \
        "[DRY-RUN] remove legacy symlink %s -> %s" \
        "$legacy_target" "$src_dir"
    else
      if ! _wf_is_dir_link "$legacy_target"; then
        continue
      fi
      _wf_remove_dir_link "$legacy_target" || return 1
      _wf_legacy_msg "install.legacy_cleanup.removed" \
        "[OK] removed legacy symlink %s" \
        "$legacy_target"
    fi
  done

  return 0
}

_wf_strip_trailing_slash() {
  local p="${1:-}"
  while [ "${#p}" -gt 1 ]; do
    case "$p" in
      */) p="${p%/}" ;;
      *) break ;;
    esac
  done
  printf '%s\n' "$p"
}

_wf_lex_norm_path() {
  local raw="${1:-}"
  local IFS='/'
  local part
  local stack=()
  local top=0
  local i=0
  local out=""
  local old_noglob=0

  case "$-" in
    *f*) old_noglob=1 ;;
  esac
  set -f
  # shellcheck disable=SC2086
  for part in $raw; do
    case "$part" in
      ""|".") continue ;;
      "..")
        if [ "$top" -gt 0 ]; then
          top=$((top - 1))
          unset "stack[$top]"
        fi
        ;;
      *)
        stack[$top]="$part"
        top=$((top + 1))
        ;;
    esac
  done
  if [ "$old_noglob" -eq 0 ]; then
    set +f
  fi

  if [ "$top" -eq 0 ]; then
    printf '/\n'
    return 0
  fi

  while [ "$i" -lt "$top" ]; do
    out="${out}/${stack[$i]}"
    i=$((i + 1))
  done
  printf '%s\n' "$out"
}

_wf_resolve_dir_phys() {
  local dir_path="$1"
  local norm cur tail="" base phys_anc

  dir_path=$(_wf_norm_win_drive_path "$dir_path")
  case "$dir_path" in
    /*) ;;
    *) dir_path="${PWD%/}/${dir_path}" ;;
  esac
  norm=$(_wf_lex_norm_path "$dir_path")

  cur="$norm"
  while [ "$cur" != "/" ] && [ ! -d "$cur" ]; do
    base=$(basename "$cur")
    if [ -z "$tail" ]; then
      tail="$base"
    else
      tail="${base}/${tail}"
    fi
    cur=$(dirname "$cur")
  done

  if [ ! -d "$cur" ]; then
    return 1
  fi

  phys_anc=$(cd -P "$cur" 2>/dev/null && pwd) || return 1
  if [ -z "$tail" ]; then
    printf '%s\n' "$phys_anc"
  elif [ "$phys_anc" = "/" ]; then
    printf '/%s\n' "$tail"
  else
    printf '%s/%s\n' "${phys_anc%/}" "$tail"
  fi
}

_wf_resolve_phys_path() {
  local target="${1:-}"
  local dir link
  local hops=0
  local max_hops=40

  target=$(_wf_strip_trailing_slash "$target")
  if [ -z "$target" ]; then
    return 1
  fi
  if [ ! -L "$target" ] && [ ! -e "$target" ]; then
    return 1
  fi

  while [ -L "$target" ]; do
    hops=$((hops + 1))
    if [ "$hops" -gt "$max_hops" ]; then
      return 1
    fi
    dir=$(cd -P "$(dirname "$target")" 2>/dev/null && pwd) || return 1
    link=$(readlink "$target") || return 1
    case "$link" in
      /*) target="$link" ;;
      *) target="${dir%/}/${link}" ;;
    esac
    target=$(_wf_strip_trailing_slash "$target")
  done

  if [ -d "$target" ]; then
    (cd -P "$target" 2>/dev/null && pwd)
  elif [ -e "$target" ]; then
    dir=$(cd -P "$(dirname "$target")" 2>/dev/null && pwd) || return 1
    printf '%s/%s\n' "${dir%/}" "$(basename "$target")"
  else
    return 1
  fi
}

wf_path_within_dir() {
  local dir="${1:-}"
  local path="${2:-}"
  local norm_dir norm_path phys_dir parent_dir phys_parent base phys_path

  if [ -z "$dir" ] || [ -z "$path" ]; then
    return 1
  fi

  dir=$(_wf_norm_win_drive_path "$dir")
  path=$(_wf_norm_win_drive_path "$path")

  case "$dir" in
    /*) ;;
    *) dir="${PWD%/}/${dir}" ;;
  esac
  case "$path" in
    /*) ;;
    *) path="${PWD%/}/${path}" ;;
  esac

  norm_dir=$(_wf_lex_norm_path "$dir")
  norm_path=$(_wf_lex_norm_path "$path")

  if [ "$norm_dir" = "/" ] || [ "$norm_path" = "/" ]; then
    return 1
  fi
  if [ "$norm_path" = "$norm_dir" ]; then
    return 1
  fi

  case "$norm_path" in
    "${norm_dir%/}/"*) ;;
    *) return 1 ;;
  esac

  phys_dir=$(_wf_resolve_dir_phys "$norm_dir") || return 1
  parent_dir=$(dirname "$norm_path")
  base=$(basename "$norm_path")
  if [ -z "$base" ] || [ "$base" = "." ] || [ "$base" = ".." ]; then
    return 1
  fi

  phys_parent=$(_wf_resolve_dir_phys "$parent_dir") || return 1
  if [ "$phys_parent" = "/" ]; then
    phys_path="/${base}"
  else
    phys_path="${phys_parent%/}/${base}"
  fi

  case "$phys_path" in
    "${phys_dir%/}/"*) return 0 ;;
    *) return 1 ;;
  esac
}

wf_skill_source_dir() {
  local repo_root="${1:-}"
  local skill_name="${2:-}"
  local candidate

  if [ -z "$repo_root" ] || [ ! -d "$repo_root" ]; then
    printf 'Error: invalid repo_root "%s"\n' "$repo_root" >&2
    return 1
  fi
  case "$skill_name" in
    ""|*/*|*..*|*[!a-zA-Z0-9_-]*)
      printf 'Error: invalid skill name "%s"\n' "$skill_name" >&2
      return 1
      ;;
  esac

  candidate="${repo_root%/}/${skill_name}/skill"
  if [ ! -d "$candidate" ]; then
    printf 'Error: skill source directory not found: %s\n' "$candidate" >&2
    return 1
  fi
  (cd -P "$candidate" 2>/dev/null && pwd)
}

wf_validate_skills_csv() {
  local repo_root="${1:-}"
  local skills_csv="${2:-}"
  local rest skill

  if [ -z "$skills_csv" ]; then
    printf 'Error: skills list cannot be empty\n' >&2
    return 1
  fi
  case ",${skills_csv}," in
    *,,*)
      printf 'Error: empty skill entry in "%s"\n' "$skills_csv" >&2
      return 1
      ;;
  esac

  rest="${skills_csv},"
  while [ -n "$rest" ]; do
    skill="${rest%%,*}"
    rest="${rest#*,}"
    [ -n "$skill" ] || continue
    case ",${WF_ALL_SKILLS}," in
      *",${skill},"*) ;;
      *)
        printf 'Error: unknown skill "%s" (available: %s)\n' "$skill" "$WF_ALL_SKILLS" >&2
        return 1
        ;;
    esac
    wf_skill_source_dir "$repo_root" "$skill" >/dev/null || return 1
  done
  return 0
}

wf_rel_workflow_skill_target() {
  local subdir="${1:-}"
  local skill="${2:-}"
  local clean prefix="" rest part

  clean="${subdir#/}"
  clean=$(_wf_strip_trailing_slash "$clean")
  if [ -n "$clean" ] && [ "$clean" != "." ]; then
    rest="${clean}/"
    while [ -n "$rest" ]; do
      part="${rest%%/*}"
      rest="${rest#*/}"
      [ -n "$part" ] || continue
      prefix="${prefix}../"
    done
  fi
  printf '%s.workflow/%s/skill\n' "$prefix" "$skill"
}

wf_symlink_state() {
  local target_path="${1:-}"
  local expected_source="${2:-}"
  local actual_phys="" expected_phys="" actual_link="" target_parent=""

  target_path=$(_wf_strip_trailing_slash "$target_path")
  expected_source=$(_wf_strip_trailing_slash "$expected_source")

  if [ -z "$target_path" ]; then
    printf '%s\n' "missing"
    return 0
  fi

  if [ -L "$target_path" ]; then
    case "$expected_source" in
      ""|/*|[A-Za-z]:/*|[A-Za-z]:\\*)
        expected_phys=$(_wf_resolve_phys_path "$expected_source" || true)
        ;;
      *)
        actual_link=$(readlink "$target_path" 2>/dev/null || true)
        if [ -n "$actual_link" ] && [ "$actual_link" = "$expected_source" ]; then
          printf '%s\n' "ok"
          return 0
        fi
        target_parent=$(_wf_resolve_dir_phys "$(dirname "$target_path")" 2>/dev/null || true)
        if [ -n "$target_parent" ]; then
          expected_phys=$(_wf_resolve_phys_path "${target_parent%/}/${expected_source}" || true)
        fi
        ;;
    esac
    actual_phys=$(_wf_resolve_phys_path "$target_path" || true)
    if [ -n "$actual_phys" ] && [ -n "$expected_phys" ] && [ "$actual_phys" = "$expected_phys" ]; then
      printf '%s\n' "ok"
    else
      printf '%s\n' "conflict-foreign-link"
    fi
    return 0
  fi

  if [ -e "$target_path" ]; then
    printf '%s\n' "conflict-file"
    return 0
  fi

  printf '%s\n' "missing"
  return 0
}

wf_next_backup_path() {
  local target_path="${1:-}"
  local epoch base cand n

  target_path=$(_wf_strip_trailing_slash "$target_path")
  if [ -z "$target_path" ]; then
    return 1
  fi

  epoch=$(date +%s) || return 1
  base="${target_path}.bak.${epoch}"
  cand="$base"
  n=1
  while [ -e "$cand" ] || [ -L "$cand" ]; do
    cand="${base}.${n}"
    n=$((n + 1))
  done
  printf '%s\n' "$cand"
}

wf_backup_path() {
  local target_path="${1:-}"
  local backup_dest

  target_path=$(_wf_strip_trailing_slash "$target_path")
  if [ -z "$target_path" ] || { [ ! -e "$target_path" ] && [ ! -L "$target_path" ]; }; then
    printf 'Error: cannot backup missing path: %s\n' "${target_path:-<empty>}" >&2
    return 1
  fi

  backup_dest=$(wf_next_backup_path "$target_path") || return 1
  if ! mv "$target_path" "$backup_dest"; then
    printf 'Error: failed to backup %s to %s\n' "$target_path" "$backup_dest" >&2
    return 1
  fi
  printf '%s\n' "$backup_dest"
}

wf_install_skill_link() {
  local source_dir="${1:-}"
  local target_path="${2:-}"
  local dry_run="${3:-0}"
  local backup="${4:-0}"
  local link_target="${5:-}"
  local state parent_dir bak_dest effective_target check_source

  target_path=$(_wf_strip_trailing_slash "$target_path")
  source_dir=$(_wf_strip_trailing_slash "$source_dir")
  if [ -n "$link_target" ]; then
    link_target=$(_wf_strip_trailing_slash "$link_target")
  fi
  effective_target="${link_target:-$source_dir}"

  if [ "$dry_run" -eq 1 ] && [ -n "$link_target" ]; then
    if [ -z "$source_dir" ]; then
      printf 'Error: skill source directory not found: %s\n' "${source_dir:-<empty>}" >&2
      return 1
    fi
  elif [ -z "$source_dir" ] || [ ! -d "$source_dir" ]; then
    printf 'Error: skill source directory not found: %s\n' "${source_dir:-<empty>}" >&2
    return 1
  fi
  if [ -z "$target_path" ]; then
    printf 'Error: target symlink path cannot be empty\n' >&2
    return 1
  fi

  if [ -d "$source_dir" ]; then
    check_source="$source_dir"
  else
    check_source="$effective_target"
  fi

  state=$(wf_symlink_state "$target_path" "$check_source")
  case "$state" in
    ok)
      printf '[OK] (unchanged) %s -> %s\n' "$target_path" "$effective_target"
      return 0
      ;;
    missing)
      if [ "$dry_run" -eq 1 ]; then
        printf '[DRY-RUN] ln -s %s %s\n' "$effective_target" "$target_path"
        return 0
      fi
      parent_dir=$(dirname "$target_path")
      mkdir -p "$parent_dir" || return 1
      wf_create_dir_link "$effective_target" "$target_path" || return 1
      printf '[OK] ln -s %s %s\n' "$effective_target" "$target_path"
      return 0
      ;;
    conflict-file|conflict-foreign-link)
      if [ "$backup" -ne 1 ]; then
        printf 'Error: conflict (%s) at %s (re-run with --backup to rename existing entry)\n' "$state" "$target_path" >&2
        return 1
      fi
      if [ "$dry_run" -eq 1 ]; then
        bak_dest=$(wf_next_backup_path "$target_path") || return 1
        printf '[DRY-RUN] mv %s %s\n' "$target_path" "$bak_dest"
        printf '[DRY-RUN] ln -s %s %s\n' "$effective_target" "$target_path"
        return 0
      fi
      bak_dest=$(wf_backup_path "$target_path") || return 1
      printf '[BACKUP] mv %s %s\n' "$target_path" "$bak_dest"
      parent_dir=$(dirname "$target_path")
      mkdir -p "$parent_dir" || return 1
      wf_create_dir_link "$effective_target" "$target_path" || return 1
      printf '[OK] ln -s %s %s\n' "$effective_target" "$target_path"
      return 0
      ;;
    *)
      printf 'Error: unexpected symlink state "%s" for %s\n' "$state" "$target_path" >&2
      return 1
      ;;
  esac
}

wf_format_cfg_content_full() {
  local repo_root="${1:-}"
  local agents_csv="${2:-}"
  local host="${3:-}"
  local planner="${4:-}"
  local auditor="${5:-}"
  local reviewer="${6:-}"
  local skills_csv="${7:-}"
  local rag_root="${8:-}"
  local rag_db="${9:-}"
  local ac_root="${10:-}"
  local ac_python="${11:-}"
  local ac_config_dir="${12:-}"
  local ac_local_config="${13:-}"
  local isolation="${14:-}"
  local inline_budget="${15:-}"

  printf '# workflow roles configuration\n'
  printf 'version=1\n'
  printf 'repo_root=%s\n' "$repo_root"
  printf 'agents=%s\n' "$agents_csv"
  printf 'role.host=%s\n' "$host"
  printf 'role.planner=%s\n' "$planner"
  printf 'role.auditor=%s\n' "$auditor"
  if [ -n "$reviewer" ]; then
    printf 'role.reviewer=%s\n' "$reviewer"
  fi
  printf 'skills=%s\n' "$skills_csv"
  if [ -n "$isolation" ]; then
    printf 'isolation=%s\n' "$isolation"
  fi
  if [ -n "$inline_budget" ]; then
    printf 'inline_budget=%s\n' "$inline_budget"
  fi
  if [ -n "$rag_root" ]; then
    printf 'rag_harness_root=%s\n' "$rag_root"
  fi
  if [ -n "$rag_db" ]; then
    printf 'rag_db_path=%s\n' "$rag_db"
  fi
  if [ -n "$ac_root" ]; then
    printf 'ac_root=%s\n' "$ac_root"
  fi
  if [ -n "$ac_python" ]; then
    printf 'ac_python=%s\n' "$ac_python"
  fi
  if [ -n "$ac_config_dir" ]; then
    printf 'ac_config_dir=%s\n' "$ac_config_dir"
  fi
  if [ -n "$ac_local_config" ]; then
    printf 'ac_local_config=%s\n' "$ac_local_config"
  fi
}

wf_format_cfg_content_ac() {
  wf_format_cfg_content_full \
    "${1:-}" "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" "${7:-}" \
    "${8:-}" "${9:-}" "${10:-}" "${11:-}" "${12:-}" "${13:-}" "" ""
}

wf_format_cfg_content() {
  wf_format_cfg_content_ac \
    "${1:-}" "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" "${7:-}" \
    "${8:-}" "${9:-}" "" "" "" ""
}

wf_config_state_full() {
  local cfg_path="${1:-}"
  local repo_root="${2:-}"
  local agents_csv="${3:-}"
  local host="${4:-}"
  local planner="${5:-}"
  local auditor="${6:-}"
  local reviewer="${7:-}"
  local skills_csv="${8:-}"
  local rag_root="${9:-}"
  local rag_db="${10:-}"
  local ac_root="${11:-}"
  local ac_python="${12:-}"
  local ac_config_dir="${13:-}"
  local ac_local_config="${14:-}"
  local isolation="${15:-}"
  local inline_budget="${16:-}"
  local expected_content actual_content

  cfg_path=$(_wf_strip_trailing_slash "$cfg_path")
  if [ -z "$cfg_path" ]; then
    printf '%s\n' "missing"
    return 0
  fi

  if [ -L "$cfg_path" ]; then
    printf '%s\n' "conflict-foreign-link"
    return 0
  fi

  if [ ! -e "$cfg_path" ]; then
    printf '%s\n' "missing"
    return 0
  fi

  if [ ! -f "$cfg_path" ]; then
    printf '%s\n' "conflict-file"
    return 0
  fi

  if expected_content=$(wf_format_cfg_content_full "$repo_root" "$agents_csv" "$host" "$planner" "$auditor" "$reviewer" "$skills_csv" "$rag_root" "$rag_db" "$ac_root" "$ac_python" "$ac_config_dir" "$ac_local_config" "$isolation" "$inline_budget" && printf 'X') \
    && actual_content=$(tr -d '\r' < "$cfg_path" && printf 'X') \
    && [ "$expected_content" = "$actual_content" ] \
    && wf_cfg_validate "$cfg_path" >/dev/null 2>&1; then
    printf '%s\n' "ok"
  else
    printf '%s\n' "conflict-file"
  fi
  return 0
}

wf_config_state_ac() {
  wf_config_state_full \
    "${1:-}" "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" "${7:-}" "${8:-}" \
    "${9:-}" "${10:-}" "${11:-}" "${12:-}" "${13:-}" "${14:-}" "" ""
}

wf_config_state() {
  wf_config_state_ac \
    "${1:-}" "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" "${7:-}" "${8:-}" \
    "${9:-}" "${10:-}" "" "" "" ""
}

wf_ac_doctor_status() {
  local ac_root="${1:-}"
  local ac_python="${2:-}"
  local ac_config_dir="${3:-}"
  local ac_local_config="${4:-}"
  local timeout_sec="${WORKFLOW_AC_DOCTOR_TIMEOUT:-20}"
  local root_norm eff_cfg_dir py_bin
  local py_root_norm py_ac_python py_eff_cfg_dir py_ac_local_config

  case "$timeout_sec" in
    ""|*[!0-9]*) timeout_sec=20 ;;
    0) timeout_sec=20 ;;
  esac

  if [ -z "$ac_root" ] || [ -z "$ac_python" ]; then
    printf 'unknown|missing_config\n'
    return 0
  fi

  if ! _wf_ac_path_is_valid "ac_root" "$ac_root" >/dev/null 2>&1 \
    || ! _wf_ac_path_is_valid "ac_python" "$ac_python" >/dev/null 2>&1 \
    || ! _wf_ac_path_is_valid "ac_config_dir" "$ac_config_dir" >/dev/null 2>&1 \
    || ! _wf_ac_path_is_valid "ac_local_config" "$ac_local_config" >/dev/null 2>&1; then
    printf 'unknown|invalid_path\n'
    return 0
  fi

  root_norm=$(_wf_strip_trailing_slash "$ac_root")
  if [ ! -d "$root_norm" ] || [ ! -f "${root_norm%/}/src/agent_context/__init__.py" ]; then
    printf 'unknown|runtime_missing\n'
    return 0
  fi
  if [ ! -x "$ac_python" ]; then
    printf 'unknown|python_not_executable\n'
    return 0
  fi

  if [ -n "$ac_config_dir" ]; then
    eff_cfg_dir=$(_wf_strip_trailing_slash "$ac_config_dir")
  elif [ "$root_norm" = "/" ]; then
    eff_cfg_dir="/config"
  else
    eff_cfg_dir="${root_norm}/config"
  fi

  py_bin=$(wf_python_bin 2>/dev/null || true)
  if [ -z "$py_bin" ]; then
    printf 'unknown|runner_missing\n'
    return 0
  fi

  py_root_norm=$(_wf_to_py_path "$root_norm") || py_root_norm="$root_norm"
  py_ac_python=$(_wf_to_py_path "$ac_python") || py_ac_python="$ac_python"
  py_eff_cfg_dir=$(_wf_to_py_path "$eff_cfg_dir") || py_eff_cfg_dir="$eff_cfg_dir"
  py_ac_local_config=$(_wf_to_py_path "$ac_local_config") || py_ac_local_config="$ac_local_config"

  "$py_bin" -B -I -c '
import json, os, subprocess, sys
ac_root, ac_py, cfg_dir, local_cfg, timeout_s = sys.argv[1:6]
timeout = int(timeout_s)
root_norm = ac_root.rstrip("/")
pypath = "/src" if root_norm == "" else f"{root_norm}/src"
cmd = [ac_py, "-B", "-m", "agent_context.cli", "doctor", "--config-dir", cfg_dir]
if local_cfg:
    cmd.extend(["--local-config", local_cfg])
cmd.append("--json")
env = os.environ.copy()
env["PYTHONPATH"] = pypath
env["PYTHONDONTWRITEBYTECODE"] = "1"
try:
    res = subprocess.run(cmd, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=timeout)
except subprocess.TimeoutExpired:
    print(f"timeout|timed out after {timeout}s")
    raise SystemExit(0)
except OSError as exc:
    print(f"unknown|{exc.__class__.__name__}")
    raise SystemExit(0)
try:
    data = json.loads(res.stdout)
except Exception:
    print(f"unknown|rc={res.returncode}")
    raise SystemExit(0)
def _has_pending_work(pend):
    if pend is None:
        return False
    if not isinstance(pend, dict):
        return True
    for k in ("full_sync_work", "incremental_work", "requests", "corrupt"):
        v = pend.get(k)
        if v is not None and v != 0:
            return True
    return False

def _discovery_needs_reconcile(data):
    if "discovery" not in data:
        return False
    disc = data.get("discovery")
    if not isinstance(disc, dict):
        return True
    if disc.get("complete") is not True:
        return True
    for k in ("new", "vanished", "ownership_changed", "ambiguous", "scan_root_errors", "git_errors"):
        if disc.get(k):
            return True
    if disc.get("error") or disc.get("identity_error"):
        return True
    return False

def _needs_reconcile(data, db_st):
    if _discovery_needs_reconcile(data):
        return True
    if data.get("suggestions"):
        return True
    if _has_pending_work(data.get("pending")):
        return True
    if data.get("pending_error") or data.get("index_error"):
        return True
    if db_st and db_st != "ok":
        return True
    return False

def _has_ingest_errors(data):
    fs = data.get("full_sync")
    if isinstance(fs, dict) and fs.get("last_result") == "completed_with_errors":
        return True
    ie = data.get("ingest_errors")
    if isinstance(ie, dict):
        cnt = ie.get("count")
        if isinstance(cnt, int) and cnt > 0:
            return True
    return False

if isinstance(data, dict) and isinstance(data.get("state"), str) and data["state"].strip():
    st = data["state"].strip().replace("|", "_").replace("\n", " ").replace("\r", " ")
    db_st = str(data.get("db_state") or "").strip().replace("|", "_").replace("\n", " ").replace("\r", " ")
    if st == "clean" and _needs_reconcile(data, db_st):
        print("stale|needs_reconcile")
    elif st == "clean" and _has_ingest_errors(data):
        print("degraded|completed_with_errors")
    else:
        print(f"{st}|{db_st}")
else:
    print(f"unknown|rc={res.returncode}")
' "$py_root_norm" "$py_ac_python" "$py_eff_cfg_dir" "$py_ac_local_config" "$timeout_sec" 2>/dev/null || printf 'unknown|runner_error\n'
  return 0
}
