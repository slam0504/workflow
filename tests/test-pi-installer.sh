#!/usr/bin/env bash
# BDD & integration test suite for M3 pi installer/uninstaller, roles.conf persistence,
# interactive/non-interactive flags, --link/--no-link idempotency, --project-dir --copy,
# and post-install wf-dispatch.sh --dry-run restoration (Bash 3.2 compatible).
# Uses isolated HOME under ./.scratch/ (never /tmp or real $HOME).
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
INSTALL_SH="${REPO_ROOT}/install.sh"
UNINSTALL_SH="${REPO_ROOT}/uninstall.sh"
DISPATCH_SH="${REPO_ROOT}/lib/wf-dispatch.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"

# Capture real $HOME snapshot BEFORE pty_init_home overrides HOME
REAL_HOME_ORIG="${HOME:-}"
_snapshot_real_home_pi() {
  local base="$1"
  local rel p
  if [ -z "$base" ]; then
    printf 'none\n'
    return 0
  fi
  for rel in \
    ".config/workflow/roles.conf" \
    ".claude.json" \
    ".gemini/config/mcp_config.json" \
    ".codex/config.toml" \
    ".pi/agent/mcp.json" \
    ".pi/agent/skills"; do
    p="${base%/}/${rel}"
    if [ -L "$p" ]; then
      printf 'L:%s:%s\n' "$p" "$(readlink "$p" 2>/dev/null || true)"
    elif [ -e "$p" ]; then
      printf 'F:%s:%s\n' "$p" "$(cksum "$p" 2>/dev/null || true)"
    else
      printf 'M:%s\n' "$p"
    fi
  done
}
REAL_HOME_BEFORE=$(_snapshot_real_home_pi "$REAL_HOME_ORIG")

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"
# shellcheck source=helpers/pty-run.sh
source "${SCRIPT_DIR}/helpers/pty-run.sh"

_pi_test_cleanup() {
  pty_cleanup_home
  rmdir "${REPO_ROOT}/.scratch/test-pi-installer" 2>/dev/null || true
  rmdir "${REPO_ROOT}/.scratch" 2>/dev/null || true
}
trap _pi_test_cleanup EXIT
pty_init_home "test-pi-installer" "${REPO_ROOT}/.scratch"

unset WORKFLOW_PI_FAMILY WORKFLOW_PI_TIER_HIGH WORKFLOW_PI_TIER_FAST WORKFLOW_PI_TIER_LITE WORKFLOW_PI_CONFIG WORKFLOW_PI_MCP_AVAILABLE

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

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
  mkdir -p "${root}/src/agent_context" "${root}/config" "${root}/.venv/bin"
  printf '# fake agent_context\n' > "${root}/src/agent_context/__init__.py"
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    'if [ "${2:-}" = "-m" ] && [ "${4:-}" = "doctor" ]; then' \
    '  printf '\''{"state":"clean","db_state":"ok","exit_code":0}\n'\''' \
    'fi' \
    'exit 0' > "${root}/.venv/bin/python"
  chmod +x "${root}/.venv/bin/python"
}

_assert_link_points_to() {
  local label="$1"
  local link_path="$2"
  local expected_target="$3"
  local actual=""
  if [ ! -L "$link_path" ]; then
    wf_test_fail "$label" "expected symlink at ${link_path}"
    return 0
  fi
  actual=$(readlink "$link_path" 2>/dev/null || true)
  wf_assert_eq "$label" "$expected_target" "$actual"
}

# =============================================================================
# Scenario: Help output and flag validation for pi options
# =============================================================================
rc=0
help_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --help 2>&1) || rc=$?
wf_assert_rc "S0.1 --help exits 0" 0 "$rc" "$help_out"
wf_assert_contains "S0.2 --help documents --pi-family" "$help_out" '[[:space:]]--pi-family'
wf_assert_contains "S0.3 --help documents --pi-tier-high" "$help_out" '[[:space:]]--pi-tier-high'
wf_assert_contains "S0.4 --help documents --pi-tier-fast" "$help_out" '[[:space:]]--pi-tier-fast'
wf_assert_contains "S0.5 --help documents --pi-tier-lite" "$help_out" '[[:space:]]--pi-tier-lite'

s0_home="${SANDBOX}/s0-home"
mkdir -p "$s0_home"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents pi --pi-family bogus --home "$s0_home" --config "${s0_home}/bad1.conf" 2>&1) || rc=$?
wf_assert_rc "S0.6 invalid --pi-family rejected with exit 2" 2 "$rc" "$out"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents pi --pi-tier-high "bad;model" --home "$s0_home" --config "${s0_home}/bad2.conf" 2>&1) || rc=$?
wf_assert_rc "S0.7 invalid --pi-tier-high rejected with exit 2" 2 "$rc" "$out"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents pi --pi-tier-fast "noslash" --home "$s0_home" --config "${s0_home}/bad3.conf" 2>&1) || rc=$?
wf_assert_rc "S0.8 invalid --pi-tier-fast rejected with exit 2" 2 "$rc" "$out"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --pi-family openai --home "$s0_home" --config "${s0_home}/bad4.conf" 2>&1) || rc=$?
wf_assert_rc "S0.9 --pi-family without pi in --agents rejected with exit 2" 2 "$rc" "$out"

