#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <run-dir> <topic-slug> [target-repo-dir]" >&2
  exit 1
fi

RUN_DIR="$1"
TOPIC="$2"
TARGET_REPO="${3:-<target-repo-dir>}"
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
- 是否套用 git-branch-workflow：是 / 否
EOF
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
