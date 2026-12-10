#!/usr/bin/env bash
# Three-party isolated end-to-end verification (workflow + ai-harness RAG + agent-context AC)
# Compatible with macOS /bin/bash 3.2; intentionally NOT registered in tests/run-all.sh (requires Python 3.14 venv).
set -euo pipefail

SCRIPT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -P "${SCRIPT_DIR}/.." && pwd)
SELF_SCRIPT="${SCRIPT_DIR}/e2e-three-party.sh"

INVOKE_PLANNER="${REPO_ROOT}/teamwork-workflow/skill/scripts/invoke-planner.sh"
INVOKE_AUDITOR="${REPO_ROOT}/teamwork-workflow/skill/scripts/invoke-auditor.sh"
COMMON_LIB="${REPO_ROOT}/lib/workflow-common.sh"

AC_ROOT="${AC_ROOT:-/Users/eason/playground/project/agent-context-mcp-server}"
AC_PY="${AC_PY:-/Users/eason/.cache/agent-context-py314-venv/bin/python}"
AI_HARNESS_ROOT="${AI_HARNESS_ROOT:-/Users/eason/playground/external/ai-harness}"

# shellcheck source=helpers.sh
source "${SCRIPT_DIR}/helpers.sh"

E2E_SCRATCH_BASE="${REPO_ROOT}/.scratch"
E2E_TMP=""
cleanup() {
  if [ -n "${E2E_TMP:-}" ] && [ -d "${E2E_TMP}" ]; then
    chmod -R u+w "${E2E_TMP}" 2>/dev/null || true
    rm -rf "${E2E_TMP}"
  fi
  rmdir "${E2E_SCRATCH_BASE}" 2>/dev/null || true
}

mkdir -p "${E2E_SCRATCH_BASE}"
E2E_TMP=$(mktemp -d "${E2E_SCRATCH_BASE}/e2e-XXXXXX") || exit 1
trap cleanup EXIT

# Isolate completely from user's real $HOME and workflow/rag/ac environment
mkdir -p "${E2E_TMP}/home/.config/agent-context"
export HOME="${E2E_TMP}/home"
unset WORKFLOW_HOME
unset WORKFLOW_CONFIG
unset XDG_CONFIG_HOME
unset WORKFLOW_AGENTS_DIR
unset WORKFLOW_RAG_HARNESS_ROOT
unset WORKFLOW_RAG_DB
unset WORKFLOW_AC_ROOT
unset WORKFLOW_AC_PYTHON
unset WORKFLOW_AC_CONFIG_DIR
unset WORKFLOW_AC_LOCAL_CONFIG

# --- Pre-checks ---
if [ ! -f "$COMMON_LIB" ]; then
  wf_test_fail "P0.1 lib/workflow-common.sh exists" "missing: ${COMMON_LIB}"
  wf_test_summary
  exit 1
fi
# shellcheck source=../lib/workflow-common.sh
source "$COMMON_LIB"

wf_test_pass "P0.1 lib/workflow-common.sh loaded"

rc=0
/bin/bash -n "$SELF_SCRIPT" >/dev/null 2>&1 || rc=$?
wf_assert_rc "P0.2 tests/e2e-three-party.sh passes bash -n" 0 "$rc"

if grep -nE '<''<' "$SELF_SCRIPT" >/dev/null 2>&1; then
  wf_test_fail "P0.3 tests/e2e-three-party.sh contains no heredoc/herestring" "found heredoc/herestring"
else
  wf_test_pass "P0.3 tests/e2e-three-party.sh contains no heredoc/herestring"
fi

if [ ! -x "$INVOKE_PLANNER" ] || [ ! -x "$INVOKE_AUDITOR" ]; then
  wf_test_fail "P0.4 planner/auditor entry scripts exist and are executable" "missing or not executable"
  wf_test_summary
  exit 1
fi
wf_test_pass "P0.4 planner/auditor entry scripts exist and are executable"

if [ ! -d "$AC_ROOT" ] || [ ! -d "${AC_ROOT}/src/agent_context" ]; then
  wf_test_fail "P0.5 AC_ROOT exists with src/agent_context" "invalid AC_ROOT=${AC_ROOT}"
  wf_test_summary
  exit 1
fi
wf_test_pass "P0.5 AC_ROOT exists with src/agent_context"

