#!/usr/bin/env bash
# Deterministic outer-layer hard-stop gate for teamwork-workflow
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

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
if [ -f "$_TW_COMMON_LIB" ] && [ -r "$_TW_COMMON_LIB" ]; then
  # shellcheck disable=SC1090
  source "$_TW_COMMON_LIB"
fi

_hs_python_bin() {
  if command -v wf_python_bin >/dev/null 2>&1; then
    wf_python_bin
    return $?
  fi
  local name cand
  for name in python3 python; do
    cand=$(command -v "$name" 2>/dev/null || true)
    if [ -n "$cand" ] && "$cand" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  printf 'Error: Python 3.9+ not found (tried python3, python)\n' >&2
  return 1
}

usage() {
  printf '%s\n' \
    'Usage: hard-stop.sh (--from-breaker <file> | --explicit-reason <code> | --guard) --run-dir <dir> [--task-id <id>]' \
    '' \
    'Outer-layer deterministic hard-stop gate (exit 0=clear, 1=stopped, 2=error/invalid).' \
    '' \
    'Actions (mutually exclusive, exactly one required):' \
    '  --from-breaker <file>     Read breaker JSON (requires executed_abort=false); trip writes hard-stop.json (exit 1)' \
    '  --explicit-reason <code>  Write hard-stop.json with explicit reason code and exit 1' \
    '  --guard                   Inspect <run-dir>/hard-stop.json (exit 0 if absent, 1 if stopped, 2 if corrupt/unsafe)' \
    '' \
    'Options:' \
    '  --run-dir <dir>           Isolated run directory (required; rejects /tmp, /private/tmp, .., .private, symlinks)' \
    '  --task-id <id>            Optional task ID (default: basename of run-dir)' \
    '  -h, --help                Show this help message and exit 0'
}

require_opt_val() {
  local opt="$1"
  local argc="$2"
  local val="${3:-}"
  if [ "$argc" -lt 2 ] || [ -z "$val" ]; then
    printf 'Error: %s requires a non-empty value\n' "$opt" >&2
    exit 2
  fi
}

FROM_BREAKER=""
HAS_FROM_BREAKER=0
EXPLICIT_REASON=""
HAS_EXPLICIT_REASON=0
GUARD=0
RUN_DIR=""
HAS_RUN_DIR=0
TASK_ID=""
HAS_TASK_ID=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --from-breaker)
      require_opt_val "$1" "$#" "${2:-}"
      if [ "$HAS_FROM_BREAKER" -ne 0 ]; then
        printf 'Error: duplicate --from-breaker option\n' >&2
        exit 2
      fi
      FROM_BREAKER="$2"
      HAS_FROM_BREAKER=1
      shift 2
      ;;
    --explicit-reason)
      require_opt_val "$1" "$#" "${2:-}"
      if [ "$HAS_EXPLICIT_REASON" -ne 0 ]; then
        printf 'Error: duplicate --explicit-reason option\n' >&2
        exit 2
      fi
      EXPLICIT_REASON="$2"
      HAS_EXPLICIT_REASON=1
      shift 2
      ;;
    --guard)
      if [ "$GUARD" -ne 0 ]; then
        printf 'Error: duplicate --guard option\n' >&2
        exit 2
      fi
      GUARD=1
      shift
      ;;
    --run-dir)
      require_opt_val "$1" "$#" "${2:-}"
      if [ "$HAS_RUN_DIR" -ne 0 ]; then
        printf 'Error: duplicate --run-dir option\n' >&2
        exit 2
      fi
      RUN_DIR="$2"
      HAS_RUN_DIR=1
      shift 2
      ;;
    --task-id)
      require_opt_val "$1" "$#" "${2:-}"
      if [ "$HAS_TASK_ID" -ne 0 ]; then
        printf 'Error: duplicate --task-id option\n' >&2
        exit 2
      fi
      TASK_ID="$2"
      HAS_TASK_ID=1
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Error: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

