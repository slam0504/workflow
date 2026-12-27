#!/usr/bin/env bash
# Read-only, non-blocking Pending RAG Approvals surface script (Bash 3.2 compatible)
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

usage() {
  printf '%s\n' \
    'Usage: pre-audit-pending.sh [OPTIONS]' \
    '' \
    'Surface Pending RAG Approvals in one of four non-blocking states (always exits 0).' \
    '' \
    'Options:' \
    '  --rag-queue <path>    Path to rag_queue.py (overrides WORKFLOW_RAG_QUEUE_SCRIPT / WORKFLOW_RAG_HARNESS_ROOT)' \
    '  --staging-dir <dir>   Optional staging directory override passed to rag_queue.py list' \
    '  --profile <name>      Optional profile name or path passed to rag_queue.py list' \
    '  --corpus-root <dir>   Optional corpus root passed to rag_queue.py list' \
    '  --json                Emit single-line structured JSON output' \
    '  -h, --help            Show this help message'
}

_tw_resolve_script_dir() {
  local target="$1"
  local dir link
  while [ -L "$target" ]; do
    dir=$(cd -P "$(dirname "$target")" && pwd) || return 1
    link=$(readlink "$target") || return 1
    case "$link" in
      /*) target="$link" ;;
      *) target="${dir%/}/${link}" ;;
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

_pending_find_python() {
  if declare -F wf_python_bin >/dev/null 2>&1; then
    wf_python_bin 2>/dev/null && return 0
  fi
  local name cand
  for name in python3 python; do
    cand=$(command -v "$name" 2>/dev/null || true)
    if [ -n "$cand" ] && "$cand" -B -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  return 1
}

_pending_emit_static() {
  local json_mode="$1"
  local state="$2"
  local reason="$3"
  local line="$4"
  if [ "$json_mode" -eq 1 ]; then
    printf '{"gate":"pending-surface","ok":true,"state":"%s","pending_count":null,"reason":"%s","line":"%s"}\n' \
      "$state" "$reason" "$line"
  else
    printf '%s\n' "$line"
  fi
}

RAG_QUEUE_ARG=""
RAG_QUEUE_EXPLICIT=0
STAGING_DIR=""
STAGING_DIR_EXPLICIT=0
PROFILE=""
PROFILE_EXPLICIT=0
CORPUS_ROOT=""
CORPUS_ROOT_EXPLICIT=0
JSON_MODE=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --rag-queue)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --rag-queue requires an argument\n' >&2
        exit 2
      fi
      RAG_QUEUE_ARG="$2"
      RAG_QUEUE_EXPLICIT=1
      shift 2
      ;;
    --staging-dir)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --staging-dir requires an argument\n' >&2
        exit 2
      fi
      STAGING_DIR="$2"
      STAGING_DIR_EXPLICIT=1
      shift 2
      ;;
    --profile)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --profile requires an argument\n' >&2
        exit 2
      fi
      PROFILE="$2"
      PROFILE_EXPLICIT=1
      shift 2
      ;;
    --corpus-root)
      if [ "$#" -lt 2 ]; then
        printf 'Error: --corpus-root requires an argument\n' >&2
        exit 2
      fi
      CORPUS_ROOT="$2"
      CORPUS_ROOT_EXPLICIT=1
      shift 2
      ;;
    --json)
      JSON_MODE=1
      shift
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

RESOLVED_RAG_QUEUE=""
UNSET_REASON="rag_queue_unset"

if [ "$STAGING_DIR_EXPLICIT" -eq 0 ] && [ -n "${WORKFLOW_RAG_STAGING_DIR:-}" ]; then
  STAGING_DIR="$WORKFLOW_RAG_STAGING_DIR"
fi
if [ "$PROFILE_EXPLICIT" -eq 0 ] && [ -n "${WORKFLOW_RAG_PROFILE:-}" ]; then
  PROFILE="$WORKFLOW_RAG_PROFILE"
fi
if [ "$CORPUS_ROOT_EXPLICIT" -eq 0 ] && [ -n "${WORKFLOW_RAG_CORPUS_ROOT:-}" ]; then
  CORPUS_ROOT="$WORKFLOW_RAG_CORPUS_ROOT"
fi

if [ "$RAG_QUEUE_EXPLICIT" -eq 1 ]; then
  RESOLVED_RAG_QUEUE="$RAG_QUEUE_ARG"
elif [ -n "${WORKFLOW_RAG_QUEUE_SCRIPT:-}" ]; then
  RESOLVED_RAG_QUEUE="$WORKFLOW_RAG_QUEUE_SCRIPT"
elif [ -n "${WORKFLOW_RAG_HARNESS_ROOT:-}" ]; then
  RESOLVED_RAG_QUEUE="${WORKFLOW_RAG_HARNESS_ROOT%/}/setup/rag-lib/rag_queue.py"
fi

if [ -z "$RESOLVED_RAG_QUEUE" ]; then
  _pending_emit_static "$JSON_MODE" "unavailable" "$UNSET_REASON" "Pending RAG Approvals: unavailable"
  exit 0
fi

if [ ! -f "$RESOLVED_RAG_QUEUE" ]; then
  _pending_emit_static "$JSON_MODE" "unavailable" "rag_queue_missing" "Pending RAG Approvals: unavailable"
  exit 0
fi

PY_BIN=""
if ! PY_BIN=$(_pending_find_python); then
  _pending_emit_static "$JSON_MODE" "unknown" "python_unavailable" "Pending RAG Approvals: unknown (python_unavailable)"
  exit 0
fi

"$PY_BIN" -B -c '
import json
import math
import os
import re
import subprocess
import sys


def resolve_timeout_seconds(raw_val):
    if raw_val is None or not str(raw_val).strip():
        return 15.0
    try:
        val = float(str(raw_val).strip())
    except ValueError:
        return 15.0
    if not math.isfinite(val) or val <= 0:
        return 15.0
    return val


def sanitize_reason(text):
    cleaned = re.sub(r"[^A-Za-z0-9_.:-]+", "_", str(text or "")).strip("_")
    if not cleaned:
        return "error"
    return cleaned[:48]


def emit(json_mode, state, pending_count, reason):
    if state == "count":
        line = f"Pending RAG Approvals: {pending_count}"
    elif state == "zero":
        line = "Pending RAG Approvals: 0"
    elif state == "unavailable":
        line = "Pending RAG Approvals: unavailable"
    else:
        safe_reason = sanitize_reason(reason)
        reason = safe_reason
        line = f"Pending RAG Approvals: unknown ({safe_reason})"

    if json_mode:
        payload = {
            "gate": "pending-surface",
            "ok": True,
            "state": state,
            "pending_count": pending_count,
            "reason": reason,
            "line": line,
        }
        sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    else:
        sys.stdout.write(line + "\n")
    return 0


def main():
    rag_queue_path = sys.argv[1]
    json_mode = sys.argv[2] == "1"
    staging_dir = sys.argv[3]
    profile = sys.argv[4]
    corpus_root = sys.argv[5]

    if not rag_queue_path or not os.path.isfile(rag_queue_path):
        return emit(json_mode, "unavailable", None, "rag_queue_missing")

    if rag_queue_path.endswith(".py"):
        cmd = [sys.executable, "-B", rag_queue_path, "list"]
    elif os.access(rag_queue_path, os.X_OK):
        cmd = [rag_queue_path, "list"]
    else:
        return emit(json_mode, "unknown", None, "rag_queue_not_executable")

    if profile:
        cmd.extend(["--profile", profile])
    if staging_dir:
        cmd.extend(["--staging-dir", staging_dir])
    if corpus_root:
        cmd.extend(["--corpus-root", corpus_root])

    env = dict(os.environ)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    timeout_sec = resolve_timeout_seconds(env.get("WORKFLOW_PENDING_TIMEOUT_SECONDS"))

    try:
        proc = subprocess.run(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            env=env,
            timeout=timeout_sec,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return emit(json_mode, "unknown", None, "timeout")
    except OSError as exc:
        return emit(json_mode, "unknown", None, f"exec_{type(exc).__name__}")

    raw_out = (proc.stdout or "").strip()
    parsed = None
    parse_err = None
    if raw_out:
        try:
            obj = json.loads(raw_out)
            if isinstance(obj, dict):
                parsed = obj
            else:
                parse_err = "json_not_object"
        except ValueError:
            parse_err = "invalid_json"
    else:
        parse_err = "empty_output"

    payload = parsed.get("payload") if isinstance(parsed, dict) else None
    err_code = None
    if isinstance(payload, dict) and isinstance(payload.get("error"), str):
        err_code = payload.get("error")
    elif isinstance(parsed, dict) and isinstance(parsed.get("error"), str):
        err_code = parsed.get("error")

    if err_code == "STAGING_DIR_UNAVAILABLE":
        return emit(json_mode, "unavailable", None, "staging_dir_unavailable")

    if proc.returncode != 0:
        if err_code:
            return emit(json_mode, "unknown", None, f"exit_{proc.returncode}_{err_code}")
        return emit(json_mode, "unknown", None, f"exit_{proc.returncode}")

    if parsed is None:
        return emit(json_mode, "unknown", None, parse_err or "invalid_json")

    if parsed.get("ok") is not True:
        reason = f"ok_false_{err_code}" if err_code else "ok_false"
        return emit(json_mode, "unknown", None, reason)

    if not isinstance(payload, dict):
        return emit(json_mode, "unknown", None, "missing_payload")

    if "pending_count" not in payload or payload["pending_count"] is None:
        return emit(json_mode, "unknown", None, "missing_pending_count")

    count = payload["pending_count"]
    if isinstance(count, bool) or not isinstance(count, int):
        return emit(json_mode, "unknown", None, "non_int_pending_count")

    if count < 0:
        return emit(json_mode, "unknown", None, "negative_pending_count")

    if count == 0:
        return emit(json_mode, "zero", 0, None)

    return emit(json_mode, "count", count, None)


if __name__ == "__main__":
    raise SystemExit(main())
' "$RESOLVED_RAG_QUEUE" "$JSON_MODE" "$STAGING_DIR" "$PROFILE" "$CORPUS_ROOT"
