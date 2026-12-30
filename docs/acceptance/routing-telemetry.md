# 驗收規格：workflow 動態模型分流與連敗熔斷遙測串接（WFRT）

- 主題：新增確定性路由遙測模組（`l0-routing-telemetry.py`）並接入 `l0-state-gate.py`、`init-run.sh` 與 `pre-audit.sh`，持久化實際任務的分流、連敗熔斷（`2A recommend-only`）與任務結果，強制全等級禁降級、路徑隔離與白名單去識別化
- ID 前綴：WFRT

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | WFRT_S01_1、WFRT_S02_1、WFRT_S03_1、WFRT_S04_1、WFRT_S05_1 |
| 輸入邊界值 | 適用 | WFRT_S01_2（合法 0 筆空檔 `zero`、路由等級全矩陣）、WFRT_S02_2（8 KiB 單行／1 MiB 單檔上限與 `force_route` 原始建議還原）、WFRT_S03_2（無新旗標向後相容） |
| 無效輸入 | 適用 | WFRT_S01_2（非白名單鍵、原始 prompt、本機路徑樣式、`executed_abort=true`）、WFRT_S02_2（路徑穿越、`/tmp`、symlink 逃逸、降級拒絕） |
| 權限不足 | 適用 | WFRT_S02_2（`--allowed-root` 授權邊界外之讀寫一律 fail-closed exit 2） |
| 外部相依失敗 | 適用 | WFRT_S04_2（明確指定但毀損／越界遙測檔 fail-closed exit 2；未指定或不存在時四態非阻擋 `unavailable` exit 0） |
| 重複或併發操作 | 適用 | WFRT_S01_1 與 WFRT_S02_1（同一 `task_id` 重複追加事件如實累計 `event_count` 並區分不重複 `task_count`，驗證失敗時以雜湊確認原檔零異動） |
| 狀態轉換 | 適用 | WFRT_S02_1（`triage` → `breaker`（含 `should_trip=true`）→ `outcome` 事件生命週期） |
| 真實入口路徑 | 適用 | WFRT_S02_1、WFRT_S03_1、WFRT_S04_1、WFRT_S05_1 以子程序端到端呼叫 `l0-state-gate.py telemetry`、`init-run.sh` 與 `pre-audit.sh` |

## 人工例外申請

無。

## 索取清單

無。

## WFRT_S01 純領域遙測模型、全等級禁降級與統計口徑

