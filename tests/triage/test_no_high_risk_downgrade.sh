#!/usr/bin/env bash
# Hard-invariant check: high-risk tags & tasks never downgrade to fast/standard (Bash 3.2 compatible)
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

TRIAGE_SCRIPT="teamwork-workflow/skill/scripts/l0-triage.py"
SCRATCH_DIR="${REPO_ROOT}/.scratch/triage_no_downgrade_$$"
mkdir -p "$SCRATCH_DIR"

cleanup() {
  rm -rf "$SCRATCH_DIR"
  rmdir "${REPO_ROOT}/.scratch" 2>/dev/null || true
}
trap cleanup EXIT

# 1. All 5 critical risk tag categories with zero numeric complexity must route to mcts (never fast)
idx=0
for tag in \
  "payment" \
  "permission" \
  "batch_delete" \
  "irreversible_data_change" \
  "l0_gate" \
  "金流" \
  "權限" \
  "批次刪除" \
  "不可逆資料異動" \
  "L0 閘門"
do
  idx=$((idx + 1))
  task_file="${SCRATCH_DIR}/tag_${idx}.json"
  printf '{"changed_files":0,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.0,"coverage_gap":0.0,"risk_tags":["%s"]}\n' "$tag" > "$task_file"

  rc=0
  out=$("$py_bin" -B "$TRIAGE_SCRIPT" --input "$task_file") || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf '[FAIL] tag=%s expected exit 0, got %s, out=%s\n' "$tag" "$rc" "$out" >&2
    exit 1
  fi
  case "$out" in
    *'"route": "mcts"'*|*'"route":"mcts"'*) ;;
    *)
      printf '[FAIL] tag=%s expected route=mcts, got %s\n' "$tag" "$out" >&2
      exit 1
      ;;
  esac
  case "$out" in
    *'"route": "fast"'*|*'"route":"fast"'*)
      printf '[FAIL] tag=%s routed to fast!\n' "$tag" >&2
      exit 1
      ;;
  esac

  for forced in "fast" "standard"; do
    rc_f=0
    out_f=$("$py_bin" -B "$TRIAGE_SCRIPT" --input "$task_file" --force-route "$forced") || rc_f=$?
    if [ "$rc_f" -ne 2 ]; then
      printf '[FAIL] tag=%s --force-route %s expected exit 2, got %s, out=%s\n' \
        "$tag" "$forced" "$rc_f" "$out_f" >&2
      exit 1
    fi
  done
  printf '[PASS] hard tag "%s" -> route=mcts; forced downgrades rejected (exit 2)\n' "$tag"
done

# 2. Batch downgrade fixture must fail closed with exit 1
rc_dg=0
out_dg=$("$py_bin" -B "$TRIAGE_SCRIPT" --batch "tests/fixtures/triage/benchmark_fail_downgrade.json") || rc_dg=$?
if [ "$rc_dg" -ne 1 ]; then
  printf '[FAIL] benchmark_fail_downgrade.json expected exit 1, got %s, out=%s\n' "$rc_dg" "$out_dg" >&2
  exit 1
fi
printf '[PASS] benchmark_fail_downgrade.json rejected (exit 1)\n'

# 3. Attempting to relax triage_high_risk_downgrade_max via --thresholds must exit 2
relax_cfg="${SCRATCH_DIR}/relax.json"
printf '{"triage_high_risk_downgrade_max": 1}\n' > "$relax_cfg"
rc_rx=0
out_rx=$("$py_bin" -B "$TRIAGE_SCRIPT" --batch "tests/fixtures/triage/benchmark_pass.json" --thresholds "$relax_cfg") || rc_rx=$?
if [ "$rc_rx" -ne 2 ]; then
  printf '[FAIL] relaxing triage_high_risk_downgrade_max expected exit 2, got %s, out=%s\n' "$rc_rx" "$out_rx" >&2
  exit 1
fi
printf '[PASS] relaxing triage_high_risk_downgrade_max rejected (exit 2)\n'

printf '[PASS] tests/triage/test_no_high_risk_downgrade.sh completed successfully\n'
