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
  "./scripts/invoke-swarm.sh" \
  "./scripts/invoke-claude-planner.sh" \
  "./scripts/invoke-codex-auditor.sh" \
  "./scripts/check-artifacts.sh" \
  "./scripts/check-stale.sh"
do
  assert_ok "Referenced path exists: $rel" test -s "$SKILL_DIR/$rel"
done

# 1b. SKILL.md stays host-agnostic & within size budget
for forbidden in \
  invoke_subagent \
  ask_question \
  flash_lite \
  EnterPlanMode \
  ExitPlanMode \
  AskUserQuestion \
  PreToolUse \
  Workflow \
  sonnet \
  opus \
  haiku
do
  assert_fail "SKILL.md has no hardcoded $forbidden" grep -q "$forbidden" "$SKILL_DIR/SKILL.md"
done

SKILL_BYTES="$(wc -c < "$SKILL_DIR/SKILL.md" | tr -d ' ')"
SPEC_BYTES="$(wc -c < "$ROOT_DIR/teamwork-spec.md" | tr -d ' ')"
assert_ok "SKILL.md size ($SKILL_BYTES bytes) < 16000" test "$SKILL_BYTES" -lt 16000
assert_ok "teamwork-spec.md size ($SPEC_BYTES bytes) < 24000" test "$SPEC_BYTES" -lt 24000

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

# 3b. request.md domain blind-spot review & init-run.sh --with-domain-review tests
assert_ok "init-run.sh default template includes 任務類型 TODO" grep -Fq -- "- 任務類型：TODO" "$RUN_DIR/request.md"
assert_ok "init-run.sh default template includes 任務級別 TODO" grep -Fq -- "- 任務級別：TODO" "$RUN_DIR/request.md"
assert_fail "init-run.sh default template omits domain review heading" grep -Fq "## 領域隱性前提與盲點確認" "$RUN_DIR/request.md"

REQ_LEGACY="$TMP_DIR/req-legacy-4h.md"
printf '%s\n' \
  '# Request: legacy' \
  '' \
  '## 目標' \
  '- Legacy goal' \
  '' \
  '## 非目標（Out of Scope）' \
  '- None' \
  '' \
  '## 邊界條件與限制' \
  '- None' \
  '' \
  '## 可驗證驗收標準' \
  '- [ ] AC-1: ok' > "$REQ_LEGACY"
assert_ok "legacy 4-heading request.md passes check-artifacts" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$REQ_LEGACY"

REQ_SIMPLE="$TMP_DIR/req-simple.md"
printf '%s\n' \
  '# Request: simple' \
  '' \
  '## 目標' \
  '- Fix typo' \
  '' \
  '## 非目標（Out of Scope）' \
  '- None' \
  '' \
  '## 邊界條件與限制' \
  '- None' \
  '' \
  '## 可驗證驗收標準' \
  '- [ ] AC-1: ok' \
  '' \
  '## 執行環境與流程備註' \
  '- 任務類型：純程式實作' \
  '- 任務級別：簡單' > "$REQ_SIMPLE"
assert_ok "simple request.md without domain review section passes" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$REQ_SIMPLE"

REQ_MEDIUM_MISSING="$TMP_DIR/req-medium-missing.md"
printf '%s\n' \
  '# Request: medium-missing' \
  '' \
  '## 目標' \
  '- Add feature' \
  '' \
  '## 非目標（Out of Scope）' \
  '- None' \
  '' \
  '## 邊界條件與限制' \
  '- None' \
  '' \
  '## 可驗證驗收標準' \
  '- [ ] AC-1: ok' \
  '' \
  '## 執行環境與流程備註' \
  '- 任務類型：純程式實作' \
  '- 任務級別：中等' > "$REQ_MEDIUM_MISSING"
assert_fail "medium request.md missing domain review section fails" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$REQ_MEDIUM_MISSING"

REQ_COMPLEX_UNMARKED="$TMP_DIR/req-complex-unmarked.md"
printf '%s\n' \
  '# Request: complex-unmarked' \
  '' \
  '## 目標' \
  '- Build platform' \
  '' \
  '## 非目標（Out of Scope）' \
  '- None' \
  '' \
  '## 邊界條件與限制' \
  '- None' \
  '' \
  '## 可驗證驗收標準' \
  '- [ ] AC-1: ok' \
  '' \
  '## 領域隱性前提與盲點確認' \
  '- [納入] 電源保護：UPS 與 NUT 自動關機' \
  '- 網路雙機備援待確認' \
  '' \
  '## 執行環境與流程備註' \
  '- 任務類型：純程式實作' \
  '- 任務級別：複雜' > "$REQ_COMPLEX_UNMARKED"
assert_fail "complex request.md with unmarked domain item fails" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$REQ_COMPLEX_UNMARKED"
COMPLEX_UNMARKED_ERR="$(bash "$SCRIPTS_DIR/check-artifacts.sh" request "$REQ_COMPLEX_UNMARKED" 2>&1 || true)"
assert_ok "unmarked domain item error reports line number and content" sh -c 'printf "%s\n" "$1" | grep -Fq ":17 " && printf "%s\n" "$1" | grep -Fq "網路雙機備援待確認"' _ "$COMPLEX_UNMARKED_ERR"

REQ_PROCUREMENT="$TMP_DIR/req-procurement.md"
printf '%s\n' \
  '# Request: procurement' \
  '' \
  '## 目標' \
  '- Hardware quote' \
  '' \
  '## 非目標（Out of Scope）' \
  '- None' \
  '' \
  '## 邊界條件與限制' \
  '- None' \
  '' \
  '## 可驗證驗收標準' \
  '- [ ] AC-1: ok' \
  '' \
  '## 執行環境與流程備註' \
  '- 任務類型：硬體採購' \
  '- 任務級別：簡單' > "$REQ_PROCUREMENT"
assert_fail "procurement type request.md without domain review section fails" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$REQ_PROCUREMENT"

REQ_EMPTY_DOMAIN="$TMP_DIR/req-empty-domain.md"
printf '%s\n' \
  '# Request: empty-domain' \
  '' \
  '## 目標' \
  '- Demo' \
  '' \
  '## 非目標（Out of Scope）' \
  '- None' \
  '' \
  '## 邊界條件與限制' \
  '- None' \
  '' \
  '## 可驗證驗收標準' \
  '- [ ] AC-1: ok' \
  '' \
  '## 領域隱性前提與盲點確認' \
  '' \
  '## 執行環境與流程備註' \
  '- 任務類型：TODO' \
  '- 任務級別：TODO' > "$REQ_EMPTY_DOMAIN"
assert_fail "request.md with empty domain review section fails" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$REQ_EMPTY_DOMAIN"

REQ_EXEMPT_AND_CONT="$TMP_DIR/req-exempt-and-cont.md"
printf '%s\n' \
  '# Request: exempt-and-cont' \
  '' \
  '## 目標' \
  '- Datacenter eval' \
  '' \
  '## 非目標（Out of Scope）' \
  '- None' \
  '' \
  '## 邊界條件與限制' \
  '- None' \
  '' \
  '## 可驗證驗收標準' \
  '- [ ] AC-1: ok' \
  '' \
  '## 領域隱性前提與盲點確認' \
  '- [納入] 電源保護：UPS/NUT' \
  '  - 縮排續行不計標記檢查' \
  '- [非目標] 異地備援：單機房範圍' \
  '- [略過] 門禁細項：沿用既有' \
  '- **機房既有配線**：豁免：沿用既有配線架，無須重拉。' \
  '' \
  '## 執行環境與流程備註' \
  '- 任務類型：評估／採購' \
  '- 任務級別：複雜' > "$REQ_EXEMPT_AND_CONT"
