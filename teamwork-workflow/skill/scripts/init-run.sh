#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 [--with-domain-review] [--triage-input <json> [--adopted-route <fast|standard|mcts>]] <run-dir> <topic-slug> [target-repo-dir]" >&2
}

_init_resolve_script_dir() {
  local target="$1"
  local dir link
  while [[ -L "$target" ]]; do
    dir=$(cd -P "$(dirname "$target")" && pwd) || return 1
    link=$(readlink "$target") || return 1
    case "$link" in
      /*) target="$link" ;;
      *) target="${dir}/${link}" ;;
    esac
  done
  cd -P "$(dirname "$target")" && pwd
}

_is_forbidden_tmp_run_dir() {
  local p_lower
  p_lower=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  while [[ "${#p_lower}" -gt 1 && "${p_lower%/}" != "$p_lower" ]]; do
    p_lower="${p_lower%/}"
  done
  case "$p_lower" in
    /tmp|/tmp/*|/private/tmp|/private/tmp/*) return 0 ;;
    *) return 1 ;;
  esac
}

_has_dotdot_component() {
  case "$1" in
    ..|../*|*/../*|*/..) return 0 ;;
    *) return 1 ;;
  esac
}

_has_ctrl_or_backslash() {
  local val="$1"
  local stripped
  case "$val" in
    *\\*) return 0 ;;
  esac
  stripped=$(LC_ALL=C printf '%sx' "$val" | LC_ALL=C tr -d '\001-\037\177')
  [[ "$stripped" != "${val}x" ]]
}

_init_prepare_safe_run_dir() {
  local raw_dir="$1"
  local raw_abs=""
  local cwd_l=""
  local rest=""
  local seg=""
  local var_link=""
  local cur=""
  local -a norm_parts=()

  if [[ -z "${raw_dir//[[:space:]]/}" ]]; then
    echo "Error: telemetry <run-dir> must not be empty" >&2
    return 2
  fi
  if _has_ctrl_or_backslash "$raw_dir"; then
    echo "Error: telemetry <run-dir> contains forbidden control characters or backslash" >&2
    return 2
  fi
  if _is_forbidden_tmp_run_dir "$raw_dir"; then
    echo "Error: telemetry <run-dir> must not be under /tmp or /private/tmp" >&2
    return 2
  fi
  if _has_dotdot_component "$raw_dir"; then
    echo "Error: telemetry <run-dir> must not contain '..' path segments" >&2
    return 2
  fi

  case "$raw_dir" in
    /*) raw_abs="$raw_dir" ;;
    *)
      cwd_l=$(pwd -L) || return 2
      if _has_ctrl_or_backslash "$cwd_l"; then
        echo "Error: working directory contains forbidden characters" >&2
        return 2
      fi
      raw_abs="${cwd_l}/${raw_dir}"
      ;;
  esac

  rest="${raw_abs#/}"
  while [[ -n "$rest" ]]; do
    if [[ "$rest" == */* ]]; then
      seg="${rest%%/*}"
      rest="${rest#*/}"
    else
      seg="$rest"
      rest=""
    fi
    if [[ -z "$seg" || "$seg" == "." ]]; then
      continue
    fi
    if [[ "$seg" == ".." ]]; then
      echo "Error: telemetry <run-dir> must not contain '..' path segments" >&2
      return 2
    fi
    norm_parts+=("$seg")
  done

  if [[ "${#norm_parts[@]}" -eq 0 ]]; then
    echo "Error: telemetry <run-dir> must not be '/'" >&2
    return 2
  fi

  if [[ "$(uname -s)" == "Darwin" ]] && [[ "${norm_parts[0]}" == "var" ]]; then
    var_link=$(readlink /var 2>/dev/null || true)
    if [[ "$var_link" == "private/var" ]]; then
      if [[ "${#norm_parts[@]}" -eq 1 ]]; then
        norm_parts=("private" "var")
      else
        norm_parts=("private" "var" "${norm_parts[@]:1}")
      fi
    fi
  fi

  ABS_RUN_DIR=""
  for seg in "${norm_parts[@]}"; do
    ABS_RUN_DIR="${ABS_RUN_DIR}/${seg}"
  done

  if [[ "$ABS_RUN_DIR" == "/" ]] || _is_forbidden_tmp_run_dir "$ABS_RUN_DIR"; then
    echo "Error: telemetry <run-dir> must not be '/' or under /tmp or /private/tmp" >&2
    return 2
  fi

  EXISTING_ANCHOR="/"
  cur=""
  for seg in "${norm_parts[@]}"; do
    cur="${cur}/${seg}"
    if [[ -L "$cur" ]]; then
      echo "Error: telemetry <run-dir> must not traverse or target symlink: $cur" >&2
      return 2
    fi
    if [[ -e "$cur" ]]; then
      if [[ ! -d "$cur" ]]; then
        echo "Error: telemetry <run-dir> path component is not a directory: $cur" >&2
        return 2
      fi
      EXISTING_ANCHOR="$cur"
    else
      break
    fi
  done

  if [[ "$EXISTING_ANCHOR" == "/" ]] || _is_forbidden_tmp_run_dir "$EXISTING_ANCHOR"; then
    echo "Error: telemetry <run-dir> anchor must not be '/', '/tmp', or '/private/tmp'" >&2
    return 2
  fi
  return 0
}