MODE_COUNT=$((HAS_FROM_BREAKER + HAS_EXPLICIT_REASON + GUARD))
if [ "$MODE_COUNT" -ne 1 ]; then
  printf 'Error: exactly one of --from-breaker, --explicit-reason, or --guard is required\n' >&2
  exit 2
fi

if [ "$HAS_RUN_DIR" -eq 0 ] || [ -z "$RUN_DIR" ]; then
  printf 'Error: --run-dir is required\n' >&2
  exit 2
fi

MODE=""
if [ "$HAS_FROM_BREAKER" -eq 1 ]; then
  MODE="from_breaker"
elif [ "$HAS_EXPLICIT_REASON" -eq 1 ]; then
  MODE="explicit"
else
  MODE="guard"
fi

PY_BIN=$(_hs_python_bin) || exit 2

exec "$PY_BIN" -B -c '
import json
import os
import re
import stat
import sys
from datetime import datetime, timezone

HARD_STOP_NAME = "hard-stop.json"
MAX_JSON_BYTES = 1048576
TASK_ID_RE = re.compile(r"\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\Z")
REASON_CODE_RE = re.compile(r"\A[A-Za-z0-9][A-Za-z0-9._:-]{0,127}\Z")


def fail(msg: str) -> "NoReturn":
    sys.stderr.write(f"Error: {msg}\n")
    raise SystemExit(2)


def has_bad_chars(value: str) -> bool:
    for ch in value:
        code = ord(ch)
        if code < 32 or code == 127:
            return True
    return False


def no_dup_pairs(pairs):
    obj = {}
    for k, v in pairs:
        if k in obj:
            raise ValueError(f"duplicate JSON key: {k}")
        obj[k] = v
    return obj


def parse_json_object(raw_bytes: bytes, label: str) -> dict:
    if len(raw_bytes) > MAX_JSON_BYTES:
        fail(f"{label} exceeds size limit")
    try:
        text = raw_bytes.decode("utf-8")
        data = json.loads(text, object_pairs_hook=no_dup_pairs)
    except (UnicodeDecodeError, json.JSONDecodeError, ValueError) as exc:
        fail(f"invalid JSON in {label}: {exc}")
    if not isinstance(data, dict):
        fail(f"{label} must be a JSON object")
    return data


def has_forbidden_segments(path_str: str) -> bool:
    parts = path_str.replace("\\", "/").split("/")
    return any(p in ("..", ".private") for p in parts)


def is_forbidden_tmp(path_str: str) -> bool:
    norm = path_str.replace("\\", "/").rstrip("/") or "/"
    return (
        norm == "/tmp"
        or norm.startswith("/tmp/")
        or norm == "/private/tmp"
        or norm.startswith("/private/tmp/")
    )


def check_no_symlink_prefixes(path_str: str, is_abs: bool) -> None:
    parts = [p for p in path_str.replace("\\", "/").split("/") if p and p != "."]
    cur = "/" if is_abs else ""
    for part in parts:
        if is_abs:
            cur = "/" + part if cur == "/" else cur + "/" + part
        else:
            cur = part if not cur else cur + "/" + part
        if sys.platform == "darwin" and is_abs and cur in ("/var", "/etc"):
            continue
        try:
            pst = os.lstat(cur)
        except OSError as exc:
            fail(f"--run-dir inaccessible: {exc}")
        if stat.S_ISLNK(pst.st_mode):
            fail("--run-dir must not contain symlink components")


