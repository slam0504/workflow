# 審計／審查改由 Claude 執行 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 讓 teamwork-workflow 的審計與 git-branch-workflow 的審查完全由獨立、唯讀的 `claude -p` session 執行，不再依賴 Codex。

**Architecture:** `invoke-codex-auditor.sh` 改名為 `invoke-claude-auditor.sh`，介面不變、底層指令換成設計文件 5.3 的 `claude -p` 唯讀指令；planner 模型預設改 `opus`；兩包 skill 的文件同步改寫。

**Tech Stack:** bash、Claude Code CLI 2.1.337、`teamwork-workflow/tests/selftest.sh`。

**Spec:** `docs/superpowers/specs/2026-12-07-claude-only-audit-design.md`

## Global Constraints

- 唯讀審計／審查指令固定為：`claude -p --permission-mode plan --setting-sources "" --tools "Read,Glob,Grep,Bash" --allowedTools "Bash(git diff:*)" "Bash(git log:*)" "Bash(git show:*)" "Bash(git status:*)" --model "${MODEL:-opus}" --output-format text --no-session-persistence`（Task 4 實測後追加 --add-dir，見設計文件 5.3）
- 模型預設一律寫 `opus` 別名，不寫死版本；`--model` 可覆寫。
- 模型等級：`high` = `opus`、`default` = `inherit`、`fast` = `sonnet`、`lite` = `haiku`。
- 不改：`git-branch-workflow/git-branch-workflow-draft*.md`、`git-branch-workflow/sim-v0.*.sh`、修訂紀錄中的歷史描述。
- 文件用台灣慣用語；校對對照 `~/.claude/docs/memories/approved/taiwan-wording-vocabulary.md`。
- 結論行格式不變：最後一行嚴格為 `審計結論：通過` 或 `審計結論：需修正`。

## Review Focus

1. 審計 session 輸出為空或 `claude` 非 0 結束 → 腳本必須非 0 結束、不留下半成品 `--output`。（Task 1 測試）
2. 審計輸出最後一行不是合法結論 → `check-artifacts.sh audit` 失敗，腳本非 0。（Task 1 測試）
3. `--output` 用相對路徑、從不同 cwd 呼叫 → 輸出寫在呼叫者目錄，不寫進 workdir。（Task 1 沿用既有測試）
4. 找不到 `claude` 指令 → 明確錯誤訊息並非 0。（Task 1 測試）
5. 文件殘留 `codex` 字樣導致宿主誤呼叫 Codex → selftest 檢查 skill 目錄內無 `codex`。（Task 2 測試）

---

### Task 1: Claude auditor 腳本與 planner 模型預設

**Files:**
- Rename: `teamwork-workflow/skill/scripts/invoke-codex-auditor.sh` → `teamwork-workflow/skill/scripts/invoke-claude-auditor.sh`（`git mv`）
- Modify: `teamwork-workflow/skill/scripts/invoke-claude-planner.sh`（`MODEL` 預設）
- Test: `teamwork-workflow/tests/selftest.sh` 第 1、8、8b、8c 節

**Interfaces:**
- Produces: `invoke-claude-auditor.sh --mode <milestone|final> --workdir <dir> --request <f> --milestones <f> --output <f> [--milestone MN --round R] [--checklist <f>] [--model <m>] [--dry-run]`，參數與 dry-run 前綴輸出格式（`[DRY-RUN] workdir:    ...` 等）與舊腳本完全相同；`[DRY-RUN] command:` 行改印新的 `claude` 指令。

- [ ] **Step 1: 改寫 selftest（先讓它失敗）**
  - 第 1 節路徑清單 `./scripts/invoke-codex-auditor.sh` → `./scripts/invoke-claude-auditor.sh`。
  - 第 8 節：milestone／final dry-run 改呼叫新腳本，斷言輸出含 `claude -p`、`--permission-mode plan`、`--setting-sources ''`（`printf %q` 對空字串印 `''`）、`--no-session-persistence`、`--model opus`、`Bash\(git\ diff:\*\)`（以 `grep -F` 比對 `%q` 後的實際字串，實作時先印一次確認）；斷言不含 `codex`。
  - 第 7 節新增：planner dry-run 含 `--model opus`；加 `--model sonnet` 時含 `--model sonnet`。
  - 第 8b 節：auditor 相對路徑測試保留五個 normalizes 斷言與「無 `..`」「不建立 output dir」；刪除 `-C ... -s read-only -o` 斷言與兩個 `--skip-git-repo-check` 斷言（含 `GIT_REPO_DIR` 區塊）。
  - 第 8c 節：刪除假 `codex`；假 `claude` 改為依參數判斷：參數含 `--setting-sources` 時印 `# Audit\n\n審計結論：通過`，否則印原本的 milestones 內容。auditor 非 dry-run 三個斷言改呼叫新腳本。
  - 第 8c 節新增 Review Focus 1、2、4 的測試：
    - `MOCK_EMPTY` 目錄的假 `claude` 不輸出任何內容 → `assert_fail "claude auditor fails on empty output"`，並 `assert_ok "no partial audit output left" test ! -e <output>`。
    - `MOCK_BADVERDICT` 的假 `claude` 印 `# Audit\n\n大概通過吧` → `assert_fail "claude auditor fails on invalid verdict"`。
    - `PATH="/usr/bin:/bin"` 執行（無 `claude`）→ `assert_fail "claude auditor fails when claude CLI missing"`。
  - 測試名稱中的 `codex` 一律改為 `claude auditor`。

