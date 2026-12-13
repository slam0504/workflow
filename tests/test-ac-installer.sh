#!/usr/bin/env bash
# Automated test suite for D2/D3 install.sh agent-context MCP wiring & --status index freshness (Bash 3.2 compatible)
# No heredocs/herestrings; uses --home isolation and local git repos only (no network).
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
INSTALL_SH="${REPO_ROOT}/install.sh"
UNINSTALL_SH="${REPO_ROOT}/uninstall.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"
SELF_TEST="${SCRIPT_DIR}/test-ac-installer.sh"

# Capture real $HOME snapshot before wf_test_init_home overrides HOME
REAL_HOME_ORIG="${HOME:-}"
_snapshot_tree() {
  local base="$1"
  local entry
  if [ -z "$base" ] || [ ! -e "$base" ]; then
    printf 'absent\n'
    return 0
  fi
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    if [ -L "$entry" ]; then
      printf 'L|%s|%s\n' "$entry" "$(readlink "$entry" 2>/dev/null || true)"
    elif [ -d "$entry" ]; then
      printf 'D|%s\n' "$entry"
    elif [ -f "$entry" ]; then
      printf 'F|%s|%s\n' "$entry" "$(cksum < "$entry" 2>/dev/null | awk '{print $1 ":" $2}')"
    else
      printf 'O|%s\n' "$entry"
    fi
  done < <(find "$base" 2>/dev/null | LC_ALL=C sort)
}

_snapshot_real_home_mcp() {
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
    ".codex/config.toml"; do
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
REAL_HOME_BEFORE=$(_snapshot_real_home_mcp "$REAL_HOME_ORIG")

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

PY_BIN=$(wf_test_python)

_py_eval() {
  "$PY_BIN" -B -I -c "$1" "${@:2}"
}

_sha256_file() {
  _py_eval 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$1"
}

_make_fake_rag_harness() {
  local root="$1"
  mkdir -p "${root}/setup/rag-lib/teamwork"
  printf '# fake rag_mcp\n' > "${root}/setup/rag-lib/rag_mcp.py"
  printf '# fake tw_adapter\n' > "${root}/setup/rag-lib/teamwork/tw_adapter.py"
}

_make_local_rag_git_repo() {
  local repo_dir="$1"
  mkdir -p "$repo_dir"
  git -C "$repo_dir" init -q
  git -C "$repo_dir" config user.email "test@example.com"
  git -C "$repo_dir" config user.name "Workflow Test"
  _make_fake_rag_harness "$repo_dir"
  git -C "$repo_dir" add -A
  git -C "$repo_dir" commit -q -m "init"
}

_make_mock_ac_runtime() {
  local root="$1"
  local py="$2"
  local mode="${3:-clean}"
  local log_file="${4:-}"
  local custom_json="${5:-}"
  mkdir -p "${root}/src/agent_context" "${root}/config" "$(dirname "$py")"
  printf '# stub package\n' > "${root}/src/agent_context/__init__.py"
  if [ "$mode" = "json" ]; then
    printf '%s\n' "$custom_json" > "${py}.json"
  fi
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    'set -euo pipefail' \
    "mode=\"${mode}\"" \
    "log_file=\"${log_file}\"" \
    'if [ -n "$log_file" ]; then' \
    '  printf "PYTHONPATH=%s|ARGS=%s\n" "${PYTHONPATH:-}" "$*" >> "$log_file"' \
    'fi' \
    'case "$*" in' \
    '  *" doctor "*) ;;' \
    '  *) printf "forbidden subcommand: %s\n" "$*" >&2; exit 99 ;;' \
    'esac' \
    'case "$mode" in' \
    '  clean)' \
    '    printf '\''{"state":"clean","db_state":"ok","exit_code":0}\n'\''' \
    '    exit 0 ;;' \
    '  stale)' \
    '    printf '\''{"state":"stale","db_state":"ok","exit_code":0}\n'\''' \
    '    exit 0 ;;' \
    '  unavailable)' \
    '    printf '\''{"state":"unavailable","db_state":"missing","exit_code":1}\n'\''' \
    '    exit 1 ;;' \
    '  fail)' \
    '    printf '\''Error: simulated doctor failure\n'\'' >&2' \
    '    exit 2 ;;' \
    '  sleep)' \
    '    sleep 3' \
    '    printf '\''{"state":"clean"}\n'\''' \
    '    exit 0 ;;' \
    '  json)' \
    '    cat "${0}.json"' \
    '    exit 0 ;;' \
    'esac' \
    > "$py"
  chmod +x "$py"
}

