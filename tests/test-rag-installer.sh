#!/usr/bin/env bash
# Automated test suite for M4 install.sh RAG integration (Bash 3.2 compatible)
# No heredocs/herestrings; uses --home isolation and local git repos only (no network).
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
INSTALL_SH="${REPO_ROOT}/install.sh"
UNINSTALL_SH="${REPO_ROOT}/uninstall.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"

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
# shellcheck source=helpers/pty-run.sh
source "${SCRIPT_DIR}/helpers/pty-run.sh"

wf_test_init_home

# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

_make_fake_harness() {
  local root="$1"
  mkdir -p "${root}/setup/rag-lib/teamwork"
  printf '# fake rag_mcp\n' > "${root}/setup/rag-lib/rag_mcp.py"
  printf '# fake tw_adapter\n' > "${root}/setup/rag-lib/teamwork/tw_adapter.py"
}

_make_local_git_repo() {
  local repo_dir="$1"
  local with_files="${2:-1}"
  mkdir -p "$repo_dir"
  git -C "$repo_dir" init -q
  git -C "$repo_dir" config user.email "test@example.com"
  git -C "$repo_dir" config user.name "Workflow Test"
  if [ "$with_files" -eq 1 ]; then
    _make_fake_harness "$repo_dir"
  else
    printf 'incomplete harness\n' > "${repo_dir}/README.md"
  fi
  git -C "$repo_dir" add -A
  git -C "$repo_dir" commit -q -m "init"
}

PY_BIN=$(wf_test_python)

_py_eval() {
  "$PY_BIN" -B -I -c "$1" "${@:2}"
}

# =============================================================================
# 0. Usage & argument validation errors
# =============================================================================
rc=0
help_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --help 2>&1) || rc=$?
wf_assert_rc "T0a --help exit 0" 0 "$rc" "$help_out"
wf_assert_contains "T0b --help lists --with-rag" "$help_out" "[[:space:]]--with-rag"
wf_assert_contains "T0c --help lists --rag-db" "$help_out" "[[:space:]]--rag-db"
wf_assert_contains "T0d --help lists --rag-repo-url" "$help_out" "[[:space:]]--rag-repo-url"

# --rag-db without --with-rag -> exit 2
c0_dir="${WF_TEST_TMP}/t0-err"
mkdir -p "${c0_dir}/home"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --rag-db "${c0_dir}/db.sqlite" --home "${c0_dir}/home" --config "${c0_dir}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T0e --rag-db without --with-rag returns exit 2" 2 "$rc" "$out"

# --rag-repo-url without --with-rag -> exit 2
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --rag-repo-url "https://example.com/repo.git" --home "${c0_dir}/home" --config "${c0_dir}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T0f --rag-repo-url without --with-rag returns exit 2" 2 "$rc" "$out"

# Invalid --rag-repo-url -> exit 2
fake_h0="${c0_dir}/harness"
_make_fake_harness "$fake_h0"
for bad_url in \
  "-u/tmp/evil" \
  "http://insecure.example.com/repo.git" \
  "ftp://example.com/repo.git" \
  "https://example.com/\$evil.git"; do
  rc=0
  out=$("$INSTALL_SH" --non-interactive --agents claude --with-rag "$fake_h0" --rag-repo-url "$bad_url" --home "${c0_dir}/home" --config "${c0_dir}/roles.conf" 2>&1) || rc=$?
  wf_assert_rc "T0g invalid url (${bad_url}) returns exit 2" 2 "$rc" "$out"
done

# Unsafe paths -> exit 2
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --with-rag '/tmp/bad$dir' --home "${c0_dir}/home" --config "${c0_dir}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T0h unsafe rag_harness_root returns exit 2" 2 "$rc" "$out"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --with-rag "$fake_h0" --rag-db '/tmp/bad"db.sqlite' --home "${c0_dir}/home" --config "${c0_dir}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T0i unsafe rag_db_path returns exit 2" 2 "$rc" "$out"

# Non-empty dir missing harness files -> exit 2 (never overwrite or clone into it)
nonempty_dir="${c0_dir}/nonempty"
mkdir -p "$nonempty_dir"
printf 'keep-me\n' > "${nonempty_dir}/user.txt"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --with-rag "$nonempty_dir" --home "${c0_dir}/home" --config "${c0_dir}/roles.conf" 2>&1) || rc=$?
wf_assert_rc "T0j non-empty missing harness returns exit 2" 2 "$rc" "$out"
wf_assert_eq "T0k non-empty dir file preserved" "keep-me" "$(cat "${nonempty_dir}/user.txt")"
wf_assert_eq "T0l non-empty error writes no config" "absent" "$([ -e "${c0_dir}/roles.conf" ] && echo present || echo absent)"

# =============================================================================
# 1. Non-interactive --with-rag + --rag-db (local fake harness)
# =============================================================================
c1_dir="${WF_TEST_TMP}/t1-noninteractive"
c1_home="${c1_dir}/home"
c1_cfg="${c1_dir}/roles.conf"
c1_harness="${c1_dir}/harness"
c1_db="${c1_dir}/rag/knowledge.sqlite"
mkdir -p "$c1_home"
_make_fake_harness "$c1_harness"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents agy,claude,codex --with-rag "$c1_harness" --rag-db "$c1_db" --home "$c1_home" --config "$c1_cfg" 2>&1) || rc=$?
wf_assert_rc "T1a non-interactive --with-rag + --rag-db exit 0" 0 "$rc" "$out"
wf_assert_eq "T1b roles.conf rag_harness_root" "$c1_harness" "$(wf_cfg_get "$c1_cfg" rag_harness_root)"
wf_assert_eq "T1c roles.conf rag_db_path" "$c1_db" "$(wf_cfg_get "$c1_cfg" rag_db_path)"

agy_json="${c1_home}/.gemini/config/mcp_config.json"
claude_json="${c1_home}/.claude.json"
codex_toml="${c1_home}/.codex/config.toml"
wf_assert_eq "T1d agy json created" "1" "$([ -f "$agy_json" ] && echo 1 || echo 0)"
wf_assert_eq "T1e claude json created" "1" "$([ -f "$claude_json" ] && echo 1 || echo 0)"
wf_assert_eq "T1f codex toml created" "1" "$([ -f "$codex_toml" ] && echo 1 || echo 0)"

rc=0
py_ok=$(_py_eval 'import json, sys
exp = {"command": "python3", "args": [sys.argv[2], "--db", sys.argv[3]]}
for p in (sys.argv[1], sys.argv[4]):
    d = json.load(open(p))
    assert d["mcpServers"]["ai-harness-rag"] == exp, (p, d)
print("ok")' "$agy_json" "${c1_harness}/setup/rag-lib/rag_mcp.py" "$c1_db" "$claude_json" 2>&1) || rc=$?
wf_assert_rc "T1g agy and claude JSON entries valid" 0 "$rc" "$py_ok"
wf_assert_contains "T1h codex TOML has server header" "$(cat "$codex_toml")" '^\[mcp_servers\.ai-harness-rag\]$'
wf_assert_contains "T1i codex TOML has rag_mcp.py" "$(cat "$codex_toml")" "${c1_harness}/setup/rag-lib/rag_mcp.py"
wf_assert_contains "T1j codex TOML has db path" "$(cat "$codex_toml")" "$c1_db"

# CLI mode (--with-rag without --rag-db)
c1_cli_dir="${WF_TEST_TMP}/t1-cli-mode"
c1_cli_home="${c1_cli_dir}/home"
c1_cli_cfg="${c1_cli_dir}/roles.conf"
mkdir -p "$c1_cli_home"
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude,codex --with-rag "$c1_harness" --home "$c1_cli_home" --config "$c1_cli_cfg" 2>&1) || rc=$?
wf_assert_rc "T1k CLI mode (--with-rag only) exit 0" 0 "$rc" "$out"
wf_assert_eq "T1l CLI mode sets rag_harness_root" "$c1_harness" "$(wf_cfg_get "$c1_cli_cfg" rag_harness_root)"
wf_assert_eq "T1m CLI mode leaves rag_db_path unset" "unset" "$(wf_cfg_get "$c1_cli_cfg" rag_db_path 2>/dev/null || echo unset)"
wf_assert_eq "T1n CLI mode does not create .claude.json" "absent" "$([ -e "${c1_cli_home}/.claude.json" ] && echo present || echo absent)"
wf_assert_contains "T1o CLI mode prints CLI fallback notice" "$out" "CLI mode"

