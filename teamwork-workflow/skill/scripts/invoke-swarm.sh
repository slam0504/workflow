#!/usr/bin/env bash
# Agent-agnostic bounded-parallel read-only research swarm dispatcher for teamwork-workflow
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
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
I18N_LIB="${REPO_ROOT}/lib/i18n.sh"

# shellcheck disable=SC1090
source "$COMMON_LIB"
if [ -f "$I18N_LIB" ]; then
  # shellcheck disable=SC1090
  source "$I18N_LIB"
fi

WORKDIR=""
TASKS_FILE=""
OUTPUT_DIR=""
OUTPUT=""
MAX_PARALLEL="3"
TIER="fast"
ROLE="planner"
AGENT=""
MODEL=""
CONFIG=""
ISOLATION=""
RAG_DB=""
RAG_HARNESS_ROOT=""
SYNTHESIZE_ONLY=0
DRY_RUN=0

usage() {
  wf_msgln swarm.usage.header
  printf '\n'
  wf_msgln swarm.usage.desc
  printf '\n'
  wf_msgln swarm.usage.options_title
  wf_msgln swarm.usage.opt_workdir
  wf_msgln swarm.usage.opt_tasks
  wf_msgln swarm.usage.opt_output_dir
  wf_msgln swarm.usage.opt_output
  wf_msgln swarm.usage.opt_max_parallel
  wf_msgln swarm.usage.opt_tier
  wf_msgln swarm.usage.opt_role
  wf_msgln swarm.usage.opt_agent
  wf_msgln swarm.usage.opt_model
  wf_msgln swarm.usage.opt_config
  wf_msgln dispatch.usage.opt_isolation
  wf_msgln swarm.usage.opt_rag_db
  wf_msgln swarm.usage.opt_rag_harness_root
  wf_msgln swarm.usage.opt_synthesize_only
  wf_msgln swarm.usage.opt_dry_run
  wf_msgln swarm.usage.opt_help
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

guardrail_reject_flag() {
  printf 'Error: guardrail violation: forbidden writable/continuation/override flag "%s" in readonly swarm\n' "$1" >&2
  exit 4
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --allow-write|--allow-write=*|--full-auto|--full-auto=*|--yolo|--yolo=*|\
    --dangerously-skip-permissions|--dangerously-skip-permissions=*|\
    --allow-dangerously-skip-permissions|--allow-dangerously-skip-permissions=*|\
    --dangerously-bypass-approvals-and-sandbox|--dangerously-bypass-approvals-and-sandbox=*|\
    --workspace-write|--workspace-write=*|--danger-full-access|--danger-full-access=*|\
    --approve-for-me|--approve-for-me=*|--trust|--trust=*|\
    --resume|--resume=*|--continue|--continue=*|-r|-r=*|-c|-c=*|\
    --session|--session=*|--session-id|--session-id=*|--fork-session|--fork-session=*|\
    --permission-mode|--permission-mode=*|--sandbox|--sandbox=*|-s|-s=*)
      guardrail_reject_flag "$1"
      ;;
    --workdir)
      require_opt_val "$1" "$#" "${2:-}"
      WORKDIR="$2"
      shift 2
      ;;
    --tasks)
      require_opt_val "$1" "$#" "${2:-}"
      TASKS_FILE="$2"
      shift 2
      ;;
    --output-dir)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT_DIR="$2"
      shift 2
      ;;
    --output)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT="$2"
      shift 2
      ;;
    --max-parallel)
      require_opt_val "$1" "$#" "${2:-}"
      MAX_PARALLEL="$2"
      shift 2
      ;;
    --tier)
      require_opt_val "$1" "$#" "${2:-}"
      TIER="$2"
      shift 2
      ;;
    --role)
      require_opt_val "$1" "$#" "${2:-}"
      ROLE="$2"
      shift 2
      ;;
    --agent)
      require_opt_val "$1" "$#" "${2:-}"
      AGENT="$2"
      shift 2
      ;;
    --model)
      require_opt_val "$1" "$#" "${2:-}"
      case "$2" in
        -*|*$'\n'*|*$'\r'*)
          printf 'Error: guardrail violation: --model value must not start with "-" or contain newline/CR (got "%s")\n' "$2" >&2
          exit 4
          ;;
      esac
      MODEL="$2"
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
    --synthesize-only)
      SYNTHESIZE_ONLY=1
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
      printf 'Error: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ -z "$WORKDIR" ] || [ -z "$TASKS_FILE" ] || [ -z "$OUTPUT_DIR" ]; then
  usage >&2
  exit 1