if [ ! -x "$AC_PY" ]; then
  wf_test_fail "P0.6 AC_PY executable exists" "missing or not executable: ${AC_PY}"
  wf_test_summary
  exit 1
fi
wf_test_pass "P0.6 AC_PY executable exists"

if ! wf_rag_harness_ok "$AI_HARNESS_ROOT"; then
  wf_test_fail "P0.7 AI_HARNESS_ROOT has rag_mcp.py and tw_adapter.py" "invalid AI_HARNESS_ROOT=${AI_HARNESS_ROOT}"
  wf_test_summary
  exit 1
fi
wf_test_pass "P0.7 AI_HARNESS_ROOT has rag_mcp.py and tw_adapter.py"

# --- Prepare isolated fixtures in $E2E_TMP ---
E2E_RAG_DB="${E2E_TMP}/rag.sqlite"
E2E_AC_CFG_DIR="${E2E_TMP}/ac-config"
E2E_AC_STATE_DIR="${E2E_TMP}/ac-state"
E2E_AC_DB="${E2E_AC_STATE_DIR}/memory.db"
E2E_AC_LOCAL_CFG="${E2E_TMP}/home/.config/agent-context/sources.local.yaml"
E2E_BIN="${E2E_TMP}/bin"
E2E_WORKDIR="${E2E_TMP}/workdir"
E2E_CFG="${E2E_TMP}/roles.conf"
E2E_REQUEST="${E2E_TMP}/request.md"
E2E_CONTEXT="${E2E_TMP}/context.md"
E2E_MILESTONES="${E2E_TMP}/milestones.md"
E2E_AUDIT="${E2E_TMP}/audit.md"
E2E_CLAUDE_ENV="${E2E_TMP}/claude-env.log"
E2E_CLAUDE_PROMPT="${E2E_TMP}/claude-prompt.log"
E2E_CODEX_ENV="${E2E_TMP}/codex-env.log"
E2E_CODEX_PROMPT="${E2E_TMP}/codex-prompt.log"

mkdir -p "$E2E_AC_CFG_DIR" "$E2E_AC_STATE_DIR" "$E2E_BIN" "$E2E_WORKDIR"
git -C "$E2E_WORKDIR" init -q

# Copy shipped AC YAML policies/ranker into isolated $E2E_TMP/ac-config
cp "${AC_ROOT}/config/source-policies.yaml" "${E2E_AC_CFG_DIR}/source-policies.yaml"
cp "${AC_ROOT}/config/metadata-overrides.yaml" "${E2E_AC_CFG_DIR}/metadata-overrides.yaml"
cp "${AC_ROOT}/config/ranker.yaml" "${E2E_AC_CFG_DIR}/ranker.yaml"

# Write isolated sources.local.yaml inside isolated $HOME
printf '%s\n' \
  'roots: []' \
  'scan_roots: []' \
  'discovered_sources: []' \
  "state_dir: ${E2E_AC_STATE_DIR}" \
  "db_path: ${E2E_AC_DB}" \
  > "$E2E_AC_LOCAL_CFG"

# Create minimal read-only fixture DBs via Python sqlite3 (no CLI subcommands called)
PYTHONPATH="${AC_ROOT}/src" "$AC_PY" -B -c '
import json, sqlite3, sys
from pathlib import Path
from agent_context.store import schema

rag_db = Path(sys.argv[1])
ac_db = Path(sys.argv[2])

