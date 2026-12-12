#!/usr/bin/env bash
# Automated test suite for D2 safe agent-context MCP config writer (JSON/TOML, Bash wrapper, guardrails)
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning (no heredocs/herestrings)
set -euo pipefail

export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
PY_TOOL="${REPO_ROOT}/lib/ac_mcp_config.py"
AC_MCP_SH="${REPO_ROOT}/lib/ac-mcp-config.sh"
SELF_TEST="${SCRIPT_DIR}/test-ac-mcp-config.sh"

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

PY_BIN=$(wf_test_python)

# Helper using PY_BIN -B -I to inspect or write exact bytes without heredocs
_py_eval() {
  "$PY_BIN" -B -I -c "$1" "${@:2}"
}

_file_cksum() {
  cksum "$1" | awk '{print $1 ":" $2}'
}

# =============================================================================
# 0. Existence, syntax, and no-heredoc checks
# =============================================================================
if [ ! -f "$PY_TOOL" ] || [ ! -f "$AC_MCP_SH" ]; then
  wf_test_fail "T0.1 D2 module files exist" "missing PY_TOOL or AC_MCP_SH"
  wf_test_summary
  exit 1
fi
wf_test_pass "T0.1 D2 module files exist"

# shellcheck source=../lib/ac-mcp-config.sh
source "$AC_MCP_SH"

rc=0
/bin/bash -n "$AC_MCP_SH" >/dev/null 2>&1 || rc=$?
wf_assert_rc "T0.2 lib/ac-mcp-config.sh passes bash -n" 0 "$rc"

if grep -nE '<''<' "$AC_MCP_SH" >/dev/null 2>&1; then
  wf_test_fail "T0.3 lib/ac-mcp-config.sh contains no here-doc/here-string" "found here-doc"
else
  wf_test_pass "T0.3 lib/ac-mcp-config.sh contains no here-doc/here-string"
fi

if grep -nE '<''<' "$SELF_TEST" >/dev/null 2>&1; then
  wf_test_fail "T0.4 tests/test-ac-mcp-config.sh contains no here-doc/here-string" "found here-doc"
else
  wf_test_pass "T0.4 tests/test-ac-mcp-config.sh contains no here-doc/here-string"
fi

# Test fixtures (directory names strictly avoid forbidden words)
AC_ROOT="${WF_TEST_TMP}/ac-repo"
AC_VENV="${WF_TEST_TMP}/ac-venv"
AC_PYTHON="${AC_VENV}/bin/python3"
AC_CFG_CUSTOM="${WF_TEST_TMP}/ac-cfg-custom"
AC_LOCAL_CFG="${WF_TEST_TMP}/ac-local/project.toml"
mkdir -p "${AC_ROOT}/src/agent_context" "${AC_ROOT}/config" "${AC_VENV}/bin" "$AC_CFG_CUSTOM" "$(dirname "$AC_LOCAL_CFG")"
printf '# dummy python\n' > "$AC_PYTHON"
chmod +x "$AC_PYTHON"
printf 'enabled = true\n' > "$AC_LOCAL_CFG"

# =============================================================================
# 1. Three format creation (agy JSON, claude JSON, codex TOML)
# =============================================================================
agy_new="${WF_TEST_TMP}/cases_json/nested/mcp_config.json"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$agy_new" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T1.1 json absent --check exit 0" 0 "$rc" "$out"
wf_assert_eq "T1.2 json absent --check outputs config-absent" "config-absent" "$out"
wf_assert_eq "T1.3 json absent --check does not create file" "0" "$([ -e "$agy_new" ] && echo 1 || echo 0)"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$agy_new" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T1.4 json absent apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T1.5 json absent apply outputs created" "created" "$out"
wf_assert_eq "T1.6 json absent apply creates file" "1" "$([ -f "$agy_new" ] && echo 1 || echo 0)"

rc=0
out=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1]))
e = d["mcpServers"]["agent-context"]
assert e == {
    "command": sys.argv[2],
    "args": ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[3] + "/config"],
    "env": {"PYTHONPATH": sys.argv[3] + "/src"},
}, e
assert "--trust-process-cwd-for" not in str(e)
print("ok")' "$agy_new" "$AC_PYTHON" "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T1.7 json created structure matches contract without --trust-process-cwd-for" 0 "$rc" "$out"

# Empty / whitespace JSON file treated as config-absent
json_empty="${WF_TEST_TMP}/cases_json/empty.json"
printf '  \n\t\n' > "$json_empty"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$json_empty" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T1.8 json empty --check exit 0" 0 "$rc" "$out"
wf_assert_eq "T1.9 json empty --check outputs config-absent" "config-absent" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$json_empty" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T1.10 json empty apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T1.11 json empty apply outputs created" "created" "$out"

# Codex TOML absent -> created
codex_new="${WF_TEST_TMP}/cases_toml/nested/config.toml"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$codex_new" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T1.12 toml absent --check exit 0" 0 "$rc" "$out"
wf_assert_eq "T1.13 toml absent --check outputs config-absent" "config-absent" "$out"
wf_assert_eq "T1.14 toml absent --check creates nothing" "0" "$([ -e "$codex_new" ] && echo 1 || echo 0)"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$codex_new" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T1.15 toml absent apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T1.16 toml absent apply outputs created" "created" "$out"
codex_new_txt=$(cat "$codex_new")
wf_assert_contains "T1.17 toml created has [mcp_servers.agent-context]" "$codex_new_txt" '^\[mcp_servers\.agent-context\]$'
wf_assert_contains "T1.18 toml created has [mcp_servers.agent-context.env]" "$codex_new_txt" '^\[mcp_servers\.agent-context\.env\]$'
wf_assert_not_contains "T1.19 toml created forbids --trust-process-cwd-for" "$codex_new_txt" '[-]-trust-process-cwd-for'

rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("amc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
p = mod._TomlParser(open(sys.argv[2], encoding="utf-8").read())
p.parse()
e = p.root["mcp_servers"]["agent-context"]
assert e == {
    "command": sys.argv[3],
    "args": ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[4] + "/config"],
    "env": {"PYTHONPATH": sys.argv[4] + "/src"},
}, e
print("ok")' "$PY_TOOL" "$codex_new" "$AC_PYTHON" "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T1.20 toml created parses to expected dict" 0 "$rc" "$out"

# =============================================================================
# 2. Optional --ac-config-dir and --ac-local-config
# =============================================================================
json_opts="${WF_TEST_TMP}/cases_json/opts.json"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$json_opts" --ac-python "$AC_PYTHON" --ac-root "${AC_ROOT}/" --ac-config-dir "$AC_CFG_CUSTOM" --ac-local-config "$AC_LOCAL_CFG" 2>&1) || rc=$?
wf_assert_rc "T2.1 json with custom config-dir & local-config exit 0" 0 "$rc" "$out"
rc=0
out=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1]))
e = d["mcpServers"]["agent-context"]
assert e == {
    "command": sys.argv[2],
    "args": ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[3], "--local-config", sys.argv[4]],
    "env": {"PYTHONPATH": sys.argv[5] + "/src"},
}, e
print("ok")' "$json_opts" "$AC_PYTHON" "$AC_CFG_CUSTOM" "$AC_LOCAL_CFG" "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T2.2 json custom args and trailing slash normalized" 0 "$rc" "$out"

toml_opts="${WF_TEST_TMP}/cases_toml/opts.toml"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$toml_opts" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --ac-config-dir "$AC_CFG_CUSTOM" --ac-local-config "$AC_LOCAL_CFG" 2>&1) || rc=$?
wf_assert_rc "T2.3 toml with custom config-dir & local-config exit 0" 0 "$rc" "$out"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("amc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
p = mod._TomlParser(open(sys.argv[2], encoding="utf-8").read())
p.parse()
e = p.root["mcp_servers"]["agent-context"]
assert e["args"] == ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[3], "--local-config", sys.argv[4]]
print("ok")' "$PY_TOOL" "$toml_opts" "$AC_CFG_CUSTOM" "$AC_LOCAL_CFG" 2>&1) || rc=$?
wf_assert_rc "T2.4 toml custom args verified" 0 "$rc" "$out"