# =============================================================================
# Scenario: Interactive stdin selection of pi, model family, and custom tiers
# =============================================================================
s1_home="${SANDBOX}/s1-interactive-stdin"
s1_cfg="${s1_home}/.config/workflow/roles.conf"
mkdir -p "$s1_home"

# Piped stdin: agent=pi, host="", planner="", auditor="", reviewer="", skills="",
# pi_family=openai, pi_tier_high=custom-in/high:v1, pi_tier_fast="", pi_tier_lite=custom-in/lite
rc=0
out=$(printf 'pi\n\n\n\n\n\nopenai\ncustom-in/high:v1\n\ncustom-in/lite\n' | \
  WORKFLOW_LANG=en "$INSTALL_SH" --home "$s1_home" --config "$s1_cfg" 2>&1) || rc=$?
wf_assert_rc "S1.1 interactive stdin selecting pi + family + tiers exits 0" 0 "$rc" "$out"
wf_assert_contains "S1.2 interactive listing includes pi" "$out" '4\) pi - Pi'
wf_assert_eq "S1.3 roles.conf agents=pi" "pi" "$(wf_cfg_get "$s1_cfg" agents)"
wf_assert_eq "S1.4 roles.conf pi_family=openai" "openai" "$(wf_cfg_get "$s1_cfg" pi_family)"
wf_assert_eq "S1.5 roles.conf pi_tier_high stored" "custom-in/high:v1" "$(wf_cfg_get "$s1_cfg" pi_tier_high)"
wf_assert_eq "S1.6 roles.conf pi_tier_lite stored" "custom-in/lite" "$(wf_cfg_get "$s1_cfg" pi_tier_lite)"
_assert_link_points_to "S1.7 ~/.pi/agent/skills/teamwork-workflow linked" "${s1_home}/.pi/agent/skills/teamwork-workflow" "${REPO_ROOT}/teamwork-workflow/skill"
_assert_link_points_to "S1.8 ~/.pi/agent/skills/git-branch-workflow linked" "${s1_home}/.pi/agent/skills/git-branch-workflow" "${REPO_ROOT}/git-branch-workflow/skill"
_assert_link_points_to "S1.9 ~/.pi/agent/skills/bdd-acceptance linked" "${s1_home}/.pi/agent/skills/bdd-acceptance" "${REPO_ROOT}/bdd-acceptance/skill"

# Interactive PTY selection by number (4 = pi, 3 = gemini) + custom fast tier + link=no
s1b_home="${SANDBOX}/s1b-pty"
s1b_cfg="${s1b_home}/.config/workflow/roles.conf"
mkdir -p "$s1b_home"
s1b_answers=$'4\n\n\n\n\n\n3\n\ncustom-pty/fast\n\n否\n'
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "$s1b_home" --answers "$s1b_answers" -- \
  "$INSTALL_SH" --home "$s1b_home" --config "$s1b_cfg" 2>&1) || rc=$?
wf_assert_rc "S1.10 interactive PTY selecting 4 (pi) + 3 (gemini) + fast tier exits 0" 0 "$rc" "$out"
wf_assert_eq "S1.11 PTY roles.conf agents=pi" "pi" "$(wf_cfg_get "$s1b_cfg" agents)"
wf_assert_eq "S1.12 PTY roles.conf pi_family=gemini" "gemini" "$(wf_cfg_get "$s1b_cfg" pi_family)"
wf_assert_eq "S1.13 PTY roles.conf pi_tier_fast" "custom-pty/fast" "$(wf_cfg_get "$s1b_cfg" pi_tier_fast)"

# =============================================================================
# Scenario: Non-interactive flags, WORKFLOW_PI_* env vars, and precedence conflict
# =============================================================================
# Env-only setup
s2a_home="${SANDBOX}/s2a-env"
s2a_cfg="${s2a_home}/.config/workflow/roles.conf"
mkdir -p "$s2a_home"
rc=0
out=$(WORKFLOW_PI_FAMILY="gemini" \
  WORKFLOW_PI_TIER_HIGH="env-prov/high" \
  WORKFLOW_PI_TIER_FAST="env-prov/fast" \
  WORKFLOW_PI_TIER_LITE="env-prov/lite" \
  "$INSTALL_SH" --non-interactive --agents pi,codex --home "$s2a_home" --config "$s2a_cfg" 2>&1) || rc=$?
