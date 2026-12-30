# Teamwork 工作流規格書（v0.2 — Agent-Agnostic）

本規格定義一套**不綁定特定 AI Agent 宿主**的多 Agent 自主協作工作流，適用於大型、長週期、多步驟的工程或研究任務。任何具備檔案讀寫與 Shell 能力的 AI Agent 皆可作為**宿主（Host Agent）**執行本流程，並依本機設定檔 `roles.conf`（`${WORKFLOW_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/workflow/roles.conf}`）與 Agent 註冊表 `agents.d/*.sh` 解析 **Planner（規劃）** 與 **Auditor（審計）**。

本設計解決長任務的三大痛點：
1. **Context 膨脹劣化** → 以「里程碑（Milestones）+ 結構化檔案交接（Artifact Handoff）+ 自我接班（Self-Succession）」取代單一長對話。
2. **子任務卡死無人管** → 透過 `progress.md` 時間戳與 `check-stale.sh --alert-only` 搭配事件驅動單次條件逾時防呆（或交接點被動巡檢）。
3. **LLM 偷懶與假綠燈** → 以獨立唯讀的 Auditor 在每個里程碑邊界與最終結案進行反偷懶審計。

---

## 1. 角色與跨工具分工矩陣

| 角色 | 執行引擎 | 模型等級（中立） | 權限 | 核心職責 | 禁止事項 |
|---|---|---|---|---|---|
| **Sentinel**（總控前檯） | 宿主主 session（`role.host`） | `default`（使用者當前模型） | 讀寫交接檔、派發子任務、呼叫調度入口 | 唯一對接使用者；Phase 1 需求訪談；產出 `request.md`；派發 Explorer；呼叫 Planner 規劃；啟動／接班 Orchestrator；維護巡檢；呼叫 Auditor 最終審計；結案回報 | 不親自投入大型實作或冗長除錯 |
| **Planner**（規劃師） | 依 `roles.conf`（`role.planner`）解析 | 由 `agents.d/*.sh` 對映（可 `--tier` / `--model` 覆寫） | **嚴格唯讀**（`external-cli` 唯讀旗標或 `host-subtask`） | 讀取 `request.md` 與 `context-map.md`，產出 `milestones.md`（介面契約、檔案邊界、平行軌、自動化驗收指令、建議模型等級）；重大變更時重規劃 | 不修改 repo 檔案、不執行具副作用指令 |
| **Orchestrator**（編排者） | 宿主 subagent（無 subagent 宿主則由主 session 兼任） | 預設 `default`；>4 里程碑或高耦合用 `high` | 讀寫交接檔、派發子任務、呼叫審計腳本 | 依 `milestones.md` 派發 Explorer/Builder、維護 `progress.md`、整合結果、送 Auditor 做里程碑審計、達門檻時執行 Self-Succession | 不直接大改產品程式碼（除極小整合膠水） |
| **Explorer**（探索者） | 宿主 subagent（或唯讀步驟） | `fast` | 唯讀 | 盤點 codebase 結構、既有測試、共用介面與相依，產出 `context-map.md` | 不修改檔案 |
| **Builder**（實作者） | 宿主 subagent（或單一里程碑隔離步驟） | 預設 `fast`；複雜演算法／深層除錯升級 `default` 或 `high` | 讀寫程式碼與終端（平行時用隔離 worktree） | 依里程碑範圍先補測試再實作（BDD -> TDD），執行驗證指令並回報實測證據 | 不越界改檔；不偷改既有驗收測試湊綠燈 |
| **Utility**（輔助，可選） | 宿主 subagent | `lite` | 視任務唯讀或限特定檔案 | 純機械搬運、摘要整理 | 不負責設計或審計判斷 |
| **Auditor**（審計者） | 依 `roles.conf`（`role.auditor`）解析 | 由 `agents.d/*.sh` 對映（可 `--tier` / `--model` 覆寫） | **嚴格唯讀**（`external-cli` 唯讀旗標或 `host-subtask`） | 執行 Milestone Audit 與 Final Success Audit：核對規格、抓假 mock／hardcode／跳過邏輯、驗證真實指令輸出 | 不做任何檔案或 git 寫入 |

### 中立模型分級策略與任務分級（Reasoning Tier & Task Sizing）

規格與交接檔一律使用中立相對等級 `high` / `default` / `fast` / `lite`，具體模型參數只存於 repo 根目錄 `agents.d/*.sh`（轉接機制見 `skill/references/runtime-adapters.md`），並依 `roles.conf` 決定各角色實際執行者：

