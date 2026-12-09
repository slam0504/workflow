#!/usr/bin/env bash
# Legacy fixed-agent wrapper around invoke-planner.sh (--agent claude)
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

_wf_resolve_script_dir() {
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

SCRIPT_DIR=$(_wf_resolve_script_dir "${BASH_SOURCE[0]}")
PLANNER_ENTRY="${SCRIPT_DIR}/invoke-planner.sh"

WORKDIR=""
REQUEST=""
CONTEXT=""
OUTPUT=""
MODEL=""
DRY_RUN=0

usage() {
  printf '%s\n' \
    "Usage: invoke-claude-planner.sh --workdir <dir> --request <request.md> --output <milestones.md> [--context <context-map.md>] [--model <model>] [--dry-run]" >&2
  exit 1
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

while [ "$#" -gt 0 ]; do
  case "$1" in
    --workdir)
      require_opt_val "$1" "$#" "${2:-}"
      WORKDIR="$2"
      shift 2
      ;;
    --request)
      require_opt_val "$1" "$#" "${2:-}"
      REQUEST="$2"
      shift 2
      ;;
    --context)
      require_opt_val "$1" "$#" "${2:-}"
      CONTEXT="$2"
      shift 2
      ;;
    --output)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT="$2"
      shift 2
      ;;
    --model)
      require_opt_val "$1" "$#" "${2:-}"
      MODEL="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      usage
      ;;
    *)
      printf 'Unknown option: %s\n' "$1" >&2
      usage
      ;;
  esac
done

if [ -z "$WORKDIR" ] || [ -z "$REQUEST" ] || [ -z "$OUTPUT" ]; then
  usage
fi

if [ ! -d "$WORKDIR" ]; then
  printf 'Error: workdir not found: %s\n' "$WORKDIR" >&2
  exit 1
fi
if [ ! -f "$REQUEST" ]; then
  printf 'Error: request file not found: %s\n' "$REQUEST" >&2
  exit 1
fi
if [ -n "$CONTEXT" ] && [ ! -f "$CONTEXT" ]; then
  printf 'Error: context file not found: %s\n' "$CONTEXT" >&2
  exit 1
fi

if [ ! -f "$PLANNER_ENTRY" ]; then
  printf 'Error: planner entry script not found: %s\n' "$PLANNER_ENTRY" >&2
  exit 2
fi

ARGS=(--agent claude --workdir "$WORKDIR" --request "$REQUEST" --output "$OUTPUT")
if [ -n "$CONTEXT" ]; then
  ARGS+=(--context "$CONTEXT")
fi
if [ -n "$MODEL" ]; then
  ARGS+=(--model "$MODEL")
fi
if [ "$DRY_RUN" -eq 1 ]; then
  ARGS+=(--dry-run)
  rc=0
  dry_out=$(bash "$PLANNER_ENTRY" ${ARGS[@]+"${ARGS[@]}"}) || rc=$?
  if [ "$rc" -ne 0 ]; then
    if [ -n "$dry_out" ]; then
      printf '%s\n' "$dry_out"
    fi
    exit "$rc"
  fi
  seen_workdir=0
  seen_output=0
  printf '%s\n' "$dry_out" | while IFS= read -r line; do
    case "$line" in
      '[DRY-RUN] agent: '*|'[DRY-RUN] isolation: '*|'[DRY-RUN] prompt-file: '*)
        continue
        ;;
      '[DRY-RUN] workdir: '*)
        if [ "$seen_workdir" -eq 1 ]; then
          continue
        fi
        seen_workdir=1
        printf '%s\n' "$line"
        ;;
      '[DRY-RUN] output: '*)
        if [ "$seen_output" -eq 1 ]; then
          continue
        fi
        seen_output=1
        printf '%s\n' "$line"
        ;;
      '[DRY-RUN] command: '*' -- <prompt>')
        printf '%s <prompt>\n' "${line% -- <prompt>}"
        ;;
      *)
        printf '%s\n' "$line"
        ;;
    esac
  done
  exit 0
fi

exec bash "$PLANNER_ENTRY" ${ARGS[@]+"${ARGS[@]}"}
