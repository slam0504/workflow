#!/usr/bin/env bash
# Zero-token mechanical pre-audit gate & factual review-pack generator
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

export LC_ALL=C
export GIT_OPTIONAL_LOCKS=0
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES

WORKDIR=""
MILESTONES=""
MILESTONE=""
ROUND=""
OUTPUT=""
REQUEST=""
CONSTRAINTS=""
LOG_DIR=""
LOG_DIR_EXPLICIT=0
BASE_REF=""
VERIFY_CMD=""
MAX_LOG_LINES="30"
FIXTURE_ONLY=0
TELEMETRY_FILE=""
TELEMETRY_FILE_SET=0
TELEMETRY_ALLOWED_ROOT=""
TELEMETRY_ALLOWED_ROOT_SET=0
BREAKER_INPUT=""
BREAKER_INPUT_SET=0
TASK_ID=""
TASK_ID_SET=0
RECORD_OUTCOME=""
RECORD_OUTCOME_SET=0
RUN_DIR=""
RUN_DIR_SET=0
RUN_DIR_ABS=""
BREAKER_OUT_TMP=""

usage() {
  printf '%s\n' \
    'Usage: pre-audit.sh [OPTIONS]' \
    '' \
    'Run zero-token mechanical boundary, worktree red-flag, and verify-cmd checks and output review-pack.md.' \
    '' \
    'Options:' \
    '  --workdir <dir>           Target git repository directory (required)' \
    '  --milestones <file>       Milestones plan file (required)' \
    '  --milestone <M<N>>        Target milestone ID, e.g. M1 or M2.5 (required)' \
    '  --round <R>               Audit round number (required)' \
    '  --output <review-pack.md> Output review-pack file path (required)' \
    '  --request <file>          Optional request.md path' \
    '  --constraints <file>      Optional constraints.md cache filtered by changed paths' \
    '  --log-dir <dir>           Optional log directory (default: <output-dir>/logs)' \
    '  --base-ref <ref>          Optional git base ref for diff (default: HEAD)' \
    '  --verify-cmd <cmd>        Required verification command (isolated Bash with pipefail)' \
    '  --max-log-lines <N>       Max tail lines embedded in review-pack (default: 30)' \
    '  --telemetry-file <file>   Optional routing-telemetry JSONL path' \
    '  --telemetry-allowed-root <dir>' \
    '                            Optional allowed-root boundary for telemetry operations' \
    '  --breaker-input <json>    Optional circuit-breaker input JSON (requires --telemetry-file & --task-id)' \
    '  --task-id <id>            Optional task ID for telemetry writes' \
    '  --record-outcome <result> Optional outcome (passed|failed|reworked|escalated; requires --telemetry-file & --task-id)' \
    '  --run-dir <dir>           Optional isolated run directory for heartbeat, breaker history & hard-stop' \
    '  --fixture-only            Run offline read-only triage & breaker fixture checks and exit' \
    '  -h, --help                Show this help message'
}

require_opt_val() {
  local opt="$1"
  local argc="$2"
  local val="${3:-}"
  if [ "$argc" -lt 2 ] || [ -z "$val" ]; then
    printf 'Error: %s requires a non-empty value\n' "$opt" >&2
    exit 1
  fi
}

require_telemetry_opt_val() {
  local opt="$1"
  local argc="$2"
  local val="${3:-}"
  if [ "$argc" -lt 2 ] || [ -z "$val" ] || [[ ! "$val" =~ [^[:space:]] ]]; then
    printf 'Error: %s requires a non-empty value\n' "$opt" >&2
    exit 2
  fi
  case "$val" in
    --*)
      printf 'Error: %s requires a non-empty value\n' "$opt" >&2
      exit 2
      ;;
  esac
}

_tw_resolve_script_dir() {
  local target="$1"
  local dir link
  while [ -L "$target" ]; do
    dir=$(cd -P "$(dirname "$target")" && pwd) || return 1
    link=$(readlink "$target") || return 1
    case "$link" in
      /*) target="$link" ;;
      *) target="${dir}/${link}" ;;
    esac
  done
  cd -P "$(dirname "$target")" && pwd
}

_TW_SCRIPT_DIR=$(_tw_resolve_script_dir "${BASH_SOURCE[0]}")
_TW_COMMON_LIB="${_TW_SCRIPT_DIR}/../../../lib/workflow-common.sh"
if [ -f "$_TW_COMMON_LIB" ]; then
  # shellcheck disable=SC1090
  source "$_TW_COMMON_LIB"
else
  wf_norm_path() {
    local p="${1:-}"
    local drive rest
    case "$p" in
      [A-Za-z]:/*|[A-Za-z]:\\*)
        drive=$(printf '%s' "${p%%:*}" | tr '[:upper:]' '[:lower:]')
        rest="${p#?:}"
        rest=$(printf '%s' "$rest" | tr '\\' '/')
        printf '/%s%s\n' "$drive" "$rest"
        ;;
      [A-Za-z]:)
        drive=$(printf '%s' "${p%%:*}" | tr '[:upper:]' '[:lower:]')
        printf '/%s\n' "$drive"
        ;;
      *)
        printf '%s\n' "$p"
        ;;
    esac
  }
fi

abspath() {
  local p
  local dir base prefix=""
  p=$(wf_norm_path "$1")
  if [ "$p" = "/" ]; then
    printf '/\n'
    return 0
  fi
  while [ "${#p}" -gt 1 ] && [ "${p%/}" != "$p" ]; do
    p="${p%/}"
  done
  if [ "$p" = "/" ]; then
    printf '/\n'
    return 0
  fi
  case "$p" in
    /*) ;;
    *) p="${PWD}/${p}" ;;
  esac
  dir=$(dirname "$p")
  base=$(basename "$p")
  if [ -d "$dir" ]; then
    prefix=$(cd -P "$dir" && pwd)
  else
    prefix=$(abspath "$dir")
  fi
  case "$base" in
    .|"") printf '%s\n' "$prefix" ;;
    ..)
      if [ "$prefix" = "/" ]; then
        printf '/\n'
      else
        dirname "$prefix"
      fi
      ;;
    *)
      if [ "$prefix" = "/" ]; then
        printf '/%s\n' "$base"
      else
        printf '%s/%s\n' "$prefix" "$base"
      fi
      ;;
  esac
}

count_lines() {
  LC_ALL=C awk 'END { print NR + 0 }' "$1"
}

is_same_or_inside() {
  local target="$1"
  local base="$2"
  if [ "$base" = "/" ]; then
    return 0
  fi
  [ "$target" = "$base" ] && return 0
  case "$target" in
    "${base}/"*) return 0 ;;
  esac
  return 1
}

create_verify_sandbox() {
  local workdir="$1"
  local sandbox="$2"
  local git_common_dir=""
  local git_abs_dir=""
  local item=""

  cp -Rp "${workdir}/." "${sandbox}/"
  if [ -L "${workdir}/.git" ] || [ ! -d "${workdir}/.git" ]; then
    rm -rf "${sandbox}/.git"
    mkdir -p "${sandbox}/.git"
    git_common_dir=$(git -C "$workdir" rev-parse --git-common-dir)
    case "$git_common_dir" in
      /*) ;;
      *) git_common_dir="${workdir}/${git_common_dir}" ;;
    esac
    git_common_dir=$(cd -P "$git_common_dir" && pwd)
    git_abs_dir=$(git -C "$workdir" rev-parse --absolute-git-dir)
    git_abs_dir=$(cd -P "$git_abs_dir" && pwd)
    for item in objects refs packed-refs info; do
      if [ -e "${git_common_dir}/${item}" ]; then
        cp -Rp "${git_common_dir}/${item}" "${sandbox}/.git/"
      fi
    done
    for item in HEAD index logs; do
      if [ -e "${git_abs_dir}/${item}" ]; then
        cp -Rp "${git_abs_dir}/${item}" "${sandbox}/.git/"
      fi
    done
  fi
  rm -rf "${sandbox}/.git/hooks"
  rm -f "${sandbox}/.git/config"
  printf '[core]\n\trepositoryformatversion = 0\n\tfilemode = true\n\tbare = false\n' > "${sandbox}/.git/config"
}

capture_worktree_snapshot() {
  local dir="$1"
  local out_file="$2"
  local uf=""
  local target=""
  local blob=""
  {
    printf '===HEAD===\n'
    git -C "$dir" rev-parse --verify HEAD 2>/dev/null || printf 'NO_HEAD\n'
    printf '===STATUS===\n'
    git -C "$dir" -c core.quotePath=false status --porcelain --untracked-files=all
    printf '===DIFF_CACHED===\n'
    git -C "$dir" -c core.quotePath=false diff --cached --binary --no-ext-diff
    printf '===DIFF_WORK===\n'
    git -C "$dir" -c core.quotePath=false diff --binary --no-ext-diff
    printf '===UNTRACKED===\n'
    git -C "$dir" -c core.quotePath=false ls-files --others --exclude-standard | while IFS= read -r uf || [ -n "$uf" ]; do
      [ -z "$uf" ] && continue
      if [ -L "${dir}/${uf}" ]; then
        target=$(readlink "${dir}/${uf}" 2>/dev/null || true)
        printf 'L\t%s\t%s\n' "$uf" "$target"
      elif [ -f "${dir}/${uf}" ]; then
        blob=$(git -C "$dir" hash-object -- "${dir}/${uf}" 2>/dev/null || printf 'ERR')
        printf 'F\t%s\t%s\n' "$uf" "$blob"
      else
        printf 'O\t%s\n' "$uf"
      fi
    done
  } > "$out_file"
}

path_matches_any() {
  local p="$1"
  local pat_file="$2"
  local pat=""
  p="${p#./}"
  if [ ! -s "$pat_file" ]; then
    return 1
  fi
  while IFS= read -r pat || [ -n "$pat" ]; do
    [ -z "$pat" ] && continue
    pat="${pat#./}"
    if [ "$p" = "$pat" ]; then
      return 0
    fi
    case "$pat" in
      */)
        case "$p" in
          "${pat}"*) return 0 ;;
        esac
        ;;
      *\**|*\?*|*\[*)
        # shellcheck disable=SC2254
        case "$p" in
          $pat) return 0 ;;
        esac
        ;;
    esac
  done < "$pat_file"
  return 1
}

is_safe_sandbox_path() {
  local p="$1"
  local sandbox_dir="$2"
  local orig_workdir="$3"
  if ! is_same_or_inside "$p" "$sandbox_dir"; then
    return 1
  fi
  if is_same_or_inside "$p" "$orig_workdir"; then
    return 1
  fi
  if is_same_or_inside "$p" "${sandbox_dir}/.git"; then
    return 1
  fi
  return 0
}

