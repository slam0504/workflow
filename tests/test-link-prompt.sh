#!/usr/bin/env bash
# Automated test suite for M2: interactive cross-tool linking, --link/--no-link,
# non-interactive & no-TTY non-blocking, SHA-256 idempotency, and strict ac_python equivalence.
# Bash 3.2 compatible; uses isolated HOME under ./.scratch/ (never /tmp or real $HOME).
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
INSTALL_SH="${REPO_ROOT}/install.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
AC_MCP_LIB="${REPO_ROOT}/lib/ac-mcp-config.sh"
AC_MCP_PY="${REPO_ROOT}/lib/ac_mcp_config.py"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"
# shellcheck source=helpers/pty-run.sh
source "${SCRIPT_DIR}/helpers/pty-run.sh"

trap pty_cleanup_home EXIT
pty_init_home "test-link-prompt" "${REPO_ROOT}/.scratch"

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"
# shellcheck source=../lib/ac-mcp-config.sh
source "$AC_MCP_LIB"

PY_BIN=$(wf_python_bin)
SANDBOX="${PTY_SANDBOX_DIR}"

_make_fake_rag_repo() {
  local root="$1"
  mkdir -p "${root}/setup/rag-lib/teamwork"
  printf '# fake rag_mcp\n' > "${root}/setup/rag-lib/rag_mcp.py"
  printf '# fake tw_adapter\n' > "${root}/setup/rag-lib/teamwork/tw_adapter.py"
}

_make_fake_ac_repo() {
  local root="$1"
  local py_target="${2:-}"
  mkdir -p "${root}/src/agent_context" "${root}/config" "${root}/.venv/bin"
  printf '# fake agent_context\n' > "${root}/src/agent_context/__init__.py"
  if [ -n "$py_target" ]; then
    ln -sf "$py_target" "${root}/.venv/bin/python"
  else
    printf '#!/usr/bin/env bash\nexit 0\n' > "${root}/.venv/bin/python"
    chmod +x "${root}/.venv/bin/python"
  fi
}

# =============================================================================
# T1: --link / --no-link mutual exclusion & flag conflict (exit 2)
# =============================================================================
t1_home="${SANDBOX}/t1-home"
mkdir -p "$t1_home"

rc=0
out=$(pty_run --no-tty --timeout 10 --home "$t1_home" -- \
  "$INSTALL_SH" --non-interactive --agents claude --link --no-link --home "$t1_home" --config "${t1_home}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T1a --link + --no-link rejected with exit 2" 2 "$rc" "$out"

rc=0
out=$(pty_run --no-tty --timeout 10 --home "$t1_home" -- \
  "$INSTALL_SH" --non-interactive --agents claude --no-link --with-rag "${SANDBOX}/rag" --home "$t1_home" --config "${t1_home}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T1b --no-link + --with-rag rejected with exit 2" 2 "$rc" "$out"

rc=0
out=$(pty_run --no-tty --timeout 10 --home "$t1_home" -- \
  "$INSTALL_SH" --non-interactive --agents claude --no-link --ac-root "${SANDBOX}/ac" --home "$t1_home" --config "${t1_home}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T1c --no-link + --ac-root rejected with exit 2" 2 "$rc" "$out"

# =============================================================================
# T2: Interactive PTY + 選「否」(default Enter and explicit 否) -> standalone
# =============================================================================
t2_home="${SANDBOX}/t2-default-no-home"
t2_cfg="${t2_home}/.config/workflow/roles.conf"
mkdir -p "$t2_home"

# Answers: host="", planner="", auditor="", reviewer="", skills="", link="" (default 否)
t2_answers=$'\n\n\n\n\n\n'
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "$t2_home" --answers "$t2_answers" -- \
  "$INSTALL_SH" --agents claude --home "$t2_home" --config "$t2_cfg" 2>&1) || rc=$?
wf_assert_rc "T2a interactive PTY default (Enter=否) exits 0" 0 "$rc" "$out"
wf_assert_contains "T2b interactive PTY shows fixed link prompt" "$out" "是否串接其他工具（是／否）"
wf_assert_eq "T2c standalone roles.conf has no rag_harness_root" "" "$(wf_cfg_get "$t2_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T2d standalone roles.conf has no ac_root" "" "$(wf_cfg_get "$t2_cfg" ac_root 2>/dev/null || true)"
wf_assert_eq "T2e standalone does not create .claude.json" "0" "$([ -e "${t2_home}/.claude.json" ] && echo 1 || echo 0)"

t2b_home="${SANDBOX}/t2-explicit-no-home"
t2b_cfg="${t2b_home}/.config/workflow/roles.conf"
mkdir -p "$t2b_home"
t2b_answers=$'\n\n\n\n\n否\n'
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "$t2b_home" --answers "$t2b_answers" -- \
  "$INSTALL_SH" --agents claude --home "$t2b_home" --config "$t2b_cfg" 2>&1) || rc=$?
wf_assert_rc "T2f interactive PTY explicit 否 exits 0" 0 "$rc" "$out"
wf_assert_eq "T2g explicit 否 has no rag_harness_root" "" "$(wf_cfg_get "$t2b_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T2h explicit 否 has no ac_root" "" "$(wf_cfg_get "$t2b_cfg" ac_root 2>/dev/null || true)"
wf_assert_eq "T2i explicit 否 does not create .claude.json" "0" "$([ -e "${t2b_home}/.claude.json" ] && echo 1 || echo 0)"

# =============================================================================
# T3: Interactive PTY + 選「是」 -> auto-detects & writes all 6 fields + MCP
# =============================================================================
t3_cand="${SANDBOX}/t3-candidates"
t3_home="${SANDBOX}/t3-home"
t3_cfg="${t3_home}/.config/workflow/roles.conf"
t3_rag_root="${t3_cand}/rag-harness"
t3_rag_db="${t3_home}/.local/share/rag-harness/rag.sqlite"
t3_ac_root="${t3_cand}/agent-context-mcp-server"
t3_ac_py="${t3_ac_root}/.venv/bin/python"
t3_ac_cfg_dir="${t3_ac_root}/config"
t3_ac_local="${t3_home}/.config/agent-context/sources.local.yaml"

_make_fake_rag_repo "$t3_rag_root"
_make_fake_ac_repo "$t3_ac_root"
mkdir -p "$(dirname "$t3_rag_db")" "$(dirname "$t3_ac_local")"
printf 'fake-sqlite\n' > "$t3_rag_db"
printf 'sources: []\n' > "$t3_ac_local"

# Answers: host, planner, auditor, reviewer, skills, link="是", then 6 Enters for detected defaults
t3_answers=$'\n\n\n\n\n是\n\n\n\n\n\n\n'
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --timeout 15 --home "$t3_home" --answers "$t3_answers" -- \
  "$INSTALL_SH" --agents claude --home "$t3_home" --config "$t3_cfg" 2>&1) || rc=$?
