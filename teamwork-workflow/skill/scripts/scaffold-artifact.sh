#!/usr/bin/env bash
# Generate structured teamwork-workflow artifact skeletons without reading full reference docs
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

export LC_ALL=C

KIND=""
OUTPUT=""
TOPIC="topic"
MILESTONE="M1"
GEN="1"
FORCE=0

usage() {
  printf '%s\n' \
    'Usage: scaffold-artifact.sh <handover|review-pack|skip|constraints> <output-file> [OPTIONS]' \
    '       scaffold-artifact.sh --type <kind> --output <file> [OPTIONS]' \
    '' \
    'Generate a valid artifact skeleton for handover, review-pack, skip, or constraints.' \
    '' \
    'Options:' \
    '  --type <kind>         Artifact kind: handover | review-pack | skip | constraints' \
    '  --output <file>       Target output file path' \
    '  --topic <slug>        Topic slug for constraints/handover headers (default: topic)' \
    '  --milestone <M<N>>    Milestone ID for review-pack/skip headers (default: M1)' \
    '  --gen <G>             Generation number for handover header (default: 1)' \
    '  --force               Overwrite existing output file' \
    '  -h, --help            Show this help message'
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
    --type)
      require_opt_val "$1" "$#" "${2:-}"
      KIND="$2"
      shift 2
      ;;
    --output)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT="$2"
      shift 2
      ;;
    --topic)
      require_opt_val "$1" "$#" "${2:-}"
      TOPIC="$2"
      shift 2
      ;;
    --milestone)
      require_opt_val "$1" "$#" "${2:-}"
      MILESTONE="$2"
      shift 2
      ;;
    --gen)
      require_opt_val "$1" "$#" "${2:-}"
      GEN="$2"
      shift 2
      ;;
    --force)
      FORCE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      printf 'Error: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
    *)
      if [ -z "$KIND" ]; then
        KIND="$1"
      elif [ -z "$OUTPUT" ]; then
        OUTPUT="$1"
      else
        printf 'Error: unexpected positional argument: %s\n' "$1" >&2
        usage >&2
        exit 1
      fi
      shift
      ;;
  esac
done

if [ -z "$KIND" ] || [ -z "$OUTPUT" ]; then
  printf 'Error: artifact type and output file are required\n' >&2
  usage >&2
  exit 1
fi

case "$KIND" in
  handover|review-pack|skip|constraints) ;;
  *)
    printf 'Error: invalid artifact type "%s" (expected handover|review-pack|skip|constraints)\n' "$KIND" >&2
    exit 1
    ;;
esac

case "$GEN" in
  ""|*[!0-9]*)
    printf 'Error: --gen must be a positive integer (got "%s")\n' "$GEN" >&2
    exit 1
    ;;
esac

if [ -d "$OUTPUT" ]; then
  printf 'Error: output path is a directory: %s\n' "$OUTPUT" >&2
  exit 1
fi

if [ -e "$OUTPUT" ] && [ "$FORCE" -ne 1 ]; then
  printf 'Error: output file already exists (use --force to overwrite): %s\n' "$OUTPUT" >&2
  exit 1
fi

OUT_DIR=$(dirname "$OUTPUT")
mkdir -p "$OUT_DIR"

TMP_OUT=""
cleanup() {
  rm -f "${TMP_OUT:-}"
}
trap cleanup EXIT

TMP_OUT=$(mktemp "${OUT_DIR}/.$(basename "$OUTPUT").tmp.XXXXXX") || exit 1

case "$KIND" in
  handover)
    NEXT_GEN=$((GEN + 1))
    printf '%s\n' \
      "# Handover: Generation ${GEN} -> ${NEXT_GEN}" \
      '' \
      '## 已完成里程碑與證據' \
      '- ...' \
      '' \
      '## 未完成里程碑' \
      '- ...' \
      '' \
      '## 當前工作樹與環境狀態' \
      '- Git 分支 / worktree：...' \
      '- 已知待清理暫存檔：無' \
      '' \
      '## 已知地雷與決策紀錄' \
      '- ...' \
      '' \
      '## 下一步精確指令' \
      '1. ...' > "$TMP_OUT"
    ;;
  review-pack)
    printf '%s\n' \
      "# Review Pack: ${MILESTONE}" \
      '' \
      '## 審查範圍' \
      "- 目標里程碑：${MILESTONE}" \
      '- 對應規格：`<run-dir>/request.md`、`<run-dir>/milestones.md`' \
      '' \
      '## 純事實清單' \
      '- 變更檔案與行數：...' \
      '- 已執行指令與原始結果：`<cmd>` -> exit `<code >`' \
      '- 已知未驗證或待確認項：無' \
      '' \
      '<''<''<審查包結束>>>' > "$TMP_OUT"
    ;;
  skip)
    printf '%s\n' \
      "# Audit Skip Record: ${MILESTONE}" \
      '' \
      '## 跳過理由' \
      '- 符合白名單項目：純文件' \
      '- 說明：...' \
      '' \
      '## 變更檔案清單' \
      '- `docs/notes.md`（待替換）' \
      '' \
      '## 自核證據' \
      '- 執行的機械檢查指令：`<cmd>` -> exit 0' > "$TMP_OUT"
    ;;
  constraints)
    printf '%s\n' \
      "# Constraints Cache: ${TOPIC}" \
      '' \
      '- [C-GLOBAL] (paths: `*`) <全域規則摘要> [source: rag#id]' \
      '- [C-MODULE] (paths: `path/to/file`) <模組路徑規則摘要> [ac:SRC_ID/REL_PATH]' > "$TMP_OUT"
    ;;
esac

mv "$TMP_OUT" "$OUTPUT"
TMP_OUT=""

printf 'Artifact skeleton written (%s): %s\n' "$KIND" "$OUTPUT"