rconn = sqlite3.connect(str(rag_db))
rconn.execute("CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
rconn.execute(
    "CREATE TABLE docs (project TEXT NOT NULL, doc_id TEXT NOT NULL, path TEXT NOT NULL, "
    "title TEXT NOT NULL, document_type TEXT NOT NULL, status TEXT NOT NULL, owner TEXT NOT NULL, "
    "sources_json TEXT NOT NULL, supersedes_json TEXT NOT NULL, fm_json TEXT NOT NULL, "
    "PRIMARY KEY (project, doc_id))"
)
rconn.execute(
    "CREATE TABLE chunk_meta (chunk_id TEXT PRIMARY KEY, project TEXT NOT NULL, doc_id TEXT NOT NULL, "
    "ord INTEGER NOT NULL, kind TEXT NOT NULL, heading TEXT NOT NULL, text TEXT NOT NULL, attrs_json TEXT NOT NULL)"
)
rconn.execute(
    "CREATE VIRTUAL TABLE chunks USING fts5(chunk_id UNINDEXED, tokens_text, tokenize=\"unicode61 tokenchars \x27_\x27\")"
)
rconn.execute("INSERT INTO meta(key, value) VALUES (?, ?)", ("engine", json.dumps("ai-harness-rag")))
rconn.execute("INSERT INTO meta(key, value) VALUES (?, ?)", ("schema_version", json.dumps(1)))
rconn.execute(
    "INSERT INTO docs(project, doc_id, path, title, document_type, status, owner, sources_json, supersedes_json, fm_json) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
    ("e2e", "E2E-01", "docs/e2e-01.md", "E2E Rule", "spec", "approved", "team", "[]", "[]", "{}"),
)
rconn.execute(
    "INSERT INTO chunk_meta(chunk_id, project, doc_id, ord, kind, heading, text, attrs_json) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
    ("e2e:E2E-01#0", "e2e", "E2E-01", 0, "section", "Rule", "Read-only RAG fixture entry.", "{}"),
)
rconn.execute(
    "INSERT INTO chunks(chunk_id, tokens_text) VALUES (?, ?)",
    ("e2e:E2E-01#0", "read only rag fixture entry"),
)
rconn.commit()
rconn.close()

aconn = sqlite3.connect(str(ac_db))
aconn.execute("PRAGMA journal_mode=WAL")
aconn.execute("PRAGMA foreign_keys=ON")
schema.create_schema(aconn)
aconn.execute(
    "UPDATE meta SET index_generation = 1, last_clean_generation = 1, "
    "last_reconcile_completed_at = ?, last_reconcile_status = ?",
    ("2026-12-01T00:00:00+00:00", "succeeded"),
)
aconn.execute(
    "INSERT INTO source_roots (source_root_id, kind, last_enum_status, last_enum_at) VALUES (?, ?, ?, ?)",
    ("approved-memory", "approved_memory", "ok", "2026-12-01T00:00:00+00:00"),
)
aconn.execute(
    "INSERT INTO documents (source_root_id, relative_path, canonical_path, source_kind, "
    "size, mtime_ns, content_hash, ingest_fingerprint, content_group_id, project_id, "
    "ownership_status, ownership_evidence, authority, lifecycle, scope, "
    "configured_retrieval_policy, effective_retrieval_policy, metadata_basis, "
    "memory_type, doc_timestamp, doc_timestamp_source, title, summary, indexed_at) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
    (
        "approved-memory", "test-rule.md", "/tmp/e2e/test-rule.md", "approved_memory",
        64, 1, "sha256:e2e", "fp-e2e", "cg-e2e", None,
        "global", "root_kind", "approved", "active", "global",
        "auto-body", "auto-body", "{}",
        None, None, None, "test rule", "test constraint", "2026-12-01T00:00:00+00:00",
    ),
)
aconn.execute(
    "INSERT INTO chunks (source_root_id, relative_path, ordinal, heading_path, text, start_line, end_line) "
    "VALUES (?, ?, ?, ?, ?, ?, ?)",
    ("approved-memory", "test-rule.md", 0, "[]", "test constraint for planner e2e", 1, 1),
)
aconn.commit()
aconn.execute("PRAGMA wal_checkpoint(TRUNCATE)")
aconn.close()
' "$E2E_RAG_DB" "$E2E_AC_DB"

# Create isolated roles.conf (planner=claude, auditor=codex, plus RAG & AC settings)
wf_cfg_write_rag_ac \
  "$E2E_CFG" \
  "$REPO_ROOT" \
  "agy,claude,codex" \
  "agy" \
  "claude" \
  "codex" \
  "codex" \
  "teamwork-workflow" \
  "$AI_HARNESS_ROOT" \
  "$E2E_RAG_DB" \
  "$AC_ROOT" \
  "$AC_PY" \
  "$E2E_AC_CFG_DIR" \
  ""

# Request and context inputs for planner/auditor
printf '%s\n' \
  '## 目標' \
  '驗證三方唯讀上下文調度端到端流程。' \
  '' \
  '## 非目標' \
  '不修改任何持久化狀態。' \
  '' \
  '## 邊界條件與限制' \
  '嚴格唯讀。' \
  '' \
  '## 可驗證驗收標準' \
  'AC-1 雙層指引注入且無副作用。' \
  > "$E2E_REQUEST"

printf '%s\n' '# Context Map' 'Read-only E2E context snapshot.' > "$E2E_CONTEXT"

# Stub claude CLI (stdout mode): captures env + full prompt, emits minimal valid milestones.md
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'if [ -n "${E2E_CLAUDE_ENV:-}" ]; then' \
  '  {' \
  '    printf '\''WORKFLOW_RAG_HARNESS_ROOT=%s\n'\'' "${WORKFLOW_RAG_HARNESS_ROOT:-__UNSET__}"' \
  '    printf '\''WORKFLOW_RAG_DB=%s\n'\'' "${WORKFLOW_RAG_DB:-__UNSET__}"' \
  '    printf '\''WORKFLOW_AC_ROOT=%s\n'\'' "${WORKFLOW_AC_ROOT:-__UNSET__}"' \
  '    printf '\''WORKFLOW_AC_PYTHON=%s\n'\'' "${WORKFLOW_AC_PYTHON:-__UNSET__}"' \
  '    printf '\''WORKFLOW_AC_CONFIG_DIR=%s\n'\'' "${WORKFLOW_AC_CONFIG_DIR:-__UNSET__}"' \
  '    printf '\''WORKFLOW_AC_LOCAL_CONFIG=%s\n'\'' "${WORKFLOW_AC_LOCAL_CONFIG:-__UNSET__}"' \
  '  } > "$E2E_CLAUDE_ENV"' \
  'fi' \
  'seen_dd=0' \
  'for arg in "$@"; do' \
  '  if [ "$seen_dd" -eq 1 ]; then' \
  '    if [ -n "${E2E_CLAUDE_PROMPT:-}" ]; then' \
  '      printf '\''%s'\'' "$arg" > "$E2E_CLAUDE_PROMPT"' \
  '    fi' \
  '  elif [ "$arg" = "--" ]; then' \
  '    seen_dd=1' \
  '  fi' \
  'done' \
  'printf '\''%s\n'\'' \' \
  '  '\''## 規劃總覽'\'' \' \
  '  '\''E2E stub plan.'\'' \' \
  '  '\'''\'' \' \
  '  '\''## 介面契約與共用規範'\'' \' \
  '  '\''Read-only RAG + AC.'\'' \' \
  '  '\'''\'' \' \
  '  '\''## 里程碑清單'\'' \' \
  '  '\''### M1: E2E Verification'\'' \' \
  '  '\''- **目標**：驗證三方唯讀調度'\'' \' \
  '  '\''- **子任務**：'\'' \' \
  '  '\''  - [ ] 確認指引注入與無副作用'\'' \' \
  '  '\''- **自動化驗收指令**：`echo ok`'\'' \' \
  '  '\'''\'' \' \
  '  '\''## 平行工作軌與風險控管'\'' \' \
  '  '\''None.'\''' \
  > "${E2E_BIN}/claude"