wf_assert_rc "T3a interactive PTY 選是 exits 0" 0 "$rc" "$out"
wf_assert_contains "T3b interactive PTY 選是 shows fixed prompt" "$out" "是否串接其他工具（是／否）"
wf_assert_eq "T3c roles.conf rag_harness_root" "$t3_rag_root" "$(wf_cfg_get "$t3_cfg" rag_harness_root)"
wf_assert_eq "T3d roles.conf rag_db_path" "$t3_rag_db" "$(wf_cfg_get "$t3_cfg" rag_db_path)"
wf_assert_eq "T3e roles.conf ac_root" "$t3_ac_root" "$(wf_cfg_get "$t3_cfg" ac_root)"
wf_assert_eq "T3f roles.conf ac_python" "$t3_ac_py" "$(wf_cfg_get "$t3_cfg" ac_python)"
wf_assert_eq "T3g roles.conf ac_config_dir" "$t3_ac_cfg_dir" "$(wf_cfg_get "$t3_cfg" ac_config_dir)"
wf_assert_eq "T3h roles.conf ac_local_config" "$t3_ac_local" "$(wf_cfg_get "$t3_cfg" ac_local_config)"
wf_assert_eq "T3i .claude.json created" "1" "$([ -f "${t3_home}/.claude.json" ] && echo 1 || echo 0)"

rc=0
st_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$t3_home" --config "$t3_cfg" 2>&1) || rc=$?
wf_assert_rc "T3j --status after interactive link exits 0" 0 "$rc" "$st_out"
wf_assert_contains "T3k --status shows rag mcp=unchanged" "$st_out" "claude: mode=mcp, mcp=unchanged"
wf_assert_contains "T3l --status shows ac-mcp=unchanged" "$st_out" "claude: ac-mcp=unchanged"
wf_assert_not_contains "T3m --status has no conflict" "$st_out" "conflict"

# =============================================================================
# T4: Rerun SHA-256 idempotency (interactive PTY & --non-interactive --link)
# =============================================================================
sha_cfg_1=$(pty_sha256 "$t3_cfg")
sha_mcp_1=$(pty_sha256 "${t3_home}/.claude.json")

rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --timeout 15 --home "$t3_home" --answers "$t3_answers" -- \
  "$INSTALL_SH" --agents claude --home "$t3_home" --config "$t3_cfg" 2>&1) || rc=$?
wf_assert_rc "T4a interactive PTY rerun exits 0" 0 "$rc" "$out"
wf_assert_eq "T4b interactive rerun roles.conf SHA-256 unchanged" "$sha_cfg_1" "$(pty_sha256 "$t3_cfg")"
wf_assert_eq "T4c interactive rerun .claude.json SHA-256 unchanged" "$sha_mcp_1" "$(pty_sha256 "${t3_home}/.claude.json")"
wf_assert_eq "T4d interactive rerun creates no .bak files" "" "$(find "$t3_home" -name '*.bak.*' | head -n 1)"

rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 15 --home "$t3_home" -- \
  "$INSTALL_SH" --non-interactive --link --agents claude --home "$t3_home" --config "$t3_cfg" 2>&1) || rc=$?
