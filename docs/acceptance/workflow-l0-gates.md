# 驗收規格：workflow Phase 0 L0 確定性閘門與 Phase trailer 補強

- 主題：於 workflow 補齊 Spike-06 Phase 0 全部 9 項 L0 確定性閘門（`WF-02/04/05/06/07/10/11/13/14`）及 `bdd-acceptance` 紅燈 commit `Phase:` trailer 檢核與規範文件補強
- ID 前綴：WFL0

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | WFL0_S01、WFL0_S02、WFL0_S03、WFL0_S04、WFL0_S05、WFL0_S06 |
| 輸入邊界值 | 適用 | WFL0_S03_2（僅 1 個非 skip 里程碑直切 final）、WFL0_S04_3（不帶 `--enforce-3c-gate` 相容性與非正整數輪次攔截）、WFL0_S06_1（行號視窗邊界） |
| 無效輸入 | 適用 | WFL0_S01_2（缺或不符 `Phase:` trailer）、WFL0_S02_2（空行截斷 trailer／混用免審與受審 SHA／參數錯 exit 2）、WFL0_S05_2（自報與真實 git diff 差集）、WFL0_S06_2（越界路徑與不存在行號） |
| 權限不足 | 適用 | WFL0_S04_2（缺使用者授權或含第一層硬阻塞禁入 3C）、WFL0_S06_3（`draft` 越權阻斷與唯讀審計員寫回命令攔截） |
| 外部相依失敗 | 適用 | WFL0_S06_3（`SOURCE_HASH_MISMATCH` 與未登記 `[ac:...]` 來源）、WFL0_S06_4（缺檔／非 git 目錄 fail-closed exit 2） |
| 重複或併發操作 | 適用 | WFL0_S02_2（重複或矛盾 `Phase:`／`Reviewed-SHA:` trailer）；其餘 L0 閘門為無狀態純唯讀工具，無併發寫入狀態 |
| 狀態轉換 | 適用 | WFL0_S01_1（紅燈 → squash 合併 → 完整追溯）、WFL0_S03_3（`fast -> default -> high` 升級階梯）、WFL0_S04_1（Self-Succession 四門檻交接判定） |
| 真實入口路徑 | 適用 | WFL0_S06_4 以 subprocess 實測全部 L0 CLI 入口（`verify-trailers.sh`、`l0-state-gate.py`、`l0-audit-gates.py`、`check-artifacts.sh`、`ac_trace.py`）並維持目標 repo 唯讀零異動 |

## 人工例外申請

無。

## 索取清單

無。

## WFL0_S01 bdd-acceptance 紅燈 commit Phase trailer 檢核與跨 squash 追溯