fi

if [ "$SYNTHESIZE_ONLY" -eq 1 ] && [ -z "$OUTPUT" ]; then
  printf 'Error: --output is required when --synthesize-only is set\n' >&2
  usage >&2
  exit 1
fi

case "$MAX_PARALLEL" in
  ""|*[!0-9]*)
    printf 'Error: --max-parallel must be a positive integer >= 1 (got "%s")\n' "$MAX_PARALLEL" >&2
    exit 1
    ;;
esac
if [ "$MAX_PARALLEL" -lt 1 ]; then
  printf 'Error: --max-parallel must be >= 1 (got "%s")\n' "$MAX_PARALLEL" >&2
  exit 1
fi

case "$TIER" in
  high|default|fast|lite) ;;
  *)
    printf 'Error: invalid --tier "%s" (expected high|default|fast|lite)\n' "$TIER" >&2
    exit 1
    ;;
esac

case "$ROLE" in
  planner|auditor|reviewer) ;;
  *)
    printf 'Error: invalid --role "%s" (expected planner|auditor|reviewer)\n' "$ROLE" >&2
    exit 1
    ;;
esac

WORKDIR=$(wf_norm_path "$WORKDIR")
TASKS_FILE=$(wf_norm_path "$TASKS_FILE")
OUTPUT_DIR=$(wf_norm_path "$OUTPUT_DIR")
if [ -n "$OUTPUT" ]; then
  OUTPUT=$(wf_norm_path "$OUTPUT")
fi
if [ -n "$CONFIG" ]; then
  CONFIG=$(wf_norm_path "$CONFIG")
fi
if [ -n "$RAG_DB" ]; then
  RAG_DB=$(wf_norm_path "$RAG_DB")
fi
if [ -n "$RAG_HARNESS_ROOT" ]; then
  RAG_HARNESS_ROOT=$(wf_norm_path "$RAG_HARNESS_ROOT")
fi

if [ ! -d "$WORKDIR" ]; then
  printf 'Error: workdir not found: %s\n' "$WORKDIR" >&2
  exit 1
fi
if [ ! -f "$TASKS_FILE" ] || [ ! -r "$TASKS_FILE" ]; then
  printf 'Error: tasks file not found or not readable: %s\n' "$TASKS_FILE" >&2
  exit 1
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

WORKDIR=$(cd "$WORKDIR" && pwd)
TASKS_FILE=$(abspath "$TASKS_FILE")
OUTPUT_DIR=$(abspath "$OUTPUT_DIR")
if [ -n "$OUTPUT" ]; then
  OUTPUT=$(abspath "$OUTPUT")
fi

trim_ws() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

is_json_tasks_file() {
  local f="$1"
  local first_ch=""
  case "$f" in
    *.json|*.JSON) return 0 ;;
  esac
  first_ch=$(LC_ALL=C awk '{
    for (i = 1; i <= length($0); i++) {
      c = substr($0, i, 1)
      if (c != " " && c != "\t" && c != "\r") {
        print c
        exit
      }
    }
  }' "$f")
  if [ "$first_ch" = "[" ] || [ "$first_ch" = "{" ]; then
    return 0
  fi
  return 1
}

