# 核准紀錄：workflow 動態模型分流與連敗熔斷遙測串接（WFRT） v1

- 版本：v1
- 規格路徑：docs/acceptance/routing-telemetry.md
- 規格 commit：48b808f700ffa573b51238d1731de49eeff36940
- 規格雜湊：cf73e82bd600398a497ee7068b1a6372a9adb6d7
- 核准日期：2026-12-30
- 使用者原話：「核准 v1 規格（workflow commit 48b808f、ai-agent-loop commit 9479ac8）：同意 workflow/docs/acceptance/routing-telemetry.md 全部 5 個情境與 10 筆案例，及 ai-agent-loop/docs/acceptance/routing-telemetry.md 全部 3 個情境與 6 筆案例，無人工例外。」
- 核准範圍：新增 10、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 10、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | WFRT_S01_1 | AST 檢查純領域層零 I/O 匯入；輸入合規 `triage`、`breaker`（`executed_abort=false`）與 `outcome` 事件（含同 `task_id` 多次事件）呼叫 `validate_event` 與 `summarize_events`  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S01_2 | 輸入全等級降級組合（`mcts->standard`、`mcts->fast`、`standard->fast`）、`executed_abort=true`、非白名單鍵（`prompt`/`code`/`diff`/`path`/`token`/`secret`）、含本機路徑樣式（`/Users/`、`/home/`）之字串值、非法 `task_id`/`result`，以及合法 0 筆空清單  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S02_1 | 經 `l0-state-gate.py telemetry` 執行 `record-triage`（含帶 `force_route` 升級之輸入）、`record-breaker`（涵蓋 `closed` exit 0 與 `should_trip=true` exit 1）、`record-outcome`、`validate` 與 `summarize --json`  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S02_2 | 以 `..` 穿越、`/tmp`、`/private/tmp`、檔案 symlink、父目錄 symlink、單行超過 8 KiB、單檔超過 1 MiB、降級 `--adopted-route` 與非白名單鍵呼叫寫入與查詢命令  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S03_1 | 執行 `init-run.sh --triage-input <json> [--adopted-route <r>] <run-dir> <topic>`，並對照傳入非法降級 `--adopted-route` 或格式錯誤 JSON  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S03_2 | 不帶新旗標執行 `init-run.sh <run-dir> <topic>`（與 `--with-domain-review`）  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S04_1 | 以 `pre-audit.sh` 測試三種合法情境：(1) 未傳遙測旗標；(2) 傳 `--telemetry-file` 但檔不存在；(3) 傳 `--telemetry-file`＋`--telemetry-allowed-root`＋`--breaker-input`（含 `should_trip=true`）＋`--task-id`＋`--record-outcome`  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S04_2 | 明確指定 `--telemetry-file` 為毀損 JSONL、越界路徑、含降級紀錄或 `executed_abort=true` 之檔案；並回歸執行 `pre-audit.sh --fixture-only`  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S05_1 | 以單次真實任務流程執行 `init-run.sh` → `pre-audit.sh`（帶 `--breaker-input` 與 `--record-outcome`）→ `l0-state-gate.py telemetry summarize --json`，並確認 `teamwork-workflow/skill/docs/routing-telemetry.md` 存在且說明責任、時點與 `task_id` 規則  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | WFRT_S05_2 | 執行 `workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`tests/triage/run.sh` 與 `tests/breaker/run.sh`  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 區段新增 | 區段：開頭 | 不影響案例指紋  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 區段新增 | 區段：索取清單 | 不影響案例指紋  | 核定 request.md／milestones.md（Plan Audit R2 通過） |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| WFRT_S01_1 | 3c9fbaaab6920f8644bdb4ba1edf08b666dc4e670259c350bf86a9fdbcf57064 | 有效 | v1 |
| WFRT_S01_2 | 8d02261f7405821af7c4cffb588c8a169ea16f9b6159ecbf6e0055a06fb5d7bf | 有效 | v1 |
| WFRT_S02_1 | 90bb2e3e1f3d66f616ef73680cda4ef79c6e9bc1a674d71ba26a92339b137aaa | 有效 | v1 |
| WFRT_S02_2 | 29ed6bf14f6f127a140d955489c0941d7460d0a94b2bdb43b36e5adddb6067ad | 有效 | v1 |
| WFRT_S03_1 | 2bb1976e3b3175720b21908f840db1ccbbb6a6c5bf9f6f79a97a334bc6b46f06 | 有效 | v1 |
| WFRT_S03_2 | f87557288bd18f0402e3a120c05722878848466c72f02a73a008a749b08e5c2a | 有效 | v1 |
| WFRT_S04_1 | 430b01cf3a21ce7262176c978933b637665145711bef16be04068a55a5f0462b | 有效 | v1 |
| WFRT_S04_2 | 723dd2e000db3123717064a18bbd135924eb85f1cdaeb6b5ea6727ae69126f86 | 有效 | v1 |
| WFRT_S05_1 | 8d4e8373c49fc3b4777065711685540e89aa6703d22bde59460082d91847d19d | 有效 | v1 |
| WFRT_S05_2 | e7a0e0a0ef0cd03127d4dbf6f1b795d569995de154fc41066447c7967836b54c | 有效 | v1 |
| 區段：開頭 | a0d3bfb0765551a8459952f65c38f49ecf1cca6407029cfd573b47879e8ec7eb | 有效 | v1 |
| 區段：案例展開檢查清單 | d7973a3736ad503b617f7ffa7731a33d90af5a6fd4c5c5cea843d56174fe9f1e | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
