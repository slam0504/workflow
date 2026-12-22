#!/usr/bin/env bash
# Reusable PTY (via system `script`), no-TTY, isolated HOME, and SHA-256 test helpers
# (macOS /bin/bash 3.2 compatible). Can be sourced as a library or invoked directly as a CLI.
#
# IMPORTANT: `pty_run` inherits the current $HOME by default.
# Always call `pty_init_home <task-name>` first (when sourced) or pass `--home <dir>`
# (e.g., created under ./.scratch/<task-name>/ via `pty-run.sh init-home`) so tests
# never touch real $HOME or /tmp.
#
# Safe sourced example:
#   source tests/helpers/pty-run.sh
#   trap pty_cleanup_home EXIT
#   pty_init_home "my-task"
#   pty_run --timeout 10 --answers $'yes\n' -- ./install.sh --link

PTY_SANDBOX_DIR="${PTY_SANDBOX_DIR:-}"
PTY_HOME="${PTY_HOME:-}"

_pty_python_bin() {
  local name cand
  for name in python3 python; do
    cand=$(command -v "$name" 2>/dev/null || true)
    if [ -n "$cand" ] && "$cand" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  printf 'Error: Python 3.9+ is required by pty-run.sh\n' >&2
  return 1
}

_pty_sanitize_name() {
  local raw="${1:-pty-task}"
  local clean
  clean=$(printf '%s' "$raw" | tr -cs 'A-Za-z0-9._-' '-' | sed 's/^-*//; s/-*$//')
  if [ -z "$clean" ]; then
    clean="pty-task"
  fi
  printf '%s\n' "$clean"
}