chmod +x "${E2E_BIN}/claude"

# Stub codex CLI (file mode via -o <output>): captures env + full prompt, writes minimal valid audit.md
printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'out_file=""' \
  'if [ -n "${E2E_CODEX_ENV:-}" ]; then' \
  '  {' \
  '    printf '\''WORKFLOW_RAG_HARNESS_ROOT=%s\n'\'' "${WORKFLOW_RAG_HARNESS_ROOT:-__UNSET__}"' \
  '    printf '\''WORKFLOW_RAG_DB=%s\n'\'' "${WORKFLOW_RAG_DB:-__UNSET__}"' \
  '    printf '\''WORKFLOW_AC_ROOT=%s\n'\'' "${WORKFLOW_AC_ROOT:-__UNSET__}"' \
  '    printf '\''WORKFLOW_AC_PYTHON=%s\n'\'' "${WORKFLOW_AC_PYTHON:-__UNSET__}"' \
  '    printf '\''WORKFLOW_AC_CONFIG_DIR=%s\n'\'' "${WORKFLOW_AC_CONFIG_DIR:-__UNSET__}"' \
  '    printf '\''WORKFLOW_AC_LOCAL_CONFIG=%s\n'\'' "${WORKFLOW_AC_LOCAL_CONFIG:-__UNSET__}"' \
  '  } > "$E2E_CODEX_ENV"' \
  'fi' \
  'seen_dd=0' \
  'while [ "$#" -gt 0 ]; do' \
  '  if [ "$seen_dd" -eq 0 ]; then' \
  '    if [ "$1" = "--" ]; then' \
  '      seen_dd=1' \
  '      shift' \
  '      continue' \
  '    elif [ "$1" = "-o" ] && [ "$#" -ge 2 ]; then' \
  '      out_file="$2"' \
  '      shift 2' \
  '      continue' \
  '    fi' \
  '  else' \
  '    if [ -n "${E2E_CODEX_PROMPT:-}" ]; then' \
  '      printf '\''%s'\'' "$1" > "$E2E_CODEX_PROMPT"' \
  '    fi' \
  '  fi' \
  '  shift' \
  'done' \
  'if [ -n "$out_file" ]; then' \
  '  mkdir -p "$(dirname "$out_file")"' \
  '  printf '\''%s\n'\'' \' \
  '    '\''1. 審查範圍與依據：M1 E2E'\'' \' \
  '    '\''2. 驗收標準逐項核對：通過'\'' \' \
  '    '\''3. 問題清單'\'' \' \
  '    '\''- [阻塞] 無'\'' \' \
  '    '\''4. 未驗證項目與原因：無'\'' \' \
  '    '\''審計結論：通過'\'' \' \
  '    > "$out_file"' \
  'fi' \
  > "${E2E_BIN}/codex"
