#!/usr/bin/env bash
set -euo pipefail

# 避免 macOS BSD awk 在 UTF-8 locale 下因 strcoll() 將不同中文標題判為相等，並確保 length()/index()/substr() 位移一致
export LC_ALL=C

usage() {
  echo "Usage: $0 <request|milestones|handover|audit|review-pack|skip|research-synthesis> <file-path> [--workdir <dir> [--base-ref <ref>]]" >&2
}

WORKDIR=""
WORKDIR_SET=0
BASE_REF=""
BASE_REF_SET=0
POS_COUNT=0
POS1=""
POS2=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --workdir)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Error: --workdir requires a non-empty directory path" >&2
        exit 2
      fi
      WORKDIR="$2"
      WORKDIR_SET=1
      shift 2
      ;;
    --workdir=*)
      WORKDIR="${1#--workdir=}"
      if [[ -z "$WORKDIR" ]]; then
        echo "Error: --workdir requires a non-empty directory path" >&2
        exit 2
      fi
      WORKDIR_SET=1
      shift
      ;;
    --base-ref)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "Error: --base-ref requires a non-empty git ref" >&2
        exit 2
      fi
      BASE_REF="$2"
      BASE_REF_SET=1
      shift 2
      ;;
    --base-ref=*)
      BASE_REF="${1#--base-ref=}"
      if [[ -z "$BASE_REF" ]]; then
        echo "Error: --base-ref requires a non-empty git ref" >&2
        exit 2
      fi
      BASE_REF_SET=1
      shift
      ;;
    --*)
      echo "Error: unknown option: $1" >&2
      exit 2
      ;;
    *)
      POS_COUNT=$((POS_COUNT + 1))
      if [[ "$POS_COUNT" -eq 1 ]]; then
        POS1="$1"
      elif [[ "$POS_COUNT" -eq 2 ]]; then
        POS2="$1"
      else
        echo "Error: unexpected positional argument: $1" >&2
        usage
        exit 2
      fi
      shift
      ;;
  esac
done

if [[ "$POS_COUNT" -ne 2 ]]; then
  usage
  if [[ "$WORKDIR_SET" -eq 1 || "$BASE_REF_SET" -eq 1 ]]; then
    exit 2
  fi
  exit 1
fi

KIND="$POS1"
FILE="$POS2"

if [[ "$WORKDIR_SET" -eq 1 || "$BASE_REF_SET" -eq 1 ]]; then
  if [[ "$KIND" != "skip" ]]; then
    echo "Error: --workdir and --base-ref are only supported for artifact kind 'skip', got: $KIND" >&2
    exit 2
  fi
  if [[ "$BASE_REF_SET" -eq 1 && "$WORKDIR_SET" -eq 0 ]]; then
    echo "Error: --base-ref requires --workdir" >&2
    exit 2
  fi
  if [[ ! -d "$WORKDIR" ]]; then
    echo "Error: --workdir is not an existing directory: $WORKDIR" >&2
    exit 2
  fi
  IN_WT="$(git -C "$WORKDIR" rev-parse --is-inside-work-tree 2>/dev/null || true)"
  if [[ "$IN_WT" != "true" ]]; then
    echo "Error: --workdir is not a git repository: $WORKDIR" >&2
    exit 2
  fi
  if [[ "$BASE_REF_SET" -eq 1 ]]; then
    if ! git -C "$WORKDIR" rev-parse --verify --quiet "${BASE_REF}^{commit}" >/dev/null 2>&1; then
      echo "Error: --base-ref is not a valid commit in $WORKDIR: $BASE_REF" >&2
      exit 2
    fi
  fi
fi

if [[ ! -f "$FILE" || ! -s "$FILE" ]]; then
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

extract_section() {
  local heading="$1"
  awk -v h="$heading" '
    { sub(/\r$/, "") }
    $0 == h { in_sec = 1; next }
    in_sec && /^## / { exit }
    in_sec { print }
  ' "$FILE"
}

require_nonempty_section() {
  local heading="$1"
  local content
  content="$(extract_section "$heading" | awk 'NF { found = 1; exit } END { print (found ? 1 : 0) }')"
  if [[ "$content" -ne 1 ]]; then
    echo "Error: section '$heading' must not be empty in $FILE" >&2
    exit 1
  fi
}

check_milestones_detail() {
  # Validate Plan-Audit-Status if present
  if grep -Fq "Plan-Audit-Status:" "$FILE"; then
    awk '
      { sub(/\r$/, "") }
      /Plan-Audit-Status:/ {
        line = $0
        sub(/^[[:space:]]*([-*][[:space:]]+)?(\*\*)?Plan-Audit-Status(\*\*)?:[[:space:]]*/, "", line)
        if (line != "reviewed" && line != "unreviewed (user-override)") {
          printf "Error: invalid Plan-Audit-Status value: %s\n", line > "/dev/stderr"
          exit 1
        }
      }
    ' "$FILE"
  fi

  # Validate each ### M<N>: / ### M<N>.5: section
  awk '
    function flush_milestone() {
      if (!in_m) return
      if (is_half) {
        if (!has_subtasks) {
          printf "Error: half-number milestone \"%s\" must include non-empty - **子任務** entries\n", header > "/dev/stderr"
          err = 1
        }
      } else {
        if (!has_subtasks && !(has_goal && has_verify)) {
          printf "Error: milestone \"%s\" must include - **子任務** or both - **目標** and - **自動化驗收指令**\n", header > "/dev/stderr"
          err = 1
        }
      }
    }
    { sub(/\r$/, "") }
    /^### M[0-9]+(\.[0-9]+)?:/ {
      flush_milestone()
      if (err) exit 1
      count++
      in_m = 1
      header = $0
      is_half = ($0 ~ /^### M[0-9]+\.[0-9]+:/) ? 1 : 0
      has_subtasks = 0
      has_goal = 0
      has_verify = 0
      in_subtask = 0
      next
    }
    /^## / || /^### / {
      flush_milestone()
      if (err) exit 1
      in_m = 0
      in_subtask = 0
      next
    }
    in_m {
      if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*目標\*\*(：|:)/) {
        in_subtask = 0
        val = $0
        sub(/^[[:space:]]*-[[:space:]]*\*\*目標\*\*(：|:)[[:space:]]*/, "", val)
        if (length(val) > 0) has_goal = 1
        next
      }
      if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*自動化驗收指令\*\*(：|:)/) {
        in_subtask = 0
        val = $0
        sub(/^[[:space:]]*-[[:space:]]*\*\*自動化驗收指令\*\*(：|:)[[:space:]]*/, "", val)
        if (length(val) > 0) has_verify = 1
        next
      }
      if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*子任務\*\*(：|:)/) {
        in_subtask = 1
        val = $0
        sub(/^[[:space:]]*-[[:space:]]*\*\*子任務\*\*(：|:)[[:space:]]*/, "", val)
        if (length(val) > 0) has_subtasks = 1
        next
      }
      if ($0 ~ /^[[:space:]]*-[[:space:]]*\*\*[^*]+\*\*(：|:)/) {
        in_subtask = 0
        next
      }
      if (in_subtask && $0 ~ /^[[:space:]]*([-*]|[0-9]+\.)[[:space:]]+[^[:space:]]/) {
        has_subtasks = 1
      }
    }
    END {
      flush_milestone()
      if (err) exit 1
      if (count == 0) {
        print "Error: milestones.md must contain at least one ### M<N>: section" > "/dev/stderr"
        exit 1
      }
    }
  ' "$FILE"
}