```gherkin
Scenario: 純領域層零 I/O 驗證事件白名單、全等級禁降級與完整統計口徑
  Given 獨立模組 l0-routing-telemetry.py 之純領域層（CLI 與 I/O 標記前無 I/O 匯入）
  When 對合法 triage／breaker／outcome 事件、空事件清單與各類違規事件呼叫 validate_event、check_no_downgrade 與 summarize_events
  Then 合法事件通過驗證並產出完整事件數、任務數與雙路由分佈；任何降級、executed_abort 非 false、非白名單鍵或本機路徑字串皆被拒絕
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFRT_S01_1 | AST 檢查純領域層零 I/O 匯入；輸入合規 `triage`、`breaker`（`executed_abort=false`）與 `outcome` 事件（含同 `task_id` 多次事件）呼叫 `validate_event` 與 `summarize_events` | AST 檢查零 I/O 違規；`summarize_events` 精準回傳 `state="available"`、`event_count`、`task_count`、`triage_count`、`breaker_event_count`、`outcome_count`、`l0_route_distribution`、`adopted_route_distribution`、`breaker_recommend_count`、`downgrade_violations=0`、`executed_abort_all_false=true` | 正常 | 新增 | unit | fake（記憶體建構結構化事件 dict 並以 Python `ast` 掃描純領域區段） |
| WFRT_S01_2 | 輸入全等級降級組合（`mcts->standard`、`mcts->fast`、`standard->fast`）、`executed_abort=true`、非白名單鍵（`prompt`/`code`/`diff`/`path`/`token`/`secret`）、含本機路徑樣式（`/Users/`、`/home/`）之字串值、非法 `task_id`/`result`，以及合法 0 筆空清單 | 全部違規輸入均拋出領域驗證錯誤；合法 0 筆空清單回傳 `state="zero"` 且各數值計數為整數 `0`、`downgrade_violations=0`、`executed_abort_all_false=true` | 邊界 | 新增 | unit | fake（記憶體建構邊界與反例事件 dict） |

## WFRT_S02 遙測 CLI 寫入、原始建議還原與路徑隔離

```gherkin
Scenario: 透過 l0-state-gate.py telemetry 寫入與查詢遙測並嚴格執行路徑與大小邊界
  Given 已授權的 --allowed-root 暫存目錄與合成 triage／breaker 輸入 JSON
  When 執行 l0-state-gate.py telemetry record-triage、record-breaker、record-outcome、validate 與 summarize --json
  Then 合法寫入追加至 JSONL、保留原始 l0_route 且熔斷無副作用；任何越界、symlink、超限或降級請求一律 exit 2 且原檔位元組不變
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFRT_S02_1 | 經 `l0-state-gate.py telemetry` 執行 `record-triage`（含帶 `force_route` 升級之輸入）、`record-breaker`（涵蓋 `closed` exit 0 與 `should_trip=true` exit 1）、`record-outcome`、`validate` 與 `summarize --json` | `record-triage` 還原並寫入真實未升級之 `l0_route` 與合法 `adopted_route`；`record-breaker` 僅呼叫純領域邏輯（不在 `workflow/.scratch/` 產生額外 trace 檔）且恆寫 `executed_abort=false`，觸發時落盤並回 exit 1；`validate` 與 `summarize --json` 回 exit 0 且統計與事件吻合 | 狀態轉換 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄以子程序執行真實 CLI 與合成 JSON 輸入） |
| WFRT_S02_2 | 以 `..` 穿越、`/tmp`、`/private/tmp`、檔案 symlink、父目錄 symlink、單行超過 8 KiB、單檔超過 1 MiB、降級 `--adopted-route` 與非白名單鍵呼叫寫入與查詢命令 | 所有違規寫入一律回 exit 2 且既有目標檔 SHA-256 零變動；超過 1 MiB 或毀損檔案於 `validate` 回 exit 2、於 `summarize --json` 回報 `state="unknown"`（含 `file_too_large` 等合法 reason）與 exit 2 | 錯誤 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄建構 symlink、超限與違規輸入檔並以子程序呼叫 CLI） |

## WFRT_S03 init-run.sh 日常任務初始化串接

