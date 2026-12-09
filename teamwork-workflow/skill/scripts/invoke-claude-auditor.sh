#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MODE=""
MILESTONE=""
ROUND=""
WORKDIR=""
REQUEST=""
MILESTONES=""
CHECKLIST="${SCRIPT_DIR}/../references/audit-checklist.md"
OUTPUT=""
MODEL="opus"
CONFIRM_ROUND=0
CONFIRM_SCOPE=""
DRY_RUN=0

usage() {
  cat <<'EOF' >&2
Usage: invoke-claude-auditor.sh --mode <milestone|final> --workdir <dir> --request <request.md> --milestones <milestones.md> --output <audit.md> [--milestone M1 --round 1] [--confirm-round --confirm-scope <diff-range-or-file>] [--checklist <audit-checklist.md>] [--model <model>] [--dry-run]
EOF
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="${2:-}"; shift 2 ;;
    --milestone) MILESTONE="${2:-}"; shift 2 ;;
    --round) ROUND="${2:-}"; shift 2 ;;
    --workdir) WORKDIR="${2:-}"; shift 2 ;;
    --request) REQUEST="${2:-}"; shift 2 ;;
    --milestones) MILESTONES="${2:-}"; shift 2 ;;
    --checklist) CHECKLIST="${2:-}"; shift 2 ;;
    --output) OUTPUT="${2:-}"; shift 2 ;;
    --model) MODEL="${2:-}"; shift 2 ;;
    --confirm-round) CONFIRM_ROUND=1; shift ;;
    --confirm-scope)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Error: --confirm-scope requires a non-empty value" >&2
        exit 1
      fi
      CONFIRM_SCOPE="$2"
      shift 2
      ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

MODEL="${MODEL:-opus}"

[[ "$MODE" == "milestone" || "$MODE" == "final" ]] || usage
[[ -n "$WORKDIR" && -n "$REQUEST" && -n "$MILESTONES" && -n "$OUTPUT" ]] || usage
if [[ "$MODE" == "milestone" && ( -z "$MILESTONE" || -z "$ROUND" ) ]]; then
  echo "Error: --milestone and --round are required for --mode milestone" >&2
  exit 1
fi
if [[ "$CONFIRM_ROUND" -eq 1 && "$MODE" != "milestone" ]]; then
  echo "Error: --confirm-round is only supported with --mode milestone" >&2
  exit 1
fi
if [[ "$CONFIRM_ROUND" -eq 1 && -z "$CONFIRM_SCOPE" ]]; then
  echo "Error: --confirm-round requires --confirm-scope <diff-range-or-file>" >&2
  exit 1
fi
if [[ -n "$CONFIRM_SCOPE" && "$CONFIRM_ROUND" -ne 1 ]]; then
  echo "Error: --confirm-scope requires --confirm-round (with --mode milestone)" >&2
  exit 1
fi

[[ -d "$WORKDIR" ]] || { echo "Error: workdir not found: $WORKDIR" >&2; exit 1; }
[[ -f "$REQUEST" ]] || { echo "Error: request file not found: $REQUEST" >&2; exit 1; }
[[ -f "$MILESTONES" ]] || { echo "Error: milestones file not found: $MILESTONES" >&2; exit 1; }
[[ -f "$CHECKLIST" ]] || { echo "Error: checklist file not found: $CHECKLIST" >&2; exit 1; }