chmod +x "${E2E_BIN}/codex"

# Helper to compute deterministic SHA-256 snapshot of ac-config dir
snapshot_dir_hashes() {
  local dir="$1"
  (
    cd "$dir"
    LC_ALL=C find . -type f | LC_ALL=C sort | while IFS= read -r rel; do
      shasum -a 256 "$rel"
    done
  )
}

# Helper to compute deterministic SHA-256 snapshot of ac_root (all files excluding .git)
snapshot_tree_sha256() {
  local root_dir="$1"
  "$AC_PY" -B -c '
import hashlib, os, sys
root = sys.argv[1]
h = hashlib.sha256()
for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = sorted(d for d in dirnames if d != ".git")
    for fname in sorted(filenames):
        fpath = os.path.join(dirpath, fname)
        rel = os.path.relpath(fpath, root)
        h.update(rel.encode("utf-8", errors="surrogateescape") + b"\0")
        if os.path.islink(fpath):
            h.update(b"L:" + os.readlink(fpath).encode("utf-8", errors="surrogateescape") + b"\0")
        elif os.path.isfile(fpath):
            fh = hashlib.sha256()
            with open(fpath, "rb") as f:
                while True:
                    chunk = f.read(65536)
                    if not chunk:
                        break
                    fh.update(chunk)
            h.update(b"F:" + fh.hexdigest().encode("ascii") + b"\0")
print(h.hexdigest())
' "$root_dir"
}

# --- Capture pre-execution hashes and git status (for E5) ---
PRE_RAG_HASH=$(shasum -a 256 "$E2E_RAG_DB" | awk '{print $1}')
PRE_AC_CFG_HASHES=$(snapshot_dir_hashes "$E2E_AC_CFG_DIR")
PRE_AC_DB_HASH=$(shasum -a 256 "$E2E_AC_DB" | awk '{print $1}')
PRE_AC_ROOT_HASH=$(snapshot_tree_sha256 "$AC_ROOT")
PRE_AC_GIT_STATUS=$(git -C "$AC_ROOT" status --porcelain)

# ============================================================
# E1: Real invoke-planner.sh with isolated roles.conf & stub claude
# ============================================================
rc=0
e1_out=$(PATH="${E2E_BIN}:${PATH}" \
  E2E_CLAUDE_ENV="$E2E_CLAUDE_ENV" \
  E2E_CLAUDE_PROMPT="$E2E_CLAUDE_PROMPT" \
  "$INVOKE_PLANNER" \
  --config "$E2E_CFG" \
  --workdir "$E2E_WORKDIR" \
  --request "$E2E_REQUEST" \
  --context "$E2E_CONTEXT" \
  --output "$E2E_MILESTONES" 2>&1) || rc=$?
wf_assert_rc "E1.1 invoke-planner.sh exits 0" 0 "$rc" "$e1_out"

