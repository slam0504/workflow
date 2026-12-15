#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 [--with-domain-review] <run-dir> <topic-slug> [target-repo-dir]" >&2
}

WITH_DOMAIN_REVIEW=0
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

if [[ "$POS_COUNT" -lt 2 ]]; then
  usage
  exit 1
fi

RUN_DIR="$POS1"
TOPIC="$POS2"
TARGET_REPO="${POS3:-<target-repo-dir>}"
NOW="$(date '+%Y-%m-%d %H:%M:%S')"

mkdir -p "$RUN_DIR"

if [[ ! -f "$RUN_DIR/request.md" ]]; then
  cat > "$RUN_DIR/request.md" <<EOF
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
    cat >> "$RUN_DIR/request.md" <<'EOF'

## 領域隱性前提與盲點確認
- TODO（請於此補齊領域隱性前提與決策標記，或移除本區段若為簡單任務）
EOF
  fi
fi

if [[ ! -f "$RUN_DIR/progress.md" ]]; then
  cat > "$RUN_DIR/progress.md" <<EOF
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
