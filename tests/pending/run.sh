#!/usr/bin/env bash
# Pending RAG Approvals BDD/TDD acceptance suite (Bash 3.2 compatible)
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 1
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/../.." && pwd) || exit 1
cd "$REPO_ROOT" || exit 1

COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
if [ -f "$COMMON_LIB" ]; then
  # shellcheck source=../../lib/workflow-common.sh
  source "$COMMON_LIB"
  py_bin=$(wf_python_bin) || exit 1
else
  py_bin="python3"
fi

PENDING_SCRIPT="teamwork-workflow/skill/scripts/pre-audit-pending.sh"
FIX_DIR="tests/fixtures/pending"

mkdir -p ".scratch"
SCRATCH_TMP=$(mktemp -d ".scratch/pending-run-XXXXXX")

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [ -d ".scratch" ] && [ -z "$(ls -A .scratch 2>/dev/null || true)" ]; then
    rmdir ".scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

printf '=== 1/4 Running four-state contract checks ===\n'
/bin/bash tests/pending/test_four_states.sh

printf '=== 2/4 Checking CLI precedence, forwarding, and help/usage ===\n'
unset WORKFLOW_RAG_QUEUE_SCRIPT WORKFLOW_RAG_HARNESS_ROOT MOCK_PENDING_MODE

# 2a. WORKFLOW_RAG_HARNESS_ROOT derivation
out_root=$(WORKFLOW_RAG_HARNESS_ROOT="${FIX_DIR}/mock_harness" /bin/bash "$PENDING_SCRIPT")
if [ "$out_root" != "Pending RAG Approvals: 5" ]; then
  printf '[FAIL] WORKFLOW_RAG_HARNESS_ROOT expected 5, got %s\n' "$out_root" >&2
  exit 1
fi
printf '[PASS] WORKFLOW_RAG_HARNESS_ROOT -> %s\n' "$out_root"

# 2b. WORKFLOW_RAG_QUEUE_SCRIPT overrides WORKFLOW_RAG_HARNESS_ROOT
out_env=$(
  WORKFLOW_RAG_HARNESS_ROOT="${FIX_DIR}/mock_harness" \
  WORKFLOW_RAG_QUEUE_SCRIPT="${FIX_DIR}/mock_rag_queue.py" \
  MOCK_PENDING_MODE="count_3" \
  /bin/bash "$PENDING_SCRIPT"
)
if [ "$out_env" != "Pending RAG Approvals: 3" ]; then
  printf '[FAIL] WORKFLOW_RAG_QUEUE_SCRIPT precedence expected 3, got %s\n' "$out_env" >&2
  exit 1
fi
printf '[PASS] WORKFLOW_RAG_QUEUE_SCRIPT overrides HARNESS_ROOT -> %s\n' "$out_env"

# 2c. --rag-queue overrides both env vars and forwards --profile/--staging-dir/--corpus-root to .sh executable
out_cli=$(
  WORKFLOW_RAG_HARNESS_ROOT="${FIX_DIR}/mock_harness" \
  WORKFLOW_RAG_QUEUE_SCRIPT="${FIX_DIR}/mock_rag_queue.py" \
  /bin/bash "$PENDING_SCRIPT" \
    --rag-queue "${FIX_DIR}/mock_rag_queue.sh" \
    --profile "custom-prof" \
    --staging-dir "custom/staging" \
    --corpus-root "custom/corpus"
)
if [ "$out_cli" != "Pending RAG Approvals: 4" ]; then
  printf '[FAIL] --rag-queue + arg forwarding expected 4, got %s\n' "$out_cli" >&2
  exit 1
fi
printf '[PASS] --rag-queue precedence & arg forwarding -> %s\n' "$out_cli"

# 2d. --help exits 0, unknown option exits 2
rc_help=0
/bin/bash "$PENDING_SCRIPT" --help >/dev/null || rc_help=$?
if [ "$rc_help" -ne 0 ]; then
  printf '[FAIL] --help expected exit 0, got %s\n' "$rc_help" >&2
  exit 1
fi

