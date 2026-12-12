#!/usr/bin/env python3
"""Safe idempotent MCP server configuration writer for JSON and TOML files.

Compatible with Python 3.9+ stdlib (`python3 -B -I`).
"""

import datetime
import json
import os
import re
import stat
import sys
import tempfile

try:
    import tomllib  # type: ignore[attr-defined]
except ImportError:
    tomllib = None

EXIT_OK = 0
EXIT_USAGE = 1
EXIT_PARSE_ERROR = 2
EXIT_UNSAFE_VALUE = 3

SERVER_NAME_RE = re.compile(r"^[A-Za-z0-9._-]+$")
BARE_KEY_RE = re.compile(r"^[A-Za-z0-9_-]+$")
WIN_ABS_PATH_RE = re.compile(r"^[A-Za-z]:[/\\].*")
HEX_4_RE = re.compile(r"^[0-9A-Fa-f]{4}$")
HEX_8_RE = re.compile(r"^[0-9A-Fa-f]{8}$")
INT_DEC_RE = re.compile(r"^[+-]?(?:0|[1-9](?:_?[0-9])*)$")
INT_BASE_RE = re.compile(r"^0(?:x[0-9A-Fa-f](?:_?[0-9A-Fa-f])*|o[0-7](?:_?[0-7])*|b[01](?:_?[01])*)$")
FLOAT_RE = re.compile(
    r"^[+-]?(?:0|[1-9](?:_?[0-9])*)(?:\.[0-9](?:_?[0-9])*(?:[eE][+-]?[0-9](?:_?[0-9])*)?|[eE][+-]?[0-9](?:_?[0-9])*)$"
)
DATE_OR_TIME_RE = re.compile(
    r"^(?:\d{4}-\d{2}-\d{2}(?:[Tt ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:[Zz]|[+-]\d{2}:\d{2})?)?|\d{2}:\d{2}:\d{2}(?:\.\d+)?)$"
)
DATETIME_PARTS_RE = re.compile(
    r"^(?:"
    r"(?P<year>\d{4})-(?P<month>\d{2})-(?P<day>\d{2})"
    r"(?:[Tt ](?P<hour>\d{2}):(?P<minute>\d{2}):(?P<second>\d{2})(?:\.(?P<frac>\d+))?"
    r"(?P<tz>[Zz]|(?P<tz_sign>[+-])(?P<tz_hour>\d{2}):(?P<tz_min>\d{2}))?)?"
    r"|"
    r"(?P<lhour>\d{2}):(?P<lminute>\d{2}):(?P<lsecond>\d{2})(?:\.(?P<lfrac>\d+))?"
    r")$"
)


class ConfigParseError(Exception):
    """Raised when an existing config file cannot be safely parsed."""


def _validate_toml_datetime(token: str, line_num: int) -> None:
    """Validate TOML date/time/datetime component ranges using datetime."""
    m = DATETIME_PARTS_RE.fullmatch(token)
    if not m:
        raise ConfigParseError(f"invalid date/time '{token}' at line {line_num}")
    try:
        if m.group("year") is not None:
            d = datetime.date(int(m.group("year")), int(m.group("month")), int(m.group("day")))
            if m.group("hour") is not None:
                hour = int(m.group("hour"))
                minute = int(m.group("minute"))
                second = int(m.group("second"))
                if not (0 <= second <= 60):
                    raise ValueError("second must be in 0..60")
                frac = m.group("frac") or ""
                micro = int((frac + "000000")[:6])
                tz_str = m.group("tz")
                tzinfo = None
                if tz_str is not None:
                    if tz_str in ("Z", "z"):
                        tzinfo = datetime.timezone.utc
                    else:
                        tz_hour = int(m.group("tz_hour"))
                        tz_min = int(m.group("tz_min"))
                        if not (0 <= tz_hour <= 23 and 0 <= tz_min <= 59):
                            raise ValueError("timezone offset out of range")
                        delta = datetime.timedelta(hours=tz_hour, minutes=tz_min)
                        if m.group("tz_sign") == "-":
                            delta = -delta
                        tzinfo = datetime.timezone(delta)
                datetime.datetime(
                    d.year,
                    d.month,
                    d.day,
                    hour,
                    minute,
                    59 if second == 60 else second,
                    micro,
                    tzinfo=tzinfo,
                )
        else:
            hour = int(m.group("lhour"))
            minute = int(m.group("lminute"))
            second = int(m.group("lsecond"))
            if not (0 <= second <= 60):
                raise ValueError("second must be in 0..60")
            frac = m.group("lfrac") or ""
            micro = int((frac + "000000")[:6])
            datetime.time(hour, minute, 59 if second == 60 else second, micro)
    except ValueError as exc:
        raise ConfigParseError(f"invalid date/time '{token}' at line {line_num}: {exc}") from exc


def _has_disallowed_path_chars(val: str) -> bool:
    if '"' in val or "\\" in val:
        return True
    for ch in val:
        code = ord(ch)
        if code < 0x20 or code == 0x7F:
            return True
    return False


def _has_disallowed_cmd_chars(val: str) -> bool:
    if any(ch in val for ch in ('"', "'", "\\", "$", "`")):
        return True
    for ch in val:
        code = ord(ch)
        if code < 0x20 or code == 0x7F:
            return True
    return False


def _is_abs_path(val: str) -> bool:
    return os.path.isabs(val) or val.startswith("/") or bool(WIN_ABS_PATH_RE.fullmatch(val))