# =============================================================================
# 0. Sanity: no heredoc/herestring, bash -n
# =============================================================================
if grep -nE '<''<' "$SELF_TEST" >/dev/null 2>&1; then
  wf_test_fail "T0.1 tests/test-ac-installer.sh contains no here-doc/here-string" "found here-doc"
else
  wf_test_pass "T0.1 tests/test-ac-installer.sh contains no here-doc/here-string"
fi

rc=0
/bin/bash -n "$INSTALL_SH" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T0.2 install.sh passes bash -n" 0 "$rc"

# =============================================================================
# 1. --ac-root + --ac-python without --with-rag registers all 3 agents
# =============================================================================
c1_dir="${WF_TEST_TMP}/stage-d-m3-t1"
c1_home="${c1_dir}/home"
c1_cfg="${c1_dir}/roles.conf"
c1_ac_root="${c1_dir}/ac-repo"
c1_ac_py="${c1_dir}/ac-venv/bin/python"
c1_ac_cfg="${c1_dir}/ac-cfg-dir"
c1_ac_local="${c1_dir}/ac-local/config.toml"
mkdir -p "$c1_home" "$c1_ac_cfg" "$(dirname "$c1_ac_local")"
_make_mock_ac_runtime "$c1_ac_root" "$c1_ac_py" "clean"
printf 'enabled = true\n' > "$c1_ac_local"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy,claude,codex \
  --ac-root "$c1_ac_root" --ac-python "$c1_ac_py" \
  --ac-config-dir "$c1_ac_cfg" --ac-local-config "$c1_ac_local" \
  --home "$c1_home" --config "$c1_cfg" 2>&1) || rc=$?
wf_assert_rc "T1.1 --ac-root + --ac-python (no --with-rag) exits 0" 0 "$rc" "$out"

agy_json="${c1_home}/.gemini/config/mcp_config.json"
claude_json="${c1_home}/.claude.json"
codex_toml="${c1_home}/.codex/config.toml"

wf_assert_eq "T1.2 agy mcp_config.json created" "1" "$([ -f "$agy_json" ] && echo 1 || echo 0)"
wf_assert_eq "T1.3 claude .claude.json created" "1" "$([ -f "$claude_json" ] && echo 1 || echo 0)"
wf_assert_eq "T1.4 codex config.toml created" "1" "$([ -f "$codex_toml" ] && echo 1 || echo 0)"
wf_assert_eq "T1.5 roles.conf rag_harness_root unset" "unset" "$(wf_cfg_get "$c1_cfg" rag_harness_root 2>/dev/null || echo unset)"

rc=0
py_ok=$(_py_eval 'import json, sys
exp = {
    "command": sys.argv[2],
    "args": ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[3], "--local-config", sys.argv[4]],
    "env": {"PYTHONPATH": sys.argv[5] + "/src"},
}
for p in (sys.argv[1], sys.argv[6]):
    raw = open(p, encoding="utf-8").read()
    assert "--trust-process-cwd-for" not in raw, p
    d = json.loads(raw)
    assert d["mcpServers"]["agent-context"] == exp, (p, d)
print("ok")' "$agy_json" "$c1_ac_py" "$c1_ac_cfg" "$c1_ac_local" "$c1_ac_root" "$claude_json" 2>&1) || rc=$?
wf_assert_rc "T1.6 agy and claude JSON entries exact without --trust-process-cwd-for" 0 "$rc" "$py_ok"

codex_txt=$(cat "$codex_toml")
wf_assert_contains "T1.7 codex TOML has [mcp_servers.agent-context]" "$codex_txt" '^\[mcp_servers\.agent-context\]$'
wf_assert_contains "T1.8 codex TOML has ac_python command" "$codex_txt" "command = \"${c1_ac_py}\""
wf_assert_contains "T1.9 codex TOML has PYTHONPATH" "$codex_txt" "PYTHONPATH = \"${c1_ac_root}/src\""
wf_assert_not_contains "T1.10 codex TOML forbids --trust-process-cwd-for" "$codex_txt" '[-]-trust-process-cwd-for'

# =============================================================================
# 2. --dry-run zero writes
# =============================================================================
c2_dir="${WF_TEST_TMP}/stage-d-m3-t2"
c2_home="${c2_dir}/home"
c2_cfg="${c2_dir}/roles.conf"
mkdir -p "$c2_home"
snap_before=$(_snapshot_tree "$c2_dir")

