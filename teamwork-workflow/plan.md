# 規劃書：teamwork-workflow

- **Topic**：`teamwork-workflow`
- **整合分支**：`feat/teamwork-workflow`
- **Base Tag**：`teamwork-workflow-base-v1`
- **Refs**：`teamwork-workflow-plan-v1`
- **驗證指令**：`bash teamwork-workflow/tests/selftest.sh`

## 目標

新增跨 AI Agent 通用的 `teamwork-workflow` 工作流規格、Skill（AGY / Claude Code / Codex / 一般具 Shell 能力的 Agent 皆可用，規劃固定交給 Claude CLI 唯讀模式、審計固定交給 Codex CLI 唯讀模式）、執行與驗證腳本，以及自動化驗收測試，並同步更新 repo 根目錄 `README.md`。

## 階段清單

### p1：`feat/teamwork-workflow-p1-skill`

| 欄位 | 說明 |
|---|---|
| 範圍 | `teamwork-workflow/` 全部檔案（`README.md`, `teamwork-spec.md`, `skill/**`, `tests/selftest.sh`）以及根目錄 `README.md` |
| 前置階段 | 無 |
| 共用檔案負責者 | p1（單一階段，負責根目錄 `README.md`） |
| 允許開始條件 | `teamwork-workflow-base-v1` 已建立並推送至 `origin` |
| 完成條件 | 1. `teamwork-workflow/` 所有檔案與根目錄 `README.md` 已正確加入並 commit（符合 5.1 格式）<br>2. `bash teamwork-workflow/tests/selftest.sh` 全數通過<br>3. 分支已推送至 `origin/feat/teamwork-workflow-p1-skill`<br>4. 交接紀錄已寫入 `/Users/eason/playground/workflow-records/teamwork-workflow/handoff-p1.md` |