check_sandbox_symlinks() {
  local sandbox_dir orig_workdir out_file sandbox_prefix
  local sym relpath initial_target cur raw_target resolved_target
  local phys_target parent_dir base_name phys_parent hops is_unsafe

  sandbox_dir=$(cd -P "$1" && pwd)
  orig_workdir=$(cd -P "$2" && pwd)
  out_file="$3"
  sandbox_prefix="${sandbox_dir}/"

  : > "$out_file"
  find "$sandbox_dir" -type l -print | while IFS= read -r sym || [ -n "$sym" ]; do
    [ -z "$sym" ] && continue
    relpath="${sym#"$sandbox_prefix"}"
    initial_target=$(readlink "$sym" 2>/dev/null || true)
    is_unsafe=0
    if [ -z "$initial_target" ]; then
      is_unsafe=1
    fi
    cur="$sym"
    hops=0
    while [ "$is_unsafe" -eq 0 ] && [ -L "$cur" ]; do
      hops=$((hops + 1))
      if [ "$hops" -gt 40 ]; then
        is_unsafe=1
        break
      fi
      raw_target=$(readlink "$cur" 2>/dev/null || true)
      if [ -z "$raw_target" ]; then
        is_unsafe=1
        break
      fi
      case "$raw_target" in
        /*)
          resolved_target=$(abspath "$raw_target")
          ;;
        *)
          resolved_target=$(abspath "$(dirname "$cur")/${raw_target}")
          ;;
      esac
      if ! is_safe_sandbox_path "$resolved_target" "$sandbox_dir" "$orig_workdir"; then
        is_unsafe=1
        break
      fi
      if [ -d "$resolved_target" ]; then
        phys_target=$(cd -P "$resolved_target" 2>/dev/null && pwd || true)
        if [ -z "$phys_target" ] || ! is_safe_sandbox_path "$phys_target" "$sandbox_dir" "$orig_workdir"; then
          is_unsafe=1
          break
        fi
      else
        parent_dir=$(dirname "$resolved_target")
        base_name=$(basename "$resolved_target")
        if [ -d "$parent_dir" ]; then
          phys_parent=$(cd -P "$parent_dir" 2>/dev/null && pwd || true)
          if [ -z "$phys_parent" ]; then
            is_unsafe=1
            break
          fi
          if [ "$phys_parent" = "/" ]; then
            phys_target="/${base_name}"
          else
            phys_target="${phys_parent}/${base_name}"
          fi
          if ! is_safe_sandbox_path "$phys_target" "$sandbox_dir" "$orig_workdir"; then
            is_unsafe=1
            break
          fi
        fi
      fi
      cur="$resolved_target"
    done
    if [ "$is_unsafe" -eq 1 ]; then
      printf '%s -> %s\n' "$relpath" "$initial_target" >> "$out_file"
    fi
  done

  if [ -s "$out_file" ]; then
    return 1
  fi
  return 0
}

resolve_fixture_python_bin() {
  local cand name
  if command -v wf_python_bin >/dev/null 2>&1; then
    wf_python_bin
    return $?
  fi
  for name in python3 python; do
    cand=$(command -v "$name" 2>/dev/null || true)
    if [ -n "$cand" ] && "$cand" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  printf 'Error: Python 3.9+ not found (tried python3, python)\n' >&2
  return 1
}

run_fixture_only() {
  local repo_root="" state_gate="" triage_fixture="" breaker_fixture="" py_bin="" rc=0
  if [ -n "$WORKDIR" ]; then
    WORKDIR=$(wf_norm_path "$WORKDIR")
    if [ ! -d "$WORKDIR" ]; then
      printf 'Error: workdir not found: %s\n' "$WORKDIR" >&2
      exit 2
    fi
    repo_root=$(cd -P "$WORKDIR" && pwd)
  elif [ -d "${PWD}/tests/fixtures" ]; then
    repo_root="$PWD"
  else
    repo_root=$(cd -P "${_TW_SCRIPT_DIR}/../../.." && pwd)
  fi

  state_gate="${_TW_SCRIPT_DIR}/l0-state-gate.py"
  triage_fixture="${repo_root}/tests/fixtures/triage/benchmark_pass.json"
  breaker_fixture="${repo_root}/tests/fixtures/breaker/offline_benchmark_pass.json"

  if [ ! -f "$state_gate" ] || [ ! -r "$state_gate" ]; then
    printf 'Pre-audit fixture check failed (exit 2): missing gate script: %s\n' "$state_gate" >&2
    exit 2
  fi
  if [ ! -f "$triage_fixture" ] || [ ! -r "$triage_fixture" ]; then
    printf 'Pre-audit fixture check failed (exit 2): missing triage fixture: %s\n' "$triage_fixture" >&2
    exit 2
  fi
  if [ ! -f "$breaker_fixture" ] || [ ! -r "$breaker_fixture" ]; then
    printf 'Pre-audit fixture check failed (exit 2): missing breaker fixture: %s\n' "$breaker_fixture" >&2
    exit 2
  fi

  py_bin=$(resolve_fixture_python_bin) || exit 2

  rc=0
  "$py_bin" -B "$state_gate" triage --batch "$triage_fixture" || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf 'Pre-audit fixture check failed (exit 2): triage benchmark exited %s\n' "$rc" >&2
    exit 2
  fi

  rc=0
  "$py_bin" -B "$state_gate" circuit-breaker --batch "$breaker_fixture" || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf 'Pre-audit fixture check failed (exit 2): circuit-breaker benchmark exited %s\n' "$rc" >&2
    exit 2
  fi

  printf 'Pre-audit fixture-only passed (exit 0)\n'
  exit 0
}

telemetry_paths_overlap() {
  local cand="${1:-}"
  local tel="${2:-}"
  local mode="${3:-all}"
  local check_ancestors="1"
  local py_bin="" rc=0
  local cand_abs="" tel_abs=""
  local cand_lc="" tel_lc=""

  if [ "$mode" = "direct" ]; then
    check_ancestors="0"
  fi

  if [ -z "$cand" ] || [ -z "$tel" ]; then
    return 0
  fi

  if py_bin=$(resolve_fixture_python_bin 2>/dev/null); then
    rc=0
    PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B -c '
import os
import sys

cand_raw = sys.argv[1]
tel_raw = sys.argv[2]
check_ancestors = sys.argv[3] == "1"

if not cand_raw or not tel_raw:
    raise SystemExit(0)

def resolve_existing_realpath(path_str):
    abs_p = os.path.abspath(path_str)
    cur = abs_p
    tail = []
    while not os.path.lexists(cur):
        parent, name = os.path.split(cur)
        if parent == cur:
            break
        if name:
            tail.append(name)
        cur = parent
    base_real = os.path.realpath(cur)
    if tail:
        return os.path.normpath(os.path.join(base_real, *reversed(tail)))
    return os.path.normpath(base_real)

def nearest_existing_dir(path_str):
    cur = os.path.abspath(path_str)
    while not os.path.exists(cur):
        if os.path.lexists(cur):
            break
        parent = os.path.dirname(cur)
        if parent == cur:
            return os.path.realpath(cur)
        cur = parent
    if os.path.isdir(cur):
        return os.path.realpath(cur)
    parent = os.path.dirname(cur)
    if not parent:
        parent = cur
    return os.path.realpath(parent)

def is_case_insensitive_fs(dir_path):
    try:
        base_st = os.stat(dir_path)
        dev = base_st.st_dev
    except OSError:
        return sys.platform in ("darwin", "win32", "cygwin", "msys") or os.path.normcase("A") == os.path.normcase("a")

    cur = dir_path
    while True:
        try:
            cur_st = os.stat(cur)
        except OSError:
            break
        if cur_st.st_dev != dev:
            break
        parent = os.path.dirname(cur)
        if parent == cur:
            break
        try:
            parent_st = os.stat(parent)
        except OSError:
            break
        if parent_st.st_dev != dev:
            break
        name = os.path.basename(cur)
        if any(c.isascii() and c.isalpha() for c in name):
            alt = os.path.join(parent, name.swapcase())
            try:
                return bool(os.path.samefile(cur, alt))
            except (FileNotFoundError, NotADirectoryError):
                return False
            except OSError:
                pass
        cur = parent

    try:
        checked = 0
        with os.scandir(dir_path) as it:
            for entry in it:
                if checked >= 32:
                    break
                try:
                    est = entry.stat(follow_symlinks=False)
                except OSError:
                    continue
                if est.st_dev != dev:
                    continue
                checked += 1
                ename = entry.name
                if any(c.isascii() and c.isalpha() for c in ename):
                    alt = os.path.join(dir_path, ename.swapcase())
                    try:
                        if entry.is_symlink():
                            st1 = os.lstat(entry.path)
                            st2 = os.lstat(alt)
                            return (st1.st_dev, st1.st_ino) == (st2.st_dev, st2.st_ino)
                        return bool(os.path.samefile(entry.path, alt))
                    except (FileNotFoundError, NotADirectoryError):
                        return False
                    except OSError:
                        continue
    except OSError:
        pass

    return sys.platform in ("darwin", "win32", "cygwin", "msys") or os.path.normcase("A") == os.path.normcase("a")

def build_variants(path_str):
    norm_p = os.path.normpath(path_str)
    abs_p = os.path.abspath(path_str)
    real_p = os.path.realpath(path_str)
    existing_real_p = resolve_existing_realpath(path_str)
    existing_real_norm = resolve_existing_realpath(norm_p)
    all_v = {path_str, norm_p, abs_p, real_p, existing_real_p, existing_real_norm}
    abs_v = {abs_p, real_p, existing_real_p, existing_real_norm}
    return all_v, abs_v

def collect_ids(paths):
    ids = set()
    for p in paths:
        for fn in (os.stat, os.lstat):
            try:
                st = fn(p)
                ids.add((st.st_dev, st.st_ino))
            except (FileNotFoundError, NotADirectoryError):
                pass
    return ids

def is_ancestor(anc, desc):
    if anc == "/":
        return True
    return desc.startswith(anc + os.sep)

try:
    cand_all, cand_abs = build_variants(cand_raw)
    tel_all, tel_abs = build_variants(tel_raw)

    if cand_all & tel_all:
        raise SystemExit(0)

    for a in cand_all:
        for b in tel_all:
            try:
                if os.path.samefile(a, b):
                    raise SystemExit(0)
            except (FileNotFoundError, NotADirectoryError):
                pass

    if collect_ids(cand_all) & collect_ids(tel_all):
        raise SystemExit(0)

    if check_ancestors:
        for a in cand_abs:
            for b in tel_abs:
                if is_ancestor(a, b) or is_ancestor(b, a):
                    raise SystemExit(0)

    cand_dir = nearest_existing_dir(cand_raw)
    tel_dir = nearest_existing_dir(tel_raw)
    if is_case_insensitive_fs(cand_dir) or is_case_insensitive_fs(tel_dir):
        cand_cf = {p.casefold() for p in cand_all}
        tel_cf = {p.casefold() for p in tel_all}
        if cand_cf & tel_cf:
            raise SystemExit(0)
        if check_ancestors:
            cand_abs_cf = {p.casefold() for p in cand_abs}
            tel_abs_cf = {p.casefold() for p in tel_abs}
            for a_cf in cand_abs_cf:
                for b_cf in tel_abs_cf:
                    if is_ancestor(a_cf, b_cf) or is_ancestor(b_cf, a_cf):
                        raise SystemExit(0)

    raise SystemExit(1)
except SystemExit:
    raise
except Exception:
    raise SystemExit(0)
' "$cand" "$tel" "$check_ancestors" >/dev/null 2>&1 || rc=$?
    if [ "$rc" -eq 1 ]; then
      return 1
    fi
    return 0
  fi

  if [ "$cand" = "$tel" ]; then
    return 0
  fi
  cand_abs=$(abspath "$cand")
  tel_abs=$(abspath "$tel")
  if [ "$cand_abs" = "$tel_abs" ]; then
    return 0
  fi
  if [ "$check_ancestors" -eq 1 ]; then
    if is_same_or_inside "$cand_abs" "$tel_abs" || is_same_or_inside "$tel_abs" "$cand_abs"; then
      return 0
    fi
  else
    if is_same_or_inside "$cand_abs" "$tel_abs"; then
      return 0
    fi
  fi
  case "$(uname -s 2>/dev/null || true)" in
    Darwin|MINGW*|MSYS*|CYGWIN*)
      cand_lc=$(printf '%s' "$cand_abs" | LC_ALL=C tr '[:upper:]' '[:lower:]')
      tel_lc=$(printf '%s' "$tel_abs" | LC_ALL=C tr '[:upper:]' '[:lower:]')
      if [ "$cand_lc" = "$tel_lc" ]; then
        return 0
      fi
      if [ "$check_ancestors" -eq 1 ]; then
        if is_same_or_inside "$cand_lc" "$tel_lc" || is_same_or_inside "$tel_lc" "$cand_lc"; then
          return 0
        fi
      else
        if is_same_or_inside "$cand_lc" "$tel_lc"; then
          return 0
        fi
      fi
      ;;
  esac
  return 1
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --workdir)
      require_opt_val "$1" "$#" "${2:-}"
      WORKDIR="$2"
      shift 2
      ;;
    --milestones)
      require_opt_val "$1" "$#" "${2:-}"
      MILESTONES="$2"
      shift 2
      ;;
    --milestone)
      require_opt_val "$1" "$#" "${2:-}"
      MILESTONE="$2"
      shift 2
      ;;
    --round)
      require_opt_val "$1" "$#" "${2:-}"
      ROUND="$2"
      shift 2
      ;;
    --output)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT="$2"
      shift 2
      ;;
    --request)
      require_opt_val "$1" "$#" "${2:-}"
      REQUEST="$2"
      shift 2
      ;;
    --constraints)
      require_opt_val "$1" "$#" "${2:-}"
      CONSTRAINTS="$2"
      shift 2
      ;;
    --log-dir)
      require_opt_val "$1" "$#" "${2:-}"
      LOG_DIR="$2"
      LOG_DIR_EXPLICIT=1
      shift 2
      ;;
    --base-ref)
      require_opt_val "$1" "$#" "${2:-}"
      BASE_REF="$2"
      shift 2
      ;;
    --verify-cmd)
      require_opt_val "$1" "$#" "${2:-}"
      VERIFY_CMD="$2"
      shift 2
      ;;
    --max-log-lines)
      require_opt_val "$1" "$#" "${2:-}"
      MAX_LOG_LINES="$2"
      shift 2
      ;;
    --telemetry-file)
      require_telemetry_opt_val "$1" "$#" "${2:-}"
      TELEMETRY_FILE="$2"
      TELEMETRY_FILE_SET=1
      shift 2
      ;;
    --telemetry-file=*)
      TELEMETRY_FILE="${1#--telemetry-file=}"
      if [ -z "$TELEMETRY_FILE" ] || [[ ! "$TELEMETRY_FILE" =~ [^[:space:]] ]]; then
        printf 'Error: --telemetry-file requires a non-empty value\n' >&2
        exit 2
      fi
      TELEMETRY_FILE_SET=1
      shift
      ;;
    --telemetry-allowed-root)
      require_telemetry_opt_val "$1" "$#" "${2:-}"
      TELEMETRY_ALLOWED_ROOT="$2"
      TELEMETRY_ALLOWED_ROOT_SET=1
      shift 2
      ;;
    --telemetry-allowed-root=*)
      TELEMETRY_ALLOWED_ROOT="${1#--telemetry-allowed-root=}"
      if [ -z "$TELEMETRY_ALLOWED_ROOT" ] || [[ ! "$TELEMETRY_ALLOWED_ROOT" =~ [^[:space:]] ]]; then
        printf 'Error: --telemetry-allowed-root requires a non-empty value\n' >&2
        exit 2
      fi
      TELEMETRY_ALLOWED_ROOT_SET=1
      shift
      ;;
    --breaker-input)
      require_telemetry_opt_val "$1" "$#" "${2:-}"
      BREAKER_INPUT="$2"
      BREAKER_INPUT_SET=1
      shift 2
      ;;
    --breaker-input=*)
      BREAKER_INPUT="${1#--breaker-input=}"
      if [ -z "$BREAKER_INPUT" ] || [[ ! "$BREAKER_INPUT" =~ [^[:space:]] ]]; then
        printf 'Error: --breaker-input requires a non-empty value\n' >&2
        exit 2
      fi
      BREAKER_INPUT_SET=1
      shift
      ;;
    --task-id)
      require_telemetry_opt_val "$1" "$#" "${2:-}"
      TASK_ID="$2"
      TASK_ID_SET=1
      shift 2
      ;;
    --task-id=*)
      TASK_ID="${1#--task-id=}"
      if [ -z "$TASK_ID" ] || [[ ! "$TASK_ID" =~ [^[:space:]] ]]; then
        printf 'Error: --task-id requires a non-empty value\n' >&2
        exit 2
      fi
      TASK_ID_SET=1
      shift
      ;;
    --record-outcome)
      require_telemetry_opt_val "$1" "$#" "${2:-}"
      RECORD_OUTCOME="$2"
      RECORD_OUTCOME_SET=1
      shift 2
      ;;
    --record-outcome=*)
      RECORD_OUTCOME="${1#--record-outcome=}"
      if [ -z "$RECORD_OUTCOME" ] || [[ ! "$RECORD_OUTCOME" =~ [^[:space:]] ]]; then
        printf 'Error: --record-outcome requires a non-empty value\n' >&2
        exit 2
      fi
      RECORD_OUTCOME_SET=1
      shift
      ;;
    --run-dir)
      require_telemetry_opt_val "$1" "$#" "${2:-}"
      RUN_DIR="$2"
      RUN_DIR_SET=1
      shift 2
      ;;
    --run-dir=*)
      RUN_DIR="${1#--run-dir=}"
      if [ -z "$RUN_DIR" ] || [[ ! "$RUN_DIR" =~ [^[:space:]] ]]; then
        printf 'Error: --run-dir requires a non-empty value\n' >&2
        exit 2
      fi
      RUN_DIR_SET=1
      shift
      ;;
    --fixture-only)
      FIXTURE_ONLY=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ "$FIXTURE_ONLY" -eq 1 ]; then
  run_fixture_only
fi

if [ "$TELEMETRY_ALLOWED_ROOT_SET" -eq 1 ] && [ "$TELEMETRY_FILE_SET" -eq 0 ]; then
  printf 'Error: --telemetry-allowed-root requires --telemetry-file\n' >&2
  exit 2
fi
if [ "$BREAKER_INPUT_SET" -eq 1 ]; then
  if [ "$TELEMETRY_FILE_SET" -eq 0 ] || [ "$TASK_ID_SET" -eq 0 ]; then
    printf 'Error: --breaker-input requires both --telemetry-file and --task-id\n' >&2
    exit 2
  fi
fi
if [ "$RECORD_OUTCOME_SET" -eq 1 ]; then
  if [ "$TELEMETRY_FILE_SET" -eq 0 ] || [ "$TASK_ID_SET" -eq 0 ]; then
    printf 'Error: --record-outcome requires both --telemetry-file and --task-id\n' >&2
    exit 2
  fi
  case "$RECORD_OUTCOME" in
    passed|failed|reworked|escalated) ;;
    *)
      printf 'Error: --record-outcome must be one of passed|failed|reworked|escalated\n' >&2
      exit 2
      ;;
  esac
fi

if [ -z "$WORKDIR" ] || [ -z "$MILESTONES" ] || [ -z "$MILESTONE" ] || [ -z "$ROUND" ] || [ -z "$OUTPUT" ]; then
  printf 'Error: --workdir, --milestones, --milestone, --round, and --output are required\n' >&2
  usage >&2
  exit 1
fi

case "$ROUND" in
  ""|*[!0-9]*)
    printf 'Error: --round must be a non-negative integer (got "%s")\n' "$ROUND" >&2
    exit 1
    ;;
esac

case "$MAX_LOG_LINES" in
  ""|*[!0-9]*)
    printf 'Error: --max-log-lines must be a non-negative integer (got "%s")\n' "$MAX_LOG_LINES" >&2
    exit 1
    ;;
esac

WORKDIR=$(wf_norm_path "$WORKDIR")
if [ ! -d "$WORKDIR" ]; then
  printf 'Error: workdir not found: %s\n' "$WORKDIR" >&2
  exit 1
fi
WORKDIR=$(cd -P "$WORKDIR" && pwd)

if ! git -C "$WORKDIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  printf 'Error: workdir is not a git repository: %s\n' "$WORKDIR" >&2
  exit 1
fi

MILESTONES=$(wf_norm_path "$MILESTONES")
if [ ! -f "$MILESTONES" ] || [ ! -r "$MILESTONES" ]; then
  printf 'Error: milestones file not found: %s\n' "$MILESTONES" >&2
  exit 1
fi
MILESTONES=$(abspath "$MILESTONES")

if [ -n "$REQUEST" ]; then
  REQUEST=$(wf_norm_path "$REQUEST")
  if [ ! -f "$REQUEST" ] || [ ! -r "$REQUEST" ]; then
    printf 'Error: request file not found: %s\n' "$REQUEST" >&2
    exit 1
  fi
  REQUEST=$(abspath "$REQUEST")
fi

if [ -n "$CONSTRAINTS" ]; then
  CONSTRAINTS=$(wf_norm_path "$CONSTRAINTS")
  if [ ! -f "$CONSTRAINTS" ] || [ ! -r "$CONSTRAINTS" ]; then
    printf 'Error: constraints file not found: %s\n' "$CONSTRAINTS" >&2
    exit 1
  fi
  CONSTRAINTS=$(abspath "$CONSTRAINTS")
fi

OUTPUT_RAW="$OUTPUT"
OUTPUT=$(abspath "$OUTPUT")
if [ -d "$OUTPUT" ]; then
  OUTPUT=$(cd -P "$OUTPUT" && pwd)
fi
OUT_DIR=$(dirname "$OUTPUT")
if [ -z "$LOG_DIR" ]; then
  LOG_DIR="${OUT_DIR}/logs"
fi
LOG_DIR_RAW="$LOG_DIR"
LOG_DIR=$(abspath "$LOG_DIR")
if [ -d "$LOG_DIR" ]; then
  LOG_DIR=$(cd -P "$LOG_DIR" && pwd)
fi

if is_same_or_inside "$OUTPUT" "$WORKDIR"; then
  printf 'Error: --output must be outside --workdir (%s): %s\n' "$WORKDIR" "$OUTPUT" >&2
  exit 1
fi
if { [ -n "$VERIFY_CMD" ] || [ "$LOG_DIR_EXPLICIT" -eq 1 ]; } && is_same_or_inside "$LOG_DIR" "$WORKDIR"; then
  printf 'Error: --log-dir must be outside --workdir (%s): %s\n' "$WORKDIR" "$LOG_DIR" >&2
  exit 1
fi

run_dir_preflight() {
  local hs_script="${_TW_SCRIPT_DIR}/hard-stop.sh"
  local tel_script="${_TW_SCRIPT_DIR}/l0-routing-telemetry.py"
  local breaker_py="${_TW_SCRIPT_DIR}/l0-circuit-breaker.py"
  local thresholds_json="${_TW_SCRIPT_DIR}/../config/thresholds.json"
  local hs_rc=0
  local py_bin=""
  local derived_tid=""
  local check_file=""
  local ms_lower=""
  local expected_verify_log=""

  if [ ! -f "$hs_script" ]; then
    printf 'Error: hard-stop script not found: %s\n' "$hs_script" >&2
    exit 2
  fi

  /bin/bash "$hs_script" --guard --run-dir "$RUN_DIR" >/dev/null || hs_rc=$?
  if [ "$hs_rc" -eq 1 ]; then
    printf 'Error: pre-audit blocked by hard-stop guard (run-dir: %s)\n' "$RUN_DIR" >&2
    exit 1
  elif [ "$hs_rc" -ne 0 ]; then
    printf 'Error: invalid --run-dir for pre-audit (run-dir: %s, exit=%s)\n' "$RUN_DIR" "$hs_rc" >&2
    exit 2
  fi

  RUN_DIR_ABS=$(cd -P "$RUN_DIR" && pwd) || exit 2
  py_bin=$(resolve_fixture_python_bin) || exit 2

  derived_tid=$(PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B -c '
import importlib.util
import json
import os
import re
import stat
import sys

run_dir = sys.argv[1]
tel_path = sys.argv[2]
breaker_py_path = sys.argv[3]
thresholds_path = sys.argv[4]

def no_dup_pairs(pairs):
    obj = {}
    for k, v in pairs:
        if k in obj:
            raise ValueError(f"duplicate JSON key: {k}")
        obj[k] = v
    return obj

die = sys.exit

progress_p = os.path.join(run_dir, "progress.md")
if os.path.lexists(progress_p):
    st = os.lstat(progress_p)
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISREG(st.st_mode):
        sys.stderr.write("Error: progress.md in --run-dir must be a regular non-symlink file\n")
        die(2)

hist_p = os.path.join(run_dir, "breaker-history.json")
if os.path.lexists(hist_p):
    st = os.lstat(hist_p)
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISREG(st.st_mode):
        sys.stderr.write("Error: breaker-history.json in --run-dir must be a regular non-symlink file\n")
        die(2)
    if st.st_size > 1048576:
        sys.stderr.write("Error: breaker-history.json exceeds size limit\n")
        die(2)
    try:
        with open(hist_p, "r", encoding="utf-8") as fh:
            data = json.load(fh, object_pairs_hook=no_dup_pairs)
    except Exception as exc:
        sys.stderr.write(f"Error: invalid JSON in breaker-history.json: {exc}\n")
        die(2)
    if not isinstance(data, dict):
        sys.stderr.write("Error: breaker-history.json must be a JSON object\n")
        die(2)
    spec = importlib.util.spec_from_file_location("ebsh_tel_preflight", tel_path)
    if spec is None or spec.loader is None:
        sys.stderr.write("Error: unable to load l0-routing-telemetry.py\n")
        die(2)
    tel_mod = importlib.util.module_from_spec(spec)
    sys.modules["ebsh_tel_preflight"] = tel_mod
    spec.loader.exec_module(tel_mod)
    try:
        tel_mod.validate_breaker_input_keys(data)
    except Exception as exc:
        sys.stderr.write(f"Error: invalid breaker-history.json schema: {exc}\n")
        die(2)
    events = data.get("events")
    if not isinstance(events, list) or not all(isinstance(ev, dict) for ev in events):
        sys.stderr.write("Error: breaker-history.json events must be a list of objects\n")
        die(2)
    if len(events) > 0:
        brk_spec = importlib.util.spec_from_file_location("ebsh_brk_preflight", breaker_py_path)
        if brk_spec is None or brk_spec.loader is None:
            sys.stderr.write("Error: unable to load l0-circuit-breaker.py\n")
            die(2)
        brk_mod = importlib.util.module_from_spec(brk_spec)
        sys.modules["ebsh_brk_preflight"] = brk_mod
        brk_spec.loader.exec_module(brk_mod)
        try:
            with open(thresholds_path, "r", encoding="utf-8") as tfh:
                thresholds_raw = json.load(tfh)
            brk_cfg = brk_mod.parse_breaker_thresholds(thresholds_raw)
            brk_mod.evaluate_input_payload(data, brk_cfg)
        except Exception as exc:
            sys.stderr.write(f"Error: invalid breaker-history.json events: {exc}\n")
            die(2)

base_name = os.path.basename(run_dir)
sanitized = re.sub(r"[^A-Za-z0-9._-]+", "-", base_name).strip("._-")
if not sanitized or not re.match(r"^[A-Za-z0-9]", sanitized):
    sanitized = f"t-{sanitized}" if sanitized else "run-task"
sanitized = sanitized[:64]
if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}", sanitized):
    sanitized = "run-task"
sys.stdout.write(sanitized)
' "$RUN_DIR_ABS" "$tel_script" "$breaker_py" "$thresholds_json") || exit 2

  if [ "$TASK_ID_SET" -eq 0 ]; then
    TASK_ID="$derived_tid"
    TASK_ID_SET=1
  fi
  if [ "$TELEMETRY_FILE_SET" -eq 0 ]; then
    TELEMETRY_FILE="${RUN_DIR_ABS}/routing-telemetry.jsonl"
    TELEMETRY_FILE_SET=1
  fi
  if [ "$TELEMETRY_ALLOWED_ROOT_SET" -eq 0 ]; then
    TELEMETRY_ALLOWED_ROOT="$RUN_DIR_ABS"
    TELEMETRY_ALLOWED_ROOT_SET=1
  fi

  for check_file in \
    "${RUN_DIR_ABS}/breaker-history.json" \
    "${RUN_DIR_ABS}/hard-stop.json" \
    "${RUN_DIR_ABS}/progress.md"
  do
    if telemetry_paths_overlap "$OUTPUT" "$check_file" \
      || { [ "$OUTPUT_RAW" != "$OUTPUT" ] && telemetry_paths_overlap "$OUTPUT_RAW" "$check_file"; }; then
      printf 'Error: --output must not overlap %s\n' "$check_file" >&2
      exit 2
    fi
    if [ -n "$VERIFY_CMD" ]; then
      ms_lower=$(printf '%s' "$MILESTONE" | LC_ALL=C tr '[:upper:]' '[:lower:]')
      expected_verify_log="${LOG_DIR}/${ms_lower}-r${ROUND}-verify.log"
      if telemetry_paths_overlap "$expected_verify_log" "$check_file" \
        || telemetry_paths_overlap "$LOG_DIR" "$check_file" "direct" \
        || { [ "$LOG_DIR_RAW" != "$LOG_DIR" ] && telemetry_paths_overlap "$LOG_DIR_RAW" "$check_file" "direct"; }; then
        printf 'Error: verify log or --log-dir must not overlap %s\n' "$check_file" >&2
        exit 2
      fi
    fi
  done
}

if [ "$RUN_DIR_SET" -eq 1 ]; then
  run_dir_preflight
fi

if [ "$TELEMETRY_FILE_SET" -eq 1 ]; then
  if telemetry_paths_overlap "$OUTPUT" "$TELEMETRY_FILE" \
    || { [ "$OUTPUT_RAW" != "$OUTPUT" ] && telemetry_paths_overlap "$OUTPUT_RAW" "$TELEMETRY_FILE"; }; then
    printf 'Error: --output must not overlap --telemetry-file\n' >&2
    exit 2
  fi
  if [ -n "$VERIFY_CMD" ]; then
    MS_LOWER=$(printf '%s' "$MILESTONE" | LC_ALL=C tr '[:upper:]' '[:lower:]')
    expected_verify_log="${LOG_DIR}/${MS_LOWER}-r${ROUND}-verify.log"
    if telemetry_paths_overlap "$expected_verify_log" "$TELEMETRY_FILE" \
      || telemetry_paths_overlap "$LOG_DIR" "$TELEMETRY_FILE" "direct" \
      || { [ "$LOG_DIR_RAW" != "$LOG_DIR" ] && telemetry_paths_overlap "$LOG_DIR_RAW" "$TELEMETRY_FILE" "direct"; }; then
      printf 'Error: verify log or --log-dir must not overlap --telemetry-file\n' >&2
      exit 2
    fi
  fi
fi

RESOLVED_BASE=""
HAS_HEAD=0
if git -C "$WORKDIR" rev-parse --verify HEAD >/dev/null 2>&1; then
  HAS_HEAD=1
fi
if [ -n "$BASE_REF" ]; then
  if ! git -C "$WORKDIR" rev-parse --verify "$BASE_REF" >/dev/null 2>&1; then
    printf 'Error: --base-ref cannot be resolved in %s: %s\n' "$WORKDIR" "$BASE_REF" >&2
    exit 1
  fi
  RESOLVED_BASE="$BASE_REF"
elif [ "$HAS_HEAD" -eq 1 ]; then
  RESOLVED_BASE="HEAD"
fi

TMP_DIR=""
SANDBOX_WORK=""
INSPECT_DIR="$WORKDIR"
TARGET_MS_FILE=""
ALLOW_FILE=""
ALLOW_META_FILE=""
FORBID_FILE=""
CHANGED_FILE=""
UNTRACKED_FILE=""
DIFF_STAT_FILE=""
DIFF_RAW_FILE=""
PRE_SNAP_FILE=""
POST_SNAP_FILE=""
ORIG_PRE_SNAP_FILE=""
ORIG_POST_SNAP_FILE=""
SYMLINK_ESCAPES_FILE=""
RED_FLAGS_FILE=""
HARD_BLOCKS_FILE=""
CONSTRAINTS_IDX_FILE=""
CONSTRAINTS_MATCH_NR_FILE=""
MATCHED_CONSTRAINTS_FILE=""
TOUCHED_FILES_FILE=""
TELEMETRY_SECTION_FILE=""
RP_TMP=""
OUT_TMP=""

cleanup() {
  rm -f \
    "${TARGET_MS_FILE:-}" \
    "${ALLOW_FILE:-}" \
    "${ALLOW_META_FILE:-}" \
    "${FORBID_FILE:-}" \
    "${CHANGED_FILE:-}" \
    "${UNTRACKED_FILE:-}" \
    "${DIFF_STAT_FILE:-}" \
    "${DIFF_RAW_FILE:-}" \
    "${PRE_SNAP_FILE:-}" \
    "${POST_SNAP_FILE:-}" \
    "${ORIG_PRE_SNAP_FILE:-}" \
    "${ORIG_POST_SNAP_FILE:-}" \
    "${SYMLINK_ESCAPES_FILE:-}" \
    "${RED_FLAGS_FILE:-}" \
    "${HARD_BLOCKS_FILE:-}" \
    "${CONSTRAINTS_IDX_FILE:-}" \
    "${CONSTRAINTS_MATCH_NR_FILE:-}" \
    "${MATCHED_CONSTRAINTS_FILE:-}" \
    "${TOUCHED_FILES_FILE:-}" \
    "${TELEMETRY_SECTION_FILE:-}" \
    "${BREAKER_OUT_TMP:-}" \
    "${RP_TMP:-}" \
    "${OUT_TMP:-}"
  if [ -n "${TMP_DIR:-}" ] && [ -d "${TMP_DIR:-}" ]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

TARGET_MS_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-ms.XXXXXX") || exit 1
ALLOW_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-allow.XXXXXX") || exit 1
ALLOW_META_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-allowmeta.XXXXXX") || exit 1
FORBID_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-forbid.XXXXXX") || exit 1
CHANGED_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-chg.XXXXXX") || exit 1
UNTRACKED_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-unt.XXXXXX") || exit 1
DIFF_STAT_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-stat.XXXXXX") || exit 1
DIFF_RAW_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-diff.XXXXXX") || exit 1
PRE_SNAP_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-presnap.XXXXXX") || exit 1
POST_SNAP_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-postsnap.XXXXXX") || exit 1
ORIG_PRE_SNAP_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-origpre.XXXXXX") || exit 1
ORIG_POST_SNAP_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-origpost.XXXXXX") || exit 1
SYMLINK_ESCAPES_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-symesc.XXXXXX") || exit 1
RED_FLAGS_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-rf.XXXXXX") || exit 1
HARD_BLOCKS_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-hb.XXXXXX") || exit 1
CONSTRAINTS_IDX_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-cidx.XXXXXX") || exit 1
CONSTRAINTS_MATCH_NR_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-cnr.XXXXXX") || exit 1
MATCHED_CONSTRAINTS_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-cmatched.XXXXXX") || exit 1
TOUCHED_FILES_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-touched.XXXXXX") || exit 1
TELEMETRY_SECTION_FILE=$(mktemp "${TMPDIR:-/tmp}/preaudit-tel.XXXXXX") || exit 1
RP_TMP=$(mktemp "${TMPDIR:-/tmp}/preaudit-rp.XXXXXX") || exit 1

# Extract exact target milestone section
rc=0
awk -v target="$MILESTONE" '
  function is_target_milestone(line, t,    prefix, rest) {
    prefix = "### " t
    if (substr(line, 1, length(prefix)) != prefix) return 0
    rest = substr(line, length(prefix) + 1)
    return (rest ~ /^[[:space:]]*:/)
  }
  {
    sub(/\r$/, "")
    if (is_target_milestone($0, target)) {
      found = 1
      in_m = 1
      print $0
      next
    }
    if (in_m) {
      if ($0 ~ /^## / || $0 ~ /^### /) {
        exit
      }
      print $0
    }
  }
  END {
    if (!found) exit 2
  }
' "$MILESTONES" > "$TARGET_MS_FILE" || rc=$?

if [ "$rc" -ne 0 ]; then
  if [ "$rc" -eq 2 ]; then
    printf 'Error: milestone %s not found in %s\n' "$MILESTONE" "$MILESTONES" >&2
  else
    printf 'Error: failed to parse milestones file %s\n' "$MILESTONES" >&2
  fi
  exit 1
fi

extract_boundary_patterns() {
  local field_name="$1"
  local out_file="$2"
  local meta_file="${3:-}"
  awk -v fname="$field_name" -v meta_file="$meta_file" '
    BEGIN {
      declared = 0
      explicit_none = 0
      in_field = 0
    }
    function is_none_token(tok,    lt) {
      lt = tolower(tok)
      return (lt == "" || lt == "-" || lt == "無" || lt == "無。" || lt == "(無)" || lt == "（無）" || lt == "none" || lt == "n/a")
    }
    function emit_tokens(raw,    i, n, arr, tok) {
      gsub(/`/, "", raw)
      gsub(/、/, " ", raw)
      gsub(/[,;]/, " ", raw)
      n = split(raw, arr, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        tok = arr[i]
        sub(/^[[:space:]]+/, "", tok)
        sub(/[[:space:]]+$/, "", tok)
        sub(/^\.\//, "", tok)
        if (tok == "" || tok == "-" || tok == "*" || tok == "。") continue
        if (is_none_token(tok)) {
          explicit_none = 1
          continue
        }
        if (!seen[tok]++) {
          print tok
        }
      }
    }
    {
      sub(/\r$/, "")
      if ($0 ~ ("^[[:space:]]*-[[:space:]]*\\*\\*" fname "\\*\\*(：|:)")) {
        declared = 1
        in_field = 1
        line = $0
        sub(("^[[:space:]]*-[[:space:]]*\\*\\*" fname "\\*\\*(：|:)[[:space:]]*"), "", line)
        emit_tokens(line)
        next
      }
      if (in_field) {
        if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*[^*]+\*\*(：|:)/ || $0 ~ /^##/) {
          in_field = 0
          next
        }
        if ($0 ~ /^[[:space:]]*$/) {
          in_field = 0
          next
        }
        line = $0
        sub(/^[[:space:]]*([-*]|[0-9]+\.)[[:space:]]+/, "", line)
        emit_tokens(line)
      }
    }
    END {
      if (meta_file != "") {
        printf "%d %d\n", declared, explicit_none > meta_file
      }
    }
  ' "$TARGET_MS_FILE" > "$out_file"
}

extract_boundary_patterns "允許修改檔案" "$ALLOW_FILE" "$ALLOW_META_FILE"
extract_boundary_patterns "禁止修改檔案" "$FORBID_FILE"

ALLOW_DECLARED=0
ALLOW_EXPLICIT_NONE=0
if [ -s "$ALLOW_META_FILE" ]; then
  read -r ALLOW_DECLARED ALLOW_EXPLICIT_NONE < "$ALLOW_META_FILE"
fi

if [ -s "$ALLOW_FILE" ]; then
  ALLOW_MODE="list"
elif [ "$ALLOW_DECLARED" -eq 1 ]; then
  ALLOW_MODE="none"
else
  ALLOW_MODE="unset"
fi

check_boundaries() {
  if [ -n "$RESOLVED_BASE" ]; then
    git -C "$INSPECT_DIR" -c core.quotePath=false diff --no-renames --name-only "$RESOLVED_BASE" | awk 'NF && !seen[$0]++ { print }' > "$CHANGED_FILE"
  else
    {
      git -C "$INSPECT_DIR" -c core.quotePath=false diff --cached --no-renames --name-only
      git -C "$INSPECT_DIR" -c core.quotePath=false diff --no-renames --name-only
    } | awk 'NF && !seen[$0]++ { print }' > "$CHANGED_FILE"
  fi

  git -C "$INSPECT_DIR" -c core.quotePath=false ls-files --others --exclude-standard | awk 'NF && !seen[$0]++ { print }' > "$UNTRACKED_FILE"

  while IFS= read -r chg || [ -n "$chg" ]; do
    [ -z "$chg" ] && continue
    if path_matches_any "$chg" "$FORBID_FILE"; then
      printf -- '- [硬阻塞:越界修改] `%s`（命中禁止修改檔案）\n' "$chg" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
    elif [ "$ALLOW_MODE" = "none" ]; then
      printf -- '- [硬阻塞:越界修改] `%s`（允許修改檔案為空／無，禁止修改任何檔案）\n' "$chg" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
    elif [ "$ALLOW_MODE" = "list" ] && ! path_matches_any "$chg" "$ALLOW_FILE"; then
      printf -- '- [硬阻塞:越界修改] `%s`（超出允許修改檔案範圍）\n' "$chg" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
    fi
  done < "$CHANGED_FILE"

  while IFS= read -r unt || [ -n "$unt" ]; do
    [ -z "$unt" ] && continue
    if path_matches_any "$unt" "$FORBID_FILE"; then
      printf -- '- [硬阻塞:未追蹤殘留檔] `%s`（命中禁止修改檔案）\n' "$unt" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
    elif [ "$ALLOW_MODE" = "none" ]; then
      printf -- '- [硬阻塞:未追蹤殘留檔] `%s`（允許修改檔案為空／無，禁止新增任何檔案）\n' "$unt" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
    elif ! path_matches_any "$unt" "$ALLOW_FILE"; then
      printf -- '- [硬阻塞:未追蹤殘留檔] `%s`（不在允許修改檔案範圍內）\n' "$unt" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
    fi
  done < "$UNTRACKED_FILE"
}

# Check the original tree before copying it or executing any command.
HARD_BLOCK=0
if [ "$ALLOW_MODE" = "unset" ]; then
  printf -- '- [硬阻塞:缺少修改範圍] 未宣告允許修改檔案\n' >> "$HARD_BLOCKS_FILE"
  HARD_BLOCK=1
fi
if [[ ! "$VERIFY_CMD" =~ [^[:space:]] ]]; then
  printf -- '- [硬阻塞:缺少驗收指令] 必須提供 --verify-cmd\n' >> "$HARD_BLOCKS_FILE"
  HARD_BLOCK=1
fi
check_boundaries

VERIFY_LOG=""
VERIFY_RC=""
VERIFY_LOG_LINES=0
VERIFY_SKIPPED_SYMLINK=0
VERIFY_SKIPPED_ISOLATION=0
if [ "$HARD_BLOCK" -eq 0 ]; then
  TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/preaudit-sandbox.XXXXXX") || exit 1
  SANDBOX_WORK="${TMP_DIR}/verify-sandbox"
  mkdir -p "$SANDBOX_WORK"
  SANDBOX_WORK=$(cd -P "$SANDBOX_WORK" && pwd)
  create_verify_sandbox "$WORKDIR" "$SANDBOX_WORK"
  INSPECT_DIR="$SANDBOX_WORK"

  if ! check_sandbox_symlinks "$SANDBOX_WORK" "$WORKDIR" "$SYMLINK_ESCAPES_FILE"; then
    VERIFY_SKIPPED_SYMLINK=1
    HARD_BLOCK=1
    while IFS= read -r esc_line || [ -n "$esc_line" ]; do
      [ -z "$esc_line" ] && continue
      printf -- '- [硬阻塞:驗收沙盒符號連結逃逸] %s（可能寫回原始工作樹或沙盒外，已拒絕執行 --verify-cmd）\n' "$esc_line" >> "$HARD_BLOCKS_FILE"
    done < "$SYMLINK_ESCAPES_FILE"
  else
    sb_real=$(cd -P "$SANDBOX_WORK" && pwd)
    sb_top=$(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_INDEX_FILE -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SANDBOX_WORK" rev-parse --show-toplevel 2>/dev/null || true)
    if [ -n "$sb_top" ] && [ -d "$sb_top" ]; then
      sb_top=$(cd -P "$sb_top" && pwd)
    fi
    sb_git=$(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_INDEX_FILE -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SANDBOX_WORK" rev-parse --absolute-git-dir 2>/dev/null || true)
    if [ -n "$sb_git" ] && [ -d "$sb_git" ]; then
      sb_git=$(cd -P "$sb_git" && pwd)
    fi
    if [ "$sb_top" != "$sb_real" ] || [ "$sb_git" != "${sb_real}/.git" ]; then
      VERIFY_SKIPPED_ISOLATION=1
      INSPECT_DIR="$WORKDIR"
      HARD_BLOCK=1
      printf -- '- [硬阻塞:驗收沙盒工作樹隔離失敗] 沙盒 Git 工作樹或 gitdir 未嚴格落於沙盒目錄內（已拒絕執行 --verify-cmd）\n' >> "$HARD_BLOCKS_FILE"
    else
      capture_worktree_snapshot "$SANDBOX_WORK" "$PRE_SNAP_FILE"
      capture_worktree_snapshot "$WORKDIR" "$ORIG_PRE_SNAP_FILE"
      mkdir -p "$LOG_DIR"
      MS_LOWER=$(printf '%s' "$MILESTONE" | LC_ALL=C tr '[:upper:]' '[:lower:]')
      VERIFY_LOG="${LOG_DIR}/${MS_LOWER}-r${ROUND}-verify.log"
      if ! (set -C; : > "$VERIFY_LOG") 2>/dev/null; then
        VERIFY_LOG=$(mktemp "${VERIFY_LOG}.XXXXXX")
      fi
      VERIFY_RC=0
      (
        unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
        cd "$SANDBOX_WORK" && /bin/bash -o pipefail -c "$VERIFY_CMD"
      ) > "$VERIFY_LOG" 2>&1 || VERIFY_RC=$?
      VERIFY_LOG_LINES=$(count_lines "$VERIFY_LOG")
      capture_worktree_snapshot "$SANDBOX_WORK" "$POST_SNAP_FILE"
      capture_worktree_snapshot "$WORKDIR" "$ORIG_POST_SNAP_FILE"
    fi
  fi
fi

# Check for new out-of-scope paths introduced by the command as well.
if [ -n "$VERIFY_RC" ]; then
  check_boundaries
fi

if [ -n "$RESOLVED_BASE" ]; then
  git -C "$INSPECT_DIR" -c core.quotePath=false diff --stat --no-color "$RESOLVED_BASE" > "$DIFF_STAT_FILE"
  git -C "$INSPECT_DIR" -c core.quotePath=false diff --no-renames -U0 --full-index --no-color --no-ext-diff "$RESOLVED_BASE" > "$DIFF_RAW_FILE"
else
  {
    git -C "$INSPECT_DIR" -c core.quotePath=false diff --cached --stat --no-color
    git -C "$INSPECT_DIR" -c core.quotePath=false diff --stat --no-color
  } > "$DIFF_STAT_FILE"
  {
    git -C "$INSPECT_DIR" -c core.quotePath=false diff --cached --no-renames -U0 --full-index --no-color --no-ext-diff
    git -C "$INSPECT_DIR" -c core.quotePath=false diff --no-renames -U0 --full-index --no-color --no-ext-diff
  } > "$DIFF_RAW_FILE"
fi

if [ -n "$VERIFY_RC" ]; then
  if [ "$VERIFY_RC" -ne 0 ]; then
    printf -- '- [硬阻塞:驗收指令失敗] `%s` exit %s（完整 log：%s）\n' "$VERIFY_CMD" "$VERIFY_RC" "$VERIFY_LOG" >> "$HARD_BLOCKS_FILE"
    HARD_BLOCK=1
  fi
  if ! cmp -s "$ORIG_PRE_SNAP_FILE" "$ORIG_POST_SNAP_FILE"; then
    printf -- '- [硬阻塞:驗收指令污染工作樹] `%s` 執行期間原始工作樹狀態或檔案內容出現異動\n' "$VERIFY_CMD" >> "$HARD_BLOCKS_FILE"
    HARD_BLOCK=1
  elif ! cmp -s "$PRE_SNAP_FILE" "$POST_SNAP_FILE"; then
    printf -- '- [硬阻塞:驗收指令污染工作樹] `%s` 執行期間改動了工作樹狀態或檔案內容（已於隔離快照攔截，原始工作樹未受影響）\n' "$VERIFY_CMD" >> "$HARD_BLOCKS_FILE"
    HARD_BLOCK=1
  fi
fi

# Collect mechanical red flags (advisory only; do NOT trigger exit 2)
STASH_LIST=$(git -C "$WORKDIR" stash list 2>/dev/null || true)
if [ -n "$STASH_LIST" ]; then
  STASH_COUNT=$(printf '%s\n' "$STASH_LIST" | awk 'NF { c++ } END { print c + 0 }')
  printf -- '- [紅旗:git-stash] 工作樹存在 %s 筆 git stash 紀錄（請確認未混入非目標狀態）\n' "$STASH_COUNT" >> "$RED_FLAGS_FILE"
fi

if [ -s "$DIFF_RAW_FILE" ]; then
  awk '
    {
      sub(/\r$/, "")
      if ($0 ~ /^diff --git /) {
        cur_file = ""
        in_hunk = 0
        next
      }
      if ($0 ~ /^\+\+\+ b\//) {
        cur_file = substr($0, 7)
        next
      }
      if ($0 ~ /^\+\+\+ \/dev\/null/) {
        cur_file = ""
        next
      }
      if ($0 ~ /^@@ /) {
        h = $0
        sub(/^@@ [^+]+\+/, "", h)
        sub(/[^0-9].*$/, "", h)
        line_no = h + 0
        in_hunk = 1
        next
      }
      if (in_hunk && cur_file != "") {
        if (substr($0, 1, 1) == "+" && substr($0, 1, 3) != "+++") {
          content = substr($0, 2)
          lc = tolower(content)
          if (content ~ /(TODO|FIXME|NotImplementedError|xit\(|pytest\.mark\.skip|t\.Skip)/ || index(lc, "not implemented") > 0) {
            snippet = content
            gsub(/^[[:space:]]+/, "", snippet)
            gsub(/`/, "'"'"'", snippet)
            if (length(snippet) > 120) {
              # LC_ALL=C counts bytes. Back up if the first omitted byte
              # continues a UTF-8 character.
              cut_at = 117
              while (cut_at > 0 && substr(snippet, cut_at + 1, 1) ~ /[\200-\277]/) cut_at--
              snippet = substr(snippet, 1, cut_at) "..."
            }
            printf "- [紅旗:新增行關鍵字] %s:%d -> `%s`\n", cur_file, line_no, snippet
          }
          line_no++
        }
      }
    }
  ' "$DIFF_RAW_FILE" >> "$RED_FLAGS_FILE"
fi

path_matches_one() {
  local p="$1"
  local pat="$2"
  p="${p#./}"
  pat="${pat#./}"
  if [ "$p" = "$pat" ]; then
    return 0
  fi
  case "$pat" in
    */)
      case "$p" in
        "${pat}"*) return 0 ;;
      esac
      ;;
    *\**|*\?*|*\[*)
      # shellcheck disable=SC2254
      case "$p" in
        $pat) return 0 ;;
      esac
      ;;
  esac
  return 1
}