assert_ok "request.md with decision markers, 豁免： and indented continuations passes" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$REQ_EXEMPT_AND_CONT"

RUN_DOMAIN_DIR="$TMP_DIR/run-domain-review"
assert_ok "init-run.sh --with-domain-review creates run dir" bash "$SCRIPTS_DIR/init-run.sh" --with-domain-review "$RUN_DOMAIN_DIR" "domain-topic" "$REPO_DIR"
assert_ok "init-run.sh --with-domain-review adds domain review heading" grep -Fq "## 領域隱性前提與盲點確認" "$RUN_DOMAIN_DIR/request.md"
sed 's/任務級別：TODO/任務級別：中等/' "$RUN_DOMAIN_DIR/request.md" > "$RUN_DOMAIN_DIR/request-medium.md"
assert_fail "init-run.sh --with-domain-review TODO skeleton fails when level is 中等" bash "$SCRIPTS_DIR/check-artifacts.sh" request "$RUN_DOMAIN_DIR/request-medium.md"

# 4. milestones.md validation (valid, half-number, unreviewed override & invalid)
cat > "$RUN_DIR/milestones.md" <<'EOF'
# Milestones: demo-topic

## 規劃總覽
Demo

## 介面契約與共用規範
Demo

## 里程碑清單

### M1: Core
- **目標**：Build core
- **子任務**：
  - [ ] Task 1: implement core
- **自動化驗收指令**：`echo ok`

## 平行工作軌與風險控管
Demo
EOF
assert_ok "valid milestones.md passes" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones.md"

cat > "$RUN_DIR/milestones-goal-verify.md" <<'EOF'
# Milestones: demo-goal-verify

## 規劃總覽
Demo

## 介面契約與共用規範
Demo

## 里程碑清單

### M1: Core
- **目標**：Build core
- **自動化驗收指令**：`echo ok`

## 平行工作軌與風險控管
Demo
EOF
assert_ok "milestones.md with goal and verify passes" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-goal-verify.md"

cat > "$RUN_DIR/milestones-half-ok.md" <<'EOF'
# Milestones: half-ok
Plan-Audit-Status: unreviewed (user-override)

## 規劃總覽
Demo

## 介面契約與共用規範
Demo

## 里程碑清單

### M1: Core
- **目標**：Build core
- **自動化驗收指令**：`echo ok`

### M2.5: Hotfix
- **目標**：Patch bug
- **子任務**：
  - [ ] Fix edge case
- **自動化驗收指令**：`echo hotfix`

## 平行工作軌與風險控管
Demo
EOF
assert_ok "milestones.md with half-number subtasks and unreviewed override passes" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-half-ok.md"

cat > "$RUN_DIR/milestones-half-nosub.md" <<'EOF'
# Milestones: half-missing-subtasks

## 規劃總覽
Demo

## 介面契約與共用規範
Demo

## 里程碑清單

### M2.5: Hotfix
- **目標**：Patch bug
- **自動化驗收指令**：`echo hotfix`

## 平行工作軌與風險控管
Demo
EOF
assert_fail "half-number milestone without subtasks fails" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-half-nosub.md"

cat > "$RUN_DIR/milestones-missing-details.md" <<'EOF'
# Milestones: missing-details

## 規劃總覽
Demo

## 介面契約與共用規範
Demo

## 里程碑清單

### M1: Incomplete
- **目標**：Only goal, no subtasks and no verify command

## 平行工作軌與風險控管
Demo
EOF
assert_fail "milestone without subtasks or verify command fails" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-missing-details.md"

cat > "$RUN_DIR/milestones-reviewed-ok.md" <<'EOF'
# Milestones: reviewed-ok
Plan-Audit-Status: reviewed

## 規劃總覽
Demo
## 介面契約與共用規範
Demo
## 里程碑清單
### M1: Core
- **目標**：Build core
- **自動化驗收指令**：`echo ok`
## 平行工作軌與風險控管
Demo
EOF
assert_ok "milestones.md with Plan-Audit-Status: reviewed passes" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-reviewed-ok.md"

cat > "$RUN_DIR/milestones-status-comment.md" <<'EOF'
# Milestones: status-comment
Plan-Audit-Status: reviewed   # 若使用者明示不審直接交，寫：unreviewed (user-override)

## 規劃總覽
Demo
## 介面契約與共用規範
Demo
## 里程碑清單
### M1: Core
- **目標**：Build core
- **自動化驗收指令**：`echo ok`
## 平行工作軌與風險控管
Demo
EOF
assert_fail "milestones.md with Plan-Audit-Status trailing comment fails" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-status-comment.md"