1. **先定稿、再降階**：凡規格、檔案邊界與驗收指令已由 Planner 寫進 `milestones.md` 的任務，一律派 `fast`。
2. **動態升級（Escalation）**：同一個里程碑在 `fast` Builder 上連續 **2 輪**被 Auditor 退回，下一輪自動升級為 `default`（必要時 `high`）。
3. **角色隔離邊界**：Planner 與 Auditor 一律經 `invoke-planner.sh` / `invoke-auditor.sh`（底層 `lib/wf-dispatch.sh`）依 `roles.conf` 解析並強制唯讀與反續接護欄；即使使用者僅設定 1 個或 2 個 Agent，仍必須以全新唯讀程序或 `host-subtask` 隔離執行。
4. **任務分級與批次送審（P0-7）**：
   - **簡單任務**（單一檔案微調、純文件／註解更新）：可直接收斂為單一里程碑，若符合白名單可走 `SKIP` 留痕，但仍受 Final Success Audit 把關。
   - **中等任務**（2–4 個相關檔案、低耦合多項小改）：將性質相近之小任務**合併為單一里程碑批次實作並一次送審**，避免逐小改動反覆冷啟動審計。
   - **複雜任務**（跨模組契約、平行寫檔、或涉及金流／權限／批次刪資料等高風險操作）：完整執行 Phase 1（含 `context-map.md`、高風險獨立切片）並逐里程碑獨立審計。

### 1-Agent 反自我審查與隔離規範

本工作流支援 3-Agent、2-Agent 與 1-Agent 配置（可透過 `install.sh` 互動或旗標設定於全域 `roles.conf`；於僅允許寫入專案工作區的沙盒環境，亦可執行 `install.sh --project-dir <dir> [--copy] [--isolation <mode>]` 於 `<dir>/.workflow/` 建立自包含環境、`roles.conf` 與 `<dir>/<agent_skills_subdir>` 相對連結，並由 `uninstall.sh --project-dir <dir>` 安全卸載，在未設 `WORKFLOW_HOME` 時自動探測專案內 `roles.conf`）。即使使用者僅選用 **單一 AI Agent**（`role.host`、`role.planner` 與 `role.auditor` 同為同一 Agent），仍嚴格適用以下反自我審查與隔離強制規範：

1. **禁止同對話自我審查**：維持嚴格**唯讀**邊界，Host **禁止於同一對話（session）自我審查**或直接充當 Planner／Auditor 並自行判通過。
2. **隔離模式與 `--isolation` 切換（由 `--isolation` > `WORKFLOW_ISOLATION` > `roles.conf` `isolation=` > `agents.d/<id>.sh` `readonly_cli` 決定）**：
   - **`external-cli`（`readonly_cli=yes`）**：`lib/wf-dispatch.sh` 強制以全新無頭程序呼叫該 Agent 的唯讀參數組，並於護欄中檢查不得包含 `--resume`、`--continue`、`-c`、`--session` 等續接旗標或可寫／越權旗標（違反即 exit 4 阻斷）；無可用 CLI 維持 exit 3。
   - **`auto`**：`PATH` 含該 Agent CLI 且 `readonly_cli=yes` 時走 `external-cli`；沙盒缺外部 CLI 時自動降級為 `host-subtask`（exit 5）；若 CLI 存在但沙盒封鎖網路，請明確指定 `host-subtask`。
   - **`host-subtask`（`readonly_cli=unverified` 或顯式指定）**：`wf-dispatch.sh` 不得降級放行非唯讀命令，而是保留提示檔與 `.pending.*` 候選路徑並回傳 **exit 5**；Host 必須開啟**全新獨立唯讀子任務**執行審計或規劃並寫入該 `.pending.*` 候選檔，完成後執行印出的 `--finalize-candidate` 完成正規化／`check-artifacts.sh` 驗證與發布（失敗保留 `${OUTPUT}.rejected` 且不覆寫既有正式輸出，Planner 遇合法 `Need-Clarification` 仍回傳 exit 6）。
3. **禁止未經授權略過**：若未設置 `roles.conf`（exit 2）、CLI 不存在（exit 3）或護欄失敗（exit 4），一律停止並上報，嚴禁私自降級為同對話自審。

### 主動提醒與領域盲點檢查（四段協同契約）