wf_assert_rc "S2.1 non-interactive with WORKFLOW_PI_* env vars exits 0" 0 "$rc" "$out"
wf_assert_eq "S2.2 pi,codex default assignment host=codex" "codex" "$(wf_cfg_get "$s2a_cfg" role.host)"
wf_assert_eq "S2.3 pi,codex default assignment auditor=pi" "pi" "$(wf_cfg_get "$s2a_cfg" role.auditor)"
wf_assert_eq "S2.4 env pi_family=gemini persisted" "gemini" "$(wf_cfg_get "$s2a_cfg" pi_family)"
wf_assert_eq "S2.5 env pi_tier_high persisted" "env-prov/high" "$(wf_cfg_get "$s2a_cfg" pi_tier_high)"
wf_assert_eq "S2.6 env pi_tier_fast persisted" "env-prov/fast" "$(wf_cfg_get "$s2a_cfg" pi_tier_fast)"
wf_assert_eq "S2.7 env pi_tier_lite persisted" "env-prov/lite" "$(wf_cfg_get "$s2a_cfg" pi_tier_lite)"

# CLI flags override conflicting WORKFLOW_PI_* env vars
s2b_home="${SANDBOX}/s2b-cli-wins"
s2b_cfg="${s2b_home}/.config/workflow/roles.conf"
mkdir -p "$s2b_home"
rc=0
out=$(WORKFLOW_PI_FAMILY="gemini" \
  WORKFLOW_PI_TIER_HIGH="env-prov/high" \
  WORKFLOW_PI_TIER_FAST="env-prov/fast" \
  WORKFLOW_PI_TIER_LITE="env-prov/lite" \
  "$INSTALL_SH" --non-interactive --agents pi \
  --pi-family openai \
  --pi-tier-high "cli-prov/high:v2" \
  --pi-tier-fast "cli-prov/fast" \
  --pi-tier-lite "cli-prov/lite" \
  --home "$s2b_home" --config "$s2b_cfg" 2>&1) || rc=$?
wf_assert_rc "S2.8 CLI flags override conflicting WORKFLOW_PI_* exits 0" 0 "$rc" "$out"
wf_assert_eq "S2.9 CLI --pi-family beats WORKFLOW_PI_FAMILY" "openai" "$(wf_cfg_get "$s2b_cfg" pi_family)"
wf_assert_eq "S2.10 CLI --pi-tier-high beats WORKFLOW_PI_TIER_HIGH" "cli-prov/high:v2" "$(wf_cfg_get "$s2b_cfg" pi_tier_high)"
wf_assert_eq "S2.11 CLI --pi-tier-fast beats WORKFLOW_PI_TIER_FAST" "cli-prov/fast" "$(wf_cfg_get "$s2b_cfg" pi_tier_fast)"
wf_assert_eq "S2.12 CLI --pi-tier-lite beats WORKFLOW_PI_TIER_LITE" "cli-prov/lite" "$(wf_cfg_get "$s2b_cfg" pi_tier_lite)"

# =============================================================================
# Scenario: --link and --no-link SHA-256 idempotency + mcp.json merge preservation
# =============================================================================
s3_cand="${SANDBOX}/s3-cand"
s3_rag_root="${s3_cand}/rag-harness"
s3_ac_root="${s3_cand}/agent-context-mcp-server"
s3_ac_py="${s3_ac_root}/.venv/bin/python"
s3_ac_cfg="${s3_ac_root}/config"
_make_fake_rag_repo "$s3_rag_root"
_make_fake_ac_repo "$s3_ac_root"

# 3a: --link idempotency and existing user mcpServers preservation
s3_home="${SANDBOX}/s3-link-home"
s3_cfg="${s3_home}/.config/workflow/roles.conf"
s3_rag_db="${s3_home}/.local/share/rag-harness/rag.sqlite"
s3_ac_local="${s3_home}/.config/agent-context/sources.local.yaml"
s3_pi_mcp="${s3_home}/.pi/agent/mcp.json"
mkdir -p "$(dirname "$s3_rag_db")" "$(dirname "$s3_ac_local")" "$(dirname "$s3_pi_mcp")"
printf 'fake-sqlite\n' > "$s3_rag_db"
printf 'sources: []\n' > "$s3_ac_local"
printf '{\n  "customTop": true,\n  "mcpServers": {\n    "keep-user-mcp": {"command": "node", "args": ["user.js"]}\n  }\n}\n' > "$s3_pi_mcp"

rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$s3_cand" WORKFLOW_LANG=en "$INSTALL_SH" \
  --non-interactive --link --agents pi --pi-family openai --pi-tier-high "custom-link/high" \
  --home "$s3_home" --config "$s3_cfg" 2>&1) || rc=$?
wf_assert_rc "S3.1 --link initial install with pi exits 0" 0 "$rc" "$out"

sha_link_cfg_1=$(pty_sha256 "$s3_cfg")
sha_link_mcp_1=$(pty_sha256 "$s3_pi_mcp")