parse_tasks_plaintext() {
  local f="$1"
  local raw="" line="" trimmed="" idx=0
  local rest="" pipe_count=0 c1="" c2="" c3="" tid="" tgoal="" tscope=""
  while IFS= read -r raw || [ -n "$raw" ]; do
    line="${raw%$'\r'}"
    trimmed=$(trim_ws "$line")
    case "$trimmed" in
      ""|\#*) continue ;;
    esac
    idx=$((idx + 1))

    pipe_count=0
    rest="$trimmed"
    while :; do
      case "$rest" in
        *\|*)
          pipe_count=$((pipe_count + 1))
          rest="${rest#*\|}"
          ;;
        *) break ;;
      esac
    done

    if [ "$pipe_count" -eq 0 ]; then
      tid=$(printf '%02d' "$idx")
      tgoal="$trimmed"
      tscope="全工作目錄（唯讀）"
    elif [ "$pipe_count" -eq 1 ]; then
      c1=$(trim_ws "${trimmed%%\|*}")
      c2=$(trim_ws "${trimmed#*\|}")
      tid=$(printf '%02d' "$idx")
      tgoal="$c1"
      tscope="$c2"
      if [ -z "$tscope" ]; then
        tscope="全工作目錄（唯讀）"
      fi
    elif [ "$pipe_count" -eq 2 ]; then
      c1=$(trim_ws "${trimmed%%\|*}")
      rest="${trimmed#*\|}"
      c2=$(trim_ws "${rest%%\|*}")
      c3=$(trim_ws "${rest#*\|}")
      tid="$c1"
      tgoal="$c2"
      tscope="$c3"
      if [ -z "$tscope" ]; then
        tscope="全工作目錄（唯讀）"
      fi
    else
      printf 'Error: invalid task line (too many "|" separators) at task %d: %s\n' "$idx" "$trimmed" >&2
      return 1
    fi

    if [ -z "$tid" ]; then
      printf 'Error: empty task ID at task %d\n' "$idx" >&2
      return 1
    fi
    if [ -z "$tgoal" ]; then
      printf 'Error: empty task goal for task "%s"\n' "$tid" >&2
      return 1
    fi
    tgoal="${tgoal//$'\t'/ }"
    tscope="${tscope//$'\t'/ }"
    printf '%s\t%s\t%s\n' "$tid" "$tgoal" "$tscope"
  done < "$f"
}

parse_tasks_json() {
  local f="$1"
  local py_bin=""
  py_bin=$(wf_python_bin) || return 1
  PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B -c '
import json, sys

path = sys.argv[1]
try:
    with open(path, "r", encoding="utf-8") as fh:
        data = json.load(fh)
except Exception as exc:
    sys.stderr.write(f"Error: failed to parse JSON tasks file {path}: {exc}\n")
    raise SystemExit(1)

if isinstance(data, dict):
    if "tasks" not in data or not isinstance(data["tasks"], list):
        sys.stderr.write("Error: JSON tasks object must contain a \"tasks\" array\n")
        raise SystemExit(1)
    items = data["tasks"]
elif isinstance(data, list):
    items = data
else:
    sys.stderr.write("Error: JSON tasks file must be an array or {\"tasks\": [...]}\n")
    raise SystemExit(1)

for idx, item in enumerate(items, start=1):
    if not isinstance(item, dict):
        sys.stderr.write(f"Error: JSON task #{idx} must be an object\n")
        raise SystemExit(1)
    if "id" in item and item["id"] is not None:
        raw_id = item["id"]
        if not isinstance(raw_id, str):
            sys.stderr.write(f"Error: JSON task #{idx} id must be a string\n")
            raise SystemExit(1)
        tid = raw_id.strip()
        if not tid:
            sys.stderr.write(f"Error: JSON task #{idx} has empty id\n")
            raise SystemExit(1)
    else:
        tid = f"{idx:02d}"

    raw_goal = None
    for k in ("goal", "title", "topic"):
        if item.get(k) is not None:
            raw_goal = item.get(k)
            break
    if not isinstance(raw_goal, str) or not raw_goal.strip():
        sys.stderr.write(f"Error: JSON task \"{tid}\" missing non-empty goal/title/topic\n")
        raise SystemExit(1)
    tgoal = raw_goal.strip()

    raw_scope = None
    for k in ("scope", "focus", "paths"):
        if item.get(k) is not None:
            raw_scope = item.get(k)
            break
    if raw_scope is None:
        tscope = "全工作目錄（唯讀）"
    elif isinstance(raw_scope, list):
        parts = []
        for p in raw_scope:
            if not isinstance(p, str):
                sys.stderr.write(f"Error: JSON task \"{tid}\" scope list entries must be strings\n")
                raise SystemExit(1)
            if p.strip():
                parts.append(p.strip())
        tscope = ", ".join(parts) if parts else "全工作目錄（唯讀）"
    elif isinstance(raw_scope, str):
        tscope = raw_scope.strip() or "全工作目錄（唯讀）"
    else:
        sys.stderr.write(f"Error: JSON task \"{tid}\" scope must be a string or list of strings\n")
        raise SystemExit(1)

    for fname, fval in (("id", tid), ("goal", tgoal), ("scope", tscope)):
        if "\n" in fval or "\r" in fval:
            sys.stderr.write(f"Error: JSON task \"{tid}\" field {fname} must not contain newlines\n")
            raise SystemExit(1)

    tgoal = tgoal.replace("\t", " ")
    tscope = tscope.replace("\t", " ")
    sys.stdout.write(f"{tid}\t{tgoal}\t{tscope}\n")
' "$f"
}