完整契約與格式規範以 [skill/references/proactive-review.md](./skill/references/proactive-review.md) 為唯一權威來源，由以下四機制協同：
1. **任務分級觸發**：於 `request.md` 的 `## 執行環境與流程備註` 宣告 `任務類型` 與 `任務級別`；**簡單任務免問**，僅 `中等`／`複雜`、類型含 `評估`／`架構`／`採購` 或已含 `## 領域隱性前提與盲點確認` 者觸發嚴格驗證。
2. **Sentinel 領域盲點閘門**：鎖定 `request.md` 前反問 **3–5 條**高風險隱性前提（附「納入／列為非目標／略過」），將決策寫入 `## 領域隱性前提與盲點確認`（`[納入]`／`[非目標]`／`[略過]` 或 `豁免：<理由>`）。
3. **Planner 缺漏退回與讀檔節制**：Planner 遇關鍵領域前提缺漏時輸出 `Need-Clarification: yes`（後接 `## 缺漏項`、`## 建議問題`），`invoke-planner.sh` 以專屬 **exit 6** 回傳並跳過該次 `milestones` 檢核，由 Sentinel 補問後重跑（上限 **1 輪**）；讀檔遵守 >300 行先 Grep 再局部讀 ≤ 150 行（內嵌預算依 `--inline-budget` > `WORKFLOW_INLINE_BUDGET` > `roles.conf` `inline_budget=` 解析，預設 Planner `16384`、Auditor `8192`，`--project-dir --copy` 寫入 `32768`）。
4. **Auditor 領域盲點攔截**：尊重已標 `[非目標]`／`[略過]`／`豁免：` 項目（不得列 `[阻塞]`）；未決策且符重大三條件者可列 `[阻塞]`（附證據），其餘標 `[領域提醒]` 上報使用者。

---

## 2. 兩大階段工作流與有條件護欄

### Phase 1：Prompt Crafting & Planning（訪談與規劃）
1. **初始化 Run 目錄**：執行 `init-run.sh <run-dir> <topic>` 建立交接目錄（放在目標專案外或暫存目錄，避免污染工作樹）。
2. **需求訪談與領域盲點閘門（Sentinel）**：釐清目標、非目標、邊界條件與可執行驗收標準（*What* 而非 *How*）；對中等／複雜或評估／架構／採購任務依 `proactive-review.md` 反問 3–5 條領域隱性前提並定案決策標記（簡單任務免問）。
3. **產出 `request.md`** 並取得使用者確認。
4. **盤點現況（Explorer, `fast`）與敏感掃描去識別化**：既有專案產出 `context-map.md`；全新專案可略過。跨多專案或兄弟 repo 盤點／審計時，可將 `--workdir` 指向各專案的**共同上層**目錄；若盤點或審計觸及**敏感**／**機密**／**憑證**設定，僅能以**去識別化**方式記錄檔案行號與**鍵名**，**不得輸出憑證原值或明文**。
4b. **前置平行探勘（Swarm Research，可選；發散調研 → 收斂規劃）**：
   - 當任務需跨多模組同時查證客觀現況與比較可行技術選項時，透過 `invoke-swarm.sh` 讀取純文字（1–3 欄）或 JSON（陣列或 `{"tasks":[...]}`）任務清單，在受控並行上限（`--max-parallel`，預設 `3`）與嚴格唯讀模式下派發子任務（預設 `--tier fast`，支援 `--tier lite` 覆寫），產出獨立 `task-<id>.md` 並彙整為 `research-synthesis.md`（經 `check-artifacts.sh research-synthesis` 驗證）。
   - **絕對唯讀與防自我審查邊界**：入口層與 `lib/wf-dispatch.sh` 統一封鎖可寫／續接旗標（exit 4）；遇 `readonly_cli=unverified`（exit 5）時保留各子任務獨立唯一 prompt 並由 Host 開全新唯讀子任務產出子報告，再以 `--synthesize-only` 彙整。產出僅提供客觀事實與方案選項，最終架構決策與里程碑切分仍須交由獨立 Planner 透過 `invoke-planner.sh --research <research-synthesis.md>` 裁定。