def validate_and_open_run_dir(run_dir: str) -> int:
    if not run_dir or has_bad_chars(run_dir):
        fail("invalid --run-dir")
    if has_forbidden_segments(run_dir) or is_forbidden_tmp(run_dir):
        fail(f"forbidden --run-dir path: {run_dir}")

    abs_run = os.path.abspath(run_dir)
    if has_forbidden_segments(abs_run) or is_forbidden_tmp(abs_run):
        fail(f"forbidden resolved --run-dir path: {run_dir}")

    if not os.path.isabs(run_dir):
        check_no_symlink_prefixes(run_dir, is_abs=False)
    check_no_symlink_prefixes(abs_run, is_abs=True)

    try:
        st = os.lstat(run_dir)
    except OSError as exc:
        fail(f"--run-dir inaccessible: {exc}")

    if stat.S_ISLNK(st.st_mode):
        fail("--run-dir must not be a symlink")
    if not stat.S_ISDIR(st.st_mode):
        fail("--run-dir must be a directory")

    real_run = os.path.realpath(run_dir)
    if has_forbidden_segments(real_run) or is_forbidden_tmp(real_run):
        fail(f"forbidden realpath for --run-dir: {run_dir}")

    o_flags = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | getattr(os, "O_NOFOLLOW", 0)
    try:
        dir_fd = os.open(run_dir, o_flags)
    except OSError as exc:
        fail(f"cannot open --run-dir safely: {exc}")

    try:
        fd_st = os.fstat(dir_fd)
        if not stat.S_ISDIR(fd_st.st_mode) or (fd_st.st_dev, fd_st.st_ino) != (st.st_dev, st.st_ino):
            fail("--run-dir changed during open")
    except Exception:
        os.close(dir_fd)
        raise
    return dir_fd


def check_target_not_symlink(dir_fd: int) -> bool:
    try:
        st = os.stat(HARD_STOP_NAME, dir_fd=dir_fd, follow_symlinks=False)
    except FileNotFoundError:
        return False
    except OSError as exc:
        fail(f"cannot stat {HARD_STOP_NAME}: {exc}")

    if stat.S_ISLNK(st.st_mode):
        fail(f"{HARD_STOP_NAME} must not be a symlink")
    if not stat.S_ISREG(st.st_mode):
        fail(f"{HARD_STOP_NAME} must be a regular file")
    return True


def read_hard_stop_in_dir(dir_fd: int):
    exists = check_target_not_symlink(dir_fd)
    if not exists:
        return None
    o_flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
    try:
        fd = os.open(HARD_STOP_NAME, o_flags, dir_fd=dir_fd)
    except OSError as exc:
        fail(f"cannot open {HARD_STOP_NAME}: {exc}")
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            fail(f"{HARD_STOP_NAME} must be a regular file")
        chunks = []
        total = 0
        while True:
            buf = os.read(fd, 65536)
            if not buf:
                break
            total += len(buf)
            if total > MAX_JSON_BYTES:
                fail(f"{HARD_STOP_NAME} exceeds size limit")
            chunks.append(buf)
    finally:
        os.close(fd)

    data = parse_json_object(b"".join(chunks), HARD_STOP_NAME)
    if data.get("schema") != "hard-stop/1":
        fail(f"{HARD_STOP_NAME} schema must be hard-stop/1")
    if type(data.get("stopped")) is not bool:
        fail(f"{HARD_STOP_NAME} stopped must be boolean")
    if type(data.get("breaker_executed_abort")) is not bool or data.get("breaker_executed_abort") is not False:
        fail(f"{HARD_STOP_NAME} breaker_executed_abort must be false")
    if data.get("source") not in ("breaker", "explicit"):
        fail(f"{HARD_STOP_NAME} source must be breaker or explicit")
    stopped_at = data.get("stopped_at")
    if not isinstance(stopped_at, str) or not stopped_at:
        fail(f"{HARD_STOP_NAME} stopped_at must be a non-empty string")
    hs_task_id = data.get("task_id")
    if not isinstance(hs_task_id, str) or not hs_task_id:
        fail(f"{HARD_STOP_NAME} task_id must be a non-empty string")
    reason_codes = data.get("reason_codes")
    if (
        not isinstance(reason_codes, list)
        or len(reason_codes) == 0
        or not all(isinstance(x, str) and bool(x) and not has_bad_chars(x) for x in reason_codes)
    ):
        fail(f"{HARD_STOP_NAME} reason_codes must be a non-empty list of safe strings")
    return data


