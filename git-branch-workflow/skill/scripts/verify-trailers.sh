#!/usr/bin/env bash
# Deterministic L0 verifier for git-branch-workflow trailers, review reports,
# and BDD red commit Phase trailers (WF-14; Bash 3.2 compatible, no heredocs).
set -euo pipefail

_vt_script_dir() {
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

SCRIPT_DIR=$(_vt_script_dir "${BASH_SOURCE[0]}")
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/../../.." && pwd)
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
if [ -f "$COMMON_LIB" ] && [ -r "$COMMON_LIB" ]; then
  # shellcheck disable=SC1090
  source "$COMMON_LIB"
fi

usage() {
  printf '%s\n' \
    'Usage:' \
    '  verify-trailers.sh --msg-file <file> --phase <phase> --refs <ref> (--reviewed-sha <40-hex> | --skip-review --skip-reviewed-sha <40-hex>)' \
    '  verify-trailers.sh --review-report <file> --expected-sha <40-hex>' \
    '  verify-trailers.sh --review-response <file> --expected-base-sha <40-hex> --expected-sha <40-hex>' \
    '  verify-trailers.sh --red-commit <rev> --phase <phase> [--workdir <dir>]' \
    '' \
    'Exit codes:' \
    '  0  Verification passed' \
    '  1  Content/trailer verification violation' \
    '  2  CLI usage error, missing file, invalid SHA, or invalid git repository/rev'
}

_vt_norm_path() {
  local p="${1:-}"
  if [ "$(type -t wf_norm_path 2>/dev/null || true)" = "function" ]; then
    wf_norm_path "$p"
  else
    printf '%s\n' "$p"
  fi
}

_vt_is_blank() {
  local s="${1:-}"
  local trimmed
  trimmed=$(printf '%s' "$s" | tr -d ' \t\r\n')
  [ -z "$trimmed" ]
}

_vt_has_newline() {
  local s="${1:-}"
  case "$s" in
    *$'\n'*|*$'\r'*) return 0 ;;
    *) return 1 ;;
  esac
}

_vt_valid_hex40() {
  local s="${1:-}"
  if [ "${#s}" -ne 40 ]; then
    return 1
  fi
  case "$s" in
    *[!0123456789abcdef]*) return 1 ;;
    *) return 0 ;;
  esac
}

_vt_require_val() {
  local opt="$1"
  local argc="$2"
  local val="${3:-}"
  if [ "$argc" -lt 2 ] || [ -z "$val" ]; then
    printf 'Error: %s requires a non-empty value\n' "$opt" >&2
    exit 2
  fi
}

MSG_FILE=""
MSG_FILE_SET=0
PHASE=""
PHASE_SET=0
REFS=""
REFS_SET=0
REVIEWED_SHA=""
REVIEWED_SHA_SET=0
SKIP_REVIEW=0
SKIP_REVIEWED_SHA=""
SKIP_REVIEWED_SHA_SET=0
REVIEW_RESPONSE=0
EXPECTED_BASE_SHA=""
REVIEW_REPORT=""
REVIEW_REPORT_SET=0
EXPECTED_SHA=""
EXPECTED_SHA_SET=0
RED_COMMIT=""
RED_COMMIT_SET=0
WORKDIR="."
WORKDIR_SET=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --msg-file)
      _vt_require_val "$1" "$#" "${2:-}"
      MSG_FILE="$2"
      MSG_FILE_SET=1
      shift 2
      ;;
    --phase)
      _vt_require_val "$1" "$#" "${2:-}"
      PHASE="$2"
      PHASE_SET=1
      shift 2
      ;;
    --refs)
      _vt_require_val "$1" "$#" "${2:-}"
      REFS="$2"
      REFS_SET=1
      shift 2
      ;;
    --reviewed-sha)
      _vt_require_val "$1" "$#" "${2:-}"
      REVIEWED_SHA="$2"
      REVIEWED_SHA_SET=1
      shift 2
      ;;
    --skip-review)
      SKIP_REVIEW=1
      shift
      ;;
    --skip-reviewed-sha)
      _vt_require_val "$1" "$#" "${2:-}"
      SKIP_REVIEWED_SHA="$2"
      SKIP_REVIEWED_SHA_SET=1
      shift 2
      ;;
    --expected-base-sha)
      _vt_require_val "$1" "$#" "${2:-}"
      EXPECTED_BASE_SHA="$2"
      shift 2
      ;;
    --review-response|--review-report)
      if [ "$REVIEW_REPORT_SET" -eq 1 ]; then
        printf 'Error: specify only one review input\n' >&2
        exit 2
      fi
      if [ "$1" = "--review-response" ]; then REVIEW_RESPONSE=1; fi
      _vt_require_val "$1" "$#" "${2:-}"
      REVIEW_REPORT="$2"
      REVIEW_REPORT_SET=1
      shift 2
      ;;
    --expected-sha)
      _vt_require_val "$1" "$#" "${2:-}"
      EXPECTED_SHA="$2"
      EXPECTED_SHA_SET=1
      shift 2
      ;;
    --red-commit)
      _vt_require_val "$1" "$#" "${2:-}"
      RED_COMMIT="$2"
      RED_COMMIT_SET=1
      shift 2
      ;;
    --workdir)
      _vt_require_val "$1" "$#" "${2:-}"
      WORKDIR="$2"
      WORKDIR_SET=1
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Error: unknown option: %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

