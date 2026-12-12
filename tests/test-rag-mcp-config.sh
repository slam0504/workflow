#!/usr/bin/env bash
# Automated test suite for M3 safe MCP config writer (JSON/TOML, Bash wrapper, guardrails)
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning (no heredocs/herestrings)
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
PY_TOOL="${REPO_ROOT}/lib/rag_mcp_config.py"
MCP_SH="${REPO_ROOT}/lib/rag-mcp-config.sh"

REAL_HOME_ORIG="${HOME:-}"
_real_home_snapshot() {
  local base="$1"
  local rel p
  if [ -z "$base" ]; then
    printf 'none\n'
    return 0
  fi
  for rel in ".claude.json" ".gemini/config/mcp_config.json" ".codex/config.toml"; do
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
REAL_HOME_BEFORE=$(_real_home_snapshot "$REAL_HOME_ORIG")

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

wf_test_init_home

if [ ! -f "$PY_TOOL" ] || [ ! -f "$MCP_SH" ]; then
  wf_test_fail "M3 files exist" "missing PY_TOOL or MCP_SH"
  wf_test_summary
  exit 1
fi

# shellcheck source=../lib/rag-mcp-config.sh
source "$MCP_SH"

PY_BIN=$(wf_test_python)

# Helper using PY_BIN -B -I to write exact bytes or inspect files without heredocs
_py_eval() {
  "$PY_BIN" -B -I -c "$1" "${@:2}"
}

_file_cksum() {
  cksum "$1" | awk '{print $1 ":" $2}'
}

TEST_ROOT="${WF_TEST_TMP}/rag-harness"
TEST_DB="${WF_TEST_TMP}/rag-db/knowledge.sqlite"
VALID_MCP_PY="${TEST_ROOT}/setup/rag-lib/rag_mcp.py"
mkdir -p "${TEST_ROOT}/setup/rag-lib"
printf '# dummy mcp\n' > "$VALID_MCP_PY"

# =============================================================================
# 1. JSON tests
# =============================================================================
json_missing="${WF_TEST_TMP}/json_cases/nested/mcp_config.json"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_missing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "J1a json missing check exit 0" 0 "$rc" "$out"
wf_assert_eq "J1b json missing check outputs missing" "missing" "$out"
wf_assert_eq "J1c json missing check does not create file" "0" "$([ -e "$json_missing" ] && echo 1 || echo 0)"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_missing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "J1d json missing apply exit 0" 0 "$rc" "$out"
wf_assert_eq "J1e json missing apply outputs created" "created" "$out"
wf_assert_eq "J1f json missing apply creates file" "1" "$([ -f "$json_missing" ] && echo 1 || echo 0)"

rc=0
out=$(_py_eval 'import json, sys; d = json.load(open(sys.argv[1])); e = d["mcpServers"]["ai-harness-rag"]; assert e == {"command": "python3", "args": [sys.argv[2], "--db", sys.argv[3]]}; print("ok")' "$json_missing" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "J1g created json structure valid" 0 "$rc" "$out"

# Second check & apply -> unchanged, file bytes untouched
before_sum=$(_file_cksum "$json_missing")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_missing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "J2a json idempotent check exit 0" 0 "$rc" "$out"
wf_assert_eq "J2b json idempotent check outputs unchanged" "unchanged" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_missing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "J2c json idempotent apply exit 0" 0 "$rc" "$out"
wf_assert_eq "J2d json idempotent apply outputs unchanged" "unchanged" "$out"
after_sum=$(_file_cksum "$json_missing")
wf_assert_eq "J2e json unchanged apply preserves exact bytes" "$before_sum" "$after_sum"

# Empty / whitespace-only JSON file
json_empty="${WF_TEST_TMP}/json_cases/empty.json"
printf '   \n\t\n' > "$json_empty"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_empty" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "J3a json empty check exit 0" 0 "$rc" "$out"
wf_assert_eq "J3b json empty check outputs missing" "missing" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_empty" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "J3c json empty apply exit 0" 0 "$rc" "$out"
wf_assert_eq "J3d json empty apply outputs created" "created" "$out"

# JSON with other servers, other top-level fields (projects), and old ai-harness-rag value
json_existing="${WF_TEST_TMP}/json_cases/claude.json"
printf '{\n  "numStartups": 42,\n  "projects": {\n    "/repo/a": {\n      "mcpServers": {\n        "local-only": {"command": "node", "args": ["a.js"]}\n      }\n    }\n  },\n  "mcpServers": {\n    "other-mcp": {"command": "npx", "args": ["-y", "other"]},\n    "ai-harness-rag": {"command": "python3", "args": ["/old/rag_mcp.py", "--db", "/old/db"]}\n  }\n}\n' > "$json_existing"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_existing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "J4a json mismatch check exit 0" 0 "$rc" "$out"
wf_assert_eq "J4b json mismatch check outputs mismatch" "mismatch" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_existing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "J4c json update apply exit 0" 0 "$rc" "$out"
wf_assert_eq "J4d json update apply outputs updated" "updated" "$out"

rc=0
out=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1]))
assert d["numStartups"] == 42
assert d["projects"]["/repo/a"]["mcpServers"]["local-only"] == {"command": "node", "args": ["a.js"]}
assert d["mcpServers"]["other-mcp"] == {"command": "npx", "args": ["-y", "other"]}
assert d["mcpServers"]["ai-harness-rag"] == {"command": "python3", "args": [sys.argv[2], "--db", sys.argv[3]]}
print("ok")' "$json_existing" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "J4e json update preserves other fields and servers" 0 "$rc" "$out"

# Invalid JSON, non-dict root, non-dict mcpServers -> exit 2 and no write
json_bad="${WF_TEST_TMP}/json_cases/bad.json"
printf '{invalid json\n' > "$json_bad"
bad_sum_before=$(_file_cksum "$json_bad")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_bad" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "J5a invalid json apply returns exit 2" 2 "$rc" "$out"
bad_sum_after=$(_file_cksum "$json_bad")
wf_assert_eq "J5b invalid json file bytes untouched" "$bad_sum_before" "$bad_sum_after"

json_nondict="${WF_TEST_TMP}/json_cases/nondict.json"
printf '["not", "an", "object"]\n' > "$json_nondict"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_nondict" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "J5c json non-object root returns exit 2" 2 "$rc" "$out"

