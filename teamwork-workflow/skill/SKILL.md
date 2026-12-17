---
name: teamwork-workflow
description: >-
  Agent-agnostic multi-agent autonomous teamwork workflow for large,
  multi-milestone engineering or research tasks. Any shell-capable host agent
  runs as Sentinel/Orchestrator/Explorer/Builder with neutral reasoning tiers
  (high/default/fast/lite), while role-resolved Planner and Auditor run
  isolated read-only planning and audit sessions configured via roles.conf.
---

# Teamwork 協作工作流（跨 AI Agent 通用版）

本 Skill 實作宿主中立（Agent-Agnostic）的多 Agent 自主協作工作流，規範來源見 [teamwork-spec.md](../teamwork-spec.md)。

開始前，請依你目前所處的 AI Agent 宿主查閱 [references/runtime-adapters.md](./references/runtime-adapters.md)，確認：
- 中立模型等級（`high` / `default` / `fast` / `lite`）對應的宿主參數
- 子任務派發、工作區隔離、主動／被動巡檢與自我接班的實際執行方式
- **沙盒自包含與隔離**：用 `install.sh --project-dir <dir> [--copy]`（卸載 `uninstall.sh --project-dir <dir>`）建 `.workflow/`；支援 `--isolation`（`--isolation`>`WORKFLOW_ISOLATION`>`roles.conf`），無 CLI 走 `host-subtask`（exit 5）維持獨立唯讀、禁止同對話自我審查
- **跨專案與去識別化**：多專案將 `--workdir` 指共同上層；敏感／憑證僅去識別化記行號與鍵名，不得輸出原值明文

---

## 任務分級與角色分工（不可擅自替換規劃與審計引擎）

| 級別 | 適用特徵 | 執行與送審策略 |
|---|---|---|
| **簡單** | 單一檔案微調、純文件／註解更新 | 收斂為單一里程碑；符合白名單可走 `SKIP` 留痕，仍須 Final Audit |
| **中等** | 2–4 個相關檔案、低耦合多項小改 | 將相近小任務**合併為單一里程碑批次實作並一次送審**，降低冷啟動成本 |
| **複雜** | 跨模組契約、平行軌、金流／權限／批次刪資料 | 完整 Phase 1（含 `context-map.md`、高風險獨立切片）＋逐里程碑審計 |

| 角色 | 執行者 | 模型等級（中立） | 說明 |
|---|---|---|---|
| **Sentinel** | 宿主主 session | `default` | 需求訪談、總控、巡檢、接班切換、最終結案 |
| **Planner** | 依 `roles.conf`（`role.planner`）解析 | 由 `agents.d/*.sh` 對應（唯讀） | 產出／修訂 `milestones.md` |
| **Orchestrator** | 宿主 subagent（或主 session 兼任） | `default`（>4 里程碑或高耦合用 `high`） | 派工、整合、送審、Self-Succession |
| **Explorer** | 宿主 subagent（或唯讀步驟） | `fast` | 唯讀盤點 codebase -> `context-map.md` |
| **Builder** | 宿主 subagent（或隔離步驟） | `fast`（同里程碑退回 >=2 輪升級 `default`/`high`） | 隔離實作與自動化測試 |
| **Utility**（可選） | 宿主 subagent | `lite` | 機械搬運／摘要 |
| **Auditor** | 依 `roles.conf`（`role.auditor`）解析 | 獨立唯讀程序或 `host-subtask` | Milestone Audit 與 Final Success Audit |

詳細 Prompt 模板、讀檔／精簡回報與舉證／對抗查證規範見 [references/roles.md](./references/roles.md)；記憶層與知識庫單點約束快取規範見 [references/memory-rag.md](./references/memory-rag.md)；主動領域盲點檢查與分級觸發契約見 [references/proactive-review.md](./references/proactive-review.md)。

---

## Phase 1：需求訪談與規劃（Sentinel 執行）

1. **初始化 Run 目錄**（放在目標專案外或暫存目錄，避免污染工作樹）：
   ```bash
   bash ./scripts/init-run.sh <run-dir> <topic-slug> <target-repo-dir>
   ```
