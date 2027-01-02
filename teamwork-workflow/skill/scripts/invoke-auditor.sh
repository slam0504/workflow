#!/usr/bin/env bash
# Agent-agnostic auditor entry point for teamwork-workflow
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
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/../../.." && pwd)
DISPATCH="${REPO_ROOT}/lib/wf-dispatch.sh"
CHECK_ARTIFACTS="${SCRIPT_DIR}/check-artifacts.sh"
STATE_GATE="${SCRIPT_DIR}/l0-state-gate.py"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
I18N_LIB="${REPO_ROOT}/lib/i18n.sh"

# shellcheck disable=SC1090
source "$COMMON_LIB"
# shellcheck disable=SC1090
source "$I18N_LIB"

MODE=""
MILESTONE=""
ROUND=""
WORKDIR=""
REQUEST=""
MILESTONES=""
CHECKLIST="${SCRIPT_DIR}/../references/audit-checklist.md"
OUTPUT=""
MODEL=""
AGENT=""
TIER=""
CONFIG=""
ISOLATION=""
RAG_DB=""
RAG_HARNESS_ROOT=""
CONFIRM_ROUND=0
CONFIRM_SCOPE=""
PROGRESS=""
ENFORCE_3C_GATE=0
HAS_ENFORCE_3C_GATE=0
HAS_NO_ENFORCE_3C_GATE=0
USER_AUTHORIZED=0
SLICE=""
REVIEW_PACK=""
PREV_AUDIT=""
INLINE_BUDGET="8192"
HAS_INLINE_BUDGET_OPT=0
INLINE_BUDGET_CONFIGURED=0
HAS_CHECKLIST_OPT=0
DRY_RUN=0
FINALIZE_CANDIDATE=""

