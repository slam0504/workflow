# Teamwork 工作流規格書（v0.3 — Agent-Agnostic）

本規格定義一套**不綁定特定 AI Agent 宿主**的多 Agent 自主協作工作流，適用於大型、長週期、多步驟的工程或研究任務。任何具備檔案讀寫與 Shell 能力的 AI Agent（AGY、Claude Code、Cursor、OpenCode 等）皆可作為**宿主（Host Agent）**執行本流程，並固定整合 **Claude CLI（規劃）** 與 **Claude CLI（審計，另開獨立唯讀 session）**。

本設計解決長任務的三大痛點：
1. **Context 膨脹劣化** → 以「里程碑（Milestones）+ 結構化檔案交接（Artifact Handoff）+ 自我接班（Self-Succession）」取代單一長對話。
2. **子任務卡死無人管** → 透過 `progress.md` 時間戳與 `check-stale.sh` 搭配主動排程或交接點被動巡檢。
3. **LLM 偷懶與假綠燈** → 以獨立唯讀的 Claude Auditor 在每個里程碑邊界與最終結案進行反偷懶審計。

---

## 1. 角色與跨工具分工矩陣

| 角色 | 執行引擎 | 模型等級（中立） | 權限 | 核心職責 | 禁止事項 |
|---|---|---|---|---|---|
| **Sentinel**（總控前檯） | 宿主主 session | `default`（使用者當前模型） | 讀寫交接檔、派發子任務、呼叫外部 CLI | 唯一對接使用者；Phase 1 需求訪談；產出 `request.md`；派發 Explorer；呼叫 Claude 規劃；啟動／接班 Orchestrator；維護巡檢；呼叫 Claude Auditor 做最終審計；結案回報 | 不親自投入大型實作或冗長除錯 |
| **Planner**（規劃師） | **Claude CLI** | 預設 `opus`（可 `--model` 覆寫） | **唯讀**（`--permission-mode plan` + `--tools "Read,Glob,Grep"`） | 讀取 `request.md` 與 `context-map.md`，產出 `milestones.md`（介面契約、檔案邊界、平行軌、自動化驗收指令、建議模型等級）；重大變更時重規劃 | 不修改 repo 檔案、不執行具副作用指令 |
| **Orchestrator**（編排者） | 宿主 subagent（無 subagent 宿主則由主 session 兼任） | 預設 `default`；>4 里程碑或高耦合用 `high` | 讀寫交接檔、派發子任務、呼叫審計腳本 | 依 `milestones.md` 派發 Explorer/Builder、維護 `progress.md`、整合結果、送 Claude Auditor 做里程碑審計、達門檻時執行 Self-Succession | 不直接大改產品程式碼（除極小整合膠水） |
| **Explorer**（探索者） | 宿主 subagent（或唯讀步驟） | `fast` | 唯讀 | 盤點 codebase 結構、既有測試、共用介面與相依，產出 `context-map.md` | 不修改檔案 |
| **Builder**（實作者） | 宿主 subagent（或單一里程碑隔離步驟） | 預設 `fast`；複雜演算法／深層除錯升級 `default` 或 `high` | 讀寫程式碼與終端（平行時用隔離 worktree） | 依里程碑範圍先補測試再實作（BDD -> TDD），執行驗證指令並回報實測證據 | 不越界改檔；不偷改既有驗收測試湊綠燈 |
| **Utility**（輔助，可選） | 宿主 subagent | `lite` | 視任務唯讀或限特定檔案 | 純機械搬運、摘要整理 | 不負責設計或審計判斷 |
| **Auditor**（審計者） | **Claude CLI** | 預設 `opus`（可 `--model` 覆寫） | **唯讀**（`claude -p --permission-mode plan --setting-sources ""`，工具僅 `Read,Glob,Grep` 與唯讀 git 指令，見文末修訂說明的剩餘風險） | 執行 Milestone Audit 與 Final Success Audit：核對規格、抓假 mock／hardcode／跳過邏輯、驗證真實指令輸出 | 不做任何檔案或 git 寫入 |

### 中立模型分級策略與任務分級（Reasoning Tier & Task Sizing）

規格與交接檔一律使用中立等級 `high` / `default` / `fast` / `lite`，各宿主依 `skill/references/runtime-adapters.md` 映射為實際參數：