2. **結構化訪談**：向使用者提問釐清目標、非目標、邊界限制、**可執行的驗收標準**（聚焦 *What* 而非 *How*）與驗證指令。
2b. **領域盲點閘門（Domain Blind-Spot Gate）**：依 [references/proactive-review.md](./references/proactive-review.md) 於 `request.md` 宣告 `任務類型` 與 `任務級別`；若級別為 `中等`／`複雜` 或類型含 `評估`／`架構`／`採購`（**簡單任務免問**），先反問 **3–5 條**領域隱性前提（每條附「納入／列為非目標／略過」），將決策結果寫入 `## 領域隱性前提與盲點確認`。
3. **寫入 `request.md`**：依 [references/artifacts.md](./references/artifacts.md) 格式產出，執行 `bash ./scripts/check-artifacts.sh request <run-dir>/request.md`，並請使用者確認。
4. **盤點現況與單點約束快取（既有專案）**：以 `fast` 等級執行唯讀 `Explorer` 產出 `<run-dir>/context-map.md`；若啟用知識庫或本機記憶，依 [references/memory-rag.md](./references/memory-rag.md) 透過 `bash ./scripts/scaffold-artifact.sh --type constraints --topic <slug> --output <run-dir>/constraints.md` 建立單點約束快取（全新專案無既定約束可略過）。
4b. **前置平行探勘（Swarm Research，可選）**：需求涉多子系統比較、技術選型或大規模唯讀查證時，先以純文字／JSON 任務清單發散探勘：
   ```bash
   bash ./scripts/invoke-swarm.sh \
     --workdir <target-repo-dir> --tasks <run-dir>/research-tasks.txt \
     --output-dir <run-dir>/swarm-out --output <run-dir>/research-synthesis.md
   ```
   - 每次調研使用新的 `--output-dir`。彙整時會核對 `.swarm-run/context` 的工作目錄、Git HEAD（若有）及各任務的 ID、目標與範圍。目錄內舊報告無法證明來源時須重新調度。
   - 預設 `--tier fast`、`--max-parallel 3`、嚴格唯讀與防續接護欄（違規 exit 4）；遇 **exit 5**（`host-subtask`）時，由 Host 依保留之獨立 prompt 開啟**全新唯讀子任務**補齊各 `task-<id>.md` 後，執行 `--synthesize-only` 彙整為 `research-synthesis.md`（自動經 `check-artifacts.sh research-synthesis` 驗證）。
5. **交給 Planner 規劃**（依 `roles.conf` 解析 `role.planner` 並經中立調度層執行唯讀規劃；若有前置調研彙整則加上 `--research <run-dir>/research-synthesis.md` 供客觀事實與方案選項參考）：
   ```bash
   bash ./scripts/invoke-planner.sh \
     --workdir <target-repo-dir> \
     --request <run-dir>/request.md \
     --context <run-dir>/context-map.md \
     --output <run-dir>/milestones.md
   ```
   - 若 `invoke-planner.sh` 回傳 **exit 5**（`host-subtask` 隔離模式），由 Host 依印出的提示檔開**全新獨立唯讀子任務**（禁止沿用現有對話或續接參數）寫出 `<run-dir>/milestones.md`，再補跑 `bash ./scripts/check-artifacts.sh milestones <run-dir>/milestones.md`。
   - 若回傳 **exit 6**（`Need-Clarification: yes` 需求缺漏退回），依缺漏項與建議問題補問使用者、更新 `request.md` 後重跑一次（上限 **1 輪**，跳過該次 `check-artifacts.sh milestones`）。
   - 其他非 0 失敗（未設定 `roles.conf`、缺 CLI 或護欄違反）時**停止並回報錯誤**，不得自行替代或繞過規劃。
   - 若需半號插隊（如 `M2.5`），必先補齊子任務條目並通過 `check-artifacts.sh milestones`。
6. **規劃預審與確認（含「不審直接交」例外）**：
   - 可彙整 `<run-dir>/review-pack.md`（`check-artifacts.sh review-pack`）以 `invoke-auditor.sh --mode plan --review-pack ...` 依「重大三條件」（見 `roles.md`）預審；確認後進 Phase 2。
   - 僅當已有合法 `milestones.md` 但規劃預審第 3 輪／確認輪仍未過或預審 CLI 失敗時，交由使用者三選一：**修訂重審 / 停下 / 明示「不審直接交」**。
   - 使用者明示「不審直接交」時，須於 `milestones.md` 頂部與 `progress.md` 標記 `Plan-Audit-Status: unreviewed (user-override)` 並列出未解除風險；**不可由 Agent 自決**，且**嚴禁**偽造為 Phase 2 `audit-*.md` 通過。

---

## Phase 2：里程碑執行、審計與自我接班

