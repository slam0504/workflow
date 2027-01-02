#!/usr/bin/env bash
# Slice a single milestone context (shared contracts, target milestone, boundary limits, matched ACs)
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

export LC_ALL=C

MILESTONES=""
MILESTONE=""
REQUEST=""
CONSTRAINTS=""
OUTPUT=""
RUN_DIR=""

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
    '  --constraints <file>  Optional constraints.md cache filtered by milestone paths' \
    '  --run-dir <dir>       Optional run directory for hard-stop guard check' \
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

_tw_resolve_script_dir() {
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

_TW_SCRIPT_DIR=$(_tw_resolve_script_dir "${BASH_SOURCE[0]}")
_TW_COMMON_LIB="${_TW_SCRIPT_DIR}/../../../lib/workflow-common.sh"
if [ -f "$_TW_COMMON_LIB" ]; then
  # shellcheck disable=SC1090
  source "$_TW_COMMON_LIB"
else
  wf_norm_path() {
    local p="${1:-}"
    local drive rest
    case "$p" in
      [A-Za-z]:/*|[A-Za-z]:\\*)
        drive=$(printf '%s' "${p%%:*}" | tr '[:upper:]' '[:lower:]')
        rest="${p#?:}"
        rest=$(printf '%s' "$rest" | tr '\\' '/')
        printf '/%s%s\n' "$drive" "$rest"
        ;;
      [A-Za-z]:)
        drive=$(printf '%s' "${p%%:*}" | tr '[:upper:]' '[:lower:]')
        printf '/%s\n' "$drive"
        ;;
      *)
        printf '%s\n' "$p"
        ;;
    esac
  }
fi

abspath() {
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
    --constraints)
      require_opt_val "$1" "$#" "${2:-}"
      CONSTRAINTS="$2"
      shift 2
      ;;
    --output)
      require_opt_val "$1" "$#" "${2:-}"
      OUTPUT="$2"
      shift 2
      ;;
    --run-dir)
      require_opt_val "$1" "$#" "${2:-}"
      RUN_DIR="$2"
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

MILESTONES=$(wf_norm_path "$MILESTONES")
if [ ! -f "$MILESTONES" ] || [ ! -r "$MILESTONES" ]; then
  printf 'Error: milestones file not found: %s\n' "$MILESTONES" >&2
  exit 1
fi

if [ -n "$REQUEST" ]; then
  REQUEST=$(wf_norm_path "$REQUEST")
  if [ ! -f "$REQUEST" ] || [ ! -r "$REQUEST" ]; then
    printf 'Error: request file not found: %s\n' "$REQUEST" >&2
    exit 1
  fi
  REQUEST=$(abspath "$REQUEST")
fi

if [ -n "$CONSTRAINTS" ]; then
  CONSTRAINTS=$(wf_norm_path "$CONSTRAINTS")
  if [ ! -f "$CONSTRAINTS" ] || [ ! -r "$CONSTRAINTS" ]; then
    printf 'Error: constraints file not found: %s\n' "$CONSTRAINTS" >&2
    exit 1
  fi
  CONSTRAINTS=$(abspath "$CONSTRAINTS")
fi

MILESTONES=$(abspath "$MILESTONES")
OUTPUT=$(abspath "$OUTPUT")

HARD_STOP_SCRIPT="${_TW_SCRIPT_DIR}/hard-stop.sh"
if [ -n "$RUN_DIR" ]; then
  RUN_DIR=$(wf_norm_path "$RUN_DIR")
  if [ ! -f "$HARD_STOP_SCRIPT" ]; then
    printf 'Error: hard-stop guard script not found: %s\n' "$HARD_STOP_SCRIPT" >&2
    exit 1
  fi
  guard_rc=0
  /bin/bash "$HARD_STOP_SCRIPT" --guard --run-dir "$RUN_DIR" >/dev/null || guard_rc=$?
  if [ "$guard_rc" -ne 0 ]; then
    printf 'Error: dispatch blocked by hard-stop guard (run-dir: %s, exit=%s)\n' "$RUN_DIR" "$guard_rc" >&2
    exit "$guard_rc"
  fi
else
  OUT_DIR_CHECK=$(dirname "$OUTPUT")
  if [ -e "${OUT_DIR_CHECK}/hard-stop.json" ] || [ -L "${OUT_DIR_CHECK}/hard-stop.json" ]; then
    if [ ! -f "$HARD_STOP_SCRIPT" ]; then
      printf 'Error: hard-stop guard script not found: %s\n' "$HARD_STOP_SCRIPT" >&2
      exit 1
    fi
    guard_rc=0
    /bin/bash "$HARD_STOP_SCRIPT" --guard --run-dir "$OUT_DIR_CHECK" >/dev/null || guard_rc=$?
    if [ "$guard_rc" -ne 0 ]; then
      printf 'Error: dispatch blocked by hard-stop guard (run-dir: %s, exit=%s)\n' "$OUT_DIR_CHECK" "$guard_rc" >&2
      exit "$guard_rc"
    fi
  fi
fi

TMP_SLICE=""
CONTRACT_FILE=""
TARGET_FILE=""
AC_LIST_FILE=""
REQ_SLICE_FILE=""
ALLOW_FILE=""
CONSTRAINTS_IDX_FILE=""
CONSTRAINTS_MATCH_NR_FILE=""
MATCHED_CONSTRAINTS_FILE=""
OUT_TMP=""
cleanup() {
  rm -f "${TMP_SLICE:-}" "${CONTRACT_FILE:-}" "${TARGET_FILE:-}" "${AC_LIST_FILE:-}" "${REQ_SLICE_FILE:-}" "${ALLOW_FILE:-}" "${CONSTRAINTS_IDX_FILE:-}" "${CONSTRAINTS_MATCH_NR_FILE:-}" "${MATCHED_CONSTRAINTS_FILE:-}" "${OUT_TMP:-}"
}
trap cleanup EXIT

TMP_SLICE=$(mktemp "${TMPDIR:-/tmp}/slice-milestone.XXXXXX") || exit 1
CONTRACT_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-contract.XXXXXX") || exit 1
TARGET_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-target.XXXXXX") || exit 1
AC_LIST_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-aclist.XXXXXX") || exit 1
REQ_SLICE_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-req.XXXXXX") || exit 1
ALLOW_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-allow.XXXXXX") || exit 1
CONSTRAINTS_IDX_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-cidx.XXXXXX") || exit 1
CONSTRAINTS_MATCH_NR_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-cnr.XXXXXX") || exit 1
MATCHED_CONSTRAINTS_FILE=$(mktemp "${TMPDIR:-/tmp}/slice-cmatched.XXXXXX") || exit 1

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

path_matches_one() {
  local p="$1"
  local pat="$2"
  p="${p#./}"
  pat="${pat#./}"
  if [ "$p" = "$pat" ]; then
    return 0
  fi
  case "$pat" in
    */)
      case "$p" in
        "${pat}"*) return 0 ;;
      esac
      ;;
    *\**|*\?*|*\[*)
      # shellcheck disable=SC2254
      case "$p" in
        $pat) return 0 ;;
      esac
      ;;
  esac
  return 1
}