def write_hard_stop_in_dir(dir_fd: int, payload: dict) -> None:
    check_target_not_symlink(dir_fd)
    raw = (json.dumps(payload, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    tmp_name = f".hard-stop.tmp.{os.getpid()}"
    o_flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0)
    try:
        fd = os.open(tmp_name, o_flags, 0o644, dir_fd=dir_fd)
    except OSError as exc:
        fail(f"cannot create temp hard-stop file: {exc}")
    try:
        view = memoryview(raw)
        written = 0
        while written < len(raw):
            n = os.write(fd, view[written:])
            if n <= 0:
                raise OSError("short write")
            written += n
        os.fsync(fd)
    except Exception as exc:
        os.close(fd)
        try:
            os.unlink(tmp_name, dir_fd=dir_fd)
        except OSError:
            pass
        fail(f"failed writing {HARD_STOP_NAME}: {exc}")
    os.close(fd)

    try:
        check_target_not_symlink(dir_fd)
        os.replace(tmp_name, HARD_STOP_NAME, src_dir_fd=dir_fd, dst_dir_fd=dir_fd)
    except SystemExit:
        try:
            os.unlink(tmp_name, dir_fd=dir_fd)
        except OSError:
            pass
        raise
    except OSError as exc:
        try:
            os.unlink(tmp_name, dir_fd=dir_fd)
        except OSError:
            pass
        fail(f"failed replacing {HARD_STOP_NAME}: {exc}")


def read_breaker_file(path_str: str) -> tuple:
    if not path_str or has_bad_chars(path_str):
        fail("invalid --from-breaker path")
    if has_forbidden_segments(path_str):
        fail(f"forbidden --from-breaker path: {path_str}")
    try:
        st = os.lstat(path_str)
    except OSError as exc:
        fail(f"--from-breaker file inaccessible: {exc}")
    if stat.S_ISLNK(st.st_mode):
        fail("--from-breaker must not be a symlink")
    if not stat.S_ISREG(st.st_mode):
        fail("--from-breaker must be a regular file")

    real_breaker = os.path.realpath(path_str)
    if has_forbidden_segments(real_breaker):
        fail(f"forbidden resolved --from-breaker path: {path_str}")

    o_flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
    try:
        fd = os.open(path_str, o_flags)
    except OSError as exc:
        fail(f"cannot open --from-breaker file: {exc}")
    try:
        fd_st = os.fstat(fd)
        if not stat.S_ISREG(fd_st.st_mode) or (fd_st.st_dev, fd_st.st_ino) != (st.st_dev, st.st_ino):
            fail("--from-breaker file changed during open")
        chunks = []
        total = 0
        while True:
            buf = os.read(fd, 65536)
            if not buf:
                break
            total += len(buf)
            if total > MAX_JSON_BYTES:
                fail("--from-breaker file exceeds size limit")
            chunks.append(buf)
    finally:
        os.close(fd)

    data = parse_json_object(b"".join(chunks), "--from-breaker")
    if "should_trip" not in data or type(data["should_trip"]) is not bool:
        fail("--from-breaker JSON requires boolean should_trip")
    if "executed_abort" not in data or type(data["executed_abort"]) is not bool or data["executed_abort"] is not False:
        fail("--from-breaker JSON requires executed_abort == false")
    return data, (fd_st.st_dev, fd_st.st_ino), real_breaker


def main() -> int:
    if len(sys.argv) != 7:
        fail("internal invocation argument mismatch")
    mode, run_dir, from_breaker, explicit_reason, task_id_arg, has_task_id = sys.argv[1:7]

    dir_fd = validate_and_open_run_dir(run_dir)
    try:
        if has_task_id == "1":
            task_id = task_id_arg
        else:
            task_id = os.path.basename(os.path.realpath(run_dir).rstrip("/")) or "task"

        if has_bad_chars(task_id) or not TASK_ID_RE.fullmatch(task_id):
            fail(f"invalid --task-id: {task_id!r}")

        if mode == "guard":
            data = read_hard_stop_in_dir(dir_fd)
            if data is None or data["stopped"] is False:
                sys.stdout.write(json.dumps({"gate": "hard-stop", "ok": True, "stopped": False}) + "\n")
                return 0
            sys.stdout.write(
                json.dumps(
                    {
                        "gate": "hard-stop",
                        "ok": False,
                        "stopped": True,
                        "source": data.get("source"),
                        "reason_codes": data.get("reason_codes", []),
                    },
                    ensure_ascii=False,
                )
                + "\n"
            )
            return 1

        if mode == "explicit":
            if has_bad_chars(explicit_reason) or not REASON_CODE_RE.fullmatch(explicit_reason):
                fail(f"invalid --explicit-reason: {explicit_reason!r}")
            payload = {
                "schema": "hard-stop/1",
                "stopped": True,
                "stopped_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "source": "explicit",
                "task_id": task_id,
                "reason_codes": [explicit_reason],
                "breaker_executed_abort": False,
            }
            write_hard_stop_in_dir(dir_fd, payload)
            sys.stdout.write(
                json.dumps(
                    {
                        "gate": "hard-stop",
                        "ok": False,
                        "stopped": True,
                        "source": "explicit",
                        "reason_codes": [explicit_reason],
                    },
                    ensure_ascii=False,
                )
                + "\n"
            )
            return 1

        if mode == "from_breaker":
            bdata, breaker_dev_ino, real_breaker = read_breaker_file(from_breaker)
            breaker_dir = os.path.dirname(real_breaker)
            breaker_base = os.path.basename(real_breaker).casefold()
            try:
                breaker_dir_st = os.stat(breaker_dir)
            except OSError as exc:
                fail(f"cannot stat --from-breaker directory: {exc}")
            if os.path.samestat(breaker_dir_st, os.fstat(dir_fd)) and (
                breaker_base == HARD_STOP_NAME.casefold()
                or breaker_base.startswith(".hard-stop.tmp.")
            ):
                fail("--from-breaker must not point to target hard-stop.json")
            if check_target_not_symlink(dir_fd):
                try:
                    target_st = os.stat(HARD_STOP_NAME, dir_fd=dir_fd, follow_symlinks=False)
                except FileNotFoundError:
                    target_st = None
                except OSError as exc:
                    fail(f"cannot stat {HARD_STOP_NAME}: {exc}")
                if target_st is not None and (target_st.st_dev, target_st.st_ino) == breaker_dev_ino:
                    fail("--from-breaker must not alias target hard-stop.json")
            if bdata["should_trip"] is False:
                sys.stdout.write(
                    json.dumps(
                        {
                            "gate": "hard-stop",
                            "ok": True,
                            "stopped": False,
                            "source": "breaker",
                        }
                    )
                    + "\n"
                )
                return 0

            raw_reasons = bdata.get("reasons")
            if raw_reasons is None:
                reasons = ["breaker_tripped"]
            else:
                if not isinstance(raw_reasons, list):
                    fail("--from-breaker reasons must be a list")
                reasons = []
                for item in raw_reasons:
                    if not isinstance(item, str) or not item or has_bad_chars(item):
                        fail("--from-breaker reasons must contain non-empty safe strings")
                    reasons.append(item)
                if not reasons:
                    reasons = ["breaker_tripped"]

            payload = {
                "schema": "hard-stop/1",
                "stopped": True,
                "stopped_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "source": "breaker",
                "task_id": task_id,
                "reason_codes": reasons,
                "breaker_executed_abort": False,
            }
            write_hard_stop_in_dir(dir_fd, payload)
            sys.stdout.write(
                json.dumps(
                    {
                        "gate": "hard-stop",
                        "ok": False,
                        "stopped": True,
                        "source": "breaker",
                        "reason_codes": reasons,
                    },
                    ensure_ascii=False,
                )
                + "\n"
            )
            return 1

        fail(f"unsupported mode: {mode}")
    finally:
        os.close(dir_fd)


raise SystemExit(main())
' "$MODE" "$RUN_DIR" "$FROM_BREAKER" "$EXPLICIT_REASON" "$TASK_ID" "$HAS_TASK_ID"