wf_assert_rc "T4e non-interactive --link rerun exits 0" 0 "$rc" "$out"
wf_assert_eq "T4f non-interactive rerun roles.conf SHA-256 unchanged" "$sha_cfg_1" "$(pty_sha256 "$t3_cfg")"
wf_assert_eq "T4g non-interactive rerun .claude.json SHA-256 unchanged" "$sha_mcp_1" "$(pty_sha256 "${t3_home}/.claude.json")"

# =============================================================================
# T5: Priority order - existing MCP config wins over candidate probing (Order A)
# =============================================================================
t5_home="${SANDBOX}/t5-home"
t5_cfg="${t5_home}/.config/workflow/roles.conf"
t5_ac_root="${SANDBOX}/t5-mcp-ac"
t5_ac_py="${t5_ac_root}/.venv/bin/python"
t5_ac_cfg_dir="${t5_ac_root}/config"
t5_ac_local="${t5_home}/.config/agent-context/custom.yaml"
_make_fake_ac_repo "$t5_ac_root"
mkdir -p "$(dirname "$t5_ac_local")"
printf 'sources: []\n' > "$t5_ac_local"

"$PY_BIN" -B -I -c '
import json, sys
cfg_path, py, cfg_dir, local_cfg, pypath = sys.argv[1:6]
data = {
    "mcpServers": {
        "agent-context": {
            "command": py,
            "args": ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", cfg_dir, "--local-config", local_cfg],
            "env": {"PYTHONPATH": pypath},
        }
    }
}
with open(cfg_path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
' "${t5_home}/.claude.json" "$t5_ac_py" "$t5_ac_cfg_dir" "$t5_ac_local" "${t5_ac_root}/src"

rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 15 --home "$t5_home" -- \
  "$INSTALL_SH" --non-interactive --link --agents claude --home "$t5_home" --config "$t5_cfg" 2>&1) || rc=$?
wf_assert_rc "T5a --link reads existing MCP config exits 0" 0 "$rc" "$out"
wf_assert_eq "T5b roles.conf ac_python matches existing MCP" "$t5_ac_py" "$(wf_cfg_get "$t5_cfg" ac_python)"
wf_assert_eq "T5c roles.conf ac_root matches existing MCP" "$t5_ac_root" "$(wf_cfg_get "$t5_cfg" ac_root)"
wf_assert_eq "T5d roles.conf ac_local_config matches existing MCP" "$t5_ac_local" "$(wf_cfg_get "$t5_cfg" ac_local_config)"
rc=0
st5=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$t5_home" --config "$t5_cfg" 2>&1) || rc=$?
wf_assert_rc "T5e --status after Order A convergence exits 0" 0 "$rc" "$st5"
wf_assert_contains "T5f --status reports ac-mcp=unchanged" "$st5" "claude: ac-mcp=unchanged"

# =============================================================================
# T6: --non-interactive standalone, --link with candidates, --link with no candidates
# =============================================================================
t6_sa_home="${SANDBOX}/t6-standalone-home"
t6_sa_cfg="${t6_sa_home}/.config/workflow/roles.conf"
mkdir -p "$t6_sa_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 10 --home "$t6_sa_home" -- \
  "$INSTALL_SH" --non-interactive --agents claude --home "$t6_sa_home" --config "$t6_sa_cfg" 2>&1) || rc=$?
wf_assert_rc "T6a --non-interactive without link flags exits 0" 0 "$rc" "$out"
wf_assert_eq "T6b --non-interactive standalone has no rag_harness_root" "" "$(wf_cfg_get "$t6_sa_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T6c --non-interactive standalone has no ac_root" "" "$(wf_cfg_get "$t6_sa_cfg" ac_root 2>/dev/null || true)"

t6_empty_home="${SANDBOX}/t6-empty-home"
mkdir -p "$t6_empty_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --no-tty --timeout 10 --home "$t6_empty_home" -- \
  "$INSTALL_SH" --non-interactive --link --agents claude --home "$t6_empty_home" --config "${t6_empty_home}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T6d --non-interactive --link with no detectable tools exits 2 immediately" 2 "$rc" "$out"

# =============================================================================
# T7: No TTY (</dev/null) without --non-interactive -> never blocks
# =============================================================================
t7_sa_home="${SANDBOX}/t7-notty-sa-home"
t7_sa_cfg="${t7_sa_home}/.config/workflow/roles.conf"
mkdir -p "$t7_sa_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 10 --home "$t7_sa_home" -- \
  "$INSTALL_SH" --agents claude --home "$t7_sa_home" --config "$t7_sa_cfg" 2>&1) || rc=$?
wf_assert_rc "T7a no-TTY without link flags does not block and exits 0" 0 "$rc" "$out"
wf_assert_eq "T7b no-TTY standalone has no rag_harness_root" "" "$(wf_cfg_get "$t7_sa_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T7c no-TTY standalone has no ac_root" "" "$(wf_cfg_get "$t7_sa_cfg" ac_root 2>/dev/null || true)"