mcp_check_rc=0
mcp_check_out=$("$PY_BIN" -B -I -c '
import json, sys
p, rag_py, rag_db, ac_py, ac_cfg, ac_local, ac_src = sys.argv[1:8]
with open(p, "r", encoding="utf-8") as f:
    d = json.load(f)
assert d.get("customTop") is True, d
srv = d["mcpServers"]
assert srv["keep-user-mcp"] == {"command": "node", "args": ["user.js"]}, srv
assert srv["ai-harness-rag"] == {"command": "python3", "args": [rag_py, "--db", rag_db]}, srv
assert srv["agent-context"]["command"] == ac_py, srv
assert "--config-dir" in srv["agent-context"]["args"] and ac_cfg in srv["agent-context"]["args"], srv
assert "--local-config" in srv["agent-context"]["args"] and ac_local in srv["agent-context"]["args"], srv
assert srv["agent-context"]["env"]["PYTHONPATH"] == ac_src, srv
print("ok")
' "$s3_pi_mcp" "${s3_rag_root}/setup/rag-lib/rag_mcp.py" "$s3_rag_db" "$s3_ac_py" "$s3_ac_cfg" "$s3_ac_local" "${s3_ac_root}/src" 2>&1) || mcp_check_rc=$?
wf_assert_rc "S3.2 ~/.pi/agent/mcp.json merges RAG + AC while preserving user server" 0 "$mcp_check_rc" "$mcp_check_out"

rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$s3_cand" WORKFLOW_LANG=en "$INSTALL_SH" \
  --non-interactive --link --agents pi --pi-family openai --pi-tier-high "custom-link/high" \
  --home "$s3_home" --config "$s3_cfg" 2>&1) || rc=$?
wf_assert_rc "S3.3 --link second rerun exits 0" 0 "$rc" "$out"
wf_assert_eq "S3.4 --link rerun roles.conf SHA-256 unchanged" "$sha_link_cfg_1" "$(pty_sha256 "$s3_cfg")"
wf_assert_eq "S3.5 --link rerun ~/.pi/agent/mcp.json SHA-256 unchanged" "$sha_link_mcp_1" "$(pty_sha256 "$s3_pi_mcp")"
wf_assert_eq "S3.6 --link rerun creates no .bak files" "" "$(find "$s3_home" -name '*.bak.*' | head -n 1)"

# Probe check: fresh roles.conf with --link discovers existing ~/.pi/agent/mcp.json (Order A)
s3_probe_cfg="${SANDBOX}/s3-probe-roles.conf"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" WORKFLOW_LANG=en "$INSTALL_SH" \
  --non-interactive --link --agents pi --home "$s3_home" --config "$s3_probe_cfg" 2>&1) || rc=$?
wf_assert_rc "S3.7 --link probes existing ~/.pi/agent/mcp.json exits 0" 0 "$rc" "$out"
wf_assert_eq "S3.8 probed rag_harness_root matches" "$s3_rag_root" "$(wf_cfg_get "$s3_probe_cfg" rag_harness_root)"
wf_assert_eq "S3.9 probed ac_python matches" "$s3_ac_py" "$(wf_cfg_get "$s3_probe_cfg" ac_python)"

# 3b: --no-link idempotency
s3b_home="${SANDBOX}/s3b-nolink-home"
s3b_cfg="${s3b_home}/.config/workflow/roles.conf"
mkdir -p "$s3b_home"
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$s3_cand" WORKFLOW_LANG=en "$INSTALL_SH" \
  --non-interactive --no-link --agents pi --pi-family claude --pi-tier-fast "custom-nolink/fast" \
  --home "$s3b_home" --config "$s3b_cfg" 2>&1) || rc=$?
wf_assert_rc "S3.10 --no-link initial install exits 0" 0 "$rc" "$out"
wf_assert_eq "S3.11 --no-link does not create mcp.json" "absent" "$([ -e "${s3b_home}/.pi/agent/mcp.json" ] && echo present || echo absent)"
sha_nolink_1=$(pty_sha256 "$s3b_cfg")

rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="$s3_cand" WORKFLOW_LANG=en "$INSTALL_SH" \
  --non-interactive --no-link --agents pi --pi-family claude --pi-tier-fast "custom-nolink/fast" \
  --home "$s3b_home" --config "$s3b_cfg" 2>&1) || rc=$?
wf_assert_rc "S3.12 --no-link second rerun exits 0" 0 "$rc" "$out"
wf_assert_eq "S3.13 --no-link rerun roles.conf SHA-256 unchanged" "$sha_nolink_1" "$(pty_sha256 "$s3b_cfg")"