TASK_IDS=()
TASK_GOALS=()
TASK_SCOPES=()
TASK_OUTS=()

load_tasks() {
  local parsed_lines="" line="" tid="" rest="" tgoal="" tscope="" existing=""
  if is_json_tasks_file "$TASKS_FILE"; then
    if ! parsed_lines=$(parse_tasks_json "$TASKS_FILE"); then
      exit 1
    fi
  else
    if ! parsed_lines=$(parse_tasks_plaintext "$TASKS_FILE"); then
      exit 1
    fi
  fi

  while IFS= read -r line || [ -n "$line" ]; do
    [ -z "$line" ] && continue
    tid="${line%%$'\t'*}"
    rest="${line#*$'\t'}"
    tgoal="${rest%%$'\t'*}"
    tscope="${rest#*$'\t'}"

    case "$tid" in
      ""|*[!A-Za-z0-9_-]*)
        printf 'Error: invalid task ID "%s" (only [A-Za-z0-9_-] allowed)\n' "$tid" >&2
        exit 1
        ;;
    esac

    if [ "${#TASK_IDS[@]}" -gt 0 ]; then
      for existing in "${TASK_IDS[@]}"; do
        if [ "$existing" = "$tid" ]; then
          printf 'Error: duplicate task ID "%s"\n' "$tid" >&2
          exit 1
        fi
      done
    fi

    TASK_IDS+=("$tid")
    TASK_GOALS+=("$tgoal")
    TASK_SCOPES+=("$tscope")
    TASK_OUTS+=("${OUTPUT_DIR}/task-${tid}.md")
  done < <(printf '%s\n' "$parsed_lines")

  if [ "${#TASK_IDS[@]}" -eq 0 ]; then
    printf 'Error: no tasks found in %s\n' "$TASKS_FILE" >&2
    exit 1
  fi
}

load_tasks
N_TASKS="${#TASK_IDS[@]}"

# A task ID is only meaningful within one dispatch. Reserve a fresh directory
# before launching workers and publish its context only on success or handoff.
RUN_DIR="${OUTPUT_DIR}/.swarm-run"
run_context() {
  local i=0 head LC_ALL=C
  if git -C "$WORKDIR" rev-parse --git-dir >/dev/null 2>&1; then
    head=$(git -C "$WORKDIR" rev-parse --verify HEAD) || return 1
  else
    head=non-git
  fi
  printf '%q %s\n' "$WORKDIR" "$head"
  while [ "$i" -lt "$N_TASKS" ]; do
    printf '%q %q %q\n' "${TASK_IDS[$i]}" "${TASK_GOALS[$i]}" "${TASK_SCOPES[$i]}"
    i=$((i + 1))
  done
}

