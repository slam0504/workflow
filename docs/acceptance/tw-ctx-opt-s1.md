# 驗收規格：Teamwork Workflow Context 節省優化 Stage 1（P0 核心）

- 主題：新增里程碑切片腳本（`slice-milestone.sh`）與零 Token 機械前置閘門（`pre-audit.sh`），擴充 `invoke-auditor.sh` 與 `invoke-planner.sh` 接通 `--review-pack`／`--slice`／`--prev-audit`／`--inline-budget` 及行數標註，並同步更新 Teamwork SOP（單里程碑審計合併與 ≤2 里程碑內聯編排）與雙語 CLI 說明
- ID 前綴：TWS1

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | TWS1_S01_1、TWS1_S02_1、TWS1_S03_1、TWS1_S04_1 |
| 輸入邊界值 | 適用 | TWS1_S01_2（編號前綴不誤配、半號里程碑、無對應 AC 回退）、TWS1_S02_4（紅旗記錄與不改動工作樹）、TWS1_S03_2（`--inline-budget 0` 與超預算降級） |
| 無效輸入 | 適用 | TWS1_S01_3（缺參數／缺檔／不存在里程碑）、TWS1_S02_2（越界改檔與範圍外未追蹤檔）、TWS1_S03_3（不存在附檔或非法預算值） |
| 權限不足 | 不適用 | 本階段工具僅操作本機 repo 唯讀查詢與呼叫方指定之輸出路徑，不涉及帳號權限或系統特權；唯讀沙盒與續接旗標護欄已由 `wf-dispatch.sh` 測試覆蓋 |
| 外部相依失敗 | 適用 | TWS1_S02_3（外部 `--verify-cmd` 回傳非 0 退出碼並伴隨長輸出） |
| 重複或併發操作 | 不適用 | 切片、前置檢查與 prompt 組裝均為依獨立 `--output` 路徑執行的無狀態單次指令，無共享可變全域狀態 |
| 狀態轉換 | 適用 | TWS1_S02_1／TWS1_S02_2／TWS1_S02_3（前置閘門依邊界與驗收結果判定放行 exit 0 或阻斷 exit 2）、TWS1_S03_2（依預算於內嵌與路徑行數降級模式間切換） |
| 真實入口路徑 | 適用 | TWS1_S03_1、TWS1_S03_4、TWS1_S04_2 以 `/bin/bash` 真實呼叫 CLI 腳本與專案門禁 |

## 人工例外申請

無。

## 索取清單

無。

## TWS1_S01 里程碑精準切片（`slice-milestone.sh`）

```gherkin
Scenario: 從 milestones.md 與 request.md 精準切出單一里程碑上下文切片
  Given 含有共用介面契約與多個里程碑（含半號與多兩位數編號）的 milestones.md 與對應 request.md
  When 執行 teamwork-workflow/skill/scripts/slice-milestone.sh 指定目標里程碑 ID 與輸出路徑
  Then 僅輸出共用介面契約、該目標里程碑內容、對應驗收標準與全域邊界限制並以 <<<切片結束>>> 結尾；遇無效參數或找不到里程碑時回傳 exit 1 且不殘留半成品
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS1_S01_1 | 正常切出單一里程碑（含介面契約、對應 AC 與邊界限制） | 結束碼 `0`；輸出檔包含 `# Milestone Slice: M2`、原始檔路徑與行數、`## 介面契約與共用規範`、`### M2:` 完整區段、對應 `AC-2`、`## 邊界條件與限制`，最後非空行為 `<<<切片結束>>>`；且**不包含** `### M1:`、`### M3:` 與非對應的 `AC-1`、`AC-3` | 正常 | 新增 | integration | fake（於暫存目錄建立含 M1/M2/M3 與 AC-1/2/3 的 fixture 檔，以 `/bin/bash` 執行 `slice-milestone.sh`） |
| TWS1_S01_2 | 編號前綴不誤配、半號里程碑精準匹配與無 AC 標記回退 | 指定 `M1` 時不誤匹配 `### M10:` 或 `### M1.5:`；指定 `M2.5` 時精準切出 `### M2.5:` 區段；當目標里程碑未填 `- **對應驗收標準**` 且有提供 `--request` 時，回退附上完整 `## 可驗證驗收標準` 區段 | 邊界 | 新增 | integration | fake（於暫存目錄建立含 `M1`、`M1.5`、`M2.5`、`M10` 之 fixture，以 `/bin/bash` 呼叫 `slice-milestone.sh`） |
| TWS1_S01_3 | 缺必填選項、輸入檔不存在或找不到目標里程碑時安全失敗 | 缺 `--milestones`/`--milestone`/`--output`、輸入檔不存在、或指定不存在的 `M99` 時，結束碼為 `1`、stderr 印出明確錯誤訊息，且不建立或殘留 `--output` 檔案 | 錯誤 | 新增 | integration | fake（於暫存目錄以 `/bin/bash` 呼叫 `slice-milestone.sh` 測試無效參數與不存在 ID） |