usage() {
  wf_msgln auditor.usage.header
  printf '\n'
  wf_msgln auditor.usage.desc
  printf '\n'
  wf_msgln auditor.usage.options_title
  wf_msgln auditor.usage.opt_mode
  wf_msgln auditor.usage.opt_workdir
  wf_msgln auditor.usage.opt_request
  wf_msgln auditor.usage.opt_milestones
  wf_msgln auditor.usage.opt_output
  wf_msgln auditor.usage.opt_finalize_candidate
  wf_msgln auditor.usage.opt_milestone
  wf_msgln auditor.usage.opt_round
  wf_msgln auditor.usage.opt_confirm_round
  wf_msgln auditor.usage.opt_confirm_scope
  printf '%s\n' \
    '  --progress <progress.md>            Optional progress.md for single non-skip audit-route check' \
    '  --enforce-3c-gate                   Enforce strict 4-condition 3C confirm-round gate' \
    '  --no-enforce-3c-gate                Explicitly bypass 3C confirm-round gate (testing/override only)' \
    '  --user-authorized                   Declare explicit user authorization for 3C confirm-round'
  wf_msgln auditor.usage.opt_checklist
  wf_msgln auditor.usage.opt_slice
  wf_msgln auditor.usage.opt_review_pack
  wf_msgln auditor.usage.opt_prev_audit
  wf_msgln auditor.usage.opt_inline_budget
  wf_msgln auditor.usage.opt_model
  wf_msgln auditor.usage.opt_agent
  wf_msgln auditor.usage.opt_tier
  wf_msgln auditor.usage.opt_config
  wf_msgln dispatch.usage.opt_isolation
  wf_msgln auditor.usage.opt_rag_db
  wf_msgln auditor.usage.opt_rag_harness_root
  wf_msgln auditor.usage.opt_dry_run
  wf_msgln auditor.usage.opt_help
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
      HAS_CHECKLIST_OPT=1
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
    --inline-budget)
      require_opt_val "$1" "$#" "${2:-}"
      INLINE_BUDGET="$2"
      HAS_INLINE_BUDGET_OPT=1
      INLINE_BUDGET_CONFIGURED=1
      shift 2
      ;;
    --output)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT="$2"
      shift 2
      ;;
    --finalize-candidate)
      require_opt_val "$1" "$#" "${2:-}"
      FINALIZE_CANDIDATE="$2"
      shift 2
      ;;
    --model)
      require_opt_val "$1" "$#" "${2:-}"
      MODEL="$2"
      shift 2
      ;;
    --agent)
      require_opt_val "$1" "$#" "${2:-}"
      AGENT="$2"
      shift 2
      ;;
    --tier)
      require_opt_val "$1" "$#" "${2:-}"
      TIER="$2"
      shift 2
      ;;
    --config)
      require_opt_val "$1" "$#" "${2:-}"
      CONFIG="$2"
      shift 2
      ;;
    --isolation)
      require_opt_val "$1" "$#" "${2:-}"
      ISOLATION="$2"
      shift 2
      ;;
    --rag-db)
      require_opt_val "$1" "$#" "${2:-}"
      RAG_DB="$2"
      shift 2
      ;;
    --rag-harness-root)
      require_opt_val "$1" "$#" "${2:-}"
      RAG_HARNESS_ROOT="$2"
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
      exit 0
      ;;
    *)
      printf 'Unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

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
  case "$p" in
    /*) ;;
    *) p="${PWD}/${p}" ;;
  esac
  dir=$(dirname "$p")
  base=$(basename "$p")
  if [ -d "$dir" ]; then
    prefix=$(cd "$dir" && pwd)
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

finalize_auditor_candidate() {
  local cand="$1"
  local out="$2"
  local verdict=""

  if ! bash "$CHECK_ARTIFACTS" audit "$cand"; then
    if ! mv -f "$cand" "${out}.rejected"; then
      printf 'Error: audit report validation failed and failed to save rejected candidate to: %s (retained at: %s)\n' "${out}.rejected" "$cand" >&2
      return 1
    fi
    printf 'Error: audit report validation failed; rejected candidate saved to: %s\n' "${out}.rejected" >&2
    return 1
  fi
  verdict=$(awk '{ sub(/\r$/, "") } NF { line = $0 } END { print line }' "$cand")
  if [ "$cand" != "$out" ]; then
    if ! mv -f "$cand" "$out"; then
      printf 'Error: failed to publish audit report to: %s (candidate retained at: %s)\n' "$out" "$cand" >&2
      return 1
    fi
  fi
  printf 'Audit report verified: %s (%s)\n' "$out" "$verdict"
  return 0
}

check_hard_stop_paths() {
  local hard_stop_script="${SCRIPT_DIR}/hard-stop.sh"
  local _hs_path="" _hs_dir="" _seen="" _already=0 _hs_rc=0
  local _seen_dirs=()
  for _hs_path in "$@"; do
    if [ -z "$_hs_path" ]; then
      continue
    fi
    _hs_dir=$(dirname "$_hs_path")
    _already=0
    if [ "${#_seen_dirs[@]}" -gt 0 ]; then
      for _seen in "${_seen_dirs[@]}"; do
        if [ "$_seen" = "$_hs_dir" ]; then
          _already=1
          break
        fi
      done
    fi
    if [ "$_already" -eq 1 ]; then
      continue
    fi
    _seen_dirs+=("$_hs_dir")
    if [ -e "${_hs_dir}/hard-stop.json" ] || [ -L "${_hs_dir}/hard-stop.json" ]; then
      if [ ! -f "$hard_stop_script" ]; then
        printf 'Error: hard-stop guard script not found: %s\n' "$hard_stop_script" >&2
        exit 1
      fi
      _hs_rc=0
      /bin/bash "$hard_stop_script" --guard --run-dir "$_hs_dir" >/dev/null || _hs_rc=$?
      if [ "$_hs_rc" -ne 0 ]; then
        printf 'Error: auditor dispatch blocked by hard-stop guard (run-dir: %s, exit=%s)\n' "$_hs_dir" "$_hs_rc" >&2
        exit 1
      fi
    fi
  done
}

if [ -n "$FINALIZE_CANDIDATE" ]; then
  if [ "$DRY_RUN" -eq 1 ]; then
    printf 'Error: --dry-run is not supported with --finalize-candidate\n' >&2
    exit 1
  fi
  if [ -z "$OUTPUT" ]; then
    printf 'Error: --output is required with --finalize-candidate\n' >&2
    exit 1
  fi
  FINALIZE_CANDIDATE=$(abspath "$FINALIZE_CANDIDATE")
  OUTPUT=$(abspath "$OUTPUT")
  check_hard_stop_paths "$FINALIZE_CANDIDATE" "$OUTPUT"
  if [ ! -f "$FINALIZE_CANDIDATE" ]; then
    printf 'Error: candidate file not found: %s\n' "$FINALIZE_CANDIDATE" >&2
    exit 1
  fi
  if [ -d "$OUTPUT" ]; then
    printf 'Error: output is a directory: %s\n' "$OUTPUT" >&2
    exit 1
  fi
  if ! mkdir -p "$(dirname "$OUTPUT")"; then
    printf 'Error: failed to create output directory: %s\n' "$(dirname "$OUTPUT")" >&2
    exit 1
  fi
  fin_rc=0
  finalize_auditor_candidate "$FINALIZE_CANDIDATE" "$OUTPUT" || fin_rc=$?
  exit "$fin_rc"
fi

if [ "$MODE" != "plan" ] && [ "$MODE" != "milestone" ] && [ "$MODE" != "final" ]; then
  usage >&2
  exit 1
fi
if [ -z "$WORKDIR" ] || [ -z "$REQUEST" ] || [ -z "$MILESTONES" ] || [ -z "$OUTPUT" ]; then
  usage >&2
  exit 1
fi
if [ "$MODE" = "plan" ] && [ -z "$REVIEW_PACK" ]; then
  printf 'Error: --review-pack is required for --mode plan\n' >&2
  exit 1
fi
if [ "$MODE" = "plan" ] && [ -n "$ROUND" ]; then
  case "$ROUND" in
    ""|0|0*|*[!0-9]*)
      printf 'Error: --round must be a positive integer (got "%s")\n' "$ROUND" >&2
      exit 1
      ;;
  esac
fi
if [ "$MODE" = "milestone" ] && { [ -z "$MILESTONE" ] || [ -z "$ROUND" ]; }; then
  printf 'Error: --milestone and --round are required for --mode milestone\n' >&2
  exit 1
fi
if [ "$MODE" = "milestone" ]; then
  case "$ROUND" in
    ""|0|0*|*[!0-9]*)
      printf 'Error: --round must be a positive integer (got "%s")\n' "$ROUND" >&2
      exit 1
      ;;
  esac
fi
if [ "$CONFIRM_ROUND" -eq 1 ] && [ "$MODE" != "milestone" ]; then
  printf 'Error: --confirm-round is only supported with --mode milestone\n' >&2
  exit 1
fi
if [ "$CONFIRM_ROUND" -eq 1 ] && [ "$ROUND" != "3" ]; then
  printf 'Error: --confirm-round requires --round 3 (got "%s")\n' "$ROUND" >&2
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
if [ "$CONFIRM_ROUND" -eq 1 ]; then
  if [ "$HAS_ENFORCE_3C_GATE" -eq 1 ]; then
    ENFORCE_3C_GATE=1
  elif [ "$HAS_NO_ENFORCE_3C_GATE" -eq 1 ]; then
    ENFORCE_3C_GATE=0
  elif [ "$DRY_RUN" -eq 0 ]; then
    ENFORCE_3C_GATE=1
  else
    ENFORCE_3C_GATE=0
  fi
fi

WORKDIR=$(wf_norm_path "$WORKDIR")
REQUEST=$(wf_norm_path "$REQUEST")
MILESTONES=$(wf_norm_path "$MILESTONES")
CHECKLIST=$(wf_norm_path "$CHECKLIST")
OUTPUT=$(wf_norm_path "$OUTPUT")
if [ -n "$CONFIG" ]; then
  CONFIG=$(wf_norm_path "$CONFIG")
fi
if [ -n "$RAG_DB" ]; then
  RAG_DB=$(wf_norm_path "$RAG_DB")
fi
if [ -n "$RAG_HARNESS_ROOT" ]; then
  RAG_HARNESS_ROOT=$(wf_norm_path "$RAG_HARNESS_ROOT")
fi
if [ -n "$SLICE" ]; then
  SLICE=$(wf_norm_path "$SLICE")
fi
if [ -n "$REVIEW_PACK" ]; then
  REVIEW_PACK=$(wf_norm_path "$REVIEW_PACK")
fi
if [ -n "$PREV_AUDIT" ]; then
  PREV_AUDIT=$(wf_norm_path "$PREV_AUDIT")
fi
if [ -n "$PROGRESS" ]; then
  PROGRESS=$(wf_norm_path "$PROGRESS")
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

abspath_phys() {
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
  case "$p" in
    /*) ;;
    *) p="${PWD}/${p}" ;;
  esac
  dir=$(dirname "$p")
  base=$(basename "$p")
  if [ -d "$dir" ]; then
    prefix=$(cd -P "$dir" && pwd)
  else
    prefix=$(abspath_phys "$dir")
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

WORKDIR=$(cd "$WORKDIR" && pwd)
WORKDIR_PHYS=$(cd -P "$WORKDIR" && pwd)
REQUEST=$(abspath "$REQUEST")
MILESTONES=$(abspath "$MILESTONES")
CHECKLIST=$(abspath "$CHECKLIST")
if [ -n "$SLICE" ]; then
  SLICE=$(abspath "$SLICE")
fi
if [ -n "$REVIEW_PACK" ]; then
  REVIEW_PACK=$(abspath "$REVIEW_PACK")
fi
if [ -n "$PREV_AUDIT" ]; then
  PREV_AUDIT=$(abspath "$PREV_AUDIT")
fi
if [ -n "$PROGRESS" ]; then
  PROGRESS=$(abspath "$PROGRESS")
fi
OUTPUT=$(abspath "$OUTPUT")
check_hard_stop_paths "$REVIEW_PACK" "$OUTPUT" "$PROGRESS" "$SLICE"

if [ "$HAS_INLINE_BUDGET_OPT" -eq 0 ]; then
  if [ -n "${WORKFLOW_INLINE_BUDGET:-}" ]; then
    INLINE_BUDGET="$WORKFLOW_INLINE_BUDGET"
    INLINE_BUDGET_CONFIGURED=1
  else
    _eff_cfg=""
    if [ -z "$CONFIG" ] && [ -z "${WORKFLOW_CONFIG:-}" ] && [ -z "${WORKFLOW_HOME:-}" ] && [ -f "${WORKDIR}/.workflow/roles.conf" ]; then
      _eff_cfg="${WORKDIR}/.workflow/roles.conf"
    else
      _eff_cfg=$(wf_config_path "$CONFIG")
    fi
    if [ -f "$_eff_cfg" ] && [ -r "$_eff_cfg" ]; then
      _cfg_ib=$(wf_cfg_get "$_eff_cfg" inline_budget 2>/dev/null || true)
      if [ -n "$_cfg_ib" ]; then
        INLINE_BUDGET="$_cfg_ib"
        INLINE_BUDGET_CONFIGURED=1
      fi
    fi
  fi
fi

case "$INLINE_BUDGET" in
  ""|*[!0-9]*)
    printf 'Error: --inline-budget must be a non-negative integer (got "%s")\n' "$INLINE_BUDGET" >&2
    exit 1
    ;;
esac

if [ "$MODE" = "milestone" ] && [ -n "$PROGRESS" ]; then
  if [ ! -f "$STATE_GATE" ]; then
    printf 'Error: state gate script not found: %s\n' "$STATE_GATE" >&2
    exit 1
  fi
  if ! GATE_PY=$(wf_python_bin); then
    exit 1
  fi
  gate_rc=0
  gate_out=$(PYTHONDONTWRITEBYTECODE=1 "$GATE_PY" -B "$STATE_GATE" audit-route --milestones "$MILESTONES" --progress "$PROGRESS") || gate_rc=$?
  if [ "$gate_rc" -ne 0 ]; then
    printf 'Error: audit-route gate failed for progress file: %s\n' "$PROGRESS" >&2
    exit 1
  fi
  gate_compact=${gate_out//[[:space:]]/}
  case "$gate_compact" in
    *'"audit_mode":"final"'*)
      printf 'Error: 全程僅剩 1 個非 skip 里程碑，請改用 --mode final（progress: %s）\n' "$PROGRESS" >&2
      exit 1
      ;;
    *'"audit_mode":"none"'*)
      printf 'Error: 全程無非 skip 里程碑，請改用 --mode final（progress: %s）\n' "$PROGRESS" >&2
      exit 1
      ;;
  esac
fi

if [ "$ENFORCE_3C_GATE" -eq 1 ]; then
  if [ ! -f "$STATE_GATE" ]; then
    printf 'Error: state gate script not found: %s\n' "$STATE_GATE" >&2
    exit 1
  fi
  if ! GATE_PY=$(wf_python_bin); then
    exit 1
  fi
  GATE_ARGS=(confirm-gate --round "$ROUND" --workdir "$WORKDIR")
  if [ -n "$CONFIRM_SCOPE" ]; then
    GATE_ARGS+=(--confirm-scope "$CONFIRM_SCOPE")
  fi
  if [ -n "$REVIEW_PACK" ]; then
    GATE_ARGS+=(--review-pack "$REVIEW_PACK")
  fi
  if [ -n "$PREV_AUDIT" ]; then
    GATE_ARGS+=(--prev-audit "$PREV_AUDIT")
  fi
  if [ "$USER_AUTHORIZED" -eq 1 ]; then
    GATE_ARGS+=(--user-authorized)
  fi
  cg_rc=0
  cg_out=$(PYTHONDONTWRITEBYTECODE=1 "$GATE_PY" -B "$STATE_GATE" "${GATE_ARGS[@]}") || cg_rc=$?
  if [ "$cg_rc" -ne 0 ]; then
    printf 'Error: 3C confirm-round gate rejected (exit %s)\n' "$cg_rc" >&2
    if [ -n "$cg_out" ]; then
      printf '%s\n' "$cg_out" >&2
    fi
    exit 1
  fi
fi

if [ ! -x "$DISPATCH" ]; then
  printf 'Error: dispatcher not found or not executable: %s\n' "$DISPATCH" >&2
  exit 2
fi

if [ "$CONFIRM_ROUND" -eq 1 ] && [ -z "$TIER" ] && [ -z "$MODEL" ]; then
  TIER="fast"
fi

DISPATCH_ARGS=(--role auditor --workdir "$WORKDIR")
if [ -n "$AGENT" ]; then
  DISPATCH_ARGS+=(--agent "$AGENT")
fi
if [ -n "$TIER" ]; then
  DISPATCH_ARGS+=(--tier "$TIER")
fi
if [ -n "$MODEL" ]; then
  DISPATCH_ARGS+=(--model "$MODEL")
fi
if [ -n "$CONFIG" ]; then
  DISPATCH_ARGS+=(--config "$CONFIG")
fi
if [ -n "$ISOLATION" ]; then
  DISPATCH_ARGS+=(--isolation "$ISOLATION")
fi
if [ -n "$RAG_DB" ]; then
  DISPATCH_ARGS+=(--rag-db "$RAG_DB")
fi
if [ -n "$RAG_HARNESS_ROOT" ]; then
  DISPATCH_ARGS+=(--rag-harness-root "$RAG_HARNESS_ROOT")
fi

if [ "$DRY_RUN" -eq 1 ]; then
  rc=0
  dispatch_out=$("$DISPATCH" "${DISPATCH_ARGS[@]}" --output "$OUTPUT" --prompt-file "$REQUEST" --dry-run) || rc=$?
  if [ "$rc" -ne 0 ]; then
    exit "$rc"
  fi
  printf '[DRY-RUN] mode:       %s\n' "$MODE"
  printf '[DRY-RUN] confirm-round: %s\n' "$CONFIRM_ROUND"
  if [ -n "$CONFIRM_SCOPE" ]; then
    printf '[DRY-RUN] confirm-scope: %s\n' "$CONFIRM_SCOPE"
  fi
  printf '[DRY-RUN] workdir:    %s\n' "$WORKDIR"
  printf '[DRY-RUN] request:    %s\n' "$REQUEST"
  printf '[DRY-RUN] milestones: %s\n' "$MILESTONES"
  printf '[DRY-RUN] checklist:  %s\n' "$CHECKLIST"
  if [ -n "$SLICE" ]; then
    printf '[DRY-RUN] slice:      %s\n' "$SLICE"
  fi
  if [ -n "$REVIEW_PACK" ]; then
    printf '[DRY-RUN] review-pack: %s\n' "$REVIEW_PACK"
  fi
  if [ -n "$PREV_AUDIT" ]; then
    printf '[DRY-RUN] prev-audit: %s\n' "$PREV_AUDIT"
  fi
  printf '[DRY-RUN] inline-budget: %s\n' "$INLINE_BUDGET"
  printf '[DRY-RUN] output:     %s\n' "$OUTPUT"
  printf '%s\n' "$dispatch_out"
  exit 0
fi

if [ "$MODE" = "plan" ]; then
  SCOPE_DESC="規劃與架構評估審計（Plan Audit，第 ${ROUND:-1} 輪）"
elif [ "$MODE" = "milestone" ]; then
  if [ "$CONFIRM_ROUND" -eq 1 ]; then
    SCOPE_DESC="里程碑 ${MILESTONE}（第 ${ROUND} 輪，確認輪 3C）Milestone Audit"
  else
    SCOPE_DESC="里程碑 ${MILESTONE}（第 ${ROUND} 輪）Milestone Audit"
  fi
else
  SCOPE_DESC="端到端 Final Success Audit（對應 request.md 全部驗收標準）"
fi

count_lines() {
  LC_ALL=C awk 'END { print NR + 0 }' "$1"
}

count_bytes() {
  LC_ALL=C awk '{ b += length($0) + 1 } END { print b + 0 }' "$1"
}

warn_external_if_outside() {
  local label="$1"
  local fpath="$2"
  local fbytes="$3"
  if [ "$WORKDIR_PHYS" = "/" ]; then
    return 0
  fi
  case "$fpath" in
    "$WORKDIR_PHYS"|"${WORKDIR_PHYS%/}/"*) return 0 ;;
    *)
      printf 'Warning: %s (%s, %s bytes) is outside --workdir (%s) and exceeded --inline-budget (%s); consider raising inline_budget or setting a common parent --workdir\n' \
        "$label" "$fpath" "$fbytes" "$WORKDIR_PHYS" "$INLINE_BUDGET" >&2
      ;;
  esac
}

INLINE_USED=0
append_inline_if_fits() {
  local label="$1"
  local fpath="$2"
  local flines="$3"
  local fbytes=0 next_used=0
  fbytes=$(count_bytes "$fpath")
  if [ "$INLINE_BUDGET" -le 0 ]; then
    warn_external_if_outside "$label" "$fpath" "$fbytes"
    return 0
  fi
  next_used=$((INLINE_USED + fbytes))
  if [ "$next_used" -le "$INLINE_BUDGET" ]; then
    INLINE_USED="$next_used"
    printf '\n--- BEGIN %s: %s (%s 行) ---\n' "$label" "$fpath" "$flines"
    cat "$fpath"
    printf '\n--- END %s ---\n' "$label"
  else
    warn_external_if_outside "$label" "$fpath" "$fbytes"
  fi
}

write_auditor_prompt() {
  local prompt_file="$1"
  local req_p ms_p chk_p slc_p rp_p prev_p
  local req_lines ms_lines chk_lines slice_lines rp_lines prev_lines
  local audit_intro
  req_p=$(abspath_phys "$REQUEST")
  ms_p=$(abspath_phys "$MILESTONES")
  chk_p=$(abspath_phys "$CHECKLIST")
  slc_p=""
  rp_p=""
  prev_p=""
  req_lines=$(count_lines "$REQUEST")
  ms_lines=$(count_lines "$MILESTONES")
  chk_lines=$(count_lines "$CHECKLIST")
  slice_lines=0
  rp_lines=0
  prev_lines=0
  if [ -n "$SLICE" ]; then
    slc_p=$(abspath_phys "$SLICE")
    slice_lines=$(count_lines "$SLICE")
  fi
  if [ -n "$REVIEW_PACK" ]; then
    rp_p=$(abspath_phys "$REVIEW_PACK")
    rp_lines=$(count_lines "$REVIEW_PACK")
  fi
  if [ -n "$PREV_AUDIT" ]; then
    prev_p=$(abspath_phys "$PREV_AUDIT")
    prev_lines=$(count_lines "$PREV_AUDIT")
  fi
  if [ "$MODE" = "plan" ]; then
    audit_intro="請閱讀下列依據後，對規劃文件進行純規劃／架構評估審計（檔案路徑皆附總行數，未內嵌者請依路徑分段讀完全文）："
  else
    audit_intro="請閱讀下列依據後，對目標工作目錄的程式碼、測試與執行結果進行獨立審計（檔案路徑皆附總行數，未內嵌者請依路徑分段讀完全文）："
  fi
  INLINE_USED=0
  {
    printf '%s\n' \
      "你是 Teamwork 工作流的獨立審計者（Auditor，嚴格唯讀）。" \
      "本次審計範圍：${SCOPE_DESC}" \
      "目標工作目錄：${WORKDIR}" \
      "" \
      "${audit_intro}" \
      "- 需求規格：${req_p} (${req_lines} 行)" \
      "- 里程碑規劃：${ms_p} (${ms_lines} 行)" \
      "- 反偷懶檢查清單：${chk_p} (${chk_lines} 行)"
    if [ -n "$SLICE" ]; then
      printf '%s\n' "- 里程碑切片：${slc_p} (${slice_lines} 行)"
    fi
    if [ -n "$REVIEW_PACK" ]; then
      printf '%s\n' "- 純事實審查包：${rp_p} (${rp_lines} 行)"
    fi
    if [ -n "$PREV_AUDIT" ]; then
      printf '%s\n' "- 前輪審計報告：${prev_p} (${prev_lines} 行)"
    fi
    printf '%s\n' \
      "" \
      "請依下列順序使用四個編號標題，逐節填寫內容（無則寫無），最後另列結論：" \
      "1. 審查範圍與依據" \
      "2. 驗收標準逐項核對（須附 路徑:行號 或「實測：\`命令\` exit 碼」）" \
      '3. 問題清單（清楚區分 [阻塞] 與 [建議]；每條 [阻塞] 必附 <檔案路徑>:<行號> 或「證據：`<命令>` exit <碼>」實測證據）' \
      "4. 未驗證項目與原因（若因唯讀沙盒限制無法執行某指令，如實列出，不得假裝已驗證）" \
      "" \
      "嚴格規則：" \
      "- 不得修改任何檔案或執行任何 git 寫入。" \
      "- 強制讀檔舉證與對抗查證（預設既有批評也可能是錯的、不表決），並依反偷懶檢查清單執行雙層阻塞判定。" \
      "" \
      "領域盲點檢查：" \
      "- 尊重已決策項目：已在 request.md 標示 [非目標]、[略過] 或「豁免：」的項目不得列為 [阻塞]。" \
      "- 未決策高風險盲點：若發現未決策且同時符合重大三條件（常走的路或高風險路徑／照做必壞或跳過使用者決定／錯了不報錯且後續關卡抓不到）的高風險領域盲點，可列為 [阻塞]（須附結構化證據）。" \
      "- 其餘領域常識盲點：未達重大三條件之領域盲點或落地提醒，一律標記 [領域提醒]（不要求證據格式，須上報使用者，避免靜默放行）。"
    if [ "$MODE" = "plan" ]; then
      printf '%s\n' \
        "" \
        "Plan Audit 規劃審計規則：" \
        "- 本次為純規劃與架構評估審計（Plan Audit），不檢查程式碼實作完成度（尚未開始程式碼實作，切勿以程式碼或測試尚未實作為由列為 [阻塞]）。" \
        "- 請交叉核對 request.md、milestones.md 與 review-pack.md 的驗收標準覆蓋、介面契約、檔案邊界及高風險獨立切片。" \
        "- 請依「重大三條件」與「領域盲點」規則判定規劃阻塞與 [領域提醒]，並核對因唯讀／沙盒限制無法驗證的外部路徑是否已於「未驗證項目與原因」誠實揭露。"
    fi
    if [ "$CONFIRM_ROUND" -eq 1 ]; then
      printf '%s\n' \
        "" \
        "確認輪 3C 規則：" \
        "- 本次為單次確認輪（3C），請僅審第 3 輪修正 diff；範圍外且非第一層硬阻塞之邊角發現一律歸 [建議]，不阻擋結論。" \
        "- 明確受審修正範圍（基準／diff／檔案）：${CONFIRM_SCOPE}" \
        "- 但若修正 diff 引入或仍存在任何第一層硬阻塞（測試／驗證失敗、規格或 AC 未達、假測試／mock 承重支／刪改既有測試、越界修改、未實作 stub、安全／權限／資料損毀），仍必判「審計結論：需修正」。"
    fi
    printf '%s\n' \
      "- 回覆的最後一行必須嚴格只寫「審計結論：通過」或「審計結論：需修正」（不要加標點、反引號或其他字元）。"

    if [ -n "$REVIEW_PACK" ]; then
      append_inline_if_fits "REVIEW-PACK" "$rp_p" "$rp_lines"
    fi
    if [ -n "$SLICE" ]; then
      append_inline_if_fits "SLICE" "$slc_p" "$slice_lines"
    fi
    if [ -n "$PREV_AUDIT" ]; then
      append_inline_if_fits "PREV-AUDIT" "$prev_p" "$prev_lines"
    fi
    append_inline_if_fits "REQUEST" "$req_p" "$req_lines"
    if [ -z "$SLICE" ]; then
      append_inline_if_fits "MILESTONES" "$ms_p" "$ms_lines"
    fi
    if [ "$INLINE_BUDGET_CONFIGURED" -eq 1 ] || [ "$HAS_CHECKLIST_OPT" -eq 1 ]; then
      append_inline_if_fits "CHECKLIST" "$chk_p" "$chk_lines"
    fi
  } > "$prompt_file"
}

out_dir=$(dirname "$OUTPUT")
mkdir -p "$out_dir"
if ! PROMPT_FILE=$(mktemp "${out_dir}/.$(basename "$OUTPUT").prompt.XXXXXX"); then
  printf 'Error: failed to create temporary prompt file in %s\n' "$out_dir" >&2
  exit 1
fi
if ! write_auditor_prompt "$PROMPT_FILE"; then
  rm -f "$PROMPT_FILE"
  exit 1
fi

CANDIDATE=""
trap 'rm -f "$CANDIDATE" "$PROMPT_FILE"' EXIT
if [ -d "$OUTPUT" ]; then
  printf 'Error: output is a directory: %s\n' "$OUTPUT" >&2
  exit 1
fi
CANDIDATE=$(mktemp "${OUTPUT}.pending.XXXXXX")
rc=0
"$DISPATCH" "${DISPATCH_ARGS[@]}" --output "$CANDIDATE" --prompt-file "$PROMPT_FILE" || rc=$?

if [ "$rc" -eq 0 ]; then
  fin_rc=0
  finalize_auditor_candidate "$CANDIDATE" "$OUTPUT" || fin_rc=$?
  CANDIDATE=""
  exit "$fin_rc"
fi

if [ "$rc" -eq 5 ]; then
  trap - EXIT
  printf '[HOST-SUBTASK] Auditor prompt retained at: %s\n' "$PROMPT_FILE" >&2
  printf '[HOST-SUBTASK] Target audit output: %s\n' "$CANDIDATE" >&2
  printf '[HOST-SUBTASK] Final audit output: %s\n' "$OUTPUT" >&2
  printf '[HOST-SUBTASK] After host runs the independent readonly subtask and writes %s, verify (via %s audit) and publish with:\n' "$CANDIDATE" "$CHECK_ARTIFACTS" >&2
  printf '  bash %q --finalize-candidate %q --output %q\n' "${SCRIPT_DIR}/invoke-auditor.sh" "$CANDIDATE" "$OUTPUT" >&2
  exit 5
fi

exit "$rc"