synthesize_reports() {
  local i=0 tid="" tgoal="" tscope="" task_out="" out_parent="" syn_tmp=""
  while [ "$i" -lt "$N_TASKS" ]; do
    tid="${TASK_IDS[$i]}"
    task_out="${TASK_OUTS[$i]}"
    if [ "$OUTPUT" = "$task_out" ] || [ "$OUTPUT" = "$RUN_DIR/context" ]; then
      printf 'Error: synthesis must not overwrite its own input: %s\n' "$OUTPUT" >&2
      exit 1
    fi
    if [ ! -f "$task_out" ] || [ -L "$task_out" ] || [ ! -s "$task_out" ]; then
      printf 'Error: missing or empty subreport for task "%s": %s\n' "$tid" "$task_out" >&2
      exit 1
    fi
    i=$((i + 1))
  done

  local context
  context=$(run_context) || exit 1
  if [ -L "$RUN_DIR" ] || [ -L "$RUN_DIR/context" ] || [ ! -f "$RUN_DIR/context" ] ||
     [ "$context" != "$(cat "$RUN_DIR/context")" ]; then
    printf 'Error: missing or stale swarm context (workdir, HEAD or tasks). Dispatch into a fresh --output-dir.\n' >&2
    exit 1
  fi

  out_parent=$(dirname "$OUTPUT")
  mkdir -p "$out_parent"
  if ! syn_tmp=$(mktemp "${out_parent}/.$(basename "$OUTPUT").tmp.XXXXXX"); then
    printf 'Error: failed to create temporary synthesis file in %s\n' "$out_parent" >&2
    exit 1
  fi

  {
    printf '%s\n' \
      "# Research Synthesis" \
      "" \
      "## 調研範圍與子任務清單" \
      "- 目標工作目錄：\`${WORKDIR}\`" \
      "- 任務清單來源：\`${TASKS_FILE}\`" \
      "- 子任務數量：${N_TASKS}"
    i=0
    while [ "$i" -lt "$N_TASKS" ]; do
      printf -- '- `%s`：%s（範圍：`%s`，子報告：`%s`）\n' \
        "${TASK_IDS[$i]}" "${TASK_GOALS[$i]}" "${TASK_SCOPES[$i]}" "${TASK_OUTS[$i]}"
      i=$((i + 1))
    done

    printf '\n%s\n' \
      "## 客觀事實與程式碼證據" \
      "> 以下彙整各唯讀探勘子任務回報之客觀觀察與程式碼證據；未經實證之細節不得腦補。"
    i=0
    while [ "$i" -lt "$N_TASKS" ]; do
      tid="${TASK_IDS[$i]}"
      tgoal="${TASK_GOALS[$i]}"
      tscope="${TASK_SCOPES[$i]}"
      task_out="${TASK_OUTS[$i]}"
      printf '\n### Task %s: %s\n' "$tid" "$tgoal"
      printf -- '- 探勘範圍：`%s`\n' "$tscope"
      printf -- '- 子報告來源：`%s`\n\n' "$task_out"
      cat "$task_out" || { rm -f "$syn_tmp"; exit 1; }
      printf '\n'
      i=$((i + 1))
    done

    printf '\n%s\n' \
      "## 技術方案比較與取捨" \
      "> 本節僅為客觀調研整理之比較對照起點，呈現各子題觀察到的現況與可行選項，不做最終架構選型或里程碑定案。"
    i=0
    while [ "$i" -lt "$N_TASKS" ]; do
      printf -- '- **Task %s**（%s）：涵蓋範圍 `%s`，方案選項與取捨觀察請對照上節客觀證據。\n' \
        "${TASK_IDS[$i]}" "${TASK_GOALS[$i]}" "${TASK_SCOPES[$i]}"
      i=$((i + 1))
    done

    printf '\n%s\n' \
      "## 未決風險與待 Planner 裁定事項" \
      "> 聲明：本報告僅供客觀事實與方案選項參考，最終架構決策、介面契約與里程碑定案須由獨立 Planner 裁定。" \
      "- 請獨立 Planner 逐項核對各子任務回報中之跨模組相依風險、驗證缺口與範圍邊界後，再產出 \`milestones.md\`。"
  } > "$syn_tmp" || {
    rm -f "$syn_tmp"
    exit 1
  }

  if ! bash "$CHECK_ARTIFACTS" research-synthesis "$syn_tmp"; then
    rm -f "$syn_tmp"
    exit 1
  fi
  mv "$syn_tmp" "$OUTPUT"
  printf 'Research synthesis generated and verified: %s\n' "$OUTPUT"
}