check_audit_detail() {
  if grep -Eiq 'Plan-Audit-Status.*unreviewed|unreviewed \(user-override\)' "$FILE"; then
    echo "Error: unreviewed plan override cannot be treated as a valid audit report in $FILE" >&2
    exit 1
  fi

  local last_line
  last_line="$(awk 'NF { line = $0 } END { print line }' "$FILE" | tr -d '\r')"
  if [[ "$last_line" != "審計結論：通過" && "$last_line" != "審計結論：需修正" ]]; then
    echo "Error: audit report last non-empty line must be '審計結論：通過' or '審計結論：需修正', got: '$last_line'" >&2
    exit 1
  fi

  # Every [阻塞] item (list item or heading, outside fenced code blocks) must include
  # structured, locatable evidence within its block (item + indented continuation
  # lines for list items; section body until next heading/top-level list item for headings):
  # (A) explicit file path with line/range/anchor, or backticked file path + line number; or
  # (B) explicit label (證據：/命令：/實測：) + backticked command (containing space, /, -, or .)
  #     paired with an explicit numeric exit code outside backticks.
  # Empty placeholders (e.g. [阻塞] 無) are exempt only when verdict is 審計結論：通過
  # and the block contains no non-blank continuation lines.
  awk -v verdict="$last_line" '
    function is_heading(s) {
      return (s ~ /^[[:space:]]*##?#?#?#?#?[[:space:]]+/)
    }
    function is_top_list(s) {
      return (s ~ /^([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)/)
    }
    function is_list_item(s) {
      return (s ~ /^[[:space:]]*([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)/)
    }
    function is_tagged_finding_list(s) {
      return (!is_heading(s) && s ~ /^[[:space:]]*([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)(\*\*)?\[(阻塞|建議|領域提醒)([[:space:]]+[^]]+)?\]/)
    }
    function is_section_heading(s,    tmp, k) {
      if (s ~ /^[[:space:]]*(#+[[:space:]]+|\*\*|[1-4][.)][[:space:]]+)/) {
        tmp = s
        sub(/^[[:space:]]*(#+[[:space:]]+)?(\*\*)?([1-4][.)][[:space:]]+)?(\*\*)?/, "", tmp)
        for (k = 1; k <= 4; k++) {
          if (match(tmp, "^" title[k] "(（.*）)?(\\*\\*)?[[:space:]]*(:|：|$)")) {
            return 1
          }
        }
      }
      return 0
    }
    function is_audit_boundary(s) {
      return (is_heading(s) || is_section_heading(s) || s ~ /^審計結論(：|:)/)
    }
    function is_blocking_heading(s) {
      return (is_heading(s) && index(s, "[阻塞]") > 0)
    }
    function is_pure_blocking_category_heading(s,    tmp) {
      if (!is_heading(s)) return 0
      tmp = s
      sub(/^[[:space:]]*#+[[:space:]]+/, "", tmp)
      sub(/[[:space:]]+$/, "", tmp)
      sub(/^(\*\*)?\[阻塞\](\*\*)?([[:space:]]*(：|:))?[[:space:]]*(阻塞(問題|項目|項|清單))?(\*\*)?[[:space:]]*(：|:)?$/, "", tmp)
      return (tmp == "") ? 1 : 0
    }
    function is_blocking_list(s) {
      return (!is_heading(s) && s ~ /^[[:space:]]*([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)?(\*\*)?\[阻塞\]/)
    }
    function is_plain_empty_placeholder(s,    tmp, ls, kw, rem, open_p, close_p, p, tail) {
      tmp = s
      sub(/^[[:space:]]+/, "", tmp)
      sub(/[[:space:]]+$/, "", tmp)
      sub(/^([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)/, "", tmp)
      sub(/^\*\*/, "", tmp)
      sub(/(\*\*)?$/, "", tmp)
      ls = tolower(tmp)
      kw = "(無阻塞問題|無阻塞項目|無阻塞項|無阻塞|無發現|無|none|n/a)"
      if (ls ~ ("^" kw "(。|\\.)?(\\*\\*)?$")) return 1
      if (ls ~ ("^" kw "(。|\\.)(\\*\\*)?[[:space:]]*[^[:space:]].*$")) return 1
      if (ls ~ ("^" kw "[[:space:]]*(（|\\()")) {
        rem = ls
        sub(("^" kw "[[:space:]]*"), "", rem)
        open_p = (substr(rem, 1, 1) == "(") ? "(" : "（"
        close_p = (open_p == "(") ? ")" : "）"
        if (substr(rem, 1, length(open_p)) == open_p) {
          p = index(rem, close_p)
          if (p > length(open_p) + 1) {
            tail = substr(rem, p + length(close_p))
            if (tail ~ /^((。|\.)?(\*\*)?)$/) return 1
          }
        }
      }
      return 0
    }
    function line_indent(s,    i, c, n) {
      n = 0
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == " ") n++
        else if (c == "\t") n += 4
        else break
      }
      return n
    }
    function has_path_evidence(txt,    rest, i1, i2, span, has_bt_path, has_line_ind) {
      if (txt ~ /[A-Za-z0-9_.\/-]+\.[A-Za-z0-9_-]+(:[0-9]+(-[0-9]+)?|#[Ll]?[0-9]+)/) {
        return 1
      }
      has_bt_path = 0
      rest = txt
      while ((i1 = index(rest, "`")) > 0) {
        rest = substr(rest, i1 + 1)
        i2 = index(rest, "`")
        if (i2 == 0) break
        span = substr(rest, 1, i2 - 1)
        rest = substr(rest, i2 + 1)
        if (span !~ /[[:space:]]/ && span ~ /[A-Za-z0-9_]/ && index(span, "..") == 0) {
          if (index(span, "/") > 0 || span ~ /\.[A-Za-z0-9_-]+/) {
            has_bt_path = 1
            break
          }
        }
      }
      if (!has_bt_path) return 0
      has_line_ind = (txt ~ /(:[0-9]+|第[[:space:]]*[0-9]+[[:space:]]*行|[Ll]ine[[:space:]]+[0-9]+)/)
      return has_line_ind
    }
    function has_cmd_evidence(txt,    rest, i1, i2, out_seg, span, outside, saw_marker, has_cmd, has_rc) {
      outside = ""
      saw_marker = 0
      has_cmd = 0
      rest = txt
      while ((i1 = index(rest, "`")) > 0) {
        out_seg = substr(rest, 1, i1 - 1)
        outside = outside " " out_seg
        if (out_seg ~ /(證據|命令|實測)(\*\*)?(：|:)/) {
          saw_marker = 1
        }
        rest = substr(rest, i1 + 1)
        i2 = index(rest, "`")
        if (i2 == 0) {
          outside = outside " " rest
          rest = ""
          break
        }
        span = substr(rest, 1, i2 - 1)
        rest = substr(rest, i2 + 1)
        if (saw_marker && span ~ /[^[:space:]]/ && (span ~ /[[:space:]]/ || index(span, "/") > 0 || index(span, "-") > 0 || index(span, ".") > 0)) {
          has_cmd = 1
        }
      }
      outside = outside " " rest
      if (!saw_marker || !has_cmd) return 0
      has_rc = (outside ~ /(^|[^A-Za-z0-9_])(exit[[:space:]]+[0-9]+|exit[[:space:]]+code([[:space:]]|:|=)*[0-9]+|rc=[0-9]+|退出碼([[:space:]]|:|：)*[0-9]+)([^A-Za-z0-9_]|$)/)
      return has_rc
    }
    function fence_prefix_len(s, ch,    tmp, flen) {
      tmp = s
      sub(/^[[:space:]]*/, "", tmp)
      flen = 0
      while (substr(tmp, flen + 1, 1) == ch) flen++
      return flen
    }
    function has_raw_body_after(kind, idx, base_ind,    r, saw_blank) {
      saw_blank = 0
      for (r = idx + 1; r <= n; r++) {
        if (is_blank[r]) {
          saw_blank = 1
          continue
        }
        if (is_fence[r]) {
          if (kind == "heading") return 1
          if (!saw_blank || indent[r] > base_ind) return 1
          return 0
        }
        if (kind == "heading") {
          if (is_audit_boundary(lines[r]) || is_tagged_finding_list(lines[r]) || is_blocking_heading(lines[r]) || is_blocking_list(lines[r])) {
            return 0
          }
          return 1
        }
        if (is_audit_boundary(lines[r]) || is_top_list(lines[r]) || is_blocking_heading(lines[r]) || is_blocking_list(lines[r]) || is_tagged_finding_list(lines[r])) {
          return 0
        }
        if (indent[r] <= base_ind && is_list_item(lines[r])) return 0
        if (!saw_blank || indent[r] > base_ind) return 1
        return 0
      }
      return 0
    }
    function is_empty_kw_or_paren(ls, allow_summary, strict_note,    kw, rem, open_p, close_p, p, tail, inner, empty_note) {
      # Keep multi-byte UTF-8 punctuation out of [...] under LC_ALL=C.
      kw = "(無阻塞問題|無阻塞項目|無阻塞項|無阻塞|無發現|無|none|n/a)"
      empty_note = "(((本輪|本次|此輪|目前|本階段|審查|審計)[[:space:]]*)?(無阻塞問題|無阻塞項目|無阻塞項|無阻塞|無發現|無任何阻塞(問題|項目|項)?|未發現(任何)?阻塞(問題|項目|項)?|未見(任何)?阻塞(問題|項目|項)?|查無(任何)?阻塞(問題|項目|項)?|無)|none|n/a|no[[:space:]]+(blocking[[:space:]]+)?issues?|no[[:space:]]+blockers?)"
      if (ls ~ ("^" kw "(。|\\.)?(\\*\\*)?$")) return 1
      if (allow_summary && ls ~ ("^" kw "(。|\\.)(\\*\\*)?[[:space:]]*[^[:space:]].*$")) return 1

      if (ls ~ /^(（|\()/) {
        open_p = (substr(ls, 1, 1) == "(") ? "(" : "（"
        close_p = (open_p == "(") ? ")" : "）"
        p = index(ls, close_p)
        if (p > length(open_p)) {
          inner = substr(ls, length(open_p) + 1, p - length(open_p) - 1)
          sub(/^[[:space:]]+/, "", inner)
          sub(/[[:space:]]+$/, "", inner)
          tail = substr(ls, p + length(close_p))
          if (inner ~ ("^" kw "(。|\\.)?$") && tail ~ /^(\*\*)?(。|\.)?(\*\*)?$/) return 1
        }
        return 0
      }

      if (ls ~ ("^" kw "[[:space:]]*(（|\\()")) {
        rem = ls
        sub(("^" kw "[[:space:]]*"), "", rem)
        open_p = (substr(rem, 1, 1) == "(") ? "(" : "（"
        close_p = (open_p == "(") ? ")" : "）"
        if (substr(rem, 1, length(open_p)) == open_p) {
          p = index(rem, close_p)
          if (p > length(open_p) + 1) {
            tail = substr(rem, p + length(close_p))
            if (tail ~ /^(\*\*)?(。|\.)?(\*\*)?$/) {
              if (!strict_note) return 1
              inner = substr(rem, length(open_p) + 1, p - length(open_p) - 1)
              sub(/^[[:space:]]+/, "", inner)
              sub(/[[:space:]]+$/, "", inner)
              if (inner ~ ("^" empty_note "(。|\\.)?$")) return 1
            }
          }
        }
      }
      return 0
    }
    function is_empty_table_cell_value(cell,    c, lc) {
      c = cell
      sub(/^[[:space:]]+/, "", c)
      sub(/[[:space:]]+$/, "", c)
      sub(/^\*\*/, "", c)
      sub(/\*\*$/, "", c)
      sub(/^[[:space:]]+/, "", c)
      sub(/[[:space:]]+$/, "", c)
      if (c == "") return 2
      lc = tolower(c)
      # Keep multi-byte UTF-8 punctuation out of [...] under LC_ALL=C.
      if (lc ~ /^(—|–|-|--)$/) return 1
      return is_empty_kw_or_paren(lc, 0, 1)
    }
    function is_empty_blocking_table_row(idx, line, sec, v,    row, ncells, cells, ci, res, has_val, r) {
      if (v != "審計結論：通過" || sec != 3) return 0
      if (line !~ /^[[:space:]]*\|/) return 0
      row = line
      sub(/^[[:space:]]*\|/, "", row)
      sub(/\|[[:space:]]*$/, "", row)
      ncells = split(row, cells, "|")
      if (ncells < 2) return 0
      sub(/^[[:space:]]+/, "", cells[1])
      sub(/[[:space:]]+$/, "", cells[1])
      if (cells[1] !~ /^(\*\*)?\[阻塞\](\*\*)?([[:space:]]*(阻塞)?(問題|項目|項|清單))?(\*\*)?([[:space:]]*(：|:))?$/) {
        return 0
      }
      has_val = 0
      for (ci = 2; ci <= ncells; ci++) {
        res = is_empty_table_cell_value(cells[ci])
        if (res == 0) return 0
        if (res == 1) has_val = 1
      }
      if (!has_val) return 0
      for (r = idx + 1; r <= n; r++) {
        if (is_blank[r]) break
        if (is_fence[r]) return 0
        if (is_audit_boundary(lines[r]) || is_tagged_finding_list(lines[r]) || is_blocking_heading(lines[r]) || is_blocking_list(lines[r])) {
          break
        }
        if (lines[r] ~ /^[[:space:]]*\|/) continue
        return 0
      }
      return 1
    }
    function is_empty_blocking_negation_line(idx, line, sec, v,    t) {
      if (v != "審計結論：通過" || sec != 3) return 0
      if (has_raw_body_after("item", idx, indent[idx])) return 0
      t = line
      sub(/^[[:space:]]+/, "", t)
      sub(/[[:space:]]+$/, "", t)
      sub(/^([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)/, "", t)
      sub(/^\*\*/, "", t)
      sub(/\*\*$/, "", t)
      sub(/^[[:space:]]+/, "", t)
      sub(/[[:space:]]+$/, "", t)
      return (t ~ /^((本輪|本次|此輪|目前|本階段|審查|審計)[[:space:]]*)?(無(任何)?|沒有(任何)?|並無(任何)?|未發現(任何)?|未見(任何)?|查無(任何)?|均無(任何)?|皆無(任何)?)[[:space:]]*(\*\*)?\[阻塞\](\*\*)?([[:space:]]*(阻塞)?(問題|項目|項|清單))?(\*\*)?[[:space:]]*(。|\.)?$/) ? 1 : 0
    }
    function is_empty_blocking_placeholder(kind, idx, base_ind, header, block, v,    nlines, blines, bi, s, has_cat) {
      if (v != "審計結論：通過") return 0
      if (has_raw_body_after(kind, idx, base_ind)) return 0
      nlines = split(block, blines, "\n")
      for (bi = 2; bi <= nlines; bi++) {
        if (blines[bi] !~ /^[[:space:]]*$/) return 0
      }

      s = header
      sub(/^[[:space:]]+/, "", s)
      sub(/[[:space:]]+$/, "", s)
      if (s ~ /^#+[[:space:]]+/) {
        sub(/^#+[[:space:]]+/, "", s)
      } else {
        sub(/^([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)/, "", s)
      }
      sub(/^(\*\*)?\[阻塞\](\*\*)?([[:space:]]*(：|:))?(\*\*)?[[:space:]]*(\*\*)?/, "", s)
      has_cat = sub(/^(阻塞)?(問題|項目|項|清單)(\*\*)?[[:space:]]*((：|:)[[:space:]]*)?(\*\*)?[[:space:]]*/, "", s)
      return is_empty_kw_or_paren(tolower(s), has_cat ? 0 : 1, has_cat ? 1 : 0)
    }
    function check_block_evidence(kind, line_no, base_ind, header, block) {
      if (is_empty_blocking_placeholder(kind, line_no, base_ind, header, block, verdict)) return
      if (verdict == "審計結論：通過") {
        printf "Error: audit pass conflicts with blocking %s at line %d\n", kind, line_no > "/dev/stderr"
        exit 1
      }
      if (!has_path_evidence(block) && !has_cmd_evidence(block)) {
        printf "Error: audit blocking %s at line %d missing structured evidence (examples: scripts/foo.sh:42 or 證據：\`bash tests/run.sh\` exit 1): %s\n", kind, line_no, header > "/dev/stderr"
        exit 1
      }
    }
    {
      sub(/\r$/, "")
      lines[NR] = $0
    }
    END {
      n = NR
      in_fence = 0
      fence_ch = ""
      fence_len = 0
      for (i = 1; i <= n; i++) {
        s = lines[i]
        is_blank[i] = (s ~ /^[[:space:]]*$/) ? 1 : 0
        indent[i] = line_indent(s)
        if (!in_fence) {
          if (s ~ /^[[:space:]]*```/) {
            in_fence = 1; fence_ch = "`"; fence_len = fence_prefix_len(s, "`"); is_fence[i] = 1
          } else if (s ~ /^[[:space:]]*~~~/) {
            in_fence = 1; fence_ch = "~"; fence_len = fence_prefix_len(s, "~"); is_fence[i] = 1
          } else {
            is_fence[i] = 0
          }
        } else {
          is_fence[i] = 1
          tmp = s; sub(/^[[:space:]]*/, "", tmp); sub(/[[:space:]]+$/, "", tmp)
          if (length(tmp) >= fence_len) {
            only_ch = 1
            for (k = 1; k <= length(tmp); k++) {
              if (substr(tmp, k, 1) != fence_ch) { only_ch = 0; break }
            }
            if (only_ch) {
              in_fence = 0; fence_ch = ""; fence_len = 0
            }
          }
        }
      }

      # Only actual report text counts, never fenced examples.
      title[1] = "(審查範圍與依據|Scope)"
      title[2] = "(驗收標準逐項核對|AC)"
      title[3] = "(問題清單(與(雙層(阻塞)?判定|(前輪)?對抗查證))?|Issues)"
      title[4] = "(未驗證項目與原因|(本輪|本次)(獨立)?(驗證|實測)與未驗證項目|Unverified)"
      for (i = 1; i <= n; i++) {
        if (is_fence[i]) continue
        s = lines[i]
        if (s ~ /^審計結論(：|:)/) {
          verdicts++
          continue
        }
        if (s ~ /^[[:space:]]*(#+[[:space:]]+|\*\*|[1-4][.)][[:space:]]+)/) {
          sub(/^[[:space:]]*(#+[[:space:]]+)?(\*\*)?([1-4][.)][[:space:]]+)?(\*\*)?/, "", s)
          for (k = 1; k <= 4; k++) {
            if (match(s, "^" title[k] "(（.*）)?(\\*\\*)?[[:space:]]*(:|：|$)")) {
              if (k != section + 1) {
                print "Error: duplicate or out-of-order audit section" > "/dev/stderr"
                exit 1
              }
              section = k
              s = substr(s, RLENGTH + 1)
              # Only strip the section title for an inline blocking item.
              if (section == 3 && is_blocking_list(s)) lines[i] = s
              break
            }
          }
        }
        if (s ~ /[^[:space:]*#.-]/) body[section] = 1
        if (section == 2 && (has_path_evidence(s) || has_cmd_evidence(s))) ac_evidence = 1
        if (verdict == "審計結論：通過" && !is_blocking_list(lines[i]) &&
            !is_blocking_heading(lines[i]) &&
            (section == 3 || s ~ /^[[:space:]]*\|/ || s ~ /^[[:space:]]*([-*+][[:space:]]+|[0-9]+[.)][[:space:]]+)?(\*\*)?\[阻塞/) &&
            s ~ /\[阻塞([[:space:]]+[^]]+)?\]/ &&
            !is_empty_blocking_table_row(i, lines[i], section, verdict) &&
            !is_empty_blocking_negation_line(i, lines[i], section, verdict)) {
          printf "Error: audit pass conflicts with blocking item at line %d\n", i > "/dev/stderr"
          exit 1
        }
        if (is_pure_blocking_category_heading(lines[i])) {
          if (verdict == "審計結論：通過") {
            for (j = i + 1; j <= n; j++) {
              if (is_fence[j]) {
                printf "Error: audit pass conflicts with blocking heading at line %d\n", i > "/dev/stderr"
                exit 1
              }
              if (is_audit_boundary(lines[j])) break
              if (is_blank[j]) continue
              if (is_tagged_finding_list(lines[j]) && !is_blocking_list(lines[j])) break
              if (is_blocking_list(lines[j])) {
                if (!is_empty_blocking_placeholder("item", j, indent[j], lines[j], lines[j], verdict)) {
                  printf "Error: audit pass conflicts with blocking heading at line %d\n", i > "/dev/stderr"
                  exit 1
                }
                continue
              }
              if (!is_plain_empty_placeholder(lines[j])) {
                printf "Error: audit pass conflicts with blocking heading at line %d\n", i > "/dev/stderr"
                exit 1
              }
            }
          } else {
            cat_items = 0
            prose_block = ""
            j = i + 1
            while (j <= n) {
              if (is_fence[j]) {
                j++
                continue
              }
              if (is_audit_boundary(lines[j])) break
              if (is_tagged_finding_list(lines[j]) && !is_blocking_list(lines[j])) break
              if (is_list_item(lines[j])) {
                cat_items++
                if (is_blocking_list(lines[j])) {
                  base_ind = indent[j]
                  j++
                  while (j <= n) {
                    if (is_fence[j]) {
                      if (indent[j] <= base_ind) break
                      j++
                      continue
                    }
                    if (is_audit_boundary(lines[j])) break
                    if (is_tagged_finding_list(lines[j]) || is_blocking_list(lines[j])) break
                    if (is_blank[j]) {
                      k = j + 1
                      while (k <= n && (is_blank[k] || (is_fence[k] && indent[k] > base_ind))) k++
                      if (k <= n && !is_fence[k] && indent[k] > base_ind && !is_audit_boundary(lines[k]) && !is_tagged_finding_list(lines[k]) && !is_blocking_list(lines[k])) {
                        j++
                        continue
                      }
                      break
                    }
                    if (indent[j] <= base_ind) break
                    j++
                  }
                  continue
                } else {
                  item_line = j
                  base_ind = indent[j]
                  item_block = lines[j]
                  j++
                  while (j <= n) {
                    if (is_fence[j]) {
                      if (indent[j] <= base_ind) break
                      j++
                      continue
                    }
                    if (is_audit_boundary(lines[j])) break
                    if (is_tagged_finding_list(lines[j]) || is_blocking_list(lines[j])) break
                    if (is_blank[j]) {
                      k = j + 1
                      while (k <= n && (is_blank[k] || (is_fence[k] && indent[k] > base_ind))) k++
                      if (k <= n && !is_fence[k] && indent[k] > base_ind && !is_audit_boundary(lines[k]) && !is_tagged_finding_list(lines[k]) && !is_blocking_list(lines[k])) {
                        j++
                        continue
                      }
                      break
                    }
                    if (indent[j] <= base_ind) break
                    item_block = item_block "\n" lines[j]
                    j++
                  }
                  check_block_evidence("item", item_line, base_ind, lines[item_line], item_block)
                  continue
                }
              }
              if (!is_blank[j]) {
                if (prose_block == "") prose_block = lines[j]
                else prose_block = prose_block "\n" lines[j]
              }
              j++
            }
            if (cat_items == 0) {
              if (prose_block != "") {
                check_block_evidence("heading", i, 0, lines[i], lines[i] "\n" prose_block)
              } else {
                check_block_evidence("heading", i, 0, lines[i], lines[i])
              }
            }
          }
        } else if (is_blocking_heading(lines[i])) {
          block = lines[i]
          for (j = i + 1; j <= n; j++) {
            if (is_fence[j]) continue
            if (is_audit_boundary(lines[j]) || is_tagged_finding_list(lines[j]) || is_blocking_list(lines[j])) break
            block = block "\n" lines[j]
          }
          check_block_evidence("heading", i, 0, lines[i], block)
        } else if (is_blocking_list(lines[i])) {
          base_ind = indent[i]
          block = lines[i]
          j = i + 1
          while (j <= n) {
            if (is_fence[j]) {
              if (indent[j] <= base_ind) break
              j++
              continue
            }
            if (is_audit_boundary(lines[j]) || is_blocking_heading(lines[j]) || is_blocking_list(lines[j]) || is_tagged_finding_list(lines[j])) break
            if (is_blank[j]) {
              k = j + 1
              while (k <= n && (is_blank[k] || (is_fence[k] && indent[k] > base_ind))) k++
              if (k <= n && !is_fence[k] && indent[k] > base_ind && !is_audit_boundary(lines[k]) && !is_tagged_finding_list(lines[k]) && !is_blocking_list(lines[k])) {
                j++
                continue
              }
              break
            }
            if (indent[j] <= base_ind) break
            block = block "\n" lines[j]
            j++
          }
          check_block_evidence("item", i, base_ind, lines[i], block)
        }
      }
      if (in_fence || verdicts != 1) {
        print "Error: expected one audit verdict outside code blocks" > "/dev/stderr"
        exit 1
      }
      for (k = 1; k <= 4; k++) {
        if (!body[k]) {
          printf "Error: missing or empty audit section %s\n", title[k] > "/dev/stderr"
          exit 1
        }
      }
      if (verdict == "審計結論：通過" && !ac_evidence) {
        print "Error: passing audit lacks acceptance evidence (file:line or labeled command + exit code)" > "/dev/stderr"
        exit 1
      }
    }
  ' "$FILE"
}

check_skip_detail() {
  local emit_paths="${1:-0}"
  require_heading "## 跳過理由"
  require_heading "## 變更檔案清單"
  require_heading "## 自核證據"
  require_nonempty_section "## 跳過理由"
  require_nonempty_section "## 變更檔案清單"
  require_nonempty_section "## 自核證據"

  awk -v emit_paths="$emit_paths" '
    function rindex(str, delim,    pos, idx, rest, offset, dlen) {
      pos = 0
      offset = 0
      dlen = length(delim)
      rest = str
      while ((idx = index(rest, delim)) > 0) {
        pos = offset + idx
        offset = pos + dlen - 1
        rest = substr(str, offset + 1)
      }
      return pos
    }
    function is_valid_note(inner) {
      if (index(inner, "(") > 0 || index(inner, ")") > 0) return 0
      if (index(inner, "（") > 0 || index(inner, "）") > 0) return 0
      if (index(inner, "`") > 0 || index(inner, "/") > 0 || index(inner, "\\") > 0) return 0
      if (index(inner, ",") > 0 || index(inner, ";") > 0 || index(inner, "、") > 0) return 0
      if (inner ~ /\.[A-Za-z0-9_]+/) return 0
      return 1
    }
    function strip_trailing_note(entry, open_d, close_d,    elen, olen, clen, open_pos, before, prev_ch, note_inner) {
      elen = length(entry)
      olen = length(open_d)
      clen = length(close_d)
      if (elen <= clen || substr(entry, elen - clen + 1) != close_d) return entry
      open_pos = rindex(entry, open_d)
      if (open_pos <= 1) return entry
      before = substr(entry, 1, open_pos - 1)
      prev_ch = substr(before, length(before), 1)
      if (prev_ch != "`" && prev_ch !~ /^[[:space:]]$/) return entry
      note_inner = substr(entry, open_pos + olen, elen - open_pos - olen - clen + 1)
      if (!is_valid_note(note_inner)) {
        printf "Error: skip audit rejected (line %d): invalid trailing note or multi-path content: %s\n", NR, entry > "/dev/stderr"
        err = 1
        exit 1
      }
      sub(/[[:space:]]+$/, "", before)
      return before
    }
    {
      sub(/\r$/, "")
      if ($0 == "## 變更檔案清單") { in_sec = 1; next }
      if (in_sec && /^## /) { exit }
      if (!in_sec) next

      if ($0 ~ /^[[:space:]]*$/) next

      if ($0 !~ /^[[:space:]]*[-*]([[:space:]]+.*)?$/) {
        printf "Error: skip audit rejected (line %d): non-list line in ## 變更檔案清單: %s\n", NR, $0 > "/dev/stderr"
        err = 1
        exit 1
      }

      entry = $0
      sub(/^[[:space:]]*[-*][[:space:]]*/, "", entry)
      sub(/^[[:space:]]+/, "", entry)
      sub(/[[:space:]]+$/, "", entry)

      if (entry == "") {
        printf "Error: skip audit rejected (line %d): empty file entry in ## 變更檔案清單\n", NR > "/dev/stderr"
        err = 1
        exit 1
      }

      # Allow at most one optional trailing parenthetical note (...) or （...）
      # preceded by whitespace or immediately following a closing backtick.
      path_part = strip_trailing_note(entry, "（", "）")
      if (path_part == entry) {
        path_part = strip_trailing_note(entry, "(", ")")
      }

      sub(/^[[:space:]]+/, "", path_part)
      sub(/[[:space:]]+$/, "", path_part)

      # If backticks appear, the entire path_part must be a single `path` pair with no external text.
      if (index(path_part, "`") > 0) {
        if (length(path_part) < 3 || substr(path_part, 1, 1) != "`" || substr(path_part, length(path_part), 1) != "`") {
          printf "Error: skip audit rejected (line %d): malformed backtick or multiple paths in entry: %s\n", NR, entry > "/dev/stderr"
          err = 1
          exit 1
        }
        clean_path = substr(path_part, 2, length(path_part) - 2)
        if (index(clean_path, "`") > 0) {
          printf "Error: skip audit rejected (line %d): multiple backtick spans or multiple paths in entry: %s\n", NR, entry > "/dev/stderr"
          err = 1
          exit 1
        }
      } else {
        clean_path = path_part
      }

      if (clean_path == "" || clean_path ~ /[[:space:]]/ || clean_path ~ /[,;*?]/ || \
          index(clean_path, "、") > 0 || index(clean_path, "{") > 0 || index(clean_path, "}") > 0 || \
          index(clean_path, "..") > 0 || clean_path ~ /^\/+$/ || clean_path ~ /\/$/) {
        printf "Error: skip audit rejected (line %d): invalid or multi-path file entry: %s\n", NR, clean_path > "/dev/stderr"
        err = 1
        exit 1
      }

      count++
      lpath = tolower(clean_path)
      base = lpath
      sub(/^.*\//, "", base)

      is_allowed = 0
      if (base == "license" || base == "license.md" || base == "license.txt") {
        is_allowed = 1
      } else if (base ~ /^.+\.(md|txt|rst|adoc|png|jpg|jpeg|gif|svg|webp)$/) {
        is_allowed = 1
      }

      if (!is_allowed) {
        printf "Error: skip audit rejected (line %d): non-whitelisted file path: %s\n", NR, clean_path > "/dev/stderr"
        err = 1
        exit 1
      }
      if (emit_paths) {
        norm_path = clean_path
        while (substr(norm_path, 1, 2) == "./") {
          norm_path = substr(norm_path, 3)
        }
        print norm_path
      }
    }
    END {
      if (err) exit 1
      if (count == 0) {
        print "Error: skip audit rejected: ## 變更檔案清單 must list at least one file" > "/dev/stderr"
        exit 1
      }
    }
  ' "$FILE"
}

collect_git_changed_paths() {
  if [[ "$BASE_REF_SET" -eq 1 ]]; then
    git -C "$WORKDIR" -c core.quotepath=false diff --name-only "$BASE_REF"
    git -C "$WORKDIR" -c core.quotepath=false ls-files --full-name --others --exclude-standard
  elif git -C "$WORKDIR" rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
    git -C "$WORKDIR" -c core.quotepath=false diff --name-only HEAD
    git -C "$WORKDIR" -c core.quotepath=false ls-files --full-name --others --exclude-standard
  else
    git -C "$WORKDIR" -c core.quotepath=false diff --cached --name-only
    git -C "$WORKDIR" -c core.quotepath=false diff --name-only
    git -C "$WORKDIR" -c core.quotepath=false ls-files --full-name --others --exclude-standard
  fi
}

check_skip_git_diff() {
  local reported_raw reported_paths actual_raw actual_paths
  reported_raw="$(check_skip_detail 1)"
  reported_paths="$(printf '%s\n' "$reported_raw" | awk 'NF { print }' | LC_ALL=C sort -u)"
  actual_raw="$(collect_git_changed_paths)"
  actual_paths="$(printf '%s\n' "$actual_raw" | awk 'NF { sub(/\r$/, ""); while (substr($0, 1, 2) == "./") $0 = substr($0, 3); print }' | LC_ALL=C sort -u)"

  if ! WF_REPORTED="$reported_paths" WF_ACTUAL="$actual_paths" awk '
    function is_whitelisted(p,    lp, base) {
      lp = tolower(p)
      base = lp
      sub(/^.*\//, "", base)
      if (base == "license" || base == "license.md" || base == "license.txt") {
        return 1
      }
      if (base ~ /^.+\.(md|txt|rst|adoc|png|jpg|jpeg|gif|svg|webp)$/) {
        return 1
      }
      return 0
    }
    BEGIN {
      rep_cnt = 0
      n_rep = split(ENVIRON["WF_REPORTED"], rep_arr, "\n")
      for (i = 1; i <= n_rep; i++) {
        if (rep_arr[i] != "") {
          rep_set[rep_arr[i]] = 1
          rep_list[++rep_cnt] = rep_arr[i]
        }
      }
      act_cnt = 0
      n_act = split(ENVIRON["WF_ACTUAL"], act_arr, "\n")
      for (i = 1; i <= n_act; i++) {
        if (act_arr[i] != "") {
          act_set[act_arr[i]] = 1
          act_list[++act_cnt] = act_arr[i]
        }
      }

      err = 0
      non_wl_cnt = 0
      miss_cnt = 0
      extra_cnt = 0
      for (i = 1; i <= act_cnt; i++) {
        p = act_list[i]
        if (!is_whitelisted(p)) {
          non_wl[++non_wl_cnt] = p
          err = 1
        }
        if (!(p in rep_set)) {
          missing[++miss_cnt] = p
          err = 1
        }
      }
      for (i = 1; i <= rep_cnt; i++) {
        p = rep_list[i]
        if (!(p in act_set)) {
          extra[++extra_cnt] = p
          err = 1
        }
      }

      if (non_wl_cnt > 0) {
        printf "Error: skip audit rejected: real git changes include non-whitelisted path(s):\n" > "/dev/stderr"
        for (i = 1; i <= non_wl_cnt; i++) {
          printf "  - %s\n", non_wl[i] > "/dev/stderr"
        }
      }
      if (miss_cnt > 0) {
        printf "Error: skip audit rejected: real git changes missing from ## 變更檔案清單 (unreported):\n" > "/dev/stderr"
        for (i = 1; i <= miss_cnt; i++) {
          printf "  - %s\n", missing[i] > "/dev/stderr"
        }
      }
      if (extra_cnt > 0) {
        printf "Error: skip audit rejected: ## 變更檔案清單 contains file(s) not in real git changes (over-reported):\n" > "/dev/stderr"
        for (i = 1; i <= extra_cnt; i++) {
          printf "  - %s\n", extra[i] > "/dev/stderr"
        }
      }
      if (err) exit 1
      exit 0
    }
  '; then
    exit 1
  fi
}

request_needs_domain_review() {
  awk '
    function trim(s) {
      sub(/^[ \t\r]+/, "", s)
      sub(/[ \t\r]+$/, "", s)
      return s
    }
    function is_strict_level(v) {
      return (v == "中等" || v == "複雜" ||
        index(v, "中等（") == 1 || index(v, "複雜（") == 1 ||
        index(v, "中等(") == 1 || index(v, "複雜(") == 1 ||
        index(v, "中等 ") == 1 || index(v, "複雜 ") == 1)
    }
    function is_strict_type(v) {
      return (index(v, "評估") > 0 || index(v, "架構") > 0 || index(v, "採購") > 0)
    }
    {
      sub(/\r$/, "")
      if ($0 == "## 領域隱性前提與盲點確認") {
        triggered = 1
        exit
      }
      if ($0 == "## 執行環境與流程備註") {
        in_env = 1
        next
      }
      if (in_env && /^## /) {
        in_env = 0
      }
      if (in_env && $0 ~ /^[ \t]*-[ \t]+/) {
        line = $0
        sub(/^[ \t]*-[ \t]+/, "", line)
        gsub(/\*\*/, "", line)
        if (index(line, "任務級別：") == 1) {
          val = trim(substr(line, length("任務級別：") + 1))
          gsub(/^`|`$/, "", val)
          if (val != "" && val != "TODO" && is_strict_level(val)) {
            triggered = 1
            exit
          }
        } else if (index(line, "任務級別:") == 1) {
          val = trim(substr(line, length("任務級別:") + 1))
          gsub(/^`|`$/, "", val)
          if (val != "" && val != "TODO" && is_strict_level(val)) {
            triggered = 1
            exit
          }
        } else if (index(line, "任務類型：") == 1) {
          val = trim(substr(line, length("任務類型：") + 1))
          gsub(/^`|`$/, "", val)
          if (val != "" && val != "TODO" && is_strict_type(val)) {
            triggered = 1
            exit
          }
        } else if (index(line, "任務類型:") == 1) {
          val = trim(substr(line, length("任務類型:") + 1))
          gsub(/^`|`$/, "", val)
          if (val != "" && val != "TODO" && is_strict_type(val)) {
            triggered = 1
            exit
          }
        }
      }
    }
    END {
      exit (triggered ? 0 : 1)
    }
  ' "$FILE"
}

check_request_domain_review() {
  local domain_heading="## 領域隱性前提與盲點確認"
  if ! request_needs_domain_review; then
    return 0
  fi

  if ! awk -v h="$domain_heading" '{ sub(/\r$/, "") } $0 == h { found = 1; exit } END { exit (found ? 0 : 1) }' "$FILE"; then
    echo "Error: missing required heading '$domain_heading' in $FILE" >&2
    exit 1
  fi

  require_nonempty_section "$domain_heading"

  if ! awk -v h="$domain_heading" -v file="$FILE" '
    function trim(s) {
      sub(/^[ \t\r]+/, "", s)
      sub(/[ \t\r]+$/, "", s)
      return s
    }
    function has_exemption(s,    idx, rest) {
      idx = index(s, "豁免：")
      if (idx == 0) return 0
      rest = trim(substr(s, idx + length("豁免：")))
      return (rest != "")
    }
    {
      sub(/\r$/, "")
      if ($0 == h) {
        in_sec = 1
        next
      }
      if (in_sec && /^## /) {
        exit
      }
      if (in_sec && substr($0, 1, 2) == "- ") {
        top_items++
        if (index($0, "[納入]") == 0 && index($0, "[非目標]") == 0 && index($0, "[略過]") == 0 && !has_exemption($0)) {
          printf "Error: domain review item at %s:%d missing decision marker ([納入]/[非目標]/[略過] or 豁免：<理由>): %s\n", file, NR, $0 > "/dev/stderr"
          err = 1
        }
      }
    }
    END {
      if (top_items == 0) {
        printf "Error: section '\''%s'\'' must contain at least one top-level '\''- '\'' item with a decision marker in %s\n", h, file > "/dev/stderr"
        exit 1
      }
      if (err) exit 1
      exit 0
    }
  ' "$FILE"; then
    exit 1
  fi
}

case "$KIND" in
  request)
    require_heading "## 目標"
    require_heading "## 非目標"
    require_heading "## 邊界條件與限制"
    require_heading "## 可驗證驗收標準"
    check_request_domain_review
    ;;
  milestones)
    require_heading "## 規劃總覽"
    require_heading "## 介面契約與共用規範"
    require_heading "## 里程碑清單"
    require_heading "## 平行工作軌與風險控管"
    check_milestones_detail
    ;;
  handover)
    require_heading "## 已完成里程碑與證據"
    require_heading "## 未完成里程碑"
    require_heading "## 當前工作樹與環境狀態"
    require_heading "## 已知地雷與決策紀錄"
    require_heading "## 下一步精確指令"
    ;;
  audit)
    check_audit_detail
    ;;
  review-pack)
    require_heading "## 審查範圍"
    require_heading "## 純事實清單"
    RP_LT='<'
    RP_SENTINEL="${RP_LT}${RP_LT}${RP_LT}審查包結束>>>"
    LAST_LINE="$(awk 'NF { line = $0 } END { print line }' "$FILE" | tr -d '\r')"
    if [[ "$LAST_LINE" != "$RP_SENTINEL" ]]; then
      echo "Error: review-pack last non-empty line must be '${RP_SENTINEL}', got: '$LAST_LINE'" >&2
      exit 1
    fi
    ;;
  skip)
    if [[ "$WORKDIR_SET" -eq 1 ]]; then
      check_skip_git_diff
    else
      check_skip_detail 0
    fi
    ;;
  research-synthesis)
    require_heading "## 調研範圍與子任務清單"
    require_heading "## 客觀事實與程式碼證據"
    require_heading "## 技術方案比較與取捨"
    require_heading "## 未決風險與待 Planner 裁定事項"
    require_nonempty_section "## 調研範圍與子任務清單"
    require_nonempty_section "## 客觀事實與程式碼證據"
    require_nonempty_section "## 技術方案比較與取捨"
    require_nonempty_section "## 未決風險與待 Planner 裁定事項"
    ;;
  *)
    echo "Error: unknown artifact kind: $KIND" >&2
    exit 1
    ;;
esac

echo "OK: $KIND artifact valid ($FILE)"
