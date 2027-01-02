# L0 Circuit Breaker Specification (2A Recommend-Only)

本文件定義 `teamwork-workflow` 實作微循環熔斷器（`l0-circuit-breaker.py`）之確定性 L0 閘門規格。本規格採**宿主中立**設計，不依賴特定執行宿主或模型品牌，純以 Python 3.9+ 標準函式庫實作，並區分純函式 Domain 狀態機與 CLI I/O 外層。

## 1. 狀態機與轉移規則（`closed -> open -> half-open`）

熔斷器核心狀態機包含三種狀態：

1. **`closed`（正常閉合）**
   - 連續失敗計數器 `consecutive_failures` 初始為 `0`。
   - 收到成功事件（`outcome = "success"`）且無範圍越界時，**重置** `consecutive_failures = 0`，維持 `closed`。
   - 收到失敗事件（`outcome = "failure"`）時，`consecutive_failures += 1`。
   - 觸發條件（滿足任一即刻轉移至 `open`）：
     - `consecutive_failures >= threshold`（預設門檻 `3`，讀取自 `teamwork-workflow/skill/config/thresholds.json` 之 `circuit_breaker_consecutive_failures`，可由 `--thresholds` 覆寫為正整數 `>= 1`）。
     - 偵測到同錯簽章震盪或連續零有效變更空轉（見第 2 節）。
     - 偵測到任一範圍越界或路徑逃逸（見第 3 節）。

2. **`open`（熔斷開啟）**
   - `should_trip = true`，閘門回傳 exit `1`。
   - 若尚未經過冷卻探測旗標（`cooldown_elapsed = false`），即使收到單純成功事件仍維持 `open`，防止未經探測即解除熔斷。
   - 當 `cooldown_elapsed = true` 時，允許轉移至 `half-open` 進行單次探測。

3. **`half-open`（半開探測）**
   - 若探測事件成功（`outcome = "success"`）且無範圍越界：`consecutive_failures = 0`，清空同錯簽章視窗與無進展連續計數，恢復為 `closed`（`should_trip = false`）。
   - 若探測事件失敗（`outcome = "failure"`）或發生範圍越界：立即重新轉移回 `open`（`should_trip = true`），並將建議動作升級為 `escalate_mcts`。

## 2. 同錯簽章震盪與零有效 diff 空轉偵測

為攔截未達連續失敗門檻（`consecutive_failures < 3`）之震盪或原地踏步微循環，純領域層提供 `SpinConfig` 與 `detect_spin()`，設定來源為 `thresholds.json` 頂層 `spin_detection`（三項門檻皆須為正整數 `>= 1`，非法型別或 `<= 0` 一律拋出 `BreakerFormatError` 並回傳 CLI exit `2`）：

1. **同錯簽章滑動視窗震盪（`error_signature`）**：
   - 每個事件可帶選填字串 `error_signature`（空字串或 `null` 視為無簽章）。
   - 在最近 `same_error_window_size`（預設 `4`）筆事件視窗內，若同一非空 `error_signature` 於 `outcome == "failure"` 事件累積出現次數 `n >= same_error_repeat_threshold`（預設 `2`，涵蓋 `A -> A` 與 `A -> success -> A` 震盪），觸發 `open`（`should_trip = true`、`executed_abort = false`），`reasons` 加入 `same_error_signature_repeat:<n>>=<threshold>`。
2. **連續無進展 diff 空轉（`diff_fingerprint`）**：
   - 每個事件可帶選填字串 `diff_fingerprint`（無有效變更時外層固定送出 `"EMPTY"`；空字串或 `null` 視為未提供並重置連續計數）。
   - 若連續 `k >= no_progress_rounds_threshold`（預設 `2`）輪出現相同非空 `diff_fingerprint`（含連續兩輪 `"EMPTY"` 或重複提交相同無效變更），觸發 `open`（`should_trip = true`、`executed_abort = false`），`reasons` 加入 `no_progress_rounds:<k>>=<threshold>`；單輪純驗證通過僅 1 輪不誤報。
3. **冷卻恢復重置與遙測相容**：
   - 未經成功冷卻探測解除前，已觸發之空轉原因（`active_spin_reasons`）於後續 `open` 或探測失敗事件之 `reasons` 中持續保留；當 `cooldown_elapsed = true` 探測成功並恢復為 `closed` 時，同步清空 `active_spin_reasons`、`error_signature` 滑動視窗與連續 `diff_fingerprint` 計數。
   - `l0-routing-telemetry.py` 允許頂層與事件層選填 `error_signature` 及 `diff_fingerprint`，並將 `same_error_signature_repeat` 與 `no_progress_rounds` 前綴正規化對映至 `consecutive_failures_threshold_reached`，維持 13 碼封閉白名單不變。