- [ ] **Step 2: 跑 selftest 確認失敗**
  Run: `bash teamwork-workflow/tests/selftest.sh`
  Expected: 結尾 `FAIL=` 大於 0（新腳本不存在）。

- [ ] **Step 3: `git mv` 並改寫 `invoke-claude-auditor.sh`**
  - `CMD` 改為 Global Constraints 的指令陣列（`--model` 一律帶，值 `${MODEL:-opus}`）；刪除 `--skip-git-repo-check` 判斷。
  - 執行方式比照 `invoke-claude-planner.sh:139-150`：`cd "$WORKDIR"` 後把 stdout 寫到 `${OUTPUT}.tmp`，空檔則刪除並 `Error: claude produced empty output` 非 0；非空才 `mv` 到 `$OUTPUT`，再跑 `check-artifacts.sh audit`；`check-artifacts` 失敗時腳本非 0（`set -e` 已涵蓋）。
  - `command -v claude` 檢查訊息：`Error: claude CLI not found in PATH`。
  - prompt：「Codex Auditor」→「Claude Auditor」；新增要求「報告第一行寫：審計引擎：Claude Code CLI（模型 ${MODEL:-opus}，獨立唯讀 session）」；「唯讀沙盒限制」改為「唯讀權限限制（只能執行 git diff／log／show／status）」。
  - usage 字串中的腳本名稱更新。

- [ ] **Step 4: planner `MODEL` 預設改為 `opus`**
  `invoke-claude-planner.sh` 的 `MODEL=""` → `MODEL="opus"`，`--model` 一律加入 `CMD`。

- [ ] **Step 5: 跑 selftest 確認通過**
  Run: `bash teamwork-workflow/tests/selftest.sh`
  Expected: `FAIL=0`，記下實際 PASS 數。

- [ ] **Step 6: Commit**
  ```bash
  git add -A teamwork-workflow/skill/scripts teamwork-workflow/tests/selftest.sh
  git commit  # feat(teamwork-workflow): 審計改由獨立唯讀 claude -p session 執行
  ```

### Task 2: teamwork-workflow 文件同步

**Files:**
- Modify: `teamwork-workflow/teamwork-spec.md`、`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/{runtime-adapters,roles,artifacts,audit-checklist}.md`、`teamwork-workflow/README.md`
- Test: `teamwork-workflow/tests/selftest.sh` 第 1b 節

**Interfaces:**
- Consumes: Task 1 的腳本名稱 `invoke-claude-auditor.sh` 與參數。

- [ ] **Step 1: selftest 第 1b 節新增檢查（先失敗）**
  `assert_fail "skill dir has no codex reference" grep -rqi codex "$SKILL_DIR"`；`assert_fail "teamwork-spec has no codex outside revision notes" ...`（spec 的修訂說明段落若需提到舊版 Codex，用「舊版外部審計 CLI」措辭，讓整份 spec 也可直接 `grep -qi codex` 檢查）。
- [ ] **Step 2: 跑 selftest 確認這兩項失敗**
- [ ] **Step 3: 改寫文件**
  - `teamwork-spec.md`：版本 v0.3；原則 3 改為「規劃與審計固定由 Claude CLI 各自另開乾淨唯讀 session 執行；即使宿主本身就是 Claude Code，審計仍必須透過腳本另開 session，不得在實作對話中自審」；所有 `invoke-codex-auditor.sh` → 新名稱；加入修訂說明（v0.3：審計改由 Claude 執行、模型預設 `opus`、5.3 的唯讀限制與剩餘風險）。
  - `SKILL.md`：description 的 Codex 句改為 Claude CLI（獨立唯讀 session）；角色表 Auditor 列改為 `Claude CLI`／`claude -p`（唯讀，`--setting-sources ""`）；第 72 行「交給 Codex」→「交給 Claude Auditor」，括號說明改為「即使宿主是 Claude Code，仍必走本腳本開獨立唯讀 session」；兩個指令區塊的腳本名稱。
  - `runtime-adapters.md`：模型對應表 Claude Code 欄 `high` 寫 `model: "opus"`（方案內最新 Opus，目前 Opus 5.5）；第 16 行說明更新；第 3 節「宿主本身就是 Codex」條目改為「宿主本身就是 Claude Code：審計不可在同一個實作對話自審，必須執行 `invoke-claude-auditor.sh`」，並與既有規劃條目合併；新增一條「審計者無法跑測試，測試證據以 Builder 實測輸出為準」。
  - `roles.md`、`artifacts.md`、`audit-checklist.md`：Codex → Claude Auditor，腳本名稱更新。
  - `teamwork-workflow/README.md`：開頭分工說明、目錄樹腳本名稱。