t7_link_home="${SANDBOX}/t7-notty-link-home"
t7_link_cfg="${t7_link_home}/.config/workflow/roles.conf"
mkdir -p "$t7_link_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 10 --home "$t7_link_home" -- \
  "$INSTALL_SH" --link --agents claude --home "$t7_link_home" --config "$t7_link_cfg" 2>&1) || rc=$?
wf_assert_rc "T7d no-TTY with --link does not block and exits 0" 0 "$rc" "$out"
wf_assert_eq "T7e no-TTY --link writes ac_python" "$t3_ac_py" "$(wf_cfg_get "$t7_link_cfg" ac_python)"
wf_assert_eq "T7f no-TTY --link writes rag_harness_root" "$t3_rag_root" "$(wf_cfg_get "$t7_link_cfg" rag_harness_root)"

# =============================================================================
# T8: ac_mcp_config.py strict equivalence & negative conflict tests
# =============================================================================
t8_dir="${SANDBOX}/t8-strict"
t8_base_py="${t8_dir}/shared-python-bin"
t8_ac_a="${t8_dir}/ac-a"
t8_ac_b="${t8_dir}/ac-b"
t8_json="${t8_dir}/mcp.json"
mkdir -p "$t8_dir"
printf '#!/usr/bin/env bash\nexit 0\n' > "$t8_base_py"
chmod +x "$t8_base_py"
_make_fake_ac_repo "$t8_ac_a" "$t8_base_py"
_make_fake_ac_repo "$t8_ac_b" "$t8_base_py"

# Seed mcp.json with ac-a's venv python
rc=0
out=$("$PY_BIN" -B -I "$AC_MCP_PY" --format json --config-path "$t8_json" \
  --ac-root "$t8_ac_a" --ac-python "${t8_ac_a}/.venv/bin/python" \
  --ac-config-dir "${t8_ac_a}/config" --ac-local-config "${t8_dir}/local-a.yaml" 2>&1) || rc=$?
wf_assert_rc "T8a seed ac_mcp_config.py json exits 0" 0 "$rc" "$out"

# T8b: Same ac_python with redundant slashes/dots -> unchanged
rc=0
out=$("$PY_BIN" -B -I "$AC_MCP_PY" --format json --config-path "$t8_json" \
  --ac-root "$t8_ac_a" --ac-python "${t8_ac_a}//.venv/./bin/python" \
  --ac-config-dir "${t8_ac_a}/config/" --ac-local-config "${t8_dir}/local-a.yaml" --check 2>&1) || rc=$?
wf_assert_rc "T8b normpath equivalent ac_python exits 0" 0 "$rc" "$out"
wf_assert_eq "T8c normpath equivalent ac_python reports unchanged" "unchanged" "$out"

# T8d: Distinct venv symlink pointing to SAME underlying binary -> MUST be conflict (no realpath on ac_python!)
rc=0
out=$("$PY_BIN" -B -I "$AC_MCP_PY" --format json --config-path "$t8_json" \
  --ac-root "$t8_ac_a" --ac-python "${t8_ac_b}/.venv/bin/python" \
  --ac-config-dir "${t8_ac_a}/config" --ac-local-config "${t8_dir}/local-a.yaml" --check 2>&1) || rc=$?
wf_assert_rc "T8d distinct venv symlink check exits 0" 0 "$rc" "$out"
wf_assert_eq "T8e distinct venv symlink MUST report conflict" "conflict" "$out"

rc=0
out=$("$PY_BIN" -B -I "$AC_MCP_PY" --format json --config-path "$t8_json" \
  --ac-root "$t8_ac_a" --ac-python "${t8_ac_b}/.venv/bin/python" \
  --ac-config-dir "${t8_ac_a}/config" --ac-local-config "${t8_dir}/local-a.yaml" 2>&1) || rc=$?
wf_assert_rc "T8f distinct venv symlink apply without --backup rejected (exit 4)" 4 "$rc" "$out"

# T8g: Different --config-dir -> conflict (exit 4)
rc=0
out=$("$PY_BIN" -B -I "$AC_MCP_PY" --format json --config-path "$t8_json" \
  --ac-root "$t8_ac_a" --ac-python "${t8_ac_a}/.venv/bin/python" \
  --ac-config-dir "${t8_ac_b}/config" --ac-local-config "${t8_dir}/local-a.yaml" 2>&1) || rc=$?
wf_assert_rc "T8g different --config-dir rejected (exit 4)" 4 "$rc" "$out"

# T8h: Different --local-config -> conflict (exit 4)
rc=0
out=$("$PY_BIN" -B -I "$AC_MCP_PY" --format json --config-path "$t8_json" \
  --ac-root "$t8_ac_a" --ac-python "${t8_ac_a}/.venv/bin/python" \
  --ac-config-dir "${t8_ac_a}/config" --ac-local-config "${t8_dir}/local-b.yaml" 2>&1) || rc=$?
wf_assert_rc "T8h different --local-config rejected (exit 4)" 4 "$rc" "$out"