# =============================================================================
# 2. Local git repo clone when target missing or empty dir
# =============================================================================
c2_dir="${WF_TEST_TMP}/t2-clone"
c2_repo="${c2_dir}/upstream-harness"
c2_dest="${c2_dir}/cloned-harness"
c2_home="${c2_dir}/home"
c2_cfg="${c2_dir}/roles.conf"
c2_db="${c2_dir}/rag.sqlite"
mkdir -p "$c2_home"
_make_local_git_repo "$c2_repo" 1

rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --with-rag "$c2_dest" --rag-db "$c2_db" --rag-repo-url "$c2_repo" --home "$c2_home" --config "$c2_cfg" 2>&1) || rc=$?
wf_assert_rc "T2a auto git clone from local repo exit 0" 0 "$rc" "$out"
wf_assert_eq "T2b cloned harness passes wf_rag_harness_ok" "0" "$(wf_rag_harness_ok "$c2_dest" && echo 0 || echo 1)"
wf_assert_eq "T2c cloned install wrote roles.conf" "$c2_dest" "$(wf_cfg_get "$c2_cfg" rag_harness_root)"
wf_assert_eq "T2d cloned install wrote .claude.json" "1" "$([ -f "${c2_home}/.claude.json" ] && echo 1 || echo 0)"

# Clone into existing empty directory using file:// URL
c2_empty_dest="${c2_dir}/empty-dest"
c2_home2="${c2_dir}/home2"
c2_cfg2="${c2_dir}/roles2.conf"
mkdir -p "$c2_empty_dest" "$c2_home2"
rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --with-rag "$c2_empty_dest" --rag-db "$c2_db" --rag-repo-url "file://${c2_repo}" --home "$c2_home2" --config "$c2_cfg2" 2>&1) || rc=$?
wf_assert_rc "T2e clone into empty dir via file:// exit 0" 0 "$rc" "$out"
wf_assert_eq "T2f empty dir cloned harness ok" "0" "$(wf_rag_harness_ok "$c2_empty_dest" && echo 0 || echo 1)"

# =============================================================================
# 3. Clone succeeds but repo lacks rag_mcp.py / tw_adapter.py -> abort, no roles.conf
# =============================================================================
c3_dir="${WF_TEST_TMP}/t3-incomplete-clone"
c3_repo="${c3_dir}/bad-upstream"
c3_dest="${c3_dir}/dest-harness"
c3_home="${c3_dir}/home"
c3_cfg="${c3_dir}/roles.conf"
c3_db="${c3_dir}/rag.sqlite"
mkdir -p "$c3_home"
_make_local_git_repo "$c3_repo" 0

rc=0
out=$("$INSTALL_SH" --non-interactive --agents claude --with-rag "$c3_dest" --rag-db "$c3_db" --rag-repo-url "$c3_repo" --home "$c3_home" --config "$c3_cfg" 2>&1) || rc=$?
wf_assert_rc "T3a incomplete cloned repo returns exit 2" 2 "$rc" "$out"
wf_assert_eq "T3b incomplete clone writes no roles.conf" "absent" "$([ -e "$c3_cfg" ] && echo present || echo absent)"
wf_assert_eq "T3c incomplete clone writes no symlinks" "absent" "$([ -e "${c3_home}/.claude/skills" ] && echo present || echo absent)"
wf_assert_eq "T3d incomplete clone writes no .claude.json" "absent" "$([ -e "${c3_home}/.claude.json" ] && echo present || echo absent)"

# =============================================================================
# 4. Interactive mode: N and EOF match non-RAG roles.conf byte-for-byte
# =============================================================================
c4_dir="${WF_TEST_TMP}/t4-interactive-no"
mkdir -p "${c4_dir}/base-home" "${c4_dir}/n-home" "${c4_dir}/eof-home"

rc=0
"$INSTALL_SH" --non-interactive --agents claude --home "${c4_dir}/base-home" --config "${c4_dir}/base.conf" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T4a baseline non-RAG install exit 0" 0 "$rc"

rc=0
printf 'claude\n\n\n\n\n\nN\n' | "$INSTALL_SH" --home "${c4_dir}/n-home" --config "${c4_dir}/n.conf" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T4b interactive N exit 0" 0 "$rc"
wf_assert_eq "T4c interactive N matches baseline roles.conf byte-for-byte" "0" "$(cmp -s "${c4_dir}/base.conf" "${c4_dir}/n.conf" && echo 0 || echo 1)"
wf_assert_eq "T4d interactive N creates no .claude.json" "absent" "$([ -e "${c4_dir}/n-home/.claude.json" ] && echo present || echo absent)"

rc=0
printf 'claude\n\n\n\n\n\n' | "$INSTALL_SH" --home "${c4_dir}/eof-home" --config "${c4_dir}/eof.conf" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T4e interactive EOF exit 0" 0 "$rc"
wf_assert_eq "T4f interactive EOF matches baseline roles.conf byte-for-byte" "0" "$(cmp -s "${c4_dir}/base.conf" "${c4_dir}/eof.conf" && echo 0 || echo 1)"
wf_assert_eq "T4g interactive EOF creates no .claude.json" "absent" "$([ -e "${c4_dir}/eof-home/.claude.json" ] && echo present || echo absent)"

# =============================================================================
# 5. Interactive mode: select y + input root + db
# =============================================================================
c5_dir="${WF_TEST_TMP}/t5-interactive-yes"
c5_home="${c5_dir}/home"
c5_cfg="${c5_dir}/roles.conf"
c5_harness="${c5_dir}/harness"
c5_db="${c5_dir}/db.sqlite"
mkdir -p "$c5_home"
_make_fake_harness "$c5_harness"

t5_answers=$'claude,codex\n\n\n\n\n\n是\n'"${c5_harness}"$'\n'"${c5_db}"$'\n\n'
rc=0
out=$(WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "$c5_home" --answers "$t5_answers" -- \
  "$INSTALL_SH" --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
wf_assert_rc "T5a interactive y + root + db exit 0" 0 "$rc" "$out"
wf_assert_eq "T5b interactive y wrote rag_harness_root" "$c5_harness" "$(wf_cfg_get "$c5_cfg" rag_harness_root)"
wf_assert_eq "T5c interactive y wrote rag_db_path" "$c5_db" "$(wf_cfg_get "$c5_cfg" rag_db_path)"
wf_assert_eq "T5d interactive y created .claude.json" "1" "$([ -f "${c5_home}/.claude.json" ] && echo 1 || echo 0)"
wf_assert_eq "T5e interactive y created .codex/config.toml" "1" "$([ -f "${c5_home}/.codex/config.toml" ] && echo 1 || echo 0)"

# =============================================================================
# 6. --dry-run: exact tree snapshot & hash identical before/after (no clone, no writes)
# =============================================================================
c6_dir="${WF_TEST_TMP}/t6-dry-run"
c6_repo="${c6_dir}/upstream"
c6_work="${c6_dir}/workspace"
c6_home="${c6_work}/home"
c6_cfg="${c6_work}/roles.conf"
c6_dest="${c6_work}/harness"
c6_db="${c6_work}/rag.sqlite"
mkdir -p "$c6_home"
_make_local_git_repo "$c6_repo" 1

snap_before=$(_snapshot_tree "$c6_work")
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents agy,claude,codex --with-rag "$c6_dest" --rag-db "$c6_db" --rag-repo-url "$c6_repo" --home "$c6_home" --config "$c6_cfg" 2>&1) || rc=$?
snap_after=$(_snapshot_tree "$c6_work")

wf_assert_rc "T6a --dry-run exit 0" 0 "$rc" "$out"
wf_assert_eq "T6b --dry-run tree snapshot identical before/after" "$snap_before" "$snap_after"
wf_assert_contains "T6c --dry-run previews git clone" "$out" "\\[DRY-RUN\\] git clone --"
wf_assert_contains "T6d --dry-run previews rag_harness_root" "$out" "rag_harness_root=${c6_dest}"
wf_assert_contains "T6e --dry-run previews rag_db_path" "$out" "rag_db_path=${c6_db}"
wf_assert_contains "T6f --dry-run previews MCP created" "$out" "\\[DRY-RUN\\] mcp \\(claude\\): created"

# Non-RAG dry-run must not emit rag_harness_root
rc=0
nonrag_dry=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents claude --home "$c6_home" --config "$c6_cfg" 2>&1) || rc=$?
wf_assert_rc "T6g non-RAG --dry-run exit 0" 0 "$rc" "$nonrag_dry"
wf_assert_not_contains "T6h non-RAG --dry-run omits rag_harness_root" "$nonrag_dry" "rag_harness_root"

# =============================================================================
# 7. --backup preserves existing MCP backup and other MCP servers
# =============================================================================
c7_dir="${WF_TEST_TMP}/t7-backup"
c7_home="${c7_dir}/home"
c7_cfg="${c7_dir}/roles.conf"
c7_harness="${c7_dir}/harness"
c7_db="${c7_dir}/rag.sqlite"
mkdir -p "${c7_home}/.codex"
_make_fake_harness "$c7_harness"