rc=0
dry_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents agy,claude,codex \
  --ac-root "$c1_ac_root" --ac-python "$c1_ac_py" \
  --home "$c2_home" --config "$c2_cfg" 2>&1) || rc=$?
snap_after=$(_snapshot_tree "$c2_dir")

wf_assert_rc "T2.1 --dry-run exits 0" 0 "$rc" "$dry_out"
wf_assert_eq "T2.2 --dry-run writes zero files" "$snap_before" "$snap_after"
wf_assert_contains "T2.3 --dry-run previews agy ac-mcp created" "$dry_out" '\[DRY-RUN\] ac-mcp \(agy\): created'
wf_assert_contains "T2.4 --dry-run previews claude ac-mcp created" "$dry_out" '\[DRY-RUN\] ac-mcp \(claude\): created'
wf_assert_contains "T2.5 --dry-run previews codex ac-mcp created" "$dry_out" '\[DRY-RUN\] ac-mcp \(codex\): created'

# =============================================================================
# 3. Idempotent rerun (SHA-256 unchanged)
# =============================================================================
sha_agy_1=$(_sha256_file "$agy_json")
sha_claude_1=$(_sha256_file "$claude_json")
sha_codex_1=$(_sha256_file "$codex_toml")
sha_cfg_1=$(_sha256_file "$c1_cfg")

rc=0
rerun_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy,claude,codex \
  --ac-root "$c1_ac_root" --ac-python "$c1_ac_py" \
  --ac-config-dir "$c1_ac_cfg" --ac-local-config "$c1_ac_local" \
  --home "$c1_home" --config "$c1_cfg" 2>&1) || rc=$?
wf_assert_rc "T3.1 idempotent rerun exits 0" 0 "$rc" "$rerun_out"
wf_assert_contains "T3.2 idempotent agy unchanged" "$rerun_out" '\[OK\] \(unchanged\) ac-mcp \(agy\):'
wf_assert_contains "T3.3 idempotent claude unchanged" "$rerun_out" '\[OK\] \(unchanged\) ac-mcp \(claude\):'
wf_assert_contains "T3.4 idempotent codex unchanged" "$rerun_out" '\[OK\] \(unchanged\) ac-mcp \(codex\):'
wf_assert_eq "T3.5 agy SHA-256 unchanged" "$sha_agy_1" "$(_sha256_file "$agy_json")"
wf_assert_eq "T3.6 claude SHA-256 unchanged" "$sha_claude_1" "$(_sha256_file "$claude_json")"
wf_assert_eq "T3.7 codex SHA-256 unchanged" "$sha_codex_1" "$(_sha256_file "$codex_toml")"
wf_assert_eq "T3.8 roles.conf SHA-256 unchanged" "$sha_cfg_1" "$(_sha256_file "$c1_cfg")"

# =============================================================================
# 4. --backup creates backup and preserves other entries
# =============================================================================
c4_dir="${WF_TEST_TMP}/stage-d-m3-t4"
c4_home="${c4_dir}/home"
c4_cfg="${c4_dir}/roles.conf"
mkdir -p "${c4_home}/.codex"
printf '{\n  "numStartups": 5,\n  "mcpServers": {\n    "keep-srv": {"command": "node", "args": ["k.js"]}\n  }\n}\n' > "${c4_home}/.claude.json"
printf '# keep comment\n[mcp_servers.keep-toml]\ncommand = "echo"\nargs = ["ok"]\n' > "${c4_home}/.codex/config.toml"
c4_claude_orig_sha=$(_sha256_file "${c4_home}/.claude.json")
c4_codex_orig_sha=$(_sha256_file "${c4_home}/.codex/config.toml")

rc=0
bak_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents claude,codex \
  --ac-root "$c1_ac_root" --ac-python "$c1_ac_py" \
  --home "$c4_home" --config "$c4_cfg" 2>&1) || rc=$?
wf_assert_rc "T4.1 --backup install exits 0" 0 "$rc" "$bak_out"

c4_claude_bak=$(find "$c4_home" -maxdepth 1 -name '.claude.json.bak.*' | head -n 1)
c4_codex_bak=$(find "${c4_home}/.codex" -maxdepth 1 -name 'config.toml.bak.*' | head -n 1)
wf_assert_ne "T4.2 .claude.json backup created" "" "$c4_claude_bak"
wf_assert_ne "T4.3 config.toml backup created" "" "$c4_codex_bak"
wf_assert_eq "T4.4 .claude.json backup SHA-256 matches original" "$c4_claude_orig_sha" "$(_sha256_file "$c4_claude_bak")"
wf_assert_eq "T4.5 config.toml backup SHA-256 matches original" "$c4_codex_orig_sha" "$(_sha256_file "$c4_codex_bak")"