e1_prompt=$(cat "$E2E_CLAUDE_PROMPT" 2>/dev/null || true)
e1_env=$(cat "$E2E_CLAUDE_ENV" 2>/dev/null || true)
wf_assert_contains "E1.2 planner prompt contains Read-Only RAG Context Guidance:" "$e1_prompt" 'Read-Only RAG Context Guidance:'
wf_assert_contains "E1.3 planner prompt contains Read-Only Local Memory Context Guidance:" "$e1_prompt" 'Read-Only Local Memory Context Guidance:'
wf_assert_contains "E1.4 planner prompt contains search_context, get_context" "$e1_prompt" 'search_context, get_context'
wf_assert_contains "E1.5 planner prompt contains agent_context.cli workflow planner --text TEXT" "$e1_prompt" 'agent_context\.cli workflow planner --text TEXT'

e1_rag_line=$(grep -nF 'Read-Only RAG Context Guidance:' "$E2E_CLAUDE_PROMPT" | head -n 1 | cut -d: -f1 || true)
e1_ac_line=$(grep -nF 'Read-Only Local Memory Context Guidance:' "$E2E_CLAUDE_PROMPT" | head -n 1 | cut -d: -f1 || true)
e1_order_ok=0
if [ -n "$e1_rag_line" ] && [ -n "$e1_ac_line" ] && [ "$e1_rag_line" -lt "$e1_ac_line" ]; then
  e1_order_ok=1
fi
wf_assert_eq "E1.6 planner prompt places RAG guidance strictly before AC guidance" "1" "$e1_order_ok"
wf_assert_contains "E1.7 planner exports isolated WORKFLOW_RAG_DB" "$e1_env" "^WORKFLOW_RAG_DB=${E2E_RAG_DB}$"
wf_assert_contains "E1.8 planner exports WORKFLOW_AC_CONFIG_DIR" "$e1_env" "^WORKFLOW_AC_CONFIG_DIR=${E2E_AC_CFG_DIR}$"

# ============================================================
# E2: Real invoke-auditor.sh with isolated roles.conf & stub codex
# ============================================================
rc=0
e2_out=$(PATH="${E2E_BIN}:${PATH}" \
  E2E_CODEX_ENV="$E2E_CODEX_ENV" \
  E2E_CODEX_PROMPT="$E2E_CODEX_PROMPT" \
  "$INVOKE_AUDITOR" \
  --mode milestone \
  --milestone M1 \
  --round 1 \
  --config "$E2E_CFG" \
  --workdir "$E2E_WORKDIR" \
  --request "$E2E_REQUEST" \
  --milestones "$E2E_MILESTONES" \
  --output "$E2E_AUDIT" 2>&1) || rc=$?
wf_assert_rc "E2.1 invoke-auditor.sh exits 0" 0 "$rc" "$e2_out"

e2_prompt=$(cat "$E2E_CODEX_PROMPT" 2>/dev/null || true)
e2_env=$(cat "$E2E_CODEX_ENV" 2>/dev/null || true)
wf_assert_contains "E2.2 auditor prompt contains Read-Only RAG Context Guidance:" "$e2_prompt" 'Read-Only RAG Context Guidance:'
wf_assert_contains "E2.3 auditor prompt contains Read-Only Local Memory Context Guidance:" "$e2_prompt" 'Read-Only Local Memory Context Guidance:'
wf_assert_contains "E2.4 auditor prompt contains search_context, get_context" "$e2_prompt" 'search_context, get_context'
wf_assert_contains "E2.5 auditor prompt contains agent_context.cli workflow auditor --report FILE" "$e2_prompt" 'agent_context\.cli workflow auditor --report FILE'

e2_rag_line=$(grep -nF 'Read-Only RAG Context Guidance:' "$E2E_CODEX_PROMPT" | head -n 1 | cut -d: -f1 || true)
e2_ac_line=$(grep -nF 'Read-Only Local Memory Context Guidance:' "$E2E_CODEX_PROMPT" | head -n 1 | cut -d: -f1 || true)
e2_order_ok=0
if [ -n "$e2_rag_line" ] && [ -n "$e2_ac_line" ] && [ "$e2_rag_line" -lt "$e2_ac_line" ]; then
  e2_order_ok=1
fi
wf_assert_eq "E2.6 auditor prompt places RAG guidance strictly before AC guidance" "1" "$e2_order_ok"
wf_assert_contains "E2.7 auditor exports isolated WORKFLOW_RAG_DB" "$e2_env" "^WORKFLOW_RAG_DB=${E2E_RAG_DB}$"
wf_assert_contains "E2.8 auditor exports WORKFLOW_AC_CONFIG_DIR" "$e2_env" "^WORKFLOW_AC_CONFIG_DIR=${E2E_AC_CFG_DIR}$"