5. **技術規劃（Planner）**：執行 `invoke-planner.sh`（依 `roles.conf` 解析 `role.planner`；若有前置調研彙整報告則附加 `--research <run-dir>/research-synthesis.md`）產出 `milestones.md`（自動跑 `check-artifacts.sh milestones`；高風險操作獨立成里程碑；半號插隊如 `M2.5` 必先補齊子任務條目）。遇 `host-subtask`（exit 5）時，由 Host 開全新獨立唯讀子任務寫入保留的 `.pending.*` 後執行印出的 `--finalize-candidate` 完成正規化／`check-artifacts.sh milestones` 驗證與發布（失敗保留 `.rejected`）；遇 `Need-Clarification`（exit 6）時，由 Sentinel 補問更新 `request.md` 後重跑（上限 1 輪）。
   - **Planner 失敗仍必停止上報**，禁止自行替代或繞過規劃。
6. **規劃預審與核准（含 `--mode plan` 與「不審直接交」例外）**：
   - 依 `review-pack.md`（結尾含哨兵 `<<<審查包結束>>>`）執行 `invoke-auditor.sh --mode plan --review-pack <run-dir>/review-pack.md`（必填 `--review-pack`，不可混用 `--confirm-round`）進行純規劃／架構評估獨立唯讀審計（不檢查尚未開始的程式碼實作進度），規劃預審僅於同時滿足「重大三條件」（常走的路或高風險／照做必壞或跳過使用者決定／錯了不報錯且後續關卡抓不到）時阻塞退回。
   - 若已有合法 `milestones.md`，但規劃預審第 3 輪／確認輪仍未過或預審 CLI 未跑成，由 Sentinel 交使用者三選一：**修訂重審 / 停下 / 明示「不審直接交」**。
   - 僅當使用者明確選擇「不審直接交」時，於 `milestones.md` 頂部與 `progress.md` 標記 `Plan-Audit-Status: unreviewed (user-override)` 並列出未解除風險；**絕不可由 Agent 自決**，且**嚴禁**將未預審狀態偽造為 Phase 2 `audit-*.md` 通過。

### Phase 2：Autonomous Execution（自主執行）
1. **巡檢機制**：
   - **支援事件通知與條件計時器的宿主（首選）**：採**事件驅動為主＋單次條件逾時防呆**（收到子代理回覆即自動取消計時器）；僅於逾時觸發並經 `check-stale.sh <run-dir>/progress.md --alert-only` 回傳 exit `1`（`STALE`）時喚醒 Sentinel 介入。
   - **降級策略**：僅具備傳統週期排程的宿主退回低頻週期巡檢（搭配 `--alert-only` 避免無意義喚醒）；不支援排程的宿主維持於每次里程碑交接點執行 `check-stale.sh` 做**被動巡檢**。
