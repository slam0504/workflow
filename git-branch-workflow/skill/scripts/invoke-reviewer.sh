#!/usr/bin/env bash
# Agent-neutral 4.4 reviewer adapter for git-branch-workflow (Bash 3.2 compatible)
set -euo pipefail

_ir_script_dir() {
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

SCRIPT_DIR=$(_ir_script_dir "${BASH_SOURCE[0]}")
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/../../.." && pwd)
DISPATCH="${REPO_ROOT}/lib/wf-dispatch.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
I18N_LIB="${REPO_ROOT}/lib/i18n.sh"

if [ ! -x "$DISPATCH" ]; then
  printf 'Error: dispatcher not found or not executable: %s\n' "$DISPATCH" >&2
  exit 2
fi

# shellcheck disable=SC1090
source "$COMMON_LIB"
# shellcheck disable=SC1090
source "$I18N_LIB"

usage() {
  wf_msgln reviewer.usage.header
  printf '\n'
  wf_msgln reviewer.usage.desc
  printf '\n'
  wf_msgln reviewer.usage.options_title
  wf_msgln reviewer.usage.opt_workdir
  wf_msgln reviewer.usage.opt_base_sha
  wf_msgln reviewer.usage.opt_review_sha
  wf_msgln reviewer.usage.opt_diff_range
  wf_msgln reviewer.usage.opt_topic
  wf_msgln reviewer.usage.opt_phase
  wf_msgln reviewer.usage.opt_round
  wf_msgln reviewer.usage.opt_output
  wf_msgln reviewer.usage.opt_handoff
  wf_msgln reviewer.usage.opt_extra_instruction
  wf_msgln reviewer.usage.opt_agent
  wf_msgln reviewer.usage.opt_tier
  wf_msgln reviewer.usage.opt_model
  wf_msgln reviewer.usage.opt_config
  wf_msgln dispatch.usage.opt_isolation
  wf_msgln dispatch.usage.opt_rag_db
  wf_msgln dispatch.usage.opt_rag_harness_root
  wf_msgln reviewer.usage.opt_dry_run
  wf_msgln reviewer.usage.opt_help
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

ir_abspath() {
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
    prefix=$(ir_abspath "$dir")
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

WORKDIR=""
BASE_SHA=""
REVIEW_SHA=""
DIFF_RANGE=""
TOPIC=""
PHASE=""
ROUND=""
OUTPUT=""
HANDOFF=""
EXTRA_INSTRUCTION=""
AGENT_ARG=""
TIER=""
MODEL=""
CONFIG_ARG=""
ISOLATION=""
RAG_DB=""
RAG_HARNESS_ROOT=""
DRY_RUN=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --workdir)
      require_opt_val "$1" "$#" "${2:-}"
      WORKDIR="$2"
      shift 2
      ;;
    --base-sha)
      require_opt_val "$1" "$#" "${2:-}"
      BASE_SHA="$2"
      shift 2
      ;;
    --review-sha)
      require_opt_val "$1" "$#" "${2:-}"
      REVIEW_SHA="$2"
      shift 2
      ;;
    --diff-range)
      require_opt_val "$1" "$#" "${2:-}"
      DIFF_RANGE="$2"
      shift 2
      ;;
    --topic)
      require_opt_val "$1" "$#" "${2:-}"
      TOPIC="$2"
      shift 2
      ;;
    --phase)
      require_opt_val "$1" "$#" "${2:-}"
      PHASE="$2"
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
    --handoff)
      require_opt_val "$1" "$#" "${2:-}"
      HANDOFF="$2"
      shift 2
      ;;
    --extra-instruction)
      require_opt_val "$1" "$#" "${2:-}"
      EXTRA_INSTRUCTION="$2"
      shift 2
      ;;
    --agent)
      require_opt_val "$1" "$#" "${2:-}"
      AGENT_ARG="$2"
      shift 2
      ;;
    --tier)
      require_opt_val "$1" "$#" "${2:-}"
      TIER="$2"
      shift 2
      ;;
    --model)
      require_opt_val "$1" "$#" "${2:-}"
      MODEL="$2"
      shift 2
      ;;
    --config)
      require_opt_val "$1" "$#" "${2:-}"
      CONFIG_ARG="$2"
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
      printf 'Error: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ -n "$DIFF_RANGE" ]; then
  case "$DIFF_RANGE" in
    *...*)
      printf 'Error: --diff-range must use "<base>..<head>" (two dots): %s\n' "$DIFF_RANGE" >&2
      exit 1
      ;;
    *..*)
      range_base="${DIFF_RANGE%%..*}"
      range_head="${DIFF_RANGE#*..}"
      ;;
    *)
      printf 'Error: --diff-range must use "<base>..<head>": %s\n' "$DIFF_RANGE" >&2
      exit 1
      ;;
  esac
  if [ -z "$range_base" ] || [ -z "$range_head" ] || [ "${range_head#*..}" != "$range_head" ]; then
    printf 'Error: invalid --diff-range "%s"\n' "$DIFF_RANGE" >&2
    exit 1
  fi
  if [ -n "$BASE_SHA" ] && [ "$BASE_SHA" != "$range_base" ]; then
    printf 'Error: --base-sha ("%s") conflicts with --diff-range ("%s")\n' "$BASE_SHA" "$DIFF_RANGE" >&2
    exit 1
  fi
  if [ -n "$REVIEW_SHA" ] && [ "$REVIEW_SHA" != "$range_head" ]; then
    printf 'Error: --review-sha ("%s") conflicts with --diff-range ("%s")\n' "$REVIEW_SHA" "$DIFF_RANGE" >&2
    exit 1
  fi
  BASE_SHA="$range_base"
  REVIEW_SHA="$range_head"
