#!/usr/bin/env bash
# Legacy fixed-agent wrapper around invoke-auditor.sh (--agent codex)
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
  cd "$(dirname "$target")" && pwd
}

SCRIPT_DIR=$(_wf_resolve_script_dir "${BASH_SOURCE[0]}")
AUDITOR_ENTRY="${SCRIPT_DIR}/invoke-auditor.sh"

MODE=""
MILESTONE=""
ROUND=""
WORKDIR=""
REQUEST=""
MILESTONES=""
CHECKLIST="${SCRIPT_DIR}/../references/audit-checklist.md"
OUTPUT=""
MODEL=""
CONFIRM_ROUND=0
CONFIRM_SCOPE=""
DRY_RUN=0

usage() {
  printf '%s\n' \
    "Usage: invoke-codex-auditor.sh --mode <milestone|final> --workdir <dir> --request <request.md> --milestones <milestones.md> --output <audit.md> [--milestone M1 --round 1] [--confirm-round --confirm-scope <diff-range-or-file>] [--checklist <audit-checklist.md>] [--model <model>] [--dry-run]" >&2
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
    --mode)
      require_opt_val "$1" "$#" "${2:-}"
      MODE="$2"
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
    --milestones)
      require_opt_val "$1" "$#" "${2:-}"
      MILESTONES="$2"
      shift 2
      ;;
    --checklist)
      require_opt_val "$1" "$#" "${2:-}"
      CHECKLIST="$2"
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
    --confirm-round)
      CONFIRM_ROUND=1
      shift
      ;;
    --confirm-scope)
      require_opt_val "$1" "$#" "${2:-}"
      CONFIRM_SCOPE="$2"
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

if [ "$MODE" != "milestone" ] && [ "$MODE" != "final" ]; then
  usage
fi
if [ -z "$WORKDIR" ] || [ -z "$REQUEST" ] || [ -z "$MILESTONES" ] || [ -z "$OUTPUT" ]; then
  usage
fi
if [ "$MODE" = "milestone" ] && { [ -z "$MILESTONE" ] || [ -z "$ROUND" ]; }; then
  printf 'Error: --milestone and --round are required for --mode milestone\n' >&2
  exit 1
fi
if [ "$CONFIRM_ROUND" -eq 1 ] && [ "$MODE" != "milestone" ]; then
  printf 'Error: --confirm-round is only supported with --mode milestone\n' >&2
  exit 1
fi
if [ "$CONFIRM_ROUND" -eq 1 ] && [ -z "$CONFIRM_SCOPE" ]; then
  printf 'Error: --confirm-round requires --confirm-scope <diff-range-or-file>\n' >&2
  exit 1
fi
if [ -n "$CONFIRM_SCOPE" ] && [ "$CONFIRM_ROUND" -ne 1 ]; then
  printf 'Error: --confirm-scope requires --confirm-round (with --mode milestone)\n' >&2
  exit 1
fi

if [ ! -d "$WORKDIR" ]; then
  printf 'Error: workdir not found: %s\n' "$WORKDIR" >&2
  exit 1
fi
if [ ! -f "$REQUEST" ]; then
  printf 'Error: request file not found: %s\n' "$REQUEST" >&2
  exit 1
fi
if [ ! -f "$MILESTONES" ]; then
  printf 'Error: milestones file not found: %s\n' "$MILESTONES" >&2
  exit 1
fi
if [ ! -f "$CHECKLIST" ]; then
  printf 'Error: checklist file not found: %s\n' "$CHECKLIST" >&2
  exit 1
fi

if [ ! -f "$AUDITOR_ENTRY" ]; then
  printf 'Error: auditor entry script not found: %s\n' "$AUDITOR_ENTRY" >&2
  exit 2
fi

ARGS=(--agent codex --mode "$MODE" --workdir "$WORKDIR" --request "$REQUEST" --milestones "$MILESTONES" --output "$OUTPUT")
if [ -n "$MILESTONE" ]; then
  ARGS+=(--milestone "$MILESTONE")
fi
if [ -n "$ROUND" ]; then
  ARGS+=(--round "$ROUND")
fi
ARGS+=(--checklist "$CHECKLIST")
if [ -n "$MODEL" ]; then
  ARGS+=(--model "$MODEL")
fi
if [ "$CONFIRM_ROUND" -eq 1 ]; then
  ARGS+=(--confirm-round)
fi
if [ -n "$CONFIRM_SCOPE" ]; then
  ARGS+=(--confirm-scope "$CONFIRM_SCOPE")
fi
if [ "$DRY_RUN" -eq 1 ]; then
  ARGS+=(--dry-run)
  rc=0
  dry_out=$(bash "$AUDITOR_ENTRY" ${ARGS[@]+"${ARGS[@]}"}) || rc=$?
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

exec bash "$AUDITOR_ENTRY" ${ARGS[@]+"${ARGS[@]}"}