patterns_intersect() {
  local p1="$1"
  local p2="$2"
  P1="$p1" P2="$p2" LC_ALL=C awk '
    function norm_pat(p) {
      while (sub(/^\.\//, "", p)) {}
      if (p ~ /\/$/) p = p "*"
      return p
    }
    function tokenize_glob(pat, types, vals,    p, len, i, ch, j, n, tag, close_tag, end_pos) {
      delete types
      delete vals
      p = norm_pat(pat)
      len = length(p)
      n = 0
      i = 1
      while (i <= len) {
        ch = substr(p, i, 1)
        if (ch == "*") {
          if (n > 0 && types[n] == "STAR") {
            i++
            continue
          }
          n++
          types[n] = "STAR"
          vals[n] = ""
          i++
        } else if (ch == "?") {
          n++
          types[n] = "ANY"
          vals[n] = ""
          i++
        } else if (ch == "[") {
          j = i + 1
          if (j <= len && (substr(p, j, 1) == "!" || substr(p, j, 1) == "^")) {
            j++
          }
          if (j <= len && substr(p, j, 1) == "]") {
            j++
          }
          while (j <= len && substr(p, j, 1) != "]") {
            if (substr(p, j, 1) == "\\" && j + 1 <= len) {
              j += 2
              continue
            }
            tag = substr(p, j, 2)
            if (tag == "[:" || tag == "[." || tag == "[=") {
              close_tag = substr(tag, 2, 1) "]"
              end_pos = index(substr(p, j + 2), close_tag)
              if (end_pos > 0) {
                j = j + 2 + end_pos + 1
                continue
              }
            }
            j++
          }
          if (j <= len && substr(p, j, 1) == "]") {
            n++
            types[n] = "CLASS"
            vals[n] = substr(p, i + 1, j - i - 1)
            i = j + 1
          } else {
            n++
            types[n] = "LIT"
            vals[n] = "["
            i++
          }
        } else if (ch == "\\" && i + 1 <= len) {
          n++
          types[n] = "LIT"
          vals[n] = substr(p, i + 1, 1)
          i += 2
        } else {
          n++
          types[n] = "LIT"
          vals[n] = ch
          i++
        }
      }
      return n
    }
    function posix_class_matches_byte(cname, b) {
      if (cname == "alnum") return ((b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122))
      if (cname == "alpha") return ((b >= 65 && b <= 90) || (b >= 97 && b <= 122))
      if (cname == "ascii") return (b >= 0 && b <= 127)
      if (cname == "blank") return (b == 9 || b == 32)
      if (cname == "cntrl") return ((b >= 0 && b <= 31) || b == 127)
      if (cname == "digit") return (b >= 48 && b <= 57)
      if (cname == "graph") return (b >= 33 && b <= 126)
      if (cname == "lower") return (b >= 97 && b <= 122)
      if (cname == "print") return (b >= 32 && b <= 126)
      if (cname == "punct") return ((b >= 33 && b <= 47) || (b >= 58 && b <= 64) || (b >= 91 && b <= 96) || (b >= 123 && b <= 126))
      if (cname == "space") return ((b >= 9 && b <= 13) || b == 32)
      if (cname == "upper") return (b >= 65 && b <= 90)
      if (cname == "xdigit") return ((b >= 48 && b <= 57) || (b >= 65 && b <= 70) || (b >= 97 && b <= 102))
      if (cname == "word") return ((b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 95)
      return -1
    }
    function class_matches_byte(spec, b,    ch, len, pos, neg, matched, c1, c2, lo, hi, tag, close_tag, end_pos, cname, cres, next_pos) {
      ch = chr[b]
      len = length(spec)
      if (len == 0) return 0
      pos = 1
      neg = 0
      c1 = substr(spec, 1, 1)
      if (c1 == "!" || c1 == "^") {
        neg = 1
        pos = 2
      }
      if (pos > len) return 0
      matched = 0
      while (pos <= len) {
        tag = substr(spec, pos, 2)
        if (tag == "[:" || tag == "[." || tag == "[=") {
          close_tag = substr(tag, 2, 1) "]"
          end_pos = index(substr(spec, pos + 2), close_tag)
          if (end_pos > 0) {
            if (tag == "[:") {
              cname = substr(spec, pos + 2, end_pos - 1)
              cres = posix_class_matches_byte(cname, b)
              if (cres < 0) return 1
              if (cres == 1) matched = 1
              pos = pos + 2 + end_pos + 1
              continue
            }
            return 1
          }
        }
        if (substr(spec, pos, 1) == "\\" && pos + 1 <= len) {
          c1 = substr(spec, pos + 1, 1)
          next_pos = pos + 2
        } else {
          c1 = substr(spec, pos, 1)
          next_pos = pos + 1
        }
        if (next_pos + 1 <= len && substr(spec, next_pos, 1) == "-") {
          if (substr(spec, next_pos + 1, 1) == "\\" && next_pos + 2 <= len) {
            c2 = substr(spec, next_pos + 2, 1)
            pos = next_pos + 3
          } else {
            c2 = substr(spec, next_pos + 1, 1)
            pos = next_pos + 2
          }
          lo = ord[c1]
          hi = ord[c2]
          if (lo <= b && b <= hi) matched = 1
        } else {
          if (c1 == ch) matched = 1
          pos = next_pos
        }
      }
      return neg ? !matched : matched
    }
    function tokens_overlap(t1, v1, t2, v2,    b) {
      if (t1 == "ANY") {
        if (t2 == "LIT" || t2 == "ANY") return 1
        if (t2 == "CLASS") {
          for (b = 1; b <= 255; b++) {
            if (class_matches_byte(v2, b)) return 1
          }
        }
        return 0
      }
      if (t2 == "ANY") {
        if (t1 == "LIT") return 1
        if (t1 == "CLASS") {
          for (b = 1; b <= 255; b++) {
            if (class_matches_byte(v1, b)) return 1
          }
        }
        return 0
      }
      if (t1 == "LIT" && t2 == "LIT") {
        return (v1 == v2) ? 1 : 0
      }
      if (t1 == "CLASS" && t2 == "LIT") {
        return class_matches_byte(v1, ord[v2])
      }
      if (t1 == "LIT" && t2 == "CLASS") {
        return class_matches_byte(v2, ord[v1])
      }
      if (t1 == "CLASS" && t2 == "CLASS") {
        for (b = 1; b <= 255; b++) {
          if (class_matches_byte(v1, b) && class_matches_byte(v2, b)) return 1
        }
        return 0
      }
      return 0
    }
    BEGIN {
      for (k = 1; k <= 255; k++) {
        c = sprintf("%c", k)
        chr[k] = c
        ord[c] = k
      }
      m = tokenize_glob(ENVIRON["P1"], A_t, A_v)
      n = tokenize_glob(ENVIRON["P2"], B_t, B_v)
      dp[m + 1, n + 1] = 1
      for (i = m + 1; i >= 1; i--) {
        for (j = n + 1; j >= 1; j--) {
          if (i == m + 1 && j == n + 1) continue
          if (i <= m && A_t[i] == "STAR") {
            dp[i, j] = (dp[i + 1, j] || (j <= n && (B_t[j] == "STAR" || tokens_overlap("ANY", "", B_t[j], B_v[j])) && dp[i, j + 1])) ? 1 : 0
          } else if (j <= n && B_t[j] == "STAR") {
            dp[i, j] = (dp[i, j + 1] || (i <= m && (A_t[i] == "STAR" || tokens_overlap("ANY", "", A_t[i], A_v[i])) && dp[i + 1, j])) ? 1 : 0
          } else if (i <= m && j <= n && tokens_overlap(A_t[i], A_v[i], B_t[j], B_v[j])) {
            dp[i, j] = dp[i + 1, j + 1] ? 1 : 0
          } else {
            dp[i, j] = 0
          }
        }
      }
      exit (dp[1, 1] ? 0 : 1)
    }
  ' </dev/null
}

if [ -n "$CONSTRAINTS" ]; then
  awk '
    function is_none_token(tok,    lt) {
      lt = tolower(tok)
      return (lt == "" || lt == "-" || lt == "無" || lt == "無。" || lt == "(無)" || lt == "（無）" || lt == "none" || lt == "n/a")
    }
    function emit_tokens(raw,    i, n, arr, tok) {
      gsub(/`/, "", raw)
      gsub(/、/, " ", raw)
      gsub(/[,;]/, " ", raw)
      n = split(raw, arr, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        tok = arr[i]
        sub(/^[[:space:]]+/, "", tok)
        sub(/[[:space:]]+$/, "", tok)
        sub(/^\.\//, "", tok)
        if (tok == "" || tok == "-" || tok == "。") continue
        if (is_none_token(tok)) continue
        if (!seen[tok]++) {
          print tok
        }
      }
    }
    {
      sub(/\r$/, "")
      if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*允許修改檔案\*\*(：|:)/) {
        in_field = 1
        line = $0
        sub(/^[[:space:]]*-[[:space:]]*\*\*允許修改檔案\*\*(：|:)[[:space:]]*/, "", line)
        emit_tokens(line)
        next
      }
      if (in_field) {
        if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*[^*]+\*\*(：|:)/ || $0 ~ /^##/ || $0 ~ /^[[:space:]]*$/) {
          in_field = 0
          next
        }
        line = $0
        sub(/^[[:space:]]*([-*]|[0-9]+\.)[[:space:]]+/, "", line)
        emit_tokens(line)
      }
    }
  ' "$TARGET_FILE" > "$ALLOW_FILE"

  awk '{
    sub(/\r$/, "")
    raw = $0
    if (match(raw, /\([[:space:]]*[Pp][Aa][Tt][Hh][Ss][[:space:]]*:[[:space:]]*[^)]*\)/)) {
      inside = substr(raw, RSTART + 1, RLENGTH - 2)
      sub(/^[[:space:]]*[Pp][Aa][Tt][Hh][Ss][[:space:]]*:[[:space:]]*/, "", inside)
      gsub(/`/, "", inside)
      gsub(/、/, " ", inside)
      gsub(/[,;]/, " ", inside)
      n = split(inside, arr, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        t = arr[i]
        sub(/^\.\//, "", t)
        if (t != "") {
          printf "%d %s\n", NR, t
        }
      }
    }
  }' "$CONSTRAINTS" > "$CONSTRAINTS_IDX_FILE"

  : > "$CONSTRAINTS_MATCH_NR_FILE"
  while IFS=' ' read -r nr c_pat || [ -n "$nr" ]; do
    [ -z "$nr" ] && continue
    [ -z "$c_pat" ] && continue
    if [ "$c_pat" = "*" ]; then
      printf '%s\n' "$nr" >> "$CONSTRAINTS_MATCH_NR_FILE"
      continue
    fi
    if [ -s "$ALLOW_FILE" ]; then
      while IFS= read -r t_pat || [ -n "$t_pat" ]; do
        [ -z "$t_pat" ] && continue
        if [ "$t_pat" = "*" ] || path_matches_one "$t_pat" "$c_pat" || path_matches_one "$c_pat" "$t_pat" || patterns_intersect "$t_pat" "$c_pat"; then
          printf '%s\n' "$nr" >> "$CONSTRAINTS_MATCH_NR_FILE"
          break
        fi
      done < "$ALLOW_FILE"
    fi
  done < "$CONSTRAINTS_IDX_FILE"

  if [ -s "$CONSTRAINTS_MATCH_NR_FILE" ]; then
    awk '
      NR == FNR { keep[$1] = 1; next }
      { sub(/\r$/, ""); if (FNR in keep) print $0 }
    ' "$CONSTRAINTS_MATCH_NR_FILE" "$CONSTRAINTS" > "$MATCHED_CONSTRAINTS_FILE"
  else
    : > "$MATCHED_CONSTRAINTS_FILE"
  fi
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
  if [ -n "$CONSTRAINTS" ]; then
    printf '\n## 命中約束摘要\n'
    if [ -s "$MATCHED_CONSTRAINTS_FILE" ]; then
      cat "$MATCHED_CONSTRAINTS_FILE"
    else
      printf -- '- （無命中約束）\n'
    fi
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