printf '{\n  "numStartups": 99,\n  "mcpServers": {\n    "keep-server": {"command": "node", "args": ["keep.js"]},\n    "ai-harness-rag": {"command": "python3", "args": ["/old/rag_mcp.py", "--db", "/old/db"]}\n  }\n}\n' > "${c7_home}/.claude.json"
printf '# user comment\n[mcp_servers.keep-toml]\ncommand = "echo"\nargs = ["hi"]\n\n[mcp_servers.ai-harness-rag]\ncommand = "python3"\nargs = ["/old/rag_mcp.py", "--db", "/old/db"]\n' > "${c7_home}/.codex/config.toml"

rc=0
out=$("$INSTALL_SH" --non-interactive --backup --agents claude,codex --with-rag "$c7_harness" --rag-db "$c7_db" --home "$c7_home" --config "$c7_cfg" 2>&1) || rc=$?
wf_assert_rc "T7a --backup install exit 0" 0 "$rc" "$out"

claude_bak=$(find "$c7_home" -maxdepth 1 -name '.claude.json.bak.*' | head -n 1)
codex_bak=$(find "${c7_home}/.codex" -maxdepth 1 -name 'config.toml.bak.*' | head -n 1)
wf_assert_ne "T7b .claude.json backup created" "" "$claude_bak"
wf_assert_ne "T7c config.toml backup created" "" "$codex_bak"

rc=0
py_ok=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1]))
assert d["numStartups"] == 99
assert d["mcpServers"]["keep-server"] == {"command": "node", "args": ["keep.js"]}
assert d["mcpServers"]["ai-harness-rag"] == {"command": "python3", "args": [sys.argv[2], "--db", sys.argv[3]]}
print("ok")' "${c7_home}/.claude.json" "${c7_harness}/setup/rag-lib/rag_mcp.py" "$c7_db" 2>&1) || rc=$?
wf_assert_rc "T7d updated .claude.json keeps other fields and servers" 0 "$rc" "$py_ok"
wf_assert_contains "T7e updated config.toml keeps user comment" "$(cat "${c7_home}/.codex/config.toml")" '# user comment'
wf_assert_contains "T7f updated config.toml keeps other server" "$(cat "${c7_home}/.codex/config.toml")" '\[mcp_servers\.keep-toml\]'

# =============================================================================
# 8. Idempotent second install -> config & MCP unchanged
# =============================================================================
sum_agy_before=$(cksum "${c1_home}/.gemini/config/mcp_config.json" | awk '{print $1 ":" $2}')
sum_claude_before=$(cksum "${c1_home}/.claude.json" | awk '{print $1 ":" $2}')
sum_codex_before=$(cksum "${c1_home}/.codex/config.toml" | awk '{print $1 ":" $2}')

rc=0
out=$("$INSTALL_SH" --non-interactive --agents agy,claude,codex --with-rag "$c1_harness" --rag-db "$c1_db" --home "$c1_home" --config "$c1_cfg" 2>&1) || rc=$?
wf_assert_rc "T8a idempotent second install exit 0" 0 "$rc" "$out"
wf_assert_contains "T8b idempotent config unchanged" "$out" "\\[OK\\] \\(unchanged\\) config"
wf_assert_contains "T8c idempotent agy mcp unchanged" "$out" "\\[OK\\] \\(unchanged\\) mcp \\(agy\\):"
wf_assert_contains "T8d idempotent claude mcp unchanged" "$out" "\\[OK\\] \\(unchanged\\) mcp \\(claude\\):"
wf_assert_contains "T8e idempotent codex mcp unchanged" "$out" "\\[OK\\] \\(unchanged\\) mcp \\(codex\\):"
wf_assert_eq "T8f agy json bytes unchanged" "$sum_agy_before" "$(cksum "${c1_home}/.gemini/config/mcp_config.json" | awk '{print $1 ":" $2}')"
wf_assert_eq "T8g claude json bytes unchanged" "$sum_claude_before" "$(cksum "${c1_home}/.claude.json" | awk '{print $1 ":" $2}')"
wf_assert_eq "T8h codex toml bytes unchanged" "$sum_codex_before" "$(cksum "${c1_home}/.codex/config.toml" | awk '{print $1 ":" $2}')"

# =============================================================================
# 9. --status: shows RAG section when enabled, omits when disabled
# =============================================================================
rc=0
st_rag=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c1_home" --config "$c1_cfg" 2>&1) || rc=$?
wf_assert_rc "T9a --status RAG enabled exit 0" 0 "$rc" "$st_rag"
wf_assert_contains "T9b --status shows RAG integration header" "$st_rag" "RAG integration:"
wf_assert_contains "T9c --status shows rag_harness_root" "$st_rag" "rag_harness_root: ${c1_harness}"
wf_assert_contains "T9d --status shows rag_db_path" "$st_rag" "rag_db_path: ${c1_db}"
wf_assert_contains "T9e --status shows harness: ok" "$st_rag" "harness: ok"
wf_assert_contains "T9f --status shows claude mcp unchanged" "$st_rag" "claude: mode=mcp, mcp=unchanged"
wf_assert_contains "T9g --status shows codex mcp unchanged" "$st_rag" "codex: mode=mcp, mcp=unchanged"

rc=0
st_nonrag=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "${c4_dir}/base-home" --config "${c4_dir}/base.conf" 2>&1) || rc=$?
wf_assert_rc "T9h --status non-RAG exit 0" 0 "$rc" "$st_nonrag"
wf_assert_not_contains "T9i --status non-RAG omits RAG section" "$st_nonrag" "RAG integration|rag_harness_root"

# =============================================================================
# 10. Pre-flight aborts on corrupt existing JSON MCP file (no symlinks/config/clone)
# =============================================================================
c10_dir="${WF_TEST_TMP}/t10-corrupt-json"
c10_home="${c10_dir}/home"
c10_cfg="${c10_dir}/roles.conf"
c10_dest="${c10_dir}/should-not-clone"
c10_db="${c10_dir}/rag.sqlite"
mkdir -p "$c10_home"
printf '{not valid json\n' > "${c10_home}/.claude.json"

rc=0
out=$("$INSTALL_SH" --non-interactive --agents agy,claude,codex --with-rag "$c10_dest" --rag-db "$c10_db" --rag-repo-url "$c2_repo" --home "$c10_home" --config "$c10_cfg" 2>&1) || rc=$?
wf_assert_rc "T10a corrupt JSON pre-flight aborts with exit 2" 2 "$rc" "$out"
wf_assert_eq "T10b corrupt JSON untouched" '{not valid json' "$(cat "${c10_home}/.claude.json")"
wf_assert_eq "T10c pre-flight prevented git clone" "absent" "$([ -e "$c10_dest" ] && echo present || echo absent)"
wf_assert_eq "T10d pre-flight prevented roles.conf write" "absent" "$([ -e "$c10_cfg" ] && echo present || echo absent)"
wf_assert_eq "T10e pre-flight prevented claude skill symlinks" "absent" "$([ -e "${c10_home}/.claude/skills" ] && echo present || echo absent)"
wf_assert_eq "T10f pre-flight prevented agy skill symlinks" "absent" "$([ -e "${c10_home}/.agents/skills" ] && echo present || echo absent)"
wf_assert_eq "T10g pre-flight prevented codex mcp config" "absent" "$([ -e "${c10_home}/.codex/config.toml" ] && echo present || echo absent)"

# =============================================================================
# 11. uninstall.sh --home removes skills/config cleanly and preserves MCP configs (D3)
# =============================================================================
rc=0
out=$("$UNINSTALL_SH" --home "$c1_home" --config "$c1_cfg" --yes --purge-config 2>&1) || rc=$?
wf_assert_rc "T11a uninstall.sh on RAG config exit 0" 0 "$rc" "$out"
wf_assert_eq "T11b uninstall removed roles.conf" "absent" "$([ -e "$c1_cfg" ] && echo present || echo absent)"
wf_assert_eq "T11c uninstall removed claude skill symlink" "absent" "$([ -e "${c1_home}/.claude/skills/teamwork-workflow" ] && echo present || echo absent)"
wf_assert_eq "T11d D3 preserved .claude.json" "$sum_claude_before" "$(cksum "${c1_home}/.claude.json" | awk '{print $1 ":" $2}')"
wf_assert_eq "T11e D3 preserved agy mcp_config.json" "$sum_agy_before" "$(cksum "${c1_home}/.gemini/config/mcp_config.json" | awk '{print $1 ":" $2}')"
wf_assert_eq "T11f D3 preserved codex config.toml" "$sum_codex_before" "$(cksum "${c1_home}/.codex/config.toml" | awk '{print $1 ":" $2}')"