json_bad_servers="${WF_TEST_TMP}/json_cases/bad_servers.json"
printf '{"mcpServers": ["bad"]}\n' > "$json_bad_servers"
bad_srv_before=$(_file_cksum "$json_bad_servers")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_bad_servers" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "J5d json non-dict mcpServers returns exit 2" 2 "$rc" "$out"
bad_srv_after=$(_file_cksum "$json_bad_servers")
wf_assert_eq "J5e json non-dict mcpServers bytes untouched" "$bad_srv_before" "$bad_srv_after"

# Symlink target write in JSON mode
json_real="${WF_TEST_TMP}/json_cases/real_target/config.json"
json_link="${WF_TEST_TMP}/json_cases/link_config.json"
mkdir -p "$(dirname "$json_real")"
printf '{"keep": true}\n' > "$json_real"
ln -s "$json_real" "$json_link"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$json_link" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "J6a json symlink apply exit 0" 0 "$rc" "$out"
wf_assert_eq "J6b json symlink remains a symlink" "1" "$([ -L "$json_link" ] && echo 1 || echo 0)"
rc=0
out=$(_py_eval 'import json, sys; d = json.load(open(sys.argv[1])); assert d["keep"] is True and d["mcpServers"]["ai-harness-rag"]["args"] == [sys.argv[2], "--db", sys.argv[3]]; print("ok")' "$json_real" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "J6c json symlink writes to real target" 0 "$rc" "$out"

# =============================================================================
# 2. TOML tests
# =============================================================================
toml_missing="${WF_TEST_TMP}/toml_cases/nested/config.toml"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_missing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T1a toml missing check exit 0" 0 "$rc" "$out"
wf_assert_eq "T1b toml missing check outputs missing" "missing" "$out"
wf_assert_eq "T1c toml missing check does not create file" "0" "$([ -e "$toml_missing" ] && echo 1 || echo 0)"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_missing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T1d toml missing apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T1e toml missing apply outputs created" "created" "$out"
wf_assert_contains "T1f toml created contains header" "$(cat "$toml_missing")" '^\[mcp_servers\.ai-harness-rag\]$'

# Second apply -> unchanged & exact bytes preserved
toml_sum_before=$(_file_cksum "$toml_missing")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_missing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T2a toml idempotent check exit 0" 0 "$rc" "$out"
wf_assert_eq "T2b toml idempotent check outputs unchanged" "unchanged" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_missing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T2c toml idempotent apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T2d toml idempotent apply outputs unchanged" "unchanged" "$out"
toml_sum_after=$(_file_cksum "$toml_missing")
wf_assert_eq "T2e toml unchanged apply preserves exact bytes" "$toml_sum_before" "$toml_sum_after"

# Empty / whitespace-only TOML file
toml_empty="${WF_TEST_TMP}/toml_cases/empty.toml"
printf '  \n\t\n' > "$toml_empty"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_empty" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T2f toml empty check exit 0" 0 "$rc" "$out"
wf_assert_eq "T2g toml empty check outputs missing" "missing" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_empty" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T2h toml empty apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T2i toml empty apply outputs created" "created" "$out"

# Existing TOML with other sections, comments, and old server + subtable
toml_existing="${WF_TEST_TMP}/toml_cases/existing.toml"
printf '# Top comment\nmodel = "gpt-5"\n\n[mcp_servers.other]\n# keep other comment\ncommand = "node"\nargs = ["other.js"]\n\n# Before rag comment\n[mcp_servers.ai-harness-rag]\ncommand = "python3"\nargs = ["/old/rag_mcp.py", "--db", "/old/db"]\n\n[mcp_servers.ai-harness-rag.env]\nFOO = "bar"\n\n[tui]\ncolor = true\n' > "$toml_existing"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_existing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T3a toml mismatch check exit 0" 0 "$rc" "$out"
wf_assert_eq "T3b toml mismatch check outputs mismatch" "mismatch" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_existing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T3c toml update apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T3d toml update apply outputs updated" "updated" "$out"

toml_content=$(cat "$toml_existing")
wf_assert_contains "T3e toml preserves top comment" "$toml_content" '^# Top comment$'
wf_assert_contains "T3f toml preserves other section" "$toml_content" '^\[mcp_servers\.other\]$'
wf_assert_contains "T3g toml preserves tui section" "$toml_content" '^\[tui\]$'
wf_assert_contains "T3h toml preserves pre-section comment" "$toml_content" '^# Before rag comment$'
wf_assert_not_contains "T3i toml removes old subtable" "$toml_content" '\[mcp_servers\.ai-harness-rag\.env\]'
wf_assert_contains "T3j toml writes new rag_mcp_py" "$toml_content" "$VALID_MCP_PY"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_existing" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T3k toml post-update check outputs unchanged" "unchanged" "$out"

# Optional tomllib verification if available on current Python
has_tomllib=$(_py_eval 'import importlib.util; print("1" if importlib.util.find_spec("tomllib") else "0")')
if [ "$has_tomllib" = "1" ]; then
  rc=0
  out=$(_py_eval 'import tomllib, sys; d = tomllib.load(open(sys.argv[1], "rb")); assert d["mcp_servers"]["ai-harness-rag"] == {"command": "python3", "args": [sys.argv[2], "--db", sys.argv[3]]}; assert "env" not in d["mcp_servers"]["ai-harness-rag"]; print("ok")' "$toml_existing" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
  wf_assert_rc "T3l tomllib verified updated toml" 0 "$rc" "$out"
else
  printf '[INFO] tomllib unavailable on Python %s; skipped tomllib verification (text parser verified)\n' "$("$PY_BIN" -B -I -c 'import sys; print(sys.version.split()[0])')"
  wf_test_pass "T3l tomllib unavailable on Python 3.9 (explicitly noted)"
fi

# CRLF preservation in TOML
toml_crlf="${WF_TEST_TMP}/toml_cases/crlf.toml"
_py_eval 'import sys; open(sys.argv[1], "wb").write(b"# crlf header\r\n[other]\r\nk = \"v\"\r\n")' "$toml_crlf"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_crlf" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T4a toml crlf apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T4b toml crlf apply outputs updated" "updated" "$out"
rc=0
out=$(_py_eval 'import sys; data = open(sys.argv[1], "rb").read(); assert b"\r\n" in data; stripped = data.replace(b"\r\n", b""); assert b"\n" not in stripped and b"\r" not in stripped; print("ok")' "$toml_crlf" 2>&1) || rc=$?
wf_assert_rc "T4c toml crlf preserves CRLF on every line" 0 "$rc" "$out"

# Dotted server name in TOML -> quoted key [mcp_servers."my.rag"]
toml_dotted="${WF_TEST_TMP}/toml_cases/dotted.toml"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_dotted" "my.rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T4d toml dotted server apply exit 0" 0 "$rc" "$out"
wf_assert_contains "T4e toml dotted server quotes key" "$(cat "$toml_dotted")" '^\[mcp_servers\."my\.rag"\]$'
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_dotted" "my.rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T4f toml dotted server second check unchanged" "unchanged" "$out"

# Corrupt TOML -> exit 2 and original bytes untouched
toml_bad1="${WF_TEST_TMP}/toml_cases/unclosed.toml"
printf '[mcp_servers.broken\ncommand = "python3"\n' > "$toml_bad1"
bad_toml_before=$(_file_cksum "$toml_bad1")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_bad1" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T5a corrupt toml unclosed header returns exit 2" 2 "$rc" "$out"
bad_toml_after=$(_file_cksum "$toml_bad1")
wf_assert_eq "T5b corrupt toml bytes untouched" "$bad_toml_before" "$bad_toml_after"

toml_bad2="${WF_TEST_TMP}/toml_cases/unquoted.toml"
printf 'key = unquoted_bad_value\n' > "$toml_bad2"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_bad2" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T5c corrupt toml unquoted scalar returns exit 2" 2 "$rc" "$out"

toml_bad3="${WF_TEST_TMP}/toml_cases/dup_sec.toml"
printf '[mcp_servers.ai-harness-rag]\ncommand = "python3"\n[mcp_servers.ai-harness-rag]\ncommand = "python3"\n' > "$toml_bad3"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_bad3" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T5d corrupt toml duplicate table returns exit 2" 2 "$rc" "$out"

# Multiline string/array containing bracketed text does not confuse section boundaries
toml_multi="${WF_TEST_TMP}/toml_cases/multiline.toml"
printf 'note = """\n[mcp_servers.ai-harness-rag]\n"""\narr = [\n  "[not_a_section]"\n]\n' > "$toml_multi"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_multi" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T5e toml multiline string with brackets apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T5f toml multiline string with brackets outputs updated" "updated" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_multi" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T5g toml multiline string second check unchanged" "unchanged" "$out"

# Top-level inline parent table without target server
toml_inline1="${WF_TEST_TMP}/toml_cases/inline_add.toml"
printf '# Top inline comment\nmcp_servers = { other = { command = "node" } } # inline end\n\n[tui]\ncolor = true\n' > "$toml_inline1"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline1" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T6a toml inline-parent missing target check exit 0" 0 "$rc" "$out"
wf_assert_eq "T6b toml inline-parent missing target check outputs mismatch" "mismatch" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline1" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T6c toml inline-parent apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T6d toml inline-parent apply outputs updated" "updated" "$out"

inline1_content=$(cat "$toml_inline1")
wf_assert_contains "T6e toml inline-parent preserves comments and sections" "$inline1_content" '# inline end'
wf_assert_contains "T6f toml inline-parent preserves other server" "$inline1_content" 'other = \{ command = "node" \}'
wf_assert_not_contains "T6g toml inline-parent does not append duplicate table header" "$inline1_content" '^\[mcp_servers\.ai-harness-rag\]'

if [ "$has_tomllib" = "1" ]; then
  rc=0
  out=$(_py_eval 'import tomllib, sys; d = tomllib.load(open(sys.argv[1], "rb")); assert d["mcp_servers"]["other"] == {"command": "node"}; assert d["mcp_servers"]["ai-harness-rag"] == {"command": "python3", "args": [sys.argv[2], "--db", sys.argv[3]]}; assert d["tui"] == {"color": True}; print("ok")' "$toml_inline1" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
  wf_assert_rc "T6h tomllib verified inline-parent add" 0 "$rc" "$out"
else
  rc=0
  out=$(_py_eval 'import importlib.util, sys; spec = importlib.util.spec_from_file_location("rmc", sys.argv[1]); mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod); p = mod._TomlParser(open(sys.argv[2], encoding="utf-8").read()); p.parse(); assert p.root["mcp_servers"]["other"] == {"command": "node"}; assert p.root["mcp_servers"]["ai-harness-rag"] == {"command": "python3", "args": [sys.argv[3], "--db", sys.argv[4]]}; assert p.root["tui"] == {"color": True}; print("ok")' "$PY_TOOL" "$toml_inline1" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
  wf_assert_rc "T6h parser verified inline-parent add (Python 3.9 without tomllib)" 0 "$rc" "$out"
fi

inline1_sum=$(_file_cksum "$toml_inline1")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline1" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T6i toml inline-parent post-update check exit 0" 0 "$rc" "$out"
wf_assert_eq "T6j toml inline-parent post-update check outputs unchanged" "unchanged" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline1" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T6k toml inline-parent second apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T6l toml inline-parent second apply outputs unchanged" "unchanged" "$out"
wf_assert_eq "T6m toml inline-parent second apply preserves exact bytes" "$inline1_sum" "$(_file_cksum "$toml_inline1")"

# Top-level inline parent table WITH outdated target server
toml_inline2="${WF_TEST_TMP}/toml_cases/inline_update.toml"
printf 'mcp_servers = { other = { command = "node" }, "ai-harness-rag" = { command = "python3", args = ["/old/rag_mcp.py", "--db", "/old.db"] } }\n' > "$toml_inline2"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline2" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T7a toml inline-parent mismatch check exit 0" 0 "$rc" "$out"
wf_assert_eq "T7b toml inline-parent mismatch check outputs mismatch" "mismatch" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline2" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T7c toml inline-parent update apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T7d toml inline-parent update apply outputs updated" "updated" "$out"

inline2_content=$(cat "$toml_inline2")
wf_assert_contains "T7e toml inline-parent update preserves other" "$inline2_content" 'other = \{ command = "node" \}'
wf_assert_not_contains "T7f toml inline-parent update removes old path" "$inline2_content" '/old/rag_mcp\.py'
wf_assert_not_contains "T7g toml inline-parent update does not append table header" "$inline2_content" '^\[mcp_servers\.ai-harness-rag\]'

if [ "$has_tomllib" = "1" ]; then
  rc=0
  out=$(_py_eval 'import tomllib, sys; d = tomllib.load(open(sys.argv[1], "rb")); assert d["mcp_servers"]["other"] == {"command": "node"}; assert d["mcp_servers"]["ai-harness-rag"] == {"command": "python3", "args": [sys.argv[2], "--db", sys.argv[3]]}; print("ok")' "$toml_inline2" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
  wf_assert_rc "T7h tomllib verified inline-parent update" 0 "$rc" "$out"
else
  rc=0
  out=$(_py_eval 'import importlib.util, sys; spec = importlib.util.spec_from_file_location("rmc", sys.argv[1]); mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod); p = mod._TomlParser(open(sys.argv[2], encoding="utf-8").read()); p.parse(); assert p.root["mcp_servers"]["other"] == {"command": "node"}; assert p.root["mcp_servers"]["ai-harness-rag"] == {"command": "python3", "args": [sys.argv[3], "--db", sys.argv[4]]}; print("ok")' "$PY_TOOL" "$toml_inline2" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
  wf_assert_rc "T7h parser verified inline-parent update (Python 3.9 without tomllib)" 0 "$rc" "$out"
fi

inline2_sum=$(_file_cksum "$toml_inline2")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline2" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T7i toml inline-parent update post-check unchanged" "unchanged" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline2" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_eq "T7j toml inline-parent update second apply unchanged" "unchanged" "$out"
wf_assert_eq "T7k toml inline-parent update second apply preserves exact bytes" "$inline2_sum" "$(_file_cksum "$toml_inline2")"

# Multiline inline table (valid TOML 1.0 via multiline array inside inline table)
toml_inline_multi="${WF_TEST_TMP}/toml_cases/inline_multiline.toml"
printf 'mcp_servers = { other = { command = "node", args = [\n  "other.js"\n] } }\n' > "$toml_inline_multi"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline_multi" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T8a toml multiline-array inline-parent apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T8b toml multiline-array inline-parent outputs updated" "updated" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline_multi" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T8c toml multiline-array inline-parent post-check unchanged" "unchanged" "$out"
wf_assert_contains "T8d toml multiline-array inline-parent preserves other" "$(cat "$toml_inline_multi")" '"other\.js"'

# Comment / multiline string / subtable mcp_servers = { ... } must not trigger top-level inline edit
toml_inline_decoy="${WF_TEST_TMP}/toml_cases/inline_decoy.toml"
printf '# mcp_servers = { fake = 1 }\nnote = """\nmcp_servers = { fake = 2 }\n"""\n[nested]\nmcp_servers = { other = { command = "node" } }\n' > "$toml_inline_decoy"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline_decoy" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T8e toml decoy inline mcp_servers apply exit 0" 0 "$rc" "$out"
wf_assert_contains "T8f toml decoy inline appends top-level section" "$(cat "$toml_inline_decoy")" '^\[mcp_servers\.ai-harness-rag\]$'
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_inline_decoy" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T8g toml decoy inline post-check unchanged" "unchanged" "$out"

# Pre-flight consistency: if output validation fails, check mode must exit 2 (same as apply)
toml_preflight="${WF_TEST_TMP}/toml_cases/preflight.toml"
printf 'mcp_servers = { other = { command = "node" } }\n' > "$toml_preflight"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
def broken_edit(*args, **kwargs):
    return "mcp_servers = { other = { command = \"node\" } }\n[mcp_servers.ai-harness-rag]\ncommand = \"python3\"\n"
mod._edit_inline_mcp_servers = broken_edit
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "$PY_TOOL" "$toml_preflight" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T8h check mode exits 2 if generated TOML would be invalid" 2 "$rc" "$out"

rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
def broken_format(*args, **kwargs):
    return "[mcp_servers.broken\n"
mod._format_toml_section = broken_format
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "$PY_TOOL" "${WF_TEST_TMP}/toml_cases/preflight_missing.toml" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T8i check mode exits 2 on missing target if generated TOML invalid" 2 "$rc" "$out"
wf_assert_eq "T8j preflight check does not create missing file on error" "0" "$([ -e "${WF_TEST_TMP}/toml_cases/preflight_missing.toml" ] && echo 1 || echo 0)"

# B1 regression: array of tables [[other]] with repeated subtable [other.env] across elements
toml_aot="${WF_TEST_TMP}/toml_cases/aot_subtables.toml"
printf '[[other]]\nname = "a"\n[other.env]\nK = "one"\n\n[[other]]\nname = "b"\n[other.env]\nK = "two"\n' > "$toml_aot"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_aot" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T9a toml array-of-tables subtable check exit 0" 0 "$rc" "$out"
wf_assert_eq "T9b toml array-of-tables subtable check outputs mismatch" "mismatch" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_aot" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T9c toml array-of-tables subtable apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T9d toml array-of-tables subtable apply outputs updated" "updated" "$out"

rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
p = mod._TomlParser(open(sys.argv[2], encoding="utf-8").read())
p.parse()
assert p.root["other"] == [
    {"name": "a", "env": {"K": "one"}},
    {"name": "b", "env": {"K": "two"}},
]
assert p.root["mcp_servers"]["ai-harness-rag"] == {
    "command": "python3",
    "args": [sys.argv[3], "--db", sys.argv[4]],
}
print("ok")' "$PY_TOOL" "$toml_aot" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T9e toml array-of-tables preserves both elements and subtables" 0 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_aot" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T9f toml array-of-tables post-apply check exit 0" 0 "$rc" "$out"
wf_assert_eq "T9g toml array-of-tables post-apply check outputs unchanged" "unchanged" "$out"

# Duplicate [other.env] within the SAME [[other]] element must still fail with exit 2
toml_aot_dup="${WF_TEST_TMP}/toml_cases/aot_dup_subtable.toml"
printf '[[other]]\nname = "a"\n[other.env]\nK = "one"\n[other.env]\nK2 = "two"\n' > "$toml_aot_dup"
aot_dup_before=$(_file_cksum "$toml_aot_dup")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_aot_dup" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "T9h toml duplicate subtable in same array element check returns exit 2" 2 "$rc" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_aot_dup" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T9i toml duplicate subtable in same array element apply returns exit 2" 2 "$rc" "$out"
wf_assert_eq "T9j toml duplicate subtable in same array element bytes untouched" "$aot_dup_before" "$(_file_cksum "$toml_aot_dup")"

# Nested array of tables resets child array indices when parent advances
toml_aot_nested="${WF_TEST_TMP}/toml_cases/aot_nested.toml"
printf '[[a]]\n[[a.b]]\n[a.b.c]\nx = 1\n[[a]]\n[[a.b]]\n[a.b.c]\nx = 2\n' > "$toml_aot_nested"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_aot_nested" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T9k toml nested array-of-tables apply exit 0" 0 "$rc" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$toml_aot_nested" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T9l toml nested array-of-tables post-apply check unchanged" "unchanged" "$out"

# B2 regression: invalid date/time values rejected even when tomllib is unavailable
toml_bad_date1="${WF_TEST_TMP}/toml_cases/bad_date_month_day.toml"
printf 'expiry = 2026-99-99\n' > "$toml_bad_date1"
bad_date1_before=$(_file_cksum "$toml_bad_date1")
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "$PY_TOOL" "$toml_bad_date1" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10a invalid date 2026-99-99 check without tomllib returns exit 2" 2 "$rc" "$out"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "apply"]))
' "$PY_TOOL" "$toml_bad_date1" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10b invalid date 2026-99-99 apply without tomllib returns exit 2" 2 "$rc" "$out"
wf_assert_eq "T10c invalid date 2026-99-99 bytes untouched" "$bad_date1_before" "$(_file_cksum "$toml_bad_date1")"

toml_bad_date2="${WF_TEST_TMP}/toml_cases/bad_date_feb30.toml"
printf 'bad_feb = 2026-02-30\n' > "$toml_bad_date2"
bad_date2_before=$(_file_cksum "$toml_bad_date2")
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "$PY_TOOL" "$toml_bad_date2" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10d invalid date 2026-02-30 check without tomllib returns exit 2" 2 "$rc" "$out"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "apply"]))
' "$PY_TOOL" "$toml_bad_date2" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10e invalid date 2026-02-30 apply without tomllib returns exit 2" 2 "$rc" "$out"
wf_assert_eq "T10f invalid date 2026-02-30 bytes untouched" "$bad_date2_before" "$(_file_cksum "$toml_bad_date2")"

toml_bad_time="${WF_TEST_TMP}/toml_cases/bad_time_space.toml"
printf 'bad_dt = 2026-05-27 25:00:00\n' > "$toml_bad_time"
bad_time_before=$(_file_cksum "$toml_bad_time")
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "apply"]))
' "$PY_TOOL" "$toml_bad_time" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10g invalid space-separated datetime apply without tomllib returns exit 2" 2 "$rc" "$out"
wf_assert_eq "T10h invalid space-separated datetime bytes untouched" "$bad_time_before" "$(_file_cksum "$toml_bad_time")"

toml_bad_tz_hr="${WF_TEST_TMP}/toml_cases/bad_tz_hr.toml"
printf 'bad_tz = 2026-05-27T12:00:00+25:00\n' > "$toml_bad_tz_hr"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "$PY_TOOL" "$toml_bad_tz_hr" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10i invalid tz offset hour returns exit 2 without tomllib" 2 "$rc" "$out"

toml_bad_tz_min="${WF_TEST_TMP}/toml_cases/bad_tz_min.toml"
printf 'bad_tz = 2026-05-27T12:00:00-05:60\n' > "$toml_bad_tz_min"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "$PY_TOOL" "$toml_bad_tz_min" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10j invalid tz offset minute returns exit 2 without tomllib" 2 "$rc" "$out"

toml_bad_sec="${WF_TEST_TMP}/toml_cases/bad_sec.toml"
printf 'bad_sec = 12:00:61\n' > "$toml_bad_sec"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "$PY_TOOL" "$toml_bad_sec" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10k invalid second 61 returns exit 2 without tomllib" 2 "$rc" "$out"

toml_valid_dt="${WF_TEST_TMP}/toml_cases/valid_dt.toml"
printf 'leap = 2024-02-29\nspace_dt = 2026-05-27 07:32:00+08:00\nleap_sec = 2026-05-27T23:59:60Z\nlocal_t = 07:32:60.123456\n' > "$toml_valid_dt"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "apply"]))
' "$PY_TOOL" "$toml_valid_dt" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T10l valid date/time/leap-second apply without tomllib returns exit 0" 0 "$rc" "$out"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("rmc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.tomllib = None
sys.exit(mod.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "$PY_TOOL" "$toml_valid_dt" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_eq "T10m valid date/time post-apply check outputs unchanged" "unchanged" "$out"

# =============================================================================
# 3. Security guardrails (exit 3)
# =============================================================================
guard_cfg="${WF_TEST_TMP}/guard/cfg.json"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$guard_cfg" "ai-harness-rag" "${TEST_ROOT}/setup/rag-lib/rag_draft.py" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "S1a reject rag_draft.py (exit 3)" 3 "$rc" "$out"
wf_assert_eq "S1b reject rag_draft.py does not create file" "0" "$([ -e "$guard_cfg" ] && echo 1 || echo 0)"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$guard_cfg" "ai-harness-rag" "${TEST_ROOT}/setup/rag-lib/rag_mcp.py/" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "S1c reject trailing slash on rag_mcp.py (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$guard_cfg" "ai-harness-rag" "relative/rag_mcp.py" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "S1d reject relative rag_mcp_py (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$guard_cfg" "ai-harness-rag" "$VALID_MCP_PY" "relative/db.sqlite" check 2>&1) || rc=$?
wf_assert_rc "S1e reject relative db_path (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$guard_cfg" "ai-harness-rag" "$VALID_MCP_PY" '/tmp/bad"db.sqlite' check 2>&1) || rc=$?
wf_assert_rc "S1f reject double-quote in db_path (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$guard_cfg" "ai-harness-rag" '/tmp/bad\dir/rag_mcp.py' "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "S1g reject backslash in rag_mcp_py (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$guard_cfg" "ai-harness-rag" "$VALID_MCP_PY" "/tmp/bad"$'\t'"db.sqlite" check 2>&1) || rc=$?
wf_assert_rc "S1h reject control char in db_path (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$guard_cfg" "bad/server" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_rc "S1i reject invalid server_name (exit 3)" 3 "$rc" "$out"

# =============================================================================
# 4. Bash wrapper tests (lib/rag-mcp-config.sh)
# =============================================================================
wf_assert_eq "B1a WF_RAG_MCP_SERVER_NAME constant" "ai-harness-rag" "$WF_RAG_MCP_SERVER_NAME"

# Sentinel HOME directory to ensure <home> argument overrides HOME
SENTINEL_HOME="${WF_TEST_TMP}/sentinel-home"
mkdir -p "$SENTINEL_HOME"
TEST_HOME="${WF_TEST_TMP}/test-home"
mkdir -p "$TEST_HOME"

OLD_HOME="$HOME"
export HOME="$SENTINEL_HOME"

cfg_agy=$(wf_rag_mcp_config_path "agy" "$TEST_HOME")
cfg_claude=$(wf_rag_mcp_config_path "claude" "$TEST_HOME")
cfg_codex=$(wf_rag_mcp_config_path "codex" "$TEST_HOME")
wf_assert_eq "B1b agy config path uses TEST_HOME" "${TEST_HOME}/.gemini/config/mcp_config.json" "$cfg_agy"
wf_assert_eq "B1c claude config path uses TEST_HOME" "${TEST_HOME}/.claude.json" "$cfg_claude"
wf_assert_eq "B1d codex config path uses TEST_HOME" "${TEST_HOME}/.codex/config.toml" "$cfg_codex"

# Pre-populate claude config with other fields
printf '{\n  "theme": "dark",\n  "mcpServers": {\n    "existing": {"command": "echo", "args": ["hi"]}\n  }\n}\n' > "$cfg_claude"
claude_hash_before=$(_file_cksum "$cfg_claude")

rc=0
st=$(wf_rag_mcp_state "claude" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "B2a wf_rag_mcp_state claude mismatch exit 0" 0 "$rc" "$st"
wf_assert_eq "B2b wf_rag_mcp_state claude mismatch output" "mismatch" "$st"

rc=0
st=$(wf_rag_mcp_state "codex" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "B2c wf_rag_mcp_state codex missing exit 0" 0 "$rc" "$st"
wf_assert_eq "B2d wf_rag_mcp_state codex missing output" "missing" "$st"

# dry_run=1 with backup=1 on existing claude file -> no modification, no backup created
rc=0
out=$(wf_rag_mcp_apply "claude" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 1 1 2>&1) || rc=$?
wf_assert_rc "B3a dry_run=1 mismatch exit 0" 0 "$rc" "$out"
wf_assert_contains "B3b dry_run=1 prints updated" "$out" '\[DRY-RUN\].*updated'
wf_assert_contains "B3c dry_run=1 backup=1 prints cp -p preview" "$out" '\[DRY-RUN\] cp -p '
claude_hash_after_dry=$(_file_cksum "$cfg_claude")
wf_assert_eq "B3d dry_run=1 preserves claude file hash" "$claude_hash_before" "$claude_hash_after_dry"
bak_count=$(find "$TEST_HOME" -maxdepth 1 -name '.claude.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "B3e dry_run=1 creates no backup file" "0" "$bak_count"

# dry_run=1 on missing codex file -> prints created, creates nothing
rc=0
out=$(wf_rag_mcp_apply "codex" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 1 1 2>&1) || rc=$?
wf_assert_rc "B3f dry_run=1 missing exit 0" 0 "$rc" "$out"
wf_assert_contains "B3g dry_run=1 missing prints created" "$out" '\[DRY-RUN\].*created'
wf_assert_eq "B3h dry_run=1 does not create codex file" "0" "$([ -e "$cfg_codex" ] && echo 1 || echo 0)"

# dry_run=0 with backup=1 on claude -> copies backup (cp -p) and updates claude.json preserving fields
rc=0
out=$(wf_rag_mcp_apply "claude" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 0 1 2>&1) || rc=$?
wf_assert_rc "B4a apply=1 backup=1 claude exit 0" 0 "$rc" "$out"
wf_assert_contains "B4b apply prints BACKUP cp -p" "$out" '\[BACKUP\] cp -p '
wf_assert_contains "B4c apply prints OK updated" "$out" '\[OK\].*updated'
bak_count=$(find "$TEST_HOME" -maxdepth 1 -name '.claude.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "B4d backup=1 created 1 backup copy" "1" "$bak_count"

bak_file=$(find "$TEST_HOME" -maxdepth 1 -name '.claude.json.bak.*' | head -n 1)
wf_assert_eq "B4e backup copy matches pre-update hash" "$claude_hash_before" "$(_file_cksum "$bak_file")"
rc=0
out=$(_py_eval 'import json, sys; d = json.load(open(sys.argv[1])); assert d["theme"] == "dark" and "existing" in d["mcpServers"] and "ai-harness-rag" in d["mcpServers"]; print("ok")' "$cfg_claude" 2>&1) || rc=$?
wf_assert_rc "B4f updated claude.json keeps other fields and servers" 0 "$rc" "$out"

# Second apply with backup=1 -> unchanged, NO new backup created
rc=0
out=$(wf_rag_mcp_apply "claude" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 0 1 2>&1) || rc=$?
wf_assert_rc "B5a second apply exit 0" 0 "$rc" "$out"
wf_assert_contains "B5b second apply outputs unchanged" "$out" '\[OK\] \(unchanged\)'
bak_count2=$(find "$TEST_HOME" -maxdepth 1 -name '.claude.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "B5c second apply creates no extra backup" "1" "$bak_count2"

rc=0
st=$(wf_rag_mcp_state "claude" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 2>&1) || rc=$?
wf_assert_eq "B5d wf_rag_mcp_state now unchanged" "unchanged" "$st"

# dry_run=1 when unchanged & backup=1 -> prints unchanged, no backup preview
rc=0
out=$(wf_rag_mcp_apply "claude" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 1 1 2>&1) || rc=$?
wf_assert_rc "B5e dry_run=1 unchanged exit 0" 0 "$rc" "$out"
wf_assert_contains "B5f dry_run=1 unchanged prints unchanged" "$out" '\[DRY-RUN\].*unchanged'
wf_assert_not_contains "B5g dry_run=1 unchanged skips backup preview" "$out" '\[DRY-RUN\] cp -p'

# Empty rag_root rejected (exit 3) instead of constructing /setup/rag-lib/rag_mcp.py
rc=0
out=$(wf_rag_mcp_state "claude" "$TEST_HOME" "" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "B5h wf_rag_mcp_state rejects empty rag_root (exit 3)" 3 "$rc" "$out"

# Legacy 6-function CLI adapter fallback in temp WORKFLOW_AGENTS_DIR
LEGACY_AGENTS="${WF_TEST_TMP}/legacy-agents"
mkdir -p "$LEGACY_AGENTS"
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'agent_cli6_label() { printf "%s\n" "CLI 6"; }' \
  'agent_cli6_skills_subdir() { printf "%s\n" ".cli6/skills"; }' \
  'agent_cli6_cli_bin() { printf "%s\n" "cli6"; }' \
  'agent_cli6_readonly_cli() { printf "%s\n" "yes"; }' \
  'agent_cli6_readonly_argv() { printf "%s\n" "cli6"; }' \
  'agent_cli6_tier_model() { return 0; }' \
  > "${LEGACY_AGENTS}/cli6.sh"
WORKFLOW_AGENTS_DIR="$LEGACY_AGENTS"
export WORKFLOW_AGENTS_DIR
rc=0
st=$(wf_rag_mcp_state "cli6" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "B6a cli adapter state exit 0" 0 "$rc" "$st"
wf_assert_eq "B6b cli adapter state outputs cli" "cli" "$st"
rc=0
out=$(wf_rag_mcp_apply "cli6" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 0 1 2>&1) || rc=$?
wf_assert_rc "B6c cli adapter apply exit 0" 0 "$rc" "$out"
unset WORKFLOW_AGENTS_DIR

# Invalid config file via wrapper -> exit 2, no backup created
mkdir -p "$(dirname "$cfg_agy")"
printf '{broken\n' > "$cfg_agy"
agy_sum_before=$(_file_cksum "$cfg_agy")
rc=0
st=$(wf_rag_mcp_state "agy" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "B7a wf_rag_mcp_state invalid json returns exit 2" 2 "$rc" "$st"
rc=0
out=$(wf_rag_mcp_apply "agy" "$TEST_HOME" "$TEST_ROOT" "$TEST_DB" 0 1 2>&1) || rc=$?
wf_assert_rc "B7b wf_rag_mcp_apply invalid json returns exit 2" 2 "$rc" "$out"
wf_assert_eq "B7c invalid json bytes untouched by wrapper" "$agy_sum_before" "$(_file_cksum "$cfg_agy")"
agy_bak_count=$(find "$(dirname "$cfg_agy")" -maxdepth 1 -name 'mcp_config.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "B7d invalid json creates no backup" "0" "$agy_bak_count"

# Sentinel HOME untouched
sentinel_entries=$(find "$SENTINEL_HOME" -mindepth 1 | wc -l | tr -d ' ')
wf_assert_eq "B8a sentinel HOME completely untouched" "0" "$sentinel_entries"

export HOME="$OLD_HOME"

# --- T11: Dotted-key duplicate table rejected even without tomllib (R3-B1) ---
DOTTED_DUP_TOML="${TEST_HOME}/dotted_dup.toml"
printf 'a.b = 1\n[a]\nc = 2\n' > "$DOTTED_DUP_TOML"
DOTTED_DUP_HASH_BEFORE=$(cksum "$DOTTED_DUP_TOML")

rc=0
out=$("$PY_BIN" -B -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import rag_mcp_config
rag_mcp_config.tomllib = None
assert rag_mcp_config.tomllib is None
sys.exit(rag_mcp_config.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "check"]))
' "${REPO_ROOT}/lib" "$DOTTED_DUP_TOML" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_eq "T11a dotted-key duplicate table check (no tomllib) exits 2" "2" "$rc"

rc=0
out=$("$PY_BIN" -B -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import rag_mcp_config
rag_mcp_config.tomllib = None
assert rag_mcp_config.tomllib is None
sys.exit(rag_mcp_config.main(["rag_mcp_config.py", "toml", sys.argv[2], "ai-harness-rag", sys.argv[3], sys.argv[4], "apply"]))
' "${REPO_ROOT}/lib" "$DOTTED_DUP_TOML" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_eq "T11b dotted-key duplicate table apply (no tomllib) exits 2" "2" "$rc"
DOTTED_DUP_HASH_AFTER=$(cksum "$DOTTED_DUP_TOML")
wf_assert_eq "T11c dotted-key duplicate table bytes untouched" "$DOTTED_DUP_HASH_BEFORE" "$DOTTED_DUP_HASH_AFTER"

# --- T12: Legal TOML string containing U+2028 preserves line indices (R3-B2) ---
U2028_TOML="${TEST_HOME}/u2028.toml"
"$PY_BIN" -B -I -c '
import sys
content = "banner = \"a\u2028b\"\n[mcp_servers.ai-harness-rag]\ncommand = \"old\"\nargs = []\n[other]\nkeep = true\n"
with open(sys.argv[1], "w", encoding="utf-8") as f:
    f.write(content)
' "$U2028_TOML"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$U2028_TOML" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T12a U+2028 toml check exits 0" "0" "$rc"
wf_assert_eq "T12b U+2028 toml check outputs mismatch" "mismatch" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$U2028_TOML" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_eq "T12c U+2028 toml apply exits 0" "0" "$rc"
wf_assert_eq "T12d U+2028 toml apply outputs updated" "updated" "$out"
wf_assert_contains "T12e U+2028 toml preserves [other]" "$(cat "$U2028_TOML")" "keep = true"
wf_assert_contains "T12f U+2028 toml writes new rag_mcp_py" "$(cat "$U2028_TOML")" "$VALID_MCP_PY"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" toml "$U2028_TOML" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T12g U+2028 toml post-update check outputs unchanged" "unchanged" "$out"

# --- T13: --python-bin option, Windows drive path validation, and WF_TEST_FORCE_WINDOWS ---
pybin_dir="${TEST_HOME}/pybin-cases"
mkdir -p "$pybin_dir"
pybin_json="${pybin_dir}/claude.json"
custom_py_cmd="C:/Python312/python.exe"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "$custom_py_cmd" json "$pybin_json" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T13a json apply with --python-bin exits 0" 0 "$rc" "$out"
wf_assert_eq "T13b json apply with --python-bin outputs created" "created" "$out"
rc=0
out=$(_py_eval 'import json, sys; d = json.load(open(sys.argv[1])); assert d["mcpServers"]["ai-harness-rag"] == {"command": sys.argv[2], "args": [sys.argv[3], "--db", sys.argv[4]]}; print("ok")' "$pybin_json" "$custom_py_cmd" "$VALID_MCP_PY" "$TEST_DB" 2>&1) || rc=$?
wf_assert_rc "T13c json stores custom command from --python-bin" 0 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "$custom_py_cmd" json "$pybin_json" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T13d json check with matching --python-bin is unchanged" "unchanged" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$pybin_json" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T13e json check with default python3 detects mismatch" "mismatch" "$out"

pybin_toml="${pybin_dir}/config.toml"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "C:/Python312/python" toml "$pybin_toml" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T13f toml apply with --python-bin exits 0" 0 "$rc" "$out"
wf_assert_contains "T13g toml writes custom command" "$(cat "$pybin_toml")" '^command = "C:/Python312/python"$'
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "C:/Python312/python" toml "$pybin_toml" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T13h toml check with matching --python-bin is unchanged" "unchanged" "$out"

pybin_inline="${pybin_dir}/inline.toml"
printf 'mcp_servers = { other = { command = "node" } }\n' > "$pybin_inline"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "C:/Python312/python" toml "$pybin_inline" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" apply 2>&1) || rc=$?
wf_assert_rc "T13i inline toml apply with --python-bin exits 0" 0 "$rc" "$out"
wf_assert_contains "T13j inline toml writes custom command" "$(cat "$pybin_inline")" 'command = "C:/Python312/python"'
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "C:/Python312/python" toml "$pybin_inline" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
wf_assert_eq "T13k inline toml check with matching --python-bin is unchanged" "unchanged" "$out"

# Windows drive paths C:/... accepted by rag_mcp_config.py even on POSIX Python
win_check_json="${pybin_dir}/win_paths.json"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "C:/Python312/python" json "$win_check_json" "ai-harness-rag" "C:/Gas/ai-harness/setup/rag-lib/rag_mcp.py" "C:/Gas/rag.sqlite" apply 2>&1) || rc=$?
wf_assert_rc "T13l Windows drive paths accepted in rag_mcp_config.py" 0 "$rc" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "C:/Python312/python" json "$win_check_json" "ai-harness-rag" "C:/Gas/ai-harness/setup/rag-lib/rag_mcp.py" "C:/Gas/rag.sqlite" check 2>&1) || rc=$?
wf_assert_eq "T13m Windows drive paths idempotent unchanged" "unchanged" "$out"

# Reject unsafe --python-bin values (empty, leading -, quote, backslash, control char, $)
for bad_pybin in "" "   " "-bad" 'C:/bad"py' "C:/bad'py" 'C:/bad\py' 'C:/bad$py' 'C:/bad`py' $'C:/bad\tpy'; do
  rc=0
  out=$("$PY_BIN" -B -I "$PY_TOOL" --python-bin "$bad_pybin" json "$pybin_json" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check 2>&1) || rc=$?
  wf_assert_rc "T13n reject unsafe --python-bin (${bad_pybin}) exit 3" 3 "$rc" "$out"
done

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" json "$pybin_json" "ai-harness-rag" "$VALID_MCP_PY" "$TEST_DB" check --python-bin 2>&1) || rc=$?
wf_assert_rc "T13o missing --python-bin arg exits 1" 1 "$rc" "$out"

# WF_TEST_FORCE_WINDOWS=1 in rag-mcp-config.sh with mock cygpath
win_mock_bin="${pybin_dir}/mock-bin"
win_home="${pybin_dir}/win-home"
mkdir -p "$win_mock_bin" "$win_home"
printf '%s\n' \
  '#!/bin/sh' \
  'if [ "${1:-}" = "-m" ]; then shift; fi' \
  'case "${1:-}" in' \
  '  */python3|*/python) printf "C:/Python312/python\n" ;;' \
  '  *) printf "%s\n" "${1:-}" ;;' \
  'esac' > "${win_mock_bin}/cygpath"
chmod +x "${win_mock_bin}/cygpath"

rc=0
out=$(PATH="${win_mock_bin}:${PATH}" WF_TEST_FORCE_WINDOWS=1 wf_rag_mcp_apply "claude" "$win_home" "$TEST_ROOT" "$TEST_DB" 0 0 2>&1) || rc=$?
wf_assert_rc "T13p WF_TEST_FORCE_WINDOWS=1 wf_rag_mcp_apply exits 0" 0 "$rc" "$out"
rc=0
out=$(_py_eval 'import json, sys; d = json.load(open(sys.argv[1])); assert d["mcpServers"]["ai-harness-rag"]["command"] == "C:/Python312/python"; print("ok")' "${win_home}/.claude.json" 2>&1) || rc=$?
wf_assert_rc "T13q WF_TEST_FORCE_WINDOWS=1 writes non-python3 Windows command" 0 "$rc" "$out"
rc=0
out=$(PATH="${win_mock_bin}:${PATH}" WF_TEST_FORCE_WINDOWS=1 wf_rag_mcp_state "claude" "$win_home" "$TEST_ROOT" "$TEST_DB" 2>&1) || rc=$?
wf_assert_eq "T13r WF_TEST_FORCE_WINDOWS=1 wf_rag_mcp_state returns unchanged" "unchanged" "$out"

REAL_HOME_AFTER=$(_real_home_snapshot "$REAL_HOME_ORIG")
wf_assert_eq "B8b real HOME completely untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

wf_test_summary 212