rc_bad=0
/bin/bash "$PENDING_SCRIPT" --unknown-flag >/dev/null 2>&1 || rc_bad=$?
if [ "$rc_bad" -ne 2 ]; then
  printf '[FAIL] --unknown-flag expected exit 2, got %s\n' "$rc_bad" >&2
  exit 1
fi
printf '[PASS] --help (exit 0) and invalid flag (exit 2)\n'

printf '=== 3/4 Checking real rag_queue.py integration (if sibling repo exists) ===\n'
REAL_RAG_QUEUE=""
for cand in \
  "${REPO_ROOT}/../rag-harness/setup/rag-lib/rag_queue.py" \
  "${REPO_ROOT}/../../../../rag-harness/setup/rag-lib/rag_queue.py"
do
  if [ -f "$cand" ]; then
    REAL_RAG_QUEUE="$cand"
    break
  fi
done

if [ -n "$REAL_RAG_QUEUE" ]; then
  mkdir -p "${SCRATCH_TMP}/staging_two" "${SCRATCH_TMP}/staging_zero" "${SCRATCH_TMP}/corpus_empty/docs"
  cp "${FIX_DIR}/sample_draft_1.md" "${SCRATCH_TMP}/staging_two/sample_draft_1.md"
  cp "${FIX_DIR}/sample_draft_2.md" "${SCRATCH_TMP}/staging_two/sample_draft_2.md"

  rc_r2=0
  out_r2=$(/bin/bash "$PENDING_SCRIPT" --rag-queue "$REAL_RAG_QUEUE" --staging-dir "${SCRATCH_TMP}/staging_two" --corpus-root "${SCRATCH_TMP}/corpus_empty") || rc_r2=$?
  if [ "$rc_r2" -ne 0 ] || [ "$out_r2" != "Pending RAG Approvals: 2" ]; then
    printf '[FAIL] real rag_queue (2 drafts): rc=%s out=%s\n' "$rc_r2" "$out_r2" >&2
    exit 1
  fi
  printf '[PASS] real rag_queue (2 drafts) -> %s\n' "$out_r2"

  rc_r0=0
  out_r0=$(/bin/bash "$PENDING_SCRIPT" --rag-queue "$REAL_RAG_QUEUE" --staging-dir "${SCRATCH_TMP}/staging_zero" --corpus-root "${SCRATCH_TMP}/corpus_empty") || rc_r0=$?
  if [ "$rc_r0" -ne 0 ] || [ "$out_r0" != "Pending RAG Approvals: 0" ]; then
    printf '[FAIL] real rag_queue (0 drafts): rc=%s out=%s\n' "$rc_r0" "$out_r0" >&2
    exit 1
  fi
  printf '[PASS] real rag_queue (0 drafts) -> %s\n' "$out_r0"

  rc_ru=0
  out_ru=$(/bin/bash "$PENDING_SCRIPT" --rag-queue "$REAL_RAG_QUEUE" --staging-dir "${SCRATCH_TMP}/staging_missing" --corpus-root "${SCRATCH_TMP}/corpus_empty") || rc_ru=$?
  if [ "$rc_ru" -ne 0 ] || [ "$out_ru" != "Pending RAG Approvals: unavailable" ]; then
    printf '[FAIL] real rag_queue (missing staging): rc=%s out=%s\n' "$rc_ru" "$out_ru" >&2
    exit 1
  fi
  printf '[PASS] real rag_queue (missing staging) -> %s\n' "$out_ru"
else
  printf '[SKIP] sibling rag-harness/setup/rag-lib/rag_queue.py not found; skipping real integration\n'
fi

printf '=== 4/4 Checking zero __pycache__ creation ===\n'
pycache_hits=$("$py_bin" -B -c '
import os, sys
hits = []
for base in ("teamwork-workflow", "tests"):
    for root, dirs, _files in os.walk(base):
        if "__pycache__" in dirs:
            hits.append(os.path.join(root, "__pycache__"))
print("\n".join(hits))
')
if [ -n "$pycache_hits" ]; then
  printf '[FAIL] unexpected __pycache__ directories:\n%s\n' "$pycache_hits" >&2
  exit 1
fi
printf '[PASS] no __pycache__ created\n'

printf '[PASS] tests/pending/run.sh completed successfully\n'