# =============================================================================
# 12. Interactive DB auto-detection, plain-language hint, and spaces in path
# =============================================================================
_extract_and_run_rerun() {
  local err_text="$1"
  _py_eval 'import re, shlex, subprocess, sys
err_text = sys.argv[1]
install_sh = sys.argv[2]
m = re.search(r"(\./install\.sh\s+[^\r\n]+--backup[^\r\n]*)", err_text)
assert m, "missing rerun command in stderr: " + err_text
cmd = m.group(1)
bash_cmd = shlex.quote(install_sh) + cmd[len("./install.sh"):]
res = subprocess.run(["/bin/bash", "-c", bash_cmd], capture_output=True, text=True)
if res.returncode != 0:
    sys.stderr.write(res.stdout + res.stderr)
    sys.exit(res.returncode)
print(cmd)' "$err_text" "$INSTALL_SH"
}

c13_dir="${WF_TEST_TMP}/t13-db-detect"
c13_harness="${c13_dir}/harness"
c13_db="${c13_harness}/.scratch/generic-rag/index.sqlite"
_make_fake_harness "$c13_harness"
mkdir -p "${c13_harness}/.scratch/generic-rag" "${c13_dir}/enter-home" "${c13_dir}/none-home" "${c13_dir}/dash-home"
printf 'fake-sqlite\n' > "$c13_db"

t13a_answers=$'claude\n\n\n\n\n\n是\n'"${c13_harness}"$'\n\n\n'
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "${c13_dir}/enter-home" --answers "$t13a_answers" -- \
  "$INSTALL_SH" --home "${c13_dir}/enter-home" --config "${c13_dir}/enter.conf" 2>&1) || rc=$?
wf_assert_rc "T13a detected DB + Enter exit 0" 0 "$rc" "$out"
wf_assert_contains "T13b detected DB prompt shown" "$out" "rag_db_path \\[.*index\\.sqlite\\]"
wf_assert_eq "T13c detected DB + Enter writes rag_db_path" "$c13_db" "$(wf_cfg_get "${c13_dir}/enter.conf" rag_db_path)"
wf_assert_eq "T13d detected DB + Enter creates .claude.json" "1" "$([ -f "${c13_dir}/enter-home/.claude.json" ] && echo 1 || echo 0)"

t13e_answers=$'claude\n\n\n\n\n\n是\n'"${c13_harness}"$'\nnone\n\n'
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "${c13_dir}/none-home" --answers "$t13e_answers" -- \
  "$INSTALL_SH" --home "${c13_dir}/none-home" --config "${c13_dir}/none.conf" 2>&1) || rc=$?
wf_assert_rc "T13e detected DB + none exit 0" 0 "$rc" "$out"
wf_assert_eq "T13f detected DB + none leaves rag_db_path unset" "unset" "$(wf_cfg_get "${c13_dir}/none.conf" rag_db_path 2>/dev/null || echo unset)"
wf_assert_eq "T13g detected DB + none creates no .claude.json" "absent" "$([ -e "${c13_dir}/none-home/.claude.json" ] && echo present || echo absent)"

t13h_answers=$'claude\n\n\n\n\n\n是\n'"${c13_harness}"$'\n-\n\n'
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "${c13_dir}/dash-home" --answers "$t13h_answers" -- \
  "$INSTALL_SH" --home "${c13_dir}/dash-home" --config "${c13_dir}/dash.conf" 2>&1) || rc=$?
wf_assert_rc "T13h detected DB + dash exit 0" 0 "$rc" "$out"
wf_assert_eq "T13i detected DB + dash leaves rag_db_path unset" "unset" "$(wf_cfg_get "${c13_dir}/dash.conf" rag_db_path 2>/dev/null || echo unset)"
wf_assert_eq "T13j detected DB + dash creates no .claude.json" "absent" "$([ -e "${c13_dir}/dash-home/.claude.json" ] && echo present || echo absent)"

c13_nodbh="${c13_dir}/no-db-harness"
_make_fake_harness "$c13_nodbh"
mkdir -p "${c13_dir}/nodb-home"
t13k_answers=$'claude\n\n\n\n\n\n是\n'"${c13_nodbh}"$'\n\n\n'
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "${c13_dir}/nodb-home" --answers "$t13k_answers" -- \
  "$INSTALL_SH" --home "${c13_dir}/nodb-home" --config "${c13_dir}/nodb.conf" 2>&1) || rc=$?
wf_assert_rc "T13k no DB + Enter exit 0" 0 "$rc" "$out"
wf_assert_contains "T13l no DB shows rag_db_path unset prompt" "$out" "rag_db_path \\[未設定\\]"
wf_assert_eq "T13m no DB + Enter leaves rag_db_path unset" "unset" "$(wf_cfg_get "${c13_dir}/nodb.conf" rag_db_path 2>/dev/null || echo unset)"
wf_assert_eq "T13n no DB + Enter creates no .claude.json" "absent" "$([ -e "${c13_dir}/nodb-home/.claude.json" ] && echo present || echo absent)"
wf_assert_contains "T13o no DB + Enter enters CLI mode" "$out" "CLI mode"

# Space in fake_root ("my harness"): DB auto-detection & --backup rerun command
c13_sp_harness="${c13_dir}/my harness"
c13_sp_db="${c13_sp_harness}/.scratch/generic-rag/index.sqlite"
c13_sp_home="${c13_dir}/space-home"
c13_sp_cfg="${c13_dir}/space.conf"
_make_fake_harness "$c13_sp_harness"
mkdir -p "${c13_sp_harness}/.scratch/generic-rag" "$c13_sp_home"
printf 'fake-sqlite\n' > "$c13_sp_db"

t13p_answers=$'claude\n\n\n\n\n\n是\n'"${c13_sp_harness}"$'\n\n\n'
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "$c13_sp_home" --answers "$t13p_answers" -- \
  "$INSTALL_SH" --home "$c13_sp_home" --config "$c13_sp_cfg" 2>&1) || rc=$?
wf_assert_rc "T13p space in root DB detect + Enter exit 0" 0 "$rc" "$out"
wf_assert_eq "T13q space in root writes rag_harness_root" "$c13_sp_harness" "$(wf_cfg_get "$c13_sp_cfg" rag_harness_root)"
wf_assert_eq "T13r space in root writes rag_db_path" "$c13_sp_db" "$(wf_cfg_get "$c13_sp_cfg" rag_db_path)"
rc=0
py_ok=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1]))
assert d["mcpServers"]["ai-harness-rag"] == {"command": "python3", "args": [sys.argv[2], "--db", sys.argv[3]]}, d
print("ok")' "${c13_sp_home}/.claude.json" "${c13_sp_harness}/setup/rag-lib/rag_mcp.py" "$c13_sp_db" 2>&1) || rc=$?
wf_assert_rc "T13s space in root .claude.json valid" 0 "$rc" "$py_ok"

c13_sp_home2="${c13_dir}/space-rerun-home"
c13_sp_cfg2="${c13_dir}/space-rerun.conf"
mkdir -p "$c13_sp_home2"
printf 'old-space-cfg\n' > "$c13_sp_cfg2"
t13t_answers=$'claude\n\n\n\n\n\n是\n'"${c13_sp_harness}"$'\n\n\nN\n'
rc=0
c13_sp_err_txt=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "$c13_sp_home2" --answers "$t13t_answers" -- \
  "$INSTALL_SH" --home "$c13_sp_home2" --config "$c13_sp_cfg2" 2>&1) || rc=$?
wf_assert_rc "T13t space in root conflict N exit 1" 1 "$rc" "$c13_sp_err_txt"
wf_assert_contains "T13u space in root stderr has quoted --backup rerun cmd" "$c13_sp_err_txt" "my harness.*--backup"
rc=0
rerun_out=$(_extract_and_run_rerun "$c13_sp_err_txt" 2>&1) || rc=$?
wf_assert_rc "T13v space in root rerun cmd executes exit 0" 0 "$rc" "$rerun_out"
wf_assert_eq "T13w space in root rerun cmd sets rag_db_path" "$c13_sp_db" "$(wf_cfg_get "$c13_sp_cfg2" rag_db_path)"

# =============================================================================
# 13. Interactive conflict backup prompt, abort hints, and --backup rerun
# =============================================================================
c14_dir="${WF_TEST_TMP}/t14-conflicts"
c14_home="${c14_dir}/cfg-yes-home"
c14_cfg="${c14_dir}/cfg-yes.conf"
mkdir -p "$c14_home"
printf 'old-roles-conf\n' > "$c14_cfg"