2. **里程碑迴圈（Orchestrator）**：
   - **派工切片與讀檔紀律**：執行 `slice-milestone.sh` 切出單一里程碑切片（僅含共用契約、目標里程碑與對應 AC），派工與調度顯式指明檔案路徑、總行數（依 `--inline-budget` 安全內嵌小檔）與結尾哨兵（大檔須分段讀完整區間）；子代理回報採「第 1 行結論＋最多 5 行事實＋長 log 存檔附路徑」。
   - **輕量內聯編排（≤2 里程碑）**：當里程碑數 ≤ 2 且無平行工作軌時，由 **Sentinel** 直接兼任編排，不另開獨立 Orchestrator；>2 里程碑或有平行軌時再派發獨立 Orchestrator（支援平行 subagent 的宿主對無相依衝突里程碑以獨立 worktree 平行派發 Builder）。
   - **不支援 subagent 的宿主**：依拓樸順序逐一執行每個里程碑，但**不可省略** `progress.md` 更新與獨立 Auditor 審計。
   - **前置機械閘門（`pre-audit.sh`）**：送審前執行 `pre-audit.sh`（若 Builder 已 commit 變更須傳入 `--base-ref <milestone-base-sha>`，否則預設僅比對 `HEAD` 未提交變動）檢查允許／禁止檔案邊界、範圍外未追蹤檔、`git stash`／diff 紅旗與 `--verify-cmd`（長 log 存檔並截斷摘要）並產出純事實 `review-pack.md`；回傳 **exit 2** 直接退回 Builder 修正而不消耗 Auditor 輪次。
   - **純文件／微里程碑 `SKIP` 留痕（白名單）**：
     - 僅限純文件、註解、無邏輯設定檔，或已被機械檢查完全覆蓋之純格式微改動；**排除**任何程式碼／腳本／測試變更及引用他處行號／函式／指令語意之規範檔；**禁以改動行數少跳過程式碼審查**。
     - 跳審時必產出 `<run-dir>/audit-m<N>-skip.md`（含跳過理由、變更檔案清單、自核證據）並通過 `check-artifacts.sh skip`，`progress.md` 記 `skipped-audit`。**Final Success Audit 不可免除**。
   - **單里程碑審計合併與里程碑審計（雙層阻塞＋確認輪 `3C`）**：
     - 若全程僅 **1 個非 skip 里程碑**，免跑重複的 Milestone Audit，於 `pre-audit.sh` 通過後直接執行 `invoke-auditor.sh --mode final`（附 `--slice` 與 `--review-pack`）。
     - 多里程碑時，每個非 skip 里程碑完成後執行 `invoke-auditor.sh --mode milestone`（低風險里程碑審計可帶 `--tier fast`，Plan Audit／高風險里程碑／Final Audit 維持 `default`／`high`；附 `--slice`、`--review-pack`，僅修正輪次 `R >= 2` 且已有前輪報告時帶入 `--prev-audit`；遇 `host-subtask` exit 5 時由 Host 開全新獨立唯讀子任務寫入保留的 `.pending.*` 後執行印出的 `--finalize-candidate` 完成 `check-artifacts.sh audit` 驗證與發布（失敗保留 `.rejected`）），審查者強制讀檔舉證，接獲批評採對抗查證（預設批評可能是錯的、不表決）。與 `git-branch-workflow` 併用時，同一里程碑或修補採單軌獨立唯讀把關（不重複疊審、不省略審查）。
     - **第一層硬阻塞**（測試／驗證失敗、AC 未達、假測試／mock 承重支／刪改既有測試、越界修改、未實作 stub、安全／權限／資料損毀）一律 `審計結論：需修正`。
     - **第二層發現**僅同時滿足重大三條件列 `[阻塞]`，其餘歸 `[建議]`；領域盲點依 `proactive-review.md` 區分 `[阻塞]` 與 `[領域提醒]`（已標 `[非目標]`／`[略過]`／`豁免：` 者不得列 `[阻塞]`）。
     - 連續第 3 輪修正仍未過且**已無第一層硬阻塞**時，使用者可選進入單次確認輪 `--confirm-round`（`3C`，僅審第 3 輪修正 diff；若引入第一層硬阻塞仍必 `需修正`）。
     - `審計結論：通過` → 更新 `progress.md` 並同步核對 Self-Succession 門檻，達標即依第 3 節產出 `handover.md` 換實例或請使用者開新對話，不得硬撐完剩餘里程碑；未達標再進入下一里程碑；指令非 0 或無合法結論行 → 停止並回報，不得自行判定通過。
3. **Self-Succession（自我接班）**：
   - 觸發門檻（滿足任一）：每完成 **3–4 個輕量里程碑**（高耦合／重型里程碑可提前於 2 個交接）、累計派發超過 **8 次子任務**、單一里程碑退回 **≥ 2 輪**、或宿主回報上下文（context）使用率 **> 55%**。
   - 寫入 `handover.md` 並通過 `check-artifacts.sh handover`：
     - **支援自動接班的宿主**：由 Sentinel 關閉舊 Orchestrator，啟動全新 Orchestrator 讀取 `request.md` + `milestones.md` + `handover.md` 續跑。
     - **單一 session 宿主**：停止當前迴圈，向使用者回報 `handover.md` 路徑，請使用者開啟新對話／執行 `/compact` 後帶入 `handover.md` 接手。
4. **Final Success Audit & Closeout（最終審計與結案，不可免除）**：
   - 全部里程碑完成（含 `skipped-audit`）後，**必須**執行 `invoke-auditor.sh --mode final`（可附 `--review-pack`）逐條核對 `request.md`（遇 `host-subtask` exit 5 時由 Host 開全新獨立唯讀子任務寫入保留的 `.pending.*` 後執行印出的 `--finalize-candidate` 完成 `check-artifacts.sh audit` 驗證與發布（失敗保留 `.rejected`））。
   - 僅在結尾為 `審計結論：通過` 時取消未觸發的防呆計時器或巡檢、清理暫存 worktree 並回報結案。

---

## 3. 與 `git-branch-workflow` 的協作邊界

若目標專案為 git repo 且需修改追蹤檔案，分支命名、worktree 合併、`Reviewed-SHA` 與紀錄分支以 `git-branch-workflow` 為準；Teamwork 交接檔專責跨階段規劃、自我接班與里程碑審計。兩者併用時，同一里程碑或修補維持單軌獨立唯讀把關（不重複疊審、不省略審查）。