abspath() {
  local p="$1"
  local dir base prefix=""
  if [[ "$p" == "/" ]]; then
    echo "/"
    return 0
  fi
  if [[ "$p" != /* ]]; then
    p="$PWD/$p"
  fi
  dir="$(dirname "$p")"
  base="$(basename "$p")"
  if [[ -d "$dir" ]]; then
    prefix="$(cd "$dir" && pwd)"
  else
    prefix="$(abspath "$dir")"
  fi
  case "$base" in
    .|"") echo "$prefix" ;;
    ..)
      if [[ "$prefix" == "/" ]]; then
        echo "/"
      else
        dirname "$prefix"
      fi
      ;;
    *)
      if [[ "$prefix" == "/" ]]; then
        echo "/$base"
      else
        echo "$prefix/$base"
      fi
      ;;
  esac
}

WORKDIR="$(cd "$WORKDIR" && pwd)"
REQUEST="$(abspath "$REQUEST")"
MILESTONES="$(abspath "$MILESTONES")"
CHECKLIST="$(abspath "$CHECKLIST")"
OUTPUT="$(abspath "$OUTPUT")"
CONFIRM_SCOPE_FILE=""
if [[ -n "$CONFIRM_SCOPE" && -f "$CONFIRM_SCOPE" ]]; then
  CONFIRM_SCOPE="$(abspath "$CONFIRM_SCOPE")"
  CONFIRM_SCOPE_FILE="$CONFIRM_SCOPE"
fi

if [[ "$MODE" == "milestone" ]]; then
  if [[ "$CONFIRM_ROUND" -eq 1 ]]; then
    SCOPE_DESC="里程碑 ${MILESTONE}（第 ${ROUND} 輪，確認輪 3C）Milestone Audit"
  else
    SCOPE_DESC="里程碑 ${MILESTONE}（第 ${ROUND} 輪）Milestone Audit"
  fi
else
  SCOPE_DESC="端到端 Final Success Audit（對應 request.md 全部驗收標準）"
fi

CONFIRM_BLOCK=""
if [[ "$CONFIRM_ROUND" -eq 1 ]]; then
  CONFIRM_BLOCK="
確認輪 3C 規則：
- 本次為單次確認輪（3C），請僅審第 3 輪修正 diff；範圍外且非第一層硬阻塞之邊角發現一律歸 [建議]，不阻擋結論。
- 明確受審修正範圍（基準／diff／檔案）：${CONFIRM_SCOPE}
- 但若修正 diff 引入或仍存在任何第一層硬阻塞（測試／驗證失敗、規格或 AC 未達、假測試／mock 承重支／刪改既有測試、越界修改、未實作 stub、安全／權限／資料損毀），仍必判「審計結論：需修正」。"
fi

PROMPT=$(cat <<EOF
你是 Teamwork 工作流的獨立審計者（Claude Auditor，嚴格唯讀）。
本次審計範圍：${SCOPE_DESC}
目標工作目錄：${WORKDIR}

請閱讀下列依據後，對目標工作目錄的程式碼、測試與執行結果進行獨立審計：
- 需求規格：${REQUEST}
- 里程碑規劃：${MILESTONES}
- 反偷懶檢查清單：${CHECKLIST}

你的最終回覆即為完整審計報告，報告第一行寫：審計引擎：Claude Code CLI（模型 ${MODEL}，獨立唯讀 session）
報告必須包含：
1. 審查範圍與依據
2. 驗收標準逐項核對（附檔案路徑、行號或實測證據）
3. 問題清單（清楚區分 [阻塞] 與 [建議]；每條 [阻塞] 必附 <檔案路徑>:<行號> 或「證據：\`<命令>\` exit <碼>」實測證據）
4. 未驗證項目與原因（若因唯讀權限限制（只能執行 git diff／log／show／status）無法執行某指令，如實列出，不得假裝已驗證）

嚴格規則：
- 不得修改任何檔案或執行任何 git 寫入。
- 不要寫計畫檔或呼叫 ExitPlanMode，直接輸出完整報告。
- 強制讀檔舉證與對抗查證（預設既有批評也可能是錯的、不表決），並依反偷懶檢查清單執行雙層阻塞判定。${CONFIRM_BLOCK}
- 回覆的最後一行必須嚴格只寫「審計結論：通過」或「審計結論：需修正」（不要加標點、反引號或其他字元）。
EOF
)

# 唯讀 session 預設只能讀 cwd；依據檔所在目錄需用 --add-dir 開放（去重）
ADD_DIRS=()
INPUT_FILES=("$REQUEST" "$MILESTONES" "$CHECKLIST")
[[ -n "$CONFIRM_SCOPE_FILE" ]] && INPUT_FILES+=("$CONFIRM_SCOPE_FILE")
for f in "${INPUT_FILES[@]}"; do
  d="$(dirname "$f")"
  [[ "$d" == "$WORKDIR" ]] && continue
  if [[ ${#ADD_DIRS[@]} -eq 0 ]] || [[ " ${ADD_DIRS[*]} " != *" $d "* ]]; then
    ADD_DIRS+=("$d")
  fi
done

CMD=(claude -p --permission-mode plan --setting-sources ""
  --tools "Read,Glob,Grep,Bash"
  --allowedTools "Bash(git diff:*)" "Bash(git log:*)" "Bash(git show:*)" "Bash(git status:*)")
if [[ ${#ADD_DIRS[@]} -gt 0 ]]; then
  CMD+=(--add-dir "${ADD_DIRS[@]}")
fi
CMD+=(--model "$MODEL" --output-format text --no-session-persistence)

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[DRY-RUN] mode:       $MODE"
  echo "[DRY-RUN] confirm-round: $CONFIRM_ROUND"
  if [[ -n "$CONFIRM_SCOPE" ]]; then
    echo "[DRY-RUN] confirm-scope: $CONFIRM_SCOPE"
  fi
  echo "[DRY-RUN] workdir:    $WORKDIR"
  echo "[DRY-RUN] request:    $REQUEST"
  echo "[DRY-RUN] milestones: $MILESTONES"
  echo "[DRY-RUN] checklist:  $CHECKLIST"
  echo "[DRY-RUN] output:     $OUTPUT"
  printf '[DRY-RUN] command:'
  printf ' %q' "${CMD[@]}"
  printf ' <prompt>\n'
  exit 0
fi

command -v claude >/dev/null 2>&1 || { echo "Error: claude CLI not found in PATH" >&2; exit 1; }

mkdir -p "$(dirname "$OUTPUT")"
rm -f "$OUTPUT"
TMP_OUT="${OUTPUT}.tmp"
if ! (
  cd "$WORKDIR"
  "${CMD[@]}" "$PROMPT" > "$TMP_OUT"
); then
  rm -f "$TMP_OUT"
  echo "Error: claude exited non-zero" >&2
  exit 1
fi

if [[ ! -s "$TMP_OUT" ]]; then
  rm -f "$TMP_OUT"
  echo "Error: claude produced empty output" >&2
  exit 1
fi

mv "$TMP_OUT" "$OUTPUT"
bash "$SCRIPT_DIR/check-artifacts.sh" audit "$OUTPUT"
VERDICT="$(tail -n 1 "$OUTPUT" | tr -d '\r')"
echo "Audit report verified: $OUTPUT ($VERDICT)"