rc=0
out=$(printf 'claude\n\n\n\n\n\ny\n' | WORKFLOW_LANG=en "$INSTALL_SH" --home "$c14_home" --config "$c14_cfg" 2>&1) || rc=$?
wf_assert_rc "T14a roles.conf conflict interactive y exit 0" 0 "$rc" "$out"
wf_assert_contains "T14b conflict backup prompt shown" "$out" "Automatically back up old files"
bak_cfg=$(find "$c14_dir" -maxdepth 1 -name 'cfg-yes.conf.bak.*' | head -n 1)
wf_assert_ne "T14c roles.conf .bak.* created" "" "$bak_cfg"
wf_assert_eq "T14d roles.conf backup preserves old content" "old-roles-conf" "$(cat "$bak_cfg")"
wf_assert_eq "T14e roles.conf updated with new agents" "claude" "$(wf_cfg_get "$c14_cfg" agents)"

# Symlink conflict (regular file in skills dir) + interactive y
c14_sym_home="${c14_dir}/sym-yes-home"
c14_sym_cfg="${c14_dir}/sym-yes.conf"
mkdir -p "${c14_sym_home}/.claude/skills"
printf 'old-skill-file\n' > "${c14_sym_home}/.claude/skills/teamwork-workflow"

rc=0
out=$(printf 'claude\n\n\n\n\n\ny\n' | WORKFLOW_LANG=en "$INSTALL_SH" --home "$c14_sym_home" --config "$c14_sym_cfg" 2>&1) || rc=$?
wf_assert_rc "T14f symlink conflict interactive y exit 0" 0 "$rc" "$out"
bak_sym=$(find "${c14_sym_home}/.claude/skills" -maxdepth 1 -name 'teamwork-workflow.bak.*' | head -n 1)
wf_assert_ne "T14g symlink conflict .bak.* created" "" "$bak_sym"
wf_assert_eq "T14h symlink conflict backup preserves old file" "old-skill-file" "$(cat "$bak_sym")"
wf_assert_eq "T14i symlink conflict replaced with symlink" "1" "$([ -L "${c14_sym_home}/.claude/skills/teamwork-workflow" ] && echo 1 || echo 0)"
wf_assert_eq "T14j symlink conflict points to skill dir" "${REPO_ROOT}/teamwork-workflow/skill" "$(readlink "${c14_sym_home}/.claude/skills/teamwork-workflow")"

# Conflict aborts: N, other string ("maybe"), and EOF -> exit 1, file untouched, stderr --backup hint + R4 rerun
for abort_tag in N maybe eof; do
  sub_dir="${c14_dir}/abort-${abort_tag}"
  sub_home="${sub_dir}/home"
  sub_cfg="${sub_dir}/roles.conf"
  sub_out="${sub_dir}/stdout.log"
  sub_err="${sub_dir}/stderr.log"
  mkdir -p "$sub_home"
  printf 'keep-untouched-%s\n' "$abort_tag" > "$sub_cfg"

  rc=0
  if [ "$abort_tag" = "eof" ]; then
    printf 'claude\n\n\n\n\n\n' | WORKFLOW_LANG=en "$INSTALL_SH" --home "$sub_home" --config "$sub_cfg" > "$sub_out" 2> "$sub_err" || rc=$?
  else
    printf 'claude\n\n\n\n\n\n%s\n' "$abort_tag" | WORKFLOW_LANG=en "$INSTALL_SH" --home "$sub_home" --config "$sub_cfg" > "$sub_out" 2> "$sub_err" || rc=$?
  fi
  sub_err_txt=$(cat "$sub_err")
  wf_assert_rc "T14k conflict abort (${abort_tag}) exit 1" 1 "$rc" "$sub_err_txt"
  wf_assert_eq "T14l conflict abort (${abort_tag}) old file unchanged" "keep-untouched-${abort_tag}" "$(cat "$sub_cfg")"
  wf_assert_eq "T14m conflict abort (${abort_tag}) creates no .bak" "" "$(find "$sub_dir" -maxdepth 1 -name 'roles.conf.bak.*' | head -n 1)"
  wf_assert_contains "T14n conflict abort (${abort_tag}) stderr has --backup hint" "$sub_err_txt" "Hint: Re-run with --backup.*--backup"

  if [ "$abort_tag" = "N" ]; then
    rc=0
    rerun_out=$(_extract_and_run_rerun "$sub_err_txt" 2>&1) || rc=$?
    wf_assert_rc "T14o R4 rerun command from stderr executes exit 0" 0 "$rc" "$rerun_out"
    wf_assert_ne "T14p R4 rerun created .bak.*" "" "$(find "$sub_dir" -maxdepth 1 -name 'roles.conf.bak.*' | head -n 1)"
    wf_assert_eq "T14q R4 rerun wrote new roles.conf" "claude" "$(wf_cfg_get "$sub_cfg" agents)"
    wf_assert_eq "T14r R4 rerun installed skill symlink" "${REPO_ROOT}/teamwork-workflow/skill" "$(readlink "${sub_home}/.claude/skills/teamwork-workflow")"
  fi
done

# Non-interactive conflict -> exit 1 + stderr --backup rerun hint
c14_ni_home="${c14_dir}/ni-home"
c14_ni_cfg="${c14_dir}/ni.conf"
c14_ni_out="${c14_dir}/ni.out"
c14_ni_err="${c14_dir}/ni.err"
mkdir -p "$c14_ni_home"
printf 'ni-old\n' > "$c14_ni_cfg"
rc=0
WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude --home "$c14_ni_home" --config "$c14_ni_cfg" > "$c14_ni_out" 2> "$c14_ni_err" || rc=$?
c14_ni_err_txt=$(cat "$c14_ni_err")
wf_assert_rc "T14s non-interactive conflict exit 1" 1 "$rc" "$c14_ni_err_txt"
wf_assert_eq "T14t non-interactive conflict old file unchanged" "ni-old" "$(cat "$c14_ni_cfg")"
wf_assert_contains "T14u non-interactive conflict stderr has --backup hint" "$c14_ni_err_txt" "Hint: Re-run with --backup.*--backup"

# Interactive --dry-run with conflict: does not prompt, writes nothing, preserves existing behavior
c14_dry_work="${c14_dir}/dry-work"
c14_dry_home="${c14_dry_work}/home"
c14_dry_cfg="${c14_dry_work}/dry.conf"
mkdir -p "$c14_dry_home"
printf 'dry-old\n' > "$c14_dry_cfg"
snap_dry_before=$(_snapshot_tree "$c14_dry_work")

rc=0
out=$(printf 'claude\n\n\n\n\n\nN\n' | WORKFLOW_LANG=en "$INSTALL_SH" --dry-run --home "$c14_dry_home" --config "$c14_dry_cfg" 2>&1) || rc=$?
snap_dry_after=$(_snapshot_tree "$c14_dry_work")
wf_assert_rc "T14v interactive --dry-run conflict (no --backup) exit 1" 1 "$rc" "$out"
wf_assert_not_contains "T14w interactive --dry-run conflict does not prompt backup" "$out" "Automatically back up old files"
wf_assert_eq "T14x interactive --dry-run conflict writes nothing" "$snap_dry_before" "$snap_dry_after"

rc=0
out=$(printf 'claude\n\n\n\n\n\nN\n' | WORKFLOW_LANG=en "$INSTALL_SH" --dry-run --backup --home "$c14_dry_home" --config "$c14_dry_cfg" 2>&1) || rc=$?
snap_dry_after2=$(_snapshot_tree "$c14_dry_work")
wf_assert_rc "T14y interactive --dry-run --backup conflict exit 0" 0 "$rc" "$out"
wf_assert_not_contains "T14z interactive --dry-run --backup does not prompt" "$out" "Automatically back up old files"
wf_assert_contains "T14za interactive --dry-run --backup previews backup" "$out" "\\[DRY-RUN\\] backup"
wf_assert_eq "T14zb interactive --dry-run --backup writes nothing" "$snap_dry_before" "$snap_dry_after2"

# =============================================================================
# 14. Next-steps guidance (CLI mode, MCP mode + 6-fn CLI agent, non-RAG, dry-run)
# =============================================================================
c15_dir="${WF_TEST_TMP}/t15-next-steps"
c15_harness="${c15_dir}/harness"
_make_fake_harness "$c15_harness"
mkdir -p "${c15_dir}/cli-home" "${c15_dir}/mcp-home" "${c15_dir}/nonrag-home"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude --with-rag "$c15_harness" --home "${c15_dir}/cli-home" --config "${c15_dir}/cli.conf" 2>&1) || rc=$?
wf_assert_rc "T15a CLI next-steps exit 0" 0 "$rc" "$out"
wf_assert_contains "T15b CLI next-steps has Next steps header" "$out" "Next steps:"
wf_assert_contains "T15c CLI next-steps has --status" "$out" "\\./install\\.sh --status"
wf_assert_contains "T15d CLI next-steps has rag.py rebuild" "$out" "rag\\.py rebuild --db"
wf_assert_contains "T15e CLI next-steps has full upgrade command" "$out" "Upgrade to MCP mode later:.*--with-rag .*--rag-db .*--backup"