if [ "$REVIEW_RESPONSE" -eq 1 ]; then
  if ! _vt_valid_hex40 "$EXPECTED_BASE_SHA"; then
    printf 'Error: --review-response requires --expected-base-sha (40 lowercase hex digits)\n' >&2
    exit 2
  fi
elif [ -n "$EXPECTED_BASE_SHA" ]; then
  printf 'Error: --expected-base-sha requires --review-response\n' >&2
  exit 2
fi

mode_count=$((MSG_FILE_SET + REVIEW_REPORT_SET + RED_COMMIT_SET))
if [ "$mode_count" -eq 0 ]; then
  printf 'Error: one of --msg-file, --review-report, or --red-commit is required\n' >&2
  exit 2
fi
if [ "$mode_count" -gt 1 ]; then
  printf 'Error: --msg-file, --review-report, and --red-commit are mutually exclusive\n' >&2
  exit 2
fi

verify_msg_file() {
  local submode="" target_sha=""

  if [ "$EXPECTED_SHA_SET" -eq 1 ] || [ "$WORKDIR_SET" -eq 1 ]; then
    printf 'Error: --expected-sha and --workdir cannot be used with --msg-file\n' >&2
    exit 2
  fi
  if [ "$PHASE_SET" -eq 0 ] || _vt_is_blank "$PHASE" || _vt_has_newline "$PHASE"; then
    printf 'Error: --msg-file requires a non-blank single-line --phase\n' >&2
    exit 2
  fi
  if [ "$REFS_SET" -eq 0 ] || _vt_is_blank "$REFS" || _vt_has_newline "$REFS"; then
    printf 'Error: --msg-file requires a non-blank single-line --refs\n' >&2
    exit 2
  fi

  if [ "$REVIEWED_SHA_SET" -eq 1 ]; then
    if [ "$SKIP_REVIEW" -eq 1 ] || [ "$SKIP_REVIEWED_SHA_SET" -eq 1 ]; then
      printf 'Error: --reviewed-sha cannot be combined with --skip-review or --skip-reviewed-sha\n' >&2
      exit 2
    fi
    if ! _vt_valid_hex40 "$REVIEWED_SHA"; then
      printf 'Error: --reviewed-sha must be a 40-char lowercase hex SHA (got "%s")\n' "$REVIEWED_SHA" >&2
      exit 2
    fi
    submode="reviewed"
    target_sha="$REVIEWED_SHA"
  elif [ "$SKIP_REVIEW" -eq 1 ] || [ "$SKIP_REVIEWED_SHA_SET" -eq 1 ]; then
    if [ "$SKIP_REVIEW" -ne 1 ] || [ "$SKIP_REVIEWED_SHA_SET" -ne 1 ]; then
      printf 'Error: --skip-review and --skip-reviewed-sha must be provided together\n' >&2
      exit 2
    fi
    if ! _vt_valid_hex40 "$SKIP_REVIEWED_SHA"; then
      printf 'Error: --skip-reviewed-sha must be a 40-char lowercase hex SHA (got "%s")\n' "$SKIP_REVIEWED_SHA" >&2
      exit 2
    fi
    submode="skip"
    target_sha="$SKIP_REVIEWED_SHA"
  else
    printf 'Error: --msg-file requires either --reviewed-sha or (--skip-review --skip-reviewed-sha)\n' >&2
    exit 2
  fi

  MSG_FILE=$(_vt_norm_path "$MSG_FILE")
  if [ ! -f "$MSG_FILE" ] || [ ! -r "$MSG_FILE" ]; then
    printf 'Error: message file not found or not readable: %s\n' "$MSG_FILE" >&2
    exit 2
  fi

  local parsed rc=0
  parsed=$(tr -d '\r' < "$MSG_FILE" | git interpret-trailers --parse) || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf 'Error: git interpret-trailers --parse failed (exit %d)\n' "$rc" >&2
    exit 2
  fi

  local awk_rc=0
  printf '%s\n' "$parsed" | VT_PHASE="$PHASE" VT_REFS="$REFS" VT_SUBMODE="$submode" VT_SHA="$target_sha" LC_ALL=C awk '
  BEGIN {
    exp_phase = ENVIRON["VT_PHASE"]
    exp_refs = ENVIRON["VT_REFS"]
    submode = ENVIRON["VT_SUBMODE"]
    exp_sha = ENVIRON["VT_SHA"]
    errs = 0
  }
  function fail(msg) {
    printf "FAIL: %s\n", msg > "/dev/stderr"
    errs++
  }
  {
    line = $0
    sub(/\r$/, "", line)
    if (line == "") next
    colon = index(line, ":")
    if (colon == 0) next
    key = substr(line, 1, colon - 1)
    val = substr(line, colon + 1)
    gsub(/^[ \t]+|[ \t]+$/, "", val)
    lkey = tolower(key)

    if (lkey == "phase") {
      phase_any++
      if (key == "Phase") phase_exact++
      phase_vals[phase_any] = val
    } else if (lkey == "refs") {
      refs_any++
      if (key == "Refs") refs_exact++
      refs_vals[refs_any] = val
    } else if (lkey == "reviewed-sha") {
      rev_any++
      if (key == "Reviewed-SHA") rev_exact++
      rev_vals[rev_any] = val
    } else if (lkey == "skip-review") {
      skip_any++
      if (key == "Skip-Review") skip_exact++
      skip_vals[skip_any] = val
    } else if (lkey == "skip-reviewed-sha") {
      skip_sha_any++
      if (key == "Skip-Reviewed-SHA") skip_sha_exact++
      skip_sha_vals[skip_sha_any] = val
    }
  }
  END {
    if (phase_any == 0) {
      fail("missing Phase trailer in final contiguous trailer block (check for blank lines splitting trailers); expected Phase: " exp_phase)
    } else if (phase_any > 1) {
      fail("duplicate Phase trailers found (" phase_any "); must be unique: Phase: " exp_phase)
    } else if (phase_exact != 1) {
      fail("Phase trailer key must be exact case \"Phase\"")
    } else if (phase_vals[1] != exp_phase) {
      fail("Phase trailer mismatch (expected \"" exp_phase "\", got \"" phase_vals[1] "\")")
    }

    if (refs_any == 0) {
      fail("missing Refs trailer in final contiguous trailer block (check for blank lines splitting trailers); expected Refs: " exp_refs)
    } else if (refs_any > 1) {
      fail("duplicate Refs trailers found (" refs_any "); must be unique: Refs: " exp_refs)
    } else if (refs_exact != 1) {
      fail("Refs trailer key must be exact case \"Refs\"")
    } else if (refs_vals[1] != exp_refs) {
      fail("Refs trailer mismatch (expected \"" exp_refs "\", got \"" refs_vals[1] "\")")
    }

    if (submode == "reviewed") {
      if (skip_any > 0) {
        fail("Skip-Review trailer is forbidden in normal review mode (cannot mix Reviewed-SHA and Skip-Review)")
      }
      if (skip_sha_any > 0) {
        fail("Skip-Reviewed-SHA trailer is forbidden in normal review mode (cannot mix Reviewed-SHA and Skip-Reviewed-SHA)")
      }
      if (rev_any == 0) {
        fail("missing Reviewed-SHA trailer in final contiguous trailer block (check for blank lines splitting trailers); expected Reviewed-SHA: " exp_sha)
      } else if (rev_any > 1) {
        fail("duplicate Reviewed-SHA trailers found (" rev_any "); must be unique")
      } else if (rev_exact != 1) {
        fail("Reviewed-SHA trailer key must be exact case \"Reviewed-SHA\"")
      } else if (rev_vals[1] != exp_sha) {
        fail("Reviewed-SHA mismatch (expected \"" exp_sha "\", got \"" rev_vals[1] "\")")
      }
    } else {
      if (rev_any > 0) {
        fail("Reviewed-SHA trailer is forbidden in --skip-review mode (cannot mix Reviewed-SHA and Skip-Review)")
      }
      if (skip_any == 0) {
        fail("missing Skip-Review trailer in final contiguous trailer block; expected Skip-Review: " exp_phase " <reason>")
      } else if (skip_any > 1) {
        fail("duplicate Skip-Review trailers found (" skip_any "); must be unique")
      } else if (skip_exact != 1) {
        fail("Skip-Review trailer key must be exact case \"Skip-Review\"")
      } else {
        v = skip_vals[1]
        plen = length(exp_phase)
        rest = substr(v, plen + 1)
        if (substr(v, 1, plen) != exp_phase || rest !~ /^[ \t]+[^ \t]/) {
          fail("Skip-Review value must be \"" exp_phase " <non-empty-reason>\" (got \"" v "\")")
        }
      }

      if (skip_sha_any == 0) {
        fail("missing Skip-Reviewed-SHA trailer in final contiguous trailer block; expected Skip-Reviewed-SHA: " exp_sha)
      } else if (skip_sha_any > 1) {
        fail("duplicate Skip-Reviewed-SHA trailers found (" skip_sha_any "); must be unique")
      } else if (skip_sha_exact != 1) {
        fail("Skip-Reviewed-SHA trailer key must be exact case \"Skip-Reviewed-SHA\"")
      } else if (skip_sha_vals[1] != exp_sha) {
        fail("Skip-Reviewed-SHA mismatch (expected \"" exp_sha "\", got \"" skip_sha_vals[1] "\")")
      }
    }

    if (errs > 0) exit 1
    exit 0
  }
  ' || awk_rc=$?

  if [ "$awk_rc" -ne 0 ]; then
    exit 1
  fi

  printf 'OK: squash message trailers verified (phase=%s, refs=%s, mode=%s, sha=%s)\n' \
    "$PHASE" "$REFS" "$submode" "$target_sha"
  exit 0
}

