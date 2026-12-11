#!/usr/bin/env bash
# Slice a single milestone context (shared contracts, target milestone, boundary limits, matched ACs)
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

export LC_ALL=C

MILESTONES=""
MILESTONE=""
REQUEST=""
OUTPUT=""

usage() {
  printf '%s\n' \
    'Usage: slice-milestone.sh [OPTIONS]' \
    '' \
    'Extract a minimal context slice for a single milestone from milestones.md (and optional request.md).' \
    '' \
    'Options:' \
    '  --milestones <file>   Milestones plan file (required)' \
    '  --milestone <M<N>>    Target milestone ID, e.g. M1 or M2.5 (required)' \
    '  --output <file>       Output slice file path (required)' \
    '  --request <file>      Optional request.md for boundary limits and matching ACs' \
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

abspath() {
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

count_lines() {
  LC_ALL=C awk 'END { print NR + 0 }' "$1"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --milestones)
      require_opt_val "$1" "$#" "${2:-}"
      MILESTONES="$2"
      shift 2
      ;;
    --milestone)
      require_opt_val "$1" "$#" "${2:-}"
      MILESTONE="$2"
      shift 2
      ;;
    --request)
      require_opt_val "$1" "$#" "${2:-}"
      REQUEST="$2"
      shift 2
      ;;
    --output)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT="$2"
      shift 2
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

if [ -z "$MILESTONES" ] || [ -z "$MILESTONE" ] || [ -z "$OUTPUT" ]; then
  printf 'Error: --milestones, --milestone, and --output are required\n' >&2
  usage >&2
  exit 1
fi

case "$MILESTONE" in
  M[0-9]*)
    ;;
  *)
    printf 'Error: invalid milestone ID "%s" (expected format like M1 or M2.5)\n' "$MILESTONE" >&2
    exit 1
    ;;
esac

if [ ! -f "$MILESTONES" ] || [ ! -r "$MILESTONES" ]; then
  printf 'Error: milestones file not found: %s\n' "$MILESTONES" >&2
  exit 1
fi

if [ -n "$REQUEST" ]; then
  if [ ! -f "$REQUEST" ] || [ ! -r "$REQUEST" ]; then
    printf 'Error: request file not found: %s\n' "$REQUEST" >&2
    exit 1
  fi
  REQUEST=$(abspath "$REQUEST")
fi

MILESTONES=$(abspath "$MILESTONES")
OUTPUT=$(abspath "$OUTPUT")

TMP_SLICE=""
CONTRACT_FILE=""
TARGET_FILE=""
AC_LIST_FILE=""
REQ_SLICE_FILE=""
OUT_TMP=""
cleanup() {
  rm -f "${TMP_SLICE:-}" "${CONTRACT_FILE:-}" "${TARGET_FILE:-}" "${AC_LIST_FILE:-}" "${REQ_SLICE_FILE:-}" "${OUT_TMP:-}"
}
trap cleanup EXIT

TMP_SLICE=$(mktemp "${TMPDIR:-/tmp}/slice-milestone.XXXXXX") || exit 1
CONTRACT_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-contract.XXXXXX") || exit 1
TARGET_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-target.XXXXXX") || exit 1
AC_LIST_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-aclist.XXXXXX") || exit 1
REQ_SLICE_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-req.XXXXXX") || exit 1

# Extract ## 介面契約與共用規範 and exact ### <MILESTONE>: section
rc=0
awk -v target="$MILESTONE" -v contract_out="$CONTRACT_FILE" -v target_out="$TARGET_FILE" '
  function is_target_milestone(line, t,    prefix, rest) {
    prefix = "### " t
    if (substr(line, 1, length(prefix)) != prefix) return 0
    rest = substr(line, length(prefix) + 1)
    return (rest ~ /^[[:space:]]*:/)
  }
  {
    sub(/\r$/, "")
    if ($0 == "## 介面契約與共用規範") {
      in_contract = 1
      in_target = 0
      print $0 > contract_out
      next
    }
    if (in_contract) {
      if ($0 ~ /^## /) {
        in_contract = 0
      } else {
        print $0 > contract_out
        next
      }
    }
    if (is_target_milestone($0, target)) {
      found_target = 1
      in_target = 1
      print $0 > target_out
      next
    }
    if (in_target) {
      if ($0 ~ /^## / || $0 ~ /^### /) {
        in_target = 0
      } else {
        print $0 > target_out
        next
      }
    }
  }
  END {
    if (!found_target) {
      exit 2
    }
  }
' "$MILESTONES" || rc=$?

if [ "$rc" -ne 0 ]; then
  if [ "$rc" -eq 2 ]; then
    printf 'Error: milestone %s not found in %s\n' "$MILESTONE" "$MILESTONES" >&2
  else
    printf 'Error: failed to parse milestones file %s\n' "$MILESTONES" >&2
  fi
  exit 1
fi

# Extract referenced AC-<num> IDs from target milestone's - **對應驗收標準**
awk '
  {
    sub(/\r$/, "")
    if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*對應驗收標準\*\*(：|:)/) {
      in_ac = 1
      line = $0
    } else if (in_ac) {
      if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*[^*]+\*\*(：|:)/ || $0 ~ /^##/ || $0 ~ /^[[:space:]]*$/) {
        in_ac = 0
        next
      }
      line = $0
    } else {
      next
    }
    rest = line
    while (match(rest, /AC-[0-9]+/)) {
      tok = substr(rest, RSTART, RLENGTH)
      if (!seen[tok]++) {
        print tok
      }
      rest = substr(rest, RSTART + RLENGTH)
    }
  }