# MCP mode with custom 6-function CLI-only agent (must NOT appear in MCP registered list)
c15_agents_dir="${c15_dir}/agents.d"
mkdir -p "$c15_agents_dir"
cp "${REPO_ROOT}/agents.d/agy.sh" "${REPO_ROOT}/agents.d/claude.sh" "${REPO_ROOT}/agents.d/codex.sh" "$c15_agents_dir/"
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'agent_clihelper_label() { printf "%s\n" "CLI Helper"; }' \
  'agent_clihelper_skills_subdir() { printf "%s\n" ".clihelper/skills"; }' \
  'agent_clihelper_cli_bin() { printf "%s\n" "clihelper"; }' \
  'agent_clihelper_readonly_cli() { printf "%s\n" "yes"; }' \
  'agent_clihelper_readonly_argv() { printf "%s\n" "clihelper" "--readonly"; }' \
  'agent_clihelper_tier_model() { return 0; }' \
  > "${c15_agents_dir}/clihelper.sh"

c15_db="${c15_dir}/mcp.sqlite"
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_AGENTS_DIR="$c15_agents_dir" "$INSTALL_SH" --non-interactive --agents claude,codex,clihelper --with-rag "$c15_harness" --rag-db "$c15_db" --home "${c15_dir}/mcp-home" --config "${c15_dir}/mcp.conf" 2>&1) || rc=$?
wf_assert_rc "T15f MCP next-steps with custom 6-fn CLI agent exit 0" 0 "$rc" "$out"
wf_assert_contains "T15g MCP next-steps lists claude,codex" "$out" "Registered read-only ai-harness-rag MCP server for: claude,codex$"
wf_assert_not_contains "T15h MCP next-steps omits 6-fn CLI agent" "$out" "Registered read-only ai-harness-rag MCP server for:.*clihelper"
wf_assert_contains "T15i MCP next-steps has restart reminder" "$out" "Restart those agents to load the MCP server\\."
wf_assert_contains "T15j 6-fn CLI agent uses CLI mode" "$out" "RAG for clihelper uses CLI mode"

# Non-RAG install next steps
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude --home "${c15_dir}/nonrag-home" --config "${c15_dir}/nonrag.conf" 2>&1) || rc=$?
wf_assert_rc "T15k non-RAG next-steps exit 0" 0 "$rc" "$out"
wf_assert_contains "T15l non-RAG next-steps has --status" "$out" "\\./install\\.sh --status"
wf_assert_not_contains "T15m non-RAG next-steps omits RAG sections" "$out" "RAG is in CLI mode|rag\\.py rebuild|Upgrade to MCP mode|Registered read-only ai-harness-rag MCP server|Restart those agents"

# --dry-run omits Next steps header (RAG & non-RAG)
mkdir -p "${c15_dir}/dry-rag-home"
rc=0
dry_rag_out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents claude --with-rag "$c15_harness" --rag-db "$c15_db" --home "${c15_dir}/dry-rag-home" --config "${c15_dir}/dry-rag.conf" 2>&1) || rc=$?
wf_assert_rc "T15n RAG --dry-run exit 0" 0 "$rc" "$dry_rag_out"
wf_assert_not_contains "T15o RAG --dry-run omits Next steps header" "$dry_rag_out" "Next steps:"
wf_assert_not_contains "T15p non-RAG --dry-run omits Next steps header" "$nonrag_dry" "Next steps:"

# =============================================================================
# 15. zh-TW locale prompts and next-steps guidance
# =============================================================================
c16_dir="${WF_TEST_TMP}/t16-zh-tw"
c16_home="${c16_dir}/home"
c16_cfg="${c16_dir}/roles.conf"
c16_harness="${c16_dir}/harness"
c16_db="${c16_harness}/.scratch/generic-rag/index.sqlite"
_make_fake_harness "$c16_harness"
mkdir -p "${c16_harness}/.scratch/generic-rag" "$c16_home"
printf 'fake-sqlite\n' > "$c16_db"

t16a_answers=$'claude\n\n\n\n\n\n是\n'"${c16_harness}"$'\n\n\n'
rc=0
out=$(WORKFLOW_LANG=zh-TW WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "$c16_home" --answers "$t16a_answers" -- \
  "$INSTALL_SH" --home "$c16_home" --config "$c16_cfg" 2>&1) || rc=$?
wf_assert_rc "T16a zh-TW interactive DB detect + MCP exit 0" 0 "$rc" "$out"
wf_assert_contains "T16b zh-TW shows unified link prompt" "$out" "是否串接其他工具（是／否）"
wf_assert_contains "T16c zh-TW shows detected rag_db_path prompt" "$out" "rag_db_path \\[.*index\\.sqlite\\]"
wf_assert_contains "T16d zh-TW shows next steps header and status" "$out" "下一步："
wf_assert_contains "T16e zh-TW shows MCP done and restart" "$out" "已為以下 Agent 註冊唯讀 ai-harness-rag MCP Server：claude"
wf_assert_contains "T16f zh-TW shows restart reminder" "$out" "請重新啟動上述 Agent 以載入 MCP Server"
wf_assert_not_contains "T16g zh-TW has no fallback install.* key" "$out" "install\\.(prompt|rag|conflict|next|usage)\\."

c16_nodbh="${c16_dir}/no-db-harness"
_make_fake_harness "$c16_nodbh"
mkdir -p "${c16_dir}/zh-conflict-home"
printf 'old-zh-cfg\n' > "${c16_dir}/zh-conflict.conf"
t16h_answers=$'claude\n\n\n\n\n\n是\n'"${c16_nodbh}"$'\n\n\nN\n'
rc=0
out2=$(WORKFLOW_LANG=zh-TW WORKFLOW_LINK_CANDIDATE_DIRS="" pty_run --timeout 15 --home "${c16_dir}/zh-conflict-home" --answers "$t16h_answers" -- \
  "$INSTALL_SH" --home "${c16_dir}/zh-conflict-home" --config "${c16_dir}/zh-conflict.conf" 2>&1) || rc=$?
wf_assert_rc "T16h zh-TW no-DB + conflict N exit 1" 1 "$rc" "$out2"
wf_assert_contains "T16i zh-TW shows rag_db_path unset prompt" "$out2" "rag_db_path \\[未設定\\]"
wf_assert_contains "T16j zh-TW shows conflict_backup prompt" "$out2" "是否自動備份舊檔並繼續安裝"
wf_assert_contains "T16k zh-TW shows rerun_hint" "$out2" "請重跑：.*--backup"
wf_assert_not_contains "T16l zh-TW conflict output has no fallback install.* key" "$out2" "install\\.(prompt|rag|conflict|next|usage)\\."

# =============================================================================
# 16b. Regression: partial 'y' without newline before EOF (B1) & quoted rag.py path with spaces (B2)
# =============================================================================
c17_dir="${WF_TEST_TMP}/c17_regress"
mkdir -p "${c17_dir}/home_eof" "${c17_dir}/home_sp"
printf 'keep-me-on-partial-eof\n' > "${c17_dir}/partial_eof.conf"
rc=0
out=$(printf 'claude\n\n\n\n\n\ny' | WORKFLOW_LANG=en "$INSTALL_SH" --home "${c17_dir}/home_eof" --config "${c17_dir}/partial_eof.conf" 2>&1) || rc=$?
wf_assert_rc "T17a partial 'y' without newline before EOF exits 1" 1 "$rc" "$out"
wf_assert_eq "T17b partial 'y' EOF preserves existing config" "keep-me-on-partial-eof" "$(cat "${c17_dir}/partial_eof.conf")"
wf_assert_contains "T17c partial 'y' EOF prints --backup rerun hint" "$out" "Re-run with --backup.*--backup"

c17_sp_h="${c17_dir}/my harness"
_make_fake_harness "$c17_sp_h"
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude --with-rag "$c17_sp_h" --home "${c17_dir}/home_sp" --config "${c17_dir}/sp.conf" 2>&1) || rc=$?
wf_assert_rc "T17d CLI mode with space in harness root exits 0" 0 "$rc" "$out"
wf_assert_contains "T17e CLI index hint quotes full rag.py path with spaces" "$out" "python3 '${c17_sp_h}/setup/rag-lib/rag\\.py' rebuild --db '${c17_sp_h}/\\.scratch/generic-rag/index\\.sqlite'"

