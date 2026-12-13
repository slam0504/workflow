#!/usr/bin/env bash
# Shared test helpers for workflow test suites (Bash 3.2 compatible)

WF_PASS_COUNT=0
WF_FAIL_COUNT=0
WF_TEST_TMP=""

wf_test_cleanup() {
  if [ -n "${WF_TEST_TMP:-}" ] && [ -d "${WF_TEST_TMP}" ]; then
    chmod -R u+w "${WF_TEST_TMP}" 2>/dev/null || true
    rm -rf "${WF_TEST_TMP}"
  fi
}

wf_test_init_home() {
  local tmp_base="${WORKFLOW_TEST_TMP:-$PWD}"
  WF_TEST_TMP=$(mktemp -d "${tmp_base}/.tmp-wf-test.XXXXXX") || exit 1
  trap wf_test_cleanup EXIT

  mkdir -p "${WF_TEST_TMP}/home"
  export HOME="${WF_TEST_TMP}/home"
  unset WORKFLOW_HOME
  unset WORKFLOW_CONFIG
  unset XDG_CONFIG_HOME
  unset WORKFLOW_AGENTS_DIR
  unset WORKFLOW_SKILLS_DIR_AGY
  unset WORKFLOW_SKILLS_DIR_CLAUDE
  unset WORKFLOW_SKILLS_DIR_CODEX
}

wf_test_python() {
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

wf_test_link_tool() {
  local tool="$1"
  local dest_dir="$2"
  local is_win=0
  local tool_path=""
  local q_path=""
  case "$(uname -s 2>/dev/null || true)" in
    MINGW*|MSYS*|CYGWIN*) is_win=1 ;;
  esac
  tool_path=$(type -P "$tool" 2>/dev/null || true)
  if [ -z "$tool_path" ] && [ "$is_win" -eq 0 ]; then
    tool_path=$(command -v "$tool" 2>/dev/null || true)
  fi
  [ -n "$tool_path" ] || return 0
  if [ "$is_win" -eq 1 ]; then
    q_path=$(printf '%q' "$tool_path")
    if [ "$tool" = "bash" ]; then
      printf '#!/bin/sh\nexec %s "$@"\n' "$q_path" > "${dest_dir}/${tool}"
    else
      printf '#!/usr/bin/env bash\nexec %s "$@"\n' "$q_path" > "${dest_dir}/${tool}"
    fi
    chmod +x "${dest_dir}/${tool}"
  else
    ln -sf "$tool_path" "${dest_dir}/${tool}"
  fi
}

wf_test_dir_link() {
  local source_dir="$1"
  local target_path="$2"
  local is_win=0
  local win_target="" win_source=""
  case "$(uname -s 2>/dev/null || true)" in
    MINGW*|MSYS*|CYGWIN*) is_win=1 ;;
  esac
  if [ "$is_win" -eq 1 ]; then
    win_target=$(cygpath -w "$target_path") || return 1
    win_source=$(cygpath -w "$source_dir") || return 1
    MSYS2_ARG_CONV_EXCL="/J" cmd //c mklink /J "$win_target" "$win_source" >/dev/null
  else
    ln -s "$source_dir" "$target_path"
  fi
}

wf_test_pass() {
  local label="$1"
  WF_PASS_COUNT=$((WF_PASS_COUNT + 1))
  printf '[PASS] %s\n' "$label"
}

wf_test_fail() {
  local label="$1"
  local detail="${2:-}"
  WF_FAIL_COUNT=$((WF_FAIL_COUNT + 1))
  if [ -n "$detail" ]; then
    printf '[FAIL] %s (%s)\n' "$label" "$detail" >&2
  else
    printf '[FAIL] %s\n' "$label" >&2
  fi
}

wf_assert_eq() {
  local label="$1"
  local expected="$2"
  local actual="$3"
  if [ "$expected" = "$actual" ]; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "expected='${expected}', actual='${actual}'"
  fi
}

wf_assert_ne() {
  local label="$1"
  local unexpected="$2"
  local actual="$3"
  if [ "$unexpected" != "$actual" ]; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "did not expect '${unexpected}'"
  fi
}

wf_assert_contains() {
  local label="$1"
  local haystack="$2"
  local pattern="$3"
  if printf '%s\n' "$haystack" | grep -qE "$pattern"; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "missing pattern '${pattern}' in '${haystack}'"
  fi
}

wf_assert_not_contains() {
  local label="$1"
  local haystack="$2"
  local pattern="$3"
  if printf '%s\n' "$haystack" | grep -qE "$pattern"; then
    wf_test_fail "$label" "unexpected pattern '${pattern}' in '${haystack}'"
  else
    wf_test_pass "$label"
  fi
}

wf_assert_rc() {
  local label="$1"
  local expected_rc="$2"
  local actual_rc="$3"
  local output="${4:-}"
  if [ "$actual_rc" -eq "$expected_rc" ]; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "expected exit ${expected_rc}, got ${actual_rc}; output: ${output}"
  fi
}

wf_assert_rc_nonzero() {
  local label="$1"
  local actual_rc="$2"
  local output="${3:-}"
  if [ "$actual_rc" -ne 0 ]; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "expected non-zero exit, got 0; output: ${output}"
  fi
}

wf_assert_rc_nonzero_contains() {
  local label="$1"
  local actual_rc="$2"
  local output="$3"
  local pattern="$4"
  if [ "$actual_rc" -eq 0 ]; then
    wf_test_fail "$label" "expected non-zero exit, got 0; output: ${output}"
    return 0
  fi
  if printf '%s\n' "$output" | grep -qiE "$pattern"; then
    wf_test_pass "$label"
  else
    wf_test_fail "$label" "exit=${actual_rc}, missing pattern '${pattern}' in '${output}'"
  fi
}

wf_test_summary() {
  local expected_count="${1:-}"
  if [ -n "$expected_count" ]; then
    printf 'Summary: %d passed, %d failed (EXPECTED=%s)\n' "$WF_PASS_COUNT" "$WF_FAIL_COUNT" "$expected_count"
  else
    printf 'Summary: %d passed, %d failed\n' "$WF_PASS_COUNT" "$WF_FAIL_COUNT"
  fi
  if [ "$WF_FAIL_COUNT" -ne 0 ]; then
    return 1
  fi
  if [ -n "$expected_count" ]; then
    case "$expected_count" in
      *[!0-9]*)
        printf 'ERROR: invalid expected assertion count: EXPECTED=%s\n' "$expected_count" >&2
        return 1
        ;;
    esac
    if [ "$WF_PASS_COUNT" -ne "$expected_count" ]; then
      printf 'ERROR: assertion count mismatch: PASSED=%d EXPECTED=%s\n' "$WF_PASS_COUNT" "$expected_count" >&2
      return 1
    fi
  fi
  return 0
}
