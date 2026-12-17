#!/usr/bin/env bash
# Agent-agnostic planner entry point for teamwork-workflow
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
# shellcheck disable=SC1090
source "$I18N_LIB"

WORKDIR=""
REQUEST=""
CONTEXT=""
RESEARCH=""
OUTPUT=""
MODEL=""
AGENT=""
TIER=""
CONFIG=""
ISOLATION=""
RAG_DB=""
RAG_HARNESS_ROOT=""
INLINE_BUDGET="16384"
DRY_RUN=0

usage() {
  wf_msgln planner.usage.header
  printf '\n'
  wf_msgln planner.usage.desc
  printf '\n'
  wf_msgln planner.usage.options_title
  wf_msgln planner.usage.opt_workdir
  wf_msgln planner.usage.opt_request
  wf_msgln planner.usage.opt_output
  wf_msgln planner.usage.opt_context
  wf_msgln planner.usage.opt_research
  wf_msgln planner.usage.opt_inline_budget
  wf_msgln planner.usage.opt_model
  wf_msgln planner.usage.opt_agent
  wf_msgln planner.usage.opt_tier
  wf_msgln planner.usage.opt_config
  wf_msgln dispatch.usage.opt_isolation
  wf_msgln planner.usage.opt_rag_db
  wf_msgln planner.usage.opt_rag_harness_root
  wf_msgln planner.usage.opt_dry_run
  wf_msgln planner.usage.opt_help
  printf '\n'
  wf_msgln planner.usage.exit_codes_title
  wf_msgln planner.usage.exit_6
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
    --research)
      require_opt_val "$1" "$#" "${2:-}"
      RESEARCH="$2"
      shift 2
      ;;
    --inline-budget)
      require_opt_val "$1" "$#" "${2:-}"
      INLINE_BUDGET="$2"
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

if [ -z "$WORKDIR" ] || [ -z "$REQUEST" ] || [ -z "$OUTPUT" ]; then
  usage >&2
  exit 1
fi

WORKDIR=$(wf_norm_path "$WORKDIR")
REQUEST=$(wf_norm_path "$REQUEST")
if [ -n "$CONTEXT" ]; then
  CONTEXT=$(wf_norm_path "$CONTEXT")
fi
if [ -n "$RESEARCH" ]; then
  RESEARCH=$(wf_norm_path "$RESEARCH")
fi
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
if [ -n "$RESEARCH" ] && [ ! -f "$RESEARCH" ]; then
  printf 'Error: research synthesis file not found: %s\n' "$RESEARCH" >&2
  exit 1
fi
case "$INLINE_BUDGET" in
  ""|*[!0-9]*)
    printf 'Error: --inline-budget must be a non-negative integer (got "%s")\n' "$INLINE_BUDGET" >&2
    exit 1
    ;;
esac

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