1. **先定稿、再降階**：凡規格、檔案邊界與驗收指令已由 Claude 寫進 `milestones.md` 的任務，一律派 `fast`。
2. **動態升級（Escalation）**：同一個里程碑在 `fast` Builder 上連續 **2 輪**被 Claude Auditor 退回，下一輪自動升級為 `default`（必要時 `high`）。
3. **固定獨立 session 邊界**：規劃與審計固定由 Claude CLI 各自另開乾淨唯讀 session 執行；即使宿主本身就是 Claude Code，審計仍必須透過腳本另開 session，不得在實作對話中自審，避免「自己審自己」的上下文偏誤。
4. **任務分級與批次送審（P0-7）**：
   - **簡單任務**（單一檔案微調、純文件／註解更新）：可直接收斂為單一里程碑，若符合白名單可走 `SKIP` 留痕，但仍受 Final Success Audit 把關。
   - **中等任務**（2–4 個相關檔案、低耦合多項小改）：將性質相近之小任務**合併為單一里程碑批次實作並一次送審**，避免逐小改動反覆冷啟動審計。
   - **複雜任務**（跨模組契約、平行寫檔、或涉及金流／權限／批次刪資料等高風險操作）：完整執行 Phase 1（含 `context-map.md`、高風險獨立切片）並逐里程碑獨立審計。

---

## 2. 兩大階段工作流與有條件護欄

### Phase 1：Prompt Crafting & Planning（訪談與規劃）
1. **初始化 Run 目錄**：執行 `init-run.sh <run-dir> <topic>` 建立交接目錄（放在目標專案外或暫存目錄，避免污染工作樹）。
2. **需求訪談（Sentinel）**：向使用者提問釐清目標、非目標、邊界條件與**可執行的驗收標準**（聚焦 *What* 而非 *How*）。
3. **產出 `request.md`** 並取得使用者確認。
4. **盤點現況（Explorer, `fast`）**：既有專案產出 `context-map.md`；全新專案可略過。
5. **技術規劃（Claude Planner）**：執行 `invoke-claude-planner.sh` 產出 `milestones.md`（自動跑 `check-artifacts.sh milestones`；高風險操作獨立成里程碑；半號插隊如 `M2.5` 必先補齊子任務條目）。
   - **Planner 失敗仍必停止上報**，禁止自行替代或繞過規劃。
6. **規劃預審與核准（含「不審直接交」例外）**：
   - 依 `review-pack.md`（結尾含哨兵 `<<<審查包結束>>>`）檢視規劃風險，規劃預審僅於同時滿足「重大三條件」（常走的路或高風險／照做必壞或跳過使用者決定／錯了不報錯且後續關卡抓不到）時阻塞退回。
   - 若已有合法 `milestones.md`，但規劃預審第 3 輪／確認輪仍未過或預審 CLI 未跑成，由 Sentinel 交使用者三選一：**修訂重審 / 停下 / 明示「不審直接交」**。
   - 僅當使用者明確選擇「不審直接交」時，於 `milestones.md` 頂部與 `progress.md` 標記 `Plan-Audit-Status: unreviewed (user-override)` 並列出未解除風險；**絕不可由 Agent 自決**，且**嚴禁**將未預審狀態偽造為 Phase 2 `audit-*.md` 通過。

### Phase 2：Autonomous Execution（自主執行）
1. **巡檢機制**：
   - **支援主動排程的宿主**：每 10 分鐘執行 `check-stale.sh <run-dir>/progress.md` 並檢視子代理狀態。
   - **不支援排程的宿主**：於每次里程碑切換或使用者互動時執行 `check-stale.sh` 做被動檢查。
