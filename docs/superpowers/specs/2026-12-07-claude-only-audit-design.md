# 審計／審查改由 Claude 執行（Claude-only）設計

- 日期：2026-12-07
- 狀態：已核准（2026-12-07），已實作
- 分支：`feat/claude-only-audit`（基準：`main` @ `9cdfd7d`，已含 PR #1）

## 1. 目的

公司電腦只會安裝 Claude Code，方案最高模型為 Opus 5.5。目前 teamwork-workflow 的審計與 git-branch-workflow 的審查固定交給 Codex CLI，在公司電腦上會在第一次審計就停下來。本次把兩包 skill 改成完全由 Claude 執行，並以 Opus 5.5 為模型上限。

## 2. 目標／非目標／反目標

- 目標
  - teamwork-workflow：審計改由獨立、乾淨、唯讀的 `claude -p` session 執行，規劃與審計預設模型為 `opus` 別名（指向方案內最新的 Opus，目前為 Opus 5.5），不寫死版本。
  - git-branch-workflow：送審改由同樣方式的 `claude -p` session 執行。
  - 模型等級對應以方案內最新 Opus 為上限：`high` = `opus`（目前為 Opus 5.5）、`default` = 沿用主 session、`fast` = Sonnet、`lite` = Haiku。
  - 所有文件、腳本、selftest 不再依賴 Codex，selftest 全數通過。
- 非目標
  - 不保留 Codex 路徑、不做雙引擎設定（使用者選 A，需要時從 git 歷史找回）。
  - 不修改 git-branch-workflow 草案正文的指令區塊（草案正文未綁定審查工具；修訂紀錄中的 Codex 屬歷史，不改）。
  - 不改歷史版本草案 `draft-v0.*.md`、`sim-v0.*.sh`。
- 反目標
  - 審計在實作者自己的對話裡進行（自己審自己）。
  - 審計報告看不出是哪個引擎、哪個模型審的。
  - 審計 session 有能力修改檔案或執行 git 寫入。

## 3. 限制

- 審計者與實作者同屬 Claude，失去跨廠商交叉檢查；以「另開乾淨 session、不保留 session、唯讀工具、獨立審計 prompt」降低偏誤，並在報告中揭露。
- `claude -p` 非互動模式下無法回答權限詢問，唯讀能力只能靠 `--permission-mode plan` 與 `--tools` 白名單限制。

## 4. 考慮過的做法

| 做法 | 取捨 | 結果 |
|---|---|---|
| A. 直接把 Codex 換成 Claude | 改動最小、只有一套流程；其他電腦要用 Codex 需從 git 歷史找回 | **使用者選擇** |
| B. 環境變數指定審計引擎，預設 Claude | 兩邊都能用；腳本、文件、測試要維護兩套，工作量約 1.5–2 倍 | 未採用 |
| C. 偵測不到 `codex` 自動改用 Claude | 審計獨立性隨環境無聲改變，違反 Fail Loud | 排除 |

審計方式由使用者指定：另開乾淨的唯讀 `claude -p` session。

## 5. 設計

### 5.1 teamwork-workflow

1. `skill/scripts/invoke-codex-auditor.sh` 以 `git mv` 改名為 `invoke-claude-auditor.sh`，介面（參數、`--dry-run`、輸出路徑處理、`check-artifacts.sh audit` 驗證、最後一行結論檢查）保持不變。執行指令改為：
   5.3 的指令，在 `--workdir` 內執行，stdout 先寫暫存檔、非空才移到 `--output`（沿用 planner 的寫法）。移除 `--skip-git-repo-check` 相關邏輯。
2. 審計 prompt 改稱「Claude Auditor」，並要求報告開頭註明「審計引擎：Claude Code CLI（<model>，獨立唯讀 session）」。
3. `invoke-claude-planner.sh` 的 `--model` 預設改為 `opus`（仍可用 `--model` 覆寫）。
4. 文件同步：`teamwork-spec.md`（版本升 v0.3、原則 3 改寫、修訂說明）、`skill/SKILL.md`（description、角色表、Phase 2 指令）、`references/runtime-adapters.md`（模型對應表、宿主為 Claude Code 時審計不可在主 session 自審）、`references/roles.md`、`references/artifacts.md`、`references/audit-checklist.md`、`teamwork-workflow/README.md`。
5. `tests/selftest.sh`：Codex 相關測試改為測 Claude auditor（dry-run 指令含 `claude -p`、`--permission-mode plan`、`--model opus`、`--no-session-persistence`，不含 `codex`；非 dry-run 用假的 `claude` 執行檔驗證輸出路徑與結論檢查），並新增「repo 內 skill 與腳本不再出現 `codex`」的檢查（排除歷史檔案）。