# 3c: Same-name ai-harness-rag conflict protection (without vs with --backup)
s3c_home="${SANDBOX}/s3c-rag-conflict"
s3c_cfg="${s3c_home}/.config/workflow/roles.conf"
s3c_pi_mcp="${s3c_home}/.pi/agent/mcp.json"
s3c_new_db="${s3c_home}/new-rag.sqlite"
s3c_old_db="${s3c_home}/old-rag.sqlite"
mkdir -p "$(dirname "$s3c_pi_mcp")"
printf 'new-db\n' > "$s3c_new_db"
printf 'old-db\n' > "$s3c_old_db"
printf '{\n  "customTop": true,\n  "mcpServers": {\n    "keep-user-mcp": {"command": "node", "args": ["user.js"]},\n    "ai-harness-rag": {"command": "/old/venv/bin/python", "args": ["/old/setup/rag-lib/rag_mcp.py", "--db", "%s"]}\n  }\n}\n' "$s3c_old_db" > "$s3c_pi_mcp"
sha_s3c_before=$(pty_sha256 "$s3c_pi_mcp")

# (a1) Mismatch (interpreter/path/DB) without --backup -> abort exit 4, zero writes
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents pi \
  --with-rag "$s3_rag_root" --rag-db "$s3c_new_db" \
  --home "$s3c_home" --config "$s3c_cfg" 2>&1) || rc=$?
wf_assert_rc "S3.14 same-name ai-harness-rag mismatch without --backup aborts exit 4" 4 "$rc" "$out"
wf_assert_contains "S3.15 conflict stderr mentions ai-harness-rag and --backup" "$out" 'ai-harness-rag.*--backup'
wf_assert_eq "S3.16 conflicting ~/.pi/agent/mcp.json SHA-256 unchanged" "$sha_s3c_before" "$(pty_sha256 "$s3c_pi_mcp")"
wf_assert_eq "S3.17 conflict abort prevents roles.conf write" "absent" "$([ -e "$s3c_cfg" ] && echo present || echo absent)"
wf_assert_eq "S3.18 conflict abort prevents pi skills symlink write" "absent" "$([ -e "${s3c_home}/.pi/agent/skills" ] && echo present || echo absent)"
wf_assert_eq "S3.19 conflict abort creates no .bak files" "" "$(find "$s3c_home" -name '*.bak.*' | head -n 1)"

# (a2) Same command/rag_mcp.py but different --db without --backup -> also rejected
printf '{\n  "customTop": true,\n  "mcpServers": {\n    "keep-user-mcp": {"command": "node", "args": ["user.js"]},\n    "ai-harness-rag": {"command": "python3", "args": ["%s/setup/rag-lib/rag_mcp.py", "--db", "%s"]}\n  }\n}\n' "$s3_rag_root" "$s3c_old_db" > "$s3c_pi_mcp"
sha_s3c_db_before=$(pty_sha256 "$s3c_pi_mcp")
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents pi \
  --with-rag "$s3_rag_root" --rag-db "$s3c_new_db" \
  --home "$s3c_home" --config "$s3c_cfg" 2>&1) || rc=$?
wf_assert_rc "S3.20 same-name ai-harness-rag different DB without --backup aborts exit 4" 4 "$rc" "$out"
wf_assert_eq "S3.21 different DB conflict keeps ~/.pi/agent/mcp.json SHA-256 unchanged" "$sha_s3c_db_before" "$(pty_sha256 "$s3c_pi_mcp")"

# (b) Explicit --backup backs up original mcp.json and updates ai-harness-rag
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents pi \
  --with-rag "$s3_rag_root" --rag-db "$s3c_new_db" \
  --home "$s3c_home" --config "$s3c_cfg" 2>&1) || rc=$?
wf_assert_rc "S3.22 same-name ai-harness-rag conflict with --backup exits 0" 0 "$rc" "$out"
s3c_bak=$(find "${s3c_home}/.pi/agent" -maxdepth 1 -name 'mcp.json.bak.*' | head -n 1)
wf_assert_ne "S3.23 --backup creates mcp.json.bak.*" "" "$s3c_bak"
wf_assert_eq "S3.24 mcp.json backup SHA-256 matches pre-backup file" "$sha_s3c_db_before" "$(pty_sha256 "$s3c_bak")"