4. **批次量化指標**：`--batch`（`evaluate_batch_payload`）之 `expected_should_trip` 比對序列**最終狀態** `decision.should_trip`：若序列中途曾觸發熔斷但隨後經 `cooldown_elapsed=true` 成功探測恢復 `closed`（最終 `decision.should_trip == false`），在批次語料中應標註 `expected_should_trip: false`。具備 `expected_should_trip` 標註且含正例時，同步輸出 `spin_detection_recall` 與 `wasted_round_reduction`，兩者僅統計標註 `expected_should_trip: true` 之未解除應熔斷序列，並依首次觸發 1-based 輪次 `first_trip_round` 相對總事件數 `len(events)` 計算節省比例。

## 3. 範圍越界判定與路徑正規化（防 `..` 繞過）

所有變更路徑（`changed_files`）與允許範圍（`allowed_files`）進入判定前，皆須經過純函式路徑正規化：

1. **前置阻擋與字面保留**：拒絕空字串、純空白、含 NUL 位元組（`\x00`）、絕對路徑（`/` 開頭或磁碟機前綴如 `C:`），先將反斜線 `\` 統一轉換為 `/` 再正規化（防止 `..\` 繞過），並保留路徑前後空白字元作為實際檔名字面（不進行 `.strip()`），防止 `' tests/breaker/a.py'` 誤匹配 `tests/breaker/**`。
2. **正規化與逃逸偵測**：以 `posixpath.normpath` 摺疊 `.`、`//` 與 `..`；若結果為 `.`、`..` 或以 `../` 開頭（逃逸工作區根目錄），一律判定為 `path_traversal_escape` 違規並觸發熔斷。
3. **區段邊界比對**：`allowed_files` 支援精確路徑、目錄前綴（`dir/`）與 glob（`*` 僅匹配單層區段、`/**` 匹配子目錄樹），防止 `tests/breaker` 誤匹配 `tests/breaker_evil/x.py` 等前綴碰撞。
4. 若 `allowed_files` 為明確陣列（含空陣列 `[]`），任一正規化後路徑未命中允許清單即判定為 `scope_out_of_bounds`。

## 4. 2A 建議動作與非自動中止不變量

依據 2A 決策原則，L0 熔斷器**僅輸出確定性建議動作，絕不自動執行中止或回滾**：

- **`executed_abort` 恆為 `false`**：任何模式與狀態下均不得為 `true`。
- **建議動作枚舉（`recommended_action`）**：
  - `continue`：未觸發（`closed` 或等待探測之 `half-open`），回傳 exit `0`。
  - `abort_replan`：一般連續失敗達門檻首次觸發，建議上層協調者中止當前微循環並重新規劃，回傳 exit `1`。
  - `escalate_mcts`：發生以下高風險狀況時升級建議，回傳 exit `1`：
    1. 範圍越界或 `..` 路徑逃逸；
    2. `half-open` 探測再次失敗；
    3. 重複觸發（`previous_trips >= 1`）或連續失敗達預設門檻兩倍（`>= 2 * threshold`）或輸入標記 `escalate_hint = true`。

## 5. 負向約束軌跡（`.scratch/` 隔離）

- 熔斷觸發（`should_trip = true`）時，將負向約束軌跡 JSON 寫入工作區之 `.scratch/` 目錄內（未指定 `--trace-out` 時預設寫至 `.scratch/circuit-breaker/trace-<sequence_id>.json`）。
- **路徑強制隔離**：`--trace-out` 僅允許指向工作區 `.scratch/` 之下的檔案；凡指向 `/tmp`、`/private/tmp`、工作區外、`..` 逃逸、符號連結逃逸，或 `.scratch/` 以外之路徑，一律於執行 I/O 前拒絕並回傳 exit `2`。

## 6. CLI 介面、JSON 輸出與退出碼契約

指令格式：`l0-circuit-breaker.py (--input <json> | --batch <fixture.json>) [--trace-out <path>] [--thresholds <path>]`

- `stdout` 固定輸出單行 JSON：
  - 觸發（exit `1`）：`{"gate": "l0-circuit-breaker", "ok": false, "state": "open", "should_trip": true, "recommended_action": "abort_replan|escalate_mcts", "executed_abort": false, "reasons": [...], "trace_path": ".scratch/..."}`
  - 未觸發（exit `0`）：`{"gate": "l0-circuit-breaker", "ok": true, "state": "closed", "should_trip": false, "recommended_action": "continue", "executed_abort": false, "reasons": [], "trace_path": null}`
- 退出碼：
  - `0`：未觸發（或 `--batch` 誤殺率 `<= 0.05` 且無漏判）。
  - `1`：觸發熔斷、`--batch` 誤殺率超標、漏判，或空樣本／缺少觀測資料／零負例 fail-closed。
  - `2`：CLI 參數錯誤、檔案缺失、JSON 損毀、結構不合法或 `--trace-out` 越界逃逸 `.scratch/`。