## TWS1_S02 零 Token 機械前置閘門與純事實審查包（`pre-audit.sh`）

```gherkin
Scenario: 送審前以純腳本執行邊界、工作樹紅旗與驗收指令檢查並自動產出純事實 review-pack.md
  Given 一個含已提交基準與工作樹變動的目標 git repository 與對應 milestones.md
  When 執行 teamwork-workflow/skill/scripts/pre-audit.sh 檢查指定里程碑與輪次
  Then 全數硬門禁通過時回傳 exit 0 並產出合法 review-pack.md；越界改檔、範圍外未追蹤檔或驗收指令失敗時以 exit 2 阻斷並仍產出附完整診斷的合法 review-pack.md，且全程不改動受檢工作樹
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS1_S02_1 | 變更合規且 `--verify-cmd` 通過時回傳 exit 0 並產出合法審查包 | 結束碼 `0`；輸出之 `review-pack.md` 通過 `check-artifacts.sh review-pack` 檢核，內含 `## 審查範圍`、`## 純事實清單`、變更檔清單與行數、diff stat、`--verify-cmd` exit 0 與 log 檔路徑，最後非空行為 `<<<審查包結束>>>` | 正常 | 新增 | integration | fake（於暫存目錄建立隔離 git repo 與 fixture `milestones.md`，修改允許範圍內檔案後以 `/bin/bash` 執行 `pre-audit.sh`） |
| TWS1_S02_2 | 越界修改禁止檔案／範圍外追蹤檔或出現範圍外未追蹤殘留檔時以 exit 2 阻斷 | 修改 `禁止修改檔案`、修改 `允許修改檔案` 之外的追蹤檔、或存在範圍外未追蹤檔時，結束碼皆為 `2`；輸出檔仍通過 `check-artifacts.sh review-pack` 並明確記載 `[硬阻塞:越界修改]` 或 `[硬阻塞:未追蹤殘留檔]` 與確切檔案路徑 | 錯誤 | 新增 | integration | fake（於暫存隔離 git repo 分別製造禁止檔修改、範圍外修改與未追蹤殘留檔，以 `/bin/bash` 執行 `pre-audit.sh`） |
| TWS1_S02_3 | `--verify-cmd` 失敗且輸出長 log 時完整存檔、截斷摘要並以 exit 2 阻斷 | 當 `--verify-cmd` 噴出 80 行輸出並以 exit 1 失敗（`--max-log-lines 10`）時，`pre-audit.sh` 回傳 exit `2`；完整 80 行輸出保存於 `--log-dir` 下的 `m<N>-r<R>-verify.log`；`review-pack.md` 標記 `[硬阻塞:驗收指令失敗]`、附 log 絕對路徑且內嵌摘要不超過 10 行輸出 | 錯誤 | 新增 | integration | fake（於暫存隔離 git repo 以 `/bin/bash` 執行 `pre-audit.sh --verify-cmd` 呼叫 80 行失敗腳本） |
| TWS1_S02_4 | diff 新增反偷懶關鍵字與 `git stash` 紅旗記錄且嚴格不改動受檢 repo | 新增行含 `TODO`／`not implemented`／`pytest.mark.skip` 且 repo 有 `git stash` 時，回傳 exit `0`（不因程式碼或測試含關鍵字誤判硬阻斷），於 `review-pack.md` 的 `## 機械檢查紅旗` 列出確切 `檔案:行號` 與 stash 警示；執行前後受檢 repo 的 `git status --porcelain` 完全一致 | 邊界 | 新增 | integration | fake（於暫存隔離 git repo 建立 stash 與含關鍵字之允許範圍改動，以 `/bin/bash` 執行 `pre-audit.sh`） |

## TWS1_S03 `invoke-auditor.sh` 與 `invoke-planner.sh` 接通附檔、行數標註與安全內嵌