# =============================================================================
# 17. agent-context (--ac-*) flags, validation, rerun preservation, dry-run, status
# =============================================================================
# 17a: --help lists all four --ac-* flags (uses help_out from T0)
wf_assert_contains "T18a --help lists --ac-root" "$help_out" "[[:space:]]--ac-root"
wf_assert_contains "T18b --help lists --ac-python" "$help_out" "[[:space:]]--ac-python"
wf_assert_contains "T18c --help lists --ac-config-dir" "$help_out" "[[:space:]]--ac-config-dir"
wf_assert_contains "T18d --help lists --ac-local-config" "$help_out" "[[:space:]]--ac-local-config"

# 17b: Empty flag values and missing --ac-root -> exit 2 + localized error
c18_dir="${WF_TEST_TMP}/t18-ac"
c18_home="${c18_dir}/home"
c18_cfg="${c18_dir}/roles.conf"
mkdir -p "$c18_home"

for ac_flag in --ac-root --ac-python --ac-config-dir --ac-local-config; do
  rc=0
  out=$(WORKFLOW_LANG=zh-TW "$INSTALL_SH" --non-interactive --agents claude "$ac_flag" "" --home "$c18_home" --config "$c18_cfg" 2>&1) || rc=$?
  wf_assert_rc "T18e empty ${ac_flag} returns exit 2" 2 "$rc" "$out"
  wf_assert_contains "T18f empty ${ac_flag} prints zh-TW error" "$out" "錯誤："

  rc=0
  out=$(WORKFLOW_LANG=zh-TW "$INSTALL_SH" --non-interactive --agents claude "$ac_flag" 2>&1) || rc=$?
  wf_assert_rc "T18e2 missing arg for ${ac_flag} returns exit 2" 2 "$rc" "$out"
  wf_assert_contains "T18f2 missing arg for ${ac_flag} prints zh-TW error" "$out" "錯誤：${ac_flag} 不可為空"
done

for ac_sub_flag in --ac-python --ac-config-dir --ac-local-config; do
  rc=0
  out=$(WORKFLOW_LANG=zh-TW "$INSTALL_SH" --non-interactive --agents claude "$ac_sub_flag" "${c18_dir}/val" --home "$c18_home" --config "$c18_cfg" 2>&1) || rc=$?
  wf_assert_rc "T18g ${ac_sub_flag} without --ac-root returns exit 2" 2 "$rc" "$out"
  wf_assert_contains "T18h ${ac_sub_flag} without --ac-root prints zh-TW error" "$out" "錯誤："
done

# 17c: Invalid --ac-* values (relative, leading dash, unsafe chars, forbidden keywords) -> exit 2
for bad_ac in \
  "relative/ac" \
  "-dash/ac" \
  '/tmp/bad$dir' \
  '/tmp/bad`id`/ac' \
  '/tmp/bad"ac' \
  "/tmp/bad'ac" \
  '/tmp/bad\ac' \
  "/tmp/rebuild/../ok" \
  "/tmp/reconcile/ac" \
  "/tmp/ac-index/dir" \
  "/tmp/worker/ac"; do
  rc=0
  out=$(WORKFLOW_LANG=zh-TW "$INSTALL_SH" --non-interactive --agents claude --ac-root "$bad_ac" --home "$c18_home" --config "$c18_cfg" 2>&1) || rc=$?
  wf_assert_rc "T18i invalid --ac-root (${bad_ac}) returns exit 2" 2 "$rc" "$out"
  wf_assert_contains "T18j invalid --ac-root (${bad_ac}) prints zh-TW error" "$out" "錯誤："
done

wf_assert_eq "T18k failed --ac-* validations write no roles.conf" "absent" "$([ -e "$c18_cfg" ] && echo present || echo absent)"

# 17d: Non-interactive write with all four --ac-* flags (with trailing slash & dot segments normalized)
c18_ac_root="${c18_dir}/ac-repo"
c18_ac_python="${c18_dir}/ac-venv/bin/python"
c18_ac_cfgdir="${c18_dir}/ac-cfg"
c18_ac_local="${c18_dir}/ac-local/config.toml"

rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude,codex \
  --ac-root "${c18_ac_root}/" \
  --ac-python "${c18_dir}/sub/../ac-venv/bin/python" \
  --ac-config-dir "$c18_ac_cfgdir" \
  --ac-local-config "$c18_ac_local" \
  --home "$c18_home" --config "$c18_cfg" 2>&1) || rc=$?
wf_assert_rc "T18l non-interactive --ac-* install exit 0" 0 "$rc" "$out"
wf_assert_eq "T18m roles.conf ac_root normalized" "$c18_ac_root" "$(wf_cfg_get "$c18_cfg" ac_root)"
wf_assert_eq "T18n roles.conf ac_python normalized" "$c18_ac_python" "$(wf_cfg_get "$c18_cfg" ac_python)"
wf_assert_eq "T18o roles.conf ac_config_dir" "$c18_ac_cfgdir" "$(wf_cfg_get "$c18_cfg" ac_config_dir)"
wf_assert_eq "T18p roles.conf ac_local_config" "$c18_ac_local" "$(wf_cfg_get "$c18_cfg" ac_local_config)"

# 17e: Idempotent rerun with --link preserves existing ac_* and reports unchanged
rc=0
out=$(WORKFLOW_LANG=en WORKFLOW_LINK_CANDIDATE_DIRS="" "$INSTALL_SH" --non-interactive --link --agents claude,codex --home "$c18_home" --config "$c18_cfg" 2>&1) || rc=$?
wf_assert_rc "T18q idempotent rerun with --link exit 0" 0 "$rc" "$out"
wf_assert_contains "T18r idempotent rerun reports config unchanged" "$out" "\\[OK\\] \\(unchanged\\) config"
wf_assert_eq "T18s idempotent rerun preserves ac_root" "$c18_ac_root" "$(wf_cfg_get "$c18_cfg" ac_root)"
wf_assert_eq "T18t idempotent rerun preserves ac_python" "$c18_ac_python" "$(wf_cfg_get "$c18_cfg" ac_python)"

# 17f: Rerun changing agents & overriding only --ac-python with --backup preserves other ac_* keys
c18_ac_python2="${c18_dir}/ac-venv2/bin/python"
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --backup --agents claude --ac-python "$c18_ac_python2" --home "$c18_home" --config "$c18_cfg" 2>&1) || rc=$?
wf_assert_rc "T18u rerun with --ac-python override exit 0" 0 "$rc" "$out"
wf_assert_eq "T18v rerun preserves ac_root" "$c18_ac_root" "$(wf_cfg_get "$c18_cfg" ac_root)"
wf_assert_eq "T18w rerun updates ac_python" "$c18_ac_python2" "$(wf_cfg_get "$c18_cfg" ac_python)"
wf_assert_eq "T18x rerun preserves ac_config_dir" "$c18_ac_cfgdir" "$(wf_cfg_get "$c18_cfg" ac_config_dir)"
wf_assert_eq "T18y rerun preserves ac_local_config" "$c18_ac_local" "$(wf_cfg_get "$c18_cfg" ac_local_config)"

# 17g: --status displays agent-context section when ac_root set, omits when unset
rc=0
st_ac=$(WORKFLOW_LANG=en "$INSTALL_SH" --status --home "$c18_home" --config "$c18_cfg" 2>&1) || rc=$?
wf_assert_rc "T18z --status with ac_* exit 0" 0 "$rc" "$st_ac"
wf_assert_contains "T18aa --status shows agent-context header" "$st_ac" "agent-context integration:"
wf_assert_contains "T18ab --status shows ac_root" "$st_ac" "ac_root: ${c18_ac_root}"
wf_assert_contains "T18ac --status shows ac_python" "$st_ac" "ac_python: ${c18_ac_python2}"
wf_assert_contains "T18ad --status shows ac_config_dir" "$st_ac" "ac_config_dir: ${c18_ac_cfgdir}"
wf_assert_contains "T18ae --status shows ac_local_config" "$st_ac" "ac_local_config: ${c18_ac_local}"
wf_assert_not_contains "T18af --status without ac_* omits agent-context" "$st_nonrag" "agent-context integration:|ac_root:|ac_python:"

# 17h: --dry-run displays ac_* when set, omits when unset
c18_dry_home="${c18_dir}/dry-home"
c18_dry_cfg="${c18_dir}/dry.conf"
mkdir -p "$c18_dry_home"
rc=0
ac_dry=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents claude \
  --ac-root "$c18_ac_root" --ac-python "$c18_ac_python" \
  --ac-config-dir "$c18_ac_cfgdir" --ac-local-config "$c18_ac_local" \
  --home "$c18_dry_home" --config "$c18_dry_cfg" 2>&1) || rc=$?