### 5.2 git-branch-workflow

1. `skill/SKILL.md`：description、角色表的審查者改為「Claude 審查者（獨立 `claude -p` 唯讀 session）」；第 5 節送審指令改為在階段 worktree 內執行 `claude -p ...`（同 5.1 的旗標），stdout 寫入審查紀錄；prompt 不再用 Codex 的 `$git-branch-workflow` 語法，改為直接指向草案 4.4 的路徑。
2. 審查者需要讀 `git diff`／`git log`，唯讀工具白名單需包含只讀的 git 指令（見 5.3）。

### 5.3 唯讀工具白名單（2026-12-07 已用 Claude Code 2.1.337 實測）

實測結果（暫存 git repo、`--model sonnet`）：

1. `--permission-mode plan --tools "Read,Glob,Grep,Bash"`：`git log` 可執行；`bash -c 'echo ok'` 被權限機制擋下（「This command requires approval」）。
2. 同上設定時，審計 session 會載入使用者的 `~/.claude/settings.json`，其中有 `Bash(/usr/local/bin/python3:*)`、`Bash(go run:*)`、`Bash(make lint-fix:*)` 等 allow 規則；以 python 寫檔的請求沒有執行，但那是模型依 plan mode 自行拒絕，不是權限機制擋下。
3. `--setting-sources "" --allowedTools "Bash(git diff:*)" "Bash(git log:*)" "Bash(git show:*)"`（`--permission-mode default`）：python 寫檔被權限機制擋下、未建立檔案；`git log` 可執行。

因此兩個唯讀 session（teamwork 審計、git-branch-workflow 審查）統一使用：

```
claude -p --permission-mode plan --setting-sources "" \
  --tools "Read,Glob,Grep,Bash" \
  --allowedTools "Bash(git diff:*)" "Bash(git log:*)" "Bash(git show:*)" "Bash(git status:*)" \
  --model "${MODEL:-opus}" --output-format text --no-session-persistence
```

- `--setting-sources ""`：不載入 user／project／local 設定的 allow 規則，避免使用者或目標 repo 的放行規則讓審計者寫檔。
- plan mode 再加一層模型端的唯讀約束。
- 剩餘風險：`git diff --output=<file>` 等少數 git 選項可寫檔，`Bash(git diff:*)` 會放行；只靠 plan mode 約束，於文件中揭露。
- 審計者無法跑測試：測試結果以 Builder／階段執行者留下的實測輸出為依據，審計者要獨立重跑的指令列為未驗證項目（與原本 Codex 唯讀沙盒的限制相同）。
- planner 只有 `Read,Glob,Grep`、沒有 Bash，維持原旗標，只改模型預設。
- Task 4 實測發現審計 session 無法讀取 cwd 以外的檔案，指令追加 `--add-dir <request／milestones／checklist 所在目錄>`（git-branch 審查為 `<紀錄 worktree> <草案所在目錄>`）。

### 5.4 根目錄 README

更新兩個工作流的分工與驗證狀態描述。

## 6. 驗證策略

- `bash teamwork-workflow/tests/selftest.sh` 全數通過（項目數會變動，回報實際數字）。
- `bash git-branch-workflow/sim-v0.6.sh` 68/68 通過（本次不改草案指令區塊，作為未受影響的確認）。
- `grep -rn -i codex`：除歷史草案、修訂紀錄、`sim-v0.*.sh` 外無結果。
- 真實呼叫：用 `invoke-claude-auditor.sh` 對一個小型範例 run 實際跑一次 milestone 審計，確認報告格式、最後一行結論、唯讀限制，以及 `opus` 別名在公司方案上實際對應到 Opus 5.5。
- 本次變更本身的審查：以新的 Claude 審查方式（獨立 `claude -p` 唯讀 session）審查本分支，作為新流程的第一次實際使用。
- 無法在本機驗證：其他宿主（AGY、Cursor 等）上的行為。

## 7. 實作者自行判斷的部分

- selftest 新舊測試的對應方式與命名。
- 文件中措辭的細部調整（須對照台灣用語詞表）。