awk '
  /^# Milestones: <topic>$/ { in_blk = 1 }
  in_blk && /^```$/ { exit }
  in_blk { print }
' "$SKILL_DIR/references/artifacts.md" > "$RUN_DIR/milestones-from-doc.md"
assert_ok "artifacts.md milestones example passes check-artifacts directly" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-from-doc.md"

cat > "$RUN_DIR/milestones-bad-status.md" <<'EOF'
# Milestones: bad-status
Plan-Audit-Status: auto-skipped

## 規劃總覽
## 介面契約與共用規範
## 里程碑清單
### M1: Core
- **目標**：Build core
- **自動化驗收指令**：`echo ok`
## 平行工作軌與風險控管
EOF
assert_fail "milestones.md with invalid Plan-Audit-Status fails" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-bad-status.md"

cat > "$RUN_DIR/milestones-bad.md" <<'EOF'
# Milestones: bad
## 規劃總覽
## 介面契約與共用規範
## 里程碑清單
沒有 M1 標題
## 平行工作軌與風險控管
EOF
assert_fail "milestones.md without ### M1: fails" bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-bad.md"

cat > "$RUN_DIR/milestones-comma-sep.md" <<'EOF'
# Milestones: comma-separator

## 規劃總覽
Demo

## 介面契約與共用規範
Demo

## 里程碑清單

### M1: Comma
- **目標**，Build core
- **自動化驗收指令**，`echo ok`

## 平行工作軌與風險控管
Demo
EOF
assert_fail "milestones.md using fullwidth comma instead of colon fails under LC_ALL=C" env LC_ALL=C bash "$SCRIPTS_DIR/check-artifacts.sh" milestones "$RUN_DIR/milestones-comma-sep.md"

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

# 6. audit report validation (pass / reject / blocking evidence / heading / fenced / unreviewed override)
printf '# Audit\n\n細節\n\n審計結論：通過\n' > "$RUN_DIR/audit-pass.md"
printf '# Audit\n\n細節\n\n審計結論：需修正\n' > "$RUN_DIR/audit-fix.md"
printf '# Audit\n\n細節\n\n大概通過吧\n' > "$RUN_DIR/audit-bad.md"
printf '# Audit\n\n- [阻塞] 缺空輸入保護（src/parser.sh:42）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-path.md"
printf '# Audit\n\n- [阻塞] 缺少參數驗證（`scripts/foo.sh:42`）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-path-bt.md"
printf '# Audit\n\n- [阻塞] 邊界處理錯誤（src/app.sh:10-20）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-range.md"
printf '# Audit\n\n- [阻塞] 驗證失敗（證據：`bash tests/selftest.sh` exit 1）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-cmd.md"
printf '# Audit\n\n- [阻塞] 測試未過（實測：`bash tests/run.sh` exit 1）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-cmd-actual.md"
printf '# Audit\n\n- [阻塞] 腳本異常（命令：`bash tests/run.sh` 退出碼：2）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-cmd-zh.md"
printf '# Audit\n\n- [阻塞] `src/foo.sh` 第 42 行缺空值檢查\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-zh-line.md"
printf '# Audit\n\n- [阻塞] `src/foo.sh` line 42 missing guard\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-en-line.md"
printf '# Audit\n\n1. **[阻塞]** 測試失敗（命令：`tests/run.sh` rc=1）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-bold-rc.md"
printf '# Audit\n\n- [阻塞] 錨點測試失敗（docs/spec.md#L15）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-anchor.md"
cat > "$RUN_DIR/audit-block-heading-ok.md" <<'EOF'
# Audit

### [阻塞] 標題問題
位置：`scripts/foo.sh:42`

審計結論：需修正
EOF
cat > "$RUN_DIR/audit-block-list-multiline-ok.md" <<'EOF'
# Audit

1. [阻塞] 清單縮排舉證

   證據：`bash tests/selftest.sh` exit 1

審計結論：需修正
EOF
cat > "$RUN_DIR/audit-block-fence-ignored.md" <<'EOF'
# Audit

無問題，以下僅為範例。

```markdown
- [阻塞] fenced code block 內的範例不應觸發
### [阻塞] fenced code block 內的標題不應觸發
```

審計結論：通過
EOF

printf '# Audit\n\n- [阻塞] 這個實作看起來怪怪的，請重寫\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-noev.md"
printf '# Audit\n\n- [阻塞] 輸出看起來怪怪的，請重寫\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-keyword-only.md"
printf '# Audit\n\n- [阻塞] `Error` 看起來怪怪的，請重寫\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-error-backtick.md"
printf '# Audit\n\n- [阻塞] 失敗（證據：`Error` exit 1）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-cmd-word-only.md"
printf '# Audit\n\n- [阻塞] `bash tests/run.sh` exit 1\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-cmd-nolabel.md"
printf '# Audit\n\n1. **[阻塞]** `tests/run.sh` rc=1 FAIL\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-cmd-failword.md"
printf '# Audit\n\n- [阻塞] 測試失敗（證據：`bash -c "exit 1"`）\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-cmd-inside-exit.md"
printf '# Audit\n\n- [阻塞] `bash tests/run.sh` 看起來怪怪的\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-cmd-noresult.md"
printf '# Audit\n\n- [阻塞] `src/parser.sh` 有問題\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-path-noline.md"
printf '# Audit\n\n* [阻塞] 星號阻塞項缺少證據\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-star-noev.md"
printf '# Audit\n\n1. [阻塞] 編號阻塞項缺少證據\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-num-noev.md"
cat > "$RUN_DIR/audit-block-heading-noev.md" <<'EOF'
# Audit

### [阻塞] 沒有證據的標題問題

審計結論：需修正
EOF
cat > "$RUN_DIR/audit-block-heading-next-item.md" <<'EOF'
# Audit

### [阻塞] 沒有證據的標題問題

- [建議] 另一個頂層項（scripts/ok.sh:10）

審計結論：需修正
EOF
cat > "$RUN_DIR/audit-block-heading-fence-fake.md" <<'EOF'
# Audit

### [阻塞] 沒有區外證據的標題問題

```text
scripts/foo.sh:42
證據：`bash tests/selftest.sh` exit 1
```

審計結論：需修正
EOF
printf '# Audit\n\nPlan-Audit-Status: unreviewed (user-override)\n\n審計結論：通過\n' > "$RUN_DIR/audit-unreviewed-fake.md"

# 6a. empty [阻塞] placeholder exemption (only when 審計結論：通過 and no extra body)
printf '# Audit\n\n**[阻塞] 無。**\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-bold-standalone.md"
printf '# Audit\n\n- **[阻塞] 無。** 未發現驗收未達、越界修改、假測試、未實作項目或安全缺陷。\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-summary.md"
printf '# Audit\n\n- [阻塞] 無\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-plain.md"
printf '# Audit\n\n- **[阻塞] 無**\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-bold-item.md"
cat > "$RUN_DIR/audit-empty-block-heading.md" <<'EOF'
# Audit

### [阻塞] 無

審計結論：通過
EOF
printf '# Audit\n\n- [阻塞] 無阻塞問題\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-zh-phrase.md"
printf '# Audit\n\n- [阻塞] 無（本輪無阻塞）\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-paren.md"
printf '# Audit\n\n- [阻塞] None\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-none.md"
printf '# Audit\n\n- [阻塞] N/A\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-na.md"
printf '# Audit\n\n1. **[阻塞]：** 無發現。\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-num-colon.md"
printf '# Audit\n\n* [阻塞] 無阻塞項目 (no issues)\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-ascii-paren.md"

printf '# Audit\n\n- **[阻塞] 無法通過單元測試**\n\n審計結論：通過\n' > "$RUN_DIR/audit-block-fake-empty-unable.md"
printf '# Audit\n\n- [阻塞] 無論如何都必須補測試\n\n審計結論：通過\n' > "$RUN_DIR/audit-block-fake-empty-regardless.md"
printf '# Audit\n\n- [阻塞] 無效參數未檢查\n\n審計結論：通過\n' > "$RUN_DIR/audit-block-fake-empty-invalid.md"
printf '# Audit\n\n- **[阻塞] 無。**\n\n審計結論：需修正\n' > "$RUN_DIR/audit-block-empty-verdict-fix.md"
cat > "$RUN_DIR/audit-block-empty-heading-body.md" <<'EOF'
# Audit

### [阻塞] 無
缺少核心驗證

審計結論：通過
EOF
cat > "$RUN_DIR/audit-block-empty-list-subitem.md" <<'EOF'
# Audit

- **[阻塞] 無**
  未處理例外情況

審計結論：通過
EOF
printf '# Audit\n\n- [阻塞] 無，但實際缺少整合測試\n\n審計結論：通過\n' > "$RUN_DIR/audit-block-empty-comma-issue.md"
printf '# Audit\n\n- [阻塞] 無（註）但實際缺少整合測試\n\n審計結論：通過\n' > "$RUN_DIR/audit-block-empty-paren-trailing.md"
printf '# Audit\n\n- [阻塞] None.No blocking issues\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-none-dot-tight.md"
printf '# Audit\n\n- **[阻塞] 無.**未發現問題\n\n審計結論：通過\n' > "$RUN_DIR/audit-empty-block-zh-dot-tight.md"
cat > "$RUN_DIR/audit-empty-block-standalone-next-para.md" <<'EOF'
# Audit

**[阻塞] 無。**

第 1 輪批評經重新讀檔後確認已解除：

審計結論：通過
EOF
cat > "$RUN_DIR/audit-block-empty-list-noblank-body.md" <<'EOF'
# Audit

- [阻塞] 無
缺少核心驗證

審計結論：通過
EOF
cat > "$RUN_DIR/audit-block-empty-list-fence.md" <<'EOF'
# Audit

- [阻塞] 無
  ```text
  缺少核心驗證
  ```

審計結論：通過
EOF
cat > "$RUN_DIR/audit-block-empty-heading-fence.md" <<'EOF'
# Audit

### [阻塞] 無

```text
缺少核心驗證
```

審計結論：通過
EOF

# Supply a complete report around the individual issue-format fixtures.
for audit_fixture in "$RUN_DIR"/audit-*.md; do
  {
    printf '## 審查範圍與依據\nM1\n## 驗收標準逐項核對\nAC-1 src/app.sh:1\n## 問題清單\n'
    sed '1d; $d' "$audit_fixture"
    printf '\n## 未驗證項目與原因\n無\n'
    tail -n 1 "$audit_fixture"
  } > "$audit_fixture.tmp"
  mv "$audit_fixture.tmp" "$audit_fixture"
done

assert_ok "audit report with 通過 passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-pass.md"
assert_ok "audit report with 需修正 passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-fix.md"
assert_fail "audit report without valid verdict fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-bad.md"
assert_ok "audit report with blocking file:line evidence passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-path.md"
assert_ok "audit report with backticked file:line passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-path-bt.md"
assert_ok "audit report with file:start-end range passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-range.md"
assert_ok "audit report with labeled command + exit code passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-cmd.md"
assert_ok "audit report with 實測： command + exit code passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-cmd-actual.md"
assert_ok "audit report with 命令： + 退出碼 passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-cmd-zh.md"
assert_ok "audit report with backtick path + 第N行 passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-zh-line.md"
assert_ok "audit report with backtick path + line N passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-en-line.md"
assert_ok "audit report with bold numbered blocking item + 命令： rc=1 passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-bold-rc.md"
assert_ok "audit report with #L15 anchor passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-anchor.md"
assert_ok "audit report with heading [阻塞] + next-line path:line passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-heading-ok.md"
assert_ok "audit report with list [阻塞] + indented multiline command passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-list-multiline-ok.md"
assert_ok "audit report ignores [阻塞] inside fenced code block" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-fence-ignored.md"
assert_fail "audit report with blocking item lacking evidence fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-noev.md"
assert_fail "audit report with keyword-only blocking item fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-keyword-only.md"
assert_fail "audit report with bare backticked Error blocking item fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-error-backtick.md"
assert_fail "audit report with single-word backtick command fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-cmd-word-only.md"
assert_fail "audit report with unlabeled command + exit fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-cmd-nolabel.md"
assert_fail "audit report with unlabeled rc/FAIL fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-cmd-failword.md"
assert_fail "audit report with exit code only inside backticks fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-cmd-inside-exit.md"
assert_fail "audit report with command lacking exit/result marker fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-cmd-noresult.md"
assert_fail "audit report with path lacking line/anchor fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-path-noline.md"
assert_fail "audit report with * [阻塞] lacking evidence fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-star-noev.md"
assert_fail "audit report with 1. [阻塞] lacking evidence fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-num-noev.md"
assert_fail "audit report with heading ### [阻塞] lacking evidence fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-heading-noev.md"
assert_fail "audit report heading [阻塞] does not borrow evidence from next list item" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-heading-next-item.md"
assert_fail "audit report heading [阻塞] does not borrow evidence from fenced block" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-heading-fence-fake.md"
assert_fail "audit report cannot disguise unreviewed override as passing" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-unreviewed-fake.md"

assert_ok "audit report with standalone **[阻塞] 無。** passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-bold-standalone.md"
assert_ok "audit report with - **[阻塞] 無。** + summary passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-summary.md"
assert_ok "audit report with - [阻塞] 無 passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-plain.md"
assert_ok "audit report with - **[阻塞] 無** passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-bold-item.md"
assert_ok "audit report with ### [阻塞] 無 heading passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-heading.md"
assert_ok "audit report with - [阻塞] 無阻塞問題 passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-zh-phrase.md"
assert_ok "audit report with - [阻塞] 無（本輪無阻塞） passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-paren.md"
assert_ok "audit report with - [阻塞] None passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-none.md"
assert_ok "audit report with - [阻塞] N/A passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-na.md"
assert_ok "audit report with 1. **[阻塞]：** 無發現。 passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-num-colon.md"
assert_ok "audit report with * [阻塞] 無阻塞項目 (no issues) passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-ascii-paren.md"

assert_fail "audit report with [阻塞] 無法通過單元測試 still fails even when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-fake-empty-unable.md"
assert_fail "audit report with [阻塞] 無論如何都必須補測試 still fails even when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-fake-empty-regardless.md"
assert_fail "audit report with [阻塞] 無效參數未檢查 still fails even when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-fake-empty-invalid.md"
assert_fail "audit report with **[阻塞] 無。** fails when 需修正" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-empty-verdict-fix.md"
assert_fail "audit report with ### [阻塞] 無 + non-empty body fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-empty-heading-body.md"
assert_fail "audit report with **[阻塞] 無** + indented sub-item fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-empty-list-subitem.md"
assert_fail "audit report with [阻塞] 無，但實際缺少整合測試 fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-empty-comma-issue.md"
assert_fail "audit report with [阻塞] 無（註）但實際缺少整合測試 fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-empty-paren-trailing.md"
assert_ok "audit report with - [阻塞] None.No blocking issues passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-none-dot-tight.md"
assert_ok "audit report with - **[阻塞] 無.**未發現問題 passes when 通過" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-zh-dot-tight.md"
assert_ok "audit report with standalone **[阻塞] 無。** followed by blank line and paragraph passes" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-empty-block-standalone-next-para.md"
assert_fail "audit report with - [阻塞] 無 + unindented next-line body fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-empty-list-noblank-body.md"
assert_fail "audit report with - [阻塞] 無 + indented fenced block fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-empty-list-fence.md"
assert_fail "audit report with ### [阻塞] 無 + fenced block fails" bash "$SCRIPTS_DIR/check-artifacts.sh" audit "$RUN_DIR/audit-block-empty-heading-fence.md"

# 6b. review-pack validation (P0-2)
cat > "$RUN_DIR/review-pack-ok.md" <<'EOF'
# Review Pack: M1

## 審查範圍
- `teamwork-workflow/skill/scripts/check-artifacts.sh`（180 行）

## 純事實清單
- 執行 `bash teamwork-workflow/tests/selftest.sh` -> exit 0

<<<審查包結束>>>

EOF
assert_ok "valid review-pack passes" bash "$SCRIPTS_DIR/check-artifacts.sh" review-pack "$RUN_DIR/review-pack-ok.md"

cat > "$RUN_DIR/review-pack-nosentinel.md" <<'EOF'
# Review Pack: M1

## 審查範圍
- `a.md`

## 純事實清單
- truncated output...
EOF
assert_fail "truncated review-pack without sentinel fails" bash "$SCRIPTS_DIR/check-artifacts.sh" review-pack "$RUN_DIR/review-pack-nosentinel.md"

cat > "$RUN_DIR/review-pack-trailing.md" <<'EOF'
# Review Pack: M1

## 審查範圍
- `a.md`

## 純事實清單
- facts

<<<審查包結束>>>
額外結尾文字
EOF
assert_fail "review-pack with trailing text after sentinel fails" bash "$SCRIPTS_DIR/check-artifacts.sh" review-pack "$RUN_DIR/review-pack-trailing.md"

cat > "$RUN_DIR/review-pack-noheading.md" <<'EOF'
# Review Pack: M1

## 審查範圍
- `a.md`

<<<審查包結束>>>
EOF
assert_fail "review-pack missing 純事實清單 fails" bash "$SCRIPTS_DIR/check-artifacts.sh" review-pack "$RUN_DIR/review-pack-noheading.md"

# 6c. skip audit record validation (Contract Change 1)
cat > "$RUN_DIR/skip-ok.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 符合白名單：純文件排版修正，不涉及程式碼與行號引用

## 變更檔案清單
- `docs/guide.md`（排版微調）
- `README.txt`
- `LICENSE`
- `assets/diagram.svg`

## 自核證據
- markdown link check exit 0
EOF
assert_ok "valid doc-only skip record passes" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-ok.md"

cat > "$RUN_DIR/skip-empty-files.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單

## 自核證據
- exit 0
EOF
assert_fail "skip record with empty changed files fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-empty-files.md"

cat > "$RUN_DIR/skip-empty-reason.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由

## 變更檔案清單
- `docs/notes.md`

## 自核證據
- exit 0
EOF
assert_fail "skip record with empty reason fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-empty-reason.md"

cat > "$RUN_DIR/skip-code-sh.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 只改了 2 行

## 變更檔案清單
- `teamwork-workflow/skill/scripts/check-artifacts.sh`

## 自核證據
- bash -n exit 0
EOF
assert_fail "skip record containing .sh file fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-code-sh.md"

cat > "$RUN_DIR/skip-code-py.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 微小調整

## 變更檔案清單
- `app/main.py`

## 自核證據
- pytest exit 0
EOF
assert_fail "skip record containing .py file fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-code-py.md"

cat > "$RUN_DIR/skip-code-ps1.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 僅調整註解

## 變更檔案清單
- `scripts/release.ps1`

## 自核證據
- exit 0
EOF
assert_fail "skip record containing .ps1 file fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-code-ps1.md"

cat > "$RUN_DIR/skip-unknown-ext.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 自定義格式

## 變更檔案清單
- `notes/custom.xyz`

## 自核證據
- exit 0
EOF
assert_fail "skip record containing unknown .xyz extension fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-unknown-ext.md"

cat > "$RUN_DIR/skip-no-ext.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 建置規則文字微調

## 變更檔案清單
- `Makefile`

## 自核證據
- exit 0
EOF
assert_fail "skip record containing extensionless Makefile fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-no-ext.md"

cat > "$RUN_DIR/skip-ok-variants.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件文字潤飾

## 變更檔案清單
* `docs/guide.md`（文字潤飾）
- docs/plain.md (typo fix)
- docs/notes.md （備註）
- LICENSE.txt
- images/logo.webp

## 自核證據
- exit 0
EOF
assert_ok "skip record with valid single-path variants and trailing notes passes" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-ok-variants.md"

cat > "$RUN_DIR/skip-multi-backtick.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單
- `scripts/release.ps1`, `docs/guide.md`

## 自核證據
- exit 0
EOF
assert_fail "skip record with backticked multi-path (.ps1 + .md) fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-multi-backtick.md"

cat > "$RUN_DIR/skip-multi-plain.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單
- scripts/release.ps1, docs/guide.md

## 自核證據
- exit 0
EOF
assert_fail "skip record with plain multi-path (.ps1 + .md) fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-multi-plain.md"

cat > "$RUN_DIR/skip-multi-whitelisted.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單
- `docs/a.md`, `docs/b.md`

## 自核證據
- exit 0
EOF
assert_fail "skip record with two whitelisted paths on one line fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-multi-whitelisted.md"

cat > "$RUN_DIR/skip-multi-cjk.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單
- docs/a.md、docs/b.md

## 自核證據
- exit 0
EOF
assert_fail "skip record with fullwidth-comma multi-path fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-multi-cjk.md"

cat > "$RUN_DIR/skip-glob.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單
- docs/*.md

## 自核證據
- exit 0
EOF
assert_fail "skip record with wildcard glob path fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-glob.md"

cat > "$RUN_DIR/skip-dotdot.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單
- ../docs/guide.md

## 自核證據
- exit 0
EOF
assert_fail "skip record with .. traversal path fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-dotdot.md"

cat > "$RUN_DIR/skip-nonlist.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單
docs/guide.md

## 自核證據
- exit 0
EOF
assert_fail "skip record with non-list text line in changed files fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-nonlist.md"

cat > "$RUN_DIR/skip-note-path.md" <<'EOF'
# Audit Skip Record: M1

## 跳過理由
- 純文件

## 變更檔案清單
- `docs/guide.md` (`scripts/release.ps1`)

## 自核證據
- exit 0
EOF
assert_fail "skip record hiding another path in trailing note fails" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-note-path.md"

UTF8_LOCALE="$(grep -iEm1 '^en_US\.utf-?8$' < <(locale -a 2>/dev/null) || true)"
if [[ -z "$UTF8_LOCALE" ]]; then
  UTF8_LOCALE="$(grep -iEm1 '^C\.utf-?8$' < <(locale -a 2>/dev/null) || true)"
fi
if [[ -n "$UTF8_LOCALE" ]]; then
  assert_ok "skip record passes under UTF-8 locale ($UTF8_LOCALE)" env LC_ALL="$UTF8_LOCALE" bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-ok.md"
else
  assert_ok "skip record passes under fallback C locale (UTF-8 locale unavailable)" env LC_ALL=C bash "$SCRIPTS_DIR/check-artifacts.sh" skip "$RUN_DIR/skip-ok.md"
fi

# 7. Claude planner dry-run checks
PLANNER_OUT="$(bash "$SCRIPTS_DIR/invoke-claude-planner.sh" \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --output "$RUN_DIR/out-milestones.md" \
  --dry-run)"
assert_ok "claude planner dry-run uses --permission-mode plan" grep -Fq -- '--permission-mode plan' <<<"$PLANNER_OUT"
assert_ok "claude planner dry-run restricts tools to Read,Glob,Grep" grep -Eq -- '--tools Read\\?,Glob\\?,Grep' <<<"$PLANNER_OUT"
assert_ok "claude planner dry-run uses --no-session-persistence" grep -Fq -- '--no-session-persistence' <<<"$PLANNER_OUT"

# 8. Codex auditor dry-run checks
AUDITOR_M_OUT="$(bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode milestone \
  --milestone M1 \
  --round 1 \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-m1-r1.md" \
  --dry-run)"
assert_ok "codex milestone dry-run uses -s read-only" grep -Fq -- '-s read-only' <<<"$AUDITOR_M_OUT"
assert_ok "codex milestone dry-run uses -o output" grep -Fq -- "-o $RUN_DIR/audit-m1-r1.md" <<<"$AUDITOR_M_OUT"
assert_ok "codex milestone dry-run defaults confirm-round to 0" grep -Fq -- '[DRY-RUN] confirm-round: 0' <<<"$AUDITOR_M_OUT"

AUDITOR_3C_OUT="$(bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode milestone \
  --milestone M1 \
  --round 3 \
  --confirm-round \
  --confirm-scope "abc123..def456" \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-m1-r3c.md" \
  --dry-run)"
assert_ok "codex --confirm-round dry-run prints confirm-round: 1" grep -Fq -- '[DRY-RUN] confirm-round: 1' <<<"$AUDITOR_3C_OUT"
assert_ok "codex --confirm-scope dry-run prints confirm-scope" grep -Fxq -- '[DRY-RUN] confirm-scope: abc123..def456' <<<"$AUDITOR_3C_OUT"

assert_fail "codex --confirm-round without --confirm-scope fails in dry-run" bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode milestone \
  --milestone M1 \
  --round 3 \
  --confirm-round \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-m1-r3-missing-scope.md" \
  --dry-run

assert_fail "codex --confirm-scope without --confirm-round fails" bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode milestone \
  --milestone M1 \
  --round 3 \
  --confirm-scope "abc123..def456" \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-m1-r3-scope-err.md" \
  --dry-run

assert_fail "codex --mode final with --confirm-scope fails" bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode final \
  --confirm-scope "abc123..def456" \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-final-scope-err.md" \
  --dry-run

assert_fail "codex --mode final with --confirm-round fails" bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode final \
  --confirm-round \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-final-3c-err.md" \
  --dry-run

AUDITOR_F_OUT="$(bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode final \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-final.md" \
  --dry-run)"
assert_ok "codex final dry-run uses -s read-only" grep -Fq -- '-s read-only' <<<"$AUDITOR_F_OUT"

assert_fail "codex milestone mode without --milestone fails" bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode milestone \
  --workdir "$REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-err.md" \
  --dry-run

# 8b. Relative paths from different caller cwd & non-git vs git repo checks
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

AUDITOR_REL_OUT="$(cd "$CALLER_DIR" && bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode final \
  --workdir ../repo-demo \
  --request inputs/req.md \
  --milestones inputs/ms.md \
  --checklist inputs/chk.md \
  --output new-out/sub/audit.md \
  --dry-run)"
assert_ok "codex auditor relative dry-run normalizes workdir" grep -Fxq -- "[DRY-RUN] workdir:    $ABS_REPO_DIR" <<<"$AUDITOR_REL_OUT"
assert_ok "codex auditor relative dry-run normalizes request" grep -Fxq -- "[DRY-RUN] request:    $ABS_CALLER_DIR/inputs/req.md" <<<"$AUDITOR_REL_OUT"
assert_ok "codex auditor relative dry-run normalizes milestones" grep -Fxq -- "[DRY-RUN] milestones: $ABS_CALLER_DIR/inputs/ms.md" <<<"$AUDITOR_REL_OUT"
assert_ok "codex auditor relative dry-run normalizes checklist" grep -Fxq -- "[DRY-RUN] checklist:  $ABS_CALLER_DIR/inputs/chk.md" <<<"$AUDITOR_REL_OUT"
assert_ok "codex auditor relative dry-run normalizes output" grep -Fxq -- "[DRY-RUN] output:     $ABS_CALLER_DIR/new-out/sub/audit.md" <<<"$AUDITOR_REL_OUT"
assert_ok "codex auditor relative dry-run passes absolute -C and -o" grep -Fq -- "-C $ABS_REPO_DIR -s read-only -o $ABS_CALLER_DIR/new-out/sub/audit.md" <<<"$AUDITOR_REL_OUT"
assert_fail "codex auditor relative dry-run has no '..' segment" grep -Fq -- '..' <<<"$AUDITOR_REL_OUT"
assert_ok "codex auditor dry-run does not create output dir" test ! -d "$CALLER_DIR/new-out"
assert_ok "codex auditor adds --skip-git-repo-check for non-git workdir" grep -Fq -- '--skip-git-repo-check' <<<"$AUDITOR_REL_OUT"

GIT_REPO_DIR="$TMP_DIR/git-repo-demo"
mkdir -p "$GIT_REPO_DIR"
git -C "$GIT_REPO_DIR" init -q
AUDITOR_GIT_OUT="$(bash "$SCRIPTS_DIR/invoke-codex-auditor.sh" \
  --mode final \
  --workdir "$GIT_REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --output "$RUN_DIR/audit-git.md" \
  --dry-run)"
assert_fail "codex auditor omits --skip-git-repo-check for git repo workdir" grep -Fq -- '--skip-git-repo-check' <<<"$AUDITOR_GIT_OUT"

# 8c. Mock CLI non-dry-run relative output & prompt content assertions
MOCK_BIN="$TMP_DIR/mock-bin"
mkdir -p "$MOCK_BIN"
cat > "$MOCK_BIN/claude" <<'EOF'
#!/usr/bin/env bash
if [[ -n "${MOCK_CLAUDE_PROMPT_OUT:-}" ]]; then
  cat > "$MOCK_CLAUDE_PROMPT_OUT"
else
  cat >/dev/null
fi
cat <<'PLAN'
# Milestones: mock

## 規劃總覽
Mock

## 介面契約與共用規範
Mock

## 里程碑清單

### M1: Mock
- **目標**：Mock
- **子任務**：
  - [ ] Mock task
- **自動化驗收指令**：`echo ok`

## 平行工作軌與風險控管
Mock
PLAN
EOF
chmod +x "$MOCK_BIN/claude"

cat > "$MOCK_BIN/codex" <<'EOF'
#!/usr/bin/env bash
OUT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -o) OUT="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done
if [[ -n "${MOCK_CODEX_PROMPT_OUT:-}" ]]; then
  cat > "$MOCK_CODEX_PROMPT_OUT"
else
  cat >/dev/null
fi
printf '1. Scope: M1\n2. AC: src/app.sh:1\n3. Issues: none\n4. Unverified: none\n審計結論：通過\n' > "$OUT"
EOF
chmod +x "$MOCK_BIN/codex"

CLAUDE_PROMPT_FILE="$TMP_DIR/claude-prompt.txt"
assert_ok "claude planner non-dry-run writes relative output from caller cwd" bash -c '
  cd "$1" && PATH="$2:$PATH" MOCK_CLAUDE_PROMPT_OUT="$4" bash "$3/invoke-claude-planner.sh" \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --output mock-out/sub/milestones.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR" "$CLAUDE_PROMPT_FILE"
assert_ok "claude planner output exists in caller dir" test -s "$CALLER_DIR/mock-out/sub/milestones.md"
assert_ok "claude planner output not written into workdir" test ! -e "$REPO_DIR/mock-out"
assert_ok "claude planner prompt enforces high-risk slicing" grep -Fq '高風險獨立切片' "$CLAUDE_PROMPT_FILE"
assert_ok "claude planner prompt mentions payment/permission/batch-delete" grep -Eq '金流.*權限.*批次刪' "$CLAUDE_PROMPT_FILE"
assert_ok "claude planner prompt enforces M2.5 subtask completion" grep -Fq 'M2.5' "$CLAUDE_PROMPT_FILE"

assert_ok "codex auditor non-dry-run writes relative output from caller cwd" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-codex-auditor.sh" \
    --mode final \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones mock-out/sub/milestones.md \
    --output mock-out/sub/audit.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR"
assert_ok "codex auditor output exists in caller dir" test -s "$CALLER_DIR/mock-out/sub/audit.md"
assert_ok "codex auditor output not written into workdir" test ! -e "$REPO_DIR/mock-out"

assert_fail "codex auditor --confirm-round without --confirm-scope fails" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-codex-auditor.sh" \
    --mode milestone \
    --milestone M1 \
    --round 3 \
    --confirm-round \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones mock-out/sub/milestones.md \
    --output mock-out/sub/audit-3c-err.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR"

assert_fail "codex auditor live --confirm-round without --no-enforce-3c-gate fails confirm-gate" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-codex-auditor.sh" \
    --mode milestone \
    --milestone M1 \
    --round 3 \
    --confirm-round \
    --confirm-scope "abc..def" \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones mock-out/sub/milestones.md \
    --output mock-out/sub/audit-3c-blocked-wrapper.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR"

assert_fail "invoke-auditor --agent codex live --confirm-round without --no-enforce-3c-gate fails confirm-gate" bash -c '
  cd "$1" && PATH="$2:$PATH" bash "$3/invoke-auditor.sh" \
    --agent codex \
    --mode milestone \
    --milestone M1 \
    --round 3 \
    --confirm-round \
    --confirm-scope "abc..def" \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones mock-out/sub/milestones.md \
    --output mock-out/sub/audit-3c-blocked-entry.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR"

CODEX_PROMPT_SCOPE_FILE="$TMP_DIR/codex-prompt-scope.txt"
assert_ok "codex auditor --confirm-round --confirm-scope --no-enforce-3c-gate passes 3C rules and scope in prompt" bash -c '
  cd "$1" && PATH="$2:$PATH" MOCK_CODEX_PROMPT_OUT="$4" bash "$3/invoke-codex-auditor.sh" \
    --mode milestone \
    --milestone M1 \
    --round 3 \
    --confirm-round \
    --confirm-scope "abc..def" \
    --no-enforce-3c-gate \
    --workdir ../repo-demo \
    --request inputs/req.md \
    --milestones mock-out/sub/milestones.md \
    --output mock-out/sub/audit-3c-scope.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR" "$CODEX_PROMPT_SCOPE_FILE"
assert_ok "codex 3C prompt includes 確認輪 3C" grep -Fq '確認輪 3C' "$CODEX_PROMPT_SCOPE_FILE"
assert_ok "codex 3C prompt restricts scope to 第 3 輪修正 diff" grep -Fq '第 3 輪修正 diff' "$CODEX_PROMPT_SCOPE_FILE"
assert_ok "codex 3C prompt enforces 第一層硬阻塞" grep -Fq '第一層硬阻塞' "$CODEX_PROMPT_SCOPE_FILE"
assert_ok "codex 3C prompt with --confirm-scope receives exact range" grep -Fq 'abc..def' "$CODEX_PROMPT_SCOPE_FILE"
assert_ok "codex prompt keeps literal backticked command guidance" grep -Fq '`<命令>`' "$CODEX_PROMPT_SCOPE_FILE"

git -C "$GIT_REPO_DIR" config user.name "Selftest User"
git -C "$GIT_REPO_DIR" config user.email "selftest@example.com"
git -C "$GIT_REPO_DIR" config commit.gpgsign false
printf 'base\n' > "$GIT_REPO_DIR/README.md"
git -C "$GIT_REPO_DIR" add README.md
git -C "$GIT_REPO_DIR" commit -q -m "chore: base commit"
BASE_3C_SHA="$(git -C "$GIT_REPO_DIR" rev-parse HEAD)"
printf 'round 3 fix\n' > "$GIT_REPO_DIR/README.md"
git -C "$GIT_REPO_DIR" add README.md
git -C "$GIT_REPO_DIR" commit -q -m "fix: round 3 update"
HEAD_3C_SHA="$(git -C "$GIT_REPO_DIR" rev-parse HEAD)"

printf '%s\n' \
  '# Review Pack: M1' \
  '' \
  '### 硬阻塞判定' \
  '- 無硬阻塞' \
  '' \
  '### 總結' \
  '- 硬阻塞數量: 0' \
  '<''<''<審查包結束>>>' > "$CALLER_DIR/inputs/rp-3c-clean.md"

printf '%s\n' \
  '# Audit Report: M1 Round 2' \
  '' \
  '1. 審查範圍與依據' \
  '- M1' \
  '' \
  '2. 驗收標準逐項核對' \
  '- AC-1: README.md:1' \
  '' \
  '3. 問題清單' \
  '- [建議] 補充說明（README.md:1）' \
  '' \
  '4. 未驗證項目與原因' \
  '- 無' \
  '' \
  '審計結論：需修正' > "$CALLER_DIR/inputs/prev-3c-clean.md"

CODEX_PROMPT_3C_QUALIFIED_FILE="$TMP_DIR/codex-prompt-3c-qualified.txt"
assert_ok "codex auditor live --confirm-round passes default 3C confirm-gate with all 5 qualifications" bash -c '
  cd "$1" && PATH="$2:$PATH" MOCK_CODEX_PROMPT_OUT="$4" bash "$3/invoke-codex-auditor.sh" \
    --mode milestone \
    --milestone M1 \
    --round 3 \
    --confirm-round \
    --confirm-scope "$5" \
    --review-pack inputs/rp-3c-clean.md \
    --prev-audit inputs/prev-3c-clean.md \
    --user-authorized \
    --workdir ../git-repo-demo \
    --request inputs/req.md \
    --milestones mock-out/sub/milestones.md \
    --output mock-out/sub/audit-3c-qualified.md
' _ "$CALLER_DIR" "$MOCK_BIN" "$SCRIPTS_DIR" "$CODEX_PROMPT_3C_QUALIFIED_FILE" "${BASE_3C_SHA}..${HEAD_3C_SHA}"
assert_ok "codex auditor live qualified 3C writes audit report" test -s "$CALLER_DIR/mock-out/sub/audit-3c-qualified.md"
assert_ok "codex auditor live qualified 3C prompt includes exact commit range" grep -Fq "${BASE_3C_SHA}..${HEAD_3C_SHA}" "$CODEX_PROMPT_3C_QUALIFIED_FILE"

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

# 10. RAG reference integration checks
for rag_role in explorer planner builder auditor sentinel; do
  assert_ok "roles.md documents $rag_role RAG conditional step" \
    grep -Eq "WORKFLOW_RAG_DB.*tw_adapter\.py ${rag_role}.*rag_query.*rag_verify" "$SKILL_DIR/references/roles.md"
done
assert_ok "artifacts.md context-map template includes ## 相關知識庫約束" \
  grep -Fxq '## 相關知識庫約束' "$SKILL_DIR/references/artifacts.md"
assert_ok "audit-checklist.md includes approved ruling check" \
  grep -Fq 'approved' "$SKILL_DIR/references/audit-checklist.md"
assert_ok "audit-checklist.md includes SOURCE_HASH_MISMATCH check" \
  grep -Fq 'SOURCE_HASH_MISMATCH' "$SKILL_DIR/references/audit-checklist.md"

# 11. Local memory (agent-context) reference integration checks
assert_ok "roles.md includes local memory section for WORKFLOW_AC_ROOT" \
  grep -Fq 'WORKFLOW_AC_ROOT' "$SKILL_DIR/references/roles.md"
assert_ok "roles.md documents WORKFLOW_AC_PYTHON" \
  grep -Fq 'WORKFLOW_AC_PYTHON' "$SKILL_DIR/references/roles.md"
assert_ok "roles.md documents agent_context.cli workflow <role>" \
  grep -Fq 'agent_context.cli workflow' "$SKILL_DIR/references/roles.md"
for ac_role in explorer planner builder auditor sentinel; do
  assert_ok "roles.md documents $ac_role local memory rule" \
    grep -Eq "workflow ${ac_role}|${ac_role}.*64" "$SKILL_DIR/references/roles.md"
done
assert_ok "roles.md documents read-only MCP search_context and get_context" \
  grep -Eq 'search_context.*get_context|get_context.*search_context' "$SKILL_DIR/references/roles.md"
assert_ok "roles.md documents [ac:SRC_ID/REL_PATH] citation format" \
  grep -Fq '[ac:SRC_ID/REL_PATH]' "$SKILL_DIR/references/roles.md"
assert_ok "roles.md documents sentinel fixed exit 64" \
  grep -Eq 'sentinel.*64|64.*sentinel' "$SKILL_DIR/references/roles.md"

assert_ok "audit-checklist.md includes WORKFLOW_AC_ROOT check" \
  grep -Fq 'WORKFLOW_AC_ROOT' "$SKILL_DIR/references/audit-checklist.md"
assert_ok "audit-checklist.md includes [ac:SRC_ID/REL_PATH] and context-map.md check" \
  grep -Eq '\[ac:SRC_ID/REL_PATH\].*context-map\.md|context-map\.md.*\[ac:SRC_ID/REL_PATH\]' "$SKILL_DIR/references/audit-checklist.md"
assert_ok "audit-checklist.md includes read-only MCP and auditor CLI check" \
  grep -Eq 'search_context.*get_context.*agent_context\.cli workflow auditor' "$SKILL_DIR/references/audit-checklist.md"

assert_ok "artifacts.md context-map template includes ## 本機記憶脈絡" \
  grep -Fxq '## 本機記憶脈絡' "$SKILL_DIR/references/artifacts.md"
assert_ok "artifacts.md documents WORKFLOW_AC_ROOT and [ac:SRC_ID/REL_PATH]" \
  grep -Eq 'WORKFLOW_AC_ROOT.*\[ac:SRC_ID/REL_PATH\]' "$SKILL_DIR/references/artifacts.md"

# 12. research-synthesis validation
cat > "$RUN_DIR/research-synthesis-ok.md" <<'EOF'
# Research Synthesis

## 調研範圍與子任務清單
- t1: inspect core

## 客觀事實與程式碼證據
- src/core.sh:10 verified

## 技術方案比較與取捨
- Option A vs B

## 未決風險與待 Planner 裁定事項
- Confirm interface boundary
EOF
assert_ok "valid research-synthesis.md passes" bash "$SCRIPTS_DIR/check-artifacts.sh" research-synthesis "$RUN_DIR/research-synthesis-ok.md"

cat > "$RUN_DIR/research-synthesis-missing.md" <<'EOF'
# Research Synthesis

## 調研範圍與子任務清單
- t1

## 客觀事實與程式碼證據
- fact

## 技術方案比較與取捨
- opt
EOF
assert_fail "research-synthesis.md missing section fails" bash "$SCRIPTS_DIR/check-artifacts.sh" research-synthesis "$RUN_DIR/research-synthesis-missing.md"

cat > "$RUN_DIR/research-synthesis-empty.md" <<'EOF'
# Research Synthesis

## 調研範圍與子任務清單
- t1

## 客觀事實與程式碼證據

## 技術方案比較與取捨
- opt

## 未決風險與待 Planner 裁定事項
- risk
EOF
assert_fail "research-synthesis.md empty section fails" bash "$SCRIPTS_DIR/check-artifacts.sh" research-synthesis "$RUN_DIR/research-synthesis-empty.md"

# 13. Windows drive path normalization (C:\ and C:/) before existence checks
SLICE_WIN_ERR="$(bash "$SCRIPTS_DIR/slice-milestone.sh" \
  --milestones 'C:\wf_nonexistent_win_test\milestones.md' \
  --milestone M1 \
  --output "$TMP_DIR/win-slice-out.md" 2>&1 || true)"
assert_ok "slice-milestone normalizes C:\\ --milestones before file check" grep -Fq '/c/wf_nonexistent_win_test/milestones.md' <<<"$SLICE_WIN_ERR"
assert_fail "slice-milestone error does not keep raw C:\\ prefix" grep -Fq 'C:\wf_nonexistent_win_test' <<<"$SLICE_WIN_ERR"

SLICE_WIN_REQ_ERR="$(bash "$SCRIPTS_DIR/slice-milestone.sh" \
  --milestones "$RUN_DIR/milestones.md" \
  --milestone M1 \
  --request 'D:/wf_nonexistent_win_test/request.md' \
  --output "$TMP_DIR/win-slice-out.md" 2>&1 || true)"
assert_ok "slice-milestone normalizes D:/ --request before file check" grep -Fq '/d/wf_nonexistent_win_test/request.md' <<<"$SLICE_WIN_REQ_ERR"

SLICE_WIN_CON_ERR="$(bash "$SCRIPTS_DIR/slice-milestone.sh" \
  --milestones "$RUN_DIR/milestones.md" \
  --milestone M1 \
  --constraints 'C:\wf_nonexistent_win_test\constraints.md' \
  --output "$TMP_DIR/win-slice-out.md" 2>&1 || true)"
assert_ok "slice-milestone normalizes C:\\ --constraints before file check" grep -Fq '/c/wf_nonexistent_win_test/constraints.md' <<<"$SLICE_WIN_CON_ERR"

PRE_AUDIT_WIN_WD_ERR="$(bash "$SCRIPTS_DIR/pre-audit.sh" \
  --workdir 'C:\wf_nonexistent_win_test\repo' \
  --milestones "$RUN_DIR/milestones.md" \
  --milestone M1 \
  --round 1 \
  --output "$TMP_DIR/win-rp.md" 2>&1 || true)"
assert_ok "pre-audit normalizes C:\\ --workdir before dir check" grep -Fq '/c/wf_nonexistent_win_test/repo' <<<"$PRE_AUDIT_WIN_WD_ERR"

PRE_AUDIT_WIN_MS_ERR="$(bash "$SCRIPTS_DIR/pre-audit.sh" \
  --workdir "$GIT_REPO_DIR" \
  --milestones 'C:/wf_nonexistent_win_test/milestones.md' \
  --milestone M1 \
  --round 1 \
  --output "$TMP_DIR/win-rp.md" 2>&1 || true)"
assert_ok "pre-audit normalizes C:/ --milestones before file check" grep -Fq '/c/wf_nonexistent_win_test/milestones.md' <<<"$PRE_AUDIT_WIN_MS_ERR"

PRE_AUDIT_WIN_REQ_ERR="$(bash "$SCRIPTS_DIR/pre-audit.sh" \
  --workdir "$GIT_REPO_DIR" \
  --milestones "$RUN_DIR/milestones.md" \
  --milestone M1 \
  --round 1 \
  --request 'C:\wf_nonexistent_win_test\request.md' \
  --output "$TMP_DIR/win-rp.md" 2>&1 || true)"
assert_ok "pre-audit normalizes C:\\ --request before file check" grep -Fq '/c/wf_nonexistent_win_test/request.md' <<<"$PRE_AUDIT_WIN_REQ_ERR"

PRE_AUDIT_WIN_CON_ERR="$(bash "$SCRIPTS_DIR/pre-audit.sh" \
  --workdir "$GIT_REPO_DIR" \
  --milestones "$RUN_DIR/milestones.md" \
  --milestone M1 \
  --round 1 \
  --constraints 'D:/wf_nonexistent_win_test/constraints.md' \
  --output "$TMP_DIR/win-rp.md" 2>&1 || true)"
assert_ok "pre-audit normalizes D:/ --constraints before file check" grep -Fq '/d/wf_nonexistent_win_test/constraints.md' <<<"$PRE_AUDIT_WIN_CON_ERR"

AUDITOR_WIN_SLICE_ERR="$(bash "$SCRIPTS_DIR/invoke-auditor.sh" \
  --mode final \
  --workdir "$GIT_REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --slice 'C:\wf_nonexistent_win_test\slice.md' \
  --output "$TMP_DIR/win-audit.md" \
  --dry-run 2>&1 || true)"
assert_ok "invoke-auditor normalizes C:\\ --slice before file check" grep -Fq '/c/wf_nonexistent_win_test/slice.md' <<<"$AUDITOR_WIN_SLICE_ERR"

AUDITOR_WIN_RP_ERR="$(bash "$SCRIPTS_DIR/invoke-auditor.sh" \
  --mode final \
  --workdir "$GIT_REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --review-pack 'D:/wf_nonexistent_win_test/review-pack.md' \
  --output "$TMP_DIR/win-audit.md" \
  --dry-run 2>&1 || true)"
assert_ok "invoke-auditor normalizes D:/ --review-pack before file check" grep -Fq '/d/wf_nonexistent_win_test/review-pack.md' <<<"$AUDITOR_WIN_RP_ERR"

AUDITOR_WIN_PREV_ERR="$(bash "$SCRIPTS_DIR/invoke-auditor.sh" \
  --mode final \
  --workdir "$GIT_REPO_DIR" \
  --request "$RUN_DIR/request.md" \
  --milestones "$RUN_DIR/milestones.md" \
  --prev-audit 'C:\wf_nonexistent_win_test\prev-audit.md' \
  --output "$TMP_DIR/win-audit.md" \
  --dry-run 2>&1 || true)"
assert_ok "invoke-auditor normalizes C:\\ --prev-audit before file check" grep -Fq '/c/wf_nonexistent_win_test/prev-audit.md' <<<"$AUDITOR_WIN_PREV_ERR"

echo "========================================"
echo "Selftest summary: PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