if [ "$SYNTHESIZE_ONLY" -eq 1 ]; then
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '[DRY-RUN] mode:         synthesize-only\n'
    printf '[DRY-RUN] workdir:      %s\n' "$WORKDIR"
    printf '[DRY-RUN] tasks:        %s\n' "$TASKS_FILE"
    printf '[DRY-RUN] task-count:   %s\n' "$N_TASKS"
    printf '[DRY-RUN] output-dir:   %s\n' "$OUTPUT_DIR"
    printf '[DRY-RUN] output:       %s\n' "$OUTPUT"
    i=0
    while [ "$i" -lt "$N_TASKS" ]; do
      printf '[DRY-RUN] task[%s]: goal=%s | scope=%s | subreport=%s\n' \
        "${TASK_IDS[$i]}" "${TASK_GOALS[$i]}" "${TASK_SCOPES[$i]}" "${TASK_OUTS[$i]}"
      i=$((i + 1))
    done
    exit 0
  fi
  synthesize_reports
  exit 0
fi

if [ ! -x "$DISPATCH" ]; then
  printf 'Error: dispatcher not found or not executable: %s\n' "$DISPATCH" >&2
  exit 2
fi

DISPATCH_ARGS=(--role "$ROLE" --workdir "$WORKDIR" --tier "$TIER")
if [ -n "$AGENT" ]; then
  DISPATCH_ARGS+=(--agent "$AGENT")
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
  DRY_DISPATCH_OUTS=()
  i=0
  while [ "$i" -lt "$N_TASKS" ]; do
    rc=0
    d_out=$("$DISPATCH" "${DISPATCH_ARGS[@]}" --prompt-file "$TASKS_FILE" --output "${TASK_OUTS[$i]}" --dry-run) || rc=$?
    if [ "$rc" -ne 0 ]; then
      exit "$rc"
    fi
    DRY_DISPATCH_OUTS+=("$d_out")
    i=$((i + 1))
  done
  printf '[DRY-RUN] workdir:      %s\n' "$WORKDIR"
  printf '[DRY-RUN] tasks:        %s\n' "$TASKS_FILE"
  printf '[DRY-RUN] task-count:   %s\n' "$N_TASKS"
  printf '[DRY-RUN] max-parallel: %s\n' "$MAX_PARALLEL"
  printf '[DRY-RUN] tier:         %s\n' "$TIER"
  printf '[DRY-RUN] role:         %s\n' "$ROLE"
  printf '[DRY-RUN] output-dir:   %s\n' "$OUTPUT_DIR"
  if [ -n "$OUTPUT" ]; then
    printf '[DRY-RUN] output:       %s\n' "$OUTPUT"
  fi
  i=0
  while [ "$i" -lt "$N_TASKS" ]; do
    printf '[DRY-RUN] task[%s]: goal=%s | scope=%s | output=%s\n' \
      "${TASK_IDS[$i]}" "${TASK_GOALS[$i]}" "${TASK_SCOPES[$i]}" "${TASK_OUTS[$i]}"
    printf '%s\n' "${DRY_DISPATCH_OUTS[$i]}"
    i=$((i + 1))
  done
  exit 0
fi

mkdir -p "$OUTPUT_DIR"
for task_out in "${TASK_OUTS[@]}"; do
  if [ -e "$task_out" ] || [ -L "$task_out" ]; then
    printf 'Error: existing task output %s. Use a fresh --output-dir.\n' "$task_out" >&2
    exit 1
  fi
done
INITIAL_CONTEXT=$(run_context)
if ! mkdir "$RUN_DIR"; then
  printf 'Error: cannot reserve swarm run. Use a fresh --output-dir.\n' >&2
  exit 1
fi
META_DIR=""
TASK_PFILES=()
TASK_OUT_LOGS=()
TASK_ERR_LOGS=()
TASK_DONE_FILES=()
TASK_RCS=()
RETAIN_HOST_PROMPTS=0