```gherkin
Scenario: 紅燈證據建立時檢核 Phase trailer，使多階段 squash 合併後無需例外即可完整追溯
  Given 一個走 git-branch-workflow 與 bdd-acceptance 的多階段合成 git repo
  When 執行 ac_trace.py --red 搭配 --phase <phase-id>（或不帶 --phase），並於階段 squash 合併後執行完整 ac_trace.py --run
  Then 帶 --phase 時強制驗證 HEAD 具唯一相符 Phase trailer，且 squash 合併後無需核准例外即可通過跨 squash 追溯；SKILL.md 同步載明規範且通過品質守門
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFL0_S01_1 | 階段紅燈 commit 含唯一連續 `Phase: demo-p1` trailer，以 `ac_trace.py --red ... --phase demo-p1` 留下紅燈後實作、squash 合併（附 `Phase:` 與 `Reviewed-SHA:`）並執行完整 `ac_trace.py --run` | `--red --phase` 回傳 exit 0，完整 `--run` 無需任何核准例外即可跨 squash 追溯通過（exit 0、`結論：通過`） | 狀態轉換 | 新增 | integration | fake（暫存目錄建立合成 git repo 與合成測試） |
| WFL0_S01_2 | 帶 `--phase demo-p1` 執行 `ac_trace.py --red` 但 `HEAD` 缺 `Phase:` trailer 或值為 `demo-p2`；以及不帶 `--phase` 對無 `Phase:` 之 `HEAD` 執行 `--red` | 帶 `--phase` 且缺漏或不符時阻斷（exit 1）並提示正確 trailer；不帶 `--phase` 維持 exit 0 相容且於報告印出未含 `Phase` trailer 之提醒 | 錯誤 | 新增 | integration | fake（暫存目錄建立合成 git repo） |
| WFL0_S01_3 | 檢核 `bdd-acceptance/skill/SKILL.md` 第 3／9 節載明多階段紅燈 commit 須附 `Phase:` trailer 與 `--phase` 用法，並執行 `workflow-qa/doc-size-gate.sh --ci` 與 `workflow-qa/check-agent-neutrality.sh --ci` | 文件明確載明規範，兩項品質守門皆回傳 exit 0（無超過 36,000 bytes 上限、無代理名稱違規） | 正常 | 新增 | integration | fake（對本 repo 文件執行真實品質守門腳本） |

## WFL0_S02 git-branch-workflow 可重用 L0 trailer 與受審 SHA 檢核（WF-14）

```gherkin
Scenario: 透過 verify-trailers.sh 確定性核對 squash 訊息、審查報告 SHA 與紅燈 commit Phase trailer
  Given 一個包含 squash 訊息檔、審查報告或紅燈 commit 的合成工作目錄
  When 執行 git-branch-workflow/skill/scripts/verify-trailers.sh 進行 trailer、審查結論與紅燈 Phase 核對
  Then 合規輸入回傳 exit 0；空行截斷、混用 Reviewed-SHA 與 Skip-Review、SHA 不符或結論不合法回傳 exit 1；參數錯誤回傳 exit 2
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFL0_S02_1 | 以 `verify-trailers.sh` 驗證合規 squash 訊息檔（連續 `Refs`／`Phase`／`Reviewed-SHA`）、合法白名單免審訊息檔（`Skip-Review`＋`Skip-Reviewed-SHA`）、結尾為「審查結論：通過」且受審 SHA 相符之審查報告，以及帶正確 `Phase:` 之紅燈 commit | 四種合規模式皆回傳 exit 0 並輸出通過摘要 | 正常 | 新增 | integration | fake（暫存目錄建置合成訊息檔、審查報告與 git commit） |
| WFL0_S02_2 | 輸入含空行截斷 trailer、同時混用 `Reviewed-SHA` 與 `Skip-Review`、`Skip-Review` 缺非空理由、重複矛盾 `Phase:`、審查報告結尾非「審查結論：通過」或受審 SHA 不符、紅燈 commit 缺 `Phase:`，以及缺少必要 CLI 參數 | 內容違規全數回傳 exit 1 並指出明確違規項；參數錯誤或檔案不存在回傳 exit 2 | 錯誤 | 新增 | integration | fake（暫存目錄構造各類違規輸入與無效 CLI 參數） |

## WFL0_S03 teamwork-workflow 里程碑路由、單一非 skip 審計捷徑與升級階梯（WF-02、WF-04、WF-05）