```gherkin
Scenario: 審計與規劃調度腳本接通審查包、切片、前輪報告並依預算安全內嵌小檔以減少開局輪次
  Given 註冊完成的 mock readonly CLI 與小型／大型交接輸入檔
  When 呼叫 invoke-auditor.sh（帶 --review-pack、--slice、--prev-audit、--inline-budget）與 invoke-planner.sh（帶 --inline-budget）
  Then 預算內小檔直接內嵌於初始 prompt 並附路徑與總行數，超預算或 --inline-budget 0 時安全降級為路徑與行數提示；無效輸入回傳 exit 1，且 --help 雙語說明與既有行為維持相容
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS1_S03_1 | `invoke-auditor.sh` 支援 `--review-pack`、`--slice`、`--prev-audit` 與安全內嵌 | `--dry-run` 輸出顯示 `review-pack`、`slice`、`prev-audit` 與 `inline-budget`；以 mock CLI 實際執行時，送給 Auditor 的 prompt 包含三份附檔路徑、`(N 行)` 行數標註，以及預算內之 `--- BEGIN ... ---` 內嵌內容，且腳本無 `<<`/`<<<`、符合唯讀護欄 | 入口 | 新增 | integration | fake（於暫存目錄以 mock codex CLI 與隔離 `roles.conf`，由 `/bin/bash` 執行 `invoke-auditor.sh` 檢視 `--dry-run` 與捕獲之 prompt） |
| TWS1_S03_2 | `--inline-budget 0` 或檔案超過預算時降級為路徑與行數提示（含 `invoke-planner.sh`） | 傳入 `--inline-budget 0` 或輸入檔大小超過 `--inline-budget 200` 時，prompt 不內嵌超限檔案全文（不含其獨有內容標記與 `--- BEGIN` 區塊），改以「絕對路徑＋`(N 行)`」列出；`invoke-planner.sh` 對 `--request`／`--context` 亦具備相同預算內嵌與超限降級行為 | 邊界 | 新增 | integration | fake（於暫存目錄建立小型與 >500 bytes 大型 fixture，搭配 mock claude/codex CLI 測試 `invoke-auditor.sh` 與 `invoke-planner.sh`） |
| TWS1_S03_3 | 新增旗標遇不存在檔案或非法 `--inline-budget` 時回傳 exit 1，且不帶新旗標保持相容 | `--review-pack`/`--slice`/`--prev-audit` 指向不存在路徑，或 `--inline-budget abc` / `-1` 時，結束碼為 `1` 且 stderr 印出錯誤；不傳新旗標呼叫仍維持既有行為與回傳碼 | 錯誤 | 新增 | integration | fake（於暫存目錄以 `/bin/bash` 呼叫 `invoke-auditor.sh` 與 `invoke-planner.sh` 驗證錯誤碼與向後相容） |
| TWS1_S03_4 | `invoke-auditor.sh` 與 `invoke-planner.sh` 的 `--help` 雙語（`en` / `zh-TW`）涵蓋新旗標 | 在 `WORKFLOW_LANG=en` 與 `WORKFLOW_LANG=zh-TW` 下執行 `--help` 皆回傳 exit `0`；`invoke-auditor.sh` 列出 `--review-pack`、`--slice`、`--prev-audit`、`--inline-budget`，`invoke-planner.sh` 列出 `--inline-budget`，且無缺失鍵或語系殘留 | 入口 | 新增 | integration | fake（以 `/bin/bash` subprocess 設定 `WORKFLOW_LANG=en` 與 `WORKFLOW_LANG=zh-TW` 執行兩支 CLI `--help`） |

## TWS1_S04 工作流 SOP 同步與專案品質門禁

```gherkin
Scenario: Teamwork 核心文件同步單里程碑審計合併、輕量編排與前置切片／閘門流程並通過全套品質門禁
  Given teamwork-workflow/skill/SKILL.md、references/roles.md 與 teamwork-spec.md
  When 檢查文件規範內容並執行專案大小門禁、中立性檢查與既有核心測試套件
  Then 三份核心文件一致記錄單里程碑審計合併、≤2 里程碑內聯編排與 slice-milestone/pre-audit 流程，保留獨立唯讀反自審護欄，且全套專案門禁與既有測試全數通過
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS1_S04_1 | `SKILL.md`、`roles.md`、`teamwork-spec.md` 同步 Stage 1 SOP 且保留反自審護欄 | 三份文件皆明確記載：(1) `slice-milestone.sh` 與 `pre-audit.sh` 前置流程及 `invoke-auditor.sh --slice --review-pack` 用法；(2) 單里程碑審計合併（僅 1 個非 skip 里程碑時直接跑 `--mode final`）；(3) 里程碑數 ≤ 2 且無平行軌時由 Sentinel 兼任編排；且仍保留獨立唯讀與禁止同對話自審規則 | 正常 | 新增 | integration | fake（直接讀取 repo 內三份規範檔驗證對應條款與關鍵指令存在） |
| TWS1_S04_2 | 專案大小門禁、Agent 中立性、語法檢查與既有 Teamwork 測試套件維持綠燈 | `workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`bash -n`（涵蓋新增與異動 `.sh`）、`teamwork-workflow/tests/test-entries.sh` 與 `teamwork-workflow/tests/selftest.sh` 全數以 exit `0` 通過 | 入口 | 既有 | integration | fake（於 repo 根目錄以 `/bin/bash` 依序執行專案品質門禁與既有測試腳本） |