rc=0
py_ok=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["numStartups"] == 5
assert d["mcpServers"]["keep-srv"] == {"command": "node", "args": ["k.js"]}
assert d["mcpServers"]["agent-context"]["command"] == sys.argv[2]
print("ok")' "${c4_home}/.claude.json" "$c1_ac_py" 2>&1) || rc=$?
wf_assert_rc "T4.6 updated .claude.json preserves keep-srv" 0 "$rc" "$py_ok"
wf_assert_contains "T4.7 updated config.toml preserves comment" "$(cat "${c4_home}/.codex/config.toml")" '# keep comment'
wf_assert_contains "T4.8 updated config.toml preserves keep-toml" "$(cat "${c4_home}/.codex/config.toml")" '\[mcp_servers\.keep-toml\]'

# T4b: --backup on existing conflicting agent-context updates to new ac_python & creates backup
c4_ac_py2="${c4_dir}/ac-venv2/bin/python"
_make_mock_ac_runtime "${c4_dir}/ac-repo2" "$c4_ac_py2" "clean"
c4_claude_pre2=$(_sha256_file "${c4_home}/.claude.json")
rc=0
bak_up_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents claude,codex \
  --ac-root "${c4_dir}/ac-repo2" --ac-python "$c4_ac_py2" \
  --home "$c4_home" --config "$c4_cfg" 2>&1) || rc=$?
wf_assert_rc "T4.9 --backup on conflicting agent-context exits 0" 0 "$rc" "$bak_up_out"
c4_bak_cnt=$(find "$c4_home" -maxdepth 1 -name '.claude.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T4.10 --backup created second .claude.json backup" "2" "$c4_bak_cnt"
wf_assert_ne "T4.11 .claude.json updated from previous hash" "$c4_claude_pre2" "$(_sha256_file "${c4_home}/.claude.json")"
rc=0
py_ok=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["mcpServers"]["keep-srv"] == {"command": "node", "args": ["k.js"]}
assert d["mcpServers"]["agent-context"]["command"] == sys.argv[2]
print("ok")' "${c4_home}/.claude.json" "$c4_ac_py2" 2>&1) || rc=$?
wf_assert_rc "T4.12 updated .claude.json keeps keep-srv and updates agent-context" 0 "$rc" "$py_ok"

# =============================================================================
# 5. Coexistence with --with-rag (dual MCP & existing ai-harness-rag preserved)
# =============================================================================
c5_dir="${WF_TEST_TMP}/stage-d-m3-t5"
c5_home="${c5_dir}/home"
c5_cfg="${c5_dir}/roles.conf"
c5_rag_root="${c5_dir}/rag-harness"
c5_rag_db="${c5_dir}/rag-db.sqlite"
c5_ac_root="${c5_dir}/ac-repo"
c5_ac_py="${c5_dir}/ac-venv/bin/python"
c5_doc_log="${c5_dir}/doctor.log"
mkdir -p "$c5_home"
_make_fake_rag_harness "$c5_rag_root"
_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "clean" "$c5_doc_log"

# First install RAG-only
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy,claude,codex \
  --with-rag "$c5_rag_root" --rag-db "$c5_rag_db" \
  --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T5.1 initial RAG-only install exits 0" 0 "$rc" "$out"

# Then add AC with --backup (updates roles.conf & adds agent-context while keeping ai-harness-rag)
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents agy,claude,codex \
  --with-rag "$c5_rag_root" --rag-db "$c5_rag_db" \
  --ac-root "$c5_ac_root" --ac-python "$c5_ac_py" \
  --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T5.2 adding AC alongside RAG exits 0" 0 "$rc" "$out"

# Validate agy and claude specifically
rc=0
py_ok=$(_py_eval 'import json, sys
rag_exp = {"command": "python3", "args": [sys.argv[2] + "/setup/rag-lib/rag_mcp.py", "--db", sys.argv[3]]}
ac_exp = {
    "command": sys.argv[4],
    "args": ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[5] + "/config"],
    "env": {"PYTHONPATH": sys.argv[5] + "/src"},
}
for p in (sys.argv[1], sys.argv[6]):
    d = json.load(open(p, encoding="utf-8"))
    assert d["mcpServers"]["ai-harness-rag"] == rag_exp, (p, d)
    assert d["mcpServers"]["agent-context"] == ac_exp, (p, d)
print("ok")' "${c5_home}/.gemini/config/mcp_config.json" "$c5_rag_root" "$c5_rag_db" "$c5_ac_py" "$c5_ac_root" "${c5_home}/.claude.json" 2>&1) || rc=$?
wf_assert_rc "T5.3 dual MCP coexistence verified in agy and claude JSON" 0 "$rc" "$py_ok"

c5_codex_txt=$(cat "${c5_home}/.codex/config.toml")
wf_assert_contains "T5.4 codex TOML keeps ai-harness-rag" "$c5_codex_txt" '^\[mcp_servers\.ai-harness-rag\]$'
wf_assert_contains "T5.5 codex TOML adds agent-context" "$c5_codex_txt" '^\[mcp_servers\.agent-context\]$'

# T5b: Pre-existing ai-harness-rag in MCP files preserved when AC-only installed without --with-rag
c5b_dir="${WF_TEST_TMP}/stage-d-m3-t5b"
c5b_home="${c5b_dir}/home"
c5b_cfg="${c5b_dir}/roles.conf"
mkdir -p "${c5b_home}/.gemini/config" "${c5b_home}/.codex"
printf '{\n  "mcpServers": {\n    "ai-harness-rag": {"command": "python3", "args": ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/db.sqlite"]}\n  }\n}\n' > "${c5b_home}/.claude.json"
printf '[mcp_servers.ai-harness-rag]\ncommand = "python3"\nargs = ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/db.sqlite"]\n' > "${c5b_home}/.codex/config.toml"
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude,codex \
  --ac-root "$c5_ac_root" --ac-python "$c5_ac_py" \
  --home "$c5b_home" --config "$c5b_cfg" 2>&1) || rc=$?
