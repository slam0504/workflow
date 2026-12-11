#!/usr/bin/env bash
set -euo pipefail

PROGRESS_FILE=""
MAX_MINUTES=20
ALERT_ONLY=0

usage() {
  echo "Usage: $0 <progress.md> [--max-minutes <N>] [--alert-only]" >&2
  exit 1
}

PARSE_OPTS=1
while [[ $# -gt 0 ]]; do
  if [[ "$PARSE_OPTS" -eq 1 ]]; then
    case "$1" in
      --max-minutes)
        if [[ $# -lt 2 ]]; then
          echo "Error: --max-minutes requires a value" >&2
          usage
        fi
        MAX_MINUTES="$2"
        shift 2
        ;;
      --alert-only)
        ALERT_ONLY=1
        shift
        ;;
      -h|--help)
        usage
        ;;
      --)
        PARSE_OPTS=0
        shift
        ;;
      -*)
        echo "Unknown option: $1" >&2
        usage
        ;;
      *)
        if [[ -z "$PROGRESS_FILE" ]]; then
          PROGRESS_FILE="$1"
          shift
        else
          echo "Unexpected argument: $1" >&2
          usage
        fi
        ;;
    esac
  else
    if [[ -z "$PROGRESS_FILE" ]]; then
      PROGRESS_FILE="$1"
      shift
    else
      echo "Unexpected argument: $1" >&2
      usage
    fi
  fi
done

[[ -n "$PROGRESS_FILE" ]] || usage
[[ -s "$PROGRESS_FILE" ]] || { echo "Error: progress file missing or empty: $PROGRESS_FILE" >&2; exit 2; }
[[ "$MAX_MINUTES" =~ ^[0-9]+$ ]] || { echo "Error: --max-minutes must be a non-negative integer" >&2; exit 2; }

STATUS="$(sed -n 's/^- \*\*Status\*\*: *//p' "$PROGRESS_FILE" | head -n 1 | tr -d '\r')"
UPDATED_AT="$(sed -n 's/^- \*\*Updated-At\*\*: *//p' "$PROGRESS_FILE" | head -n 1 | tr -d '\r')"

if [[ -z "$STATUS" || -z "$UPDATED_AT" ]]; then
  echo "Error: missing Status or Updated-At in $PROGRESS_FILE" >&2
  exit 2
fi

if [[ "$STATUS" == "done" || "$STATUS" == "waiting-handover" ]]; then
  if [[ "$ALERT_ONLY" -eq 0 ]]; then
    echo "OK: status=$STATUS (no staleness alert)"
  fi
  exit 0
fi

# Parse YYYY-MM-DD HH:MM:SS portably (macOS BSD date / GNU date)
if date -j -f "%Y-%m-%d %H:%M:%S" "$UPDATED_AT" "+%s" >/dev/null 2>&1; then
  UPDATED_EPOCH="$(date -j -f "%Y-%m-%d %H:%M:%S" "$UPDATED_AT" "+%s")"
elif date -d "$UPDATED_AT" "+%s" >/dev/null 2>&1; then
  UPDATED_EPOCH="$(date -d "$UPDATED_AT" "+%s")"
else
  echo "Error: cannot parse Updated-At timestamp: '$UPDATED_AT'" >&2
  exit 2
fi

NOW_EPOCH="$(date "+%s")"
AGE_SEC=$((NOW_EPOCH - UPDATED_EPOCH))
MAX_SEC=$((MAX_MINUTES * 60))

if (( AGE_SEC > MAX_SEC )); then
  echo "STALE: status=$STATUS updated_at='$UPDATED_AT' age=${AGE_SEC}s threshold=${MAX_SEC}s" >&2
  exit 1
fi

if [[ "$ALERT_ONLY" -eq 0 ]]; then
  echo "FRESH: status=$STATUS updated_at='$UPDATED_AT' age=${AGE_SEC}s threshold=${MAX_SEC}s"
fi
