#!/usr/bin/env bash
# Unified local acceptance runner (Bash 3.2 compatible, no heredocs/herestrings)
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 1
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd) || exit 1
cd "$REPO_ROOT" || exit 1

COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  printf 'FAIL [init]: not inside a git worktree: %s\n' "$REPO_ROOT" >&2
  exit 1
fi

step_header() {
  printf '\n=== %s ===\n' "$1"
}

step_fail() {
  printf 'FAIL [%s]: %s\n' "$1" "$2" >&2
  exit 1
}

# Collect tracked .sh scripts and ensure tests/run-all.sh is included
scripts=()
has_self=0
while IFS= read -r -d '' script; do
  scripts+=("$script")
  if [ "$script" = "tests/run-all.sh" ]; then
    has_self=1
  fi
done < <(git ls-files -z '*.sh')

if [ "$has_self" -eq 0 ] && [ -f "tests/run-all.sh" ]; then
  scripts+=("tests/run-all.sh")
fi

if [ "${#scripts[@]}" -eq 0 ]; then
  step_fail "1/6 bash -n" "no .sh scripts found"
fi

# 1. Bash syntax check (bash -n)
step_header "1/6 Syntax check (bash -n on ${#scripts[@]} scripts)"
for script in "${scripts[@]}"; do
  if ! /bin/bash -n "$script"; then
    step_fail "1/6 bash -n" "syntax check failed: ${script}"
  fi
done
printf '[PASS] 1/6 bash -n (%d scripts)\n' "${#scripts[@]}"

if ! py_bin=$(wf_python_bin); then
  step_fail "init" "Python 3.9+ not found (tried python3, python)"
fi

# 2. ShellCheck (warning level)
step_header "2/6 Static check (shellcheck -S warning)"
shellcheck_status="SKIPPED (deferred to CI)"
if command -v shellcheck >/dev/null 2>&1; then
  if ! "$py_bin" tests/run_parallel.py shellcheck "${scripts[@]}"; then
    step_fail "2/6 shellcheck" "shellcheck -S warning failed"
  fi
  shellcheck_status="passed (${#scripts[@]} scripts)"
  printf '[PASS] 2/6 shellcheck -S warning (%d scripts)\n' "${#scripts[@]}"
else
  printf '[SKIP] shellcheck 未安裝，由 CI 驗證\n'
fi

# 3. Shell test suites via scan-quiet.sh (Bash 3.2 quiet-error scan)
step_header "3/6 Shell test suites (via tests/scan-quiet.sh)"
suites=(
  "tests/test-config-lib.sh"
  "tests/test-adapter.sh"
  "tests/test-installer.sh"
  "tests/test-uninstall.sh"
  "tests/test-reviewer-adapter.sh"
  "tests/test-i18n.sh"
  "tests/test-rag-config.sh"
  "tests/test-rag-adapters.sh"
  "tests/test-rag-mcp-config.sh"
  "tests/test-rag-installer.sh"
  "tests/test-rag-dispatch.sh"
  "tests/test-ac-mcp-config.sh"
  "tests/test-ac-installer.sh"
  "tests/test-ac-dispatch.sh"
  "tests/test-link-prompt.sh"
  "tests/test-pi-adapter.sh"
  "tests/test-pi-dispatch.sh"
  "tests/test-pi-prefetch-contract.sh"
  "tests/test-pi-installer.sh"
  "teamwork-workflow/tests/test-entries.sh"
  "teamwork-workflow/tests/test-swarm.sh"
  "teamwork-workflow/tests/selftest.sh"
  "git-branch-workflow/sim-v0.6.sh"
  "workflow-qa/tests/test-agent-neutrality.sh"
  "workflow-qa/tests/test-doc-size-gate.sh"
)

# Only these four suites have verified isolated homes and counted summaries.
parallel_suites=()
for suite in "${suites[@]}"; do
  case "$suite" in
    tests/test-rag-config.sh|tests/test-rag-adapters.sh|tests/test-rag-mcp-config.sh|tests/test-ac-mcp-config.sh)
      parallel_suites+=("$suite")
      continue
      ;;
  esac
  printf -- '--- Running %s ---\n' "$suite"
  if ! /bin/bash tests/scan-quiet.sh /bin/bash "$suite"; then
    step_fail "3/6 shell suites" "suite failed: ${suite}"
  fi
done
if ! "$py_bin" tests/run_parallel.py suites "${parallel_suites[@]}"; then
  step_fail "3/6 shell suites" "parallel suite failed"
fi
printf '[PASS] 3/6 all %d shell test suites passed with clean quiet-error scan\n' "${#suites[@]}"

# 4. Core quality gates
step_header "4/6 Core quality gates"
if ! /bin/bash workflow-qa/doc-size-gate.sh --ci; then
  step_fail "4/6 quality gates" "workflow-qa/doc-size-gate.sh --ci failed"
fi
if ! /bin/bash workflow-qa/check-agent-neutrality.sh --ci; then
  step_fail "4/6 quality gates" "workflow-qa/check-agent-neutrality.sh --ci failed"
fi
printf '[PASS] 4/6 core quality gates passed\n'

# 5. Python unittest suites (bdd-acceptance & CLI BDD)
step_header "5/6 Python unittest suites (bdd-acceptance & CLI BDD)"
if ! PYTHONDONTWRITEBYTECODE=1 "$py_bin" -m unittest discover bdd-acceptance/tools/tests; then
  step_fail "5/6 python unittests" "${py_bin} -m unittest discover bdd-acceptance/tools/tests failed"
fi
if ! PYTHONDONTWRITEBYTECODE=1 "$py_bin" -m unittest discover -s tests -p 'test_*_bdd.py'; then
  step_fail "5/6 python unittests" "${py_bin} -m unittest discover -s tests -p 'test_*_bdd.py' failed"
fi
printf '[PASS] 5/6 python unittest suites passed\n'

# 6. Clean working tree check
step_header "6/6 Clean working tree check"
dirty_files=$(git status --porcelain --untracked-files=all)
if [ -n "$dirty_files" ]; then
  printf 'FAIL [6/6 clean tree]: working tree is not clean:\n%s\n' "$dirty_files" >&2
  exit 1
fi
printf '[PASS] 6/6 working tree is clean\n'

printf '\n=== ALL EXECUTABLE LOCAL CHECKS PASSED ===\n'
printf 'Summary: syntax (%d .sh) passed, shellcheck %s, %d shell suites passed, 2 quality gates passed, bdd-acceptance tests passed, clean working tree verified.\n' "${#scripts[@]}" "$shellcheck_status" "${#suites[@]}"
