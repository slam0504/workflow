---
name: teamwork-workflow
description: >-
  Agent-agnostic multi-agent autonomous teamwork workflow for large,
  multi-milestone engineering or research tasks. Any shell-capable host agent
  (AGY, Claude Code, Cursor, OpenCode, etc.) runs as
  Sentinel/Orchestrator/Explorer/Builder with neutral reasoning tiers
  (high/default/fast/lite), while Claude CLI (read-only plan mode) handles planning, and a separate
  read-only Claude CLI session handles independent milestone and final audits.
---

# Teamwork Workflow（跨 AI Agent 通用版）

本 Skill 實作宿主中立（Agent-Agnostic）的多 Agent 自主協作工作流，規範來源見 [teamwork-spec.md](../teamwork-spec.md)。

開始前，請依你目前所處的 AI Agent 宿主查閱 [references/runtime-adapters.md](./references/runtime-adapters.md)，確認：
- 中立模型等級（`high` / `default` / `fast` / `lite`）對應的宿主參數
- 子任務派發、工作區隔離、主動／被動巡檢與自我接班的實際執行方式

---

## 角色與分工（不可擅自替換規劃與審計引擎）

| 角色 | 執行者 | 模型等級（中立） | 說明 |
|---|---|---|---|
| **Sentinel** | 宿主主 session | `default` | 需求訪談、總控、巡檢、接班切換、最終結案 |
| **Planner** | **Claude CLI** | `claude -p --permission-mode plan`（唯讀，預設 `opus`） | 產出／修訂 `milestones.md` |
| **Orchestrator** | 宿主 subagent（或主 session 兼任） | `default`（>4 里程碑或高耦合用 `high`） | 派工、整合、送審、Self-Succession |
| **Explorer** | 宿主 subagent（或唯讀步驟） | `fast` | 唯讀盤點 codebase -> `context-map.md` |
| **Builder** | 宿主 subagent（或隔離步驟） | `fast`（同里程碑退回 >=2 輪升級 `default`/`high`） | 隔離實作與自動化測試 |
| **Utility**（可選） | 宿主 subagent | `lite` | 機械搬運／摘要 |
| **Auditor** | **Claude CLI** | `claude -p`（唯讀，`--setting-sources ""`，預設 `opus`） | Milestone Audit 與 Final Success Audit |

詳細 Prompt 模板見 [references/roles.md](./references/roles.md)。

---

## Phase 1：需求訪談與規劃（Sentinel 執行）

1. **初始化 Run 目錄**（放在目標專案外或暫存目錄，避免污染工作樹）：
   ```bash
   bash ./scripts/init-run.sh <run-dir> <topic-slug> <target-repo-dir>
   ```
2. **結構化訪談**：向使用者提問釐清目標、非目標、邊界限制、**可執行的驗收標準**（聚焦 *What* 而非 *How*）與驗證指令。
3. **寫入 `request.md`**：依 [references/artifacts.md](./references/artifacts.md) 格式產出，執行 `bash ./scripts/check-artifacts.sh request <run-dir>/request.md`，並請使用者確認。
4. **盤點現況（既有專案）**：以 `fast` 等級執行唯讀 `Explorer` 產出 `<run-dir>/context-map.md`；全新專案可略過。
5. **交給 Claude 規劃**：
   ```bash
   bash ./scripts/invoke-claude-planner.sh \
     --workdir <target-repo-dir> \
     --request <run-dir>/request.md \
     --context <run-dir>/context-map.md \
     --output <run-dir>/milestones.md
   ```
   - Claude 失敗時**停止並回報錯誤**，不得自行繞過規劃。
6. **確認里程碑**：將 `milestones.md` 摘要呈現給使用者確認後進入 Phase 2。

---

## Phase 2：里程碑執行、審計與自我接班

### 1. 巡檢與編排啟動（Sentinel）
- **支援主動排程的宿主**：啟動週期性巡檢（每 10 分鐘執行 `bash ./scripts/check-stale.sh <run-dir>/progress.md` 並檢查子代理狀態）。
- **不支援排程的宿主**：改為在每次里程碑交接點執行 `check-stale.sh`。
- 若宿主支援 subagent，派發 `Orchestrator`（`default` 或 `high`）；否則由主 session 兼任編排，依序推進里程碑。

### 2. 里程碑迴圈（Orchestrator）
對每個可執行的里程碑 `M<N>`（無相依衝突且宿主支援平行時可並行）：
1. **執行／派發 Builder**：依 `milestones.md` 指定的檔案邊界與模型等級（預設 `fast`）實作並跑自動化測試；平行寫檔必使用隔離工作區（原生 worktree 或標準 `git worktree`）。
2. **整合結果**：收集實測輸出與 diff 整合進目標分支／工作樹（若適用 `git-branch-workflow`，git 寫入與分支操作以該規範為準）。
3. **交給 Claude Auditor 做 Milestone Audit**（即使宿主是 Claude Code，仍必走本腳本開獨立唯讀 session）：
   ```bash
   bash ./scripts/invoke-claude-auditor.sh \
     --mode milestone \
     --milestone M<N> \
     --round <R> \
     --workdir <target-repo-dir> \
     --request <run-dir>/request.md \
     --milestones <run-dir>/milestones.md \
     --checklist ./references/audit-checklist.md \
     --output <run-dir>/audit-m<N>-r<R>.md
   ```
4. **依審計結論決策**：
   - `審計結論：通過` → 更新 `progress.md`（含最新 `Updated-At`），進入下一里程碑。
   - `審計結論：需修正` → 以乾淨上下文派新 Builder 附上審計報告修正；同一里程碑連續 **2 輪**未過時，自動升級模型等級（`fast -> default -> high`）。
   - 指令非 0 或無合法結論行 → 停止並上報，禁止自行判定通過。

### 3. Self-Succession（自我接班）
滿足任一條件即觸發：
- 每完成 **2 個里程碑**；或
- 累積派發超過 **6 次子任務**；或
- 單一里程碑超過 **3 輪**修正。

步驟：
1. 依 [references/artifacts.md](./references/artifacts.md) 寫入 `<run-dir>/handover.md`。
2. 執行 `bash ./scripts/check-artifacts.sh handover <run-dir>/handover.md`。
3. 接班方式依宿主能力（見 [references/runtime-adapters.md](./references/runtime-adapters.md)）：
   - **支援自動換 subagent**：Sentinel 關閉舊 Orchestrator，派發新 Orchestrator 讀取 `request.md` + `milestones.md` + `handover.md` 續跑。
   - **單一 session 宿主**：回報 `handover.md` 路徑，請使用者開新對話續跑。

### 4. Final Success Audit 與結案（Sentinel）
1. 全部里程碑通過後，執行最終審計：
   ```bash
   bash ./scripts/invoke-claude-auditor.sh \
     --mode final \
     --workdir <target-repo-dir> \
     --request <run-dir>/request.md \
     --milestones <run-dir>/milestones.md \
     --checklist ./references/audit-checklist.md \
     --output <run-dir>/audit-final.md
   ```
2. 僅在最後一行明確為 `審計結論：通過` 時結案；否則退回修正並重跑最終審計。
3. 停止主動巡檢（若有）、清理暫存 worktree，將 `progress.md` 狀態改為 `done`，向使用者回報結案摘要與實測證據。