if [ -n "$CONSTRAINTS" ]; then
  cat "$CHANGED_FILE" "$UNTRACKED_FILE" | awk 'NF && !seen[$0]++ { print }' > "$TOUCHED_FILES_FILE"
  awk '{
    sub(/\r$/, "")
    raw = $0
    if (match(raw, /\([[:space:]]*[Pp][Aa][Tt][Hh][Ss][[:space:]]*:[[:space:]]*[^)]*\)/)) {
      inside = substr(raw, RSTART + 1, RLENGTH - 2)
      sub(/^[[:space:]]*[Pp][Aa][Tt][Hh][Ss][[:space:]]*:[[:space:]]*/, "", inside)
      gsub(/`/, "", inside)
      gsub(/、/, " ", inside)
      gsub(/[,;]/, " ", inside)
      n = split(inside, arr, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        t = arr[i]
        sub(/^\.\//, "", t)
        if (t != "") {
          printf "%d %s\n", NR, t
        }
      }
    }
  }' "$CONSTRAINTS" > "$CONSTRAINTS_IDX_FILE"

  : > "$CONSTRAINTS_MATCH_NR_FILE"
  while IFS=' ' read -r nr c_pat || [ -n "$nr" ]; do
    [ -z "$nr" ] && continue
    [ -z "$c_pat" ] && continue
    if [ "$c_pat" = "*" ]; then
      printf '%s\n' "$nr" >> "$CONSTRAINTS_MATCH_NR_FILE"
      continue
    fi
    if [ -s "$TOUCHED_FILES_FILE" ]; then
      while IFS= read -r t_path || [ -n "$t_path" ]; do
        [ -z "$t_path" ] && continue
        if path_matches_one "$t_path" "$c_pat" || path_matches_one "$c_pat" "$t_path"; then
          printf '%s\n' "$nr" >> "$CONSTRAINTS_MATCH_NR_FILE"
          break
        fi
      done < "$TOUCHED_FILES_FILE"
    fi
  done < "$CONSTRAINTS_IDX_FILE"

  if [ -s "$CONSTRAINTS_MATCH_NR_FILE" ]; then
    awk '
      NR == FNR { keep[$1] = 1; next }
      { sub(/\r$/, ""); if (FNR in keep) print $0 }
    ' "$CONSTRAINTS_MATCH_NR_FILE" "$CONSTRAINTS" > "$MATCHED_CONSTRAINTS_FILE"
  else
    : > "$MATCHED_CONSTRAINTS_FILE"
  fi
fi

format_pattern_list() {
  local pf="$1"
  if [ ! -s "$pf" ]; then
    printf '（無限制／未指定）'
    return 0
  fi
  awk 'BEGIN { first = 1 } NF { if (!first) printf ", "; printf "`%s`", $0; first = 0 }' "$pf"
}

MS_LINES=$(count_lines "$MILESTONES")
if [ "$ALLOW_MODE" = "none" ]; then
  if [ "$ALLOW_EXPLICIT_NONE" -eq 1 ]; then
    ALLOW_DESC="（明確為無／禁止修改任何檔案）"
  else
    ALLOW_DESC="（空白清單／禁止修改任何檔案）"
  fi
elif [ "$ALLOW_MODE" = "unset" ]; then
  ALLOW_DESC="（未宣告，禁止送審）"
else
  ALLOW_DESC=$(format_pattern_list "$ALLOW_FILE")
fi
FORBID_DESC=$(format_pattern_list "$FORBID_FILE")

PENDING_RAG_LINE=""
PENDING_SCRIPT="${_TW_SCRIPT_DIR}/pre-audit-pending.sh"
if [ -f "$PENDING_SCRIPT" ] && [ -r "$PENDING_SCRIPT" ]; then
  pending_rc=0
  pending_raw=""
  pending_raw=$(/bin/bash "$PENDING_SCRIPT" 2>/dev/null) || pending_rc=$?
  if [ "$pending_rc" -eq 0 ] && [ -n "$pending_raw" ]; then
    pending_first=$(printf '%s\n' "$pending_raw" | LC_ALL=C awk 'NF { sub(/\r$/, ""); print $0; exit }')
    case "$pending_first" in
      "Pending RAG Approvals: "*)
        PENDING_RAG_LINE="$pending_first"
        ;;
    esac
  fi
fi
if [ -z "$PENDING_RAG_LINE" ]; then
  PENDING_RAG_LINE="Pending RAG Approvals: unknown (pending_script_failed)"
fi

telemetry_extract_reason() {
  local py_bin="$1"
  local raw_json="$2"
  local fallback="$3"
  local parsed=""
  parsed=$(printf '%s' "$raw_json" | PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B -c '
import json, re, sys
fallback = sys.argv[1]
safe_re = re.compile(r"\A[a-z0-9_:-]{1,48}\Z")
try:
    obj = json.loads(sys.stdin.read())
    val = obj.get("reason") if isinstance(obj, dict) else None
except Exception:
    val = None
if isinstance(val, str) and safe_re.fullmatch(val):
    sys.stdout.write(val)
else:
    sys.stdout.write(fallback)
' "$fallback" 2>/dev/null || true)
  if [ -n "$parsed" ]; then
    printf '%s\n' "$parsed"
  else
    printf '%s\n' "$fallback"
  fi
}

telemetry_check_breaker_tripped_json() {
  local py_bin="$1"
  local raw_json="$2"
  printf '%s' "$raw_json" | PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B -c '
import json, sys
try:
    obj = json.loads(sys.stdin.read())
except Exception:
    raise SystemExit(1)
ok = (
    isinstance(obj, dict)
    and obj.get("command") == "record-breaker"
    and obj.get("event_type") == "breaker"
    and obj.get("should_trip") is True
    and obj.get("executed_abort") is False
)
raise SystemExit(0 if ok else 1)
' >/dev/null 2>&1
}

telemetry_render_summary_json() {
  local py_bin="$1"
  local raw_json="$2"
  local out_file="$3"
  printf '%s' "$raw_json" | PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B -c '
import json, re, sys

safe_re = re.compile(r"\A[a-z0-9_:-]{1,48}\Z")
try:
    data = json.loads(sys.stdin.read())
except Exception:
    raise SystemExit(1)
if not isinstance(data, dict):
    raise SystemExit(1)

state = data.get("state")
if state == "unavailable":
    sys.stdout.write("- state: unavailable\n")
    raise SystemExit(0)

if state == "unknown":
    raw_reason = data.get("reason")
    reason = raw_reason if (isinstance(raw_reason, str) and safe_re.fullmatch(raw_reason)) else "unknown_error"
    sys.stdout.write("- state: unknown (" + reason + ")\n")
    raise SystemExit(0)

if state not in ("available", "zero"):
    raise SystemExit(1)

int_fields = (
    "event_count",
    "task_count",
    "triage_count",
    "breaker_event_count",
    "outcome_count",
    "breaker_recommend_count",
    "downgrade_violations",
)
vals = {}
for key in int_fields:
    v = data.get(key)
    if isinstance(v, bool) or not isinstance(v, int) or v < 0:
        raise SystemExit(1)
    vals[key] = v

dists = {}
for dkey in ("l0_route_distribution", "adopted_route_distribution"):
    d = data.get(dkey)
    if not isinstance(d, dict):
        raise SystemExit(1)
    parts = []
    for route in ("fast", "standard", "mcts"):
        rv = d.get(route)
        if isinstance(rv, bool) or not isinstance(rv, int) or rv < 0:
            raise SystemExit(1)
        parts.append(route + "=" + str(rv))
    dists[dkey] = ", ".join(parts)

eaf = data.get("executed_abort_all_false")
if not isinstance(eaf, bool):
    raise SystemExit(1)
eaf_str = "true" if eaf else "false"

lines = [
    "- state: " + state,
    "- event_count: " + str(vals["event_count"]),
    "- task_count: " + str(vals["task_count"]),
    "- triage_count: " + str(vals["triage_count"]),
    "- breaker_event_count: " + str(vals["breaker_event_count"]),
    "- outcome_count: " + str(vals["outcome_count"]),
    "- l0_route_distribution: " + dists["l0_route_distribution"],
    "- adopted_route_distribution: " + dists["adopted_route_distribution"],
    "- breaker_recommend_count: " + str(vals["breaker_recommend_count"]),
    "- downgrade_violations: " + str(vals["downgrade_violations"]),
    "- executed_abort_all_false: " + eaf_str,
]
sys.stdout.write("\n".join(lines) + "\n")
' > "$out_file" 2>/dev/null
}

run_routing_telemetry() {
  local state_gate="${_TW_SCRIPT_DIR}/l0-state-gate.py"
  local py_bin=""
  local probe_rc=0 probe_out="" probe_reason=""
  local brk_rc=0 brk_out="" brk_reason=""
  local out_rc=0 out_out="" out_reason=""
  local sum_rc=0 sum_out="" sum_reason=""
  local did_write=0
  local cmd=()

  if [ "$TELEMETRY_FILE_SET" -eq 0 ]; then
    printf -- '- state: unavailable\n' > "$TELEMETRY_SECTION_FILE"
    return 0
  fi

  if [ ! -f "$state_gate" ] || [ ! -r "$state_gate" ]; then
    printf -- '- state: unknown (missing_state_gate)\n' > "$TELEMETRY_SECTION_FILE"
    return 0
  fi

  if ! py_bin=$(resolve_fixture_python_bin 2>/dev/null); then
    printf -- '- state: unknown (python_unavailable)\n' > "$TELEMETRY_SECTION_FILE"
    return 0
  fi

  # Step A: Pre-write summarize probe (strictly omits --allowed-root when caller omitted it)
  cmd=("$py_bin" -B "$state_gate" telemetry summarize --json)
  if [ "$TELEMETRY_ALLOWED_ROOT_SET" -eq 1 ]; then
    cmd+=(--allowed-root "$TELEMETRY_ALLOWED_ROOT")
  fi
  cmd+=(--file "$TELEMETRY_FILE")

  probe_rc=0
  probe_out=$(PYTHONDONTWRITEBYTECODE=1 "${cmd[@]}" 2>/dev/null) || probe_rc=$?

  if [ "$probe_rc" -eq 2 ]; then
    probe_reason=$(telemetry_extract_reason "$py_bin" "$probe_out" "telemetry_violation")
    printf -- '- [硬阻塞:路由遙測違規] 路由遙測檢查失敗（reason: %s）\n' "$probe_reason" >> "$HARD_BLOCKS_FILE"
    HARD_BLOCK=1
    printf -- '- state: unknown (%s)\n' "$probe_reason" > "$TELEMETRY_SECTION_FILE"
    return 0
  elif [ "$probe_rc" -ne 0 ]; then
    printf -- '- state: unknown (probe_exit_%s)\n' "$probe_rc" > "$TELEMETRY_SECTION_FILE"
    return 0
  fi

  if ! telemetry_render_summary_json "$py_bin" "$probe_out" "$TELEMETRY_SECTION_FILE"; then
    printf -- '- state: unknown (invalid_summary_json)\n' > "$TELEMETRY_SECTION_FILE"
    return 0
  fi

  # Step B: Optional record-breaker (2A recommend-only: rc 0 and tripped rc 1 are both valid success)
  if [ "$BREAKER_INPUT_SET" -eq 1 ]; then
    cmd=("$py_bin" -B "$state_gate" telemetry record-breaker --input "$BREAKER_INPUT" --task-id "$TASK_ID")
    if [ "$TELEMETRY_ALLOWED_ROOT_SET" -eq 1 ]; then
      cmd+=(--allowed-root "$TELEMETRY_ALLOWED_ROOT")
    fi
    cmd+=(--file "$TELEMETRY_FILE")

    brk_rc=0
    brk_out=$(PYTHONDONTWRITEBYTECODE=1 "${cmd[@]}" 2>/dev/null) || brk_rc=$?

    if [ "$brk_rc" -eq 0 ]; then
      did_write=1
    elif [ "$brk_rc" -eq 1 ] && telemetry_check_breaker_tripped_json "$py_bin" "$brk_out"; then
      did_write=1
    else
      if [ "$brk_rc" -eq 1 ]; then
        brk_reason="breaker_invalid_response"
      else
        brk_reason=$(telemetry_extract_reason "$py_bin" "$brk_out" "breaker_exit_${brk_rc}")
      fi
      printf -- '- [硬阻塞:路由遙測熔斷記錄失敗] 寫入熔斷遙測失敗（reason: %s）\n' "$brk_reason" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
      printf -- '- state: unknown (%s)\n' "$brk_reason" > "$TELEMETRY_SECTION_FILE"
      return 0
    fi
  fi

  # Step C: Optional record-outcome
  if [ "$RECORD_OUTCOME_SET" -eq 1 ]; then
    cmd=("$py_bin" -B "$state_gate" telemetry record-outcome --task-id "$TASK_ID" --result "$RECORD_OUTCOME")
    if [ "$TELEMETRY_ALLOWED_ROOT_SET" -eq 1 ]; then
      cmd+=(--allowed-root "$TELEMETRY_ALLOWED_ROOT")
    fi
    cmd+=(--file "$TELEMETRY_FILE")

    out_rc=0
    out_out=$(PYTHONDONTWRITEBYTECODE=1 "${cmd[@]}" 2>/dev/null) || out_rc=$?

    if [ "$out_rc" -eq 0 ]; then
      did_write=1
    else
      out_reason=$(telemetry_extract_reason "$py_bin" "$out_out" "outcome_exit_${out_rc}")
      printf -- '- [硬阻塞:路由遙測結果記錄失敗] 寫入結果遙測失敗（reason: %s）\n' "$out_reason" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
      printf -- '- state: unknown (%s)\n' "$out_reason" > "$TELEMETRY_SECTION_FILE"
      return 0
    fi
  fi

  # Step D: Post-write summarize to embed exact post-write snapshot
  if [ "$did_write" -eq 1 ]; then
    cmd=("$py_bin" -B "$state_gate" telemetry summarize --json)
    if [ "$TELEMETRY_ALLOWED_ROOT_SET" -eq 1 ]; then
      cmd+=(--allowed-root "$TELEMETRY_ALLOWED_ROOT")
    fi
    cmd+=(--file "$TELEMETRY_FILE")

    sum_rc=0
    sum_out=$(PYTHONDONTWRITEBYTECODE=1 "${cmd[@]}" 2>/dev/null) || sum_rc=$?

    if [ "$sum_rc" -eq 2 ]; then
      sum_reason=$(telemetry_extract_reason "$py_bin" "$sum_out" "telemetry_violation")
      printf -- '- [硬阻塞:路由遙測違規] 寫入後路由遙測摘要檢查失敗（reason: %s）\n' "$sum_reason" >> "$HARD_BLOCKS_FILE"
      HARD_BLOCK=1
      printf -- '- state: unknown (%s)\n' "$sum_reason" > "$TELEMETRY_SECTION_FILE"
      return 0
    elif [ "$sum_rc" -ne 0 ]; then
      printf -- '- state: unknown (summarize_exit_%s)\n' "$sum_rc" > "$TELEMETRY_SECTION_FILE"
      return 0
    fi
    if ! telemetry_render_summary_json "$py_bin" "$sum_out" "$TELEMETRY_SECTION_FILE"; then
      printf -- '- state: unknown (invalid_summary_json)\n' > "$TELEMETRY_SECTION_FILE"
    fi
  fi

  return 0
}

run_dir_post_checks() {
  local py_bin=""
  local breaker_py="${_TW_SCRIPT_DIR}/l0-circuit-breaker.py"
  local thresholds_json="${_TW_SCRIPT_DIR}/../config/thresholds.json"
  local tel_py="${_TW_SCRIPT_DIR}/l0-routing-telemetry.py"
  local hs_script="${_TW_SCRIPT_DIR}/hard-stop.sh"
  local should_trip_flag="0"
  local hs_rc=0

  py_bin=$(resolve_fixture_python_bin) || exit 2
  BREAKER_OUT_TMP=$(mktemp "${RUN_DIR_ABS}/.preaudit-breaker-out.XXXXXX") || exit 2

  should_trip_flag=$(PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B -c '
import hashlib
import importlib.util
import io
import json
import os
import re
import stat
import subprocess
import sys
import tokenize
from datetime import datetime

(
    run_dir,
    task_id,
    hard_block_str,
    diff_raw_path,
    untracked_path,
    inspect_dir,
    changed_path,
    allow_path,
    allow_mode,
    verify_log_path,
    hard_blocks_path,
    breaker_out_path,
    breaker_py_path,
    thresholds_path,
    tel_py_path,
    workdir,
    resolved_base,
) = sys.argv[1:18]

hard_block = int(hard_block_str) != 0
die = sys.exit

def atomic_write_text(target_path, content):
    parent = os.path.dirname(target_path)
    base = os.path.basename(target_path)
    tmp_path = os.path.join(parent, f".{base}.tmp.{os.getpid()}")
    o_flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
    fd = os.open(tmp_path, o_flags, 0o644)
    try:
        data = content.encode("utf-8")
        view = memoryview(data)
        written = 0
        while written < len(data):
            n = os.write(fd, view[written:])
            if n <= 0:
                raise OSError("short write")
            written += n
        os.fsync(fd)
    except Exception:
        os.close(fd)
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise
    os.close(fd)
    if os.path.lexists(target_path) and stat.S_ISLNK(os.lstat(target_path).st_mode):
        os.unlink(tmp_path)
        die(2)
    os.replace(tmp_path, target_path)

# (a) Update progress.md heartbeat using local time (compatible with check-stale.sh)
progress_p = os.path.join(run_dir, "progress.md")
if os.path.lexists(progress_p):
    st = os.lstat(progress_p)
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISREG(st.st_mode):
        die(2)
    with open(progress_p, "r", encoding="utf-8") as fh:
        prog_text = fh.read()
    now_local = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    updated_prog, repl_count = re.subn(
        r"^(-\s*\*\*Updated-At\*\*\s*:).*$",
        rf"\1 {now_local}",
        prog_text,
        count=1,
        flags=re.MULTILINE,
    )
    if repl_count == 0:
        suffix = "" if prog_text.endswith("\n") or not prog_text else "\n"
        updated_prog = f"{prog_text}{suffix}- **Updated-At**: {now_local}\n"
    atomic_write_text(progress_p, updated_prog)

# (b) Compute observation event & update breaker-history.json
outcome = "failure" if hard_block else "success"

_GENERIC_HASH_DIRECTIVE_RE = re.compile(
    r"^#(?:include|define|ifdef|ifndef|if|elif|else|endif|pragma|error|line)\b"
)

_YAML_BLOCK_HEADER_RE = re.compile(
    r"([|>])(?:([+-])([1-9])|([1-9])([+-])|([+-])|([1-9]))?[ \t]*$"
)

_RUST_RAW_STR_RE = re.compile(r"^(?:b|c)?r(#*)\"")
_RUST_CHAR_RE = re.compile(
    r"^b?\x27(?:\\(?:x[0-9a-fA-F]{2}|u\{[0-9a-fA-F_]{1,6}\}|.)|[^\x27\\])\x27"
)
_CPP_RAW_STR_RE = re.compile(r"^(?:u8|u|U|L)?R\"([^()\\ \t\r\n]{0,16})\(")

_JS_REGEX_KW = {
    "return",
    "throw",
    "case",
    "typeof",
    "void",
    "delete",
    "in",
    "of",
    "yield",
    "await",
    "else",
    "do",
    "instanceof",
    "new",
}
_JS_CTRL_PAREN_KW = {"if", "while", "for", "with"}
_JS_BLOCK_KW = {"else", "do", "try", "finally", "switch"}
_JS_ASI_END_KW = {"break", "continue", "debugger"}


def _detect_lang_family(norm_text, rel_path=""):
    base = os.path.basename(rel_path).lower() if rel_path else ""
    _, ext = os.path.splitext(base)
    first_line = norm_text.split("\n", 1)[0].strip().lower()
    is_shebang = first_line.startswith("#!")
    if ext in (".py", ".pyw", ".pyi") or (is_shebang and "python" in first_line):
        return "python"
    if ext in (
        ".md",
        ".markdown",
        ".json",
        ".csv",
        ".tsv",
        ".html",
        ".htm",
        ".xml",
        ".txt",
        ".rst",
    ):
        return "none"
    if ext in (".yml", ".yaml"):
        return "yaml"
    if ext == ".toml":
        return "toml"
    if ext == ".go":
        return "go"
    if ext == ".rs":
        return "rust"
    if ext in (".js", ".jsx", ".ts", ".tsx", ".mjs", ".cjs") or (
        is_shebang and ("node" in first_line or "deno" in first_line or "bun" in first_line)
    ):
        return "js"
    if ext in (".c", ".cc", ".cpp", ".cxx", ".h", ".hh", ".hpp"):
        return "cpp"
    if ext == ".cs":
        return "csharp"
    if ext in (".sh", ".bash", ".zsh", ".ksh") or (
        is_shebang and any(tok in first_line for tok in ("sh", "bash", "zsh", "ksh"))
    ):
        return "shell"
    if ext in (".java", ".kt", ".kts", ".swift", ".scala", ".dart"):
        return "slash_nested" if ext in (".kt", ".kts", ".swift", ".scala", ".dart") else "slash"
    if (
        ext
        in (
            ".conf",
            ".cfg",
            ".ini",
            ".env",
            ".properties",
            ".rb",
            ".pl",
            ".r",
        )
        or base in ("makefile", "dockerfile", ".gitignore")
    ):
        return "hash"
    return "generic"


def _python_substantive_lines(norm_text):
    lines = norm_text.split("\n")
    comment_spans = {}
    code_lines = set()
    multiline_str_rows = set()
    err_start_line = len(lines) + 1
    ignored_tokens = {
        tokenize.COMMENT,
        tokenize.NL,
        tokenize.NEWLINE,
        tokenize.INDENT,
        tokenize.DEDENT,
        tokenize.ENCODING,
        tokenize.ENDMARKER,
    }
    try:
        for tok in tokenize.generate_tokens(io.StringIO(norm_text).readline):
            srow, scol = tok.start
            erow, _ = tok.end
            if tok.type == tokenize.COMMENT:
                comment_spans[srow] = scol
            elif tok.type not in ignored_tokens:
                for r in range(srow, erow + 1):
                    code_lines.add(r)
                if tok.type == tokenize.STRING and srow < erow:
                    for r in range(srow, erow):
                        multiline_str_rows.add(r)
    except (tokenize.TokenError, IndentationError) as exc:
        if isinstance(exc, IndentationError) and getattr(exc, "lineno", None):
            err_start_line = exc.lineno
        elif (
            len(exc.args) >= 2
            and isinstance(exc.args[1], tuple)
            and exc.args[1]
            and isinstance(exc.args[1][0], int)
        ):
            err_start_line = exc.lineno if getattr(exc, "lineno", None) else exc.args[1][0]
        else:
            err_start_line = 1
    out = []
    for idx, line in enumerate(lines, start=1):
        if idx >= err_start_line:
            if line.strip():
                out.append(line)
        elif idx in comment_spans:
            cut = line[: comment_spans[idx]].rstrip(" \t")
            if cut.strip() or idx in code_lines:
                out.append(cut)
        elif idx in code_lines:
            out.append(line if idx in multiline_str_rows else line.rstrip(" \t"))
        elif line.strip():
            out.append(line.rstrip(" \t"))
    return out

def _parse_shell_heredoc_op(ln, pos):
    n = len(ln)
    i = pos + 2
    strip_tabs = False
    if i < n and ln[i] == "-":
        strip_tabs = True
        i += 1
    while i < n and ln[i] in (" ", "\t"):
        i += 1
    if i >= n or ln[i] in (";", "&", "|", "\x3c", ">", "(", ")", "#"):
        return None
    delim_chars = []
    while i < n:
        ch = ln[i]
        if ch in (" ", "\t", ";", "&", "|", "\x3c", ">", "(", ")"):
            break
        if ch == "\x27":
            end_sq = ln.find("\x27", i + 1)
            if end_sq == -1:
                return None
            delim_chars.append(ln[i + 1 : end_sq])
            i = end_sq + 1
            continue
        if ch == "\"":
            i += 1
            closed = False
            while i < n:
                if ln[i] == "\\" and i + 1 < n and ln[i + 1] in ("\"", "\\", "$", "`"):
                    delim_chars.append(ln[i + 1])
                    i += 2
                    continue
                if ln[i] == "\"":
                    i += 1
                    closed = True
                    break
                delim_chars.append(ln[i])
                i += 1
            if not closed:
                return None
            continue
        if ch == "\\":
            if i + 1 >= n:
                return None
            delim_chars.append(ln[i + 1])
            i += 2
            continue
        delim_chars.append(ch)
        i += 1
    delim = "".join(delim_chars)
    if not delim:
        return None
    return (delim, strip_tabs, i)


def _extract_shell_backtick(lines, start_line_idx, start_col, in_dquote):
    special_esc = ("\\", "$", "`", "\"") if in_dquote else ("\\", "$", "`")
    inner_chars = []
    li = start_line_idx
    ci = start_col
    total = len(lines)
    while li < total:
        ln = lines[li]
        n = len(ln)
        while ci < n:
            ch = ln[ci]
            if ch == "\\":
                if ci + 1 < n:
                    nxt = ln[ci + 1]
                    if nxt in special_esc:
                        inner_chars.append(nxt)
                    else:
                        inner_chars.append("\\")
                        inner_chars.append(nxt)
                    ci += 2
                    continue
                # Backslash at end of physical line inside backticks: line continuation removed
                li += 1
                ci = 0
                break
            if ch == "`":
                return ("".join(inner_chars), li, ci + 1, True)
            inner_chars.append(ch)
            ci += 1
        else:
            if li + 1 < total:
                inner_chars.append("\n")
            li += 1
            ci = 0
    return ("".join(inner_chars), total - 1, len(lines[-1]), False)


def _shell_substantive_lines(norm_text, _depth=0):
    lines = norm_text.split("\n")
    total_lines = len(lines)
    out = []
    # cmd / cmdsub frame: [kind, paren_depth, case_stack, cmd_pos, cur_word, word_pure]
    stack = [["cmd", 0, [], True, [], True]]
    active_heredocs = []
    pending_heredocs = []
    prev_line_cont = False
    at_tok_start = True

    def top_kind():
        return stack[-1][0]

    def in_string_like():
        return top_kind() in ("sq", "ansic", "dq")

    def on_bare_word(frame, word):
        cstack = frame[2]
        cmd_pos = frame[3]
        if cstack and cstack[-1] == "WAIT_WORD":
            cstack[-1] = "WAIT_IN"
            frame[3] = False
            return
        if cstack and cstack[-1] == "WAIT_IN":
            if word == "in":
                cstack[-1] = "PATTERN"
            frame[3] = False
            return
        if cstack and cstack[-1] == "PATTERN" and word == "esac":
            cstack.pop()
            frame[3] = False
            return
        if cstack and cstack[-1] == "BODY" and cmd_pos and word == "esac":
            cstack.pop()
            frame[3] = False
            return
        if cmd_pos and word == "case":
            cstack.append("WAIT_WORD")
            frame[3] = False
            return
        if cmd_pos and word in ("then", "do", "else", "elif", "{", "!"):
            frame[3] = True
            return
        frame[3] = False

    idx0 = 0
    while idx0 < total_lines:
        ln = lines[idx0]
        idx = idx0 + 1
        if active_heredocs:
            h_delim, h_strip = active_heredocs[0]
            if not (idx == total_lines and ln == ""):
                out.append(ln)
            cand = ln.lstrip("\t") if h_strip else ln
            if cand == h_delim:
                active_heredocs.pop(0)
            prev_line_cont = False
            at_tok_start = True
            if top_kind() in ("cmd", "cmdsub"):
                stack[-1][3] = True
            idx0 += 1
            continue

        if idx == 1 and _depth == 0 and ln.startswith("#!"):
            out.append(ln)
            prev_line_cont = False
            at_tok_start = True
            idx0 += 1
            continue

        if not prev_line_cont and top_kind() in ("cmd", "cmdsub"):
            at_tok_start = True
            cs = stack[-1][2]
            if not (cs and cs[-1] in ("WAIT_WORD", "WAIT_IN", "PATTERN", "PATTERN_PAREN")):
                stack[-1][3] = True

        started_in_str = in_string_like()
        line_cont = False
        buf = []
        i = 0
        n = len(ln)

        def mark_impure():
            for fr in reversed(stack):
                if fr[0] in ("cmd", "cmdsub"):
                    fr[5] = False
                    break

        def flush_word():
            if top_kind() in ("cmd", "cmdsub"):
                fr = stack[-1]
                if fr[4] or not fr[5]:
                    w = "".join(fr[4]) if fr[5] else "\x00"
                    on_bare_word(fr, w)
                fr[4] = []
                fr[5] = True

        while i < n:
            tk = top_kind()

            if tk == "sq":
                end_sq = ln.find("\x27", i)
                if end_sq == -1:
                    buf.append(ln[i:])
                    i = n
                    break
                buf.append(ln[i : end_sq + 1])
                i = end_sq + 1
                stack.pop()
                at_tok_start = False
                mark_impure()
                continue

            if tk == "ansic":
                if ln[i] == "\\":
                    if i + 1 < n:
                        buf.append(ln[i : i + 2])
                        i += 2
                        continue
                    buf.append("\\")
                    line_cont = True
                    i += 1
                    continue
                if ln[i] == "\x27":
                    buf.append("\x27")
                    i += 1
                    stack.pop()
                    at_tok_start = False
                    mark_impure()
                    continue
                buf.append(ln[i])
                i += 1
                continue

            if tk in ("dq", "arith", "param", "cmd", "cmdsub") and ln[i] == "`":
                mark_impure()
                in_dq_ctx = any(frame[0] == "dq" for frame in stack)
                inner_cmd, end_li, end_ci, closed_bt = _extract_shell_backtick(
                    lines, idx0, i + 1, in_dq_ctx
                )
                if _depth < 8:
                    inner_subst = _shell_substantive_lines(inner_cmd, _depth + 1)
                else:
                    inner_subst = [x for x in inner_cmd.split("\n") if x.strip()]
                rendered_bt = "`" + "\n".join(inner_subst) + ("`" if closed_bt else "")
                if end_li > idx0:
                    bt_lines = rendered_bt.split("\n")
                    if len(bt_lines) == 1:
                        buf.append(bt_lines[0])
                    else:
                        buf.append(bt_lines[0])
                        first_out = "".join(buf)
                        if not in_string_like():
                            first_out = first_out.rstrip(" \t")
                        out.append(first_out)
                        for mid_bt in bt_lines[1:-1]:
                            out.append(mid_bt)
                        buf = [bt_lines[-1]]
                    idx0 = end_li
                    idx = idx0 + 1
                    ln = lines[idx0]
                    n = len(ln)
                    i = end_ci
                    started_in_str = in_string_like()
                    at_tok_start = False
                    continue
                buf.append(rendered_bt)
                i = end_ci
                at_tok_start = False
                continue

            if tk == "dq":
                if ln[i] == "\\":
                    if i + 1 < n:
                        buf.append(ln[i : i + 2])
                        i += 2
                        continue
                    buf.append("\\")
                    line_cont = True
                    i += 1
                    continue
                if ln[i] == "\"":
                    buf.append("\"")
                    i += 1
                    stack.pop()
                    at_tok_start = False
                    mark_impure()
                    continue
                if ln.startswith("${", i):
                    buf.append("${")
                    i += 2
                    stack.append(["param", 1])
                    continue
                if ln.startswith("$((", i):
                    buf.append("$((")
                    i += 3
                    stack.append(["arith", 1])
                    continue
                if ln.startswith("$(", i):
                    buf.append("$(")
                    i += 2
                    stack.append(["cmdsub", 1, [], True, [], True])
                    at_tok_start = True
                    continue
                buf.append(ln[i])
                i += 1
                continue

            if tk == "arith":
                if ln[i] == "\\":
                    if i + 1 < n:
                        buf.append(ln[i : i + 2])
                        i += 2
                        continue
                    buf.append("\\")
                    line_cont = True
                    i += 1
                    continue
                if ln[i] == "\"":
                    buf.append("\"")
                    i += 1
                    stack.append(["dq", 0])
                    continue
                if ln[i] == "\x27":
                    buf.append("\x27")
                    i += 1
                    stack.append(["sq", 0])
                    continue
                if ln.startswith("${", i):
                    buf.append("${")
                    i += 2
                    stack.append(["param", 1])
                    continue
                if ln.startswith("$((", i):
                    buf.append("$((")
                    i += 3
                    stack.append(["arith", 1])
                    continue
                if ln.startswith("$(", i):
                    buf.append("$(")
                    i += 2
                    stack.append(["cmdsub", 1, [], True, [], True])
                    at_tok_start = True
                    continue
                if ln[i] == "(":
                    stack[-1][1] += 1
                    buf.append("(")
                    i += 1
                    continue
                if ln[i] == ")":
                    if stack[-1][1] == 1 and ln.startswith("))", i):
                        buf.append("))")
                        i += 2
                        stack.pop()
                        at_tok_start = False
                        mark_impure()
                        continue
                    if stack[-1][1] > 1:
                        stack[-1][1] -= 1
                    buf.append(")")
                    i += 1
                    continue
                buf.append(ln[i])
                i += 1
                continue

            if tk == "param":
                if ln[i] == "\\":
                    if i + 1 < n:
                        buf.append(ln[i : i + 2])
                        i += 2
                        continue
                    buf.append("\\")
                    line_cont = True
                    i += 1
                    continue
                if ln[i] == "}":
                    buf.append("}")
                    i += 1
                    stack.pop()
                    at_tok_start = False
                    mark_impure()
                    continue
                if ln.startswith("$\x27", i):
                    buf.append("$\x27")
                    i += 2
                    stack.append(["ansic", 0])
                    continue
                if ln.startswith("$\"", i):
                    buf.append("$\"")
                    i += 2
                    stack.append(["dq", 0])
                    continue
                if ln[i] == "\x27":
                    buf.append("\x27")
                    i += 1
                    stack.append(["sq", 0])
                    continue
                if ln[i] == "\"":
                    buf.append("\"")
                    i += 1
                    stack.append(["dq", 0])
                    continue
                if ln.startswith("${", i):
                    buf.append("${")
                    i += 2
                    stack.append(["param", 1])
                    continue
                if ln.startswith("$((", i):
                    buf.append("$((")
                    i += 3
                    stack.append(["arith", 1])
                    continue
                if ln.startswith("$(", i):
                    buf.append("$(")
                    i += 2
                    stack.append(["cmdsub", 1, [], True, [], True])
                    at_tok_start = True
                    continue
                buf.append(ln[i])
                i += 1
                continue

            # tk in ("cmd", "cmdsub")
            if ln[i] == "\\":
                if i + 1 < n:
                    buf.append(ln[i : i + 2])
                    i += 2
                    at_tok_start = False
                    mark_impure()
                    continue
                buf.append("\\")
                line_cont = True
                i += 1
                continue

            if ln[i] == "#" and at_tok_start:
                flush_word()
                line_cont = False
                break

            if ln.startswith("$\x27", i):
                buf.append("$\x27")
                i += 2
                stack.append(["ansic", 0])
                at_tok_start = False
                mark_impure()
                continue
            if ln.startswith("$\"", i):
                buf.append("$\"")
                i += 2
                stack.append(["dq", 0])
                at_tok_start = False
                mark_impure()
                continue
            if ln[i] == "\x27":
                buf.append("\x27")
                i += 1
                stack.append(["sq", 0])
                at_tok_start = False
                mark_impure()
                continue
            if ln[i] == "\"":
                buf.append("\"")
                i += 1
                stack.append(["dq", 0])
                at_tok_start = False
                mark_impure()
                continue
            if ln.startswith("${", i):
                buf.append("${")
                i += 2
                stack.append(["param", 1])
                at_tok_start = False
                mark_impure()
                continue
            if ln.startswith("$((", i):
                buf.append("$((")
                i += 3
                stack.append(["arith", 1])
                at_tok_start = False
                mark_impure()
                continue
            if at_tok_start and ln.startswith("((", i):
                flush_word()
                buf.append("((")
                i += 2
                stack.append(["arith", 1])
                at_tok_start = False
                continue
            if ln.startswith("$(", i):
                mark_impure()
                buf.append("$(")
                i += 2
                stack.append(["cmdsub", 1, [], True, [], True])
                at_tok_start = True
                continue

            if ln.startswith("\x3c\x3c", i):
                flush_word()
                if ln.startswith("\x3c\x3c\x3c", i):
                    buf.append("\x3c\x3c\x3c")
                    i += 3
                    at_tok_start = True
                    continue
                hd = _parse_shell_heredoc_op(ln, i)
                if hd is not None:
                    h_delim, h_strip, next_i = hd
                    pending_heredocs.append((h_delim, h_strip))
                    buf.append(ln[i:next_i])
                    i = next_i
                    at_tok_start = True
                    continue

            if ln.startswith(";;&", i) or ln.startswith(";;", i) or ln.startswith(";&", i):
                flush_word()
                op_len = 3 if ln.startswith(";;&", i) else 2
                buf.append(ln[i : i + op_len])
                i += op_len
                at_tok_start = True
                cs = stack[-1][2]
                if cs and cs[-1] == "BODY":
                    cs[-1] = "PATTERN"
                else:
                    stack[-1][3] = True
                continue

            if ln[i] == "(":
                flush_word()
                cs = stack[-1][2]
                if cs and cs[-1] == "PATTERN":
                    cs[-1] = "PATTERN_PAREN"
                else:
                    stack[-1][3] = True
                if tk == "cmdsub":
                    stack[-1][1] += 1
                buf.append("(")
                i += 1
                at_tok_start = True
                continue

            if ln[i] == ")":
                flush_word()
                cs = stack[-1][2]
                if cs and cs[-1] == "PATTERN":
                    cs[-1] = "BODY"
                    stack[-1][3] = True
                    buf.append(")")
                    i += 1
                    at_tok_start = True
                    continue
                if cs and cs[-1] == "PATTERN_PAREN":
                    cs[-1] = "BODY"
                    stack[-1][3] = True
                    if tk == "cmdsub":
                        stack[-1][1] -= 1
                    buf.append(")")
                    i += 1
                    at_tok_start = True
                    continue
                if tk == "cmdsub":
                    stack[-1][1] -= 1
                    buf.append(")")
                    i += 1
                    if stack[-1][1] <= 0:
                        stack.pop()
                        at_tok_start = False
                        mark_impure()
                    else:
                        at_tok_start = True
                    continue
                buf.append(")")
                i += 1
                at_tok_start = True
                stack[-1][3] = True
                continue

            if ln[i] in (" ", "\t"):
                flush_word()
                buf.append(ln[i])
                i += 1
                at_tok_start = True
                continue

            if ln[i] in (";", "|", "&"):
                flush_word()
                buf.append(ln[i])
                i += 1
                at_tok_start = True
                cs = stack[-1][2]
                if not (cs and cs[-1] in ("PATTERN", "PATTERN_PAREN")):
                    stack[-1][3] = True
                continue

            if ln[i] in ("\x3c", ">"):
                flush_word()
                buf.append(ln[i])
                i += 1
                at_tok_start = True
                continue

            buf.append(ln[i])
            stack[-1][4].append(ln[i])
            i += 1
            at_tok_start = False

        if not line_cont:
            flush_word()
            if pending_heredocs:
                active_heredocs.extend(pending_heredocs)
                pending_heredocs = []

        prev_line_cont = line_cont
        out_ln = "".join(buf)
        if not in_string_like():
            out_ln = out_ln.rstrip(" \t")
        if started_in_str and not (idx == total_lines and ln == ""):
            out.append(out_ln)
        elif out_ln.strip():
            out.append(out_ln)
        idx0 += 1

    return out


def _yaml_has_unquoted_mapping_colon(s):
    i = 0
    n = len(s)
    in_q = None
    at_ns = True
    while i < n:
        ch = s[i]
        if in_q == "\x27":
            if s.startswith("\x27\x27", i):
                i += 2
                continue
            if ch == "\x27":
                in_q = None
            i += 1
            continue
        if in_q == "\"":
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == "\"":
                in_q = None
            i += 1
            continue
        if ch in (" ", "\t"):
            i += 1
            continue
        if at_ns and ch in ("\x27", "\""):
            in_q = ch
            at_ns = False
            i += 1
            continue
        if ch == ":" and (i + 1 == n or s[i + 1] in (" ", "\t")):
            return True
        if ch in ("-", "?") and at_ns and (i + 1 == n or s[i + 1] in (" ", "\t")):
            i += 1
            continue
        at_ns = False
        i += 1
    return False


def _yaml_effective_block_indent(code_line):
    line_indent = len(code_line) - len(code_line.lstrip(" "))
    rest = code_line[line_indent:]
    col = line_indent
    last_dash_col = None
    while rest.startswith("-") and (len(rest) == 1 or rest[1] in (" ", "\t")):
        last_dash_col = col
        step = 1
        while step < len(rest) and rest[step] in (" ", "\t"):
            step += 1
        col += step
        rest = rest[step:]
    if last_dash_col is not None:
        if _yaml_has_unquoted_mapping_colon(rest):
            return col
        return last_dash_col
    return line_indent


def _yaml_detect_block_header(code_line):
    stripped = code_line.strip()
    if not stripped:
        return None
    m = _YAML_BLOCK_HEADER_RE.search(code_line)
    if not m:
        return None
    if m.start() > 0 and code_line[m.start() - 1] not in (" ", "\t"):
        return None
    prefix = code_line[: m.start()].rstrip(" \t")
    if prefix:
        # Must follow mapping ":", sequence "-", complex key "?", doc start "---", or tag/anchor
        last_tok = prefix.split()[-1]
        ok_prefix = (
            prefix.endswith(":")
            or last_tok in ("-", "?", "---")
            or last_tok.startswith(("!", "&"))
        )
        if not ok_prefix:
            return None
    chomp = m.group(2) or m.group(5) or m.group(6) or "clip"
    digit_s = m.group(3) or m.group(4) or m.group(7)
    eff_indent = _yaml_effective_block_indent(code_line)
    min_indent = (eff_indent + int(digit_s)) if digit_s else None
    return {
        "parent_indent": eff_indent,
        "min_indent": min_indent,
        "chomp": chomp,
        "pending_blanks": [],
        "saw_content": False,
    }


def _yaml_substantive_lines(norm_text):
    lines = norm_text.split("\n")
    total_lines = len(lines)
    out = []
    in_quote = None
    block_state = None
    flow_depth = 0
    flow_in_plain = False
    plain_min_cont_indent = None

    idx = 0
    while idx < total_lines:
        ln = lines[idx]
        is_trailing_eof_empty = (idx == total_lines - 1 and ln == "")

        if block_state is not None:
            if is_trailing_eof_empty:
                if block_state["chomp"] == "+" and block_state["pending_blanks"]:
                    out.extend(block_state["pending_blanks"])
                block_state = None
                idx += 1
                continue
            if ln.strip(" ") == "":
                block_state["pending_blanks"].append(ln)
                idx += 1
                continue
            indent = len(ln) - len(ln.lstrip(" "))
            is_doc_marker = indent == 0 and (
                ln in ("---", "...")
                or ln.startswith(("--- ", "---\t", "... ", "...\t"))
            )
            min_req = block_state["min_indent"]
            in_block = (not is_doc_marker) and (
                (indent >= min_req)
                if min_req is not None
                else (indent > block_state["parent_indent"])
            )
            if in_block:
                if min_req is None:
                    block_state["min_indent"] = indent
                if block_state["pending_blanks"]:
                    out.extend(block_state["pending_blanks"])
                    block_state["pending_blanks"] = []
                block_state["saw_content"] = True
                out.append(ln)
                idx += 1
                continue
            if block_state["chomp"] == "+" and block_state["pending_blanks"]:
                out.extend(block_state["pending_blanks"])
            block_state = None
            continue

        started_in_quote = in_quote is not None
        if not started_in_quote and flow_depth == 0:
            if ln.strip(" \t") == "":
                idx += 1
                continue
            if ln.lstrip(" \t").startswith("#"):
                plain_min_cont_indent = None
                idx += 1
                continue

        line_indent = len(ln) - len(ln.lstrip(" "))
        is_doc_marker_line = line_indent == 0 and (
            ln in ("---", "...")
            or ln.startswith(("--- ", "---\t", "... ", "...\t"))
        )

        continuing_plain = False
        if not started_in_quote:
            if flow_depth > 0:
                continuing_plain = flow_in_plain
            elif plain_min_cont_indent is not None:
                if (
                    not is_doc_marker_line
                    and line_indent >= plain_min_cont_indent
                    and not _yaml_has_unquoted_mapping_colon(ln[line_indent:])
                ):
                    continuing_plain = True
                else:
                    plain_min_cont_indent = None

        at_node_start = not continuing_plain
        in_plain_scalar = continuing_plain
        saw_block_structure = False
        just_closed_quote = False
        saw_comment = False
        i = 0
        n = len(ln)
        buf = []
        while i < n:
            if in_quote == "\x27":
                if ln.startswith("\x27\x27", i):
                    buf.append("\x27\x27")
                    i += 2
                    continue
                if ln[i] == "\x27":
                    buf.append("\x27")
                    i += 1
                    in_quote = None
                    at_node_start = False
                    in_plain_scalar = False
                    just_closed_quote = True
                    continue
                buf.append(ln[i])
                i += 1
                continue
            if in_quote == "\"":
                if ln[i] == "\\":
                    if i + 1 < n:
                        buf.append(ln[i : i + 2])
                        i += 2
                        continue
                    buf.append("\\")
                    i += 1
                    continue
                if ln[i] == "\"":
                    buf.append("\"")
                    i += 1
                    in_quote = None
                    at_node_start = False
                    in_plain_scalar = False
                    just_closed_quote = True
                    continue
                buf.append(ln[i])
                i += 1
                continue

            ch = ln[i]
            if ch == "#" and (i == 0 or ln[i - 1] in (" ", "\t")):
                saw_comment = True
                break

            if ch in (" ", "\t"):
                buf.append(ch)
                i += 1
                continue

            if i == 0 and is_doc_marker_line:
                buf.append(ln[:3])
                i += 3
                at_node_start = True
                in_plain_scalar = False
                just_closed_quote = False
                continue

            if (flow_depth > 0 or at_node_start) and ch in ("[", "{"):
                flow_depth += 1
                buf.append(ch)
                i += 1
                at_node_start = True
                in_plain_scalar = False
                just_closed_quote = False
                continue

            if flow_depth > 0 and ch in ("]", "}"):
                flow_depth -= 1
                buf.append(ch)
                i += 1
                at_node_start = False
                in_plain_scalar = False
                just_closed_quote = True
                continue

            if flow_depth > 0 and ch == ",":
                buf.append(",")
                i += 1
                at_node_start = True
                in_plain_scalar = False
                just_closed_quote = False
                continue

            if ch == ":":
                next_is_sep = (
                    i + 1 == n
                    or ln[i + 1] in (" ", "\t")
                    or (flow_depth > 0 and ln[i + 1] in (",", "]", "}"))
                )
                if next_is_sep or (flow_depth > 0 and just_closed_quote):
                    buf.append(":")
                    i += 1
                    if flow_depth == 0:
                        saw_block_structure = True
                    at_node_start = True
                    in_plain_scalar = False
                    just_closed_quote = False
                    continue

            if (
                flow_depth == 0
                and at_node_start
                and ch in ("-", "?")
                and (i + 1 == n or ln[i + 1] in (" ", "\t"))
            ):
                buf.append(ch)
                i += 1
                saw_block_structure = True
                at_node_start = True
                in_plain_scalar = False
                just_closed_quote = False
                continue

            if at_node_start and ch in ("!", "&"):
                # Consume tag or anchor token; node value follows after whitespace
                j = i + 1
                if ch == "!" and j < n and ln[j] == "\x3c":
                    end_tag = ln.find(">", j + 1)
                    j = (end_tag + 1) if end_tag != -1 else n
                else:
                    while j < n and ln[j] not in (" ", "\t", ",", "]", "}"):
                        j += 1
                buf.append(ln[i:j])
                i = j
                at_node_start = True
                in_plain_scalar = False
                just_closed_quote = False
                continue

            if at_node_start and ch in ("\x27", "\""):
                in_quote = ch
                buf.append(ch)
                i += 1
                at_node_start = False
                in_plain_scalar = False
                just_closed_quote = False
                continue

            buf.append(ch)
            i += 1
            at_node_start = False
            in_plain_scalar = True
            just_closed_quote = False

        out_ln = "".join(buf)
        if in_quote is None:
            out_ln = out_ln.rstrip(" \t")
            bh = _yaml_detect_block_header(out_ln)
            if bh is not None:
                block_state = bh
                plain_min_cont_indent = None
                flow_in_plain = False
            elif flow_depth > 0:
                plain_min_cont_indent = None
                flow_in_plain = (not saw_comment) and in_plain_scalar
            else:
                flow_in_plain = False
                if saw_comment:
                    plain_min_cont_indent = None
                elif in_plain_scalar and out_ln.strip():
                    if not continuing_plain or plain_min_cont_indent is None:
                        if saw_block_structure:
                            plain_min_cont_indent = _yaml_effective_block_indent(out_ln) + 1
                        else:
                            plain_min_cont_indent = 0
                else:
                    plain_min_cont_indent = None
        else:
            plain_min_cont_indent = None
            flow_in_plain = False

        if started_in_quote and not is_trailing_eof_empty:
            out.append(out_ln)
        elif out_ln.strip():
            out.append(out_ln)
        idx += 1

    return out


def _try_scan_js_regex(ln, pos):
    n = len(ln)
    i = pos + 1
    in_class = False
    if i >= n or ln[i] in ("/", "*"):
        return None
    while i < n:
        ch = ln[i]
        if ch == "\\":
            if i + 1 >= n:
                return None
            i += 2
            continue
        if in_class:
            if ch == "]":
                in_class = False
            i += 1
            continue
        if ch == "[":
            in_class = True
            i += 1
            continue
        if ch == "/":
            i += 1
            while i < n and ln[i].isalpha():
                i += 1
            return i
        i += 1
    return None


def _js_new_code_frame(after_allows_regex, inner_has_statements, brace_role="block"):
    return {
        "kind": "code",
        "is_block": after_allows_regex,
        "inner_stmts": inner_has_statements,
        "brace_role": brace_role,
        "parens": [],
        "bdepth": 0,
        "pending_decls": [],
        "just_closed_decl_params": False,
        "in_prop_value": False,
        "in_switch_case_head": False,
        "ternary_depth": 0,
    }


def _js_substantive_lines(norm_text):
    lines = norm_text.split("\n")
    total_lines = len(lines)
    out = []
    stack = [_js_new_code_frame(True, True, "root")]
    can_regex = True
    stmt_start = True
    just_saw_stmt_ident = False
    prev_was_dot = False
    prev_sig_tok = ""
    pending_ctrl_paren = False
    asi_end_line = False
    ended_line_with_value = False

    def top_kind():
        return stack[-1]["kind"]

    for idx, ln in enumerate(lines, start=1):
        if idx == 1 and ln.startswith("#!"):
            out.append(ln)
            continue
        if top_kind() == "code":
            fr0 = stack[-1]
            if asi_end_line:
                can_regex = True
                stmt_start = True
                just_saw_stmt_ident = False
                asi_end_line = False
                ended_line_with_value = False
            else:
                ended_line_with_value = not can_regex
                if (
                    ended_line_with_value
                    and fr0["brace_role"] == "class"
                    and len(fr0["parens"]) == 0
                    and fr0["bdepth"] == 0
                ):
                    fr0["in_prop_value"] = False
        started_in_str = top_kind() in ("tmpl", "quote")
        line_cont = False
        buf = []
        i = 0
        n = len(ln)

        while i < n:
            tk = top_kind()
            if tk == "block_comment":
                end_bc = ln.find("*/", i)
                if end_bc == -1:
                    i = n
                    break
                stack.pop()
                i = end_bc + 2
                continue
            if tk == "quote":
                delim = stack[-1]["delim"]
                if ln[i] == "\\":
                    if i + 1 < n:
                        buf.append(ln[i : i + 2])
                        i += 2
                        continue
                    buf.append("\\")
                    line_cont = True
                    i += 1
                    continue
                if ln[i] == delim:
                    buf.append(delim)
                    i += 1
                    stack.pop()
                    can_regex = False
                    stmt_start = False
                    just_saw_stmt_ident = False
                    prev_was_dot = False
                    prev_sig_tok = "str"
                    if top_kind() == "code":
                        stack[-1]["just_closed_decl_params"] = False
                    ended_line_with_value = False
                    continue
                buf.append(ln[i])
                i += 1
                continue
            if tk == "tmpl":
                if ln[i] == "\\":
                    if i + 1 < n:
                        buf.append(ln[i : i + 2])
                        i += 2
                        continue
                    buf.append("\\")
                    line_cont = True
                    i += 1
                    continue
                if ln.startswith("${", i):
                    buf.append("${")
                    i += 2
                    stack.append(_js_new_code_frame(False, False, "interp"))
                    can_regex = True
                    stmt_start = False
                    just_saw_stmt_ident = False
                    prev_was_dot = False
                    prev_sig_tok = "${"
                    pending_ctrl_paren = False
                    ended_line_with_value = False
                    continue
                if ln[i] == "`":
                    buf.append("`")
                    i += 1
                    stack.pop()
                    can_regex = False
                    stmt_start = False
                    just_saw_stmt_ident = False
                    prev_was_dot = False
                    prev_sig_tok = "tmpl"
                    if top_kind() == "code":
                        stack[-1]["just_closed_decl_params"] = False
                    ended_line_with_value = False
                    continue
                buf.append(ln[i])
                i += 1
                continue

            # tk == "code"
            fr = stack[-1]
            pdepth = len(fr["parens"])
            bdepth = fr["bdepth"]
            ch = ln[i]
            if ch in (" ", "\t"):
                buf.append(ch)
                i += 1
                continue
            if ln.startswith("/*", i):
                stack.append({"kind": "block_comment"})
                i += 2
                continue
            if ln.startswith("//", i):
                break
            if ch in ("\"", "\x27"):
                buf.append(ch)
                i += 1
                stack.append({"kind": "quote", "delim": ch})
                pending_ctrl_paren = False
                prev_was_dot = False
                just_saw_stmt_ident = False
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == "`":
                buf.append("`")
                i += 1
                stack.append({"kind": "tmpl"})
                pending_ctrl_paren = False
                prev_was_dot = False
                just_saw_stmt_ident = False
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == "/" and can_regex:
                rx_end = _try_scan_js_regex(ln, i)
                if rx_end is not None:
                    buf.append(ln[i:rx_end])
                    i = rx_end
                    can_regex = False
                    stmt_start = False
                    just_saw_stmt_ident = False
                    prev_was_dot = False
                    prev_sig_tok = "regex"
                    pending_ctrl_paren = False
                    fr["just_closed_decl_params"] = False
                    ended_line_with_value = False
                    continue
            if ch == "[":
                fr["bdepth"] += 1
                buf.append("[")
                i += 1
                can_regex = True
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "["
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == "]":
                if fr["bdepth"] > 0:
                    fr["bdepth"] -= 1
                buf.append("]")
                i += 1
                can_regex = False
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "]"
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == "(":
                top_pd = fr["pending_decls"][-1] if fr["pending_decls"] else None
                if (
                    fr["brace_role"] in ("object", "class")
                    and pdepth == 0
                    and bdepth == 0
                    and not fr["in_prop_value"]
                    and top_pd is None
                ):
                    fr["pending_decls"].append(
                        {
                            "dk": "method",
                            "pdepth": 0,
                            "bdepth": 0,
                            "is_stmt": False,
                            "saw_params": False,
                            "in_ts_ret": False,
                        }
                    )
                fr["parens"].append(pending_ctrl_paren)
                pending_ctrl_paren = False
                buf.append("(")
                i += 1
                can_regex = True
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "("
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == ")":
                is_ctrl = fr["parens"].pop() if fr["parens"] else False
                new_pdepth = len(fr["parens"])
                while (
                    fr["pending_decls"]
                    and fr["pending_decls"][-1]["pdepth"] > new_pdepth
                ):
                    fr["pending_decls"].pop()
                buf.append(")")
                i += 1
                can_regex = is_ctrl
                stmt_start = is_ctrl and fr["inner_stmts"]
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = ")"
                top_pd = fr["pending_decls"][-1] if fr["pending_decls"] else None
                if (
                    top_pd is not None
                    and top_pd["pdepth"] == new_pdepth
                    and top_pd["bdepth"] == bdepth
                ):
                    top_pd["saw_params"] = True
                    fr["just_closed_decl_params"] = True
                else:
                    fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == "{":
                matched_dk = None
                matched_is_stmt = False
                top_pd = fr["pending_decls"][-1] if fr["pending_decls"] else None
                if (
                    top_pd is not None
                    and top_pd["pdepth"] == pdepth
                    and top_pd["bdepth"] == bdepth
                ):
                    dk = top_pd["dk"]
                    is_target_body = False
                    if dk in ("function", "method"):
                        if top_pd["saw_params"] and not (
                            top_pd["in_ts_ret"]
                            and prev_sig_tok in (":", "|", "&", "\x3c", ",", "=")
                        ):
                            is_target_body = True
                    elif dk == "class":
                        if prev_sig_tok not in (
                            "extends",
                            ":",
                            "|",
                            "&",
                            "\x3c",
                            ",",
                            "=",
                        ):
                            is_target_body = True
                    else:
                        is_target_body = True
                    if is_target_body:
                        matched_dk = dk
                        matched_is_stmt = bool(top_pd["is_stmt"])
                        fr["pending_decls"].pop()
                is_arrow_body = prev_sig_tok == "=>"
                is_class_static_block = (
                    fr["brace_role"] == "class"
                    and pdepth == 0
                    and bdepth == 0
                    and prev_sig_tok == "static"
                )
                is_plain_stmt_block = (
                    fr["inner_stmts"]
                    and stmt_start
                    and pdepth == 0
                    and bdepth == 0
                    and matched_dk is None
                    and not is_arrow_body
                )
                after_allows_regex = is_plain_stmt_block or (
                    matched_dk is not None and matched_is_stmt
                )
                if matched_dk == "class":
                    child_role = "class"
                    child_inner_stmts = False
                elif matched_dk == "switch":
                    child_role = "switch"
                    child_inner_stmts = True
                elif (
                    is_plain_stmt_block
                    or is_arrow_body
                    or is_class_static_block
                    or matched_dk in ("function", "method", "catch", "try", "finally")
                ):
                    child_role = "block"
                    child_inner_stmts = True
                else:
                    child_role = "object"
                    child_inner_stmts = False
                fr["just_closed_decl_params"] = False
                pending_ctrl_paren = False
                stack.append(
                    _js_new_code_frame(after_allows_regex, child_inner_stmts, child_role)
                )
                buf.append("{")
                i += 1
                can_regex = True
                stmt_start = child_inner_stmts
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "{"
                ended_line_with_value = False
                continue
            if ch == "}":
                if len(stack) > 1:
                    popped = stack.pop()
                    if top_kind() == "tmpl":
                        buf.append("}")
                        i += 1
                        continue
                    parent_fr = stack[-1]
                    is_block = bool(popped.get("is_block", True))
                    if (
                        parent_fr["brace_role"] == "class"
                        and len(parent_fr["parens"]) == 0
                        and parent_fr["bdepth"] == 0
                        and popped.get("inner_stmts")
                    ):
                        parent_fr["in_prop_value"] = False
                    buf.append("}")
                    i += 1
                    can_regex = is_block
                    stmt_start = (
                        is_block
                        and parent_fr["inner_stmts"]
                        and (len(parent_fr["parens"]) == 0)
                        and (parent_fr["bdepth"] == 0)
                    )
                else:
                    buf.append("}")
                    i += 1
                    can_regex = True
                    stmt_start = True
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "}"
                ended_line_with_value = False
                continue
            if ch == ";":
                buf.append(";")
                i += 1
                can_regex = True
                stmt_start = fr["inner_stmts"] and (pdepth == 0) and (bdepth == 0)
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = ";"
                pending_ctrl_paren = False
                while (
                    fr["pending_decls"]
                    and fr["pending_decls"][-1]["pdepth"] >= pdepth
                ):
                    fr["pending_decls"].pop()
                if pdepth == 0 and bdepth == 0:
                    fr["ternary_depth"] = 0
                    if fr["brace_role"] == "class":
                        fr["in_prop_value"] = False
                fr["just_closed_decl_params"] = False
                asi_end_line = False
                ended_line_with_value = False
                continue
            if ch == "?":
                if ln.startswith("?.", i):
                    buf.append("?.")
                    i += 2
                    can_regex = False
                    stmt_start = False
                    just_saw_stmt_ident = False
                    prev_was_dot = True
                    prev_sig_tok = "?."
                    fr["just_closed_decl_params"] = False
                    ended_line_with_value = False
                    continue
                if ln.startswith("??", i):
                    buf.append("??")
                    i += 2
                    can_regex = True
                    stmt_start = False
                    just_saw_stmt_ident = False
                    prev_was_dot = False
                    prev_sig_tok = "??"
                    fr["just_closed_decl_params"] = False
                    ended_line_with_value = False
                    continue
                buf.append("?")
                i += 1
                top_pd = fr["pending_decls"][-1] if fr["pending_decls"] else None
                if (
                    not (
                        top_pd is not None
                        and top_pd["pdepth"] == pdepth
                        and top_pd["bdepth"] == bdepth
                        and top_pd["in_ts_ret"]
                    )
                    and pdepth == 0
                    and bdepth == 0
                ):
                    fr["ternary_depth"] += 1
                can_regex = True
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "?"
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == ":":
                buf.append(":")
                i += 1
                can_regex = True
                prev_was_dot = False
                prev_sig_tok = ":"
                top_pd = fr["pending_decls"][-1] if fr["pending_decls"] else None
                if (
                    fr["just_closed_decl_params"]
                    and top_pd is not None
                    and top_pd["pdepth"] == pdepth
                    and top_pd["bdepth"] == bdepth
                ):
                    top_pd["in_ts_ret"] = True
                    fr["just_closed_decl_params"] = False
                    stmt_start = False
                elif pdepth == 0 and bdepth == 0 and fr["ternary_depth"] > 0:
                    fr["ternary_depth"] -= 1
                    stmt_start = False
                elif pdepth == 0 and bdepth == 0 and fr["in_switch_case_head"]:
                    fr["in_switch_case_head"] = False
                    stmt_start = True
                elif pdepth == 0 and bdepth == 0 and fr["brace_role"] in ("object", "class"):
                    fr["in_prop_value"] = True
                    stmt_start = False
                elif pdepth == 0 and bdepth == 0 and just_saw_stmt_ident and fr["inner_stmts"]:
                    stmt_start = True
                else:
                    stmt_start = False
                just_saw_stmt_ident = False
                ended_line_with_value = False
                continue
            if ch.isalpha() or ch in ("_", "$"):
                j = i + 1
                while j < n and (ln[j].isalnum() or ln[j] in ("_", "$")):
                    j += 1
                word = ln[i:j]
                buf.append(word)
                i = j
                fr["just_closed_decl_params"] = False
                if prev_was_dot:
                    can_regex = False
                    stmt_start = False
                    just_saw_stmt_ident = False
                    prev_was_dot = False
                    prev_sig_tok = "ident"
                    ended_line_with_value = False
                    continue
                eff_stmt_start = fr["inner_stmts"] and (
                    stmt_start or (ended_line_with_value and pdepth == 0 and bdepth == 0)
                )
                ended_line_with_value = False
                if (
                    fr["brace_role"] == "switch"
                    and pdepth == 0
                    and bdepth == 0
                    and word in ("case", "default")
                ):
                    fr["in_switch_case_head"] = True
                if word in _JS_CTRL_PAREN_KW:
                    pending_ctrl_paren = True
                    can_regex = True
                    stmt_start = False
                    just_saw_stmt_ident = False
                elif word == "await" and pending_ctrl_paren:
                    can_regex = True
                    stmt_start = False
                    just_saw_stmt_ident = False
                elif word in ("function", "class"):
                    fr["pending_decls"].append(
                        {
                            "dk": word,
                            "pdepth": pdepth,
                            "bdepth": bdepth,
                            "is_stmt": bool(eff_stmt_start and pdepth == 0 and bdepth == 0),
                            "saw_params": False,
                            "in_ts_ret": False,
                        }
                    )
                    can_regex = False
                    stmt_start = False
                    just_saw_stmt_ident = False
                elif word in ("catch", "switch"):
                    if pdepth == 0 and bdepth == 0:
                        fr["pending_decls"].append(
                            {
                                "dk": word,
                                "pdepth": 0,
                                "bdepth": 0,
                                "is_stmt": True,
                                "saw_params": False,
                                "in_ts_ret": False,
                            }
                        )
                    can_regex = True
                    stmt_start = False
                    just_saw_stmt_ident = False
                elif word in _JS_BLOCK_KW:
                    if word in ("try", "finally") and pdepth == 0 and bdepth == 0:
                        fr["pending_decls"].append(
                            {
                                "dk": word,
                                "pdepth": 0,
                                "bdepth": 0,
                                "is_stmt": True,
                                "saw_params": False,
                                "in_ts_ret": False,
                            }
                        )
                    can_regex = word in _JS_REGEX_KW
                    stmt_start = fr["inner_stmts"] and (word in ("else", "do"))
                    just_saw_stmt_ident = False
                elif word in _JS_ASI_END_KW:
                    asi_end_line = fr["inner_stmts"]
                    can_regex = False
                    stmt_start = False
                    just_saw_stmt_ident = False
                elif word in ("export", "async", "default"):
                    if eff_stmt_start:
                        stmt_start = True
                    can_regex = True
                    just_saw_stmt_ident = False
                else:
                    can_regex = word in _JS_REGEX_KW
                    stmt_start = False
                    just_saw_stmt_ident = eff_stmt_start and (word not in _JS_REGEX_KW)
                prev_was_dot = False
                prev_sig_tok = word
                continue
            if ch.isdigit():
                j = i + 1
                while j < n and (ln[j].isalnum() or ln[j] in ("_", ".")):
                    j += 1
                buf.append(ln[i:j])
                i = j
                can_regex = False
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "num"
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == ".":
                buf.append(".")
                i += 1
                prev_was_dot = not ln.startswith("..", i - 1)
                can_regex = not prev_was_dot
                stmt_start = False
                just_saw_stmt_ident = False
                prev_sig_tok = "."
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ln.startswith(("++", "--"), i):
                buf.append(ln[i : i + 2])
                i += 2
                can_regex = False
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "inc"
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ln.startswith("=>", i):
                buf.append("=>")
                i += 2
                can_regex = True
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "=>"
                while (
                    fr["pending_decls"]
                    and fr["pending_decls"][-1]["pdepth"] >= pdepth
                ):
                    fr["pending_decls"].pop()
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ln.startswith(("!==", "!="), i):
                op_len = 3 if ln.startswith("!==", i) else 2
                buf.append(ln[i : i + op_len])
                i += op_len
                can_regex = True
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "!="
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == "!":
                buf.append("!")
                i += 1
                stmt_start = False
                just_saw_stmt_ident = False
                prev_was_dot = False
                prev_sig_tok = "!"
                fr["just_closed_decl_params"] = False
                ended_line_with_value = False
                continue
            if ch == "," and pdepth == 0 and bdepth == 0 and fr["brace_role"] == "object":
                fr["in_prop_value"] = False
                fr["pending_decls"].clear()
            if ch == "=" and pdepth == 0 and bdepth == 0 and fr["brace_role"] == "class":
                fr["in_prop_value"] = True
            buf.append(ch)
            i += 1
            prev_was_dot = False
            stmt_start = False
            just_saw_stmt_ident = False
            prev_sig_tok = ch
            fr["just_closed_decl_params"] = False
            ended_line_with_value = False
            can_regex = ch in (
                "[",
                ",",
                "=",
                "&",
                "|",
                "+",
                "-",
                "*",
                "/",
                "%",
                "~",
                "^",
                "\x3c",
                ">",
            )

        if top_kind() == "quote" and not line_cont:
            stack.pop()
        out_ln = "".join(buf)
        if top_kind() not in ("tmpl", "quote"):
            out_ln = out_ln.rstrip(" \t")
        if started_in_str and not (idx == total_lines and ln == ""):
            out.append(out_ln)
        elif out_ln.strip():
            out.append(out_ln)
    return out


def _has_closing_delim_on_line(ln, start_idx, delim, raw=False):
    i = start_idx
    n = len(ln)
    while i < n:
        ch = ln[i]
        if not raw and ch == "\\":
            if i + 1 >= n:
                return True
            i += 2
            continue
        if ch == delim:
            return True
        i += 1
    return False


def _scan_substantive_lines(norm_text, mode):
    if mode == "none":
        return [ln for ln in norm_text.split("\n") if ln.strip()]
    if mode == "shell":
        return _shell_substantive_lines(norm_text)
    if mode == "yaml":
        return _yaml_substantive_lines(norm_text)
    if mode == "js":
        return _js_substantive_lines(norm_text)

    lines = norm_text.split("\n")
    out = []
    in_quote = None
    quote_is_raw = False
    quote_double_escape = False
    block_comment_depth = 0
    nested_block_comments = mode in ("rust", "slash_nested")
    heredoc_queue = []
    pending_heredocs = []
    param_brace_depth = 0
    prev_line_cont = False
    at_tok_start = True

    allow_slash = mode in ("slash", "slash_nested", "cpp", "csharp", "rust", "go", "generic")
    allow_hash = mode in ("toml", "hash", "generic")
    allow_heredoc = mode in ("hash", "generic")
    allow_triple_single = mode in ("toml", "hash", "slash_nested", "generic")
    allow_triple_double = mode in ("toml", "slash", "slash_nested", "csharp", "hash", "generic")
    allow_backtick_multiline = mode in ("slash", "go", "generic")
    single_line_quotes = mode in ("slash", "slash_nested", "cpp", "csharp", "go", "generic")
    total_lines = len(lines)

    for idx, ln in enumerate(lines, start=1):
        if heredoc_queue:
            h_delim, h_strip = heredoc_queue[0]
            if not (idx == total_lines and ln == ""):
                out.append(ln)
            cand = ln.lstrip("\t") if h_strip else ln
            if cand == h_delim:
                heredoc_queue.pop(0)
            prev_line_cont = False
            at_tok_start = True
            continue
        if (
            idx == 1
            and allow_hash
            and ln.startswith("#!")
            and not in_quote
            and block_comment_depth == 0
        ):
            out.append(ln)
            prev_line_cont = False
            at_tok_start = True
            continue

        if not prev_line_cont and in_quote is None and block_comment_depth == 0:
            at_tok_start = True

        i = 0
        n = len(ln)
        buf = []
        started_in_quote = in_quote is not None
        line_cont = False

        while i < n:
            if block_comment_depth > 0:
                if nested_block_comments:
                    next_open = ln.find("/*", i)
                    next_close = ln.find("*/", i)
                    if next_close == -1 and next_open == -1:
                        i = n
                        break
                    if next_open != -1 and (next_close == -1 or next_open < next_close):
                        block_comment_depth += 1
                        i = next_open + 2
                        continue
                    block_comment_depth -= 1
                    i = next_close + 2
                    if block_comment_depth == 0:
                        at_tok_start = True
                    continue
                end_bc = ln.find("*/", i)
                if end_bc == -1:
                    i = n
                    break
                block_comment_depth = 0
                i = end_bc + 2
                at_tok_start = True
                continue
            if in_quote is not None:
                if quote_double_escape and ln.startswith("\"\"", i):
                    buf.append("\"\"")
                    i += 2
                    continue
                if ln[i] == "\\" and not quote_is_raw:
                    if i + 1 < n:
                        buf.append(ln[i : i + 2])
                        i += 2
                        continue
                    buf.append("\\")
                    if mode != "go":
                        line_cont = True
                    i += 1
                    continue
                if ln.startswith(in_quote, i):
                    buf.append(in_quote)
                    i += len(in_quote)
                    in_quote = None
                    quote_is_raw = False
                    quote_double_escape = False
                    at_tok_start = False
                    continue
                buf.append(ln[i])
                i += 1
                continue

            if mode in ("hash", "generic") and ln[i] == "\\":
                if i + 1 < n:
                    buf.append(ln[i : i + 2])
                    i += 2
                    at_tok_start = False
                    continue
                buf.append("\\")
                line_cont = True
                i += 1
                continue

            if mode == "cpp":
                m_cpp = _CPP_RAW_STR_RE.match(ln[i:])
                if m_cpp and (i == 0 or not (ln[i - 1].isalnum() or ln[i - 1] == "_")):
                    in_quote = ")" + m_cpp.group(1) + "\""
                    quote_is_raw = True
                    span = m_cpp.end()
                    buf.append(ln[i : i + span])
                    i += span
                    continue

            if mode == "csharp":
                if ln.startswith(("@\"", "$@\"", "@$\""), i):
                    span = 2 if ln.startswith("@\"", i) else 3
                    in_quote = "\""
                    quote_is_raw = True
                    quote_double_escape = True
                    buf.append(ln[i : i + span])
                    i += span
                    continue

            if mode == "rust":
                m_raw = _RUST_RAW_STR_RE.match(ln[i:])
                if m_raw and (i == 0 or not (ln[i - 1].isalnum() or ln[i - 1] == "_")):
                    in_quote = "\"" + m_raw.group(1)
                    quote_is_raw = True
                    span = m_raw.end()
                    buf.append(ln[i : i + span])
                    i += span
                    continue
                if ln[i] == "\x27" or (
                    ln.startswith("b\x27", i)
                    and (i == 0 or not (ln[i - 1].isalnum() or ln[i - 1] == "_"))
                ):
                    m_rc = _RUST_CHAR_RE.match(ln[i:])
                    if m_rc:
                        span = m_rc.end()
                        buf.append(ln[i : i + span])
                        i += span
                        at_tok_start = False
                        continue
                    if ln[i] == "\x27":
                        buf.append("\x27")
                        i += 1
                        at_tok_start = False
                        continue

            if allow_hash and mode != "toml" and ln.startswith("${", i):
                param_brace_depth += 1
                buf.append("${")
                i += 2
                at_tok_start = False
                continue
            if allow_hash and mode != "toml" and param_brace_depth > 0 and ln[i] == "}":
                param_brace_depth -= 1
                buf.append("}")
                i += 1
                at_tok_start = False
                continue
            if allow_triple_double and ln.startswith("\"\"\"", i):
                in_quote = "\"\"\""
                quote_is_raw = False
                buf.append("\"\"\"")
                i += 3
                continue
            if allow_triple_single and ln.startswith("\x27\x27\x27", i):
                in_quote = "\x27\x27\x27"
                quote_is_raw = mode in ("toml", "hash")
                buf.append("\x27\x27\x27")
                i += 3
                continue
            if allow_slash and ln.startswith("/*", i):
                block_comment_depth = 1
                i += 2
                continue
            if allow_slash and ln.startswith("//", i):
                if mode == "generic" and i > 0 and ln[i - 1] == ":":
                    buf.append("//")
                    i += 2
                    at_tok_start = False
                    continue
                break
            if allow_hash and ln[i] == "#":
                if mode == "toml":
                    break
                if param_brace_depth == 0 and at_tok_start:
                    if mode == "generic":
                        rest = ln[i:]
                        if rest.startswith(("#!", "#[", "#![")) or _GENERIC_HASH_DIRECTIVE_RE.match(
                            rest
                        ):
                            buf.append(rest)
                            i = n
                            break
                    line_cont = False
                    break
                buf.append("#")
                i += 1
                at_tok_start = False
                continue
            if allow_heredoc and ln.startswith("\x3c\x3c", i):
                if ln.startswith("\x3c\x3c\x3c", i) or ln.startswith("\x3c\x3c=", i):
                    buf.append(ln[i : i + 3])
                    i += 3
                    at_tok_start = True
                    continue
                hd = _parse_shell_heredoc_op(ln, i)
                if hd is not None:
                    h_delim, h_strip, next_i = hd
                    pending_heredocs.append((h_delim, h_strip))
                    buf.append(ln[i:next_i])
                    i = next_i
                    at_tok_start = True
                    continue
            if ln[i] == "\"":
                if mode == "generic" and not _has_closing_delim_on_line(ln, i + 1, "\""):
                    buf.append("\"")
                    i += 1
                    at_tok_start = False
                    continue
                in_quote = "\""
                quote_is_raw = False
                buf.append("\"")
                i += 1
                continue
            if ln[i] == "\x27":
                if single_line_quotes and not _has_closing_delim_on_line(ln, i + 1, "\x27"):
                    buf.append("\x27")
                    i += 1
                    at_tok_start = False
                    continue
                in_quote = "\x27"
                quote_is_raw = mode in ("toml", "hash")
                buf.append("\x27")
                i += 1
                continue
            if ln[i] == "`":
                if allow_backtick_multiline or _has_closing_delim_on_line(
                    ln, i + 1, "`", raw=(mode == "go")
                ):
                    in_quote = "`"
                    quote_is_raw = mode == "go"
                    buf.append("`")
                    i += 1
                    continue
                buf.append("`")
                i += 1
                at_tok_start = False
                continue
            if ln[i] in (" ", "\t", ";", "|", "&", "(", ")", "\x3c", ">"):
                buf.append(ln[i])
                i += 1
                at_tok_start = True
                continue
            buf.append(ln[i])
            i += 1
            at_tok_start = False

        if not line_cont and pending_heredocs:
            heredoc_queue.extend(pending_heredocs)
            pending_heredocs = []
        prev_line_cont = line_cont
        if single_line_quotes and in_quote in ("\"", "\x27") and not quote_double_escape and not line_cont:
            in_quote = None
            quote_is_raw = False
        out_ln = "".join(buf)
        if in_quote is None:
            out_ln = out_ln.rstrip(" \t")
        if started_in_quote and not (idx == total_lines and ln == ""):
            out.append(out_ln)
        elif out_ln.strip():
            out.append(out_ln)
    return out

def substantive_text_lines(text, rel_path=""):
    norm_text = text.replace("\r\n", "\n").replace("\r", "\n")
    mode = _detect_lang_family(norm_text, rel_path)
    if mode == "python":
        return _python_substantive_lines(norm_text)
    return _scan_substantive_lines(norm_text, mode)

def hash_line_seq(lines):
    payload = "\n".join(f"{len(x)}:{x}" for x in lines)
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()

def fingerprint_text_pair(rel_path, base_text, curr_text):
    curr_subst = substantive_text_lines(curr_text, rel_path)
    if base_text is None:
        if curr_subst:
            return f"TEXT_NEW\t{rel_path}\t{hash_line_seq(curr_subst)}"
        return None
    base_subst = substantive_text_lines(base_text, rel_path)
    if curr_subst == base_subst:
        return None
    return f"TEXT\t{rel_path}\t{hash_line_seq(base_subst)}\t{hash_line_seq(curr_subst)}"

def _git_clean_env():
    return {
        k: v
        for k, v in os.environ.items()
        if k not in {
            "GIT_DIR",
            "GIT_WORK_TREE",
            "GIT_COMMON_DIR",
            "GIT_INDEX_FILE",
            "GIT_OBJECT_DIRECTORY",
            "GIT_ALTERNATE_OBJECT_DIRECTORIES",
        }
    }

def is_git_binary_attr(repo_dir, rel_path):
    if not repo_dir:
        return False
    res = subprocess.run(
        ["git", "-C", repo_dir, "check-attr", "diff", "--", rel_path],
        env=_git_clean_env(),
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        return False
    out = res.stdout.strip()
    return out.endswith(": diff: unset") or out.endswith(": diff: binary")

def fingerprint_untracked_regular(rel_path, raw_bytes, mode_int=0o644, repo_dir=None):
    u_is_bin = (b"\x00" in raw_bytes[:8192]) or (
        bool(repo_dir) and is_git_binary_attr(repo_dir, rel_path)
    )
    u_text = None
    if not u_is_bin:
        try:
            u_text = raw_bytes.decode("utf-8")
        except UnicodeDecodeError:
            u_is_bin = True
    if u_is_bin:
        return f"U_BIN\t{rel_path}\t{mode_int:o}\t{hashlib.sha256(raw_bytes).hexdigest()}"
    u_subst = substantive_text_lines(u_text, rel_path)
    if not u_subst:
        if mode_int & 0o111:
            return f"U_EXEC_EMPTY\t{rel_path}\t{mode_int:o}"
        return None
    return f"U_TEXT\t{rel_path}\t{mode_int:o}\t{hash_line_seq(u_subst)}"

def read_git_base_reg_blob(repo_dir, base_commit, rel_path):
    clean_env = _git_clean_env()
    ref = base_commit.strip() if base_commit and base_commit.strip() else "HEAD"
    chk = subprocess.run(
        ["git", "-C", repo_dir, "rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}"],
        env=clean_env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if chk.returncode != 0:
        return None
    ls_p = subprocess.run(
        ["git", "-C", repo_dir, "-c", "core.quotePath=false", "ls-tree", ref, "--", rel_path],
        env=clean_env,
        capture_output=True,
        text=True,
    )
    if ls_p.returncode != 0 or not ls_p.stdout.strip():
        return None
    first_tok = ls_p.stdout.split(None, 1)[0]
    if first_tok not in ("100644", "100755"):
        return None
    blob_p = subprocess.run(
        ["git", "-C", repo_dir, "cat-file", "blob", f"{ref}:{rel_path}"],
        env=clean_env,
        capture_output=True,
    )
    if blob_p.returncode != 0:
        return None
    return blob_p.stdout

_STRUCTURAL_DIFF_PREFIXES = (
    "old mode ",
    "new mode ",
    "new file mode ",
    "deleted file mode ",
    "rename from ",
    "rename to ",
    "copy from ",
    "copy to ",
)
effective_lines = []
binary_diff_paths = set()

if os.path.isfile(diff_raw_path):
    cur_header = None
    cur_structural = []
    cur_idx = []
    cur_bin = []
    cur_is_bin = False
    cur_in_hunk = False
    cur_paths = set()

    def _flush_diff_section():
        if cur_header is None:
            return
        for sl in cur_structural:
            effective_lines.append(f"{cur_header}\t{sl}")
        if cur_is_bin:
            binary_diff_paths.update(cur_paths)
            effective_lines.append(cur_header)
            effective_lines.extend(cur_idx)
            effective_lines.extend(cur_bin)

    with open(diff_raw_path, "r", encoding="utf-8", errors="replace") as fh:
        for raw_ln in fh:
            ln = raw_ln.rstrip("\r\n")
            if ln.startswith("diff --git "):
                _flush_diff_section()
                cur_header = ln
                cur_structural = []
                cur_idx = []
                cur_bin = []
                cur_is_bin = False
                cur_in_hunk = False
                cur_paths = set()
                rest = ln[len("diff --git "):]
                if len(rest) % 2 == 1 and rest[len(rest) // 2] == " ":
                    mid = len(rest) // 2
                    left = rest[:mid]
                    right = rest[mid + 1:]
                    if left.startswith("a/") and right.startswith("b/") and left[2:] == right[2:]:
                        cur_paths.add(right[2:])
                continue
            if cur_header is None:
                continue
            if ln.startswith("@@ "):
                cur_in_hunk = True
                continue
            if cur_in_hunk:
                continue
            if ln.startswith(_STRUCTURAL_DIFF_PREFIXES):
                cur_structural.append(ln)
                continue
            if ln.startswith("index "):
                cur_idx.append(ln)
                continue
            if ln.startswith("Binary files ") or ln == "GIT binary patch":
                cur_is_bin = True
                cur_bin.append(ln)
                continue
            if ln.startswith("--- a/"):
                p = ln[6:]
                cur_paths.add(p)
                cur_paths.add(p.rstrip("\t"))
                continue
            if ln.startswith("+++ b/"):
                p = ln[6:]
                cur_paths.add(p)
                cur_paths.add(p.rstrip("\t"))
                continue
    _flush_diff_section()

if os.path.isfile(changed_path):
    with open(changed_path, "r", encoding="utf-8", errors="replace") as fh:
        for raw_rel in fh:
            rel = raw_rel.rstrip("\r\n")
            if not rel:
                continue
            full_p = os.path.join(inspect_dir, rel)
            if not os.path.lexists(full_p):
                effective_lines.append(f"DEL\t{rel}")
                continue
            st = os.lstat(full_p)
            if stat.S_ISLNK(st.st_mode):
                effective_lines.append(f"SYM\t{rel}\t{os.readlink(full_p)}")
            elif stat.S_ISREG(st.st_mode):
                with open(full_p, "rb") as bfh:
                    raw_bytes = bfh.read()
                is_binary = (rel in binary_diff_paths) or (b"\x00" in raw_bytes[:8192])
                curr_text = None
                if not is_binary:
                    try:
                        curr_text = raw_bytes.decode("utf-8")
                    except UnicodeDecodeError:
                        is_binary = True
                base_text = None
                if not is_binary:
                    base_bytes = read_git_base_reg_blob(inspect_dir, resolved_base, rel)
                    if base_bytes is not None:
                        if b"\x00" in base_bytes[:8192]:
                            is_binary = True
                        else:
                            try:
                                base_text = base_bytes.decode("utf-8")
                            except UnicodeDecodeError:
                                is_binary = True
                if is_binary:
                    effective_lines.append(
                        f"BIN\t{rel}\t{stat.S_IMODE(st.st_mode):o}\t{hashlib.sha256(raw_bytes).hexdigest()}"
                    )
                else:
                    entry = fingerprint_text_pair(rel, base_text, curr_text)
                    if entry is not None:
                        effective_lines.append(entry)

untracked_entries = []
if os.path.isfile(untracked_path):
    with open(untracked_path, "r", encoding="utf-8", errors="replace") as fh:
        for raw_u in fh:
            rel = raw_u.rstrip("\r\n")
            if not rel:
                continue
            full_u = os.path.join(inspect_dir, rel)
            if not os.path.lexists(full_u):
                continue
            st_u = os.lstat(full_u)
            if stat.S_ISLNK(st_u.st_mode):
                target = os.readlink(full_u)
                h = hashlib.sha256(target.encode("utf-8", errors="replace")).hexdigest()
                untracked_entries.append(f"L:{rel}:{h}")
            elif stat.S_ISREG(st_u.st_mode):
                with open(full_u, "rb") as ufh:
                    u_bytes = ufh.read()
                u_entry = fingerprint_untracked_regular(
                    rel, u_bytes, stat.S_IMODE(st_u.st_mode), inspect_dir
                )
                if u_entry is not None:
                    untracked_entries.append(u_entry)

if not effective_lines and not untracked_entries:
    diff_fingerprint = "EMPTY"
else:
    joined = "\n".join(effective_lines + untracked_entries)
    diff_fingerprint = "diff:" + hashlib.sha256(joined.encode("utf-8")).hexdigest()[:16]

changed_files = []
seen_cf = set()
for list_p in (changed_path, untracked_path):
    if os.path.isfile(list_p):
        with open(list_p, "r", encoding="utf-8", errors="replace") as fh:
            for raw_cf in fh:
                cf = raw_cf.rstrip("\r\n")
                if cf and cf not in seen_cf:
                    seen_cf.add(cf)
                    changed_files.append(cf)

allowed_files = None
if allow_mode == "list" and os.path.isfile(allow_path):
    allowed_files = []
    with open(allow_path, "r", encoding="utf-8", errors="replace") as fh:
        for raw_af in fh:
            af = raw_af.rstrip("\r\n")
            if af:
                allowed_files.append(af)
elif allow_mode == "none":
    allowed_files = []

event_obj = {
    "outcome": outcome,
    "diff_fingerprint": diff_fingerprint,
}
if changed_files:
    event_obj["changed_files"] = changed_files
if allowed_files is not None:
    event_obj["allowed_files"] = list(allowed_files)

if outcome == "failure":
    err_parts = []
    if verify_log_path and os.path.isfile(verify_log_path):
        with open(verify_log_path, "r", encoding="utf-8", errors="replace") as fh:
            err_parts.append(fh.read())
    if hard_blocks_path and os.path.isfile(hard_blocks_path):
        with open(hard_blocks_path, "r", encoding="utf-8", errors="replace") as fh:
            err_parts.append(fh.read())
    err_raw = "\n".join(err_parts)
    for lit, token in sorted(
        [
            (verify_log_path, "<VERIFY_LOG>"),
            (os.path.realpath(verify_log_path) if verify_log_path else "", "<VERIFY_LOG>"),
            (run_dir, "<RUN_DIR>"),
            (inspect_dir, "<INSPECT_DIR>"),
            (workdir, "<WORKDIR>"),
        ],
        key=lambda item: len(item[0]),
        reverse=True,
    ):
        if lit:
            err_raw = err_raw.replace(lit, token)
    err_raw = re.sub(r"(?i)\bpid\s*=\s*\d+", "pid=<PID>", err_raw)
    err_raw = re.sub(
        r"\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?",
        "<TS>",
        err_raw,
    )
    err_raw = re.sub(r"\b\d{4}-\d{2}-\d{2}\b", "<DATE>", err_raw)
    err_raw = re.sub(r"\b0x[0-9a-fA-F]+\b", "<HEX>", err_raw)
    err_raw = re.sub(r"(?:/private/tmp|/tmp|/var/folders)[^\s\x27\")\]]+", "<TMP_PATH>", err_raw)
    err_raw = re.sub(r"\.scratch/[^\s\x27\")\]]+", "<SCRATCH_PATH>", err_raw)
    norm_lines = [ln.strip() for ln in err_raw.splitlines() if ln.strip()]
    err_norm = "\n".join(norm_lines)
    event_obj["error_signature"] = "err:" + hashlib.sha256(err_norm.encode("utf-8")).hexdigest()[:16]

hist_p = os.path.join(run_dir, "breaker-history.json")
if os.path.lexists(hist_p):
    st = os.lstat(hist_p)
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISREG(st.st_mode):
        die(2)
    with open(hist_p, "r", encoding="utf-8") as fh:
        history = json.load(fh)
else:
    history = {"sequence_id": task_id, "events": []}

if not history.get("sequence_id"):
    history["sequence_id"] = task_id
prev_top_allowed = history.get("allowed_files")
if isinstance(prev_top_allowed, list):
    for prev_ev in history.get("events", []):
        if isinstance(prev_ev, dict) and "allowed_files" not in prev_ev:
            prev_ev["allowed_files"] = list(prev_top_allowed)
if allowed_files is not None:
    history["allowed_files"] = allowed_files
else:
    history.pop("allowed_files", None)
history.setdefault("events", []).append(event_obj)

tel_spec = importlib.util.spec_from_file_location("ebsh_tel_mod", tel_py_path)
if tel_spec is None or tel_spec.loader is None:
    die(2)
tel_mod = importlib.util.module_from_spec(tel_spec)
sys.modules["ebsh_tel_mod"] = tel_mod
tel_spec.loader.exec_module(tel_mod)
tel_mod.validate_breaker_input_keys(history)

atomic_write_text(hist_p, json.dumps(history, ensure_ascii=False, indent=2) + "\n")

# (c) Pure-domain circuit breaker evaluation (zero writes to .scratch/circuit-breaker)
brk_spec = importlib.util.spec_from_file_location("ebsh_brk_mod", breaker_py_path)
if brk_spec is None or brk_spec.loader is None:
    die(2)
brk_mod = importlib.util.module_from_spec(brk_spec)
sys.modules["ebsh_brk_mod"] = brk_mod
brk_spec.loader.exec_module(brk_mod)

with open(thresholds_path, "r", encoding="utf-8") as fh:
    thresholds_raw = json.load(fh)
brk_cfg = brk_mod.parse_breaker_thresholds(thresholds_raw)
_, decision = brk_mod.evaluate_input_payload(history, brk_cfg)

breaker_out = {
    "schema": "breaker/1",
    "state": decision.state,
    "should_trip": bool(decision.should_trip),
    "executed_abort": False,
    "reasons": list(decision.reasons),
    "consecutive_failures": int(decision.consecutive_failures),
}
with open(breaker_out_path, "w", encoding="utf-8") as fh:
    json.dump(breaker_out, fh, ensure_ascii=False, indent=2)
    fh.write("\n")

sys.stdout.write("1" if decision.should_trip else "0")
' \
    "$RUN_DIR_ABS" \
    "$TASK_ID" \
    "$HARD_BLOCK" \
    "$DIFF_RAW_FILE" \
    "$UNTRACKED_FILE" \
    "$INSPECT_DIR" \
    "$CHANGED_FILE" \
    "$ALLOW_FILE" \
    "$ALLOW_MODE" \
    "${VERIFY_LOG:-}" \
    "$HARD_BLOCKS_FILE" \
    "$BREAKER_OUT_TMP" \
    "$breaker_py" \
    "$thresholds_json" \
    "$tel_py" \
    "$WORKDIR" \
    "$RESOLVED_BASE") || exit 2

  if [ "$BREAKER_INPUT_SET" -eq 0 ]; then
    BREAKER_INPUT="${RUN_DIR_ABS}/breaker-history.json"
    BREAKER_INPUT_SET=1
  fi

  if [ "$should_trip_flag" = "1" ]; then
    if [ ! -f "$hs_script" ]; then
      printf 'Error: hard-stop script not found: %s\n' "$hs_script" >&2
      exit 2
    fi
    hs_rc=0
    /bin/bash "$hs_script" --from-breaker "$BREAKER_OUT_TMP" --run-dir "$RUN_DIR_ABS" --task-id "$TASK_ID" >/dev/null || hs_rc=$?
    if [ "$hs_rc" -ne 1 ]; then
      printf 'Error: hard-stop.sh --from-breaker failed unexpectedly (exit=%s)\n' "$hs_rc" >&2
      exit 2
    fi
  fi

  rm -f "${BREAKER_OUT_TMP:-}"
  BREAKER_OUT_TMP=""
}

if [ "$RUN_DIR_SET" -eq 1 ]; then
  run_dir_post_checks
fi

run_routing_telemetry

{
  printf '# Review Pack: %s (Round %s)\n\n' "$MILESTONE" "$ROUND"
  printf '## 審查範圍\n'
  printf -- '- 目標里程碑：%s（第 %s 輪）\n' "$MILESTONE" "$ROUND"
  printf -- '- 工作目錄：%s\n' "$WORKDIR"
  printf -- '- 里程碑規劃：%s（%s 行）\n' "$MILESTONES" "$MS_LINES"
  if [ -n "$REQUEST" ]; then
    REQ_LINES=$(count_lines "$REQUEST")
    printf -- '- 需求規格：%s（%s 行）\n' "$REQUEST" "$REQ_LINES"
  fi
  printf -- '- 允許修改檔案：%s\n' "$ALLOW_DESC"
  printf -- '- 禁止修改檔案：%s\n\n' "$FORBID_DESC"

  printf '## 純事實清單\n'
  printf '### 變更檔案與行數\n'
  if [ -s "$CHANGED_FILE" ] || [ -s "$UNTRACKED_FILE" ]; then
    while IFS= read -r f || [ -n "$f" ]; do
      [ -z "$f" ] && continue
      if [ -f "${INSPECT_DIR}/${f}" ]; then
        flines=$(count_lines "${INSPECT_DIR}/${f}")
        printf -- '- [tracked] `%s`（%s 行）\n' "$f" "$flines"
      else
        printf -- '- [tracked-deleted] `%s`\n' "$f"
      fi
    done < "$CHANGED_FILE"
    while IFS= read -r u || [ -n "$u" ]; do
      [ -z "$u" ] && continue
      if [ -f "${INSPECT_DIR}/${u}" ]; then
        ulines=$(count_lines "${INSPECT_DIR}/${u}")
        printf -- '- [untracked] `%s`（%s 行）\n' "$u" "$ulines"
      else
        printf -- '- [untracked] `%s`\n' "$u"
      fi
    done < "$UNTRACKED_FILE"
  else
    printf -- '- 無工作樹變更\n'
  fi

  printf '\n### Git Diff Stat\n'
  if [ -s "$DIFF_STAT_FILE" ]; then
    printf '```text\n'
    cat "$DIFF_STAT_FILE"
    printf '```\n'
  else
    printf -- '- （無 tracked diff）\n'
  fi

  printf '\n### 自動化驗收結果\n'
  if [ -n "$VERIFY_CMD" ]; then
    if [ "$VERIFY_SKIPPED_SYMLINK" -eq 1 ]; then
      printf -- '- 驗收指令：`%s` -> 已跳過（驗收沙盒偵測到逃逸符號連結，已拒絕執行）\n' "$VERIFY_CMD"
    elif [ "$VERIFY_SKIPPED_ISOLATION" -eq 1 ]; then
      printf -- '- 驗收指令：`%s` -> 已跳過（驗收沙盒工作樹或 gitdir 未嚴格落於沙盒目錄內，已拒絕執行）\n' "$VERIFY_CMD"
    elif [ -z "$VERIFY_RC" ]; then
      printf -- '- 驗收指令：已跳過（前置檢查未通過）\n'
    else
      printf -- '- 驗收指令：`%s` -> exit %s\n' "$VERIFY_CMD" "$VERIFY_RC"
      printf -- '- 完整 log：%s（%s 行）\n' "$VERIFY_LOG" "$VERIFY_LOG_LINES"
      if [ "$MAX_LOG_LINES" -gt 0 ] && [ -s "$VERIFY_LOG" ]; then
        printf -- '- 最後 %s 行摘要：\n' "$MAX_LOG_LINES"
        printf '```text\n'
        tail -n "$MAX_LOG_LINES" "$VERIFY_LOG"
        printf '```\n'
      fi
    fi
  else
    printf -- '- 未提供 `--verify-cmd`\n'
  fi

  printf '\n### 硬阻塞判定\n'
  if [ -s "$HARD_BLOCKS_FILE" ]; then
    cat "$HARD_BLOCKS_FILE"
  else
    printf -- '- 無硬阻塞\n'
  fi

  printf '\n### 待審知識庫佇列\n'
  printf -- '- %s\n' "$PENDING_RAG_LINE"

  printf '\n### 路由遙測\n'
  if [ -s "$TELEMETRY_SECTION_FILE" ]; then
    cat "$TELEMETRY_SECTION_FILE"
  else
    printf -- '- state: unavailable\n'
  fi

  printf '\n## 機械檢查紅旗\n'
  if [ -s "$RED_FLAGS_FILE" ]; then
    cat "$RED_FLAGS_FILE"
  else
    printf -- '- 無紅旗\n'
  fi

  if [ -n "$CONSTRAINTS" ]; then
    printf '\n## 命中約束清單\n'
    if [ -s "$MATCHED_CONSTRAINTS_FILE" ]; then
      cat "$MATCHED_CONSTRAINTS_FILE"
    else
      printf -- '- （無命中約束）\n'
    fi
  fi

  printf '\n<<<審查包結束>>>\n'
} > "$RP_TMP"

mkdir -p "$OUT_DIR"
OUT_TMP=$(mktemp "${OUT_DIR}/.$(basename "$OUTPUT").tmp.XXXXXX") || exit 1
python_bin=$(resolve_fixture_python_bin)
PYTHONDONTWRITEBYTECODE=1 "$python_bin" -B -c 'import sys; open(sys.argv[1], encoding="utf-8").read()' "$RP_TMP"
cat "$RP_TMP" > "$OUT_TMP"
mv "$OUT_TMP" "$OUTPUT"
OUT_TMP=""

if [ "$HARD_BLOCK" -ne 0 ]; then
  printf 'Pre-audit blocked (exit 2): %s\n' "$OUTPUT" >&2
  exit 2
fi

printf 'Pre-audit passed (exit 0): %s\n' "$OUTPUT"
exit 0