# T8i: Different PYTHONPATH (via different ac_root) -> conflict (exit 4)
rc=0
out=$("$PY_BIN" -B -I "$AC_MCP_PY" --format json --config-path "$t8_json" \
  --ac-root "$t8_ac_b" --ac-python "${t8_ac_a}/.venv/bin/python" \
  --ac-config-dir "${t8_ac_a}/config" --ac-local-config "${t8_dir}/local-a.yaml" 2>&1) || rc=$?
wf_assert_rc "T8i different PYTHONPATH rejected (exit 4)" 4 "$rc" "$out"

# T8j: wf_ac_mcp_status resolves ac_python from roles.conf when ac_python arg is empty
rc=0
st8=$(wf_ac_mcp_status "claude" "$t3_home" "$t3_ac_root" "" "$t3_ac_cfg_dir" "$t3_ac_local" 2>&1) || rc=$?
wf_assert_rc "T8j wf_ac_mcp_status with empty ac_python resolves from roles.conf" 0 "$rc" "$st8"
wf_assert_eq "T8k wf_ac_mcp_status returns unchanged via roles.conf" "unchanged" "$st8"

# =============================================================================
# T9: Existing AC/RAG roles.conf -> strict standalone clears all link fields in
#     interactive 否, --no-link, --non-interactive (no link flags), and non-TTY (</dev/null);
#     explicit --link preserves existing ac_* idempotently.
# =============================================================================
_seed_linked_cfg() {
  local cfg="$1"
  mkdir -p "$(dirname "$cfg")"
  wf_cfg_write_full "$cfg" "$REPO_ROOT" "claude" "claude" "claude" "claude" "" "$WF_ALL_SKILLS" \
    "$t3_rag_root" "$t3_rag_db" "$t3_ac_root" "$t3_ac_py" "$t3_ac_cfg_dir" "$t3_ac_local" "" ""
}

# T9a-T9e: Existing AC/RAG roles.conf + interactive PTY 選「否」 + --backup -> clears both rag_* and ac_*, no .claude.json
t9a_home="${SANDBOX}/t9a-interactive-no-existing-ac"
t9a_cfg="${t9a_home}/.config/workflow/roles.conf"
mkdir -p "$t9a_home"
_seed_linked_cfg "$t9a_cfg"
t9a_answers=$'\n\n\n\n\n否\n'
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --timeout 15 --home "$t9a_home" --answers "$t9a_answers" -- \
  "$INSTALL_SH" --agents claude --backup --home "$t9a_home" --config "$t9a_cfg" 2>&1) || rc=$?
wf_assert_rc "T9a existing AC + interactive 否 (--backup) exits 0" 0 "$rc" "$out"
wf_assert_eq "T9b existing AC + interactive 否 clears ac_root" "" "$(wf_cfg_get "$t9a_cfg" ac_root 2>/dev/null || true)"
wf_assert_eq "T9c existing AC + interactive 否 clears ac_python" "" "$(wf_cfg_get "$t9a_cfg" ac_python 2>/dev/null || true)"
wf_assert_eq "T9d existing AC + interactive 否 clears rag_harness_root" "" "$(wf_cfg_get "$t9a_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T9e existing AC + interactive 否 does not create .claude.json" "0" "$([ -e "${t9a_home}/.claude.json" ] && echo 1 || echo 0)"

# T9f-T9j: Existing AC/RAG roles.conf + --non-interactive --no-link --backup -> clears both rag_* and ac_*, no .claude.json
t9b_home="${SANDBOX}/t9b-nolink-existing-ac"
t9b_cfg="${t9b_home}/.config/workflow/roles.conf"
mkdir -p "$t9b_home"
_seed_linked_cfg "$t9b_cfg"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 10 --home "$t9b_home" -- \
  "$INSTALL_SH" --non-interactive --no-link --backup --agents claude --home "$t9b_home" --config "$t9b_cfg" 2>&1) || rc=$?
wf_assert_rc "T9f existing AC + --non-interactive --no-link (--backup) exits 0" 0 "$rc" "$out"
wf_assert_eq "T9g existing AC + --no-link clears ac_root" "" "$(wf_cfg_get "$t9b_cfg" ac_root 2>/dev/null || true)"
wf_assert_eq "T9h existing AC + --no-link clears ac_python" "" "$(wf_cfg_get "$t9b_cfg" ac_python 2>/dev/null || true)"
wf_assert_eq "T9i existing AC + --no-link clears rag_harness_root" "" "$(wf_cfg_get "$t9b_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T9j existing AC + --no-link does not create .claude.json" "0" "$([ -e "${t9b_home}/.claude.json" ] && echo 1 || echo 0)"

# T9k-T9o: Existing AC roles.conf + --non-interactive (no link flags) + --backup -> strictly clears ac_*, no .claude.json
t9c_home="${SANDBOX}/t9c-ni-strict-standalone"
t9c_cfg="${t9c_home}/.config/workflow/roles.conf"
mkdir -p "$t9c_home"
_seed_linked_cfg "$t9c_cfg"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 10 --home "$t9c_home" -- \
  "$INSTALL_SH" --non-interactive --backup --agents claude --home "$t9c_home" --config "$t9c_cfg" 2>&1) || rc=$?