WITH_DOMAIN_REVIEW=0
HAS_TRIAGE_INPUT=0
TRIAGE_INPUT=""
HAS_ADOPTED_ROUTE=0
ADOPTED_ROUTE=""
POS_COUNT=0
POS1=""
POS2=""
POS3=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --with-domain-review)
      WITH_DOMAIN_REVIEW=1
      shift
      ;;
    --triage-input)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Error: --triage-input requires a non-empty file path" >&2
        exit 2
      fi
      TRIAGE_INPUT="$2"
      HAS_TRIAGE_INPUT=1
      shift 2
      ;;
    --triage-input=*)
      TRIAGE_INPUT="${1#--triage-input=}"
      if [[ -z "$TRIAGE_INPUT" ]]; then
        echo "Error: --triage-input requires a non-empty file path" >&2
        exit 2
      fi
      HAS_TRIAGE_INPUT=1
      shift
      ;;
    --adopted-route)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Error: --adopted-route requires a non-empty route (fast|standard|mcts)" >&2
        exit 2
      fi
      ADOPTED_ROUTE="$2"
      HAS_ADOPTED_ROUTE=1
      shift 2
      ;;
    --adopted-route=*)
      ADOPTED_ROUTE="${1#--adopted-route=}"
      if [[ -z "$ADOPTED_ROUTE" ]]; then
        echo "Error: --adopted-route requires a non-empty route (fast|standard|mcts)" >&2
        exit 2
      fi
      HAS_ADOPTED_ROUTE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      while [[ $# -gt 0 ]]; do
        POS_COUNT=$((POS_COUNT + 1))
        case "$POS_COUNT" in
          1) POS1="$1" ;;
          2) POS2="$1" ;;
          3) POS3="$1" ;;
          *)
            echo "Error: unexpected positional argument: $1" >&2
            usage
            exit 1
            ;;
        esac
        shift
      done
      ;;
    -*)
      echo "Error: unknown option: $1" >&2
      usage
      exit 1
      ;;
    *)
      POS_COUNT=$((POS_COUNT + 1))
      case "$POS_COUNT" in
        1) POS1="$1" ;;
        2) POS2="$1" ;;
        3) POS3="$1" ;;
        *)
          echo "Error: unexpected positional argument: $1" >&2
          usage
          exit 1
          ;;
      esac
      shift
      ;;
  esac
done

if [[ "$HAS_ADOPTED_ROUTE" -eq 1 && "$HAS_TRIAGE_INPUT" -eq 0 ]]; then
  echo "Error: --adopted-route requires --triage-input" >&2
  usage
  exit 2
fi

if [[ "$POS_COUNT" -lt 2 ]]; then
  usage
  exit 1
fi

RUN_DIR="$POS1"
TOPIC="$POS2"
TARGET_REPO="${POS3:-<target-repo-dir>}"

TARGET_RUN_DIR="$RUN_DIR"