abspath_phys() {
  local p="$1"
  local dir base prefix=""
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
REQUEST=$(abspath "$REQUEST")
if [ -n "$CONTEXT" ]; then
  CONTEXT=$(abspath "$CONTEXT")
fi
if [ -n "$RESEARCH" ]; then
  RESEARCH=$(abspath "$RESEARCH")
fi
OUTPUT=$(abspath "$OUTPUT")

if [ ! -x "$DISPATCH" ]; then
  printf 'Error: dispatcher not found or not executable: %s\n' "$DISPATCH" >&2
  exit 2
fi

DISPATCH_ARGS=(--role planner --workdir "$WORKDIR" --output "$OUTPUT")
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
  dispatch_out=$("$DISPATCH" "${DISPATCH_ARGS[@]}" --prompt-file "$REQUEST" --dry-run) || rc=$?
  if [ "$rc" -ne 0 ]; then
    exit "$rc"
  fi
  printf '[DRY-RUN] workdir: %s\n' "$WORKDIR"
  printf '[DRY-RUN] request: %s\n' "$REQUEST"
  if [ -n "$CONTEXT" ]; then
    printf '[DRY-RUN] context: %s\n' "$CONTEXT"
  fi
  if [ -n "$RESEARCH" ]; then
    printf '[DRY-RUN] research: %s\n' "$RESEARCH"
  fi
  printf '[DRY-RUN] inline-budget: %s\n' "$INLINE_BUDGET"
  printf '[DRY-RUN] output:  %s\n' "$OUTPUT"
  printf '%s\n' "$dispatch_out"
  exit 0
fi

count_lines() {
  LC_ALL=C awk 'END { print NR + 0 }' "$1"
}

count_bytes() {
  LC_ALL=C awk '{ b += length($0) + 1 } END { print b + 0 }' "$1"
}

INLINE_USED=0
append_inline_if_fits() {
  local label="$1"
  local fpath="$2"
  local flines="$3"
  local fbytes=0 next_used=0
  if [ "$INLINE_BUDGET" -le 0 ]; then
    return 0
  fi
  fbytes=$(count_bytes "$fpath")
  next_used=$((INLINE_USED + fbytes))
  if [ "$next_used" -le "$INLINE_BUDGET" ]; then
    INLINE_USED="$next_used"
    printf '\n--- BEGIN %s: %s (%s 行) ---\n' "$label" "$fpath" "$flines"
    cat "$fpath"
    printf '\n--- END %s ---\n' "$label"
  fi
}

write_planner_prompt() {
  local prompt_file="$1"
  local req_p ctx_p res_p req_lines ctx_lines res_lines ctx_line res_line
  req_p=$(abspath_phys "$REQUEST")
  ctx_p=""
  res_p=""
  req_lines=$(count_lines "$REQUEST")
  ctx_lines=0
  res_lines=0
  if [ -n "$CONTEXT" ]; then
    ctx_p=$(abspath_phys "$CONTEXT")
    ctx_lines=$(count_lines "$CONTEXT")
    ctx_line="- 專案現況盤點：${ctx_p} (${ctx_lines} 行)"
  else
    ctx_line="- 專案現況盤點：（無，請直接唯讀檢視目標目錄）"
  fi
  res_line=""
  if [ -n "$RESEARCH" ]; then
    res_p=$(abspath_phys "$RESEARCH")
    res_lines=$(count_lines "$RESEARCH")
    res_line="- 前置調研彙整報告（僅供客觀事實與方案選項參考，最終架構決策與里程碑定案請由 Planner 獨立裁定）：${res_p} (${res_lines} 行)"
  fi
  INLINE_USED=0
  {
    printf '%s\n' \
      "你是 Teamwork 工作流的資深技術架構師（Planner，嚴格唯讀）。" \
      "請閱讀以下檔案，並在目標工作目錄（${WORKDIR}）內唯讀查閱必要程式碼後，產出完整、可執行的里程碑規劃書（純 Markdown，不要加上多餘寒暄；檔案路徑皆附總行數，未內嵌者請依路徑分段讀完全文）：" \
      "" \
      "- 需求規格：${req_p} (${req_lines} 行)" \
      "${ctx_line}"
    if [ -n "$res_line" ]; then
      printf '%s\n' "${res_line}"
    fi
    printf '%s\n' \
      "" \
      "輸出必須嚴格包含以下固定章節標題（不可省略）：" \
      "## 規劃總覽" \
      "## 介面契約與共用規範" \
      "## 里程碑清單" \
      "## 平行工作軌與風險控管" \
      "" \
      '在「## 里程碑清單」中，每個里程碑必須使用 `### M1: <名稱>`、`### M2: <名稱>` 格式（若插隊半號如 `### M2.5: <名稱>` 亦同），並明確列出：' \
      "- **目標**" \
      "- **前置依賴**" \
      "- **子任務**（具體可執行的子任務條目／核對清單）" \
      "- **允許修改檔案**（互不重疊）" \
      "- **禁止修改檔案**" \
      '- **建議 Builder Tier**：`fast` | `default` | `high`' \
      "- **自動化驗收指令**（可重複執行的真實指令）" \
      "- **對應驗收標準**（對齊 request.md 的 AC 編號）" \
      "" \
      "嚴格規則：" \
      "- 只讀不寫，不得修改任何檔案或執行具副作用的指令。" \
      "- 驗收方式必須是自動化測試或檢查腳本，禁止人工目視確認。" \
      "- **高風險獨立切片**：涉及金流、權限控管、批次刪除／不可逆資料異動等高風險操作，必須獨立切分為專屬里程碑，不得夾帶於一般功能里程碑中。" \
      '- **半號插隊必補子任務**：任何半號插隊里程碑（如 `M2.5`）必先補齊子任務條目、檔案邊界與自動化驗收指令，不得未補齊即標記為進行中。' \
      "- **唯讀讀檔節制**：唯讀查閱目標目錄程式碼時，超過 300 行的檔案必須先 Grep 定位再局部讀取，單次讀取 ≤ 150 行，避免整檔傾倒消耗上下文。" \
      "- **需求常識缺漏回報（Need-Clarification，上限 1 輪）**：若規劃前或規劃中發現 request.md 缺少關鍵領域落地前提，請勿強拆里程碑，改輸出退回補問格式（與上述四標題里程碑規劃書擇一輸出）：首個非空行必須嚴格為 \`Need-Clarification: yes\`，後接 \`## 缺漏項\` 與 \`## 建議問題\`（依實際缺漏列 1–5 條，每條附「納入／列為非目標／略過」快速決策選項）；退回補問上限 1 輪。"

    append_inline_if_fits "REQUEST" "$req_p" "$req_lines"
    if [ -n "$CONTEXT" ]; then
      append_inline_if_fits "CONTEXT" "$ctx_p" "$ctx_lines"
    fi
    if [ -n "$RESEARCH" ]; then
      append_inline_if_fits "RESEARCH_SYNTHESIS" "$res_p" "$res_lines"
    fi
  } > "$prompt_file"
}

out_dir=$(dirname "$OUTPUT")
mkdir -p "$out_dir"
if ! PROMPT_FILE=$(mktemp "${out_dir}/.$(basename "$OUTPUT").prompt.XXXXXX"); then
  printf 'Error: failed to create temporary prompt file in %s\n' "$out_dir" >&2
  exit 1
fi
if ! write_planner_prompt "$PROMPT_FILE"; then
  rm -f "$PROMPT_FILE"
  exit 1
fi

first_nonempty_line() {
  LC_ALL=C awk '
    {
      sub(/\r$/, "")
      if ($0 ~ /[^[:space:]]/) {
        sub(/^[[:space:]]+/, "")
        sub(/[[:space:]]+$/, "")
        print $0
        exit 0
      }
    }
  ' "$1"
}

has_heading() {
  local heading="$1"
  local file="$2"
  LC_ALL=C awk -v h="$heading" '
    {
      sub(/\r$/, "")
      sub(/[[:space:]]+$/, "")
      if ($0 == h) { found = 1; exit 0 }
    }
    END { exit (found ? 0 : 1) }
  ' "$file"
}

rc=0
"$DISPATCH" "${DISPATCH_ARGS[@]}" --prompt-file "$PROMPT_FILE" || rc=$?

if [ "$rc" -eq 0 ]; then
  rm -f "$PROMPT_FILE"
  if [ -f "$OUTPUT" ] && [ "$(first_nonempty_line "$OUTPUT")" = "Need-Clarification: yes" ]; then
    if ! has_heading "## 缺漏項" "$OUTPUT" || ! has_heading "## 建議問題" "$OUTPUT"; then
      printf 'Error: Need-Clarification output missing required headings (## 缺漏項 / ## 建議問題): %s\n' "$OUTPUT" >&2
      exit 1
    fi
    printf 'Planner requested clarification (Need-Clarification: yes): %s\n' "$OUTPUT"
    exit 6
  fi
  bash "$CHECK_ARTIFACTS" milestones "$OUTPUT"
  printf 'Milestones plan generated and verified: %s\n' "$OUTPUT"
  exit 0
fi

if [ "$rc" -eq 5 ]; then
  printf '[HOST-SUBTASK] Planner prompt retained at: %s\n' "$PROMPT_FILE" >&2
  printf '[HOST-SUBTASK] Target milestones output: %s\n' "$OUTPUT" >&2
  printf '[HOST-SUBTASK] After host runs the independent readonly subtask and writes %s, verify with:\n' "$OUTPUT" >&2
  printf '  bash %s milestones %s\n' "$CHECK_ARTIFACTS" "$OUTPUT" >&2
  exit 5
fi

rm -f "$PROMPT_FILE"
exit "$rc"