wf_assert_rc "T9k existing AC + --non-interactive (no link flags, --backup) exits 0" 0 "$rc" "$out"
wf_assert_eq "T9l existing AC + --non-interactive clears ac_root" "" "$(wf_cfg_get "$t9c_cfg" ac_root 2>/dev/null || true)"
wf_assert_eq "T9m existing AC + --non-interactive clears ac_python" "" "$(wf_cfg_get "$t9c_cfg" ac_python 2>/dev/null || true)"
wf_assert_eq "T9n existing AC + --non-interactive clears rag_harness_root" "" "$(wf_cfg_get "$t9c_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T9o existing AC + --non-interactive does not create .claude.json" "0" "$([ -e "${t9c_home}/.claude.json" ] && echo 1 || echo 0)"

# T9p-T9t: Existing AC roles.conf + non-TTY (</dev/null, no link flags) + --backup -> strictly clears ac_*, no .claude.json
t9d_home="${SANDBOX}/t9d-notty-strict-standalone"
t9d_cfg="${t9d_home}/.config/workflow/roles.conf"
mkdir -p "$t9d_home"
_seed_linked_cfg "$t9d_cfg"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" "$INSTALL_SH" --agents claude --backup --home "$t9d_home" --config "$t9d_cfg" </dev/null 2>&1) || rc=$?
wf_assert_rc "T9p existing AC + non-TTY </dev/null (no link flags, --backup) exits 0" 0 "$rc" "$out"
wf_assert_eq "T9q existing AC + non-TTY clears ac_root" "" "$(wf_cfg_get "$t9d_cfg" ac_root 2>/dev/null || true)"
wf_assert_eq "T9r existing AC + non-TTY clears ac_python" "" "$(wf_cfg_get "$t9d_cfg" ac_python 2>/dev/null || true)"
wf_assert_eq "T9s existing AC + non-TTY clears rag_harness_root" "" "$(wf_cfg_get "$t9d_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T9t existing AC + non-TTY does not create .claude.json" "0" "$([ -e "${t9d_home}/.claude.json" ] && echo 1 || echo 0)"

# T9u-T9x: Existing AC roles.conf + --non-interactive --link -> preserves ac_* idempotently
t9e_home="${SANDBOX}/t9e-ni-link-preserve-ac"
t9e_cfg="${t9e_home}/.config/workflow/roles.conf"
mkdir -p "$t9e_home"
wf_cfg_write_full "$t9e_cfg" "$REPO_ROOT" "claude" "claude" "claude" "claude" "" "$WF_ALL_SKILLS" \
  "" "" "$t3_ac_root" "$t3_ac_py" "$t3_ac_cfg_dir" "$t3_ac_local" "" ""
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --no-tty --timeout 10 --home "$t9e_home" -- \
  "$INSTALL_SH" --non-interactive --link --agents claude --home "$t9e_home" --config "$t9e_cfg" 2>&1) || rc=$?
wf_assert_rc "T9u existing AC + --non-interactive --link exits 0" 0 "$rc" "$out"
wf_assert_contains "T9v existing AC + --non-interactive --link reports config unchanged" "$out" "\\[OK\\] \\(unchanged\\) config"
wf_assert_eq "T9w existing AC + --non-interactive --link preserves ac_root" "$t3_ac_root" "$(wf_cfg_get "$t9e_cfg" ac_root 2>/dev/null || true)"
wf_assert_eq "T9x existing AC + --non-interactive --link preserves ac_python" "$t3_ac_py" "$(wf_cfg_get "$t9e_cfg" ac_python 2>/dev/null || true)"

# =============================================================================
# T10: Non-interactive explicit link flags share default resolution & fail fast on missing ac_python
# =============================================================================
# T10a-T10f: --ac-root only auto-resolves ac_python & ac_config_dir via priority order without pulling in RAG
t10a_home="${SANDBOX}/t10a-ac-root-only"
t10a_cfg="${t10a_home}/.config/workflow/roles.conf"
mkdir -p "$t10a_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 10 --home "$t10a_home" -- \
  "$INSTALL_SH" --non-interactive --agents claude --ac-root "$t3_ac_root" --home "$t10a_home" --config "$t10a_cfg" 2>&1) || rc=$?
wf_assert_rc "T10a --non-interactive --ac-root auto-resolves defaults exits 0" 0 "$rc" "$out"
wf_assert_eq "T10b --ac-root sets ac_root" "$t3_ac_root" "$(wf_cfg_get "$t10a_cfg" ac_root)"
wf_assert_eq "T10c --ac-root auto-resolves ac_python" "$t3_ac_py" "$(wf_cfg_get "$t10a_cfg" ac_python)"
wf_assert_eq "T10d --ac-root auto-resolves ac_config_dir" "$t3_ac_cfg_dir" "$(wf_cfg_get "$t10a_cfg" ac_config_dir)"
wf_assert_eq "T10e --ac-root does not pull in rag_harness_root" "" "$(wf_cfg_get "$t10a_cfg" rag_harness_root 2>/dev/null || true)"
wf_assert_eq "T10f --ac-root creates .claude.json" "1" "$([ -f "${t10a_home}/.claude.json" ] && echo 1 || echo 0)"