2. **里程碑迴圈（Orchestrator）**：
   - **派工與讀檔紀律**：派工顯式指明檔案路徑、總行數與結尾哨兵（大檔須分段讀完整區間）；子代理回報採「第 1 行結論＋最多 5 行事實＋長 log 存檔附路徑」。
   - **支援平行 subagent 的宿主**：對無相依衝突的里程碑平行派發 Builder，並使用獨立 worktree（原生隔離或 `git worktree`）避免寫檔衝突。
   - **不支援 subagent 的宿主**：依拓樸順序逐一執行每個里程碑，但**不可省略** `progress.md` 更新與 Claude 里程碑審計。
   - **純文件／微里程碑 `SKIP` 留痕（白名單）**：
     - 僅限純文件、註解、無邏輯設定檔，或已被機械檢查完全覆蓋之純格式微改動；**排除**任何程式碼／腳本／測試變更及引用他處行號／函式／指令語意之規範檔；**禁以改動行數少跳過程式碼審查**。
     - 跳審時必產出 `<run-dir>/audit-m<N>-skip.md`（含跳過理由、變更檔案清單、自核證據）並通過 `check-artifacts.sh skip`，`progress.md` 記 `skipped-audit`。**Final Success Audit 不可免除**。
   - **里程碑審計與雙層阻塞＋確認輪 `3C`**：每個非 skip 里程碑完成後執行 `invoke-claude-auditor.sh --mode milestone`，審查者強制讀檔舉證，接獲批評採對抗查證（預設批評可能是錯的、不表決）。
     - **第一層硬阻塞**（測試／驗證失敗、AC 未達、假測試／mock 承重支／刪改既有測試、越界修改、未實作 stub、安全／權限／資料損毀）一律 `審計結論：需修正`。
     - **第二層發現**僅同時滿足重大三條件列 `[阻塞]`，其餘歸 `[建議]`。
     - 連續第 3 輪修正仍未過且**已無第一層硬阻塞**時，使用者可選進入單次確認輪 `--confirm-round`（`3C`，僅審第 3 輪修正 diff；若引入第一層硬阻塞仍必 `需修正`）。
     - `審計結論：通過` → 更新 `progress.md`，進入下一里程碑；指令非 0 或無合法結論行 → 停止並回報，不得自行判定通過。
3. **Self-Succession（自我接班）**：
   - 觸發門檻（滿足任一）：每完成 **2 個里程碑**、累計派發超過 **6 次子任務**、或單一里程碑超過 **3 輪**修正。
   - 寫入 `handover.md` 並通過 `check-artifacts.sh handover`：
     - **支援自動接班的宿主**：由 Sentinel 關閉舊 Orchestrator，啟動全新 Orchestrator 讀取 `request.md` + `milestones.md` + `handover.md` 續跑。
     - **單一 session 宿主**：停止當前迴圈，向使用者回報 `handover.md` 路徑，請使用者開啟新對話／執行 `/compact` 後帶入 `handover.md` 接手。
4. **Final Success Audit & Closeout（最終審計與結案，不可免除）**：
   - 全部里程碑完成（含 `skipped-audit`）後，**必須**執行 `invoke-claude-auditor.sh --mode final` 逐條核對 `request.md`。
   - 僅在結尾為 `審計結論：通過` 時取消巡檢、清理暫存 worktree 並回報結案。

---

## 3. 與 `git-branch-workflow` 的協作邊界

若目標專案為 git repo 且需修改追蹤檔案，分支命名、worktree 合併、`Reviewed-SHA` 與紀錄分支以 `git-branch-workflow` 為準；Teamwork 交接檔專責跨階段規劃、自我接班與里程碑審計。

---

## 修訂說明

### v0.3

- **審計改由 Claude 執行**：原由舊版外部審計 CLI 執行的 Milestone Audit 與 Final Success Audit，改為 Claude CLI 另開獨立唯讀 session；腳本更名為 `invoke-claude-auditor.sh`，參數不變。規劃與審計的模型預設皆為 `opus`（可用 `--model` 覆寫）。
- **唯讀限制**：審計指令為 `claude -p --permission-mode plan --setting-sources "" --tools "Read,Glob,Grep,Bash" --allowedTools "Bash(git diff:*)" "Bash(git log:*)" "Bash(git show:*)" "Bash(git status:*)" --add-dir <request／milestones／checklist 所在目錄>`，在 `--workdir` 內執行（唯讀 session 預設只能讀 cwd，依據檔在 run 目錄與 skill references，需 `--add-dir` 開放）。`--setting-sources ""` 讓審計 session 不載入使用者或目標 repo 設定中的放行規則；plan mode 再加一層模型端的唯讀約束。Planner 僅有 `Read,Glob,Grep`，沒有 Bash；同樣以 `--add-dir` 開放 request／context 所在目錄。
- **審計者無法跑測試**：測試證據以 Builder 實測輸出為準，審計者需要獨立重跑的項目列為「未驗證」。
- **剩餘風險**：`git diff --output=<file>` 等少數 git 選項可寫檔，而 `Bash(git diff:*)` 會放行；目前只靠 plan mode 約束，並非權限機制層級的硬性阻擋。
