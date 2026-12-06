#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <request|milestones|handover|audit> <file-path>" >&2
  exit 1
fi

KIND="$1"
FILE="$2"

if [[ ! -s "$FILE" ]]; then
  echo "Error: artifact missing or empty: $FILE" >&2
  exit 1
fi

require_heading() {
  local heading="$1"
  if ! grep -Fq "$heading" "$FILE"; then
    echo "Error: missing required heading '$heading' in $FILE" >&2
    exit 1
  fi
}

case "$KIND" in
  request)
    require_heading "## 目標"
    require_heading "## 非目標"
    require_heading "## 邊界條件與限制"
    require_heading "## 可驗證驗收標準"
    ;;
  milestones)
    require_heading "## 規劃總覽"
    require_heading "## 介面契約與共用規範"
    require_heading "## 里程碑清單"
    require_heading "## 平行工作軌與風險控管"
    if ! grep -Eq '^### M[0-9]+:' "$FILE"; then
      echo "Error: milestones.md must contain at least one '### M<N>:' section" >&2
      exit 1
    fi
    ;;
  handover)
    require_heading "## 已完成里程碑與證據"
    require_heading "## 未完成里程碑"
    require_heading "## 當前工作樹與環境狀態"
    require_heading "## 已知地雷與決策紀錄"
    require_heading "## 下一步精確指令"
    ;;
  audit)
    LAST_LINE="$(awk 'NF { line = $0 } END { print line }' "$FILE" | tr -d '\r')"
    if [[ "$LAST_LINE" != "審計結論：通過" && "$LAST_LINE" != "審計結論：需修正" ]]; then
      echo "Error: audit report last non-empty line must be '審計結論：通過' or '審計結論：需修正', got: '$LAST_LINE'" >&2
      exit 1
    fi
    ;;
  *)
    echo "Error: unknown artifact kind: $KIND" >&2
    exit 1
    ;;
esac

echo "OK: $KIND artifact valid ($FILE)"