s3c_check_rc=0
s3c_check_out=$("$PY_BIN" -B -I -c '
import json, sys
p, rag_py, rag_db = sys.argv[1:4]
with open(p, "r", encoding="utf-8") as f:
    d = json.load(f)
assert d.get("customTop") is True, d
srv = d["mcpServers"]
assert srv["keep-user-mcp"] == {"command": "node", "args": ["user.js"]}, srv
assert srv["ai-harness-rag"] == {"command": "python3", "args": [rag_py, "--db", rag_db]}, srv
print("ok")
' "$s3c_pi_mcp" "${s3_rag_root}/setup/rag-lib/rag_mcp.py" "$s3c_new_db" 2>&1) || s3c_check_rc=$?
wf_assert_rc "S3.25 updated ~/.pi/agent/mcp.json replaces ai-harness-rag and keeps user server" 0 "$s3c_check_rc" "$s3c_check_out"
wf_assert_eq "S3.26 --backup install writes roles.conf" "present" "$([ -f "$s3c_cfg" ] && echo present || echo absent)"

# =============================================================================
# Scenario: --status displays pi skills, model config, and MCP state + old roles.conf compat
# =============================================================================
rc=0
st_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$s3_home" --config "$s3_cfg" 2>&1) || rc=$?
wf_assert_rc "S4.1 --status on pi + link install exits 0" 0 "$rc" "$st_out"
wf_assert_contains "S4.2 --status shows agents: pi" "$st_out" '^agents: pi$'
wf_assert_contains "S4.3 --status shows pi_family: openai" "$st_out" '^pi_family: openai$'
wf_assert_contains "S4.4 --status shows pi_tier_high" "$st_out" '^pi_tier_high: custom-link/high$'
wf_assert_contains "S4.5 --status shows pi/teamwork-workflow: ok" "$st_out" 'pi/teamwork-workflow:[[:space:]]*ok'
wf_assert_contains "S4.6 --status shows pi RAG mcp=unchanged" "$st_out" 'pi: mode=mcp, mcp=unchanged'
wf_assert_contains "S4.7 --status shows pi AC ac-mcp=unchanged" "$st_out" 'pi: ac-mcp=unchanged'
wf_assert_contains "S4.8 --status shows pi_mcp_adapter status" "$st_out" '^pi_mcp_adapter:'

# Backward compatibility: legacy roles.conf without pi_* keys validates and works with --status
s4_legacy_home="${SANDBOX}/s4-legacy-home"
s4_legacy_cfg="${SANDBOX}/s4-legacy.conf"
mkdir -p "$s4_legacy_home"
wf_cfg_write "$s4_legacy_cfg" "$REPO_ROOT" "pi" "pi" "pi" "pi" "teamwork-workflow"
rc=0
wf_cfg_validate "$s4_legacy_cfg" >/dev/null 2>&1 || rc=$?
wf_assert_rc "S4.9 legacy roles.conf without pi_* keys passes wf_cfg_validate" 0 "$rc"
rc=0
st_leg=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$s4_legacy_home" --config "$s4_legacy_cfg" 2>&1) || rc=$?
wf_assert_rc "S4.10 --status works on legacy roles.conf without pi_* keys" 0 "$rc" "$st_leg"
wf_assert_contains "S4.11 --status defaults pi_family display for legacy roles.conf" "$st_leg" '^pi_family: claude \(default\)$'

# =============================================================================
# Scenario: --project-dir --copy installs self-contained pi runtime and relative symlinks
# =============================================================================
s5_proj="${SANDBOX}/s5-project"
mkdir -p "$s5_proj"
git -C "$s5_proj" init -q

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --project-dir "$s5_proj" --copy \
  --agents pi --pi-family openai --pi-tier-fast "proj-prov/fast:1" 2>&1) || rc=$?
wf_assert_rc "S5.1 --project-dir --copy with pi exits 0" 0 "$rc" "$out"
wf_assert_eq "S5.2 copied agents.d/pi.sh exists" "present" "$([ -f "${s5_proj}/.workflow/agents.d/pi.sh" ] && echo present || echo absent)"
wf_assert_eq "S5.3 project roles.conf exists" "present" "$([ -f "${s5_proj}/.workflow/roles.conf" ] && echo present || echo absent)"
wf_assert_eq "S5.4 project roles.conf isolation=host-subtask" "host-subtask" "$(wf_cfg_get "${s5_proj}/.workflow/roles.conf" isolation)"
wf_assert_eq "S5.5 project roles.conf pi_family=openai" "openai" "$(wf_cfg_get "${s5_proj}/.workflow/roles.conf" pi_family)"
wf_assert_eq "S5.6 project roles.conf pi_tier_fast" "proj-prov/fast:1" "$(wf_cfg_get "${s5_proj}/.workflow/roles.conf" pi_tier_fast)"
_assert_link_points_to "S5.7 project pi relative symlink" "${s5_proj}/.pi/agent/skills/teamwork-workflow" "../../../.workflow/teamwork-workflow/skill"

rc=0
st_proj=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --project-dir "$s5_proj" 2>&1) || rc=$?
wf_assert_rc "S5.8 --status --project-dir exits 0" 0 "$rc" "$st_proj"
wf_assert_contains "S5.9 --status --project-dir shows pi/teamwork-workflow ok" "$st_proj" 'pi/teamwork-workflow:[[:space:]]*ok'