- [ ] **Step 4: 跑 selftest 確認 `FAIL=0`**
- [ ] **Step 5: Commit**（`docs(teamwork-workflow): 規格與 skill 文件改為 Claude 審計`）

### Task 3: git-branch-workflow skill 與根目錄 README

**Files:**
- Modify: `git-branch-workflow/skill/SKILL.md`（description、第 1 節角色表、第 5 節、第 91 行附近審查者限制、其他提到 Codex 處）、`README.md`

**Interfaces:**
- Consumes: Global Constraints 的唯讀指令。

- [ ] **Step 1: 改寫 SKILL.md**
  - description：「審查交給 Codex（唯讀）」→「審查交給獨立的唯讀 claude -p session」；移除「Codex 用 $git-branch-workflow」。
  - 角色表：審查者列執行環境改為「獨立 `claude -p` 唯讀 session」。
  - 第 5 節送審指令：在 `<階段 worktree>` 內執行 Global Constraints 指令，`> <審查紀錄>` 寫出；prompt 改為「你是 git-branch-workflow 的審查者。依草案 4.4 審查 <topic>-p<N> 第 <M> 輪：基準 SHA …、受審 SHA …、交接紀錄 …。草案路徑：<repo>/git-branch-workflow/git-branch-workflow-draft.md（整合者填入實際絕對路徑）。最後的回覆就是完整審查紀錄。」；說明改為唯讀由 `--setting-sources ""`＋`--allowedTools`＋plan mode 保證，無法跑測試時列為未驗證；補一句輸出為空時視為審查失敗、不得當作通過。
  - 其餘 Codex 字樣改為「審查者」或「Claude 審查者」。
- [ ] **Step 2: 根目錄 `README.md`**：兩個工作流的分工描述、symlink 安裝段移除 `~/.agents/skills`（Codex）那行與 teamwork 的 Codex 說明；驗證狀態更新為本次 selftest 實際數字。
- [ ] **Step 3: 檢查**
  Run: `grep -rn -i codex . --exclude-dir=.git --exclude-dir=.remember | grep -v -e 'draft' -e 'sim-v0' -e 'docs/superpowers'`
  Expected: 無輸出。
  Run: `bash git-branch-workflow/sim-v0.6.sh`
  Expected: `結果：68 過 0 敗`。
- [ ] **Step 4: Commit**（`docs(git-branch-workflow): 審查改由獨立唯讀 claude -p session 執行`）

### Task 4: 真實呼叫驗證與 PR

- [ ] **Step 1: 確認 `opus` 別名對應的模型**
  Run: `claude -p --model opus --output-format json --no-session-persistence "回覆 ok" | python3 -I -c "import json,sys;print(list(json.load(sys.stdin)['modelUsage']))"`
  Expected: 列出的模型 ID 為 `claude-opus-5-5`（若不同，如實記錄並回報使用者）。
- [ ] **Step 2: 真實 milestone 審計**
  在暫存目錄建一個小 git repo（一個 `add.sh` 與 `test.sh`），用 `init-run.sh` 建 run、手寫 `request.md`／`milestones.md`（M1），執行 `invoke-claude-auditor.sh --mode milestone --milestone M1 --round 1`。
  Expected: exit 0；報告第一行含「審計引擎：Claude Code CLI」；最後一行為合法結論；暫存 repo `git status --porcelain` 無變化。
- [ ] **Step 3: 本分支審查（新流程第一次使用）**
  在 repo 根目錄以 Global Constraints 指令執行審查，prompt 指定基準 `main`、受審 `HEAD`、依據設計文件與本計畫，輸出到 `/tmp/review-claude-only-audit-r1.md`。結論需修正時修正後重審。
- [ ] **Step 4: 推送並開 PR**，PR 說明列出：修改摘要、5.3 實測結果與剩餘風險、selftest／sim 實際數字、真實呼叫結果、審查結論、未驗證項目（其他宿主上的行為）。