```gherkin
Scenario: 以 l0-state-gate.py 與 invoke-auditor.sh 確定性判定編排模式、審計捷徑與模型升級階梯
  Given 符合 teamwork-workflow artifacts.md 格式的合成 milestones.md 與 progress.md
  When 執行 l0-state-gate.py（route-plan / audit-route / escalation）與 invoke-auditor.sh --progress
  Then 里程碑數與 DAG 平行軌、單一非 skip 里程碑直走 final、以及 round >= 2 模型升級階梯皆確定性計算，不依賴 LLM 估測
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFL0_S03_1 | `l0-state-gate.py route-plan` 解析 2 個線性里程碑、2 個無依賴平行里程碑、3 個線性里程碑與 5 個里程碑之合成 `milestones.md` | 2 個線性回傳 `sentinel_inline`；2 個平行或 3 個以上回傳 `orchestrator`（`default`）；5 個里程碑或 `--high-coupling` 回傳 `orchestrator_tier: "high"` | 正常 | 新增 | unit | fake（暫存合成 `milestones.md`） |
| WFL0_S03_2 | `l0-state-gate.py audit-route` 與 `invoke-auditor.sh --mode milestone --progress` 處理「共 3 個里程碑其中 2 個 `skipped-audit`（僅剩 1 個非 skip）」與「2 個以上非 skip」兩種 `progress.md` | 僅剩 1 個非 skip 時 `audit-route` 回傳 `audit_mode: "final"` 且 `invoke-auditor.sh --mode milestone --progress` 阻斷提示改走 `--mode final`；大於 1 個時回傳 `milestone` 並放行 | 邊界 | 新增 | integration | fake（暫存合成 `milestones.md`、`progress.md` 與 `--dry-run` 呼叫） |
| WFL0_S03_3 | `l0-state-gate.py escalation` 解析同一里程碑於 `round=1`（`fast`）、`round=2`（`fast` 與 `default`）及 `round=3`（`high`）之 `progress.md` | `round=1` 維持 `fast`；`round=2` 依 `fast -> default -> high` 升級；`high` 不再升且 `round >= 3` 標記 `confirm_round_eligible_round: true` | 狀態轉換 | 新增 | unit | fake（暫存合成 `progress.md`） |

## WFL0_S04 Self-Succession 四門檻判定與 invoke-auditor.sh 3C 硬閘門（WF-06、WF-10）

```gherkin
Scenario: 確定性判定 Self-Succession 交接門檻，並以硬閘門把關 3C 確認輪資格
  Given 合成 progress.md、review-pack.md、前輪審計報告與受測 git repo
  When 執行 l0-state-gate.py（succession / confirm-gate）與 invoke-auditor.sh --confirm-round
  Then 任一 Self-Succession 門檻觸發即輸出交接判定與骨架；3C 確認輪必須四項資格全齊才放行，同時維持既有 test-entries.sh 相容
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFL0_S04_1 | `l0-state-gate.py succession` 測試未達標狀態與四項單獨觸發條件（輕型完成 3 個／重型完成 2 個、累計派發 9 次、單一里程碑退回第 2 輪、`--context-pct 56`）並驗證 `--skeleton` 輸出 | 未達標回傳 `should_handover: false`；四項各自觸發皆回傳 `should_handover: true` 與精確原因清單，且 `--skeleton` 產出含 `handover.md` 必填章節之骨架 | 正常 | 新增 | unit | fake（暫存合成 `progress.md`） |
| WFL0_S04_2 | `l0-state-gate.py confirm-gate` 與 `invoke-auditor.sh --confirm-round --enforce-3c-gate` 檢查四項資格（`round == 3`、`review-pack` 無硬阻塞、前輪審計無第一層硬阻塞、`--user-authorized` 且 `--confirm-scope` 有效） | 四項齊全於 `--dry-run` 回傳 exit 0；缺少 `--user-authorized`、`review-pack` 含硬阻塞、前輪含第一層硬阻塞、`round != 3` 或 `--confirm-scope` 無效時皆阻斷回傳非 0 | 權限 | 新增 | integration | fake（暫存合成 git repo、review-pack 與前輪審計報告） |
| WFL0_S04_3 | 不帶 `--enforce-3c-gate` 執行 `invoke-auditor.sh --mode milestone --round 3 --confirm-round --confirm-scope "abc..def" --dry-run`，以及傳入 `--round 2`、`--round 0` 或 `--round abc` | `--round 3` 維持與既有 `test-entries.sh` 相容回傳 exit 0；`--round 2` 配 `--confirm-round` 或非正整數輪次一律攔截回傳 exit 1 | 邊界 | 新增 | integration | fake（暫存合成工作目錄與 mock config） |

## WFL0_S05 check-artifacts.sh skip 真實 git diff 與未追蹤檔集合比對（WF-07）