# Post-install dry-run from copied project runtime (default host-subtask & external-cli override)
s5_prompt="${SANDBOX}/s5-prompt.txt"
printf 'Review project read-only.\n' > "$s5_prompt"
rc=0
proj_dry=$(env -i PATH="$PATH" HOME="$s3_home" \
  /bin/bash "${s5_proj}/.workflow/lib/wf-dispatch.sh" --role planner --tier fast \
  --config "${s5_proj}/.workflow/roles.conf" --workdir "$s5_proj" \
  --prompt-file "$s5_prompt" --output "${SANDBOX}/s5-out.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "S5.10 copied project wf-dispatch.sh --dry-run (host-subtask) exits 0" 0 "$rc" "$proj_dry"
wf_assert_contains "S5.11 copied project wf-dispatch.sh uses host-subtask" "$proj_dry" '\[DRY-RUN\] isolation: host-subtask'

rc=0
proj_ext_dry=$(env -i PATH="$PATH" HOME="$s3_home" \
  /bin/bash "${s5_proj}/.workflow/lib/wf-dispatch.sh" --role planner --tier fast --isolation external-cli \
  --config "${s5_proj}/.workflow/roles.conf" --workdir "$s5_proj" \
  --prompt-file "$s5_prompt" --output "${SANDBOX}/s5-ext-out.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "S5.12 copied project wf-dispatch.sh --isolation external-cli --dry-run exits 0" 0 "$rc" "$proj_ext_dry"
wf_assert_contains "S5.13 copied project wf-dispatch.sh restores --model proj-prov/fast:1" "$proj_ext_dry" '[[:space:]]--model proj-prov/fast:1([[:space:]]|$)'

rc=0
proj_un_out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --project-dir "$s5_proj" --yes --purge-config 2>&1) || rc=$?
wf_assert_rc "S5.14 uninstall --project-dir --yes --purge-config exits 0" 0 "$rc" "$proj_un_out"
wf_assert_eq "S5.15 project .pi directory cleaned after uninstall" "absent" "$([ -e "${s5_proj}/.pi" ] && echo present || echo absent)"
wf_assert_eq "S5.16 project roles.conf removed" "absent" "$([ -e "${s5_proj}/.workflow/roles.conf" ] && echo present || echo absent)"

# =============================================================================
# Scenario: Post-install fresh-env wf-dispatch.sh --dry-run restores installed --model argv
# =============================================================================
s6_git="${SANDBOX}/s6-git"
mkdir -p "$s6_git"
git -C "$s6_git" init -q
s6_prompt="${SANDBOX}/s6-prompt.txt"
printf 'Inspect architecture strictly read-only.\n' > "$s6_prompt"

# Using s3_cfg (pi_family=openai, pi_tier_high=custom-link/high, pi_tier_fast unset -> openai/gpt-5-mini)
rc=0
dry_high=$(env -i PATH="$PATH" HOME="$s3_home" \
  /bin/bash "$DISPATCH_SH" --role planner --tier high --config "$s3_cfg" \
  --workdir "$s6_git" --prompt-file "$s6_prompt" --output "${SANDBOX}/s6-high.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "S6.1 fresh env dispatch --tier high --dry-run exits 0" 0 "$rc" "$dry_high"
wf_assert_contains "S6.2 dispatch restores installed pi_tier_high into --model argv" "$dry_high" 'pi -p --no-session --tools read\\?,grep\\?,find\\?,ls --model custom-link/high'

rc=0
dry_fast=$(env -i PATH="$PATH" HOME="$s3_home" \
  /bin/bash "$DISPATCH_SH" --role auditor --tier fast --config "$s3_cfg" \
  --workdir "$s6_git" --prompt-file "$s6_prompt" --output "${SANDBOX}/s6-fast.md" --dry-run 2>&1) || rc=$?
wf_assert_rc "S6.3 fresh env dispatch --tier fast --dry-run exits 0" 0 "$rc" "$dry_fast"
wf_assert_contains "S6.4 dispatch restores installed pi_family=openai fast model" "$dry_fast" 'pi -p --no-session --tools read\\?,grep\\?,find\\?,ls --model openai/gpt-5-mini'

# =============================================================================
# Scenario: Uninstall cleans pi symlinks & workflow MCP entries while preserving user files
# =============================================================================
# 7a: Clean home with NO user files -> zero residue after uninstall --yes --purge-config
s7a_home="${SANDBOX}/s7a-clean-uninstall"
s7a_cfg="${s7a_home}/.config/workflow/roles.conf"
s7a_rag_db="${s7a_home}/rag.sqlite"
mkdir -p "$s7a_home"
printf 'sqlite\n' > "$s7a_rag_db"
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents pi --pi-family openai \
  --with-rag "$s3_rag_root" --rag-db "$s7a_rag_db" \
  --ac-root "$s3_ac_root" --ac-python "$s3_ac_py" \
  --home "$s7a_home" --config "$s7a_cfg" 2>&1) || rc=$?
wf_assert_rc "S7.1 clean pi+RAG+AC install exits 0" 0 "$rc" "$out"

# Preview mode leaves files intact
rc=0
prev_out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --home "$s7a_home" --config "$s7a_cfg" --purge-config 2>&1) || rc=$?
wf_assert_rc "S7.2 uninstall preview exits 0" 0 "$rc" "$prev_out"
wf_assert_contains "S7.3 uninstall preview mentions pi/teamwork-workflow" "$prev_out" '\[DRY-RUN\] remove symlink pi/teamwork-workflow'
wf_assert_contains "S7.4 uninstall preview mentions ai-harness-rag" "$prev_out" '\[DRY-RUN\] remove mcp entry \(pi/ai-harness-rag\)'
wf_assert_contains "S7.5 uninstall preview mentions agent-context" "$prev_out" '\[DRY-RUN\] remove mcp entry \(pi/agent-context\)'
wf_assert_eq "S7.6 preview preserves mcp.json" "present" "$([ -f "${s7a_home}/.pi/agent/mcp.json" ] && echo present || echo absent)"

