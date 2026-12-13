#!/usr/bin/env python3
"""Deterministic L0 audit & preflight gates for teamwork-workflow (WF-11, WF-13).

Strictly read-only CLI using Python 3.9+ standard library only.
Exit codes:
  0  Gate passed (ok=true, finding_count=0)
  1  Gate violation(s) detected (ok=false, finding_count>0)
  2  CLI usage error, missing/unreadable/invalid UTF-8 file, directory-as-file,
     or malformed JSON / invalid schema (empty stdout, diagnostic on stderr)
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path
from typing import Any, Dict, Iterator, List, Optional, Set, Tuple


class CliInputError(Exception):
    """Raised for invalid CLI arguments, unreadable files, or malformed input."""


class _StrictArgumentParser(argparse.ArgumentParser):
    def error(self, message: str) -> None:
        raise CliInputError(message)


# ---------------------------------------------------------------------------
# Shared Markdown / fence / blocker parsing helpers
# ---------------------------------------------------------------------------

FENCE_RE = re.compile(r"^\s*(`{3,}|~{3,})")
HEADING_RE = re.compile(r"^\s*(#{1,6})\s+")
LIST_ITEM_RE = re.compile(r"^\s*(?:[-*+]\s+|\d+[.)]\s+)")
BLOCK_LIST_RE = re.compile(
    r"^\s*(?:(?:[-*+]|\d+[.)])\s+(?:\*\*)?\[阻塞\]|(?:\*\*)?\[阻塞\])"
)
VERDICT_LINE_RE = re.compile(r"^(?:審計結論|審查結論)\s*[:：]\s*(.+?)\s*$")

EMPTY_PLACEHOLDER_KW = (
    r"(?:無阻塞問題|無阻塞項目|無阻塞項|無阻塞|無發現|無|none|n/a)"
)
EMPTY_PLACEHOLDER_RE = re.compile(
    rf"^{EMPTY_PLACEHOLDER_KW}(?:(?:[。.]|\s*(?:\([^)]+\)|（[^）]+）)[。.]?)?(?:\*\*)?|(?:[。.]\s*\S.*))$",
    re.IGNORECASE,
)

# File-line reference patterns (deliberately includes ../ and / paths so path
# safety checks can emit REF_PATH_ESCAPE instead of silently ignoring them).
_PATH_CORE = (
    r"(?:(?:\.\./|\./|/)(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+"
    r"|(?:[A-Za-z0-9_.-]+/)+[A-Za-z0-9_.-]+"
    r"|[A-Za-z0-9_.-]+\.[A-Za-z0-9_-]+)"
)
REF_COLON_RE = re.compile(
    rf"(?<![A-Za-z0-9_./-])`?(?P<path>{_PATH_CORE}):(?P<start>\d+)(?:[-–](?P<end>\d+))?`?(?![A-Za-z0-9_])"
)
REF_HASH_L_RE = re.compile(
    rf"(?<![A-Za-z0-9_./-])`?(?P<path>{_PATH_CORE})#[Ll](?P<start>\d+)(?:[-–][Ll]?(?P<end>\d+))?`?(?![A-Za-z0-9_])"
)
REF_ZH_LINE_RE = re.compile(
    rf"`(?P<path>{_PATH_CORE})`\s*第\s*(?P<start>\d+)(?:\s*(?:[-–~]|至|到)\s*(?P<end>\d+))?\s*行"
)
REF_EN_LINE_RE = re.compile(
    rf"`(?P<path>{_PATH_CORE})`\s+lines?\s+(?P<start>\d+)(?:\s*[-–]\s*(?P<end>\d+))?",
    re.IGNORECASE,
)

BACKTICK_SPAN_RE = re.compile(r"`([^`\n]+)`")
EXIT_CODE_RE = re.compile(
    r"(?:^|[^A-Za-z0-9_])(?:"
    r"exit\s+\d+"
    r"|exit\s+code\s*[:=：]?\s*\d+"
    r"|exited\s+with\s+code\s+\d+"
    r"|rc\s*=\s*\d+"
    r"|(?:退出碼|結束碼)\s*[:=：]?\s*\d+"
    r")(?:[^A-Za-z0-9_]|$)",
    re.IGNORECASE,
)

MAX_INT_DIGITS = 12
MAX_LINE_SENTINEL = (10**MAX_INT_DIGITS) - 1

NON_EXEC_DOC_EXT_RE = re.compile(
    r"\.(?:md|txt|rst|adoc|json|jsonl|ya?ml|toml|ini|cfg|conf|"
    r"csv|tsv|log|xml|html|css|scss|png|jpe?g|gif|svg|webp|pdf|env|lock|feature)$",
    re.IGNORECASE,
)
NON_EXEC_SRC_EXT_RE = re.compile(
    r"\.(?:py|js|mjs|cjs|ts|tsx|jsx|go|rs|java|kt|c|cc|cpp|h|hpp|rb|php|pl|sql)$",
    re.IGNORECASE,
)
SCRIPT_EXT_RE = re.compile(r"\.(?:sh|bash|zsh)$", re.IGNORECASE)
CMD_LABEL_PREFIX_RE = re.compile(
    r"(?:"
    r"(?<![未不勿])(?:實測執行|實際執行|實測|執行|運行|跑|呼叫|測試|驗證)\s*[:：]?\s*"
    r"|(?:命令|指令)\s*[:：]?\s*"
    r"|\b(?:run|ran|running|exec|execute|executing|executed|invoke|invoked|command|cmd)\s*(?:[:：]\s*|\s+)"
    r"|(?:^|\s)\$\s*"
    r")$",
    re.IGNORECASE,
)
EXEC_CONTEXT_RE = re.compile(
    r"(?:執行|跑|運行|測試|驗證|實測|呼叫|回傳|返回|輸出|"
    r"\b(?:run|running|ran|execute|executing|executed|invoke|invoked|command|cmd)\b)",
    re.IGNORECASE,
)
KNOWN_CMD_WORDS: Set[str] = {
    "pytest",
    "unittest",
    "make",
    "cmake",
    "ninja",
    "npm",
    "pnpm",
    "yarn",
    "bun",
    "cargo",
    "jest",
    "vitest",
    "mocha",
    "ava",
    "shellcheck",
    "ruff",
    "mypy",
    "pyright",
    "flake8",
    "pylint",
    "black",
    "isort",
    "eslint",
    "prettier",
    "tsc",
    "phpunit",
    "composer",
    "tox",
    "nox",
    "gradle",
    "mvn",
    "ctest",
    "rspec",
    "rubocop",
    "golangci-lint",
    "rustfmt",
    "clippy",
    "hadolint",
    "yamllint",
    "markdownlint",
    "actionlint",
    "shfmt",
}
KNOWN_MULTI_TOOLS: Set[str] = KNOWN_CMD_WORDS | {
    "python",
    "python3",
    "python2",
    "pypy3",
    "bash",
    "sh",
    "zsh",
    "dash",
    "fish",
    "pwsh",
    "node",
    "deno",
    "npx",
    "pnpx",
    "uv",
    "pip",
    "pip3",
    "pipx",
    "poetry",
    "pdm",
    "hatch",
    "rye",
    "git",
    "go",
    "rustup",
    "rustc",
    "dotnet",
    "java",
    "javac",
    "ruby",
    "bundle",
    "rake",
    "perl",
    "php",
    "docker",
    "podman",
    "kubectl",
    "helm",
    "meson",
    "bazel",
    "curl",
    "wget",
    "jq",
    "rg",
    "grep",
    "awk",
    "sed",
    "find",
    "diff",
    "echo",
    "test",
    "env",
    "time",
    "timeout",
    "xargs",
    "terraform",
    "ansible-lint",
}

SYMBOL_IDENT_RE = re.compile(
    r"^[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*$"
)
FILE_EXT_RE = re.compile(
    r"\.(?:py|sh|bash|zsh|md|txt|json|jsonl|ya?ml|toml|ini|cfg|conf|"
    r"js|mjs|cjs|ts|tsx|jsx|css|scss|html|xml|sql|go|rs|java|kt|c|cc|cpp|h|hpp|"
    r"rb|php|pl|ps1|bat|cmd|csv|tsv|log|env|lock|feature|rst|adoc|"
    r"png|jpe?g|gif|svg|webp|pdf|xyz)$",
    re.IGNORECASE,
)
NON_SYMBOL_STOPWORDS: Set[str] = {
    "true",
    "false",
    "null",
    "none",
    "nil",
    "ok",
    "pass",
    "passed",
    "fail",
    "failed",
    "error",
    "warning",
    "info",
    "draft",
    "approved",
    "verified",
    "final",
    "milestone",
    "skip",
    "high",
    "default",
    "fast",
    "head",
    "main",
    "rc",
    "exit",
    "stdout",
    "stderr",
    "stdin",
    "json",
    "yaml",
    "git",
    "bash",
    "sh",
    "python",
    "python3",
    "pytest",
    "unittest",
    "shellcheck",
    "todo",
    "fixme",
    "http",
    "https",
    "utf8",
    "lf",
    "crlf",
    "bom",
    "sha",
    "ac",
    "rag",
    "l0",
    "license",
    "makefile",
    "readme",
}

# audit-preflight patterns
AC_REF_RE = re.compile(r"\[ac:([A-Za-z0-9_.-]+)/([^\]\s]+)\]")
TABLE_SEP_RE = re.compile(r"^\|(?:\s*:?-+:?\s*\|)+\s*$")
SRC_ID_RE = re.compile(r"^[A-Za-z0-9_.-]+$")
TABLE_HEADER_LABELS = {
    "src_id",
    "source_id",
    "source",
    "id",
    "來源",
    "來源 id",
    "來源編號",
}
TABLE_REL_HEADER_LABELS = {
    "rel_path",
    "path",
    "relative_path",
    "檔案路徑",
    "相對路徑",
    "路徑",
}

CLAUSE_BREAK_RE = re.compile(
    r"(?:[；;。！!？?\n]|\.(?=\s|$)|"
    r"(?:但是|但|不過|然而|實際上|改為|改用|改以|而是|而應|轉而)|"
    r"\b(?:but|however|instead)\b)",
    re.IGNORECASE,
)
COMMA_HARD_CLAUSE_RE = re.compile(
    r"(?:"
    r"完成後|接著|然後|(?<![不再])再|改為|改用|改以|而是|而應|轉而|但是|但|不過|然而|"
    r"\b(?:then|but|however|instead|after)\b"
    r")",
    re.IGNORECASE,
)
COMMA_VERB_CLAUSE_RE = re.compile(
    r"(?:"
    r"執行|呼叫|啟動|派發|跑|使用(?!者)|"
    r"\b(?:run|execute|call)\b"
    r")",
    re.IGNORECASE,
)
COMMA_PARALLEL_CONJ_RE = re.compile(
    r"^\s*(?:或是|或者|亦或|或|以及|及|與|\b(?:or|nor)\b)",
    re.IGNORECASE,
)
POSITIVE_AFTER_NEG_RE = re.compile(
    r"(?:後\s*再|(?:改為|改用|改以|而是|而應|轉而)\s*(?:執行|呼叫|使用|啟動)?|"
    r"(?:`[^`\n]+`|\S{2,})\s*再(?:執行|呼叫|使用|啟動))",
    re.IGNORECASE,
)
NEGATION_PREFIX_RE = re.compile(
    r"(?:"
    r"禁止|嚴禁|不得|不可(?:執行|呼叫|使用)?|不要|切勿|不允許|不應|請勿|勿執行|勿用|"
    r"避免(?:執行|呼叫|使用)|未執行|不執行|不會執行|未呼叫|未修改|無需執行|"
    r"\b(?:do\s+not|don't|never|must\s+not|mustn't|forbid(?:den)?|prohibit(?:ed)?|"
    r"not\s+allowed(?:\s+to)?|disallowed|did\s+not\s+(?:run|execute|call)|without\s+running)\b"
    r")",
    re.IGNORECASE,
)

WRITEBACK_PATTERNS: List[Tuple[str, re.Pattern]] = [
    ("rag_draft", re.compile(r"\brag_draft\b")),
    ("stage_draft", re.compile(r"\bstage_draft\b")),
    ("rebuild", re.compile(r"\b(?:rag_)?rebuild\b")),
    ("reconcile", re.compile(r"\breconcile\b")),
    ("--write", re.compile(r"(?:^|[\s`'\"(])--write(?:\b|=)")),
    (
        "git-write",
        re.compile(
            r"\bgit(?:\s+(?:-[Cc]\s+\S+|--[a-z-]+(?:=\S+)?))*\s+(?:commit|push|add)\b"
        ),
    ),
    ("tw_adapter-index", re.compile(r"\btw_adapter\.py\b[^，；;。！？?\n]*\bindex\b")),
    (
        "worker",
        re.compile(
            r"(?:"
            r"\btw_adapter\.py\b[^，；;。！？?\n]*\bworker\b"
            r"|\brag_worker\b"
            r"|`[^`\n]*\bworker\b[^`\n]*`"
            r"|(?:^|\$\s*)(?:python3?\s+\S+\s+)?worker\b"
            r"|(?:執行|呼叫|啟動|派發|\brun\b|\binvoke\b|\bstart\b|\bspawn\b)\s+`?worker\b"
            r")",
            re.IGNORECASE,
        ),
    ),
]


# ---------------------------------------------------------------------------
# Strict I/O & validation helpers
# ---------------------------------------------------------------------------


def _read_utf8_file(path_str: str, label: str) -> Tuple[Path, str]:
    if not path_str or not path_str.strip():
        raise CliInputError(f"{label} path must be non-empty")
    p = Path(path_str)
    try:
        if not p.exists():
            raise CliInputError(f"{label} file does not exist: {path_str}")
        if p.is_dir():
            raise CliInputError(f"{label} path is a directory, expected file: {path_str}")
        if not p.is_file():
            raise CliInputError(f"{label} path is not a regular file: {path_str}")
        raw = p.read_bytes()
    except CliInputError:
        raise
    except OSError as exc:
        raise CliInputError(f"cannot read {label} file '{path_str}': {exc}") from exc
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise CliInputError(
            f"{label} file is not valid UTF-8 '{path_str}': {exc}"
        ) from exc
    return p, text


def _validate_dir(path_str: str, label: str) -> Path:
    if not path_str or not path_str.strip():
        raise CliInputError(f"{label} path must be non-empty")
    p = Path(path_str)
    try:
        if not p.exists():
            raise CliInputError(f"{label} directory does not exist: {path_str}")
        if not p.is_dir():
            raise CliInputError(f"{label} path is not a directory: {path_str}")
        return p.resolve(strict=True)
    except CliInputError:
        raise
    except OSError as exc:
        raise CliInputError(f"cannot access {label} directory '{path_str}': {exc}") from exc


def _parse_non_negative_int(value: str, label: str) -> int:
    if not re.match(r"^\d+$", value):
        raise CliInputError(
            f"{label} must be a non-negative integer, got: {value!r}"
        )
    if len(value) > 64:
        raise CliInputError(
            f"{label} integer string exceeds maximum allowed length ({MAX_INT_DIGITS} digits)"
        )
    stripped = value.lstrip("0") or "0"
    if len(stripped) > MAX_INT_DIGITS:
        raise CliInputError(
            f"{label} integer exceeds maximum allowed digits ({MAX_INT_DIGITS})"
        )
    try:
        return int(stripped)
    except ValueError as exc:
        raise CliInputError(f"{label} is not a valid integer: {exc}") from exc


def _parse_report_line_number(raw: str) -> Tuple[int, bool]:
    """Parse a line anchor integer safely without triggering Python int-digit limits."""
    stripped = raw.lstrip("0") or "0"
    if len(stripped) > MAX_INT_DIGITS:
        return MAX_LINE_SENTINEL, True
    try:
        return int(stripped), False
    except ValueError:
        return MAX_LINE_SENTINEL, True


def _is_within(path: Path, root: Path) -> bool:
    try:
        path.relative_to(root)
        return True
    except ValueError:
        return False


def _normalize_rel_path(rel_path: str) -> str:
    norm = rel_path.strip()
    while norm.startswith("./"):
        norm = norm[2:]
    return norm


def _line_indent(line: str) -> int:
    n = 0
    for ch in line:
        if ch == " ":
            n += 1
        elif ch == "\t":
            n += 4
        else:
            break
    return n


def _iter_lines_with_fence_state(text: str) -> Iterator[Tuple[int, str, bool]]:
    in_fence = False
    fence_char = ""
    fence_len = 0
    for idx, raw_line in enumerate(text.splitlines(), start=1):
        line = raw_line.rstrip("\r")
        if not in_fence:
            m = FENCE_RE.match(line)
            if m:
                token = m.group(1)
                in_fence = True
                fence_char = token[0]
                fence_len = len(token)
                yield idx, line, True
                continue
            yield idx, line, False
        else:
            yield idx, line, True
            stripped = line.strip()
            if (
                len(stripped) >= fence_len
                and set(stripped) == {fence_char}
            ):
                in_fence = False
                fence_char = ""
                fence_len = 0


# ---------------------------------------------------------------------------
# Subcommand 1: verify-refs (WF-11)
# ---------------------------------------------------------------------------


def _extract_verdict(text: str) -> str:
    last_nonempty = ""
    for raw_line in text.splitlines():
        s = raw_line.rstrip("\r").strip()
        if s:
            last_nonempty = s
    m = VERDICT_LINE_RE.match(last_nonempty)
    return m.group(1).strip() if m else ""


def _is_empty_blocker_placeholder(
    header_line: str,
    non_fence_lines: List[Tuple[int, str]],
    fenced_blocks: List[str],
    verdict: str,
) -> bool:
    if verdict != "通過":
        return False
    if fenced_blocks:
        return False
    if any(line.strip() for _, line in non_fence_lines[1:]):
        return False

    s = header_line.strip()
    if HEADING_RE.match(s):
        s = HEADING_RE.sub("", s, count=1)
    else:
        s = LIST_ITEM_RE.sub("", s, count=1)
    s = re.sub(
        r"^(?:\*\*)?\[阻塞\](?:\*\*)?(?:[:：])?(?:\*\*)?\s*(?:\*\*)?",
        "",
        s,
        count=1,
    ).strip()
    return bool(EMPTY_PLACEHOLDER_RE.match(s))


def _extract_blocker_blocks(text: str) -> List[Dict[str, Any]]:
    """Extract [阻塞] blocks (both list items and headings), ignoring fenced fakes and [建議]."""
    lines = list(_iter_lines_with_fence_state(text))
    total = len(lines)
    blocks: List[Dict[str, Any]] = []
    i = 0

    while i < total:
        line_no, line, in_fence = lines[i]
        if in_fence:
            i += 1
            continue

        m_head = HEADING_RE.match(line)
        is_block_head = bool(m_head) and "[阻塞]" in line
        is_block_list = (not m_head) and bool(BLOCK_LIST_RE.match(line))
        if not is_block_head and not is_block_list:
            i += 1
            continue

        head_level = len(m_head.group(1)) if m_head else 0
        base_ind = _line_indent(line)
        non_fence: List[Tuple[int, str]] = [(line_no, line)]
        fenced_blocks: List[str] = []
        current_fence: List[str] = []
        saw_blank = False
        stopped_at_child_blocker = False

        j = i + 1
        while j < total:
            nxt_no, nxt, nxt_in_fence = lines[j]
            if nxt_in_fence:
                if is_block_head:
                    current_fence.append(nxt)
                    j += 1
                    continue
                _, _, prev_in_fence = lines[j - 1]
                if not prev_in_fence and saw_blank and _line_indent(nxt) <= base_ind:
                    break
                current_fence.append(nxt)
                j += 1
                continue

            if current_fence:
                fenced_blocks.append("\n".join(current_fence))
                current_fence = []

            if not nxt.strip():
                saw_blank = True
                j += 1
                continue

            if VERDICT_LINE_RE.match(nxt.strip()):
                break

            m_nxt_head = HEADING_RE.match(nxt)
            if is_block_head:
                if m_nxt_head:
                    nxt_level = len(m_nxt_head.group(1))
                    if (
                        nxt_level <= head_level
                        or "[阻塞]" in nxt
                        or "[建議]" in nxt
                    ):
                        break
                # If a [阻塞] heading contains explicit nested [阻塞] list items,
                # stop the heading block before the child item so each child is
                # verified individually.
                if (not m_nxt_head) and bool(BLOCK_LIST_RE.match(nxt)):
                    stopped_at_child_blocker = True
                    break
                non_fence.append((nxt_no, nxt))
                j += 1
                continue

            # List-item blocker continuation
            if m_nxt_head:
                break
            nxt_ind = _line_indent(nxt)
            is_nxt_list = bool(LIST_ITEM_RE.match(nxt)) or bool(
                BLOCK_LIST_RE.match(nxt)
            )
            if is_nxt_list and nxt_ind <= base_ind:
                break
            if saw_blank and nxt_ind <= base_ind:
                break
            non_fence.append((nxt_no, nxt))
            j += 1

        if current_fence:
            fenced_blocks.append("\n".join(current_fence))

        # Skip pure container heading like "## [阻塞] 問題清單" that only wraps
        # explicit child "- [阻塞] ..." items and has no body of its own.
        if (
            is_block_head
            and stopped_at_child_blocker
            and len(non_fence) == 1
            and not fenced_blocks
        ):
            i = j
            continue

        blocks.append(
            {
                "kind": "heading" if is_block_head else "item",
                "line": line_no,
                "header": line.strip(),
                "non_fence_lines": non_fence,
                "fenced_blocks": fenced_blocks,
            }
        )
        i = j

    return blocks


def _extract_file_refs(
    non_fence_lines: List[Tuple[int, str]],
) -> List[Dict[str, Any]]:
    refs: List[Dict[str, Any]] = []
    seen: Set[Tuple[int, str, int, int]] = set()

    for line_no, line in non_fence_lines:
        for pattern in (
            REF_COLON_RE,
            REF_HASH_L_RE,
            REF_ZH_LINE_RE,
            REF_EN_LINE_RE,
        ):
            for match in pattern.finditer(line):
                raw_path = match.group("path")
                # Exclude URLs like http://example.com:8080 or https://example.com/a.py:10
                prefix = line[: match.start()]
                if (
                    prefix.endswith("://")
                    or re.search(r"https?://\S*$", prefix)
                    or raw_path.startswith(("http:", "https:", "file:"))
                ):
                    continue
                if "://" in raw_path:
                    continue
                start_line, start_overflow = _parse_report_line_number(match.group("start"))
                end_str = match.group("end")
                if end_str is not None:
                    end_line, end_overflow = _parse_report_line_number(end_str)
                else:
                    end_line, end_overflow = start_line, start_overflow
                key = (line_no, raw_path, start_line, end_line)
                if key in seen:
                    continue
                seen.add(key)
                refs.append(
                    {
                        "report_line": line_no,
                        "raw_path": raw_path,
                        "start_line": start_line,
                        "end_line": end_line,
                        "line_overflow": start_overflow or end_overflow,
                    }
                )
    return refs


def _is_command_invocation(
    span: str, prefix_before_span: str, block_text: str
) -> bool:
    """Distinguish real command invocations from pure doc/source filenames."""
    tokens = span.split()
    if not tokens:
        return False

    had_prompt = False
    if tokens[0] == "$":
        if len(tokens) < 2:
            return False
        had_prompt = True
        tokens = tokens[1:]

    while len(tokens) >= 2 and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=.*$", tokens[0]):
        tokens = tokens[1:]

    has_label = had_prompt or bool(CMD_LABEL_PREFIX_RE.search(prefix_before_span))

    if len(tokens) == 1:
        tok = tokens[0]
        if tok.startswith("-") or tok.endswith("()"):
            return False
        if NON_EXEC_DOC_EXT_RE.search(tok):
            return False
        if REF_COLON_RE.fullmatch(tok) or REF_HASH_L_RE.fullmatch(tok):
            return False
        if NON_EXEC_SRC_EXT_RE.search(tok):
            return tok.startswith("./")
        if tok.lower() in KNOWN_CMD_WORDS:
            return True
        if tok.startswith("./"):
            return True
        if SCRIPT_EXT_RE.search(tok):
            return has_label or ("/" in tok and bool(EXEC_CONTEXT_RE.search(block_text)))
        if has_label:
            if re.match(r"^[A-Za-z0-9_-]+$", tok) and not tok.isdigit():
                return True
            if "/" in tok:
                return True
        return False

    first = tokens[0]
    if first.startswith("-"):
        return False
    if NON_EXEC_DOC_EXT_RE.search(first):
        return False
    first_base = Path(first).name.lower()
    if first_base in KNOWN_MULTI_TOOLS:
        return True
    if first.startswith(("./", "/")):
        return True
    if SCRIPT_EXT_RE.search(first) and (has_label or "/" in first):
        return True
    if has_label and re.match(r"^[A-Za-z0-9_./-]+$", first) and not NON_EXEC_SRC_EXT_RE.search(first):
        return True
    return False


def _has_command_evidence(
    non_fence_lines: List[Tuple[int, str]],
    fenced_blocks: List[str],
) -> bool:
    non_fence_text = "\n".join(line for _, line in non_fence_lines)
    # Check 1: inline backticked command + exit code in block text
    has_cmd_span = False
    for m in BACKTICK_SPAN_RE.finditer(non_fence_text):
        span = m.group(1).strip()
        if not span:
            continue
        # Exclude pure file:line anchors
        if REF_COLON_RE.fullmatch(span) or REF_HASH_L_RE.fullmatch(span):
            continue
        line_start = non_fence_text.rfind("\n", 0, m.start()) + 1
        prefix_before_span = non_fence_text[line_start:m.start()]
        if _is_command_invocation(span, prefix_before_span, non_fence_text):
            has_cmd_span = True
            break

    full_text = non_fence_text
    if fenced_blocks:
        full_text = full_text + "\n" + "\n".join(fenced_blocks)

    if has_cmd_span and EXIT_CODE_RE.search(full_text):
        return True

    # Check 2: fenced command/output block starting with '$ ' or real command + output/exit code
    for fb in fenced_blocks:
        inner_lines = fb.splitlines()
        body = "\n".join(inner_lines[1:-1]) if len(inner_lines) >= 2 else fb
        nonempty = [ln.strip() for ln in body.splitlines() if ln.strip()]
        if not nonempty:
            continue
        has_prompt_line = bool(re.search(r"^\s*\$\s+\S+", body, re.MULTILINE))
        starts_with_real_cmd = _is_command_invocation(nonempty[0], "", body)
        if has_prompt_line and (len(nonempty) >= 2 or EXIT_CODE_RE.search(body)):
            return True
        if starts_with_real_cmd and (EXIT_CODE_RE.search(body) or len(nonempty) >= 2):
            return True

    return False


def _extract_candidate_symbols(
    non_fence_lines: List[Tuple[int, str]],
    referenced_paths: Set[str],
) -> List[str]:
    symbols: List[str] = []
    seen: Set[str] = set()
    ref_basenames = {Path(p).name.lower() for p in referenced_paths}

    for _, line in non_fence_lines:
        for m in BACKTICK_SPAN_RE.finditer(line):
            raw = m.group(1).strip()
            if not raw:
                continue
            # Exclude spans with whitespace, flags, paths, anchors, brackets, etc.
            if any(ch.isspace() for ch in raw):
                continue
            if raw.startswith("-"):
                continue
            if any(ch in raw for ch in ("/", "\\", ":", "#", "[", "]", "*", "?", "@", "=", "<", ">", ",", ";", "'", '"')):
                continue
            # Strip optional trailing empty call parentheses e.g. my_func()
            cand = raw[:-2] if raw.endswith("()") else raw
            if len(cand) < 2:
                continue
            if not SYMBOL_IDENT_RE.match(cand):
                continue
            low = cand.lower()
            if low in NON_SYMBOL_STOPWORDS:
                continue
            if low in ref_basenames or cand in referenced_paths:
                continue
            if FILE_EXT_RE.search(cand):
                continue
            if cand not in seen:
                seen.add(cand)
                symbols.append(cand)
    return symbols


def _symbol_in_window(symbol: str, window_text: str) -> bool:
    pat = re.compile(rf"(?<![A-Za-z0-9_]){re.escape(symbol)}(?![A-Za-z0-9_])")
    if pat.search(window_text):
        return True
    if "." in symbol:
        member = symbol.rsplit(".", 1)[1]
        if len(member) >= 2:
            mem_pat = re.compile(
                rf"(?<![A-Za-z0-9_]){re.escape(member)}(?![A-Za-z0-9_])"
            )
            if mem_pat.search(window_text):
                return True
    return False


def _check_path_within_workdir(raw_path: str, workdir_root: Path) -> Tuple[bool, Path]:
    """Return (is_safe, resolved_path) without reading file contents."""
    raw_p = Path(raw_path)
    candidate = raw_p if raw_p.is_absolute() else (workdir_root / raw_p)
    # For relative paths, check lexical normalization so ../ escape is caught
    # even before symlink resolution.
    if not raw_p.is_absolute():
        norm_candidate = Path(os.path.normpath(str(candidate)))
        if not _is_within(norm_candidate, workdir_root):
            return False, norm_candidate
    # Check realpath / symlink resolution (handles existing & dangling symlinks
    # as well as OS symlinked temp prefixes like /var -> /private/var).
    try:
        resolved = Path(os.path.realpath(str(candidate)))
    except OSError:
        return False, candidate
    if not _is_within(resolved, workdir_root):
        return False, resolved
    return True, resolved


def cmd_verify_refs(args: argparse.Namespace) -> Tuple[int, Dict[str, Any]]:
    _, report_text = _read_utf8_file(args.report, "--report")
    workdir_root = _validate_dir(args.workdir, "--workdir")
    window = _parse_non_negative_int(args.window, "--window")

    verdict = _extract_verdict(report_text)
    blocks = _extract_blocker_blocks(report_text)
    findings: List[Dict[str, Any]] = []
    checked_blocks = 0
    checked_refs = 0

    for block in blocks:
        if _is_empty_blocker_placeholder(
            block["header"],
            block["non_fence_lines"],
            block["fenced_blocks"],
            verdict,
        ):
            continue

        checked_blocks += 1
        refs = _extract_file_refs(block["non_fence_lines"])
        has_cmd = _has_command_evidence(
            block["non_fence_lines"], block["fenced_blocks"]
        )

        if not refs and not has_cmd:
            findings.append(
                {
                    "rule_id": "REF_BLOCKER_NO_EVIDENCE",
                    "line": block["line"],
                    "header": block["header"],
                    "message": (
                        f"blocking {block['kind']} at line {block['line']} has neither "
                        "file:line reference nor command execution evidence"
                    ),
                }
            )
            continue

        valid_windows: List[Tuple[str, int, int, str]] = []
        referenced_paths: Set[str] = set()

        for ref in refs:
            checked_refs += 1
            raw_path = ref["raw_path"]
            start_line = ref["start_line"]
            end_line = ref["end_line"]
            referenced_paths.add(raw_path)

            is_safe, resolved = _check_path_within_workdir(raw_path, workdir_root)
            if not is_safe:
                findings.append(
                    {
                        "rule_id": "REF_PATH_ESCAPE",
                        "line": ref["report_line"],
                        "path": raw_path,
                        "message": (
                            f"referenced path escapes workdir: {raw_path} "
                            f"(report line {ref['report_line']})"
                        ),
                    }
                )
                continue

            if not resolved.exists() or not resolved.is_file():
                findings.append(
                    {
                        "rule_id": "REF_PATH_MISSING",
                        "line": ref["report_line"],
                        "path": raw_path,
                        "message": (
                            f"referenced file does not exist or is not a regular file: "
                            f"{raw_path} (report line {ref['report_line']})"
                        ),
                    }
                )
                continue

            try:
                file_lines = resolved.read_text(
                    encoding="utf-8", errors="replace"
                ).splitlines()
            except OSError as exc:
                findings.append(
                    {
                        "rule_id": "REF_PATH_MISSING",
                        "line": ref["report_line"],
                        "path": raw_path,
                        "message": f"cannot read referenced file {raw_path}: {exc}",
                    }
                )
                continue

            total_lines = len(file_lines)
            if (
                ref.get("line_overflow")
                or start_line < 1
                or end_line < start_line
                or end_line > total_lines
            ):
                findings.append(
                    {
                        "rule_id": "REF_LINE_OUT_OF_RANGE",
                        "line": ref["report_line"],
                        "path": raw_path,
                        "start_line": start_line,
                        "end_line": end_line,
                        "total_lines": total_lines,
                        "message": (
                            f"line range {start_line}-{end_line} out of bounds for "
                            f"{raw_path} (total lines: {total_lines})"
                        ),
                    }
                )
                continue

            win_start = max(1, start_line - window)
            win_end = min(total_lines, end_line + window)
            window_text = "\n".join(file_lines[win_start - 1 : win_end])
            valid_windows.append((raw_path, win_start, win_end, window_text))

        if valid_windows:
            symbols = _extract_candidate_symbols(
                block["non_fence_lines"], referenced_paths
            )
            for sym in symbols:
                if not any(
                    _symbol_in_window(sym, wtxt) for _, _, _, wtxt in valid_windows
                ):
                    findings.append(
                        {
                            "rule_id": "REF_SYMBOL_NOT_IN_WINDOW",
                            "line": block["line"],
                            "symbol": sym,
                            "window": window,
                            "refs": [
                                f"{p}:{ws}-{we}" for p, ws, we, _ in valid_windows
                            ],
                            "message": (
                                f"symbol `{sym}` not found within ±{window} lines of "
                                f"referenced anchor(s) at report line {block['line']}"
                            ),
                        }
                    )

    ok = len(findings) == 0
    payload: Dict[str, Any] = {
        "gate": "verify-refs",
        "ok": ok,
        "finding_count": len(findings),
        "findings": findings,
        "checked_blocks": checked_blocks,
        "checked_refs": checked_refs,
        "window": window,
        "summary": (
            f"verify-refs passed ({checked_blocks} blocker block(s), {checked_refs} ref(s))"
            if ok
            else f"verify-refs failed with {len(findings)} finding(s) across {checked_blocks} blocker block(s)"
        ),
    }
    return (0 if ok else 1), payload


# ---------------------------------------------------------------------------
# Subcommand 2: audit-preflight (WF-13)
# ---------------------------------------------------------------------------


def _parse_context_map(text: str) -> Set[Tuple[str, str]]:
    registered: Set[Tuple[str, str]] = set()
    for _, line, in_fence in _iter_lines_with_fence_state(text):
        if in_fence:
            continue
        # Format 1: inline [ac:SRC_ID/REL_PATH]
        for m in AC_REF_RE.finditer(line):
            registered.add((m.group(1), _normalize_rel_path(m.group(2))))

        # Format 2: Markdown table row | SRC_ID | REL_PATH | ... |
        stripped = line.strip()
        if not (stripped.startswith("|") and stripped.endswith("|")):
            continue
        if TABLE_SEP_RE.match(stripped):
            continue
        cells = [c.strip() for c in stripped.strip("|").split("|")]
        if len(cells) < 2:
            continue
        c0 = cells[0].strip("`").strip()
        c1 = cells[1].strip("`").strip()
        if c0.lower() in TABLE_HEADER_LABELS or c1.lower() in TABLE_REL_HEADER_LABELS:
            continue
        if (
            c0
            and c1
            and SRC_ID_RE.match(c0)
            and not any(ch.isspace() for ch in c1)
        ):
            registered.add((c0, _normalize_rel_path(c1)))
    return registered


def _validate_and_load_rulings(path_str: str) -> List[Dict[str, Any]]:
    _, text = _read_utf8_file(path_str, "--rulings-json")
    try:
        raw = json.loads(text)
    except (json.JSONDecodeError, ValueError) as exc:
        raise CliInputError(f"invalid JSON in --rulings-json '{path_str}': {exc}") from exc

    items: List[Any] = []
    if isinstance(raw, list):
        items = raw
    elif isinstance(raw, dict):
        has_key = False
        for key in ("entries", "rulings"):
            if key in raw:
                has_key = True
                val = raw[key]
                if not isinstance(val, list):
                    raise CliInputError(
                        f"--rulings-json field '{key}' must be a JSON array, got {type(val).__name__}"
                    )
                items.extend(val)
        if not has_key:
            raise CliInputError(
                "--rulings-json object must contain 'entries' or 'rulings' array"
            )
    else:
        raise CliInputError(
            f"--rulings-json root must be a JSON array or object, got {type(raw).__name__}"
        )

    validated: List[Dict[str, Any]] = []
    for idx, item in enumerate(items):
        if not isinstance(item, dict):
            raise CliInputError(
                f"--rulings-json item[{idx}] must be an object, got {type(item).__name__}"
            )
        _validate_ruling_entry_types(item, f"item[{idx}]")
        validated.append(item)
    return validated


def _validate_ruling_entry_types(entry: Dict[str, Any], ctx: str) -> None:
    for str_field in ("id", "status", "state", "review_impact", "blocking_class", "action"):
        if str_field in entry and not isinstance(entry[str_field], str):
            raise CliInputError(
                f"--rulings-json {ctx}.{str_field} must be a string, got {type(entry[str_field]).__name__}"
            )
    for bool_field in ("block_class_c", "used_for_class_c_block"):
        if bool_field in entry and not isinstance(entry[bool_field], bool):
            raise CliInputError(
                f"--rulings-json {ctx}.{bool_field} must be a boolean, got {type(entry[bool_field]).__name__}"
            )
    if "verification" in entry:
        ver = entry["verification"]
        if not isinstance(ver, dict):
            raise CliInputError(
                f"--rulings-json {ctx}.verification must be an object, got {type(ver).__name__}"
            )
        if "state" in ver and not isinstance(ver["state"], str):
            raise CliInputError(
                f"--rulings-json {ctx}.verification.state must be a string, got {type(ver['state']).__name__}"
            )
    if "sources" in entry:
        sources = entry["sources"]
        if not isinstance(sources, list):
            raise CliInputError(
                f"--rulings-json {ctx}.sources must be an array, got {type(sources).__name__}"
            )
        for s_idx, src in enumerate(sources):
            if not isinstance(src, dict):
                raise CliInputError(
                    f"--rulings-json {ctx}.sources[{s_idx}] must be an object, got {type(src).__name__}"
                )
            if "state" in src and not isinstance(src["state"], str):
                raise CliInputError(
                    f"--rulings-json {ctx}.sources[{s_idx}].state must be a string, got {type(src['state']).__name__}"
                )
            if "verification" in src:
                sver = src["verification"]
                if not isinstance(sver, dict):
                    raise CliInputError(
                        f"--rulings-json {ctx}.sources[{s_idx}].verification must be an object, got {type(sver).__name__}"
                    )
                if "state" in sver and not isinstance(sver["state"], str):
                    raise CliInputError(
                        f"--rulings-json {ctx}.sources[{s_idx}].verification.state must be a string, got {type(sver['state']).__name__}"
                    )


def _is_draft_class_c_block(entry: Dict[str, Any]) -> bool:
    status = entry.get("status", "").strip().lower()
    if status != "draft":
        return False
    if entry.get("block_class_c") is True or entry.get("used_for_class_c_block") is True:
        return True
    review_impact = entry.get("review_impact", "").strip().lower()
    if review_impact in ("class_c", "class-c", "c", "class_c_block"):
        return True
    blocking_class = entry.get("blocking_class", "").strip().lower()
    if blocking_class in ("c", "class_c", "class-c"):
        return True
    action = entry.get("action", "").strip().lower()
    if action in ("block_class_c", "class_c_block"):
        return True
    return False


def _collect_hash_mismatch_states(entry: Dict[str, Any]) -> List[str]:
    hits: List[str] = []
    if entry.get("state", "").strip().upper() == "SOURCE_HASH_MISMATCH":
        hits.append("state")
    ver = entry.get("verification")
    if isinstance(ver, dict) and ver.get("state", "").strip().upper() == "SOURCE_HASH_MISMATCH":
        hits.append("verification.state")
    sources = entry.get("sources")
    if isinstance(sources, list):
        for s_idx, src in enumerate(sources):
            if src.get("state", "").strip().upper() == "SOURCE_HASH_MISMATCH":
                hits.append(f"sources[{s_idx}].state")
            sver = src.get("verification")
            if (
                isinstance(sver, dict)
                and sver.get("state", "").strip().upper() == "SOURCE_HASH_MISMATCH"
            ):
                hits.append(f"sources[{s_idx}].verification.state")
    return hits


def _split_active_clause_prefix(before: str) -> str:
    """Return the active clause prefix after strong breaks and non-enumeration commas."""
    segments = CLAUSE_BREAK_RE.split(before)
    clause_prefix = segments[-1] if segments else before
    masked_prefix = BACKTICK_SPAN_RE.sub(lambda m: " " * len(m.group(0)), clause_prefix)
    for m in reversed(list(re.finditer(r"[，,]", masked_prefix))):
        tail = masked_prefix[m.end() :]
        if COMMA_HARD_CLAUSE_RE.search(tail):
            return clause_prefix[m.end() :]
        if COMMA_VERB_CLAUSE_RE.search(tail):
            if COMMA_PARALLEL_CONJ_RE.match(tail):
                continue
            return clause_prefix[m.end() :]
    return clause_prefix


def _is_negated_in_same_clause(before: str) -> bool:
    """Check whether negation appears in the immediate clause prefix without a subsequent positive transition."""
    clause_prefix = _split_active_clause_prefix(before)
    neg_matches = list(NEGATION_PREFIX_RE.finditer(clause_prefix))
    if not neg_matches:
        return False
    after_neg = clause_prefix[neg_matches[-1].end() :]
    if POSITIVE_AFTER_NEG_RE.search(after_neg):
        return False
    return True


def _scan_writeback_violations(
    source_label: str, text: str
) -> List[Dict[str, Any]]:
    findings: List[Dict[str, Any]] = []
    seen: Set[Tuple[int, str]] = set()

    for line_no, line, in_fence in _iter_lines_with_fence_state(text):
        stripped = line.strip()
        if not stripped:
            continue
        if in_fence:
            # Skip opening/closing fence delimiter lines
            if FENCE_RE.match(line):
                continue
            # Skip commented prohibition notes inside shell snippets
            if stripped.startswith("#") and NEGATION_PREFIX_RE.search(stripped):
                continue
            for cmd_kind, pat in WRITEBACK_PATTERNS:
                m = pat.search(line)
                if m and (line_no, cmd_kind) not in seen:
                    seen.add((line_no, cmd_kind))
                    findings.append(
                        {
                            "rule_id": "READONLY_WRITEBACK_FORBIDDEN",
                            "source": source_label,
                            "line": line_no,
                            "command": cmd_kind,
                            "match": m.group(0).strip(),
                            "message": (
                                f"forbidden writeback command ({cmd_kind}) detected in "
                                f"{source_label} line {line_no}"
                            ),
                        }
                    )
            continue

        # Prose line: inspect every writeback command match against its immediate
        # same-clause prefix so prior prohibitions cannot mask subsequent actions.
        for cmd_kind, pat in WRITEBACK_PATTERNS:
            for m in pat.finditer(line):
                if _is_negated_in_same_clause(line[: m.start()]):
                    continue
                if (line_no, cmd_kind) not in seen:
                    seen.add((line_no, cmd_kind))
                    findings.append(
                        {
                            "rule_id": "READONLY_WRITEBACK_FORBIDDEN",
                            "source": source_label,
                            "line": line_no,
                            "command": cmd_kind,
                            "match": m.group(0).strip(),
                            "message": (
                                f"forbidden writeback command ({cmd_kind}) detected in "
                                f"{source_label} line {line_no}"
                            ),
                        }
                    )
                    break
    return findings


def cmd_audit_preflight(args: argparse.Namespace) -> Tuple[int, Dict[str, Any]]:
    _validate_dir(args.workdir, "--workdir")

    if not args.report and not args.text and not args.rulings_json:
        raise CliInputError(
            "audit-preflight requires at least one of --report, --text, or --rulings-json"
        )

    registered_ac: Set[Tuple[str, str]] = set()
    has_context_map = False
    if args.context_map is not None:
        _, cmap_text = _read_utf8_file(args.context_map, "--context-map")
        registered_ac = _parse_context_map(cmap_text)
        has_context_map = True

    text_sources: List[Tuple[str, str]] = []
    if args.report is not None:
        _, report_text = _read_utf8_file(args.report, "--report")
        text_sources.append(("report", report_text))
    if args.text is not None:
        _, extra_text = _read_utf8_file(args.text, "--text")
        text_sources.append(("text", extra_text))

    rulings: List[Dict[str, Any]] = []
    if args.rulings_json is not None:
        rulings = _validate_and_load_rulings(args.rulings_json)

    findings: List[Dict[str, Any]] = []
    checked_ac_refs = 0

    # 1. AC_REF_UNREGISTERED & 4. READONLY_WRITEBACK_FORBIDDEN
    for src_label, content in text_sources:
        for line_no, line in enumerate(content.splitlines(), start=1):
            for m in AC_REF_RE.finditer(line):
                checked_ac_refs += 1
                src_id = m.group(1)
                rel_path = _normalize_rel_path(m.group(2))
                if (not has_context_map) or ((src_id, rel_path) not in registered_ac):
                    findings.append(
                        {
                            "rule_id": "AC_REF_UNREGISTERED",
                            "source": src_label,
                            "line": line_no,
                            "ref": m.group(0),
                            "source_id": src_id,
                            "rel_path": rel_path,
                            "message": (
                                f"unregistered AC reference {m.group(0)} in "
                                f"{src_label} line {line_no}"
                                + (
                                    " (--context-map not provided)"
                                    if not has_context_map
                                    else ""
                                )
                            ),
                        }
                    )
        findings.extend(_scan_writeback_violations(src_label, content))

    # 2. RAG_SOURCE_HASH_MISMATCH & 3. RAG_DRAFT_CLASS_C_BLOCK
    for idx, entry in enumerate(rulings):
        entry_id = entry.get("id", f"index:{idx}")
        mismatch_fields = _collect_hash_mismatch_states(entry)
        for field in mismatch_fields:
            findings.append(
                {
                    "rule_id": "RAG_SOURCE_HASH_MISMATCH",
                    "ruling_id": entry_id,
                    "field": field,
                    "message": (
                        f"ruling '{entry_id}' has SOURCE_HASH_MISMATCH at {field}"
                    ),
                }
            )
        if _is_draft_class_c_block(entry):
            findings.append(
                {
                    "rule_id": "RAG_DRAFT_CLASS_C_BLOCK",
                    "ruling_id": entry_id,
                    "message": (
                        f"draft ruling '{entry_id}' cannot be used for Class C blocking"
                    ),
                }
            )

    ok = len(findings) == 0
    payload: Dict[str, Any] = {
        "gate": "audit-preflight",
        "ok": ok,
        "finding_count": len(findings),
        "findings": findings,
        "checked_ac_refs": checked_ac_refs,
        "checked_rulings": len(rulings),
        "summary": (
            f"audit-preflight passed ({checked_ac_refs} AC ref(s), {len(rulings)} ruling(s))"
            if ok
            else f"audit-preflight failed with {len(findings)} finding(s)"
        ),
    }
    return (0 if ok else 1), payload


# ---------------------------------------------------------------------------
# CLI entrypoint
# ---------------------------------------------------------------------------


def _build_parser() -> _StrictArgumentParser:
    parser = _StrictArgumentParser(
        prog="l0-audit-gates.py",
        description="Deterministic L0 audit reference verifier and preflight governance gate (WF-11, WF-13).",
    )
    sub = parser.add_subparsers(dest="subcommand")

    p_refs = sub.add_parser(
        "verify-refs",
        help="Verify [阻塞] file:line anchors, path safety, window symbols, and command evidence (WF-11).",
    )
    p_refs.add_argument("--report", required=True, help="Path to audit report Markdown file.")
    p_refs.add_argument("--workdir", required=True, help="Target repository working directory.")
    p_refs.add_argument(
        "--window",
        default="5",
        help="Line window radius around referenced anchors for symbol checks (default: 5).",
    )

    p_pre = sub.add_parser(
        "audit-preflight",
        help="Verify [ac:...] registry, RAG source hashes, draft Class C ban, and read-only writeback ban (WF-13).",
    )
    p_pre.add_argument("--workdir", required=True, help="Target repository working directory.")
    p_pre.add_argument("--context-map", default=None, help="Optional path to context-map.md.")
    p_pre.add_argument("--report", default=None, help="Optional path to audit report file.")
    p_pre.add_argument("--text", default=None, help="Optional path to prompt/text file.")
    p_pre.add_argument("--rulings-json", default=None, help="Optional path to rulings/RAG status JSON.")

    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = _build_parser()
    try:
        args = parser.parse_args(argv)
        if not args.subcommand:
            raise CliInputError("a subcommand is required: verify-refs | audit-preflight")
        if args.subcommand == "verify-refs":
            rc, payload = cmd_verify_refs(args)
        elif args.subcommand == "audit-preflight":
            rc, payload = cmd_audit_preflight(args)
        else:
            raise CliInputError(f"unknown subcommand: {args.subcommand}")
    except CliInputError as exc:
        sys.stderr.write(f"Error: {exc}\n")
        return 2
    except SystemExit as exc:
        code = exc.code if isinstance(exc.code, int) else 2
        return code
    except OSError as exc:
        sys.stderr.write(f"Error: I/O failure: {exc}\n")
        return 2

    sys.stdout.write(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