_swarm_cleanup() {
  # A failed launch with no context can be retried. Partial reports are
  # still protected by the pre-existing task output check.
  if [ ! -e "$RUN_DIR/context" ]; then
    rmdir "$RUN_DIR" 2>/dev/null || true
  fi
  local idx=0
  if [ -n "${META_DIR:-}" ] && [ -d "$META_DIR" ]; then
    rm -rf "$META_DIR"
  fi
  if [ "${RETAIN_HOST_PROMPTS:-0}" -ne 1 ] && [ "${#TASK_PFILES[@]}" -gt 0 ]; then
    while [ "$idx" -lt "${#TASK_PFILES[@]}" ]; do
      if [ -n "${TASK_PFILES[$idx]:-}" ]; then
        rm -f "${TASK_PFILES[$idx]}"
      fi
      idx=$((idx + 1))
    done
  fi
}
trap _swarm_cleanup EXIT
META_DIR=$(mktemp -d "${TMPDIR:-/tmp}/.wf-swarm-meta.XXXXXX")

write_subtask_prompt() {
  local pfile="$1"
  local tid="$2"
  local tgoal="$3"
  local tscope="$4"
  printf '%s\n' \
    "你是 Teamwork 工作流的唯讀平行探勘子任務執行者（Read-Only Research Subtask，嚴格唯讀）。" \
    "請針對以下指派範圍在目標工作目錄（${WORKDIR}）內進行客觀調研與程式碼查證，並輸出結構化 Markdown 子報告（不修改任何檔案、不執行具副作用指令、不做最終架構定案）：" \
    "" \
    "- 任務 ID：${tid}" \
    "- 調研目標：${tgoal}" \
    "- 調研範圍：${tscope}" \
    "- 建議輸出章節：" \
    "  - ## 調研範圍與檢查路徑" \
    "  - ## 客觀事實與程式碼證據（附檔案路徑與行號或實測命令）" \
    "  - ## 方案選項與取捨觀察（僅客觀比較，不作最終裁定）" \
    "  - ## 未決風險與待 Planner 裁定事項" \
    "" \
    "嚴格規則：" \
    "- 嚴格唯讀：禁止修改工作目錄內任何檔案或執行寫入操作。" \
    "- 僅陳述直接讀檔或唯讀指令觀察到的客觀事實，不得臆測未檢視內容。" \
    "- 最終架構決策與里程碑切分由獨立 Planner 統一裁定，本子報告僅提供客觀事實與方案選項參考。" \
    > "$pfile"
}

active_pids=()
active_idxs=()

reap_finished() {
  local new_pids=()
  local new_idxs=()
  local k=0 pid="" idx=0 rc=0 done_f=""
  if [ "${#active_pids[@]}" -eq 0 ]; then
    return 0
  fi
  while [ "$k" -lt "${#active_pids[@]}" ]; do
    pid="${active_pids[$k]}"
    idx="${active_idxs[$k]}"
    done_f="${TASK_DONE_FILES[$idx]}"
    if [ -f "$done_f" ] || ! kill -0 "$pid" 2>/dev/null; then
      rc=0
      wait "$pid" || rc=$?
      TASK_RCS[$idx]="$rc"
    else
      new_pids+=("$pid")
      new_idxs+=("$idx")
    fi
    k=$((k + 1))
  done
  active_pids=()
  active_idxs=()
  if [ "${#new_pids[@]}" -gt 0 ]; then
    active_pids=("${new_pids[@]}")
    active_idxs=("${new_idxs[@]}")
  fi
}

i=0
while [ "$i" -lt "$N_TASKS" ]; do
  while [ "${#active_pids[@]}" -ge "$MAX_PARALLEL" ]; do
    reap_finished
    if [ "${#active_pids[@]}" -ge "$MAX_PARALLEL" ]; then
      sleep 0.05
    fi
  done

  tid="${TASK_IDS[$i]}"
  tgoal="${TASK_GOALS[$i]}"
  tscope="${TASK_SCOPES[$i]}"
  task_out="${TASK_OUTS[$i]}"

  if ! pfile=$(mktemp "${OUTPUT_DIR}/.swarm-${tid}.prompt.XXXXXX"); then
    printf 'Error: failed to create temporary prompt file in %s\n' "$OUTPUT_DIR" >&2
    exit 1
  fi
  write_subtask_prompt "$pfile" "$tid" "$tgoal" "$tscope"

  out_log="${META_DIR}/task-${i}.out"
  err_log="${META_DIR}/task-${i}.err"
  done_file="${META_DIR}/task-${i}.done"

  TASK_PFILES+=("$pfile")
  TASK_OUT_LOGS+=("$out_log")
  TASK_ERR_LOGS+=("$err_log")
  TASK_DONE_FILES+=("$done_file")
  TASK_RCS+=("0")

  (
    sub_rc=0
    "$DISPATCH" "${DISPATCH_ARGS[@]}" --prompt-file "$pfile" --output "$task_out" || sub_rc=$?
    printf '%s\n' "$sub_rc" > "$done_file"
    exit "$sub_rc"
  ) > "$out_log" 2> "$err_log" &
  pid=$!
  active_pids+=("$pid")
  active_idxs+=("$i")
  i=$((i + 1))
