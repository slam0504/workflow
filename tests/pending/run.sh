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
PRE_AUDIT_SCRIPT="teamwork-workflow/skill/scripts/pre-audit.sh"
CHECK_ARTIFACTS_SCRIPT="teamwork-workflow/skill/scripts/check-artifacts.sh"
FIX_DIR="tests/fixtures/pending"
CALLER_RAG_QUEUE_SCRIPT="${WORKFLOW_RAG_QUEUE_SCRIPT:-}"

mkdir -p ".scratch"
SCRATCH_TMP=$(mktemp -d ".scratch/pending-run-XXXXXX")

cleanup() {
  rm -rf "$SCRATCH_TMP"
  if [ -d ".scratch" ] && [ -z "$(ls -A .scratch 2>/dev/null || true)" ]; then
    rmdir ".scratch" 2>/dev/null || true
  fi
}
trap cleanup EXIT

printf '=== 1/5 Running four-state contract checks ===\n'
/bin/bash tests/pending/test_four_states.sh

printf '=== 2/5 Checking CLI precedence, forwarding, and help/usage ===\n'
unset WORKFLOW_RAG_QUEUE_SCRIPT WORKFLOW_RAG_HARNESS_ROOT WORKFLOW_RAG_STAGING_DIR WORKFLOW_RAG_PROFILE WORKFLOW_RAG_CORPUS_ROOT WORKFLOW_PENDING_TIMEOUT_SECONDS MOCK_PENDING_MODE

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

printf '=== 3/5 Checking real rag_queue.py integration (via WORKFLOW_RAG_QUEUE_SCRIPT or sibling repo) ===\n'
REAL_RAG_QUEUE=""
if [ -n "$CALLER_RAG_QUEUE_SCRIPT" ]; then
  if [ ! -f "$CALLER_RAG_QUEUE_SCRIPT" ]; then
    printf '[FAIL] WORKFLOW_RAG_QUEUE_SCRIPT not found: %s\n' "$CALLER_RAG_QUEUE_SCRIPT" >&2
    exit 1
  fi
  REAL_RAG_QUEUE="$CALLER_RAG_QUEUE_SCRIPT"
else
  for cand in \
    "${REPO_ROOT}/../rag-harness/setup/rag-lib/rag_queue.py" \
    "${REPO_ROOT}/../../../../rag-harness/setup/rag-lib/rag_queue.py"
  do
    if [ -f "$cand" ]; then
      REAL_RAG_QUEUE="$cand"
      break
    fi
  done
fi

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

printf '=== 4/5 Checking pre-audit.sh end-to-end review-pack integration ===\n'
PA_TMPDIR="${SCRATCH_TMP}/tmpdir"
PA_REPO="${SCRATCH_TMP}/repo"
PA_OUT="${SCRATCH_TMP}/out"
PA_MILESTONES="${SCRATCH_TMP}/milestones.md"
mkdir -p "$PA_TMPDIR" "${PA_REPO}/src" "$PA_OUT"

git -C "$PA_REPO" init -q
git -C "$PA_REPO" config user.email "test@example.com"
git -C "$PA_REPO" config user.name "Test User"
printf '#!/usr/bin/env bash\necho app-v1\n' > "${PA_REPO}/src/app.sh"
git -C "$PA_REPO" add src/app.sh
git -C "$PA_REPO" commit -q -m "init"
printf '#!/usr/bin/env bash\necho app-v2\n' > "${PA_REPO}/src/app.sh"

cat <<'EOF' > "$PA_MILESTONES"
# Milestones

## 規劃總覽
- test

## 介面契約與共用規範
- test

## 里程碑清單
### M1: Pending RAG Approvals surface integration
- **目標**：Verify pre-audit.sh embeds non-blocking Pending RAG Approvals into review-pack.md
- **允許修改檔案**：`src/app.sh`
- **禁止修改檔案**：無
- **自動化驗收指令**：`echo verify-ok`

## 平行工作軌與風險控管
- test
EOF

# 4a. Unset queue -> review-pack contains unavailable, exit 0, passes check-artifacts
RP_UNAVAIL="${PA_OUT}/rp-unavailable.md"
rc_pa_u=0
TMPDIR="$PA_TMPDIR" /bin/bash "$PRE_AUDIT_SCRIPT" \
  --workdir "$PA_REPO" \
  --milestones "$PA_MILESTONES" \
  --milestone M1 \
  --round 1 \
  --output "$RP_UNAVAIL" \
  --log-dir "${PA_OUT}/logs-u" \
  --verify-cmd "echo verify-ok" >/dev/null || rc_pa_u=$?
if [ "$rc_pa_u" -ne 0 ]; then
  printf '[FAIL] pre-audit.sh (unavailable) expected exit 0, got %s\n' "$rc_pa_u" >&2
  exit 1
fi
/bin/bash "$CHECK_ARTIFACTS_SCRIPT" review-pack "$RP_UNAVAIL" >/dev/null
if ! grep -Fq "Pending RAG Approvals: unavailable" "$RP_UNAVAIL"; then
  printf '[FAIL] review-pack missing Pending RAG Approvals: unavailable\n' >&2
  exit 1