_pty_is_tmp_path() {
  local p="${1:-}"
  case "$p" in
    /tmp|/tmp/*|/private/tmp|/private/tmp/*)
      return 0
      ;;
  esac
  return 1
}

pty_init_home() {
  local task_name="${1:-pty-task}"
  local scratch_base="${2:-${PTY_SCRATCH_BASE:-${PWD%/}/.scratch}}"
  local safe_name task_root run_dir

  safe_name=$(_pty_sanitize_name "$task_name")
  scratch_base="${scratch_base%/}"
  if [ -z "$scratch_base" ]; then
    scratch_base="${PWD%/}/.scratch"
  fi

  case "$scratch_base" in
    /*) ;;
    *) scratch_base="${PWD%/}/${scratch_base}" ;;
  esac

  if _pty_is_tmp_path "$scratch_base"; then
    printf 'Error: isolated HOME base must not be inside /tmp (%s)\n' "$scratch_base" >&2
    return 2
  fi

  task_root="${scratch_base}/${safe_name}"
  mkdir -p "$task_root" || return 1
  run_dir=$(mktemp -d "${task_root}/run.XXXXXX") || return 1
  mkdir -p "${run_dir}/home" || return 1

  PTY_SANDBOX_DIR="$run_dir"
  PTY_HOME="${run_dir}/home"
  export HOME="$PTY_HOME"
  unset WORKFLOW_HOME
  unset WORKFLOW_CONFIG
  unset XDG_CONFIG_HOME
  unset WORKFLOW_AGENTS_DIR
  unset WORKFLOW_SKILLS_DIR_AGY
  unset WORKFLOW_SKILLS_DIR_CLAUDE
  unset WORKFLOW_SKILLS_DIR_CODEX
  return 0
}

pty_cleanup_home() {
  if [ -n "${PTY_SANDBOX_DIR:-}" ] && [ -d "${PTY_SANDBOX_DIR}" ]; then
    if _pty_is_tmp_path "${PTY_SANDBOX_DIR}"; then
      printf 'Error: refusing to cleanup unexpected /tmp path: %s\n' "${PTY_SANDBOX_DIR}" >&2
      return 2
    fi
    chmod -R u+w "${PTY_SANDBOX_DIR}" 2>/dev/null || true
    rm -rf "${PTY_SANDBOX_DIR}"
  fi
  PTY_SANDBOX_DIR=""
  PTY_HOME=""
  return 0
}

pty_sha256() {
  local target="${1:-}"
  local py_bin
  if [ -z "$target" ] || [ ! -f "$target" ]; then
    printf 'Error: pty_sha256 requires an existing file (got "%s")\n' "$target" >&2
    return 2
  fi
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$target" | awk '{print $1}'
    return $?
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$target" | awk '{print $1}'
    return $?
  fi
  py_bin=$(_pty_python_bin) || return 1
  "$py_bin" -c '
import hashlib, sys
h = hashlib.sha256()
with open(sys.argv[1], "rb") as f:
    for chunk in iter(lambda: f.read(65536), b""):
        h.update(chunk)
print(h.hexdigest())
' "$target"
}

pty_run() {
  local no_tty=0
  local timeout_sec="30"
  local line_delay="0.03"
  local answers=""
  local answers_file=""
  local has_answers=0
  local has_answers_file=0
  local send_eof=0
  local out_file=""
  local quiet=0
  local home_override=""
  local cwd_override=""
  local expect_joined=""
  local expect_count=0
  local py_bin rc=0

  while [ "$#" -gt 0 ]; do
    case "$1" in
      --no-tty)
        no_tty=1
        shift
        ;;
      --timeout)
        [ "$#" -ge 2 ] || { printf 'Error: --timeout requires a value\n' >&2; return 2; }
        timeout_sec="$2"
        shift 2
        ;;
      --line-delay)
        [ "$#" -ge 2 ] || { printf 'Error: --line-delay requires a value\n' >&2; return 2; }
        line_delay="$2"
        shift 2
        ;;
      --answers|--input)
        [ "$#" -ge 2 ] || { printf 'Error: %s requires a value\n' "$1" >&2; return 2; }
        answers="$2"
        has_answers=1
        shift 2
        ;;
      --answers-file|--input-file)
        [ "$#" -ge 2 ] || { printf 'Error: %s requires a value\n' "$1" >&2; return 2; }
        answers_file="$2"
        has_answers_file=1
        shift 2
        ;;
      --expect)
        [ "$#" -ge 2 ] || { printf 'Error: --expect requires a regex\n' >&2; return 2; }
        if [ "$expect_count" -eq 0 ]; then
          expect_joined="$2"
        else
          expect_joined="${expect_joined}"$'\036'"$2"
        fi
        expect_count=$((expect_count + 1))
        shift 2
        ;;
      --eof)
        send_eof=1
        shift
        ;;
      --out-file|--output)
        [ "$#" -ge 2 ] || { printf 'Error: %s requires a path\n' "$1" >&2; return 2; }
        out_file="$2"
        shift 2
        ;;
      --quiet)
        quiet=1
        shift
        ;;
      --home)
        [ "$#" -ge 2 ] || { printf 'Error: --home requires a directory\n' >&2; return 2; }
        home_override="$2"
        shift 2
        ;;
      --cwd)
        [ "$#" -ge 2 ] || { printf 'Error: --cwd requires a directory\n' >&2; return 2; }
        cwd_override="$2"
        shift 2
        ;;
      --)
        shift
        break
        ;;
      -*)
        printf 'Error: unknown pty_run option "%s"\n' "$1" >&2
        return 2
        ;;
      *)
        break
        ;;
    esac
  done

  if [ "$#" -eq 0 ]; then
    printf 'Error: pty_run requires a command after options\n' >&2
    return 2
  fi

  if [ "$has_answers" -eq 1 ] && [ "$has_answers_file" -eq 1 ]; then
    printf 'Error: --answers and --answers-file are mutually exclusive\n' >&2
    return 2
  fi

  if [ "$has_answers_file" -eq 1 ] && [ ! -r "$answers_file" ]; then
    printf 'Error: answers file not readable: %s\n' "$answers_file" >&2
    return 2
  fi

  py_bin=$(_pty_python_bin) || return 1

  PTY_HELPER_NO_TTY="$no_tty" \
  PTY_HELPER_TIMEOUT="$timeout_sec" \
  PTY_HELPER_LINE_DELAY="$line_delay" \
  PTY_HELPER_ANSWERS="$answers" \
  PTY_HELPER_ANSWERS_FILE="$answers_file" \
  PTY_HELPER_HAS_ANSWERS_FILE="$has_answers_file" \
  PTY_HELPER_SEND_EOF="$send_eof" \
  PTY_HELPER_OUT_FILE="$out_file" \
  PTY_HELPER_QUIET="$quiet" \
  PTY_HELPER_HOME="$home_override" \
  PTY_HELPER_CWD="$cwd_override" \
  PTY_HELPER_EXPECTS="$expect_joined" \
  "$py_bin" - "$@" <<'__PTY_PY__' || rc=$?
import os
import re
import select
import shlex
import shutil
import signal
import subprocess
import sys
import time


def parse_pos_float(val, label):
    try:
        num = float(val)
    except ValueError:
        sys.stderr.write(f"Error: invalid {label}: {val}\n")
        raise SystemExit(2)
    if num <= 0:
        sys.stderr.write(f"Error: {label} must be > 0 (got {val})\n")
        raise SystemExit(2)
    return num


def kill_process_group(pid):
    try:
        pgid = os.getpgid(pid)
    except OSError:
        pgid = None
    if pgid is not None:
        try:
            os.killpg(pgid, signal.SIGTERM)
        except OSError:
            pass
        time.sleep(0.05)
        try:
            os.killpg(pgid, signal.SIGKILL)
        except OSError:
            pass
    else:
        try:
            os.kill(pid, signal.SIGKILL)
        except OSError:
            pass


def emit_output(data_bytes, out_file, quiet):
    if out_file:
        parent = os.path.dirname(os.path.abspath(out_file))
        if parent:
            os.makedirs(parent, exist_ok=True)
        with open(out_file, "wb") as f:
            f.write(data_bytes)
    if not quiet and data_bytes:
        sys.stdout.buffer.write(data_bytes)
        sys.stdout.buffer.flush()


def exit_code_from_returncode(rc):
    if rc < 0:
        return 128 + (-rc)
    return rc


def main():
    cmd = sys.argv[1:]
    if not cmd:
        sys.stderr.write("Error: missing command\n")
        return 2

    no_tty = os.environ.get("PTY_HELPER_NO_TTY", "0") == "1"
    timeout_sec = parse_pos_float(os.environ.get("PTY_HELPER_TIMEOUT", "30"), "--timeout")
    line_delay = parse_pos_float(os.environ.get("PTY_HELPER_LINE_DELAY", "0.03"), "--line-delay")
    send_eof = os.environ.get("PTY_HELPER_SEND_EOF", "0") == "1"
    out_file = os.environ.get("PTY_HELPER_OUT_FILE", "")
    quiet = os.environ.get("PTY_HELPER_QUIET", "0") == "1"
    home_override = os.environ.get("PTY_HELPER_HOME", "")
    cwd_override = os.environ.get("PTY_HELPER_CWD", "") or None

    has_answers_file = os.environ.get("PTY_HELPER_HAS_ANSWERS_FILE", "0") == "1"
    if has_answers_file:
        with open(os.environ["PTY_HELPER_ANSWERS_FILE"], "r", encoding="utf-8") as f:
            answers_text = f.read()
    else:
        answers_text = os.environ.get("PTY_HELPER_ANSWERS", "")

    expects_raw = os.environ.get("PTY_HELPER_EXPECTS", "")
    expects = expects_raw.split("\x1e") if expects_raw else []

    env = os.environ.copy()
    for k in list(env.keys()):
        if k.startswith("PTY_HELPER_"):
            del env[k]
    if home_override:
        env["HOME"] = home_override

    if no_tty:
        proc = subprocess.Popen(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            start_new_session=True,
            cwd=cwd_override,
            env=env,
        )
        try:
            out_bytes, _ = proc.communicate(timeout=timeout_sec)
        except subprocess.TimeoutExpired:
            kill_process_group(proc.pid)
            try:
                out_bytes, _ = proc.communicate(timeout=2)
            except Exception:
                out_bytes = b""
            emit_output(out_bytes or b"", out_file, quiet)
            return 124
        emit_output(out_bytes or b"", out_file, quiet)
        return exit_code_from_returncode(proc.returncode)

    script_bin = shutil.which("script")
    if not script_bin:
        sys.stderr.write("Error: 'script' command not found in PATH\n")
        return 127

    if sys.platform == "darwin" or "bsd" in sys.platform:
        script_cmd = [script_bin, "-q", "/dev/null"] + cmd
    else:
        script_cmd = [script_bin, "-q", "-e", "-c", shlex.join(cmd), "/dev/null"]

    lines = answers_text.splitlines()
    try:
        proc = subprocess.Popen(
            script_cmd,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            close_fds=True,
            start_new_session=True,
            cwd=cwd_override,
            env=env,
        )
    except Exception as exc:
        sys.stderr.write(f"Error: failed to launch script: {exc}\n")
        return 127

    stdin_fd = proc.stdin.fileno()
    stdout_fd = proc.stdout.fileno()
    os.set_blocking(stdout_fd, False)

    output_buf = bytearray()
    since_send_buf = bytearray()
    line_idx = 0
    eof_sent = False
    start_time = time.monotonic()
    deadline = start_time + timeout_sec
    last_send_time = start_time
    last_output_time = None
    timed_out = False
    stdout_closed = False

    def read_available():
        nonlocal stdout_closed, last_output_time
        if stdout_closed:
            return False
        try:
            chunk = os.read(stdout_fd, 4096)
        except BlockingIOError:
            return False
        except OSError:
            stdout_closed = True
            return False
        if not chunk:
            stdout_closed = True
            return False
        output_buf.extend(chunk)
        since_send_buf.extend(chunk)
        last_output_time = time.monotonic()
        return True

    def write_stdin(data_bytes):
        view = memoryview(data_bytes)
        while view:
            try:
                written = os.write(stdin_fd, view)
                view = view[written:]
            except OSError:
                break

    def can_send_next(now):
        if line_idx >= len(lines):
            return False
        if expects:
            pat = expects[line_idx] if line_idx < len(expects) else expects[-1]
            text = since_send_buf.decode("utf-8", errors="replace")
            return re.search(pat, text) is not None
        if last_output_time is not None and (now - last_output_time) >= 0.012:
            return True
        if (now - last_send_time) >= line_delay:
            return True
        return False

    while True:
        now = time.monotonic()
        if now >= deadline:
            timed_out = True
            kill_process_group(proc.pid)
            break

        if can_send_next(now):
            write_stdin((lines[line_idx] + "\n").encode("utf-8"))
            line_idx += 1
            since_send_buf.clear()
            last_send_time = time.monotonic()
            last_output_time = None
            continue

        if send_eof and not eof_sent and line_idx >= len(lines):
            if (now - last_send_time) >= 0.02 and (last_output_time is None or (now - last_output_time) >= 0.02):
                write_stdin(b"\x04")
                eof_sent = True

        if proc.poll() is not None:
            # Drain any buffered output left by script
            while not stdout_closed:
                r, _, _ = select.select([stdout_fd], [], [], 0.02)
                if stdout_fd in r:
                    if not read_available():
                        break
                else:
                    break
            break

        wait_slice = min(0.01, max(0.001, deadline - now))
        if not stdout_closed:
            r, _, _ = select.select([stdout_fd], [], [], wait_slice)
            if stdout_fd in r:
                read_available()
        else:
            time.sleep(wait_slice)

    if timed_out:
        while not stdout_closed:
            r, _, _ = select.select([stdout_fd], [], [], 0.02)
            if stdout_fd in r:
                if not read_available():
                    break
            else:
                break
        try:
            proc.wait(timeout=1)
        except Exception:
            pass
        for stream in (proc.stdin, proc.stdout):
            try:
                stream.close()
            except OSError:
                pass
        emit_output(bytes(output_buf), out_file, quiet)
        return 124

    for stream in (proc.stdin, proc.stdout):
        try:
            stream.close()
        except OSError:
            pass
    rc = proc.wait()
    emit_output(bytes(output_buf), out_file, quiet)
    return exit_code_from_returncode(rc)


if __name__ == "__main__":
    raise SystemExit(main())
__PTY_PY__
  return "$rc"
}

pty_usage() {
  cat <<'EOF'
Usage:
  pty-run.sh init-home [task-name] [scratch-base]
  pty-run.sh sha256 <file>
  pty-run.sh [run] [--no-tty] [--timeout <sec>] [--line-delay <sec>]
                   [--answers <str>] [--answers-file <path>] [--expect <regex>]
                   [--eof] [--out-file <path>] [--quiet]
                   [--home <dir>] [--cwd <dir>] -- <cmd> [args...]

Notes:
  - `pty_run` inherits the current $HOME by default. Before running installers
    or mutating commands, either call `pty_init_home <task-name>` (when sourced)
    or pass `--home <isolated-dir>` (such as a path under ./.scratch/<task-name>/).
  - Interactive PTY mode uses system `script` (`script -q /dev/null <cmd...>`);
    use `--no-tty` for non-interactive `</dev/null` execution with timeout.

Safe shared example (sourced in a test script):
  source tests/helpers/pty-run.sh
  trap pty_cleanup_home EXIT
  pty_init_home "link-test"
  pty_run --timeout 10 --answers $'yes\n' -- ./install.sh --link

Safe CLI example (isolated HOME under ./.scratch/):
  iso_home=$(tests/helpers/pty-run.sh init-home "link-test")
  tests/helpers/pty-run.sh --home "$iso_home" --timeout 10 --answers $'no\n' -- ./install.sh
EOF
}

pty_main() {
  local sub="${1:-}"
  case "$sub" in
    -h|--help|help|"")
      pty_usage
      return 0
      ;;
    init-home)
      shift
      pty_init_home "$@" || return $?
      printf '%s\n' "$PTY_HOME"
      return 0
      ;;
    sha256)
      shift
      pty_sha256 "$@"
      return $?
      ;;
    run)
      shift
      pty_run "$@"
      return $?
      ;;
    *)
      pty_run "$@"
      return $?
      ;;
  esac
}

if [ "${BASH_SOURCE[0]:-}" = "$0" ]; then
  pty_main "$@"
  exit $?
fi