done

while [ "${#active_pids[@]}" -gt 0 ]; do
  reap_finished
  if [ "${#active_pids[@]}" -gt 0 ]; then
    sleep 0.05
  fi
done

has_4=0
has_2=0
has_3=0
has_5=0
first_other=0
i=0
while [ "$i" -lt "$N_TASKS" ]; do
  rc="${TASK_RCS[$i]}"
  case "$rc" in
    0) ;;
    4) has_4=1 ;;
    2) has_2=1 ;;
    3) has_3=1 ;;
    5) has_5=1 ;;
    *)
      if [ "$first_other" -eq 0 ]; then
        first_other="$rc"
      fi
      ;;
  esac
  i=$((i + 1))
done

final_rc=0
if [ "$has_4" -eq 1 ]; then
  final_rc=4
elif [ "$has_2" -eq 1 ]; then
  final_rc=2
elif [ "$has_3" -eq 1 ]; then
  final_rc=3
elif [ "$first_other" -ne 0 ]; then
  final_rc="$first_other"
elif [ "$has_5" -eq 1 ]; then
  final_rc=5
fi

if [ "$final_rc" -eq 0 ] || [ "$final_rc" -eq 5 ]; then
  printf '%s\n' "$INITIAL_CONTEXT" > "$RUN_DIR/context"
fi
if [ "$final_rc" -eq 5 ]; then
  RETAIN_HOST_PROMPTS=1
fi

i=0
while [ "$i" -lt "$N_TASKS" ]; do
  rc="${TASK_RCS[$i]}"
  if [ "$final_rc" -ne 5 ] || [ "$rc" -ne 5 ]; then
    rm -f "${TASK_PFILES[$i]}"
  fi
  if [ -s "${TASK_OUT_LOGS[$i]}" ]; then
    cat "${TASK_OUT_LOGS[$i]}"
  fi
  if [ -s "${TASK_ERR_LOGS[$i]}" ]; then
    cat "${TASK_ERR_LOGS[$i]}" >&2
  fi
  if [ "$final_rc" -eq 5 ] && [ "$rc" -eq 5 ]; then
    printf '[HOST-SUBTASK] Swarm task %s target output: %s\n' "${TASK_IDS[$i]}" "${TASK_OUTS[$i]}" >&2
  fi
  i=$((i + 1))
done

if [ "$final_rc" -eq 5 ]; then
  printf '[HOST-SUBTASK] After host runs each independent readonly subtask and writes the target subreports, synthesize with:\n' >&2
  if [ -n "$OUTPUT" ]; then
    printf '  bash %s --workdir %s --tasks %s --output-dir %s --output %s --synthesize-only\n' \
      "$0" "$WORKDIR" "$TASKS_FILE" "$OUTPUT_DIR" "$OUTPUT" >&2
  else
    printf '  bash %s --workdir %s --tasks %s --output-dir %s --output <research-synthesis.md> --synthesize-only\n' \
      "$0" "$WORKDIR" "$TASKS_FILE" "$OUTPUT_DIR" >&2
  fi
  exit 5
fi

if [ "$final_rc" -ne 0 ]; then
  exit "$final_rc"
fi

if [ -n "$OUTPUT" ]; then
  synthesize_reports
else
  printf 'Swarm research completed (%d tasks, output-dir: %s)\n' "$N_TASKS" "$OUTPUT_DIR"
fi
exit 0
