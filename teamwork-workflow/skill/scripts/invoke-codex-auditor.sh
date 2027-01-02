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
PROGRESS=""
HAS_ENFORCE_3C_GATE=0
HAS_NO_ENFORCE_3C_GATE=0
USER_AUTHORIZED=0
SLICE=""
REVIEW_PACK=""
PREV_AUDIT=""
DRY_RUN=0

usage() {
  printf '%s\n' \
    "Usage: invoke-codex-auditor.sh --mode <milestone|final> --workdir <dir> --request <request.md> --milestones <milestones.md> --output <audit.md> [--milestone M1 --round 1] [--confirm-round --confirm-scope <diff-range-or-file>] [--slice <slice.md>] [--review-pack <review-pack.md>] [--prev-audit <audit.md>] [--progress <progress.md>] [--enforce-3c-gate | --no-enforce-3c-gate] [--user-authorized] [--checklist <audit-checklist.md>] [--model <model>] [--dry-run]" >&2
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
    --slice)
      require_opt_val "$1" "$#" "${2:-}"
      SLICE="$2"
      shift 2
      ;;
    --review-pack)
      require_opt_val "$1" "$#" "${2:-}"
      REVIEW_PACK="$2"
      shift 2
      ;;
    --prev-audit)
      require_opt_val "$1" "$#" "${2:-}"
      PREV_AUDIT="$2"
      shift 2
      ;;
    --progress)
      require_opt_val "$1" "$#" "${2:-}"
      PROGRESS="$2"
      shift 2
      ;;
    --enforce-3c-gate)
      HAS_ENFORCE_3C_GATE=1
      shift
      ;;
    --no-enforce-3c-gate)
      HAS_NO_ENFORCE_3C_GATE=1
      shift
      ;;
    --user-authorized)
      USER_AUTHORIZED=1
      shift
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
if [ "$HAS_ENFORCE_3C_GATE" -eq 1 ] && [ "$HAS_NO_ENFORCE_3C_GATE" -eq 1 ]; then
  printf 'Error: --enforce-3c-gate and --no-enforce-3c-gate are mutually exclusive\n' >&2
  exit 1
fi
if [ "$HAS_ENFORCE_3C_GATE" -eq 1 ] && [ "$CONFIRM_ROUND" -ne 1 ]; then
  printf 'Error: --enforce-3c-gate requires --confirm-round\n' >&2
  exit 1
fi
if [ "$HAS_NO_ENFORCE_3C_GATE" -eq 1 ] && [ "$CONFIRM_ROUND" -ne 1 ]; then
  printf 'Error: --no-enforce-3c-gate requires --confirm-round\n' >&2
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
if [ -n "$SLICE" ] && [ ! -f "$SLICE" ]; then
  printf 'Error: slice file not found: %s\n' "$SLICE" >&2
  exit 1
fi
if [ -n "$REVIEW_PACK" ] && [ ! -f "$REVIEW_PACK" ]; then
  printf 'Error: review-pack file not found: %s\n' "$REVIEW_PACK" >&2
  exit 1
fi
if [ -n "$PREV_AUDIT" ] && [ ! -f "$PREV_AUDIT" ]; then
  printf 'Error: prev-audit file not found: %s\n' "$PREV_AUDIT" >&2
  exit 1
fi
if [ -n "$PROGRESS" ] && [ ! -f "$PROGRESS" ]; then
  printf 'Error: progress file not found: %s\n' "$PROGRESS" >&2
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
if [ -n "$SLICE" ]; then
  ARGS+=(--slice "$SLICE")
fi
if [ -n "$REVIEW_PACK" ]; then
  ARGS+=(--review-pack "$REVIEW_PACK")
fi
if [ -n "$PREV_AUDIT" ]; then
  ARGS+=(--prev-audit "$PREV_AUDIT")
fi
if [ -n "$PROGRESS" ]; then
  ARGS+=(--progress "$PROGRESS")
fi
if [ "$HAS_ENFORCE_3C_GATE" -eq 1 ]; then
  ARGS+=(--enforce-3c-gate)
fi
if [ "$HAS_NO_ENFORCE_3C_GATE" -eq 1 ]; then
  ARGS+=(--no-enforce-3c-gate)
fi
if [ "$USER_AUTHORIZED" -eq 1 ]; then
  ARGS+=(--user-authorized)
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
