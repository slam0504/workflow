#!/usr/bin/env bash
# Executable shell mock for verifying argument forwarding and non-.py execution (Bash 3.2 compatible)
set -euo pipefail

cmd="${1:-}"
if [ "$cmd" != "list" ]; then
  printf 'expected list subcommand, got %s\n' "$cmd" >&2
  exit 64
fi
shift

seen_profile=""
seen_staging=""
seen_corpus=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    --profile)
      seen_profile="${2:-}"
      shift 2
      ;;
    --staging-dir)
      seen_staging="${2:-}"
      shift 2
      ;;
    --corpus-root)
      seen_corpus="${2:-}"
      shift 2
      ;;
    *)
      printf 'unexpected arg: %s\n' "$1" >&2
      exit 64
      ;;
  esac
done

if [ "$seen_profile" != "custom-prof" ] || [ "$seen_staging" != "custom/staging" ] || [ "$seen_corpus" != "custom/corpus" ]; then
  printf '{"ok":false,"role":"queue","payload":{"error":"ARG_MISMATCH","profile":"%s","staging":"%s","corpus":"%s"}}\n' \
    "$seen_profile" "$seen_staging" "$seen_corpus"
  exit 1
fi

printf '{"ok":true,"role":"queue","payload":{"pending_count":4}}\n'
