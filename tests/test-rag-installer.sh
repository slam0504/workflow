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

_py_eval() {
  python3 -B -I -c "$1" "${@:2}"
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

rc=0
out=$(printf 'claude,codex\n\n\n\n\n\ny\n%s\n%s\n' "$c5_harness" "$c5_db" | "$INSTALL_SH" --home "$c5_home" --config "$c5_cfg" 2>&1) || rc=$?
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
wf_assert_eq "T10f pre-flight prevented agy skill symlinks" "absent" "$([ -e "${c10_home}/.gemini/config/skills" ] && echo present || echo absent)"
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
# 12. Real $HOME untouched
# =============================================================================
REAL_HOME_AFTER=$(_snapshot_real_home_mcp "$REAL_HOME_ORIG")
wf_assert_eq "T12a real HOME untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

wf_test_summary 97