```gherkin
Scenario: 核對 audit-m<N>-skip.md 自報變更清單與目標 git 工作樹真實變更及未追蹤檔集合
  Given 一個含 staged、unstaged 或未追蹤檔之合成 git repo 與 audit-m1-skip.md
  When 執行 check-artifacts.sh skip <file> --workdir <repo>（選配 --base-ref）
  Then 自報清單與真實變更集合完全一致且全屬白名單副檔名才放行；漏報程式碼、多報或含非白名單實檔一律阻斷
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFL0_S05_1 | 工作樹僅修改與新增白名單文件檔（`.md`／`.png`），且 `audit-m1-skip.md` 完整列出所有變更與未追蹤路徑，帶 `--workdir`（及 `--base-ref`）執行 `check-artifacts.sh skip`；另測不帶 `--workdir` 的既有呼叫 | 兩者皆回傳 exit 0，維持完全相容 | 正常 | 新增 | integration | fake（暫存合成 git repo 與 `audit-m1-skip.md`） |
| WFL0_S05_2 | 工作樹實際修改 `.py`／`.sh` 程式碼或存在未追蹤 `.sh` 卻漏報於 `audit-m1-skip.md`，或自報清單多出未實際異動之檔案 | 回傳 exit 1，stderr 明確列出漏報、多報或非白名單真實路徑 | 錯誤 | 新增 | integration | fake（暫存合成 git repo 構造漏報／多報／程式碼異動） |

## WFL0_S06 審計報告引用錨點靜態複驗、RAG／AC 前置治理與全 CLI 端到端驗證（WF-11、WF-13）

```gherkin
Scenario: 靜態複驗審計報告 [阻塞] 檔案行號與視窗符號、攔截 RAG／AC 越權與寫回命令，並完成端到端入口驗證
  Given 合成工作樹、審計報告、context-map.md 與裁示／RAG 狀態 JSON
  When 執行 l0-audit-gates.py（verify-refs / audit-preflight）與全部 L0 CLI 端到端測試
  Then 合規報告與來源通過回傳 exit 0；幻覺行號、越界路徑、未登記 [ac:...]、SOURCE_HASH_MISMATCH、draft 越權阻斷與寫回命令回傳 exit 1；參數錯誤回傳 exit 2 且目標 repo 零異動
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFL0_S06_1 | `l0-audit-gates.py verify-refs` 檢查合規審計報告（`[阻塞]` 附存在檔案與合法行號範圍、同條反引號符號出現於行號 ±5 視窗內，或附明確命令與 exit code 證據） | 回傳 exit 0、合法 JSON 且 `ok: true`、`finding_count: 0` | 正常 | 新增 | unit | fake（暫存合成原始碼與審計報告） |
| WFL0_S06_2 | `verify-refs` 掃描含不存在路徑、`../` 越界路徑、行號大於檔案總行數、反引號符號不在行號視窗內、或 `[阻塞]` 同時缺檔案行號與命令證據之報告 | 回傳 exit 1、合法 JSON 且逐項列出對應規則 ID（`REF_PATH_MISSING`／`REF_PATH_ESCAPE`／`REF_LINE_OUT_OF_RANGE`／`REF_SYMBOL_NOT_IN_WINDOW`／`REF_BLOCKER_NO_EVIDENCE`） | 錯誤 | 新增 | unit | fake（暫存合成原始碼與違規審計報告） |
| WFL0_S06_3 | `l0-audit-gates.py audit-preflight` 檢核合規 `[ac:SRC_ID/REL_PATH]`、核准裁示與唯讀指令；並掃描未登記 `[ac:...]`、`SOURCE_HASH_MISMATCH`、`draft` 裁示作 C 類阻斷與寫回指令（`rag_draft`/`stage_draft`/`rebuild`/`reconcile`/`--write`/`git commit`） | 合規回傳 exit 0；四類違規各自回傳 exit 1 並列出對應規則 ID（`AC_REF_UNREGISTERED`／`RAG_SOURCE_HASH_MISMATCH`／`RAG_DRAFT_CLASS_C_BLOCK`／`READONLY_WRITEBACK_FORBIDDEN`） | 權限 | 新增 | unit | fake（暫存合成 `context-map.md`、裁示 JSON 與報告文字） |
| WFL0_S06_4 | 以 subprocess 端到端執行全部新增 L0 入口（`verify-trailers.sh`、`l0-state-gate.py`、`l0-audit-gates.py`、`check-artifacts.sh skip --workdir`、`ac_trace.py --red --phase`），檢核 `exit 0/1/2`、無 traceback 與目標合成 repo 執行前後 `git status` 與檔案雜湊零異動 | 全數符合 `exit 0/1/2` 契約、無未捕捉 traceback、目標 repo 零異動，且跨工作目錄可執行 | 入口 | 新增 | integration | fake（subprocess 呼叫各 CLI 搭配暫存合成 repo） |