wf_assert_rc "T5.6 AC-only install with pre-existing ai-harness-rag exits 0" 0 "$rc" "$out"
rc=0
py_ok=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["mcpServers"]["ai-harness-rag"] == {"command": "python3", "args": ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/db.sqlite"]}
assert d["mcpServers"]["agent-context"]["command"] == sys.argv[2]
print("ok")' "${c5b_home}/.claude.json" "$c5_ac_py" 2>&1) || rc=$?
wf_assert_rc "T5.7 AC-only preserves ai-harness-rag in .claude.json" 0 "$rc" "$py_ok"
wf_assert_contains "T5.8 AC-only preserves ai-harness-rag in codex config.toml" "$(cat "${c5b_home}/.codex/config.toml")" '^\[mcp_servers\.ai-harness-rag\]$'
wf_assert_contains "T5.9 AC-only adds agent-context in codex config.toml" "$(cat "${c5b_home}/.codex/config.toml")" '^\[mcp_servers\.agent-context\]$'

# =============================================================================
# 6. --status shows dual MCP status, read-only doctor freshness & degradation
# =============================================================================
snap_c5_before=$(_snapshot_tree "$c5_home")
rc=0
st_clean=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
snap_c5_after=$(_snapshot_tree "$c5_home")

wf_assert_rc "T6.1 --status (dual RAG+AC, clean) exits 0" 0 "$rc" "$st_clean"
wf_assert_eq "T6.2 --status writes zero files in home" "$snap_c5_before" "$snap_c5_after"
wf_assert_contains "T6.3 --status shows RAG claude unchanged" "$st_clean" 'claude: mode=mcp, mcp=unchanged'
wf_assert_contains "T6.4 --status shows AC agy unchanged" "$st_clean" 'agy: ac-mcp=unchanged'
wf_assert_contains "T6.5 --status shows AC claude unchanged" "$st_clean" 'claude: ac-mcp=unchanged'
wf_assert_contains "T6.6 --status shows AC codex unchanged" "$st_clean" 'codex: ac-mcp=unchanged'
wf_assert_contains "T6.7 --status shows index: clean" "$st_clean" 'index: clean'

doc_log_txt=$(cat "$c5_doc_log")
wf_assert_contains "T6.8 doctor invoked with PYTHONPATH=<ac_root>/src" "$doc_log_txt" "PYTHONPATH=${c5_ac_root}/src\\|"
wf_assert_contains "T6.9 doctor invoked with -B -m agent_context.cli doctor --config-dir ... --json" "$doc_log_txt" "ARGS=-B -m agent_context\\.cli doctor --config-dir ${c5_ac_root}/config --json"

# Stale index -> exit 0, shows stale + reconcile/rebuild hint
_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "stale" "$c5_doc_log"
rc=0
st_stale=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.10 --status (stale) exits 0" 0 "$rc" "$st_stale"
wf_assert_contains "T6.11 --status shows index: stale" "$st_stale" 'index: stale'
wf_assert_contains "T6.12 --status stale shows reconcile/rebuild hint" "$st_stale" 'reconcile.*rebuild'

# Unavailable index -> exit 0, shows unavailable + reconcile/rebuild hint
_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "unavailable" "$c5_doc_log"
rc=0
st_unavail=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.13 --status (unavailable) exits 0" 0 "$rc" "$st_unavail"
wf_assert_contains "T6.14 --status shows index: unavailable" "$st_unavail" 'index: unavailable'
wf_assert_contains "T6.15 --status unavailable shows reconcile/rebuild hint" "$st_unavail" 'reconcile.*rebuild'

# Doctor command error (exit 2) -> exit 0, degrades safely + reconcile/rebuild hint
_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "fail" "$c5_doc_log"
rc=0
st_fail=$(WORKFLOW_LANG=zh-TW "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.16 --status (doctor failure) still exits 0" 0 "$rc" "$st_fail"
wf_assert_contains "T6.17 --status (doctor failure) shows unknown" "$st_fail" 'index: unknown'
wf_assert_contains "T6.18 --status (zh-TW failure) shows reconcile/rebuild hint" "$st_fail" 'reconcile.*rebuild'

# Doctor timeout -> exit 0, degrades safely
_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "sleep" "$c5_doc_log"
rc=0
st_to=$(WORKFLOW_LANG=en WORKFLOW_AC_DOCTOR_TIMEOUT=1 "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.19 --status (doctor timeout) still exits 0" 0 "$rc" "$st_to"
wf_assert_contains "T6.20 --status (doctor timeout) shows timeout" "$st_to" 'index: timeout'
wf_assert_contains "T6.21 --status (doctor timeout) shows reconcile/rebuild hint" "$st_to" 'reconcile.*rebuild'

# Real doctor --json regression cases: top-level state="clean" must NOT suppress discovery/suggestions/pending
_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "json" "$c5_doc_log" \
  '{"state":"clean","db_state":"ok","discovery":{"baseline":"present","complete":true,"observed_repos":1,"new":["repo-x"],"vanished":[],"ownership_changed":[],"ambiguous":[],"scan_root_errors":[],"git_errors":[],"identity_error":null,"error":null},"pending":{"full_sync_work":0,"incremental_work":0,"corrupt":0,"processing":0,"requests":0},"suggestions":[],"exit_code":0}'
rc=0
st_disc_new=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.24 --status (clean + discovery.new) exits 0" 0 "$rc" "$st_disc_new"
wf_assert_not_contains "T6.25 --status (clean + discovery.new) does not claim index: clean" "$st_disc_new" 'index: clean'
wf_assert_contains "T6.26 --status (clean + discovery.new) shows stale/needs_reconcile" "$st_disc_new" 'index: (stale|needs_reconcile)'
wf_assert_contains "T6.27 --status (clean + discovery.new) shows reconcile/rebuild hint" "$st_disc_new" 'reconcile.*rebuild'

_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "json" "$c5_doc_log" \
  '{"state":"clean","db_state":"ok","discovery":{"baseline":"present","complete":false,"observed_repos":0,"new":[],"vanished":[],"ownership_changed":[],"ambiguous":[],"scan_root_errors":[],"git_errors":[],"identity_error":null,"error":null},"pending":{"full_sync_work":0,"incremental_work":0,"corrupt":0,"processing":0,"requests":0},"suggestions":[],"exit_code":0}'
rc=0
st_disc_inc=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.28 --status (clean + discovery.complete=false) exits 0" 0 "$rc" "$st_disc_inc"
wf_assert_not_contains "T6.29 --status (clean + discovery.complete=false) does not claim index: clean" "$st_disc_inc" 'index: clean'
wf_assert_contains "T6.30 --status (clean + discovery.complete=false) shows stale/needs_reconcile" "$st_disc_inc" 'index: (stale|needs_reconcile)'
wf_assert_contains "T6.31 --status (clean + discovery.complete=false) shows reconcile/rebuild hint" "$st_disc_inc" 'reconcile.*rebuild'

_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "json" "$c5_doc_log" \
  '{"state":"clean","db_state":"ok","discovery":{"baseline":"present","complete":true,"observed_repos":1,"new":[],"vanished":[],"ownership_changed":[],"ambiguous":[],"scan_root_errors":[],"git_errors":[],"identity_error":null,"error":null},"pending":{"full_sync_work":0,"incremental_work":0,"corrupt":0,"processing":0,"requests":0},"suggestions":["run reconcile"],"exit_code":0}'
rc=0
st_sugg=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.32 --status (clean + suggestions non-empty) exits 0" 0 "$rc" "$st_sugg"
wf_assert_not_contains "T6.33 --status (clean + suggestions non-empty) does not claim index: clean" "$st_sugg" 'index: clean'
wf_assert_contains "T6.34 --status (clean + suggestions non-empty) shows stale/needs_reconcile" "$st_sugg" 'index: (stale|needs_reconcile)'
wf_assert_contains "T6.35 --status (clean + suggestions non-empty) shows reconcile/rebuild hint" "$st_sugg" 'reconcile.*rebuild'

_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "json" "$c5_doc_log" \
  '{"state":"clean","db_state":"ok","discovery":{"baseline":"present","complete":true,"observed_repos":1,"new":[],"vanished":[],"ownership_changed":[],"ambiguous":[],"scan_root_errors":[],"git_errors":[],"identity_error":null,"error":null},"pending":{"full_sync_work":0,"incremental_work":2,"corrupt":0,"processing":0,"requests":0},"suggestions":[],"exit_code":0}'
rc=0
st_pend=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.36 --status (clean + pending.incremental_work>0) exits 0" 0 "$rc" "$st_pend"
wf_assert_not_contains "T6.37 --status (clean + pending.incremental_work>0) does not claim index: clean" "$st_pend" 'index: clean'
wf_assert_contains "T6.38 --status (clean + pending.incremental_work>0) shows stale/needs_reconcile" "$st_pend" 'index: (stale|needs_reconcile)'
wf_assert_contains "T6.39 --status (clean + pending.incremental_work>0) shows reconcile/rebuild hint" "$st_pend" 'reconcile.*rebuild'

_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "json" "$c5_doc_log" \
  '{"state":"clean","db_state":"ok","discovery":{"baseline":"present","complete":true,"observed_repos":1,"new":[],"vanished":[],"ownership_changed":[],"ambiguous":[],"scan_root_errors":[],"git_errors":[],"identity_error":null,"error":null},"pending":{"full_sync_work":0,"incremental_work":0,"corrupt":0,"processing":0,"requests":0,"oldest_created_at":null},"suggestions":[],"exit_code":0}'
rc=0
st_real_clean=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.40 --status (clean + complete discovery + empty suggestions + zero pending) exits 0" 0 "$rc" "$st_real_clean"
wf_assert_contains "T6.41 --status (real clean) shows index: clean" "$st_real_clean" 'index: clean'
wf_assert_not_contains "T6.42 --status (real clean) omits reconcile/rebuild hint" "$st_real_clean" 'needs_reconcile|stale|reconcile|rebuild'

_make_mock_ac_runtime "$c5_ac_root" "$c5_ac_py" "json" "$c5_doc_log" \
  '{"state":"clean","db_state":"ok","discovery":{"baseline":"present","complete":null,"observed_repos":0,"new":[],"vanished":[],"ownership_changed":[],"ambiguous":[],"scan_root_errors":[],"git_errors":[],"identity_error":null,"error":"scan failed"},"pending":{"full_sync_work":0,"incremental_work":0,"corrupt":0,"processing":0,"requests":0},"suggestions":[],"exit_code":0}'
rc=0
st_disc_err=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.43 --status (clean + discovery.error) exits 0" 0 "$rc" "$st_disc_err"
wf_assert_not_contains "T6.44 --status (clean + discovery.error) does not claim index: clean" "$st_disc_err" 'index: clean'
wf_assert_contains "T6.45 --status (clean + discovery.error) shows reconcile/rebuild hint" "$st_disc_err" 'reconcile.*rebuild'

# Non-AC config -> --status output omits AC sections completely
c6_dir="${WF_TEST_TMP}/stage-d-m3-t6-noac"
c6_home="${c6_dir}/home"
c6_cfg="${c6_dir}/roles.conf"
mkdir -p "$c6_home"
"$INSTALL_SH" --non-interactive --agents claude --home "$c6_home" --config "$c6_cfg" >/dev/null 2>&1
rc=0
st_noac=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c6_home" --config "$c6_cfg" 2>&1) || rc=$?
wf_assert_rc "T6.22 --status without ac_root exits 0" 0 "$rc" "$st_noac"
wf_assert_not_contains "T6.23 --status without ac_root omits AC output" "$st_noac" 'agent-context integration|ac-mcp=|index:'

# =============================================================================
# 7. Pre-flight abort on conflict / parse error -> zero writes across all files
# =============================================================================
c7_dir="${WF_TEST_TMP}/stage-d-m3-t7"
c7_home="${c7_dir}/home"
c7_cfg="${c7_dir}/roles.conf"
c7_rag_dest="${c7_dir}/should-not-clone"
c7_rag_repo="${c7_dir}/upstream-rag"
c7_rag_db="${c7_dir}/rag.sqlite"
mkdir -p "$c7_home"
_make_local_rag_git_repo "$c7_rag_repo"

printf '{\n  "mcpServers": {\n    "agent-context": {"command": "/other/python", "args": ["-m", "agent_context.cli", "mcp"], "env": {"PYTHONPATH": "/other/src"}}\n  }\n}\n' > "${c7_home}/.claude.json"
c7_claude_sha=$(_sha256_file "${c7_home}/.claude.json")

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents agy,claude,codex \
  --with-rag "$c7_rag_dest" --rag-db "$c7_rag_db" --rag-repo-url "$c7_rag_repo" \
  --ac-root "$c1_ac_root" --ac-python "$c1_ac_py" \
  --home "$c7_home" --config "$c7_cfg" 2>&1) || rc=$?
wf_assert_rc "T7.1 pre-flight conflict without --backup aborts exit 4" 4 "$rc" "$out"
wf_assert_eq "T7.2 conflicting .claude.json untouched" "$c7_claude_sha" "$(_sha256_file "${c7_home}/.claude.json")"
wf_assert_eq "T7.3 pre-flight prevented agy mcp_config.json" "absent" "$([ -e "${c7_home}/.gemini/config/mcp_config.json" ] && echo present || echo absent)"
wf_assert_eq "T7.4 pre-flight prevented codex config.toml" "absent" "$([ -e "${c7_home}/.codex/config.toml" ] && echo present || echo absent)"
wf_assert_eq "T7.5 pre-flight prevented roles.conf" "absent" "$([ -e "$c7_cfg" ] && echo present || echo absent)"
wf_assert_eq "T7.6 pre-flight prevented skill symlinks" "absent" "$([ -e "${c7_home}/.gemini/config/skills" ] && echo present || echo absent)"
wf_assert_eq "T7.7 pre-flight prevented rag git clone" "absent" "$([ -e "$c7_rag_dest" ] && echo present || echo absent)"

# =============================================================================
# 8. uninstall.sh preserves all agent MCP configs
# =============================================================================
sha_c5_agy=$(_sha256_file "${c5_home}/.gemini/config/mcp_config.json")
sha_c5_claude=$(_sha256_file "${c5_home}/.claude.json")
sha_c5_codex=$(_sha256_file "${c5_home}/.codex/config.toml")

rc=0
un_out=$("$UNINSTALL_SH" --home "$c5_home" --config "$c5_cfg" --yes --purge-config 2>&1) || rc=$?
wf_assert_rc "T8.1 uninstall.sh --yes --purge-config exits 0" 0 "$rc" "$un_out"
wf_assert_eq "T8.2 uninstall removed roles.conf" "absent" "$([ -e "$c5_cfg" ] && echo present || echo absent)"
wf_assert_eq "T8.3 uninstall removed claude skill symlink" "absent" "$([ -e "${c5_home}/.claude/skills/teamwork-workflow" ] && echo present || echo absent)"
wf_assert_eq "T8.4 uninstall preserved agy mcp_config.json SHA-256" "$sha_c5_agy" "$(_sha256_file "${c5_home}/.gemini/config/mcp_config.json")"
wf_assert_eq "T8.5 uninstall preserved claude .claude.json SHA-256" "$sha_c5_claude" "$(_sha256_file "${c5_home}/.claude.json")"
wf_assert_eq "T8.6 uninstall preserved codex config.toml SHA-256" "$sha_c5_codex" "$(_sha256_file "${c5_home}/.codex/config.toml")"

# =============================================================================
# 9. Real $HOME untouched
# =============================================================================
REAL_HOME_AFTER=$(_snapshot_real_home_mcp "$REAL_HOME_ORIG")
wf_assert_eq "T9.1 real HOME untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

wf_test_summary 105