### 1. 巡檢與編排啟動（Sentinel）
- **支援事件通知與條件計時器的宿主（首選）**：採**事件驅動為主＋單次條件逾時防呆**——派發子代理時設定單次條件逾時（收到子代理回覆即自動取消計時器）；僅於逾時觸發並經 `bash ./scripts/check-stale.sh <run-dir>/progress.md --alert-only` 回傳 exit `1`（`STALE`）時喚醒 Sentinel 介入。
- **降級策略**：僅具備傳統週期排程的宿主退回低頻週期巡檢（搭配 `--alert-only` 避免無意義喚醒）；不支援排程的宿主維持於每次里程碑交接點執行 `check-stale.sh` 做**被動巡檢**。
- **輕量內聯編排**：里程碑數 ≤ 2 且無平行工作軌時，由 **Sentinel** 直接兼任編排（不另派獨立 Orchestrator）；僅當里程碑數 > 2 或存在平行軌且宿主支援 subagent 時，派發 `Orchestrator`（`default` 或 `high`）。

### 2. 里程碑迴圈（Orchestrator / Sentinel）
對每個可執行的里程碑 `M<N>`（無相依衝突且宿主支援平行時可並行）：
1. **里程碑精準切片**：執行 `bash ./scripts/slice-milestone.sh --milestones <run-dir>/milestones.md --milestone M<N> --request <run-dir>/request.md [--constraints <run-dir>/constraints.md] --output <run-dir>/slice-m<N>.md`，僅將共用契約、目標里程碑、對應 AC 與命中路徑約束交給 Builder／Auditor，降低無關上下文。
2. **執行／派發 Builder**：依 `slice-m<N>.md` 指定的檔案邊界與模型等級（預設 `fast`）實作並跑自動化測試；平行寫檔必使用隔離工作區（原生 worktree 或標準 `git worktree`）。派工顯式附上檔案路徑與總行數，回報遵守「1 行結論＋最多 5 行事實＋長 log 存檔」。
3. **零 Token 前置機械閘門（`pre-audit.sh`）**：收集實測輸出與 diff 後、送審前先執行：
   ```bash
   bash ./scripts/pre-audit.sh \
     --workdir <target-repo-dir> --milestones <run-dir>/milestones.md \
     --milestone M<N> --round <R> --request <run-dir>/request.md \
     [--constraints <run-dir>/constraints.md] --base-ref <milestone-base-sha> \
     --verify-cmd "<cmd>" --output <run-dir>/review-pack.md
   ```
   - 必須宣告 `允許修改檔案` 並傳入 `--verify-cmd`。缺項或越界時回傳 2，跳過指令。驗收使用 Bash `pipefail`，管線任一段失敗即為非零。若某指令預期回傳非零，請在驗收腳本明確核對該結束碼。
   - 若 Builder 已 commit 變更，須傳入 `--base-ref <milestone-base-sha>`（該里程碑起點 SHA）；否則預設僅比對 `HEAD` 未提交變動。
   - 若回傳 **exit 2**（越界改檔、範圍外未追蹤殘留檔、驗收指令失敗或污染工作樹），直接依 `review-pack.md` 退回 Builder 修正，不消耗 Auditor 輪次；通過（exit 0）再送審。
4. **純文件／微改動 `SKIP` 留痕（僅限白名單）**：
   - 白名單僅限純文件、註解、無邏輯設定檔或已被機械檢查完全覆蓋之微改動；**排除**程式碼／腳本／測試與引用他處行號／函式／指令語意之規範檔；**嚴禁以改動行數少跳過程式碼審查**。
   - 跳審可用 `bash ./scripts/scaffold-artifact.sh --type skip --milestone M<N> --output <run-dir>/audit-m<N>-skip.md` 產生骨架並填妥後，執行 `bash ./scripts/check-artifacts.sh skip <run-dir>/audit-m<N>-skip.md`，將 `progress.md` 記為 `skipped-audit`（**Final Success Audit 不可免除**）。
