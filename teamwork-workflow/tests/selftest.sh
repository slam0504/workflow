#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL_DIR="$ROOT_DIR/skill"
SCRIPTS_DIR="$SKILL_DIR/scripts"

PASS=0
FAIL=0

pass() {
  echo "[PASS] $1"
  PASS=$((PASS + 1))
}

fail() {
  echo "[FAIL] $1" >&2
  FAIL=$((FAIL + 1))
}

assert_ok() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then
    pass "$desc"
  else
    fail "$desc"
  fi
}

assert_fail() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then
    fail "$desc (expected failure, got exit 0)"
  else
    pass "$desc"
  fi
}

# 1. SKILL.md frontmatter & required files
assert_ok "SKILL.md exists" test -s "$SKILL_DIR/SKILL.md"
assert_ok "SKILL.md has name: teamwork-workflow" grep -q '^name: teamwork-workflow$' "$SKILL_DIR/SKILL.md"
assert_ok "SKILL.md has description" grep -q '^description:' "$SKILL_DIR/SKILL.md"

for rel in \
  "../teamwork-spec.md" \
  "./references/runtime-adapters.md" \
  "./references/roles.md" \
  "./references/artifacts.md" \
  "./references/audit-checklist.md" \
  "./scripts/init-run.sh" \
  "./scripts/invoke-claude-planner.sh" \
  "./scripts/invoke-claude-auditor.sh" \
  "./scripts/check-artifacts.sh" \
  "./scripts/check-stale.sh"
do
  assert_ok "Referenced path exists: $rel" test -s "$SKILL_DIR/$rel"
done

# 1b. SKILL.md stays host-agnostic (no AGY-only tool names or tier names)
assert_fail "SKILL.md has no hardcoded invoke_subagent" grep -q 'invoke_subagent' "$SKILL_DIR/SKILL.md"
assert_fail "SKILL.md has no hardcoded ask_question" grep -q 'ask_question' "$SKILL_DIR/SKILL.md"
assert_fail "SKILL.md has no hardcoded flash_lite" grep -q 'flash_lite' "$SKILL_DIR/SKILL.md"
assert_fail "skill dir has no codex reference" grep -rqi codex "$SKILL_DIR"
assert_fail "teamwork-spec has no codex reference" grep -qi codex "$ROOT_DIR/teamwork-spec.md"