# =============================================================================
# 3. Idempotency (unchanged, exact bytes preserved, no backup on unchanged)
# =============================================================================
agy_sum_before=$(_file_cksum "$agy_new")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$agy_new" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T3.1 json idempotent --check exit 0" 0 "$rc" "$out"
wf_assert_eq "T3.2 json idempotent --check outputs unchanged" "unchanged" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$agy_new" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
wf_assert_rc "T3.3 json idempotent apply --backup exit 0" 0 "$rc" "$out"
wf_assert_eq "T3.4 json idempotent apply outputs unchanged" "unchanged" "$out"
wf_assert_eq "T3.5 json unchanged preserves exact bytes" "$agy_sum_before" "$(_file_cksum "$agy_new")"
agy_bak_cnt=$(find "$(dirname "$agy_new")" -maxdepth 1 -name 'mcp_config.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T3.6 json unchanged creates no backup" "0" "$agy_bak_cnt"

codex_sum_before=$(_file_cksum "$codex_new")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$codex_new" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_eq "T3.7 toml idempotent --check outputs unchanged" "unchanged" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$codex_new" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
wf_assert_eq "T3.8 toml idempotent apply outputs unchanged" "unchanged" "$out"
wf_assert_eq "T3.9 toml unchanged preserves exact bytes" "$codex_sum_before" "$(_file_cksum "$codex_new")"
codex_bak_cnt=$(find "$(dirname "$codex_new")" -maxdepth 1 -name 'config.toml.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T3.10 toml unchanged creates no backup" "0" "$codex_bak_cnt"

# =============================================================================
# 4. --dry-run zero writes & zero backups
# =============================================================================
dry_missing="${WF_TEST_TMP}/dry_cases/sub/mcp_config.json"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$dry_missing" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --dry-run --backup 2>&1) || rc=$?
wf_assert_rc "T4.1 --dry-run absent exit 0" 0 "$rc" "$out"
wf_assert_eq "T4.2 --dry-run absent outputs created" "created" "$out"
wf_assert_eq "T4.3 --dry-run absent creates no file" "0" "$([ -e "$dry_missing" ] && echo 1 || echo 0)"
wf_assert_eq "T4.4 --dry-run absent creates no parent dir" "0" "$([ -d "$(dirname "$dry_missing")" ] && echo 1 || echo 0)"

dry_existing="${WF_TEST_TMP}/dry_cases/existing.json"
mkdir -p "$(dirname "$dry_existing")"
printf '{\n  "mcpServers": {\n    "ai-harness-rag": {"command": "python3", "args": ["/x/rag_mcp.py", "--db", "/x/db.sqlite"]}\n  }\n}\n' > "$dry_existing"
dry_ex_sum=$(_file_cksum "$dry_existing")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$dry_existing" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --dry-run --backup 2>&1) || rc=$?
wf_assert_rc "T4.5 --dry-run existing exit 0" 0 "$rc" "$out"
wf_assert_eq "T4.6 --dry-run existing outputs updated" "updated" "$out"
wf_assert_eq "T4.7 --dry-run existing leaves bytes untouched" "$dry_ex_sum" "$(_file_cksum "$dry_existing")"
dry_bak_cnt=$(find "$(dirname "$dry_existing")" -maxdepth 1 -name 'existing.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T4.8 --dry-run creates no backup" "0" "$dry_bak_cnt"

# =============================================================================
# 5. Coexistence with ai-harness-rag & --backup
# =============================================================================
coex_json="${WF_TEST_TMP}/coex/claude.json"
mkdir -p "$(dirname "$coex_json")"
printf '{\n  "numStartups": 7,\n  "projects": {\n    "/repo/p": {\n      "mcpServers": {\n        "local": {"command": "node", "args": ["l.js"]}\n      }\n    }\n  },\n  "mcpServers": {\n    "ai-harness-rag": {"command": "python3", "args": ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/k.sqlite"]},\n    "other-mcp": {"command": "npx", "args": ["-y", "other"]}\n  }\n}\n' > "$coex_json"
coex_json_before=$(_file_cksum "$coex_json")

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$coex_json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T5.1 json existing without AC --check exit 0" 0 "$rc" "$out"
wf_assert_eq "T5.2 json existing without AC --check outputs missing" "missing" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$coex_json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
wf_assert_rc "T5.3 json coexist apply --backup exit 0" 0 "$rc" "$out"
wf_assert_eq "T5.4 json coexist apply outputs updated" "updated" "$out"

coex_json_bak=$(find "$(dirname "$coex_json")" -maxdepth 1 -name 'claude.json.bak.*' | head -n 1)
wf_assert_ne "T5.5 json --backup created .bak file" "" "$coex_json_bak"
wf_assert_eq "T5.6 json backup matches pre-update cksum" "$coex_json_before" "$(_file_cksum "$coex_json_bak")"

rc=0
out=$(_py_eval 'import json, sys
d = json.load(open(sys.argv[1]))
assert d["numStartups"] == 7
assert d["projects"]["/repo/p"]["mcpServers"]["local"] == {"command": "node", "args": ["l.js"]}
assert d["mcpServers"]["ai-harness-rag"] == {"command": "python3", "args": ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/k.sqlite"]}
assert d["mcpServers"]["other-mcp"] == {"command": "npx", "args": ["-y", "other"]}
assert d["mcpServers"]["agent-context"] == {
    "command": sys.argv[2],
    "args": ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[3] + "/config"],
    "env": {"PYTHONPATH": sys.argv[3] + "/src"},
}
print("ok")' "$coex_json" "$AC_PYTHON" "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T5.7 json preserves ai-harness-rag and all other keys" 0 "$rc" "$out"

# TOML coexistence (standard sections + comments + CRLF + inline mcp_servers)
coex_toml="${WF_TEST_TMP}/coex/config.toml"
printf '# Top comment\nmodel = "gpt-5"\n\n# Keep RAG intact\n[mcp_servers.ai-harness-rag]\ncommand = "python3"\nargs = ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/k.sqlite"]\n\n[tui]\ncolor = true\n' > "$coex_toml"
coex_toml_before_txt=$(cat "$coex_toml")
coex_toml_before_sum=$(_file_cksum "$coex_toml")

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$coex_toml" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_eq "T5.8 toml existing without AC --check outputs missing" "missing" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$coex_toml" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
wf_assert_rc "T5.9 toml coexist apply --backup exit 0" 0 "$rc" "$out"
wf_assert_eq "T5.10 toml coexist apply outputs updated" "updated" "$out"

coex_toml_bak=$(find "$(dirname "$coex_toml")" -maxdepth 1 -name 'config.toml.bak.*' | head -n 1)
wf_assert_ne "T5.11 toml --backup created .bak file" "" "$coex_toml_bak"
wf_assert_eq "T5.12 toml backup matches pre-update cksum" "$coex_toml_before_sum" "$(_file_cksum "$coex_toml_bak")"

rc=0
out=$(_py_eval 'import sys
actual = open(sys.argv[1], encoding="utf-8").read()
prefix = sys.argv[2] + "\n"
assert actual.startswith(prefix), f"prefix mismatch:\n{actual!r}"
print("ok")' "$coex_toml" "$coex_toml_before_txt" 2>&1) || rc=$?
wf_assert_rc "T5.13 toml preserves existing sections and comments byte-for-byte" 0 "$rc" "$out"

rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("amc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
p = mod._TomlParser(open(sys.argv[2], encoding="utf-8").read())
p.parse()
assert p.root["mcp_servers"]["ai-harness-rag"] == {"command": "python3", "args": ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/k.sqlite"]}
assert p.root["mcp_servers"]["agent-context"]["command"] == sys.argv[3]
assert p.root["mcp_servers"]["agent-context"]["env"] == {"PYTHONPATH": sys.argv[4] + "/src"}
assert p.root["tui"] == {"color": True}
print("ok")' "$PY_TOOL" "$coex_toml" "$AC_PYTHON" "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T5.14 toml parsed contains both ai-harness-rag and agent-context" 0 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$coex_toml" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_eq "T5.15 toml coexist post-apply --check outputs unchanged" "unchanged" "$out"

# TOML inline parent table coexistence
coex_inline="${WF_TEST_TMP}/coex/inline.toml"
printf 'mcp_servers = { "ai-harness-rag" = { command = "python3", args = ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/k.sqlite"] } }\n' > "$coex_inline"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$coex_inline" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T5.16 toml inline mcp_servers apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T5.17 toml inline mcp_servers outputs updated" "updated" "$out"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("amc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
p = mod._TomlParser(open(sys.argv[2], encoding="utf-8").read())
p.parse()
assert p.root["mcp_servers"]["ai-harness-rag"]["command"] == "python3"
assert p.root["mcp_servers"]["agent-context"]["env"] == {"PYTHONPATH": sys.argv[3] + "/src"}
print("ok")' "$PY_TOOL" "$coex_inline" "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T5.18 toml inline preserves ai-harness-rag and adds agent-context" 0 "$rc" "$out"

# TOML CRLF preservation
coex_crlf="${WF_TEST_TMP}/coex/crlf.toml"
_py_eval 'import sys; open(sys.argv[1], "wb").write(b"# crlf\r\n[mcp_servers.ai-harness-rag]\r\ncommand = \"python3\"\r\nargs = [\"/opt/rag/rag_mcp.py\", \"--db\", \"/opt/rag/k.sqlite\"]\r\n")' "$coex_crlf"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$coex_crlf" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T5.19 toml crlf apply exit 0" 0 "$rc" "$out"
rc=0
out=$(_py_eval 'import sys; data = open(sys.argv[1], "rb").read(); assert b"\r\n" in data; stripped = data.replace(b"\r\n", b""); assert b"\n" not in stripped and b"\r" not in stripped; print("ok")' "$coex_crlf" 2>&1) || rc=$?
wf_assert_rc "T5.20 toml crlf preserves CRLF on every line" 0 "$rc" "$out"

# JSON symlink target write
json_real="${WF_TEST_TMP}/coex/real_dir/cfg.json"
json_link="${WF_TEST_TMP}/coex/link_cfg.json"
mkdir -p "$(dirname "$json_real")"
printf '{"keep": true}\n' > "$json_real"
ln -s "$json_real" "$json_link"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$json_link" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T5.21 json symlink apply exit 0" 0 "$rc" "$out"
wf_assert_eq "T5.22 json symlink remains symlink" "1" "$([ -L "$json_link" ] && echo 1 || echo 0)"
rc=0
out=$(_py_eval 'import json, sys; d = json.load(open(sys.argv[1])); assert d["keep"] is True and d["mcpServers"]["agent-context"]["command"] == sys.argv[2]; print("ok")' "$json_real" "$AC_PYTHON" 2>&1) || rc=$?
wf_assert_rc "T5.23 json symlink writes to real target" 0 "$rc" "$out"

# =============================================================================
# 6. Paths with spaces (JSON & TOML)
# =============================================================================
SP_ROOT="${WF_TEST_TMP}/dir with spaces/ac root"
SP_PY="${WF_TEST_TMP}/dir with spaces/py venv/bin/python3"
SP_CFG="${WF_TEST_TMP}/dir with spaces/my cfg"
SP_LOC="${WF_TEST_TMP}/dir with spaces/local cfg.toml"
mkdir -p "${SP_ROOT}/src" "${SP_ROOT}/config" "$(dirname "$SP_PY")" "$SP_CFG"
printf '# sp py\n' > "$SP_PY"
printf 'local = true\n' > "$SP_LOC"

sp_json="${WF_TEST_TMP}/dir with spaces/mcp_config.json"
sp_toml="${WF_TEST_TMP}/dir with spaces/config.toml"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$sp_json" --ac-python "$SP_PY" --ac-root "$SP_ROOT" --ac-config-dir "$SP_CFG" --ac-local-config "$SP_LOC" 2>&1) || rc=$?
wf_assert_rc "T6.1 json paths with spaces apply exit 0" 0 "$rc" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$sp_json" --ac-python "$SP_PY" --ac-root "$SP_ROOT" --ac-config-dir "$SP_CFG" --ac-local-config "$SP_LOC" --check 2>&1) || rc=$?
wf_assert_eq "T6.2 json paths with spaces post-check unchanged" "unchanged" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$sp_toml" --ac-python "$SP_PY" --ac-root "$SP_ROOT" --ac-config-dir "$SP_CFG" --ac-local-config "$SP_LOC" 2>&1) || rc=$?
wf_assert_rc "T6.3 toml paths with spaces apply exit 0" 0 "$rc" "$out"
rc=0
out=$(_py_eval 'import importlib.util, sys
spec = importlib.util.spec_from_file_location("amc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
p = mod._TomlParser(open(sys.argv[2], encoding="utf-8").read())
p.parse()
e = p.root["mcp_servers"]["agent-context"]
assert e["command"] == sys.argv[3]
assert e["args"] == ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[4], "--local-config", sys.argv[5]]
assert e["env"] == {"PYTHONPATH": sys.argv[6] + "/src"}
print("ok")' "$PY_TOOL" "$sp_toml" "$SP_PY" "$SP_CFG" "$SP_LOC" "$SP_ROOT" 2>&1) || rc=$?
wf_assert_rc "T6.4 toml paths with spaces round-trip verified" 0 "$rc" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$sp_toml" --ac-python "$SP_PY" --ac-root "$SP_ROOT" --ac-config-dir "$SP_CFG" --ac-local-config "$SP_LOC" --check 2>&1) || rc=$?
wf_assert_eq "T6.5 toml paths with spaces post-check unchanged" "unchanged" "$out"

# =============================================================================
# 7. Conflict detection (never silently overwrites)
# =============================================================================
conf_json="${WF_TEST_TMP}/conflict/mcp_config.json"
mkdir -p "$(dirname "$conf_json")"
printf '{\n  "mcpServers": {\n    "agent-context": {\n      "command": "/other/bin/python",\n      "args": ["-m", "agent_context.cli", "mcp"],\n      "env": {"PYTHONPATH": "/other/src"}\n    }\n  }\n}\n' > "$conf_json"
conf_json_sum=$(_file_cksum "$conf_json")

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$conf_json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T7.1 json conflict --check exit 0" 0 "$rc" "$out"
wf_assert_eq "T7.2 json conflict --check outputs conflict" "conflict" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$conf_json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T7.3 json conflict apply exits 4" 4 "$rc" "$out"
wf_assert_contains "T7.4 json conflict apply reports conflict" "$out" "conflict"
wf_assert_eq "T7.5 json conflict apply leaves file untouched" "$conf_json_sum" "$(_file_cksum "$conf_json")"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$conf_json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --dry-run --backup 2>&1) || rc=$?
wf_assert_rc "T7.6a json conflict --dry-run --backup exits 0" 0 "$rc" "$out"
wf_assert_eq "T7.6b json conflict --dry-run --backup outputs updated" "updated" "$out"
wf_assert_eq "T7.6c json conflict --dry-run --backup leaves file untouched" "$conf_json_sum" "$(_file_cksum "$conf_json")"
conf_dry_bak=$(find "$(dirname "$conf_json")" -maxdepth 1 -name 'mcp_config.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T7.6d json conflict --dry-run creates no backup" "0" "$conf_dry_bak"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$conf_json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
wf_assert_rc "T7.6e json conflict apply --backup exits 0" 0 "$rc" "$out"
wf_assert_eq "T7.6f json conflict apply --backup outputs updated" "updated" "$out"
conf_json_bak=$(find "$(dirname "$conf_json")" -maxdepth 1 -name 'mcp_config.json.bak.*' | head -n 1)
wf_assert_ne "T7.7 json conflict apply --backup creates backup" "" "$conf_json_bak"
wf_assert_eq "T7.7b json conflict backup preserves original bytes" "$conf_json_sum" "$(_file_cksum "$conf_json_bak")"
wf_assert_eq "T7.8 json conflict post-backup --check outputs unchanged" "unchanged" "$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$conf_json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check)"

conf_toml="${WF_TEST_TMP}/conflict/config.toml"
printf '[mcp_servers.agent-context]\ncommand = "python3"\nargs = ["-m", "agent_context.cli", "mcp"]\n\n[mcp_servers.agent-context.env]\nPYTHONPATH = "/other/src"\n' > "$conf_toml"
conf_toml_sum=$(_file_cksum "$conf_toml")

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T7.9 toml conflict --check exit 0" 0 "$rc" "$out"
wf_assert_eq "T7.10 toml conflict --check outputs conflict" "conflict" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T7.11 toml conflict apply exits 4" 4 "$rc" "$out"
wf_assert_eq "T7.12 toml conflict apply leaves file untouched" "$conf_toml_sum" "$(_file_cksum "$conf_toml")"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
wf_assert_rc "T7.12b toml conflict apply --backup exits 0" 0 "$rc" "$out"
wf_assert_eq "T7.12c toml conflict apply --backup outputs updated" "updated" "$out"
conf_toml_bak=$(find "$(dirname "$conf_toml")" -maxdepth 1 -name 'config.toml.bak.*' | head -n 1)
wf_assert_ne "T7.12d toml conflict apply --backup creates backup" "" "$conf_toml_bak"
wf_assert_eq "T7.12e toml conflict backup preserves original bytes" "$conf_toml_sum" "$(_file_cksum "$conf_toml_bak")"
wf_assert_eq "T7.12f toml conflict post-backup --check outputs unchanged" "unchanged" "$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check)"

# TOML unexpected subtable under agent-context -> conflict without --backup, clean replace with --backup
conf_toml_sub="${WF_TEST_TMP}/conflict/subtable.toml"
printf '[mcp_servers.agent-context]\ncommand = "%s"\nargs = ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", "%s/config"]\n\n[mcp_servers.agent-context.env]\nPYTHONPATH = "%s/src"\n\n[mcp_servers.agent-context.extra]\nk = 1\n' "$AC_PYTHON" "$AC_ROOT" "$AC_ROOT" > "$conf_toml_sub"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml_sub" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_eq "T7.13 toml unexpected subtable detected as conflict" "conflict" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml_sub" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
wf_assert_rc "T7.14 toml unexpected subtable --backup exits 0" 0 "$rc" "$out"
wf_assert_eq "T7.15 toml unexpected subtable post-backup --check unchanged" "unchanged" "$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml_sub" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check)"

# TOML inline table conflict with --backup
conf_toml_inline="${WF_TEST_TMP}/conflict/inline.toml"
printf 'mcp_servers = { "ai-harness-rag" = { command = "python3", args = ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/k.sqlite"] }, "agent-context" = { command = "/old/py", args = ["-m", "agent_context.cli", "mcp"], env = { PYTHONPATH = "/old/src" } } }\n' > "$conf_toml_inline"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml_inline" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T7.16 toml inline conflict without --backup exits 4" 4 "$rc" "$out"
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml_inline" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
wf_assert_rc "T7.17 toml inline conflict --backup exits 0" 0 "$rc" "$out"
wf_assert_eq "T7.18 toml inline conflict post-backup --check unchanged" "unchanged" "$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$conf_toml_inline" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check)"

# TOML inline table multiple dotted keys (keep at start/middle/end/interleaved/none)
_assert_inline_multi_case() {
  local tag="$1"
  local content="$2"
  local expect_keep="$3"
  local cfg="${WF_TEST_TMP}/conflict/${tag}.toml"
  local out rc

  printf '%s\n' "$content" > "$cfg"

  rc=0
  out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$cfg" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
  wf_assert_eq "${tag} --check outputs conflict" "conflict" "$out"

  rc=0
  out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$cfg" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
  wf_assert_rc "${tag} without --backup exits 4" 4 "$rc" "$out"

  rc=0
  out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$cfg" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --backup 2>&1) || rc=$?
  wf_assert_rc "${tag} --backup exits 0" 0 "$rc" "$out"
  wf_assert_eq "${tag} --backup outputs updated" "updated" "$out"

  rc=0
  out=$(_py_eval 'import importlib.util, sys
try:
    import tomllib
except ImportError:
    tomllib = None
raw = open(sys.argv[2], encoding="utf-8").read()
spec = importlib.util.spec_from_file_location("amc", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
p = mod._TomlParser(raw)
p.parse()
roots = [p.root]
if tomllib is not None:
    roots.append(tomllib.loads(raw))
exp_ac = {
    "command": sys.argv[3],
    "args": ["-B", "-m", "agent_context.cli", "mcp", "--config-dir", sys.argv[4] + "/config"],
    "env": {"PYTHONPATH": sys.argv[4] + "/src"},
}
for r in roots:
    ms = r["mcp_servers"]
    assert ms["agent-context"] == exp_ac, ms
    if sys.argv[5] == "1":
        assert ms["keep"] == {"command": "rag"}, ms
    else:
        assert list(ms.keys()) == ["agent-context"], ms
print("ok")' "$PY_TOOL" "$cfg" "$AC_PYTHON" "$AC_ROOT" "$expect_keep" 2>&1) || rc=$?
  wf_assert_rc "${tag} produces valid TOML preserving keep" 0 "$rc" "$out"

  out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$cfg" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || true
  wf_assert_eq "${tag} post-backup --check unchanged" "unchanged" "$out"
}

_assert_inline_multi_case "T7.19_keep_start" 'mcp_servers = {keep={command="rag"}, agent-context.command="old", agent-context.args=["mcp"], agent-context.env.PYTHONPATH="/old/src"}' "1"
_assert_inline_multi_case "T7.20_keep_middle" 'mcp_servers = {agent-context.command="old", keep={command="rag"}, agent-context.args=["mcp"]}' "1"
_assert_inline_multi_case "T7.21_keep_end" 'mcp_servers = {agent-context.command="old", agent-context.args=["mcp"], keep={command="rag"}}' "1"
_assert_inline_multi_case "T7.22_all_removed" 'mcp_servers = {agent-context.command="old", agent-context.args=["mcp"]}' "0"
_assert_inline_multi_case "T7.23_interleaved" 'mcp_servers = {agent-context.command="old", agent-context.args=["mcp"], keep={command="rag"}, agent-context.env.PYTHONPATH="/old/src"}' "1"

# =============================================================================
# 8. Invalid existing config files -> exit 2, untouched
# =============================================================================
bad_json="${WF_TEST_TMP}/bad/bad.json"
mkdir -p "$(dirname "$bad_json")"
printf '{broken json\n' > "$bad_json"
bad_json_sum=$(_file_cksum "$bad_json")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$bad_json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T8.1 invalid json exits 2" 2 "$rc" "$out"
wf_assert_eq "T8.2 invalid json untouched" "$bad_json_sum" "$(_file_cksum "$bad_json")"

bad_toml="${WF_TEST_TMP}/bad/bad.toml"
printf '[mcp_servers.broken\ncommand = "x"\n' > "$bad_toml"
bad_toml_sum=$(_file_cksum "$bad_toml")
rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format toml --config-path "$bad_toml" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" 2>&1) || rc=$?
wf_assert_rc "T8.3 invalid toml exits 2" 2 "$rc" "$out"
wf_assert_eq "T8.4 invalid toml untouched" "$bad_toml_sum" "$(_file_cksum "$bad_toml")"

# =============================================================================
# 9. Security guardrails & invalid CLI arguments
# =============================================================================
guard_cfg="${WF_TEST_TMP}/guard/cfg.json"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format xml --config-path "$guard_cfg" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T9.1 reject unsupported format (exit 1)" 1 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "$AC_PYTHON" 2>&1) || rc=$?
wf_assert_rc "T9.2 reject missing --ac-root (exit 1)" 1 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "python3" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T9.3 reject bare python3 (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "/usr/bin/python3" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T9.4 reject system /usr/bin/python3 (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "relative/cfg.json" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T9.5 reject relative config-path (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "$AC_PYTHON" --ac-root "relative/ac" --check 2>&1) || rc=$?
wf_assert_rc "T9.6 reject relative ac-root (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "-bad/python" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T9.7 reject leading dash in ac-python (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --ac-config-dir "/tmp/bad"$'\t'"cfg" --check 2>&1) || rc=$?
wf_assert_rc "T9.8 reject control char in ac-config-dir (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --ac-local-config "/tmp/--trust-process-cwd-for/cfg.toml" --check 2>&1) || rc=$?
wf_assert_rc "T9.9 reject --trust-process-cwd-for in path (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "$AC_PYTHON" --ac-root "/tmp/my-rebuild-dir" --check 2>&1) || rc=$?
wf_assert_rc "T9.10 reject rebuild keyword in ac-root (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "$AC_PYTHON" --ac-root "/tmp/my-reconcile-dir" --check 2>&1) || rc=$?
wf_assert_rc "T9.11 reject reconcile keyword in ac-root (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "$AC_PYTHON" --ac-root "/tmp/my-index-dir" --check 2>&1) || rc=$?
wf_assert_rc "T9.12 reject index keyword in ac-root (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --ac-python "$AC_PYTHON" --ac-root "/tmp/my-worker-dir" --check 2>&1) || rc=$?
wf_assert_rc "T9.13 reject worker keyword in ac-root (exit 3)" 3 "$rc" "$out"

rc=0
out=$("$PY_BIN" -B -I "$PY_TOOL" --format json --config-path "$guard_cfg" --server-name "bad/name" --ac-python "$AC_PYTHON" --ac-root "$AC_ROOT" --check 2>&1) || rc=$?
wf_assert_rc "T9.14 reject invalid server-name (exit 3)" 3 "$rc" "$out"

wf_assert_eq "T9.15 guardrail checks did not create guard_cfg" "0" "$([ -e "$guard_cfg" ] && echo 1 || echo 0)"

# =============================================================================
# 10. Bash wrapper tests (lib/ac-mcp-config.sh)
# =============================================================================
wf_assert_eq "T10.1 WF_AC_MCP_SERVER_NAME constant" "agent-context" "$WF_AC_MCP_SERVER_NAME"

SENTINEL_HOME="${WF_TEST_TMP}/sentinel-home"
TEST_HOME="${WF_TEST_TMP}/test-home"
mkdir -p "$SENTINEL_HOME" "$TEST_HOME"

OLD_HOME="$HOME"
export HOME="$SENTINEL_HOME"

p_agy=$(wf_ac_mcp_config_path "agy" "$TEST_HOME")
p_claude=$(wf_ac_mcp_config_path "claude" "$TEST_HOME")
p_codex=$(wf_ac_mcp_config_path "codex" "$TEST_HOME")
wf_assert_eq "T10.2 agy config path uses TEST_HOME" "${TEST_HOME}/.gemini/config/mcp_config.json" "$p_agy"
wf_assert_eq "T10.3 claude config path uses TEST_HOME" "${TEST_HOME}/.claude.json" "$p_claude"
wf_assert_eq "T10.4 codex config path uses TEST_HOME" "${TEST_HOME}/.codex/config.toml" "$p_codex"

# Status when unconfigured (both ac_root and ac_python empty) -> unconfigured (exit 0)
rc=0
st=$(wf_ac_mcp_status "claude" "$TEST_HOME" "" "" 2>&1) || rc=$?
wf_assert_rc "T10.5 wf_ac_mcp_status unconfigured exit 0" 0 "$rc" "$st"
wf_assert_eq "T10.6 wf_ac_mcp_status unconfigured outputs unconfigured" "unconfigured" "$st"

# Check with empty ac_root rejected (exit 3)
rc=0
out=$(wf_ac_mcp_check "claude" "$TEST_HOME" "" "$AC_PYTHON" 2>&1) || rc=$?
wf_assert_rc "T10.7 wf_ac_mcp_check rejects empty ac_root (exit 3)" 3 "$rc" "$out"

# Pre-populate claude with ai-harness-rag
printf '{\n  "theme": "dark",\n  "mcpServers": {\n    "ai-harness-rag": {"command": "python3", "args": ["/opt/rag/rag_mcp.py", "--db", "/opt/rag/k.sqlite"]}\n  }\n}\n' > "$p_claude"
p_claude_before=$(_file_cksum "$p_claude")

rc=0
st=$(wf_ac_mcp_check "claude" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" 2>&1) || rc=$?
wf_assert_rc "T10.8 wf_ac_mcp_check claude missing exit 0" 0 "$rc" "$st"
wf_assert_eq "T10.9 wf_ac_mcp_check claude outputs missing" "missing" "$st"

rc=0
st=$(wf_ac_mcp_status "codex" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" 2>&1) || rc=$?
wf_assert_rc "T10.10 wf_ac_mcp_status codex config-absent exit 0" 0 "$rc" "$st"
wf_assert_eq "T10.11 wf_ac_mcp_status codex outputs config-absent" "config-absent" "$st"

# dry_run=1 backup=1 -> no write, no backup
rc=0
out=$(wf_ac_mcp_apply "claude" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "" "" 1 1 2>&1) || rc=$?
wf_assert_rc "T10.12 wf_ac_mcp_apply dry_run=1 exit 0" 0 "$rc" "$out"
wf_assert_contains "T10.13 dry_run=1 prints updated" "$out" '\[DRY-RUN\].*updated'
wf_assert_eq "T10.14 dry_run=1 preserves claude hash" "$p_claude_before" "$(_file_cksum "$p_claude")"
bak_cnt=$(find "$TEST_HOME" -maxdepth 1 -name '.claude.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T10.15 dry_run=1 creates no backup" "0" "$bak_cnt"

# dry_run=0 backup=1 -> backup + update preserving ai-harness-rag
rc=0
out=$(wf_ac_mcp_apply "claude" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "" "" 0 1 2>&1) || rc=$?
wf_assert_rc "T10.16 wf_ac_mcp_apply claude exit 0" 0 "$rc" "$out"
wf_assert_contains "T10.17 apply outputs OK updated" "$out" '\[OK\].*updated'
bak_cnt=$(find "$TEST_HOME" -maxdepth 1 -name '.claude.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T10.18 apply backup=1 created 1 backup" "1" "$bak_cnt"

# Second apply -> unchanged, no second backup
rc=0
out=$(wf_ac_mcp_apply "claude" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "" "" 0 1 2>&1) || rc=$?
wf_assert_rc "T10.19 second apply exit 0" 0 "$rc" "$out"
wf_assert_contains "T10.20 second apply outputs unchanged" "$out" '\[OK\] \(unchanged\)'
bak_cnt2=$(find "$TEST_HOME" -maxdepth 1 -name '.claude.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T10.21 second apply creates no extra backup" "1" "$bak_cnt2"

# Apply agy and codex
rc=0
out=$(wf_ac_mcp_apply "agy" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "$AC_CFG_CUSTOM" "$AC_LOCAL_CFG" 0 0 2>&1) || rc=$?
wf_assert_rc "T10.22 wf_ac_mcp_apply agy exit 0" 0 "$rc" "$out"
wf_assert_eq "T10.23 wf_ac_mcp_status agy unchanged" "unchanged" "$(wf_ac_mcp_status "agy" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "$AC_CFG_CUSTOM" "$AC_LOCAL_CFG")"

rc=0
out=$(wf_ac_mcp_apply "codex" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "$AC_CFG_CUSTOM" "$AC_LOCAL_CFG" 0 0 2>&1) || rc=$?
wf_assert_rc "T10.24 wf_ac_mcp_apply codex exit 0" 0 "$rc" "$out"
wf_assert_eq "T10.25 wf_ac_mcp_status codex unchanged" "unchanged" "$(wf_ac_mcp_status "codex" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "$AC_CFG_CUSTOM" "$AC_LOCAL_CFG")"

# Conflict via wrapper -> without backup exit 4, with backup previews & updates cleanly
rc=0
out=$(wf_ac_mcp_apply "agy" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "" "" 0 0 2>&1) || rc=$?
wf_assert_rc "T10.26 wf_ac_mcp_apply conflict (no backup) returns exit 4" 4 "$rc" "$out"
wf_assert_eq "T10.27 wf_ac_mcp_status shows conflict" "conflict" "$(wf_ac_mcp_status "agy" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON")"
rc=0
out=$(wf_ac_mcp_apply "agy" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "" "" 1 1 2>&1) || rc=$?
wf_assert_rc "T10.27b wf_ac_mcp_apply conflict (dry_run=1 backup=1) exits 0" 0 "$rc" "$out"
wf_assert_contains "T10.27c dry_run=1 backup=1 previews backup" "$out" '\[DRY-RUN\] cp -p'
wf_assert_contains "T10.27d dry_run=1 backup=1 previews updated" "$out" '\[DRY-RUN\].*updated'
wf_assert_eq "T10.27e dry_run=1 backup=1 keeps conflict state" "conflict" "$(wf_ac_mcp_status "agy" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON")"
rc=0
out=$(wf_ac_mcp_apply "agy" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "" "" 0 1 2>&1) || rc=$?
wf_assert_rc "T10.27f wf_ac_mcp_apply conflict (backup=1) exits 0" 0 "$rc" "$out"
wf_assert_contains "T10.27g wf_ac_mcp_apply conflict (backup=1) outputs updated" "$out" '\[OK\].*updated'
wf_assert_eq "T10.27h post-backup status becomes unchanged" "unchanged" "$(wf_ac_mcp_status "agy" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON")"

# Legacy CLI-only adapter fallback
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
st=$(wf_ac_mcp_check "cli6" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" 2>&1) || rc=$?
wf_assert_rc "T10.28 cli adapter check exit 0" 0 "$rc" "$st"
wf_assert_eq "T10.29 cli adapter check outputs cli" "cli" "$st"
rc=0
out=$(wf_ac_mcp_apply "cli6" "$TEST_HOME" "$AC_ROOT" "$AC_PYTHON" "" "" 0 0 2>&1) || rc=$?
wf_assert_rc "T10.30 cli adapter apply exit 0" 0 "$rc" "$out"
unset WORKFLOW_AGENTS_DIR

# Invalid JSON via wrapper -> exit 2, untouched, no backup
bad_wrap_home="${WF_TEST_TMP}/bad-wrap-home"
mkdir -p "${bad_wrap_home}/.gemini/config"
bad_wrap_cfg="${bad_wrap_home}/.gemini/config/mcp_config.json"
printf '{broken\n' > "$bad_wrap_cfg"
bad_wrap_sum=$(_file_cksum "$bad_wrap_cfg")
rc=0
out=$(wf_ac_mcp_check "agy" "$bad_wrap_home" "$AC_ROOT" "$AC_PYTHON" 2>&1) || rc=$?
wf_assert_rc "T10.31 wf_ac_mcp_check invalid json exits 2" 2 "$rc" "$out"
rc=0
out=$(wf_ac_mcp_apply "agy" "$bad_wrap_home" "$AC_ROOT" "$AC_PYTHON" "" "" 0 1 2>&1) || rc=$?
wf_assert_rc "T10.32 wf_ac_mcp_apply invalid json exits 2" 2 "$rc" "$out"
wf_assert_eq "T10.33 invalid json untouched by wrapper" "$bad_wrap_sum" "$(_file_cksum "$bad_wrap_cfg")"
bad_wrap_bak=$(find "$(dirname "$bad_wrap_cfg")" -maxdepth 1 -name 'mcp_config.json.bak.*' | wc -l | tr -d ' ')
wf_assert_eq "T10.34 invalid json creates no backup" "0" "$bad_wrap_bak"

# Sentinel HOME untouched
sentinel_entries=$(find "$SENTINEL_HOME" -mindepth 1 | wc -l | tr -d ' ')
wf_assert_eq "T10.35 sentinel HOME completely untouched" "0" "$sentinel_entries"

export HOME="$OLD_HOME"

REAL_HOME_AFTER=$(_real_home_snapshot "$REAL_HOME_ORIG")
wf_assert_eq "T10.36 real HOME completely untouched" "$REAL_HOME_BEFORE" "$REAL_HOME_AFTER"

wf_test_summary 195