' "$TARGET_FILE" > "$AC_LIST_FILE"

AC_CSV=""
if [ -s "$AC_LIST_FILE" ]; then
  AC_CSV=$(awk 'BEGIN { first = 1 } NF { if (!first) printf ","; printf "%s", $0; first = 0 }' "$AC_LIST_FILE")
fi

if [ -n "$REQUEST" ]; then
  awk -v ac_csv="$AC_CSV" '
    BEGIN {
      n_ac = split(ac_csv, ac_arr, ",")
      for (i = 1; i <= n_ac; i++) {
        if (ac_arr[i] != "") target_ac[ac_arr[i]] = 1
      }
      has_filter = (ac_csv != "") ? 1 : 0
    }
    function line_indent(s,    i, ch, ind) {
      ind = 0
      for (i = 1; i <= length(s); i++) {
        ch = substr(s, i, 1)
        if (ch == " ") ind += 1
        else if (ch == "\t") ind += 4
        else break
      }
      return ind
    }
    function line_matches_ac(line,    rest, tok, before_ch, after_ch) {
      rest = line
      while (match(rest, /AC-[0-9]+/)) {
        before_ch = (RSTART > 1) ? substr(rest, RSTART - 1, 1) : ""
        after_ch = (RSTART + RLENGTH <= length(rest)) ? substr(rest, RSTART + RLENGTH, 1) : ""
        tok = substr(rest, RSTART, RLENGTH)
        if ((before_ch == "" || before_ch !~ /[A-Za-z0-9_-]/) && (after_ch == "" || after_ch !~ /[A-Za-z0-9_-]/)) {
          if (tok in target_ac) return 1
        }
        rest = substr(rest, RSTART + RLENGTH)
      }
      return 0
    }
    {
      sub(/\r$/, "")
      if ($0 == "## 邊界條件與限制") {
        in_bounds = 1
        in_ac_sec = 0
        keep_item = 0
        ac_indent = 0
        pending_blanks = ""
        if (printed_any) printf "\n"
        print $0
        printed_any = 1
        next
      }
      if ($0 == "## 可驗證驗收標準") {
        in_bounds = 0
        in_ac_sec = 1
        keep_item = 0
        ac_indent = 0
        pending_blanks = ""
        if (printed_any) printf "\n"
        print $0
        printed_any = 1
        next
      }
      if ($0 ~ /^## /) {
        in_bounds = 0
        in_ac_sec = 0
        keep_item = 0
        ac_indent = 0
        pending_blanks = ""
        next
      }
      if (in_bounds) {
        print $0
        next
      }
      if (in_ac_sec) {
        if (!has_filter) {
          print $0
        } else if ($0 ~ /^[[:space:]]*$/) {
          if (keep_item) {
            pending_blanks = pending_blanks $0 "\n"
          }
        } else {
          ind = line_indent($0)
          is_list = ($0 ~ /^[[:space:]]*([-*]|[0-9]+\.)[[:space:]]+/) ? 1 : 0
          if (keep_item) {
            if (ind > ac_indent) {
              if (pending_blanks != "") {
                printf "%s", pending_blanks
                pending_blanks = ""
              }
              print $0
            } else if (is_list) {
              pending_blanks = ""
              if (line_matches_ac($0)) {
                keep_item = 1
                ac_indent = ind
                print $0
              } else {
                keep_item = 0
                ac_indent = 0
              }
            } else if (pending_blanks != "" || ind < ac_indent) {
              pending_blanks = ""
              keep_item = 0
              ac_indent = 0
            } else {
              print $0
            }
          } else if (is_list && line_matches_ac($0)) {
            pending_blanks = ""
            keep_item = 1
            ac_indent = ind
            print $0
          }
        }
      }
    }
  ' "$REQUEST" > "$REQ_SLICE_FILE"
fi

MS_LINES=$(count_lines "$MILESTONES")

{
  printf '# Milestone Slice: %s\n\n' "$MILESTONE"
  printf -- '- 來源里程碑：%s (%s 行)\n' "$MILESTONES" "$MS_LINES"
  if [ -n "$REQUEST" ]; then
    REQ_LINES=$(count_lines "$REQUEST")
    printf -- '- 來源需求規格：%s (%s 行)\n' "$REQUEST" "$REQ_LINES"
  fi
  if [ -s "$CONTRACT_FILE" ]; then
    printf '\n'
    cat "$CONTRACT_FILE"
  fi
  printf '\n## 目標里程碑\n\n'
  cat "$TARGET_FILE"
  if [ -n "$REQUEST" ] && [ -s "$REQ_SLICE_FILE" ]; then
    printf '\n'
    cat "$REQ_SLICE_FILE"
  fi
  printf '\n<<<切片結束>>>\n'
} > "$TMP_SLICE"

OUT_DIR=$(dirname "$OUTPUT")
mkdir -p "$OUT_DIR"
OUT_TMP=$(mktemp "${OUT_DIR}/.$(basename "$OUTPUT").tmp.XXXXXX") || exit 1
cat "$TMP_SLICE" > "$OUT_TMP"
mv "$OUT_TMP" "$OUTPUT"
OUT_TMP=""

printf 'Milestone slice written: %s\n' "$OUTPUT"