wf_assert_rc "T18ag --dry-run with ac_* exit 0" 0 "$rc" "$ac_dry"
wf_assert_contains "T18ah --dry-run shows ac_root" "$ac_dry" "ac_root=${c18_ac_root}"
wf_assert_contains "T18ai --dry-run shows ac_python" "$ac_dry" "ac_python=${c18_ac_python}"
wf_assert_contains "T18aj --dry-run shows ac_config_dir" "$ac_dry" "ac_config_dir=${c18_ac_cfgdir}"
wf_assert_contains "T18ak --dry-run shows ac_local_config" "$ac_dry" "ac_local_config=${c18_ac_local}"
wf_assert_not_contains "T18al non-AC --dry-run omits ac_root" "$nonrag_dry" "ac_root|ac_python|ac_config_dir|ac_local_config"

# 17i: Conflict rerun hint preserves --ac-* flags (including spaces in path) and executes cleanly
c18_sp_home="${c18_dir}/sp-home"
c18_sp_cfg="${c18_dir}/sp.conf"
c18_sp_ac="${c18_dir}/my ac repo"
c18_sp_py="${c18_dir}/my ac venv/bin/python"
c18_sp_err="${c18_dir}/sp.err"
mkdir -p "$c18_sp_home"
printf 'old-ac-conflict\n' > "$c18_sp_cfg"
rc=0
WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude \
  --ac-root "$c18_sp_ac" --ac-python "$c18_sp_py" \
  --home "$c18_sp_home" --config "$c18_sp_cfg" >/dev/null 2>"$c18_sp_err" || rc=$?
c18_sp_err_txt=$(cat "$c18_sp_err")
wf_assert_rc "T18am --ac-* conflict without --backup exit 1" 1 "$rc" "$c18_sp_err_txt"
wf_assert_contains "T18an conflict stderr rerun cmd includes --ac-root" "$c18_sp_err_txt" " --ac-root '.*my ac repo'"
rc=0
rerun_out=$(_extract_and_run_rerun "$c18_sp_err_txt" 2>&1) || rc=$?
wf_assert_rc "T18ao --ac-* conflict rerun cmd executes exit 0" 0 "$rc" "$rerun_out"
wf_assert_eq "T18ap --ac-* conflict rerun writes ac_root" "$c18_sp_ac" "$(wf_cfg_get "$c18_sp_cfg" ac_root)"
wf_assert_eq "T18aq --ac-* conflict rerun writes ac_python" "$c18_sp_py" "$(wf_cfg_get "$c18_sp_cfg" ac_python)"

# =============================================================================
# 18. Default RAG repo URL and --rag-repo-url override (--dry-run)
# =============================================================================
c19_dir="${WF_TEST_TMP}/t19-default-rag-url"
c19_home="${c19_dir}/home"
c19_cfg="${c19_dir}/roles.conf"
c19_dest="${c19_dir}/missing-harness"
c19_override_url="https://example.com/custom/rag-harness.git"
mkdir -p "$c19_home"

rc=0
def_url_dry=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents claude --with-rag "$c19_dest" --home "$c19_home" --config "$c19_cfg" 2>&1) || rc=$?
wf_assert_rc "T19a default rag repo url --dry-run exit 0" 0 "$rc" "$def_url_dry"
wf_assert_contains "T19b default rag repo url --dry-run clones rag-harness.git" "$def_url_dry" "\\[DRY-RUN\\] git clone -- https://github\\.com/slam0504/rag-harness\\.git ${c19_dest}$"
wf_assert_not_contains "T19c default rag repo url --dry-run omits old ai-harness.git" "$def_url_dry" "https://github\\.com/slam0504/ai-harness\\.git"
wf_assert_eq "T19d default rag repo url --dry-run does not create target dir" "absent" "$([ -e "$c19_dest" ] && echo present || echo absent)"

rc=0
ovr_url_dry=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents claude --with-rag "$c19_dest" --rag-repo-url "$c19_override_url" --home "$c19_home" --config "$c19_cfg" 2>&1) || rc=$?
wf_assert_rc "T19e explicit --rag-repo-url --dry-run exit 0" 0 "$rc" "$ovr_url_dry"
wf_assert_contains "T19f explicit --rag-repo-url --dry-run uses override URL" "$ovr_url_dry" "\\[DRY-RUN\\] git clone -- https://example\\.com/custom/rag-harness\\.git ${c19_dest}$"
wf_assert_not_contains "T19g explicit --rag-repo-url --dry-run omits default URL" "$ovr_url_dry" "https://github\\.com/slam0504/rag-harness\\.git"

# =============================================================================
# 19. Windows drive path normalization (C:/ and C:\) without breaking POSIX backslash rejection
# =============================================================================
c20_dir="${WF_TEST_TMP}/t20-win-paths"
c20_home="${c20_dir}/home"
c20_cfg="${c20_dir}/roles.conf"
mkdir -p "$c20_home"

# --ac-* accepts C:/ and C:\ paths, normalizes to /c/... (never /C:/...), and passes validation
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude,codex \
  --ac-root 'C:/Gas/ac-repo' \
  --ac-python 'C:\Gas\venv\Scripts\python.exe' \
  --ac-config-dir 'C:\Gas\ac-cfg' \
  --ac-local-config 'C:/Gas/ac-local/config.toml' \
  --home "$c20_home" --config "$c20_cfg" 2>&1) || rc=$?
wf_assert_rc "T20a install --ac-* with Windows C:/ and C:\\ paths exit 0" 0 "$rc" "$out"
wf_assert_eq "T20b ac_root normalized to /c/..." "/c/Gas/ac-repo" "$(wf_cfg_get "$c20_cfg" ac_root)"
wf_assert_eq "T20c ac_python normalized to /c/..." "/c/Gas/venv/Scripts/python.exe" "$(wf_cfg_get "$c20_cfg" ac_python)"
wf_assert_eq "T20d ac_config_dir normalized to /c/..." "/c/Gas/ac-cfg" "$(wf_cfg_get "$c20_cfg" ac_config_dir)"
wf_assert_eq "T20e ac_local_config normalized to /c/..." "/c/Gas/ac-local/config.toml" "$(wf_cfg_get "$c20_cfg" ac_local_config)"

# --with-rag / --rag-db / --rag-repo-url in --dry-run normalize C:/ and C:\ without corrupting to /C:/
c20_dry_home="${c20_dir}/dry-home"
c20_dry_cfg="${c20_dir}/dry.conf"
mkdir -p "$c20_dry_home"
rc=0
win_rag_dry=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --dry-run --agents claude \
  --with-rag 'C:/Gas/ai-harness' \
  --rag-db 'C:\Gas\rag\index.sqlite' \
  --rag-repo-url 'C:\Gas\upstream-rag' \
  --home "$c20_dry_home" --config "$c20_dry_cfg" 2>&1) || rc=$?
wf_assert_rc "T20f --dry-run --with-rag with Windows drive paths exit 0" 0 "$rc" "$win_rag_dry"
wf_assert_contains "T20g --dry-run normalizes rag_harness_root to /c/..." "$win_rag_dry" 'rag_harness_root=/c/Gas/ai-harness'
wf_assert_contains "T20h --dry-run normalizes rag_db_path to /c/..." "$win_rag_dry" 'rag_db_path=/c/Gas/rag/index\.sqlite'
wf_assert_contains "T20i --dry-run normalizes rag_repo_url to /c/..." "$win_rag_dry" '/c/Gas/upstream-rag'
wf_assert_not_contains "T20j --dry-run never corrupts C:/ to /C:/" "$win_rag_dry" '/[Cc]:/'

# Non-drive POSIX paths with backslash must STILL be rejected (exit 2)
for bad_bs in '/tmp/bad\rag' 'foo\bar'; do
  rc=0
  out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude --with-rag "$bad_bs" --home "$c20_dry_home" --config "$c20_dry_cfg" 2>&1) || rc=$?
  wf_assert_rc "T20k non-drive --with-rag (${bad_bs}) with backslash rejected exit 2" 2 "$rc" "$out"
done
rc=0
out=$(WORKFLOW_LANG=en "$INSTALL_SH" --non-interactive --agents claude --with-rag "$fake_h0" --rag-repo-url '/tmp/bad\repo' --home "$c20_dry_home" --config "$c20_dry_cfg" 2>&1) || rc=$?
wf_assert_rc "T20l non-drive --rag-repo-url with backslash rejected exit 2" 2 "$rc" "$out"

# =============================================================================
# 16. Real $HOME untouched
# =============================================================================
REAL_HOME_AFTER=$(_snapshot_real_home_mcp "$REAL_HOME_ORIG")
wf_assert_eq "T12a real HOME untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

wf_test_summary 290
