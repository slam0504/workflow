#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

WORKDIR=""
REQUEST=""
CONTEXT=""
OUTPUT=""
MODEL="opus"
DRY_RUN=0

usage() {
  cat <<'EOF' >&2
Usage: invoke-claude-planner.sh --workdir <dir> --request <request.md> --output <milestones.md> [--context <context-map.md>] [--model <model>] [--dry-run]
EOF
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --workdir) WORKDIR="${2:-}"; shift 2 ;;
    --request) REQUEST="${2:-}"; shift 2 ;;
    --context) CONTEXT="${2:-}"; shift 2 ;;
    --output) OUTPUT="${2:-}"; shift 2 ;;
    --model) MODEL="${2:-}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

MODEL="${MODEL:-opus}"

[[ -n "$WORKDIR" && -n "$REQUEST" && -n "$OUTPUT" ]] || usage
[[ -d "$WORKDIR" ]] || { echo "Error: workdir not found: $WORKDIR" >&2; exit 1; }
[[ -f "$REQUEST" ]] || { echo "Error: request file not found: $REQUEST" >&2; exit 1; }
if [[ -n "$CONTEXT" && ! -f "$CONTEXT" ]]; then
  echo "Error: context file not found: $CONTEXT" >&2
  exit 1
fi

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
if [[ -n "$CONTEXT" ]]; then
  CONTEXT="$(abspath "$CONTEXT")"
fi
OUTPUT="$(abspath "$OUTPUT")"

CONTEXT_LINE=""
if [[ -n "$CONTEXT" ]]; then
  CONTEXT_LINE="- 專案現況盤點：${CONTEXT}"
else
  CONTEXT_LINE="- 專案現況盤點：（無，請直接唯讀檢視目標目錄）"
fi

PROMPT=$(cat <<EOF
你是 Teamwork 工作流的資深技術架構師（Planner，嚴格唯讀）。
請閱讀以下檔案，並在目標工作目錄（${WORKDIR}）內唯讀查閱必要程式碼後，產出完整、可執行的里程碑規劃書（純 Markdown，不要加上多餘寒暄）：

- 需求規格：${REQUEST}
${CONTEXT_LINE}

輸出必須嚴格包含以下固定章節標題（不可省略）：
## 規劃總覽
## 介面契約與共用規範
## 里程碑清單
## 平行工作軌與風險控管

在「## 里程碑清單」中，每個里程碑必須使用 \`### M1: <名稱>\`、\`### M2: <名稱>\` 格式（若插隊半號如 \`### M2.5: <名稱>\` 亦同），並明確列出：
- **目標**
- **前置依賴**
- **子任務**（具體可執行的子任務條目／核對清單）
- **允許修改檔案**（互不重疊）
- **禁止修改檔案**
- **建議 Builder Tier**：\`fast\` | \`default\` | \`high\`
- **自動化驗收指令**（可重複執行的真實指令）
- **對應驗收標準**（對齊 request.md 的 AC 編號）

嚴格規則：
- 只讀不寫，不得修改任何檔案或執行具副作用的指令。
- 驗收方式必須是自動化測試或檢查腳本，禁止人工目視確認。
- **高風險獨立切片**：涉及金流、權限控管、批次刪除／不可逆資料異動等高風險操作，必須獨立切分為專屬里程碑，不得夾帶於一般功能里程碑中。
- **半號插隊必補子任務**：任何半號插隊里程碑（如 \`M2.5\`）必先補齊子任務條目、檔案邊界與自動化驗收指令，不得未補齊即標記為進行中。
EOF
)

# 唯讀 session 預設只能讀 cwd；依據檔所在目錄需用 --add-dir 開放（去重）
ADD_DIRS=()
for f in "$REQUEST" "$CONTEXT"; do
  [[ -z "$f" ]] && continue
  d="$(dirname "$f")"
  [[ "$d" == "$WORKDIR" ]] && continue
  if [[ ${#ADD_DIRS[@]} -eq 0 ]] || [[ " ${ADD_DIRS[*]} " != *" $d "* ]]; then
    ADD_DIRS+=("$d")
  fi
done

CMD=(claude -p --permission-mode plan --tools "Read,Glob,Grep")
if [[ ${#ADD_DIRS[@]} -gt 0 ]]; then
  CMD+=(--add-dir "${ADD_DIRS[@]}")
fi
CMD+=(--output-format text --no-session-persistence --model "$MODEL")

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[DRY-RUN] workdir: $WORKDIR"
  echo "[DRY-RUN] request: $REQUEST"
  if [[ -n "$CONTEXT" ]]; then
    echo "[DRY-RUN] context: $CONTEXT"
  fi
  echo "[DRY-RUN] output:  $OUTPUT"
  printf '[DRY-RUN] command:'
  printf ' %q' "${CMD[@]}"
  printf ' <prompt>\n'
  exit 0
fi

command -v claude >/dev/null 2>&1 || { echo "Error: claude CLI not found in PATH" >&2; exit 1; }

mkdir -p "$(dirname "$OUTPUT")"
TMP_OUT="${OUTPUT}.tmp"
(
  cd "$WORKDIR"
  "${CMD[@]}" "$PROMPT" > "$TMP_OUT"
)

if [[ ! -s "$TMP_OUT" ]]; then
  rm -f "$TMP_OUT"
  echo "Error: claude produced empty output" >&2
  exit 1
fi

mv "$TMP_OUT" "$OUTPUT"
bash "$SCRIPT_DIR/check-artifacts.sh" milestones "$OUTPUT"
echo "Milestones plan generated and verified: $OUTPUT"