# Execute uninstall --yes --purge-config -> zero residue under ~/.pi and roles.conf gone
rc=0
un_out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --purge-config --home "$s7a_home" --config "$s7a_cfg" 2>&1) || rc=$?
wf_assert_rc "S7.7 uninstall --yes --purge-config exits 0" 0 "$rc" "$un_out"
wf_assert_eq "S7.8 ~/.pi directory cleanly removed when empty" "absent" "$([ -e "${s7a_home}/.pi" ] && echo present || echo absent)"
wf_assert_eq "S7.9 roles.conf removed" "absent" "$([ -e "$s7a_cfg" ] && echo present || echo absent)"

# 7b: Home WITH user files (settings.json, custom skill, other MCP server, customized MCP entry)
s7b_home="${SANDBOX}/s7b-preserve-user"
s7b_cfg="${s7b_home}/.config/workflow/roles.conf"
s7b_rag_db="${s7b_home}/rag.sqlite"
s7b_pi_mcp="${s7b_home}/.pi/agent/mcp.json"
mkdir -p "${s7b_home}/.pi/agent/skills/my-user-skill"
printf 'sqlite\n' > "$s7b_rag_db"
printf '{"theme":"dark"}\n' > "${s7b_home}/.pi/agent/settings.json"
printf '# my skill\n' > "${s7b_home}/.pi/agent/skills/my-user-skill/SKILL.md"
printf '{\n  "customProp": "keep",\n  "mcpServers": {\n    "keep-server": {"command": "npx", "args": ["my-mcp"]}\n  }\n}\n' > "$s7b_pi_mcp"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents pi --pi-family gemini \
  --with-rag "$s3_rag_root" --rag-db "$s7b_rag_db" \
  --ac-root "$s3_ac_root" --ac-python "$s3_ac_py" \
  --home "$s7b_home" --config "$s7b_cfg" 2>&1) || rc=$?
wf_assert_rc "S7.10 install into user-populated ~/.pi exits 0" 0 "$rc" "$out"

# User manually customizes agent-context entry -> uninstall must NOT delete customized entry
"$PY_BIN" -B -I -c '
import json, sys
p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    d = json.load(f)
d["mcpServers"]["agent-context"]["args"] = ["--custom-user-override"]
with open(p, "w", encoding="utf-8") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
' "$s7b_pi_mcp"

rc=0
un_out=$(WORKFLOW_LANG=en "$UNINSTALL_SH" --yes --purge-config --home "$s7b_home" --config "$s7b_cfg" 2>&1) || rc=$?
wf_assert_rc "S7.11 uninstall with user files & custom MCP exits 0" 0 "$rc" "$un_out"
wf_assert_eq "S7.12 user settings.json preserved" '{"theme":"dark"}' "$(cat "${s7b_home}/.pi/agent/settings.json")"
wf_assert_eq "S7.13 user custom skill preserved" "# my skill" "$(cat "${s7b_home}/.pi/agent/skills/my-user-skill/SKILL.md")"
wf_assert_eq "S7.14 workflow teamwork-workflow symlink removed" "absent" "$([ -e "${s7b_home}/.pi/agent/skills/teamwork-workflow" ] || [ -L "${s7b_home}/.pi/agent/skills/teamwork-workflow" ] && echo present || echo absent)"
wf_assert_contains "S7.15 customized agent-context preserved notice" "$un_out" '\[KEEP\] mcp \(pi/agent-context\)'

mcp_post_rc=0
mcp_post_out=$("$PY_BIN" -B -I -c '
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    d = json.load(f)
assert d.get("customProp") == "keep", d
srv = d["mcpServers"]
assert "ai-harness-rag" not in srv, srv
assert srv["keep-server"] == {"command": "npx", "args": ["my-mcp"]}, srv
assert srv["agent-context"]["args"] == ["--custom-user-override"], srv
print("ok")
' "$s7b_pi_mcp" 2>&1) || mcp_post_rc=$?
wf_assert_rc "S7.16 mcp.json removed only matched ai-harness-rag and kept keep-server + customized agent-context" 0 "$mcp_post_rc" "$mcp_post_out"

# =============================================================================
# Scenario: Real $HOME untouched
# =============================================================================
REAL_HOME_AFTER=$(_snapshot_real_home_pi "$REAL_HOME_ORIG")
wf_assert_eq "S8.1 real HOME untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

wf_test_summary 108