# ============================================================
# E3: Real agent_context.cli workflow planner --text "test"
# ============================================================
E3_OUT_FILE="${E2E_TMP}/e3-stdout.txt"
E3_ERR_FILE="${E2E_TMP}/e3-stderr.txt"
rc=0
PYTHONPATH="${AC_ROOT}/src" "$AC_PY" -B -m agent_context.cli workflow planner --text "test" --config-dir "$E2E_AC_CFG_DIR" \
  > "$E3_OUT_FILE" 2> "$E3_ERR_FILE" || rc=$?
wf_assert_rc "E3.1 agent_context.cli workflow planner exits 0" 0 "$rc" "$(cat "$E3_ERR_FILE" 2>/dev/null || true)"
wf_assert_eq "E3.2 agent_context.cli workflow planner produces empty stderr" "" "$(cat "$E3_ERR_FILE" 2>/dev/null || true)"

e3_json_check=$("$AC_PY" -B -c '
import json, sys
raw = open(sys.argv[1], "r", encoding="utf-8").read()
lines = raw.splitlines()
if len(lines) != 1:
    print(f"BAD_LINES:{len(lines)}")
    sys.exit(0)
data = json.loads(lines[0])
ok = data.get("ok") is True
role = data.get("role")
constraints = data.get("payload", {}).get("constraints", [])
has_hit = isinstance(constraints, list) and len(constraints) >= 1
print(f"OK={ok};ROLE={role};HIT={has_hit}")
' "$E3_OUT_FILE" 2>&1 || true)
wf_assert_eq "E3.3 stdout is single-line JSON with ok==true, role==planner, and >=1 constraint hit" "OK=True;ROLE=planner;HIT=True" "$e3_json_check"

# ============================================================
# E4: Real agent_context.cli workflow sentinel exits 64
# ============================================================
rc=0
e4_out=$(PYTHONPATH="${AC_ROOT}/src" "$AC_PY" -B -m agent_context.cli workflow sentinel --config-dir "$E2E_AC_CFG_DIR" 2>&1) || rc=$?
wf_assert_rc "E4.1 agent_context.cli workflow sentinel exits 64" 64 "$rc" "$e4_out"

# ============================================================
# E5: Zero side-effect verification (SHA-256 + git status)
# ============================================================
POST_RAG_HASH=$(shasum -a 256 "$E2E_RAG_DB" | awk '{print $1}')
POST_AC_CFG_HASHES=$(snapshot_dir_hashes "$E2E_AC_CFG_DIR")
POST_AC_DB_HASH=$(shasum -a 256 "$E2E_AC_DB" | awk '{print $1}')
POST_AC_ROOT_HASH=$(snapshot_tree_sha256 "$AC_ROOT")
POST_AC_GIT_STATUS=$(git -C "$AC_ROOT" status --porcelain)

wf_assert_eq "E5.1 rag.sqlite SHA-256 unchanged" "$PRE_RAG_HASH" "$POST_RAG_HASH"
wf_assert_eq "E5.2 ac-config directory SHA-256 hashes unchanged" "$PRE_AC_CFG_HASHES" "$POST_AC_CFG_HASHES"
wf_assert_eq "E5.3 AC memory.db SHA-256 unchanged" "$PRE_AC_DB_HASH" "$POST_AC_DB_HASH"
wf_assert_eq "E5.4 AC_ROOT full tree SHA-256 unchanged" "$PRE_AC_ROOT_HASH" "$POST_AC_ROOT_HASH"
wf_assert_eq "E5.5 AC_ROOT git status --porcelain unchanged" "$PRE_AC_GIT_STATUS" "$POST_AC_GIT_STATUS"

# ============================================================
# E6: Verify script contains no rebuild/reconcile/index/worker subcommand calls
# ============================================================
e6_hits=$(grep -nE '(agent_context\.cli|tw_adapter|rag_mcp).*(re''build|re''concile|in''dex|work''er)' "$SELF_SCRIPT" || true)
wf_assert_eq "E6.1 script invokes no rebuild/reconcile/index/worker subcommands" "" "$e6_hits"

wf_test_summary 33