verify_review_report() {
  if [ "$PHASE_SET" -eq 1 ] || [ "$REFS_SET" -eq 1 ] || [ "$REVIEWED_SHA_SET" -eq 1 ] \
     || [ "$SKIP_REVIEW" -eq 1 ] || [ "$SKIP_REVIEWED_SHA_SET" -eq 1 ] || [ "$WORKDIR_SET" -eq 1 ]; then
    printf 'Error: --review-report only accepts --expected-sha\n' >&2
    exit 2
  fi
  if [ "$EXPECTED_SHA_SET" -eq 0 ]; then
    printf 'Error: --review-report requires --expected-sha\n' >&2
    exit 2
  fi
  if ! _vt_valid_hex40 "$EXPECTED_SHA"; then
    printf 'Error: --expected-sha must be a 40-char lowercase hex SHA (got "%s")\n' "$EXPECTED_SHA" >&2
    exit 2
  fi

  REVIEW_REPORT=$(_vt_norm_path "$REVIEW_REPORT")
  if [ ! -f "$REVIEW_REPORT" ] || [ ! -r "$REVIEW_REPORT" ]; then
    printf 'Error: review report not found or not readable: %s\n' "$REVIEW_REPORT" >&2
    exit 2
  fi

  local awk_rc=0
  VT_EXPECTED_SHA="$EXPECTED_SHA" VT_BASE="$EXPECTED_BASE_SHA" LC_ALL=C awk '
  BEGIN {
    exp_sha = ENVIRON["VT_EXPECTED_SHA"]
    base = ENVIRON["VT_BASE"]
    last_nonempty = ""
    sha_count = 0
    errs = 0
    delims[1] = " "
    delims[2] = "\t"
    delims[3] = "`"
    delims[4] = "*"
    delims[5] = "\x27"
    delims[6] = "\""
    delims[7] = "("
    delims[8] = ")"
    delims[9] = "]"
    delims[10] = ","
    delims[11] = ";"
    delims[12] = "|"
    delims[13] = "（"
    delims[14] = "）"
    delims[15] = "，"
    delims[16] = "；"
    delims[17] = "。"
    delims[18] = "、"
    delims[19] = "」"
    delims[20] = "』"
    ndelims = 20
  }
  function fail(msg) {
    printf "FAIL: %s\n", msg > "/dev/stderr"
    errs++
  }
  function extract_token(rest,   s, stop, i, p) {
    s = rest
    while (s != "") {
      if (substr(s, 1, 1) ~ /^[ \t`*\x27"\[]/) {
        s = substr(s, 2)
      } else if (substr(s, 1, 3) == "「" || substr(s, 1, 3) == "『") {
        s = substr(s, 4)
      } else {
        break
      }
    }
    stop = length(s) + 1
    for (i = 1; i <= ndelims; i++) {
      p = index(s, delims[i])
      if (p > 0 && p < stop) stop = p
    }
    return substr(s, 1, stop - 1)
  }
  function record_sha(tok, lineno) {
    sha_count++
    if (("x" tok) != ("x" exp_sha)) {
      fail("line " lineno ": recorded reviewed SHA mismatch (expected \"" exp_sha "\", got \"" tok "\")")
    }
  }
  function scan_line(line, lineno,   lc, pos, sub_lc, abs_pos, best_pos, best_len, p1, p2, p3, prev, before, after, tok) {
    lc = tolower(line)
    pos = 1
    while (pos <= length(lc)) {
      sub_lc = substr(lc, pos)
      p1 = index(sub_lc, "受審 sha")
      p2 = index(sub_lc, "受審sha")
      p3 = index(sub_lc, "reviewed-sha")

      best_pos = 0
      best_len = 0
      if (p1 > 0 && (best_pos == 0 || p1 < best_pos)) { best_pos = p1; best_len = length("受審 sha") }
      if (p2 > 0 && (best_pos == 0 || p2 < best_pos)) { best_pos = p2; best_len = length("受審sha") }
      if (p3 > 0 && (best_pos == 0 || p3 < best_pos)) { best_pos = p3; best_len = length("reviewed-sha") }
      if (best_pos == 0) break

      abs_pos = pos + best_pos - 1
      # Guard against matching Reviewed-SHA inside Skip-Reviewed-SHA or word chars
      if (abs_pos > 1) {
        prev = substr(lc, abs_pos - 1, 1)
        if (best_len == length("reviewed-sha") && prev ~ /[a-z0-9_-]/) {
          pos = abs_pos + best_len
          continue
        }
        if (best_len != length("reviewed-sha") && prev ~ /[a-z0-9_]/) {
          pos = abs_pos + best_len
          continue
        }
      }

      before = substr(line, 1, abs_pos - 1)
      after = substr(line, abs_pos + best_len)
      while (after != "" && substr(after, 1, 1) ~ /^[ \t`*]/) {
        after = substr(after, 2)
      }
      if (substr(after, 1, 1) == ":") {
        tok = extract_token(substr(after, 2))
        record_sha(tok, lineno)
      } else if (substr(after, 1, 3) == "：") {
        tok = extract_token(substr(after, 4))
        record_sha(tok, lineno)
      } else if (substr(after, 1, 1) == "|" && before ~ /^[ \t]*\|[ \t`*]*$/) {
        tok = extract_token(substr(after, 2))
        record_sha(tok, lineno)
      }
      pos = abs_pos + best_len
    }
  }
  {
    line = $0
    sub(/\r$/, "", line)
    if (base != "") {
      if (line ~ /[^ \t]/) last_raw = line
      if (fence != "") {
        if (line ~ ("^[ \\t]*" fence "[ \\t]*$")) fence = ""
        next
      }
      if (match(line, /^[ \t]*(```+|~~~+)/)) {
        fence = substr(line, 1, RLENGTH)
        sub(/^[ \t]*/, "", fence)
        next
      }
      if (line ~ /^審查結論(：|:)/) verdicts++
      if (line ~ /\[阻塞([ \t]+[^]]+)?\]/ && line !~ /\[阻塞\](\*\*)?(：|:)?[ \t]*無(。)?(\*\*)?[ \t]*$/) blocked = 1
      if (line ~ /[.][A-Za-z0-9_-]+(:[0-9]+|#L[0-9]+)/ || line ~ /`[^`]+`[ \t]+(exit[ \t]+|rc=)[0-9]+/) evidence = 1
      # New reports require a complete field name, not a suffix of another label.
      field = line
      sub(/^[ \t]*([-*+][ \t]+|[0-9]+[.)][ \t]+|\|[ \t]*)?[`* \t]*/, "", field)
      if (match(tolower(field), /^(基準[ \t]*sha|base-sha|受審[ \t]*sha|reviewed-sha)[`* \t]*(：|:|\|)/)) {
        rest = substr(field, RLENGTH + 1)
        tok = extract_token(rest)
        if (tolower(field) ~ /^(基準|base-sha)/) {
          bases++
          if (("x" tok) != ("x" base)) fail("line " NR ": base SHA mismatch")
        } else {
          record_sha(tok, NR)
        }
        if (tolower(rest) ~ /(基準[ \t]*sha|base-sha|受審[ \t]*sha|reviewed-sha)[`* \t]*(：|:|\|)/)
          fail("line " NR ": expected one SHA field per line")
      }
    } else {
      scan_line(line, NR)
    }
    if (line ~ /[^ \t]/) {
      last_nonempty = line
    }
  }
  END {
    if (base != "") {
      if (bases != 1 || sha_count != 1) fail("expected one base SHA and one reviewed SHA")
      if (last_raw != last_nonempty || fence != "" || verdicts != 1) fail("expected one review verdict outside code blocks")
      if (!evidence) fail("missing file:line or command evidence")
      if (blocked && last_nonempty == "審查結論：通過") fail("unresolved blocking item")
    }
    if (last_nonempty != "審查結論：通過" && !(base != "" && last_nonempty == "審查結論：需修正")) {
      fail("last non-empty line must be strictly \"審查結論：通過\" (got \"" last_nonempty "\")")
    }
    if (sha_count == 0) {
      fail("review report does not record 受審 SHA / Reviewed-SHA (expected \"" exp_sha "\")")
    }
    if (errs > 0) exit 1
    exit 0
  }
  ' "$REVIEW_REPORT" || awk_rc=$?

  if [ "$awk_rc" -ne 0 ]; then
    exit 1
  fi

  if [ "$REVIEW_RESPONSE" -eq 1 ]; then
    printf 'OK: review response verified (expected-sha=%s)\n' "$EXPECTED_SHA"
    exit 0
  fi
  printf 'OK: review report verified (verdict=通過, expected-sha=%s)\n' "$EXPECTED_SHA"
  exit 0
}

verify_red_commit() {
  if [ "$REFS_SET" -eq 1 ] || [ "$REVIEWED_SHA_SET" -eq 1 ] || [ "$SKIP_REVIEW" -eq 1 ] \
     || [ "$SKIP_REVIEWED_SHA_SET" -eq 1 ] || [ "$EXPECTED_SHA_SET" -eq 1 ]; then
    printf 'Error: --red-commit only accepts --phase and optional --workdir\n' >&2
    exit 2
  fi
  if _vt_is_blank "$RED_COMMIT" || _vt_has_newline "$RED_COMMIT"; then
    printf 'Error: --red-commit requires a non-blank single-line revision\n' >&2
    exit 2
  fi
  if [ "$PHASE_SET" -eq 0 ] || _vt_is_blank "$PHASE" || _vt_has_newline "$PHASE"; then
    printf 'Error: --red-commit requires a non-blank single-line --phase\n' >&2
    exit 2
  fi

  WORKDIR=$(_vt_norm_path "$WORKDIR")
  if [ ! -d "$WORKDIR" ]; then
    printf 'Error: workdir does not exist: %s\n' "$WORKDIR" >&2
    exit 2
  fi
  if ! git -C "$WORKDIR" rev-parse --git-dir >/dev/null 2>&1; then
    printf 'Error: workdir is not a valid git repository: %s\n' "$WORKDIR" >&2
    exit 2
  fi

  local resolved_sha=""
  if ! resolved_sha=$(git -C "$WORKDIR" rev-parse --verify --quiet "${RED_COMMIT}^{commit}" 2>/dev/null) || [ -z "$resolved_sha" ]; then
    printf 'Error: invalid commit revision "%s" in %s\n' "$RED_COMMIT" "$WORKDIR" >&2
    exit 2
  fi

  local raw_phase rc=0
  raw_phase=$(git -C "$WORKDIR" log -1 --format='%(trailers:key=Phase,valueonly,separator=%x1e)' "$resolved_sha") || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf 'Error: git log failed for commit %s (exit %d)\n' "$resolved_sha" "$rc" >&2
    exit 2
  fi

  local awk_rc=0
  printf '%s\n' "$raw_phase" | tr -d '\r' | VT_PHASE="$PHASE" VT_COMMIT="$resolved_sha" LC_ALL=C awk '
  BEGIN {
    sep = sprintf("%c", 30)
    expected = ENVIRON["VT_PHASE"]
    commit = ENVIRON["VT_COMMIT"]
    raw = ""
  }
  {
    if (NR == 1) raw = $0
    else raw = raw "\n" $0
  }
  END {
    if (raw == "") {
      printf "FAIL: red commit %s has no Phase trailer (expected: Phase: %s)\n", commit, expected > "/dev/stderr"
      exit 1
    }
    cnt = split(raw, arr, sep)
    if (cnt != 1) {
      printf "FAIL: red commit %s has %d Phase trailers (must be unique: Phase: %s)\n", commit, cnt, expected > "/dev/stderr"
      exit 1
    }
    val = arr[1]
    gsub(/^[ \t]+|[ \t]+$/, "", val)
    if (val == "") {
      printf "FAIL: red commit %s has empty Phase trailer (expected: Phase: %s)\n", commit, expected > "/dev/stderr"
      exit 1
    }
    if (val != expected) {
      printf "FAIL: red commit %s Phase trailer mismatch (expected \"%s\", got \"%s\")\n", commit, expected, val > "/dev/stderr"
      exit 1
    }
    exit 0
  }
  ' || awk_rc=$?

  if [ "$awk_rc" -ne 0 ]; then
    exit 1
  fi

  printf 'OK: red commit Phase trailer verified (commit=%s, phase=%s)\n' "$resolved_sha" "$PHASE"
  exit 0
}

if [ "$MSG_FILE_SET" -eq 1 ]; then
  verify_msg_file
elif [ "$REVIEW_REPORT_SET" -eq 1 ]; then
  verify_review_report
else
  verify_red_commit
fi