if [[ "$HAS_TRIAGE_INPUT" -eq 1 ]]; then
  if [[ -z "$RUN_DIR" || -z "$TOPIC" ]]; then
    echo "Error: <run-dir> and <topic-slug> must not be empty" >&2
    exit 2
  fi

  ABS_RUN_DIR=""
  EXISTING_ANCHOR=""
  prep_rc=0
  _init_prepare_safe_run_dir "$RUN_DIR" || prep_rc=$?
  if [[ "$prep_rc" -ne 0 ]]; then
    exit "$prep_rc"
  fi

  SCRIPT_DIR=$(_init_resolve_script_dir "${BASH_SOURCE[0]}") || exit 2
  STATE_GATE="${SCRIPT_DIR}/l0-state-gate.py"
  if [[ ! -f "$STATE_GATE" ]]; then
    echo "Error: l0-state-gate.py not found at: $STATE_GATE" >&2
    exit 2
  fi

  COMMON_LIB="${SCRIPT_DIR}/../../../lib/workflow-common.sh"
  if [[ -f "$COMMON_LIB" ]]; then
    # shellcheck source=/dev/null
    source "$COMMON_LIB"
    py_bin=$(wf_python_bin) || exit 2
  else
    py_bin="python3"
  fi

  TELEMETRY_FILE="${ABS_RUN_DIR}/routing-telemetry.jsonl"

  rc=0
  if [[ "$HAS_ADOPTED_ROUTE" -eq 1 ]]; then
    PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B "$STATE_GATE" telemetry record-triage \
      --input "$TRIAGE_INPUT" \
      --adopted-route "$ADOPTED_ROUTE" \
      --task-id "$TOPIC" \
      --allowed-root "$EXISTING_ANCHOR" \
      --file "$TELEMETRY_FILE" || rc=$?
  else
    PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B "$STATE_GATE" telemetry record-triage \
      --input "$TRIAGE_INPUT" \
      --task-id "$TOPIC" \
      --allowed-root "$EXISTING_ANCHOR" \
      --file "$TELEMETRY_FILE" || rc=$?
  fi
  if [[ "$rc" -ne 0 ]]; then
    echo "Error: failed to record triage telemetry (exit $rc)" >&2
    exit "$rc"
  fi
  TARGET_RUN_DIR="$ABS_RUN_DIR"
fi

NOW="$(date '+%Y-%m-%d %H:%M:%S')"

if [[ "$HAS_TRIAGE_INPUT" -eq 0 ]]; then
  mkdir -p "$TARGET_RUN_DIR"
fi

if [[ ! -f "$TARGET_RUN_DIR/request.md" ]]; then
  cat > "$TARGET_RUN_DIR/request.md" <<EOF
# Request: ${TOPIC}

## 目標
- TODO

## 非目標（Out of Scope）
- TODO

## 邊界條件與限制
- TODO

## 可驗證驗收標準
- [ ] AC-1: TODO（驗證方式：\`<cmd>\`）

## 執行環境與流程備註
- 目標路徑：\`${TARGET_REPO}\`
- 任務類型：TODO
- 任務級別：TODO
- 是否套用 git-branch-workflow：是 / 否
EOF
  if [[ "$WITH_DOMAIN_REVIEW" -eq 1 ]]; then
    cat >> "$TARGET_RUN_DIR/request.md" <<'EOF'

## 領域隱性前提與盲點確認
- TODO（請於此補齊領域隱性前提與決策標記，或移除本區段若為簡單任務）
EOF
  fi
fi

if [[ ! -f "$TARGET_RUN_DIR/progress.md" ]]; then
  cat > "$TARGET_RUN_DIR/progress.md" <<EOF
# Progress: ${TOPIC}

- **Updated-At**: ${NOW}
- **Current-Orchestrator-Gen**: 1
- **Subagent-Dispatches-In-Gen**: 0
- **Status**: planning

## 里程碑狀態
| Milestone | 狀態 | 當前輪次 | Builder Tier | 審計報告 | 備註 |
|---|---|---|---|---|---|
EOF
fi

echo "Initialized teamwork run at: $RUN_DIR"