fi

if [ -z "$WORKDIR" ] || [ -z "$BASE_SHA" ] || [ -z "$REVIEW_SHA" ] || [ -z "$TOPIC" ] || [ -z "$PHASE" ] || [ -z "$ROUND" ] || [ -z "$OUTPUT" ]; then
  usage >&2
  exit 1
fi

if [[ ! "$BASE_SHA" =~ ^[0-9a-f]{40}$ || ! "$REVIEW_SHA" =~ ^[0-9a-f]{40}$ ]]; then
  printf 'Error: base and review SHA must each be 40 lowercase hex digits\n' >&2
  exit 1
fi

WORKDIR=$(wf_norm_path "$WORKDIR")
OUTPUT=$(wf_norm_path "$OUTPUT")
if [ -n "$HANDOFF" ]; then
  HANDOFF=$(wf_norm_path "$HANDOFF")
fi
if [ -n "$CONFIG_ARG" ]; then
  CONFIG_ARG=$(wf_norm_path "$CONFIG_ARG")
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

if [ -n "$HANDOFF" ]; then
  if [ ! -f "$HANDOFF" ] || [ ! -r "$HANDOFF" ]; then
    printf 'Error: handoff file not found or not readable: %s\n' "$HANDOFF" >&2
    exit 1
  fi
  HANDOFF=$(ir_abspath "$HANDOFF")
fi

WORKDIR=$(cd -P "$WORKDIR" && pwd)
OUTPUT=$(ir_abspath "$OUTPUT")

build_review_prompt() {
  local handoff_line="（未提供）"
  if [ -n "$HANDOFF" ]; then
    handoff_line="$HANDOFF"
  fi

  printf '%s\n' \
    "你是 git-branch-workflow 的獨立審查者（Reviewer，嚴格唯讀）。" \
    "本次審查目標：${TOPIC}-${PHASE} 第 ${ROUND} 輪" \
    "目標工作目錄：${WORKDIR}" \
    "基準 SHA：${BASE_SHA}" \
    "受審 SHA：${REVIEW_SHA}" \
    "交接紀錄：${handoff_line}" \
    "規範依據：git-branch-workflow 草案第 4.4 節（${REPO_ROOT}/git-branch-workflow/git-branch-workflow-draft.md）" \
    ""

  if [ -n "$EXTRA_INSTRUCTION" ]; then
    printf '補充審查指示：%s\n\n' "$EXTRA_INSTRUCTION"
  fi

  printf '%s\n' \
    "請依草案第 4.4 節審查基準 SHA 至受審 SHA 的變更、完成條件與交接紀錄，並回覆完整審查紀錄，必須包含：" \
    "1. 各寫一行「基準 SHA：完整 SHA」與「受審 SHA：完整 SHA」，各限一次" \
    "2. 審查結論與問題清單（區分 [阻塞] 與 [建議]；每項須附 路徑:行號 或 \`命令\` exit 碼，無阻塞時省略阻塞標記）" \
    "3. 驗證結果（執行的測試／檢查項目與實測結果）" \
    "4. 未驗證項目與原因（因唯讀限制無法執行的指令須如實列出）" \
    "5. 試跑觀察（若有）" \
    "" \
    "嚴格規則：" \
    "- 嚴格唯讀：不得修改任何檔案，不得執行任何 git 寫入操作。" \
    "- 強制讀檔舉證與對抗查證：每項發現或通過結論必附具體「路徑:行號」或實測命令輸出；面對既有評語採「預設批評可能是錯的、不表決」實證查核。" \
    "- 雙層阻塞判定：第一層無條件硬阻塞（測試／驗證失敗、規格或完成條件未達、假測試／過度 mock／刪改既有測試、越界修改、未實作 stub、安全／權限／資料損毀缺陷）一律判需修正；第二層非驗證失敗類發現須同時符合重大三條件才列 [阻塞]，其餘歸 [建議]。若為確認輪 3C，僅審該輪修正 diff（仍受第一層硬阻塞約束）。" \
    "- 回覆的最後一行必須嚴格只寫「審查結論：通過」或「審查結論：需修正」（不要加標點、反引號或其他字元）。"
}