```gherkin
Scenario: init-run.sh 選填參數記錄初始 triage 遙測並維持無參數完全向後相容
  Given 隔離暫存 run-dir 與合成 triage 輸入 JSON
  When 執行 init-run.sh（帶或不帶 --triage-input 與 --adopted-route）
  Then 帶合規輸入時以 task_id=<topic> 寫入 routing-telemetry.jsonl；違規時非 0 且不留半成品；不帶新旗標時維持原行為且不建立遙測檔
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFRT_S03_1 | 執行 `init-run.sh --triage-input <json> [--adopted-route <r>] <run-dir> <topic>`，並對照傳入非法降級 `--adopted-route` 或格式錯誤 JSON | 合規呼叫回 exit 0，產生 `request.md`、`progress.md` 與含 `task_id=<topic>` 之 `<run-dir>/routing-telemetry.jsonl`；違規呼叫回非 0 且不遺留半成品 `routing-telemetry.jsonl` | 正常 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄以子程序呼叫真實 `init-run.sh`） |
| WFRT_S03_2 | 不帶新旗標執行 `init-run.sh <run-dir> <topic>`（與 `--with-domain-review`） | 回 exit 0，產生合規 `request.md` 與 `progress.md`，且不預先建立空的 `routing-telemetry.jsonl` | 邊界 | 既有 | integration | fake（於 `./.scratch/` 隔離目錄以子程序呼叫真實 `init-run.sh`） |

## WFRT_S04 pre-audit.sh 熔斷串接與審查包四態呈現

```gherkin
Scenario: pre-audit.sh 記錄熔斷／結果並於審查包呈現四態路由遙測摘要
  Given 合成 git repo、milestones.md 與隔離 run-dir
  When 執行 pre-audit.sh（未指定遙測、指定有效遙測＋熔斷輸入、或指定毀損／越界／違規遙測）
  Then 未指定或檔不存在時 exit 0 標 unavailable；有效時寫入熔斷並於審查包嵌入 ### 路由遙測且通過 check-artifacts.sh；明確指定但違規時 fail-closed exit 2
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFRT_S04_1 | 以 `pre-audit.sh` 測試三種合法情境：(1) 未傳遙測旗標；(2) 傳 `--telemetry-file` 但檔不存在；(3) 傳 `--telemetry-file`＋`--telemetry-allowed-root`＋`--breaker-input`（含 `should_trip=true`）＋`--task-id`＋`--record-outcome` | (1)(2) 回 exit 0 且審查包 `### 路由遙測` 標 `unavailable`；(3) 落盤 `breaker`（`executed_abort=false`）與 `outcome`，於 `<<<審查包結束>>>` 前嵌入 `### 路由遙測` 統計摘要（`should_trip=true` 亦不中止審查包產出）並通過 `check-artifacts.sh review-pack` | 正常 | 新增 | integration | fake（於 `./.scratch/` 建立合成 git repo 與合成里程碑／輸入 JSON 並呼叫真實 `pre-audit.sh`） |
| WFRT_S04_2 | 明確指定 `--telemetry-file` 為毀損 JSONL、越界路徑、含降級紀錄或 `executed_abort=true` 之檔案；並回歸執行 `pre-audit.sh --fixture-only` | 明確指定之四類違規遙測皆 fail-closed 回 exit 2；`pre-audit.sh --fixture-only` 維持 exit 0 | 錯誤 | 新增 | integration | fake（於 `./.scratch/` 建立違規遙測檔並以子程序呼叫真實 `pre-audit.sh`） |

## WFRT_S05 日常端到端閉環與既有守門回歸

```gherkin
Scenario: 從日常入口完整串接三類事件並維持 workflow 品質守門與既有 L0 測試全綠
  Given 隔離 run-dir 與合成 git 專案
  When 依序執行 init-run.sh --triage-input、pre-audit.sh --telemetry-file --breaker-input --record-outcome 與 summarize --json
  Then JSONL、review-pack.md 與 summarize 同一快照數值一致，新操作手冊合規且既有文件大小、中立性與 AST 守門皆通過
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WFRT_S05_1 | 以單次真實任務流程執行 `init-run.sh` → `pre-audit.sh`（帶 `--breaker-input` 與 `--record-outcome`）→ `l0-state-gate.py telemetry summarize --json`，並確認 `teamwork-workflow/skill/docs/routing-telemetry.md` 存在且說明責任、時點與 `task_id` 規則 | `routing-telemetry.jsonl`、`review-pack.md`（`### 路由遙測`）與 `summarize --json` 於同一快照下之 `event_count`、`task_count`、雙路由分佈、`breaker_recommend_count`、`downgrade_violations=0`、`executed_abort_all_false=true` 完全一致；新操作手冊完整存在 | 入口 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄端到端執行真實日常腳本鏈） |
| WFRT_S05_2 | 執行 `workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`tests/triage/run.sh` 與 `tests/breaker/run.sh` | 四項既有關卡全數回傳 exit 0，`SKILL.md`／`artifacts.md`／`roles.md` 未超限且既有純領域 AST 守門無回歸 | 正常 | 既有 | integration | fake（於本 repo 工作目錄執行真實品質守門與 L0 既有測試套件） |