5. **單里程碑審計合併與交給 Auditor 做 Milestone Audit**：
   - **單里程碑審計合併**：若全程僅 **1 個非 skip 里程碑**，免跑重複的 Milestone Audit，於 `pre-audit.sh` 通過後直接執行下節 `invoke-auditor.sh --mode final`（須附 `--slice` 與 `--review-pack`）。
   - 多里程碑時，即使 `role.auditor` 與 `role.host` 同為一個 Agent，仍必走本腳本開**獨立唯讀**程序或 `host-subtask` 隔離子任務，**禁止同對話自我審查**：
   ```bash
   bash ./scripts/invoke-auditor.sh \
     --mode milestone \
     --milestone M<N> \
     --round <R> \
     --workdir <target-repo-dir> \
     --request <run-dir>/request.md \
     --milestones <run-dir>/milestones.md \
     --slice <run-dir>/slice-m<N>.md \
     --review-pack <run-dir>/review-pack.md \
     --checklist ./references/audit-checklist.md \
     --output <run-dir>/audit-m<N>-r<R>.md
   ```
   - 僅修正輪次（`R >= 2`）且已有前輪審計報告時，才帶入 `--prev-audit <run-dir>/audit-m<N>-r<R-1>.md`（首輪 `R = 1` 不得傳入不存在的 `r0`）。
   - 若回傳 **exit 5**（`host-subtask` 隔離模式），由 Host 依印出的提示檔開**全新獨立唯讀子任務**寫入本輪印出的 `.pending.*`，執行印出的 `bash ./scripts/check-artifacts.sh audit ... && mv ...`。失敗時保留前份報告，不能當成本輪證據。
6. **依雙層阻塞與審計結論決策**（細節見 [references/audit-checklist.md](./references/audit-checklist.md)）：
   - 第一層硬阻塞（測試／AC 失敗、假測試、越界修改、stub、安全／權限／資料損毀）必判 `需修正`；第二層發現僅同時滿足重大三條件列 `[阻塞]`。
   - **領域盲點攔截**（詳見 [references/proactive-review.md](./references/proactive-review.md)）：已標 `[非目標]`／`[略過]`／`豁免：` 者不得列 `[阻塞]`；未決策且符重大三條件之高風險盲點可列 `[阻塞]`（附證據），其餘標 `[領域提醒]` 上報使用者。
   - `審計結論：通過` → 更新 `progress.md`（含最新 `Updated-At`），進入下一里程碑。
   - `審計結論：需修正` → 先對抗查證（預設批評可能是錯的、不表決），確認後以乾淨上下文派新 Builder 修正；連續 **2 輪**未過升級模型等級（`fast -> default -> high`）；連續 **3 輪**仍未過且**已無第一層硬阻塞**時，由使用者決定是否加上 `--confirm-round --confirm-scope <diff-range-or-file>`（明確綁定受審範圍）進入單次確認輪 `3C`（僅審修正 diff）。
   - 其他非 0 結束（且非 exit 5 已完成子任務補驗）或無合法結論行 → 停止並上報，禁止自行判定通過。

### 3. Self-Succession（自我接班）
滿足任一條件即觸發：
- 每完成 **3–4 個輕量里程碑**（高耦合／重型里程碑可提前於 2 個交接）；或
- 累計派發超過 **8 次子任務**；或
- 單一里程碑退回 **≥ 2 輪**；或
- 宿主回報上下文（context）使用率 **> 55%**。

步驟：
1. 依 [references/artifacts.md](./references/artifacts.md) 以 `bash ./scripts/scaffold-artifact.sh --type handover --gen <G> --output <run-dir>/handover.md` 建立骨架並補齊交接內容。
2. 執行 `bash ./scripts/check-artifacts.sh handover <run-dir>/handover.md`。
3. 接班方式依宿主能力（見 [references/runtime-adapters.md](./references/runtime-adapters.md)）：
   - **支援自動換 subagent**：Sentinel 關閉舊 Orchestrator，派發新 Orchestrator 讀取 `request.md` + `milestones.md` + `handover.md` 續跑。
   - **單一 session 宿主**：回報 `handover.md` 路徑，請使用者開新對話續跑。

### 4. Final Success Audit 與結案（Sentinel，不可免除）
1. 全部里程碑完成（含 `skipped-audit`）後，**必須**執行最終審計（遇 exit 5 時同樣由 Host 開全新獨立唯讀子任務並依印出的 `check-artifacts.sh audit` 及 `mv` 指令驗證、發布）：
   ```bash
   bash ./scripts/invoke-auditor.sh \
     --mode final \
     --workdir <target-repo-dir> \
     --request <run-dir>/request.md \
     --milestones <run-dir>/milestones.md \
     --review-pack <run-dir>/review-pack.md \
     --checklist ./references/audit-checklist.md \
     --output <run-dir>/audit-final.md
   ```
2. 僅在最後一行明確為 `審計結論：通過` 時結案；否則退回修正並重跑最終審計。
3. 取消未觸發的防呆計時器或巡檢（若有）、清理暫存 worktree，將 `progress.md` 狀態改為 `done`，向使用者回報結案摘要與實測證據。