# T10g-T10j: --ac-root without resolvable ac_python immediately fails with exit 2 and writes nothing
t10b_home="${SANDBOX}/t10b-ac-root-no-venv"
t10b_cfg="${t10b_home}/.config/workflow/roles.conf"
t10b_ac="${SANDBOX}/t10b-novenv-ac"
mkdir -p "$t10b_home" "${t10b_ac}/src/agent_context" "${t10b_ac}/config"
printf '# fake\n' > "${t10b_ac}/src/agent_context/__init__.py"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --no-tty --timeout 10 --home "$t10b_home" -- \
  "$INSTALL_SH" --non-interactive --agents claude --ac-root "$t10b_ac" --home "$t10b_home" --config "$t10b_cfg" 2>&1) || rc=$?
wf_assert_rc "T10g --ac-root missing resolvable ac_python exits 2 immediately" 2 "$rc" "$out"
wf_assert_contains "T10h error mentions ac_python" "$out" "ac_python"
wf_assert_eq "T10i failed --ac-root writes no roles.conf" "0" "$([ -e "$t10b_cfg" ] && echo 1 || echo 0)"
wf_assert_eq "T10j failed --ac-root writes no .claude.json" "0" "$([ -e "${t10b_home}/.claude.json" ] && echo 1 || echo 0)"

# T10k-T10n: --with-rag only auto-resolves rag_db_path via priority order without pulling in AC
t10c_home="${SANDBOX}/t10c-with-rag-only"
t10c_cfg="${t10c_home}/.config/workflow/roles.conf"
t10c_rag="${SANDBOX}/t10c-rag-repo"
t10c_db="${t10c_rag}/.scratch/generic-rag/index.sqlite"
mkdir -p "$t10c_home" "$(dirname "$t10c_db")"
_make_fake_rag_repo "$t10c_rag"
printf 'fake-sqlite\n' > "$t10c_db"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" pty_run --no-tty --timeout 10 --home "$t10c_home" -- \
  "$INSTALL_SH" --non-interactive --agents claude --with-rag "$t10c_rag" --home "$t10c_home" --config "$t10c_cfg" 2>&1) || rc=$?
wf_assert_rc "T10k --non-interactive --with-rag auto-resolves rag_db_path exits 0" 0 "$rc" "$out"
wf_assert_eq "T10l --with-rag sets rag_harness_root" "$t10c_rag" "$(wf_cfg_get "$t10c_cfg" rag_harness_root)"
wf_assert_eq "T10m --with-rag auto-resolves rag_db_path" "$t10c_db" "$(wf_cfg_get "$t10c_cfg" rag_db_path)"
wf_assert_eq "T10n --with-rag does not pull in ac_root" "" "$(wf_cfg_get "$t10c_cfg" ac_root 2>/dev/null || true)"

# T10o-T10r: interactive link with ac_root but missing/empty ac_python rejects with exit 2 and writes nothing
t10d_home="${SANDBOX}/t10d-interactive-ac-no-py"
t10d_cfg="${t10d_home}/.config/workflow/roles.conf"
mkdir -p "$t10d_home"
t10d_answers=$'\n\n\n\n\n是\n-\n'"${t10b_ac}"$'\n\n\n\n'
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 20 --home "$t10d_home" --answers "$t10d_answers" -- \
  "$INSTALL_SH" --agents claude --home "$t10d_home" --config "$t10d_cfg" 2>&1) || rc=$?
wf_assert_rc "T10o interactive link with ac_root and empty ac_python exits 2" 2 "$rc" "$out"
wf_assert_contains "T10p interactive error mentions ac_python" "$out" "ac_python"
wf_assert_eq "T10q failed interactive AC link writes no roles.conf" "0" "$([ -e "$t10d_cfg" ] && echo 1 || echo 0)"
wf_assert_eq "T10r failed interactive AC link writes no .claude.json" "0" "$([ -e "${t10d_home}/.claude.json" ] && echo 1 || echo 0)"

# T10s-T10u: non-TTY open idle pipe (subprocess.PIPE with no data written) must not block
t10e_home="${SANDBOX}/t10e-open-idle-pipe"
t10e_cfg="${t10e_home}/.config/workflow/roles.conf"
mkdir -p "$t10e_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" python3 - "$INSTALL_SH" "$t10e_home" "$t10e_cfg" <<'PY' 2>&1
import os, subprocess, sys
install_sh, home, cfg = sys.argv[1], sys.argv[2], sys.argv[3]
env = os.environ.copy()
env["HOME"] = home
p = subprocess.Popen(
    ["/bin/bash", install_sh, "--agents", "claude", "--home", home, "--config", cfg],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    env=env,
)
try:
    p.wait(timeout=10)
    out_b = p.stdout.read() if p.stdout else b""
    sys.stdout.write(out_b.decode("utf-8", errors="replace"))
    sys.exit(p.returncode)
