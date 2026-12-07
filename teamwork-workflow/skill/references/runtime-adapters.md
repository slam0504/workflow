# Runtime Adapters（跨 AI Agent 宿主轉接表）

本文件將 Teamwork Skill 的抽象能力與中立模型等級映射到不同 AI Agent 宿主。宿主啟動本 Skill 後，依自身環境對應下列實作方式。

---

## 1. 中立模型等級（Reasoning Tier）映射

| 中立等級 | 適用角色 | Antigravity (AGY) | Claude Code | 其他 CLI Agent |
|---|---|---|---|---|
| `high` | 複雜 Orchestrator、2 輪退回後升級的 Builder | `Model: "pro"` | `model: "opus"`（方案內最新 Opus，目前為 Opus 5.5） | 宿主高推理模型或預設 |
| `default` | Sentinel、一般 Orchestrator、一般升級 Builder | `Model: "inherit"` | `model: "inherit"` | 沿用當前 session 模型 |
| `fast` | Explorer、規格已定稿的 Builder | `Model: "flash"` | `model: "sonnet"`（輕量讀碼可用 `haiku`） | 宿主快速模型或預設 |
| `lite` | Utility（機械搬運、摘要整理） | `Model: "flash_lite"` | `model: "haiku"` | 宿主最輕量模型或預設 |

> 規劃師（Planner）與審計者（Auditor）固定透過 `scripts/invoke-claude-planner.sh` 與 `scripts/invoke-claude-auditor.sh` 呼叫 Claude CLI（模型預設 `opus`，可用 `--model` 覆寫），不走宿主內部模型映射。

---

## 2. 抽象能力映射與降級策略

| 抽象能力 | Antigravity (AGY) | Claude Code | 一般 Agent（Cursor / OpenCode / 純 CLI） |
|---|---|---|---|
| **向使用者提問確認** | `ask_question`（多選）或純文字 | 純文字提問或內建問答工具 | 純文字提問 |
| **派發子任務（Explorer / Orchestrator / Builder）** | `define_subagent` + `invoke_subagent` + `send_message` | `Agent` tool（指定 `subagent_type` 與 `model`） | 若有 subagent 則派發；否則由主 session 依里程碑**循序執行** |
| **平行寫檔隔離** | `Workspace: "branch"` / `"share"`，或標準 `git worktree` | `isolation: "worktree"`，或標準 `git worktree` | 標準 `git worktree`（無平行時直接循序執行） |
| **主動巡檢（防卡死）** | `schedule`（每 10 分鐘跑 `check-stale.sh` + `manage_subagents`） | 內建排程／背景任務跑 `check-stale.sh` | **降級為被動巡檢**：里程碑交接點跑 `check-stale.sh` |
| **Self-Succession（自我接班）** | Sentinel 終止舊 Orchestrator 並派發全新 Orchestrator 讀取 `handover.md` | 主 session 結束舊 `Agent` 並開啟新 `Agent` 讀取 `handover.md` | 寫完 `handover.md` 後提示使用者開新對話或 `/compact` 後續跑 |

---

## 3. 宿主與固定角色的特殊情況

- **宿主本身就是 Claude Code**：
  - 規劃階段仍建議呼叫 `scripts/invoke-claude-planner.sh`，以確保獨立乾淨的唯讀 `plan` context 並自動跑 `check-artifacts.sh`；若使用者明確要求省一次呼叫，也可在主 session 嚴格只讀產出 `milestones.md` 並執行 `check-artifacts.sh milestones`。
  - 審計階段**不可**在同一個實作對話裡自我審查，必須執行 `scripts/invoke-claude-auditor.sh` 另開乾淨的唯讀 session，保持獨立審計視角。
- **審計者無法跑測試**：
  - 審計 session 僅能使用唯讀工具與只讀 git 指令，測試證據以 Builder 實測輸出為準；審計者需要獨立重跑才能確認的項目，會在報告中列為「未驗證」。
- **剩餘風險**：
  - `git diff --output=<file>` 等少數 git 選項可寫檔，而 `Bash(git diff:*)` 允許執行；目前只靠 plan mode 約束，並非權限機制層級的硬性阻擋。
- **無 git repo 的目錄**：
  - 略過 worktree 隔離；若有平行寫檔需求，以 `milestones.md` 嚴格切分互不重疊的檔案路徑，或改為循序執行。