def validate_inputs(
    fmt: str,
    config_path: str,
    server_name: str,
    rag_mcp_py: str,
    db_path: str,
    action: str,
    python_bin: str = "python3",
) -> int:
    if fmt not in ("json", "toml"):
        sys.stderr.write(f"Error: unsupported format '{fmt}' (expected json or toml)\n")
        return EXIT_USAGE
    if action not in ("check", "apply"):
        sys.stderr.write(f"Error: unsupported action '{action}' (expected check or apply)\n")
        return EXIT_USAGE

    for arg_val in (config_path, server_name, rag_mcp_py, db_path, python_bin):
        if "\x00" in arg_val:
            sys.stderr.write("Error: NUL byte is not allowed in arguments\n")
            return EXIT_UNSAFE_VALUE

    if not config_path or config_path.strip() == "":
        sys.stderr.write("Error: config_path must be non-empty\n")
        return EXIT_UNSAFE_VALUE

    if not python_bin or python_bin.strip() == "":
        sys.stderr.write("Error: python_bin must be non-empty\n")
        return EXIT_UNSAFE_VALUE
    if python_bin.startswith("-"):
        sys.stderr.write("Error: python_bin must not start with '-'\n")
        return EXIT_UNSAFE_VALUE
    if _has_disallowed_cmd_chars(python_bin):
        sys.stderr.write(
            "Error: python_bin contains disallowed character (quote, backslash, $, backtick, or control char)\n"
        )
        return EXIT_UNSAFE_VALUE

    if not SERVER_NAME_RE.fullmatch(server_name):
        sys.stderr.write(
            f"Error: invalid server_name '{server_name}' (allowed: [A-Za-z0-9._-]+)\n"
        )
        return EXIT_UNSAFE_VALUE

    for label, path_val in (("rag_mcp_py", rag_mcp_py), ("db_path", db_path)):
        if not path_val or not _is_abs_path(path_val):
            sys.stderr.write(f"Error: {label} must be a non-empty absolute path\n")
            return EXIT_UNSAFE_VALUE
        if _has_disallowed_path_chars(path_val):
            sys.stderr.write(
                f"Error: {label} contains disallowed character (quote, backslash, or control char)\n"
            )
            return EXIT_UNSAFE_VALUE

    if os.path.basename(rag_mcp_py) != "rag_mcp.py":
        sys.stderr.write(
            f"Error: rag_mcp_py basename must strictly be 'rag_mcp.py' (got '{os.path.basename(rag_mcp_py)}')\n"
        )
        return EXIT_UNSAFE_VALUE

    return EXIT_OK


def resolve_target_path(config_path: str) -> str:
    try:
        if os.path.islink(config_path):
            # Probe for symlink loop even if target does not exist yet
            try:
                os.stat(config_path)
            except FileNotFoundError:
                pass
        real_path = os.path.realpath(config_path)
    except OSError as exc:
        raise ConfigParseError(f"cannot resolve config path '{config_path}': {exc}") from exc

    if os.path.isdir(real_path):
        raise ConfigParseError(f"config path '{real_path}' is a directory")
    return real_path


def read_target_text(real_path: str):
    if not os.path.exists(real_path):
        return None
    try:
        with open(real_path, "r", encoding="utf-8", newline="") as f:
            return f.read()
    except (OSError, UnicodeDecodeError) as exc:
        raise ConfigParseError(f"cannot read config file '{real_path}': {exc}") from exc


