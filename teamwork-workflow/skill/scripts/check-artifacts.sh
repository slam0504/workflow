#!/usr/bin/env bash
set -euo pipefail

# 避免 macOS BSD awk 在 UTF-8 locale 下因 strcoll() 將不同中文標題判為相等，並確保 length()/index()/substr() 位移一致
export LC_ALL=C

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <request|milestones|handover|audit|review-pack|skip|research-synthesis> <file-path>" >&2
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
      return (s ~ /^([-*][[:space:]]+|[0-9]+[.)][[:space:]]+)/)
    }
    function is_list_item(s) {
      return (s ~ /^[[:space:]]*([-*][[:space:]]+|[0-9]+[.)][[:space:]]+)/)
    }
    function is_blocking_heading(s) {
      return (is_heading(s) && index(s, "[阻塞]") > 0)
    }
    function is_blocking_list(s) {
      return (!is_heading(s) && s ~ /^[[:space:]]*([-*][[:space:]]+|[0-9]+[.)][[:space:]]+)?(\*\*)?\[阻塞\]/)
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
        if (is_heading(lines[r]) || is_top_list(lines[r]) || is_blocking_heading(lines[r]) || is_blocking_list(lines[r]) || lines[r] ~ /^審計結論(：|:)/) {
          return 0
        }
        if (kind == "heading") return 1
        if (indent[r] <= base_ind && is_list_item(lines[r])) return 0
        if (!saw_blank || indent[r] > base_ind) return 1
        return 0
      }
      return 0
    }
    function is_empty_blocking_placeholder(kind, idx, base_ind, header, block, v,    nlines, blines, bi, s, ls, kw, rem, open_p, close_p, p, tail) {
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
        sub(/^([-*][[:space:]]+|[0-9]+[.)][[:space:]]+)/, "", s)
      }
      sub(/^(\*\*)?\[阻塞\](\*\*)?((：|:))?(\*\*)?[[:space:]]*(\*\*)?/, "", s)
      ls = tolower(s)

      # Keep multi-byte UTF-8 punctuation out of [...] under LC_ALL=C.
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
    function check_block_evidence(kind, line_no, base_ind, header, block) {
      if (is_empty_blocking_placeholder(kind, line_no, base_ind, header, block, verdict)) return
      if (!has_path_evidence(block) && !has_cmd_evidence(block)) {
        printf "Error: audit blocking %s at line %d missing structured evidence (file:line/#L<n> or labeled command + exit code): %s\n", kind, line_no, header > "/dev/stderr"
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

      for (i = 1; i <= n; i++) {
        if (is_fence[i]) continue
        if (is_blocking_heading(lines[i])) {
          block = lines[i]
          for (j = i + 1; j <= n; j++) {
            if (is_fence[j]) continue
            if (is_heading(lines[j]) || is_top_list(lines[j]) || is_blocking_list(lines[j]) || lines[j] ~ /^審計結論(：|:)/) break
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
            if (is_heading(lines[j]) || lines[j] ~ /^審計結論(：|:)/) break
            if (is_blocking_heading(lines[j]) || is_blocking_list(lines[j])) break
            if (is_blank[j]) {
              k = j + 1
              while (k <= n && (is_blank[k] || (is_fence[k] && indent[k] > base_ind))) k++
              if (k <= n && !is_fence[k] && indent[k] > base_ind && !is_heading(lines[k]) && !is_blocking_list(lines[k]) && lines[k] !~ /^審計結論(：|:)/) {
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
    }
  ' "$FILE"
}

check_skip_detail() {
  require_heading "## 跳過理由"
  require_heading "## 變更檔案清單"
  require_heading "## 自核證據"
  require_nonempty_section "## 跳過理由"
  require_nonempty_section "## 變更檔案清單"
  require_nonempty_section "## 自核證據"

  awk '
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
    LAST_LINE="$(awk 'NF { line = $0 } END { print line }' "$FILE" | tr -d '\r')"
    if [[ "$LAST_LINE" != "<<<審查包結束>>>" ]]; then
      echo "Error: review-pack last non-empty line must be '<<<審查包結束>>>', got: '$LAST_LINE'" >&2
      exit 1
    fi
    ;;
  skip)
    check_skip_detail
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