except subprocess.TimeoutExpired:
    p.kill()
    sys.stderr.write("TIMEOUT_BLOCKED_ON_OPEN_PIPE\n")
    sys.exit(124)
finally:
    if p.stdin:
        p.stdin.close()
    if p.stdout:
        p.stdout.close()
PY
) || rc=$?
wf_assert_rc "T10s non-TTY open idle pipe does not block and exits 0" 0 "$rc" "$out"
wf_assert_eq "T10t open idle pipe standalone has no ac_root" "" "$(wf_cfg_get "$t10e_cfg" ac_root 2>/dev/null || true)"
wf_assert_eq "T10u open idle pipe standalone writes no .claude.json" "0" "$([ -e "${t10e_home}/.claude.json" ] && echo 1 || echo 0)"

# T10v-T10w: non-TTY open pipe with pre-buffered newline or partial byte (no EOF) must not block
t10f_home="${SANDBOX}/t10f-open-pipe-newline"
t10f_cfg="${t10f_home}/.config/workflow/roles.conf"
mkdir -p "$t10f_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" python3 - "$INSTALL_SH" "$t10f_home" "$t10f_cfg" <<'PY' 2>&1
import os, subprocess, sys
install_sh, home, cfg = sys.argv[1], sys.argv[2], sys.argv[3]
env = os.environ.copy()
env["HOME"] = home
p = subprocess.Popen(
    ["/bin/bash", install_sh, "--agents", "claude", "--home", home, "--config", cfg],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    env=env,
)
try:
    p.stdin.write(b"\n")
    p.stdin.flush()
    p.wait(timeout=5)
    out_b = p.stdout.read() if p.stdout else b""
    sys.stdout.write(out_b.decode("utf-8", errors="replace"))
    sys.exit(p.returncode)
except subprocess.TimeoutExpired:
    p.kill()
    sys.stderr.write("TIMEOUT_BLOCKED_ON_NEWLINE_PIPE\n")
    sys.exit(124)
finally:
    if p.stdin:
        p.stdin.close()
    if p.stdout:
        p.stdout.close()
PY
) || rc=$?
wf_assert_rc "T10v open pipe with pre-buffered newline does not block and exits 0" 0 "$rc" "$out"

t10g_home="${SANDBOX}/t10g-open-pipe-partial"
t10g_cfg="${t10g_home}/.config/workflow/roles.conf"
mkdir -p "$t10g_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" python3 - "$INSTALL_SH" "$t10g_home" "$t10g_cfg" <<'PY' 2>&1
import os, subprocess, sys
install_sh, home, cfg = sys.argv[1], sys.argv[2], sys.argv[3]
env = os.environ.copy()
env["HOME"] = home
p = subprocess.Popen(
    ["/bin/bash", install_sh, "--agents", "claude", "--home", home, "--config", cfg],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    env=env,
)
try:
    p.stdin.write(b"c")
    p.stdin.flush()
    p.wait(timeout=5)
    out_b = p.stdout.read() if p.stdout else b""
    sys.stdout.write(out_b.decode("utf-8", errors="replace"))
    sys.exit(p.returncode)
except subprocess.TimeoutExpired:
    p.kill()
    sys.stderr.write("TIMEOUT_BLOCKED_ON_PARTIAL_PIPE\n")
    sys.exit(124)
finally:
    if p.stdin:
        p.stdin.close()
    if p.stdout:
        p.stdout.close()
PY
) || rc=$?
wf_assert_rc "T10w open pipe with partial byte (no newline/EOF) does not block and exits 0" 0 "$rc" "$out"

# =============================================================================
# T11: Non-TTY piped y\n<rag_root>\n<rag_db>\n without link flags must NOT enable RAG or MCP
# =============================================================================
t11_home="${SANDBOX}/t11-notty-piped-rag-ignored"
t11_cfg="${t11_home}/.config/workflow/roles.conf"
mkdir -p "$t11_home"
rc=0
out=$(printf '\n\n\n\n\ny\n%s\n%s\n' "$t3_rag_root" "$t3_rag_db" \
  | WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="$t3_cand" \
    "$INSTALL_SH" --agents claude --dry-run --home "$t11_home" --config "$t11_cfg" 2>&1) || rc=$?
wf_assert_rc "T11a non-TTY piped y+<rag_root>+<rag_db> without link flags exits 0" 0 "$rc" "$out"
wf_assert_not_contains "T11b non-TTY piped input never emits rag_harness_root" "$out" "rag_harness_root"
wf_assert_not_contains "T11c non-TTY piped input never emits rag_db_path" "$out" "rag_db_path"
wf_assert_not_contains "T11d non-TTY piped input never emits mcp" "$out" "mcp"

wf_test_summary 110
