# 核准紀錄：反向止損閉環與空轉量化重播實驗 v1

- 版本：v1
- 規格路徑：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格 commit：ba405e12d10f8acd7b48d9f321f052c8c2160633
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准日期：2027-01-02
- 使用者原話：「核准 EBSH v1 驗收規格（commit ba405e1）」
- 核准範圍：新增 10、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 10、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | EBSH_S01_1 | AST 檢查純領域層零 I/O 匯入；驗證 4 輪滑動視窗內同非空 `error_signature` 失敗達 2 次（含 `A -> success -> A` 震盪，且 `consecutive_failures < 3`）及連續 2 輪相同非空 `diff_fingerprint`（含 `"EMPTY"` 與無實質變更重送）時轉 `open`；對照單輪純驗證通過、每輪 `diff_fingerprint` 改變之多輪收斂，以及 `cooldown_elapsed=true` 探測成功後視窗重置 | E1 目標 1（P0-1 斷路器空轉與震盪偵測） |
| 新增 | EBSH_S01_2 | 傳入 `<= 0`、布林或字串之非法 `spin_detection` 門檻至 `l0-circuit-breaker.py`；並以含 `error_signature`、`diff_fingerprint` 及新空轉原因前綴之資料呼叫 `l0-routing-telemetry.py`（`validate_breaker_input_keys`、`normalize_breaker_reason_codes` 與 `record-breaker` CLI） | Spike 發現 2（遙測 13 碼契約與跨倉相容） |
| 新增 | EBSH_S02_1 | 以 `should_trip=false`、`should_trip=true`（`executed_abort=false`）及 `--explicit-reason` 呼叫 `hard-stop.sh --run-dir <dir>`，並於停派生效後對該目錄執行 `hard-stop.sh --guard` 與 `slice-milestone.sh` | E1 目標 2（P0-3 外層硬停派與切片阻斷） |
| 新增 | EBSH_S02_2 | 以不存在之 `--run-dir`、指向 `/tmp` 或 `/private/tmp`、`..` 穿越、symlink 逃逸、損毀 JSON、缺少必填參數或 `executed_abort=true` 之斷路器 JSON 呼叫 `hard-stop.sh` | 紅線 R2／R4 路徑隔離與 2A 不變量保護 |
| 新增 | EBSH_S03_1 | 非 `--dry-run` 下不帶 `--enforce-3c-gate` 執行 `invoke-auditor.sh --mode milestone --milestone M1 --round 3 --confirm-round --confirm-scope <range>`：測試缺 `--user-authorized`、`review-pack` 含硬阻塞、前輪含第一層硬阻塞、非法 `--confirm-scope`，對照五項資格齊全以及顯式帶 `--no-enforce-3c-gate` | E1 目標 3（3C 確認輪閘門實戰預設開啟） |
| 新增 | EBSH_S03_2 | 測試 `--dry-run` 下不帶 `--enforce-3c-gate`（假 range `abc..def`）與顯式帶 `--enforce-3c-gate`（缺 `--user-authorized`），並測試單獨傳 `--no-enforce-3c-gate`（無 `--confirm-round`）及同時傳 `--enforce-3c-gate --no-enforce-3c-gate` | 呼叫鏈盤點既有已核准 BDD 四象限相容性 |
| 新增 | EBSH_S04_1 | 對含過期 `Updated-At` 之 `<dir>/progress.md` 執行兩輪相同錯誤或零有效 diff 之 `pre-audit.sh --run-dir <dir>`，檢查心跳、`breaker-history.json`、`routing-telemetry.jsonl`、`review-pack.md` 與 `hard-stop.json`，並接著嘗試第 3 輪 `pre-audit.sh --run-dir <dir>` 與 `invoke-auditor.sh`（指向該 `<dir>/review-pack.md`） | E1 目標 4 ＋ 規劃預審 D1 跨輪停派攔截 |
| 新增 | EBSH_S04_2 | 不帶 `--run-dir`（且不帶 `--telemetry-file`）執行 `pre-audit.sh`；另對不存在之 `--run-dir`、指向 `/tmp` 之 `--run-dir` 或含損毀 JSON 之 `<dir>/breaker-history.json` 執行 `pre-audit.sh --run-dir` | 既有 WFRT 向後相容與 fail-closed 保護 |
| 新增 | EBSH_S05_1 | 檢驗 `replay_corpus.json` 結構（正常收斂 `expected_should_trip=false` `>= 20` 組、應熔斷 `expected_should_trip=true` `>= 10` 組、含 `consecutive_failures < 3` 之震盪與怠惰重送序列、無預填 `actual_tripped`），動態呼叫 `l0-circuit-breaker.py` 產出判定後送 `metrics/runner.py` 並實跑外層停派與未授權 3C 攔截重播 | E1 目標 5（合併 main 之四項量化佐證門檻） |
| 新增 | EBSH_S05_2 | 執行 `workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`tests/breaker/run.sh`、`tests/telemetry/run.sh` 與 `tests/metrics/run.sh` | 既有品質門禁與子系統回歸保障 |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 初版規格建立 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| EBSH_S01_1 | f75bc4ef5a9c803a5b2e97cbf8bade89604a4a9b37b7e92405052a4df2d25b56 | 有效 | v1 |
| EBSH_S01_2 | 1366b54c6e9b1bdfdba1f2c8a23e914f3deef88de382f5dd51b9af14ee525538 | 有效 | v1 |
| EBSH_S02_1 | 6d78211725617a8324833626005374e314a67a7af78da88627993fda54c957e2 | 有效 | v1 |
| EBSH_S02_2 | 9528d21172a912a421591dd3dcdc2cdbd0a33c94d3f5bdfd7710bdd430ff75d6 | 有效 | v1 |
| EBSH_S03_1 | 4855814911e998d1bbb93577f445cfcb9c7a8f2b9df0570712b765986f2c6ca5 | 有效 | v1 |
| EBSH_S03_2 | 1f4c5ccbba6550722f16aeeb237bcf8102183c7b35aedd6f35311a886d522174 | 有效 | v1 |
| EBSH_S04_1 | 3cc836cc2347b07ed7fa6e5b30a0d02b4ac1c78111492cab0d3e96118135caff | 有效 | v1 |
| EBSH_S04_2 | c91381a232d721a2c7b1c50ef826971e7257b83f5d5434db79e9f46d3492e68e | 有效 | v1 |
| EBSH_S05_1 | 3973bd6e51ee5d105abf38d3c8bcab36777f1c6e3ae8f5c76aa33875c0aaada4 | 有效 | v1 |
| EBSH_S05_2 | a52bad85394b7876f94edd1ec74b0372aaf5f50d4e7bc4860f9a9b58fa172136 | 有效 | v1 |
| 區段：開頭 | bd636137b27adb5ced1e0893e32253bad3a589633eaadd6be69a132737be3e35 | 有效 | v1 |
| 區段：案例展開檢查清單 | 19e57ee8af24846384387038503ee8f06f254d1d2e6c2f398a5edb374e06ae23 | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