# 2. Shell syntax check
for sh_file in "$SCRIPTS_DIR"/*.sh "$ROOT_DIR/tests/selftest.sh"; do
  assert_ok "bash -n $(basename "$sh_file")" bash -n "$sh_file"
done

# 3. Functional tests in isolated temp dir
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

RUN_DIR="$TMP_DIR/run-demo"
REPO_DIR="$TMP_DIR/repo-demo"
mkdir -p "$REPO_DIR"

assert_ok "init-run.sh creates run dir" bash "$SCRIPTS_DIR/init-run.sh" "$RUN_DIR" "demo-topic" "$REPO_DIR"
assert_ok "request.md passes check-artifacts" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$RUN_DIR/request.md"
assert_ok "progress.md created" test -s "$RUN_DIR/progress.md"

# 4. milestones.md validation (valid & invalid)
cat > "$RUN_DIR/milestones.md" <<'EOF'
# Milestones: demo-topic

## 規劃總覽
Demo

## 介面契約與共用規範
Demo

## 里程碑清單

### M1: Core
- **目標**：Build core

## 平行工作軌與風險控管
Demo
EOF
assert_ok "valid milestones.md passes" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones.md"

cat > "$RUN_DIR/milestones-bad.md" <<'EOF'
# Milestones: bad
## 規劃總覽
## 介面契約與共用規範
## 里程碑清單
沒有 M1 標題
## 平行工作軌與風險控管
EOF
assert_fail "milestones.md without ### M1: fails" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-bad.md"

# 5. handover.md validation (valid & invalid)
cat > "$RUN_DIR/handover.md" <<'EOF'
# Handover: Gen 1 -> 2
## 已完成里程碑與證據
- M1
## 未完成里程碑
- M2
## 當前工作樹與環境狀態
- clean
## 已知地雷與決策紀錄
- none
## 下一步精確指令
1. Run M2
EOF
assert_ok "valid handover.md passes" bash "$SCRIPTS_DIR/check-artifacts.sh" handover "$RUN_DIR/handover.md"

cat > "$RUN_DIR/handover-bad.md" <<'EOF'
# Handover: incomplete
## 已完成里程碑與證據
EOF
assert_fail "incomplete handover.md fails" bash "$SCRIPTS_DIR/check-artifacts.sh" handover "$RUN_DIR/handover-bad.md"

# 6. audit report validation (pass / reject / malformed)
printf '# Audit\n\n細節\n\n審計結論：通過\n' > "$RUN_DIR/audit-pass.md"
printf '# Audit\n\n細節\n\n審計結論：需修正\n' > "$RUN_DIR/audit-fix.md"
printf '# Audit\n\n細節\n\n大概通過吧\n' > "$RUN_DIR/audit-bad.md"

assert_ok "audit report with 通過 passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-pass.md"
assert_ok "audit report with 需修正 passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-fix.md"
assert_fail "audit report without valid verdict fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-bad.md"

# 7. Claude planner dry-run checks
PLANNER_OUT="$(bash "$SCRIPTS_DIR/invoke-claude-planner.sh" \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --output "$RUN_DIR/out-milestones.md" \
  --dry-run)"
assert_ok "claude planner dry-run uses --permission-mode plan" grep -Fq -- '--permission-mode plan' <<<"$PLANNER_OUT"
assert_ok "claude planner dry-run restricts tools to Read,Glob,Grep" grep -Eq -- '--tools Read\\?,Glob\\?,Grep' <<<"$PLANNER_OUT"
assert_ok "claude planner dry-run uses --no-session-persistence" grep -Fq -- '--no-session-persistence' <<<"$PLANNER_OUT"
assert_ok "claude planner dry-run defaults to --model opus" grep -Fq -- '--model opus' <<<"$PLANNER_OUT"
PLANNER_SONNET_OUT="$(bash "$SCRIPTS_DIR/invoke-claude-planner.sh" \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --output "$RUN_DIR/out-milestones.md" \
  --model sonnet \
  --dry-run)"
assert_ok "claude planner dry-run honors --model sonnet" grep -Fq -- '--model sonnet' <<<"$PLANNER_SONNET_OUT"

# 8. Claude auditor dry-run checks
AUDITOR_M_OUT="$(bash "$SCRIPTS_DIR/invoke-claude-auditor.sh" \
  --mode milestone \
  --milestone M1 \
  --round 1 \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-m1-r1.md" \
  --dry-run)"
assert_ok "claude auditor milestone dry-run uses claude -p" grep -Fq -- 'claude -p' <<<"$AUDITOR_M_OUT"
assert_ok "claude auditor milestone dry-run uses --permission-mode plan" grep -Fq -- '--permission-mode plan' <<<"$AUDITOR_M_OUT"
assert_ok "claude auditor milestone dry-run empties --setting-sources" grep -Fq -- "--setting-sources ''" <<<"$AUDITOR_M_OUT"
assert_ok "claude auditor milestone dry-run uses --no-session-persistence" grep -Fq -- '--no-session-persistence' <<<"$AUDITOR_M_OUT"
assert_ok "claude auditor milestone dry-run adds --add-dir" grep -Fq -- '--add-dir' <<<"$AUDITOR_M_OUT"
assert_ok "claude auditor milestone dry-run adds request dir via --add-dir" grep -Fq -- "--add-dir $(printf '%q' "$RUN_DIR")" <<<"$AUDITOR_M_OUT"
assert_ok "claude auditor milestone dry-run adds checklist dir via --add-dir" grep -Fq -- "$(printf '%q' "$(cd "$SCRIPTS_DIR/../references" && pwd)")" <<<"$AUDITOR_M_OUT"
assert_ok "claude auditor milestone dry-run defaults to --model opus" grep -Fq -- '--model opus' <<<"$AUDITOR_M_OUT"
AUDITOR_EMPTY_MODEL_OUT="$(bash "$SCRIPTS_DIR/invoke-claude-auditor.sh" \
  --mode final \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-empty-model.md" \
  --model "" \
  --dry-run)"
assert_ok "claude auditor dry-run with empty --model falls back to opus" grep -Fq -- '--model opus' <<<"$AUDITOR_EMPTY_MODEL_OUT"
assert_ok "claude auditor milestone dry-run allows git diff only via Bash rule" grep -Fq -- 'Bash\(git\ diff:\*\)' <<<"$AUDITOR_M_OUT"
assert_fail "claude auditor milestone dry-run has no codex" grep -Fq -- 'codex' <<<"$AUDITOR_M_OUT"

AUDITOR_F_OUT="$(bash "$SCRIPTS_DIR/invoke-claude-auditor.sh" \
  --mode final \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-final.md" \
  --dry-run)"
assert_ok "claude auditor final dry-run uses --permission-mode plan" grep -Fq -- '--permission-mode plan' <<<"$AUDITOR_F_OUT"
assert_ok "claude auditor final dry-run uses --model opus" grep -Fq -- '--model opus' <<<"$AUDITOR_F_OUT"
assert_fail "claude auditor final dry-run has no codex" grep -Fq -- 'codex' <<<"$AUDITOR_F_OUT"

AUDITOR_OVR_OUT="$(bash "$SCRIPTS_DIR/invoke-claude-auditor.sh" \
  --mode final \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-final.md" \
  --model sonnet \
  --dry-run)"
assert_ok "claude auditor dry-run honors --model sonnet" grep -Fq -- '--model sonnet' <<<"$AUDITOR_OVR_OUT"

assert_fail "claude auditor milestone mode without --milestone fails" bash "$SCRIPTS_DIR/invoke-claude-auditor.sh" \
  --mode milestone \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-err.md" \
  --dry-run

# 8b. Relative paths from different caller cwd
CALLER_DIR="$TMP_DIR/caller-dir"
mkdir -p "$CALLER_DIR/inputs"
cp "$RUN_DIR/request.md" "$CALLER_DIR/inputs/req.md"
cp "$RUN_DIR/milestones.md" "$CALLER_DIR/inputs/ms.md"
printf '# Context\n' > "$CALLER_DIR/inputs/ctx.md"
printf '# Checklist\n' > "$CALLER_DIR/inputs/chk.md"

ABS_REPO_DIR="$(cd "$REPO_DIR" && pwd)"
ABS_CALLER_DIR="$(cd "$CALLER_DIR" && pwd)"

PLANNER_REL_OUT="$(cd "$CALLER_DIR" && bash "$SCRIPTS_DIR/invoke-claude-planner.sh" \
  --workdir ../repo-demo \
  --request inputs/req.md \
  --context inputs/ctx.md \
  --output new-out/sub/milestones.md \
  --dry-run)"
assert_ok "claude planner relative dry-run normalizes workdir" grep -Fxq -- "[DRY-RUN] workdir: $ABS_REPO_DIR" <<<"$PLANNER_REL_OUT"
assert_ok "claude planner relative dry-run normalizes request" grep -Fxq -- "[DRY-RUN] request: $ABS_CALLER_DIR/inputs/req.md" <<<"$PLANNER_REL_OUT"
assert_ok "claude planner relative dry-run normalizes context" grep -Fxq -- "[DRY-RUN] context: $ABS_CALLER_DIR/inputs/ctx.md" <<<"$PLANNER_REL_OUT"
assert_ok "claude planner relative dry-run normalizes output" grep -Fxq -- "[DRY-RUN] output:  $ABS_CALLER_DIR/new-out/sub/milestones.md" <<<"$PLANNER_REL_OUT"
assert_fail "claude planner relative dry-run has no '..' segment" grep -Fq -- '..' <<<"$PLANNER_REL_OUT"
assert_ok "claude planner dry-run does not create output dir" test ! -d "$CALLER_DIR/new-out"

AUDITOR_REL_OUT="$(cd "$CALLER_DIR" && bash "$SCRIPTS_DIR/invoke-claude-auditor.sh" \
  --mode final \
  --workdir ../repo-demo \
  --request inputs/req.md \
  --milestones inputs/ms.md \
  --checklist inputs/chk.md \
  --output new-out/sub/audit.md \
  --dry-run)"
assert_ok "claude auditor relative dry-run normalizes workdir" grep -Fxq -- "[DRY-RUN] workdir:    $ABS_REPO_DIR" <<<"$AUDITOR_REL_OUT"
assert_ok "claude auditor relative dry-run normalizes request" grep -Fxq -- "[DRY-RUN] request:    $ABS_CALLER_DIR/inputs/req.md" <<<"$AUDITOR_REL_OUT"
assert_ok "claude auditor relative dry-run normalizes milestones" grep -Fxq -- "[DRY-RUN] milestones: $ABS_CALLER_DIR/inputs/ms.md" <<<"$AUDITOR_REL_OUT"
assert_ok "claude auditor relative dry-run normalizes checklist" grep -Fxq -- "[DRY-RUN] checklist:  $ABS_CALLER_DIR/inputs/chk.md" <<<"$AUDITOR_REL_OUT"
assert_ok "claude auditor relative dry-run normalizes output" grep -Fxq -- "[DRY-RUN] output:     $ABS_CALLER_DIR/new-out/sub/audit.md" <<<"$AUDITOR_REL_OUT"
assert_fail "claude auditor relative dry-run has no '..' segment" grep -Fq -- '..' <<<"$AUDITOR_REL_OUT"
assert_ok "claude auditor dry-run does not create output dir" test ! -d "$CALLER_DIR/new-out"

# 8c. Mock CLI non-dry-run relative output from different caller cwd
MOCK_BIN="$TMP_DIR/mock-bin"
mkdir -p "$MOCK_BIN"
cat > "$MOCK_BIN/claude" <<'EOF'
#!/usr/bin/env bash
for arg in "$@"; do
  if [[ "$arg" == "--setting-sources" ]]; then
    printf '# Audit\n\n審計結論：通過\n'
    exit 0
  fi
done
cat <<'PLAN'
# Milestones: mock

## 規劃總覽
Mock

## 介面契約與共用規範
Mock

## 里程碑清單

### M1: Mock
- **目標**：Mock

## 平行工作軌與風險控管
Mock
PLAN
EOF
chmod +x "$MOCK_BIN/claude"

assert_ok "claude planner non-dry-run writes relative output from caller cwd" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-claude-planner.sh" \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --output mock-out/sub/milestones.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR"
assert_ok "claude planner output exists in caller dir" test -s "$CALLER_DIR/mock-out/sub/milestones.md"
assert_ok "claude planner output not written into workdir" test ! -e "$REPO_DIR/mock-out"

assert_ok "claude auditor non-dry-run writes relative output from caller cwd" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-claude-auditor.sh" \
    --mode final \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones mock-out/sub/milestones.md \
    --output mock-out/sub/audit.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR"
assert_ok "claude auditor output exists in caller dir" test -s "$CALLER_DIR/mock-out/sub/audit.md"
assert_ok "claude auditor output not written into workdir" test ! -e "$REPO_DIR/mock-out"

MOCK_EMPTY="$TMP_DIR/mock-empty"
mkdir -p "$MOCK_EMPTY"
printf '#!/usr/bin/env bash\nexit 0\n' > "$MOCK_EMPTY/claude"
chmod +x "$MOCK_EMPTY/claude"
assert_fail "claude auditor fails on empty output" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-claude-auditor.sh" \
    --mode final \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones inputs/ms.md \
    --output empty-out/audit.md
' _ "$CALLER_DIR" "$MOCK_EMPTY" "$SCRIPTS_DIR"
assert_ok "no partial audit output left" test ! -e "$CALLER_DIR/empty-out/audit.md"

MOCK_BADVERDICT="$TMP_DIR/mock-badverdict"
mkdir -p "$MOCK_BADVERDICT"
printf '#!/usr/bin/env bash\nprintf "# Audit\\n\\n大概通過吧\\n"\n' > "$MOCK_BADVERDICT/claude"
chmod +x "$MOCK_BADVERDICT/claude"
assert_fail "claude auditor fails on invalid verdict" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-claude-auditor.sh" \
    --mode final \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones inputs/ms.md \
    --output badverdict-out/audit.md
' _ "$CALLER_DIR" "$MOCK_BADVERDICT" "$SCRIPTS_DIR"

MOCK_CRASH="$TMP_DIR/mock-crash"
mkdir -p "$MOCK_CRASH"
printf '#!/usr/bin/env bash\necho partial\nexit 3\n' > "$MOCK_CRASH/claude"
chmod +x "$MOCK_CRASH/claude"
assert_fail "claude auditor fails when claude exits non-zero" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-claude-auditor.sh" \
    --mode final \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones inputs/ms.md \
    --output crash-out/audit.md
' _ "$CALLER_DIR" "$MOCK_CRASH" "$SCRIPTS_DIR"
assert_ok "no audit output left after claude crash" test ! -e "$CALLER_DIR/crash-out/audit.md"
assert_ok "no tmp audit output left after claude crash" test ! -e "$CALLER_DIR/crash-out/audit.md.tmp"

assert_fail "claude auditor fails when claude CLI missing" bash -c '
  cd "$1" && PATH="/usr/bin:/bin" /bin/bash "$2/invoke-claude-auditor.sh" \
    --mode final \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones inputs/ms.md \
    --output nocli-out/audit.md
' _ "$CALLER_DIR" "$SCRIPTS_DIR"

# 9. check-stale.sh tests (fresh / stale / done)
assert_ok "fresh progress.md passes check-stale" bash "$SCRIPTS_DIR/check-stale.sh" "$RUN_DIR/progress.md" --max-minutes 20

cat > "$RUN_DIR/progress-stale.md" <<'EOF'
# Progress: demo
- **Updated-At**: 2020-01-01 00:00:00
- **Status**: running
EOF
assert_fail "stale running progress.md fails check-stale" bash "$SCRIPTS_DIR/check-stale.sh" "$RUN_DIR/progress-stale.md" --max-minutes 20

cat > "$RUN_DIR/progress-done.md" <<'EOF'
# Progress: demo
- **Updated-At**: 2020-01-01 00:00:00
- **Status**: done
EOF
assert_ok "done progress.md ignores staleness" bash "$SCRIPTS_DIR/check-stale.sh" "$RUN_DIR/progress-done.md" --max-minutes 20

echo "========================================"
echo "Selftest summary: PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