append_dispatch_opts() {
  if [ -n "$AGENT_ARG" ]; then
    DISPATCH_ARGS+=(--agent "$AGENT_ARG")
  fi
  if [ -n "$TIER" ]; then
    DISPATCH_ARGS+=(--tier "$TIER")
  fi
  if [ -n "$MODEL" ]; then
    DISPATCH_ARGS+=(--model "$MODEL")
  fi
  if [ -n "$CONFIG_ARG" ]; then
    DISPATCH_ARGS+=(--config "$CONFIG_ARG")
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
}

TMP_DRY_PROMPT=""
cleanup_tmp() {
  if [ -n "${TMP_DRY_PROMPT:-}" ] && [ -f "$TMP_DRY_PROMPT" ]; then
    rm -f "$TMP_DRY_PROMPT"
  fi
}

if [ "$DRY_RUN" -eq 1 ]; then
  trap cleanup_tmp EXIT
  tmp_base="${WORKFLOW_TEST_TMP:-${TMPDIR:-/tmp}}"
  TMP_DRY_PROMPT=$(mktemp "${tmp_base}/.tmp-invoke-reviewer.XXXXXX")
  build_review_prompt > "$TMP_DRY_PROMPT"

  DISPATCH_ARGS=(
    --role reviewer
    --workdir "$WORKDIR"
    --prompt-file "$TMP_DRY_PROMPT"
    --output "$OUTPUT"
    --dry-run
  )
  append_dispatch_opts

  dispatch_out=""
  rc=0
  dispatch_out=$("$DISPATCH" "${DISPATCH_ARGS[@]+"${DISPATCH_ARGS[@]}"}") || rc=$?
  if [ "$rc" -ne 0 ]; then
    exit "$rc"
  fi

  printf '[DRY-RUN] workdir: %s\n' "$WORKDIR"
  printf '[DRY-RUN] base-sha: %s\n' "$BASE_SHA"
  printf '[DRY-RUN] review-sha: %s\n' "$REVIEW_SHA"
  printf '[DRY-RUN] output: %s\n' "$OUTPUT"
  printf '%s\n' "$dispatch_out"
  exit 0
fi

OUT_DIR=$(dirname "$OUTPUT")
mkdir -p "$OUT_DIR"
PROMPT_FILE="${OUTPUT}.prompt.md"
if ! (set -C; : > "$PROMPT_FILE") 2>/dev/null; then
  PROMPT_FILE=$(mktemp "${OUTPUT}.prompt.XXXXXX")
fi
build_review_prompt > "$PROMPT_FILE"
CANDIDATE=""
trap 'rm -f "$CANDIDATE" "$PROMPT_FILE"' EXIT
if [ -d "$OUTPUT" ]; then
  printf 'Error: output is a directory: %s\n' "$OUTPUT" >&2
  exit 1
fi
CANDIDATE=$(mktemp "${OUTPUT}.pending.XXXXXX")
VERIFY=("${SCRIPT_DIR}/verify-trailers.sh" --review-response "$CANDIDATE"
        --expected-base-sha "$BASE_SHA" --expected-sha "$REVIEW_SHA")

DISPATCH_ARGS=(
  --role reviewer
  --workdir "$WORKDIR"
  --prompt-file "$PROMPT_FILE"
  --output "$CANDIDATE"
)
append_dispatch_opts

rc=0
"$DISPATCH" "${DISPATCH_ARGS[@]+"${DISPATCH_ARGS[@]}"}" || rc=$?

if [ "$rc" -eq 5 ]; then
  trap - EXIT
  printf '[HOST-SUBTASK] prompt-file: %s\n' "$PROMPT_FILE" >&2
  printf '[HOST-SUBTASK] output: %s\n' "$CANDIDATE" >&2
  printf 'Notice: 不可於同一對話自我審查；請開啟獨立唯讀子任務讀取上述 prompt-file 執行審查並寫入 output。\n' >&2
  printf 'Notice: 驗證本輪回覆後再發布，需修正時不可合併。\n' >&2
  printf ' %q' "${VERIFY[@]}" >&2
  printf ' && mv %q %q\n' "$CANDIDATE" "$OUTPUT" >&2
  exit 5
fi

if [ "$rc" -ne 0 ]; then
  exit "$rc"
fi

"${VERIFY[@]}"
VERDICT=$(awk '{ sub(/\r$/, "") } NF { line = $0 } END { print line }' "$CANDIDATE")
mv "$CANDIDATE" "$OUTPUT"
printf 'Review report verified: %s (%s)\n' "$OUTPUT" "$VERDICT"