fi
printf '[PASS] pre-audit.sh (unavailable) -> exit 0 & review-pack valid\n'

# 4b. Mock failure (exit_2_fail) -> non-blocking exit 0, review-pack contains unknown (exit_2)
RP_UNK="${PA_OUT}/rp-unknown.md"
rc_pa_k=0
TMPDIR="$PA_TMPDIR" \
WORKFLOW_RAG_QUEUE_SCRIPT="${FIX_DIR}/mock_rag_queue.py" \
MOCK_PENDING_MODE="exit_2_fail" \
/bin/bash "$PRE_AUDIT_SCRIPT" \
  --workdir "$PA_REPO" \
  --milestones "$PA_MILESTONES" \
  --milestone M1 \
  --round 1 \
  --output "$RP_UNK" \
  --log-dir "${PA_OUT}/logs-k" \
  --verify-cmd "echo verify-ok" >/dev/null || rc_pa_k=$?
if [ "$rc_pa_k" -ne 0 ]; then
  printf '[FAIL] pre-audit.sh (exit_2_fail) expected exit 0, got %s\n' "$rc_pa_k" >&2
  exit 1
fi
/bin/bash "$CHECK_ARTIFACTS_SCRIPT" review-pack "$RP_UNK" >/dev/null
if ! grep -Fq "Pending RAG Approvals: unknown (exit_2)" "$RP_UNK"; then
  printf '[FAIL] review-pack missing Pending RAG Approvals: unknown (exit_2)\n' >&2
  exit 1
fi
printf '[PASS] pre-audit.sh (query failure non-blocking) -> exit 0 & unknown (exit_2)\n'

# 4c. Hard block preservation: failing verify-cmd still exits 2 while surfacing Pending RAG Approvals
RP_HB="${PA_OUT}/rp-hardblock.md"
rc_pa_hb=0
TMPDIR="$PA_TMPDIR" \
WORKFLOW_RAG_QUEUE_SCRIPT="${FIX_DIR}/mock_rag_queue.py" \
MOCK_PENDING_MODE="count_3" \
/bin/bash "$PRE_AUDIT_SCRIPT" \
  --workdir "$PA_REPO" \
  --milestones "$PA_MILESTONES" \
  --milestone M1 \
  --round 1 \
  --output "$RP_HB" \
  --log-dir "${PA_OUT}/logs-hb" \
  --verify-cmd "false" >/dev/null 2>&1 || rc_pa_hb=$?
if [ "$rc_pa_hb" -ne 2 ]; then
  printf '[FAIL] pre-audit.sh (hard block) expected exit 2, got %s\n' "$rc_pa_hb" >&2
  exit 1
fi
/bin/bash "$CHECK_ARTIFACTS_SCRIPT" review-pack "$RP_HB" >/dev/null
if ! grep -Fq "Pending RAG Approvals: 3" "$RP_HB"; then
  printf '[FAIL] hard-blocked review-pack missing Pending RAG Approvals: 3\n' >&2
  exit 1
fi
printf '[PASS] pre-audit.sh (hard block preserved) -> exit 2 & Pending RAG Approvals: 3\n'

# 4d. Real rag_queue.py (2 drafts) -> exit 0 & review-pack contains Pending RAG Approvals: 2
if [ -n "$REAL_RAG_QUEUE" ]; then
  RP_REAL2="${PA_OUT}/rp-real2.md"
  rc_pa_r2=0
  TMPDIR="$PA_TMPDIR" \
  WORKFLOW_RAG_QUEUE_SCRIPT="$REAL_RAG_QUEUE" \
  WORKFLOW_RAG_STAGING_DIR="${SCRATCH_TMP}/staging_two" \
  WORKFLOW_RAG_CORPUS_ROOT="${SCRATCH_TMP}/corpus_empty" \
  /bin/bash "$PRE_AUDIT_SCRIPT" \
    --workdir "$PA_REPO" \
    --milestones "$PA_MILESTONES" \
    --milestone M1 \
    --round 1 \
    --output "$RP_REAL2" \
    --log-dir "${PA_OUT}/logs-r2" \
    --verify-cmd "echo verify-ok" >/dev/null || rc_pa_r2=$?
  if [ "$rc_pa_r2" -ne 0 ]; then
    printf '[FAIL] pre-audit.sh (real rag_queue 2 drafts) expected exit 0, got %s\n' "$rc_pa_r2" >&2
    exit 1
  fi
  /bin/bash "$CHECK_ARTIFACTS_SCRIPT" review-pack "$RP_REAL2" >/dev/null
  if ! grep -Fq "Pending RAG Approvals: 2" "$RP_REAL2"; then
    printf '[FAIL] real review-pack missing Pending RAG Approvals: 2\n' >&2
    exit 1
  fi
  printf '[PASS] pre-audit.sh (real rag_queue 2 drafts) -> exit 0 & Pending RAG Approvals: 2\n'
else
  printf '[SKIP] real rag_queue.py not found; skipping pre-audit.sh real-queue e2e case\n'
fi

printf '=== 5/5 Checking zero __pycache__ creation ===\n'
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
