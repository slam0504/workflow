#!/bin/bash
# M5 regression tests for wf_ac_doctor_status timeout and completed_with_errors reporting.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=tests/helpers.sh
source "${SCRIPT_DIR}/helpers.sh"
# shellcheck source=lib/workflow-common.sh
source "${REPO_ROOT}/lib/workflow-common.sh"
# shellcheck source=lib/installer-lib.sh
source "${REPO_ROOT}/lib/installer-lib.sh"

SANDBOX="${REPO_ROOT}/.scratch/test-doctor-timeout-$$"
cleanup() {
  rm -rf "$SANDBOX"
}
trap cleanup EXIT
mkdir -p "$SANDBOX"

_make_mock_ac() {
  local root="$1"
  local py="$2"
  local mode="$3"
  mkdir -p "${root}/src/agent_context" "${root}/config" "$(dirname "$py")"
  printf '# mock\n' > "${root}/src/agent_context/__init__.py"
  cat > "$py" <<EOF
#!/bin/bash
mode="${mode}"
case "\$mode" in
  slow6)
    sleep 6
    printf '{"state":"clean","db_state":"ok","full_sync":{"last_result":"ok"},"ingest_errors":{"count":0}}\n'
    ;;
  hang)
    sleep 30
    ;;
  last_result_only)
    printf '{"state":"clean","db_state":"ok","full_sync":{"last_result":"completed_with_errors"},"ingest_errors":{"count":0}}\n'
    ;;
  ingest_count_only)
    printf '{"state":"clean","db_state":"ok","full_sync":{"last_result":"ok"},"ingest_errors":{"count":1}}\n'
    ;;
  clean)
    printf '{"state":"clean","db_state":"ok","full_sync":{"last_result":"ok"},"ingest_errors":{"count":0}}\n'
    ;;
esac
EOF
  chmod +x "$py"
}

# T1: Default timeout allows a 6s doctor run (previously timed out at 5s)
t1_root="${SANDBOX}/t1-ac"
t1_py="${SANDBOX}/t1-venv/bin/python"
_make_mock_ac "$t1_root" "$t1_py" "slow6"
out=$(unset WORKFLOW_AC_DOCTOR_TIMEOUT; wf_ac_doctor_status "$t1_root" "$t1_py" "${t1_root}/config" "")
wf_assert_eq "T1 default timeout succeeds for 6s doctor run" "clean|ok" "$out"

# T2: Explicit WORKFLOW_AC_DOCTOR_TIMEOUT=1 still times out cleanly
t2_root="${SANDBOX}/t2-ac"
t2_py="${SANDBOX}/t2-venv/bin/python"
_make_mock_ac "$t2_root" "$t2_py" "hang"
out=$(WORKFLOW_AC_DOCTOR_TIMEOUT=1 wf_ac_doctor_status "$t2_root" "$t2_py" "${t2_root}/config" "")
wf_assert_eq "T2 explicit timeout=1 returns timeout" "timeout|timed out after 1s" "$out"

# T3-T4: Invalid or 0 timeout falls back to 20s (handles 6s doctor run)
out=$(WORKFLOW_AC_DOCTOR_TIMEOUT=0 wf_ac_doctor_status "$t1_root" "$t1_py" "${t1_root}/config" "")
wf_assert_eq "T3 timeout=0 falls back to 20s and succeeds" "clean|ok" "$out"

out=$(WORKFLOW_AC_DOCTOR_TIMEOUT=abc wf_ac_doctor_status "$t1_root" "$t1_py" "${t1_root}/config" "")
wf_assert_eq "T4 invalid timeout falls back to 20s and succeeds" "clean|ok" "$out"

# T5a-T5b: Separate checks for full_sync.last_result and ingest_errors.count
t5a_root="${SANDBOX}/t5a-ac"
t5a_py="${SANDBOX}/t5a-venv/bin/python"
_make_mock_ac "$t5a_root" "$t5a_py" "last_result_only"
out=$(wf_ac_doctor_status "$t5a_root" "$t5a_py" "${t5a_root}/config" "")
wf_assert_eq "T5a full_sync.last_result=completed_with_errors surfaces as degraded" "degraded|completed_with_errors" "$out"

t5b_root="${SANDBOX}/t5b-ac"
t5b_py="${SANDBOX}/t5b-venv/bin/python"
_make_mock_ac "$t5b_root" "$t5b_py" "ingest_count_only"
out=$(wf_ac_doctor_status "$t5b_root" "$t5b_py" "${t5b_root}/config" "")
wf_assert_eq "T5b ingest_errors.count>0 surfaces as degraded" "degraded|completed_with_errors" "$out"

# T6: Clean doctor output returns clean|ok
t6_root="${SANDBOX}/t6-ac"
t6_py="${SANDBOX}/t6-venv/bin/python"
_make_mock_ac "$t6_root" "$t6_py" "clean"
out=$(wf_ac_doctor_status "$t6_root" "$t6_py" "${t6_root}/config" "")
wf_assert_eq "T6 clean doctor returns clean|ok" "clean|ok" "$out"

# T7: Real isolated-HOME agent-context doctor invocation (when local runtime exists)
real_ac_root="/Users/eason/playground/.scratch/wt-agent-context"
real_ac_py="/Users/eason/.cache/agent-context-py314-venv/bin/python"
if [ -f "${real_ac_root}/src/agent_context/__init__.py" ] && [ -x "$real_ac_py" ]; then
  t7_home="${SANDBOX}/t7-real-ac"
  t7_state="${t7_home}/state"
  t7_cfg="${t7_home}/sources.local.yaml"
  mkdir -p "$t7_home"
  cat > "$t7_cfg" <<YAML
roots: []
scan_roots: []
discovered_sources: []
state_dir: ${t7_state}
db_path: ${t7_state}/index.db
YAML
  PYTHONPATH="${real_ac_root}/src" PYTHONDONTWRITEBYTECODE=1 HOME="$t7_home" \
    "$real_ac_py" -B -m agent_context.cli reconcile --config-dir "${real_ac_root}/config" --local-config "$t7_cfg" >/dev/null 2>&1
  real_out=$(unset WORKFLOW_AC_DOCTOR_TIMEOUT; HOME="$t7_home" wf_ac_doctor_status "$real_ac_root" "$real_ac_py" "${real_ac_root}/config" "$t7_cfg")
  wf_assert_eq "T7 real isolated-HOME agent-context doctor returns clean|ok" "clean|ok" "$real_out"
else
  wf_assert_eq "T7 skipped cleanly (no local ac runtime)" "1" "1"
fi

wf_test_summary 8