def atomic_write_text(real_path: str, content: str) -> None:
    parent_dir = os.path.dirname(real_path)
    if parent_dir:
        os.makedirs(parent_dir, exist_ok=True)

    existing_mode = None
    try:
        st = os.stat(real_path)
        existing_mode = stat.S_IMODE(st.st_mode)
    except FileNotFoundError:
        existing_mode = None

    fd, tmp_path = tempfile.mkstemp(
        prefix=".rag-mcp-cfg.",
        suffix=".tmp",
        dir=parent_dir or ".",
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as f:
            f.write(content)
            f.flush()
            os.fsync(f.fileno())
        if existing_mode is not None:
            os.chmod(tmp_path, existing_mode)
        os.replace(tmp_path, real_path)
    except BaseException:
        try:
            if os.path.exists(tmp_path):
                os.unlink(tmp_path)
        except OSError:
            pass
        raise


def handle_json(
    real_path: str,
    server_name: str,
    expected_entry: dict,
    action: str,
) -> str:
    raw = read_target_text(real_path)
    if raw is None or raw.strip() == "":
        if action == "check":
            return "missing"
        payload = {"mcpServers": {server_name: expected_entry}}
        atomic_write_text(real_path, json.dumps(payload, indent=2, ensure_ascii=False) + "\n")
        return "created"

    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise ConfigParseError(f"invalid JSON in '{real_path}': {exc}") from exc

    if not isinstance(data, dict):
        raise ConfigParseError(f"JSON root in '{real_path}' must be an object")

    if "mcpServers" in data and not isinstance(data["mcpServers"], dict):
        raise ConfigParseError(f"'mcpServers' in '{real_path}' must be an object")

    mcp_servers = data.get("mcpServers")
    if isinstance(mcp_servers, dict) and mcp_servers.get(server_name) == expected_entry:
        return "unchanged"

    if action == "check":
        return "mismatch"

    if "mcpServers" not in data:
        data["mcpServers"] = {}
    data["mcpServers"][server_name] = expected_entry
    atomic_write_text(real_path, json.dumps(data, indent=2, ensure_ascii=False) + "\n")
    return "updated"


class _TomlSection:
    def __init__(self, kind: str, path: tuple, header_line: int):
        self.kind = kind  # "table" or "array_table"
        self.path = path
        self.header_line = header_line
        self.end_line = None


class _TomlKVStatement:
    def __init__(self, path: tuple, start_line: int, end_line: int):
        self.path = path
        self.start_line = start_line
        self.end_line = end_line


class _InlineTableEntry:
    def __init__(self, key_path: tuple, start_pos: int, val_start_pos: int, val_end_pos: int, comma_pos):
        self.key_path = key_path
        self.start_pos = start_pos
        self.val_start_pos = val_start_pos
        self.val_end_pos = val_end_pos
        self.comma_pos = comma_pos


class _InlineTableSpan:
    def __init__(self, path: tuple, open_pos: int, close_pos: int, entries: list):
        self.path = path
        self.open_pos = open_pos
        self.close_pos = close_pos
        self.entries = entries


def _split_lf_lines(text: str) -> list:
    """Split text strictly on LF ('\\n'), preserving line endings (ignores U+2028/U+2029)."""
    if not text:
        return []
    parts = text.split("\n")
    if parts[-1] == "":
        return [p + "\n" for p in parts[:-1]]
    return [p + "\n" for p in parts[:-1]] + [parts[-1]]


class _TomlParser:
    """Minimal strict TOML 1.0 scanner/parser with line-span tracking."""

    def __init__(self, text: str):
        self.text = text
        self.n = len(text)
        self.pos = 0
        self.line = 0
        self.sections = []
        self.kv_statements = []
        self.root = {}
        self._explicit_tables = set()
        self._dotted_tables = set()
        self._array_tables = set()
        self._sealed_inline = set()
        self.mcp_servers_inline = None

    def _eof(self) -> bool:
        return self.pos >= self.n

    def _peek(self, offset: int = 0) -> str:
        idx = self.pos + offset
        if idx >= self.n:
            return ""
        return self.text[idx]

    def _advance(self, count: int = 1) -> str:
        out = self.text[self.pos : self.pos + count]
        self.line += out.count("\n")
        self.pos += count
        return out

    def _skip_hws(self) -> None:
        while self.pos < self.n and self.text[self.pos] in (" ", "\t"):
            self.pos += 1

    def _skip_comment_to_eol(self) -> None:
        if self._peek() == "#":
            while self.pos < self.n and self.text[self.pos] not in ("\r", "\n"):
                ch = self.text[self.pos]
                if ord(ch) < 0x20 and ch != "\t":
                    raise ConfigParseError(f"invalid control char in comment at line {self.line + 1}")
                self.pos += 1

    def _consume_eol_or_eof(self) -> bool:
        if self._eof():
            return True
        if self.text[self.pos : self.pos + 2] == "\r\n":
            self._advance(2)
            return True
        if self.text[self.pos] == "\n":
            self._advance(1)
            return True
        return False

    def _skip_ws_nl_comments(self) -> None:
        while not self._eof():
            ch = self._peek()
            if ch in (" ", "\t"):
                self.pos += 1
            elif ch == "#":
                self._skip_comment_to_eol()
            elif ch == "\r":
                if self._peek(1) == "\n":
                    self._advance(2)
                else:
                    raise ConfigParseError(f"bare CR at line {self.line + 1}")
            elif ch == "\n":
                self._advance(1)
            else:
                break

    def _parse_basic_string(self, multiline: bool) -> str:
        start_line = self.line + 1
        quote_len = 3 if multiline else 1
        self._advance(quote_len)
        if multiline:
            if self.text[self.pos : self.pos + 2] == "\r\n":
                self._advance(2)
            elif self._peek() == "\n":
                self._advance(1)

        chars = []
        while not self._eof():
            ch = self._peek()
            if multiline and self.text[self.pos : self.pos + 3] == '"""':
                # Handle up to 2 extra quotes before closing """
                qcount = 0
                while self._peek(qcount) == '"' and qcount < 5:
                    qcount += 1
                if qcount > 5:
                    raise ConfigParseError(f"too many quotes in multiline string at line {self.line + 1}")
                if qcount == 3:
                    self._advance(3)
                    return "".join(chars)
                if qcount in (4, 5):
                    # Check if followed immediately by another quote (6+)
                    if self._peek(qcount) == '"':
                        raise ConfigParseError(f"too many quotes in multiline string at line {self.line + 1}")
                    chars.append('"' * (qcount - 3))
                    self._advance(qcount)
                    return "".join(chars)
            if not multiline and ch == '"':
                self._advance(1)
                return "".join(chars)
            if not multiline and ch in ("\r", "\n"):
                raise ConfigParseError(f"unterminated string at line {start_line}")
            if ch == "\\":
                self._advance(1)
                if self._eof():
                    raise ConfigParseError(f"unterminated escape at line {self.line + 1}")
                esc = self._peek()
                if multiline and esc in (" ", "\t", "\r", "\n"):
                    # Line-ending backslash trims ws and newlines
                    seen_nl = False
                    while not self._eof() and self._peek() in (" ", "\t", "\r", "\n"):
                        if self._peek() == "\r":
                            if self._peek(1) != "\n":
                                raise ConfigParseError(f"bare CR in string at line {self.line + 1}")
                            self._advance(2)
                            seen_nl = True
                        elif self._peek() == "\n":
                            self._advance(1)
                            seen_nl = True
                        else:
                            self._advance(1)
                    if not seen_nl:
                        raise ConfigParseError(f"invalid backslash escape at line {self.line + 1}")
                    continue
                self._advance(1)
                simple = {
                    '"': '"',
                    "\\": "\\",
                    "b": "\b",
                    "f": "\f",
                    "n": "\n",
                    "r": "\r",
                    "t": "\t",
                }
                if esc in simple:
                    chars.append(simple[esc])
                elif esc == "u":
                    hx = self._advance(4)
                    if not HEX_4_RE.fullmatch(hx):
                        raise ConfigParseError(f"invalid \\u escape at line {self.line + 1}")
                    chars.append(chr(int(hx, 16)))
                elif esc == "U":
                    hx = self._advance(8)
                    if not HEX_8_RE.fullmatch(hx):
                        raise ConfigParseError(f"invalid \\U escape at line {self.line + 1}")
                    chars.append(chr(int(hx, 16)))
                else:
                    raise ConfigParseError(f"invalid escape '\\{esc}' at line {self.line + 1}")
                continue

            if ch == "\r":
                if self._peek(1) == "\n":
                    self._advance(2)
                    chars.append("\n")
                    continue
                raise ConfigParseError(f"bare CR in string at line {self.line + 1}")
            if ch == "\n":
                self._advance(1)
                chars.append("\n")
                continue
            code = ord(ch)
            if (code < 0x20 and ch != "\t") or code == 0x7F:
                raise ConfigParseError(f"invalid control char in string at line {self.line + 1}")
            chars.append(self._advance(1))

        raise ConfigParseError(f"unterminated string starting at line {start_line}")

    def _parse_literal_string(self, multiline: bool) -> str:
        start_line = self.line + 1
        quote_len = 3 if multiline else 1
        self._advance(quote_len)
        if multiline:
            if self.text[self.pos : self.pos + 2] == "\r\n":
                self._advance(2)
            elif self._peek() == "\n":
                self._advance(1)

        chars = []
        while not self._eof():
            ch = self._peek()
            if multiline and self.text[self.pos : self.pos + 3] == "'''":
                qcount = 0
                while self._peek(qcount) == "'" and qcount < 5:
                    qcount += 1
                if qcount in (3, 4, 5) and self._peek(qcount) != "'":
                    chars.append("'" * (qcount - 3))
                    self._advance(qcount)
                    return "".join(chars)
                if qcount >= 5 and self._peek(qcount) == "'":
                    raise ConfigParseError(f"too many quotes in multiline literal string at line {self.line + 1}")
            if not multiline and ch == "'":
                self._advance(1)
                return "".join(chars)
            if not multiline and ch in ("\r", "\n"):
                raise ConfigParseError(f"unterminated literal string at line {start_line}")
            if ch == "\r":
                if self._peek(1) == "\n":
                    self._advance(2)
                    chars.append("\n")
                    continue
                raise ConfigParseError(f"bare CR in literal string at line {self.line + 1}")
            if ch == "\n":
                self._advance(1)
                chars.append("\n")
                continue
            code = ord(ch)
            if (code < 0x20 and ch != "\t") or code == 0x7F:
                raise ConfigParseError(f"invalid control char in literal string at line {self.line + 1}")
            chars.append(self._advance(1))

        raise ConfigParseError(f"unterminated literal string starting at line {start_line}")

    def _parse_single_key(self) -> str:
        self._skip_hws()
        ch = self._peek()
        if ch == '"':
            if self.text[self.pos : self.pos + 3] == '"""':
                raise ConfigParseError(f"multiline string cannot be a key at line {self.line + 1}")
            return self._parse_basic_string(multiline=False)
        if ch == "'":
            if self.text[self.pos : self.pos + 3] == "'''":
                raise ConfigParseError(f"multiline string cannot be a key at line {self.line + 1}")
            return self._parse_literal_string(multiline=False)
        start = self.pos
        while self.pos < self.n and (
            self.text[self.pos].isalnum() or self.text[self.pos] in ("_", "-")
        ):
            self.pos += 1
        key = self.text[start : self.pos]
        if not key or not BARE_KEY_RE.fullmatch(key):
            raise ConfigParseError(f"expected key at line {self.line + 1}")
        return key

    def _parse_key_path(self) -> tuple:
        parts = [self._parse_single_key()]
        while True:
            self._skip_hws()
            if self._peek() == ".":
                self._advance(1)
                parts.append(self._parse_single_key())
            else:
                break
        return tuple(parts)

    def _parse_scalar(self):
        start = self.pos
        while self.pos < self.n and self.text[self.pos] not in (" ", "\t", "#", ",", "]", "}", "\r", "\n"):
            self.pos += 1
        token = self.text[start : self.pos]
        if not token:
            raise ConfigParseError(f"missing value at line {self.line + 1}")

        # Handle datetime with space separator e.g. 1979-05-27 07:32:00
        if re.fullmatch(r"^\d{4}-\d{2}-\d{2}$", token):
            save_pos = self.pos
            if self._peek() == " ":
                self.pos += 1
                t_start = self.pos
                while self.pos < self.n and self.text[self.pos] not in (" ", "\t", "#", ",", "]", "}", "\r", "\n"):
                    self.pos += 1
                cand = token + " " + self.text[t_start : self.pos]
                if DATE_OR_TIME_RE.fullmatch(cand):
                    _validate_toml_datetime(cand, self.line + 1)
                    return cand
                self.pos = save_pos

        if token == "true":
            return True
        if token == "false":
            return False
        if token in ("inf", "+inf", "-inf", "nan", "+nan", "-nan"):
            return float(token)
        if INT_DEC_RE.fullmatch(token):
            return int(token.replace("_", ""), 10)
        if INT_BASE_RE.fullmatch(token):
            return int(token.replace("_", ""), 0)
        if FLOAT_RE.fullmatch(token):
            return float(token.replace("_", ""))
        if DATE_OR_TIME_RE.fullmatch(token):
            _validate_toml_datetime(token, self.line + 1)
            return token

        raise ConfigParseError(f"invalid value '{token}' at line {self.line + 1}")

    def _parse_array(self) -> list:
        start_line = self.line + 1
        self._advance(1)  # '['
        items = []
        while True:
            self._skip_ws_nl_comments()
            if self._eof():
                raise ConfigParseError(f"unterminated array starting at line {start_line}")
            if self._peek() == "]":
                self._advance(1)
                return items
            items.append(self._parse_value(None))
            self._skip_ws_nl_comments()
            if self._peek() == ",":
                self._advance(1)
                continue
            if self._peek() == "]":
                self._advance(1)
                return items
            raise ConfigParseError(f"expected ',' or ']' in array at line {self.line + 1}")

    def _parse_inline_table(self, inline_path=None, scoped_path=None) -> dict:
        start_line = self.line + 1
        open_pos = self.pos
        self._advance(1)  # '{'
        tbl = {}
        entries = []
        local_sealed = set()
        self._skip_ws_nl_comments()
        if self._peek() == "}":
            close_pos = self.pos
            self._advance(1)
            if inline_path == ("mcp_servers",):
                self.mcp_servers_inline = _InlineTableSpan(inline_path, open_pos, close_pos, entries)
            return tbl
        while True:
            self._skip_ws_nl_comments()
            if self._eof():
                raise ConfigParseError(f"unterminated inline table starting at line {start_line}")
            if self._peek() == "}":
                close_pos = self.pos
                self._advance(1)
                if inline_path == ("mcp_servers",):
                    self.mcp_servers_inline = _InlineTableSpan(inline_path, open_pos, close_pos, entries)
                return tbl
            entry_start = self.pos
            key_path = self._parse_key_path()
            self._skip_hws()
            if self._peek() != "=":
                raise ConfigParseError(f"expected '=' in inline table at line {self.line + 1}")
            self._advance(1)
            self._skip_hws()
            val_start = self.pos
            sub_path = (inline_path + key_path) if inline_path is not None else None
            sub_scoped = (
                (scoped_path + tuple((p, None) for p in key_path))
                if scoped_path is not None
                else None
            )
            val = self._parse_value(sub_path, sub_scoped)
            val_end = self.pos
            self._insert_dotted(
                tbl,
                key_path,
                val,
                inline_path,
                local_sealed=local_sealed,
                scoped_base=scoped_path,
            )
            self._skip_ws_nl_comments()
            if self._peek() == ",":
                comma_pos = self.pos
                self._advance(1)
                entries.append(_InlineTableEntry(key_path, entry_start, val_start, val_end, comma_pos))
                continue
            if self._peek() == "}":
                close_pos = self.pos
                self._advance(1)
                entries.append(_InlineTableEntry(key_path, entry_start, val_start, val_end, None))
                if inline_path == ("mcp_servers",):
                    self.mcp_servers_inline = _InlineTableSpan(inline_path, open_pos, close_pos, entries)
                return tbl
            raise ConfigParseError(f"expected ',' or '}}' in inline table at line {self.line + 1}")

    def _parse_value(self, value_path=None, scoped_path=None):
        if self._eof():
            raise ConfigParseError(f"unexpected EOF expecting value at line {self.line + 1}")
        ch = self._peek()
        if ch == '"':
            if self.text[self.pos : self.pos + 3] == '"""':
                return self._parse_basic_string(multiline=True)
            return self._parse_basic_string(multiline=False)
        if ch == "'":
            if self.text[self.pos : self.pos + 3] == "'''":
                return self._parse_literal_string(multiline=True)
            return self._parse_literal_string(multiline=False)
        if ch == "[":
            return self._parse_array()
        if ch == "{":
            return self._parse_inline_table(value_path, scoped_path)
        return self._parse_scalar()

    def _resolve_table_container(self, path: tuple, for_header: bool, is_array_table: bool = False):
        cur = self.root
        scoped = ()
        for i, part in enumerate(path):
            prefix = path[: i + 1]
            list_key = scoped + (part,)
            table_key = scoped + ((part, None),)
            is_last = i == len(path) - 1
            if table_key in self._sealed_inline:
                raise ConfigParseError(f"cannot extend inline table '{'.'.join(prefix)}'")
            if part not in cur:
                if is_last and is_array_table:
                    cur[part] = []
                    self._array_tables.add(list_key)
                else:
                    cur[part] = {}
            node = cur[part]
            if is_last:
                if for_header:
                    if is_array_table:
                        if not isinstance(node, list) or list_key not in self._array_tables:
                            raise ConfigParseError(f"cannot redefine '{'.'.join(path)}' as array of tables")
                        idx = len(node)
                        new_tbl = {}
                        node.append(new_tbl)
                        return new_tbl, scoped + ((part, idx),)
                    if (
                        not isinstance(node, dict)
                        or table_key in self._explicit_tables
                        or table_key in self._dotted_tables
                        or list_key in self._array_tables
                    ):
                        raise ConfigParseError(f"duplicate or conflicting table '{'.'.join(path)}'")
                    self._explicit_tables.add(table_key)
                    return node, table_key
                if isinstance(node, list):
                    if list_key not in self._array_tables or not node:
                        raise ConfigParseError(f"invalid table path '{'.'.join(path)}'")
                    return node[-1], scoped + ((part, len(node) - 1),)
                return node, table_key
            else:
                if isinstance(node, list):
                    if list_key not in self._array_tables or not node:
                        raise ConfigParseError(f"invalid table path '{'.'.join(path)}'")
                    scoped = scoped + ((part, len(node) - 1),)
                    cur = node[-1]
                elif isinstance(node, dict):
                    scoped = table_key
                    cur = node
                else:
                    raise ConfigParseError(f"key '{'.'.join(prefix)}' is not a table")
        return cur, scoped

    def _insert_dotted(
        self,
        target: dict,
        key_path: tuple,
        val,
        base_path,
        local_sealed=None,
        scoped_base=None,
    ) -> None:
        cur = target
        for i, part in enumerate(key_path[:-1]):
            prefix = key_path[: i + 1]
            full = (base_path + prefix) if base_path is not None else prefix
            scoped_prefix = (
                (scoped_base + tuple((p, None) for p in prefix))
                if scoped_base is not None
                else None
            )
            if (scoped_prefix is not None and scoped_prefix in self._sealed_inline) or (
                local_sealed is not None and prefix in local_sealed
            ):
                raise ConfigParseError(f"cannot extend inline table '{'.'.join(full)}'")
            if part not in cur:
                cur[part] = {}
                if scoped_prefix is not None:
                    self._dotted_tables.add(scoped_prefix)
            elif not isinstance(cur[part], dict):
                raise ConfigParseError(f"key '{'.'.join(full)}' is not a table")
            cur = cur[part]
        leaf = key_path[-1]
        full_leaf = (base_path + key_path) if base_path is not None else key_path
        if leaf in cur:
            raise ConfigParseError(f"duplicate key '{'.'.join(full_leaf)}'")
        if isinstance(val, dict):
            if scoped_base is not None:
                self._sealed_inline.add(scoped_base + tuple((p, None) for p in key_path))
            if local_sealed is not None:
                local_sealed.add(key_path)
        cur[leaf] = val

    def parse(self) -> None:
        current_table = self.root
        current_path = ()
        current_scoped = ()
        while not self._eof():
            self._skip_ws_nl_comments()
            if self._eof():
                break
            stmt_line = self.line
            if self._peek() == "[":
                if self.sections and self.sections[-1].end_line is None:
                    self.sections[-1].end_line = stmt_line
                is_array = self.text[self.pos : self.pos + 2] == "[["
                self._advance(2 if is_array else 1)
                path = self._parse_key_path()
                self._skip_hws()
                if is_array:
                    if self.text[self.pos : self.pos + 2] != "]]":
                        raise ConfigParseError(f"expected ']]' at line {stmt_line + 1}")
                    self._advance(2)
                else:
                    if self._peek() != "]":
                        raise ConfigParseError(f"expected ']' at line {stmt_line + 1}")
                    self._advance(1)
                self._skip_hws()
                self._skip_comment_to_eol()
                if not self._consume_eol_or_eof():
                    raise ConfigParseError(f"unexpected trailing characters after table header at line {stmt_line + 1}")
                current_table, current_scoped = self._resolve_table_container(
                    path, for_header=True, is_array_table=is_array
                )
                current_path = path
                sec = _TomlSection("array_table" if is_array else "table", path, stmt_line)
                self.sections.append(sec)
            else:
                key_path = self._parse_key_path()
                self._skip_hws()
                if self._peek() != "=":
                    raise ConfigParseError(f"expected '=' after key at line {stmt_line + 1}")
                self._advance(1)
                self._skip_hws()
                val = self._parse_value(
                    current_path + key_path,
                    current_scoped + tuple((p, None) for p in key_path),
                )
                self._skip_hws()
                self._skip_comment_to_eol()
                if not self._consume_eol_or_eof():
                    raise ConfigParseError(f"unexpected trailing characters after value at line {self.line + 1}")
                self._insert_dotted(
                    current_table,
                    key_path,
                    val,
                    current_path,
                    scoped_base=current_scoped,
                )
                end_line = self.line if self.pos == self.n and (self.n == 0 or self.text.endswith("\n")) else (self.line + 1 if self._eof() else self.line)
                self.kv_statements.append(_TomlKVStatement(current_path + key_path, stmt_line, end_line))

        total_lines = len(_split_lf_lines(self.text))
        if self.sections and self.sections[-1].end_line is None:
            self.sections[-1].end_line = total_lines


def _toml_header_for_server(server_name: str) -> str:
    if BARE_KEY_RE.fullmatch(server_name):
        return f"[mcp_servers.{server_name}]"
    return f'[mcp_servers."{server_name}"]'


def _format_toml_section(
    server_name: str,
    rag_mcp_py: str,
    db_path: str,
    eol: str,
    python_bin: str = "python3",
) -> str:
    header = _toml_header_for_server(server_name)
    return (
        f"{header}{eol}"
        f'command = "{python_bin}"{eol}'
        f'args = ["{rag_mcp_py}", "--db", "{db_path}"]{eol}'
    )


def _format_toml_inline_value(
    rag_mcp_py: str,
    db_path: str,
    python_bin: str = "python3",
) -> str:
    return f'{{ command = "{python_bin}", args = ["{rag_mcp_py}", "--db", "{db_path}"] }}'


def _format_toml_inline_entry(
    server_name: str,
    rag_mcp_py: str,
    db_path: str,
    python_bin: str = "python3",
) -> str:
    return f'"{server_name}" = {_format_toml_inline_value(rag_mcp_py, db_path, python_bin)}'


def _apply_pos_edits(text: str, edits: list) -> str:
    # Each edit is (start, end, replacement); apply in reverse order without overlaps.
    for start, end, repl in sorted(edits, key=lambda e: (e[0], e[1]), reverse=True):
        text = text[:start] + repl + text[end:]
    return text


def _edit_inline_mcp_servers(
    raw: str,
    span: _InlineTableSpan,
    server_name: str,
    rag_mcp_py: str,
    db_path: str,
    eol: str,
    python_bin: str = "python3",
) -> str:
    entries = span.entries
    matching_indices = [i for i, e in enumerate(entries) if e.key_path[0] == server_name]
    formatted_val = _format_toml_inline_value(rag_mcp_py, db_path, python_bin)
    formatted_entry = _format_toml_inline_entry(server_name, rag_mcp_py, db_path, python_bin)

    if len(matching_indices) == 1 and len(entries[matching_indices[0]].key_path) == 1:
        entry = entries[matching_indices[0]]
        return _apply_pos_edits(raw, [(entry.val_start_pos, entry.val_end_pos, formatted_val)])

    if len(matching_indices) == 0:
        if not entries:
            between = raw[span.open_pos + 1 : span.close_pos]
            if "\n" not in between:
                return _apply_pos_edits(raw, [(span.open_pos + 1, span.close_pos, f" {formatted_entry} ")])
            last_nl = raw.rfind("\n", 0, span.close_pos)
            close_indent = raw[last_nl + 1 : span.close_pos]
            entry_indent = close_indent + "  " if close_indent.strip() == "" else "  "
            return _apply_pos_edits(raw, [(last_nl + 1, last_nl + 1, f"{entry_indent}{formatted_entry}{eol}")])

        last = entries[-1]
        is_multiline_entries = (
            "\n" in raw[span.open_pos : last.start_pos]
            or "\n" in raw[last.val_end_pos : span.close_pos]
        )
        if is_multiline_entries:
            prev_nl = raw.rfind("\n", 0, last.start_pos)
            if prev_nl != -1 and raw[prev_nl + 1 : last.start_pos].strip() == "":
                indent = raw[prev_nl + 1 : last.start_pos]
            else:
                indent = "  "
            anchor = (last.comma_pos + 1) if last.comma_pos is not None else last.val_end_pos
            next_nl = raw.find("\n", anchor, span.close_pos)
            if next_nl != -1:
                edits = [(next_nl + 1, next_nl + 1, f"{indent}{formatted_entry}{eol}")]
                if last.comma_pos is None:
                    edits.append((last.val_end_pos, last.val_end_pos, ","))
                return _apply_pos_edits(raw, edits)
            if last.comma_pos is not None:
                return _apply_pos_edits(raw, [(last.comma_pos + 1, last.comma_pos + 1, f" {formatted_entry}")])
            return _apply_pos_edits(raw, [(last.val_end_pos, span.close_pos, f", {formatted_entry} ")])

        if last.comma_pos is not None:
            return _apply_pos_edits(raw, [(last.val_end_pos, last.val_end_pos, f", {formatted_entry}")])
        return _apply_pos_edits(raw, [(last.val_end_pos, span.close_pos, f", {formatted_entry} ")])

    # Multiple dotted entries for server_name inside mcp_servers = { ... }:
    # Replace first with formatted_entry and remove remaining matching entries.
    first_idx = matching_indices[0]
    first_entry = entries[first_idx]
    edits = [(first_entry.start_pos, first_entry.val_end_pos, formatted_entry)]
    remove_set = set(matching_indices[1:])
    surviving_indices = [i for i in range(len(entries)) if i not in remove_set]
    last_surviving_idx = surviving_indices[-1]

    for idx in sorted(remove_set, reverse=True):
        m = entries[idx]
        if idx > last_surviving_idx:
            # Removing trailing entry after last surviving entry; drop last surviving comma if no comment separates
            prev_e = entries[last_surviving_idx]
            if prev_e.comma_pos is not None and "#" not in raw[prev_e.comma_pos : m.start_pos]:
                edits.append((prev_e.comma_pos, prev_e.comma_pos + 1, ""))
            end_del = (m.comma_pos + 1) if m.comma_pos is not None else m.val_end_pos
            prev_nl = raw.rfind("\n", 0, m.start_pos)
            next_nl = raw.find("\n", end_del, span.close_pos)
            if prev_nl != -1 and raw[prev_nl + 1 : m.start_pos].strip() == "" and next_nl != -1 and raw[end_del:next_nl].strip() == "":
                edits.append((prev_nl + 1, next_nl + 1, ""))
            else:
                del_start = m.start_pos
                while del_start > 0 and raw[del_start - 1] in (" ", "\t"):
                    del_start -= 1
                edits.append((del_start, end_del, ""))
        else:
            # Entry is followed by a surviving entry; remove through its comma and trailing horizontal whitespace
            end_del = (m.comma_pos + 1) if m.comma_pos is not None else m.val_end_pos
            prev_nl = raw.rfind("\n", 0, m.start_pos)
            next_nl = raw.find("\n", end_del, span.close_pos)
            if prev_nl != -1 and raw[prev_nl + 1 : m.start_pos].strip() == "" and next_nl != -1 and raw[end_del:next_nl].strip() == "":
                edits.append((prev_nl + 1, next_nl + 1, ""))
            else:
                while end_del < span.close_pos and raw[end_del] in (" ", "\t"):
                    end_del += 1
                edits.append((m.start_pos, end_del, ""))

    return _apply_pos_edits(raw, edits)


def _validate_toml_with_tomllib(text: str, label: str) -> None:
    if tomllib is not None:
        try:
            tomllib.loads(text)
        except Exception as exc:
            raise ConfigParseError(f"invalid TOML in {label}: {exc}") from exc


def _validate_generated_toml(text: str, server_name: str, expected_entry: dict) -> None:
    _validate_toml_with_tomllib(text, "generated output")
    out_parser = _TomlParser(text)
    out_parser.parse()
    mcp_servers = out_parser.root.get("mcp_servers")
    if not isinstance(mcp_servers, dict) or mcp_servers.get(server_name) != expected_entry:
        raise ConfigParseError("generated TOML did not produce expected mcp_servers entry")
    has_subtables = any(
        len(sec.path) > 2 and sec.path[:2] == ("mcp_servers", server_name)
        for sec in out_parser.sections
    )
    if has_subtables:
        raise ConfigParseError("generated TOML left unexpected subtables")


def handle_toml(
    real_path: str,
    server_name: str,
    expected_entry: dict,
    rag_mcp_py: str,
    db_path: str,
    action: str,
    python_bin: str = "python3",
) -> str:
    raw = read_target_text(real_path)
    if raw is None or raw.strip() == "":
        new_text = _format_toml_section(server_name, rag_mcp_py, db_path, "\n", python_bin)
        _validate_generated_toml(new_text, server_name, expected_entry)
        if action == "check":
            return "missing"
        atomic_write_text(real_path, new_text)
        return "created"

    _validate_toml_with_tomllib(raw, f"'{real_path}'")
    parser = _TomlParser(raw)
    parser.parse()

    if "mcp_servers" in parser.root and not isinstance(parser.root["mcp_servers"], dict):
        raise ConfigParseError(f"'mcp_servers' in '{real_path}' must be a table")

    target_path = ("mcp_servers", server_name)
    mcp_servers = parser.root.get("mcp_servers")
    current_val = mcp_servers.get(server_name) if isinstance(mcp_servers, dict) else None
    has_subtables = any(
        len(sec.path) > 2 and sec.path[:2] == target_path
        for sec in parser.sections
    )

    if current_val == expected_entry and not has_subtables:
        return "unchanged"

    eol = "\r\n" if "\r\n" in raw else "\n"
    if parser.mcp_servers_inline is not None:
        new_text = _edit_inline_mcp_servers(
            raw, parser.mcp_servers_inline, server_name, rag_mcp_py, db_path, eol, python_bin
        )
    else:
        block = _format_toml_section(server_name, rag_mcp_py, db_path, eol, python_bin)
        lines = _split_lf_lines(raw)

        # Identify matching main section, subtables, and any inline/dotted KV lines defining target_path
        main_sections = [
            sec for sec in parser.sections if sec.kind == "table" and sec.path == target_path
        ]
        remove_spans = []
        for sec in parser.sections:
            if sec.path[:2] == target_path and sec not in main_sections:
                remove_spans.append((sec.header_line, sec.end_line))
        for kv in parser.kv_statements:
            if kv.path[:2] == target_path:
                # Remove only if outside an already-targeted section
                in_targeted_sec = any(
                    sec.path[:2] == target_path and sec.header_line <= kv.start_line < sec.end_line
                    for sec in parser.sections
                )
                if not in_targeted_sec:
                    remove_spans.append((kv.start_line, kv.end_line))

        if main_sections:
            main_sec = main_sections[0]
            # Replace main section and remove any subtables/orphan kv lines in reverse order
            ops = [(main_sec.header_line, main_sec.end_line, True)] + [
                (s, e, False) for (s, e) in remove_spans
            ]
            ops.sort(key=lambda item: item[0], reverse=True)
            for start, end, is_replace in ops:
                if is_replace:
                    has_after = end < len(lines)
                    replacement = [block]
                    if has_after:
                        replacement.append(eol)
                    lines[start:end] = replacement
                else:
                    lines[start:end] = []
            new_text = "".join(lines)
        else:
            for start, end in sorted(remove_spans, key=lambda item: item[0], reverse=True):
                lines[start:end] = []
            prefix = "".join(lines)
            if prefix and not prefix.endswith("\n"):
                prefix += eol
            if prefix and not (prefix.endswith("\n\n") or prefix.endswith("\r\n\r\n")):
                prefix += eol
            new_text = prefix + block

    _validate_generated_toml(new_text, server_name, expected_entry)
    if action == "check":
        return "mismatch"

    atomic_write_text(real_path, new_text)
    return "updated"


USAGE_TEXT = (
    "Usage: rag_mcp_config.py [--python-bin <cmd>] "
    "<json|toml> <config_path> <server_name> <rag_mcp_py> <db_path> <check|apply>\n"
)


def _parse_args(argv: list):
    python_bin = "python3"
    positional = []
    i = 1
    while i < len(argv):
        tok = argv[i]
        if tok == "--python-bin":
            if i + 1 >= len(argv):
                sys.stderr.write("Error: --python-bin requires a value\n")
                return None
            python_bin = argv[i + 1]
            i += 2
        elif tok.startswith("--python-bin="):
            python_bin = tok.split("=", 1)[1]
            i += 1
        elif tok in ("-h", "--help"):
            sys.stdout.write(USAGE_TEXT)
            return "HELP"
        elif tok.startswith("--"):
            sys.stderr.write(f"Error: unknown option '{tok}'\n")
            return None
        else:
            positional.append(tok)
            i += 1

    if len(positional) != 6:
        return None
    return positional, python_bin


def main(argv: list) -> int:
    parsed = _parse_args(argv)
    if parsed == "HELP":
        return EXIT_OK
    if parsed is None:
        sys.stderr.write(USAGE_TEXT)
        return EXIT_USAGE

    positional, python_bin = parsed
    fmt, config_path, server_name, rag_mcp_py, db_path, action = positional
    rc = validate_inputs(fmt, config_path, server_name, rag_mcp_py, db_path, action, python_bin)
    if rc != EXIT_OK:
        return rc

    expected_entry = {
        "command": python_bin,
        "args": [rag_mcp_py, "--db", db_path],
    }

    try:
        real_path = resolve_target_path(config_path)
        if fmt == "json":
            status = handle_json(real_path, server_name, expected_entry, action)
        else:
            status = handle_toml(
                real_path, server_name, expected_entry, rag_mcp_py, db_path, action, python_bin
            )
    except ConfigParseError as exc:
        sys.stderr.write(f"Error: {exc}\n")
        return EXIT_PARSE_ERROR
    except OSError as exc:
        sys.stderr.write(f"Error: I/O failure on '{config_path}': {exc}\n")
        return EXIT_PARSE_ERROR

    sys.stdout.write(f"{status}\n")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main(sys.argv))
