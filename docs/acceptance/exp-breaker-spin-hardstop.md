# 驗收規格：反向止損閉環與空轉量化重播實驗（EBSH）

- 主題：為 L0 斷路器新增同錯簽章震盪與零有效 diff 空轉偵測、外層硬停派閘門（`hard-stop.sh`）、實戰預設開啟 3C 確認輪閘門與 `pre-audit.sh --run-dir` 自動心跳／記帳，並以 30 組以上軌跡動態重播驗證四項量化指標
- ID 前綴：EBSH

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | EBSH_S01_1、EBSH_S02_1、EBSH_S04_1、EBSH_S05_1、EBSH_S05_2 |
| 輸入邊界值 | 適用 | EBSH_S01_1（單輪純驗證空 diff 不誤報、4 輪滑動視窗邊界、冷卻探測後重置）、EBSH_S03_2（`--dry-run` 與顯式旗標四象限邊界）、EBSH_S04_2（未帶 `--run-dir` 向後相容） |
| 無效輸入 | 適用 | EBSH_S01_2（非正整數空轉門檻、未註冊鍵、`executed_abort=true`）、EBSH_S02_2（損毀 JSON、`executed_abort=true`）、EBSH_S03_2（互斥 3C 旗標）、EBSH_S04_2（損毀 `breaker-history.json`） |
| 權限不足 | 適用 | EBSH_S02_2（`--run-dir` 越界、`/tmp`、`..` 與 symlink 逃逸阻擋）、EBSH_S03_1（實戰未帶 `--user-authorized` 預設攔截 3C 確認輪） |
| 外部相依失敗 | 適用 | EBSH_S04_2（明確傳入不存在或損毀之 `--run-dir` fail-closed exit 2；未傳時維持 `unavailable` exit 0） |
| 重複或併發操作 | 適用 | EBSH_S02_1 與 EBSH_S04_1（同一任務跨輪累積 `breaker-history.json` 與 `routing-telemetry.jsonl`；停派觸發後重複呼叫 `slice-milestone.sh`、`pre-audit.sh --run-dir` 或 `invoke-auditor.sh` 皆確定阻斷且原斷路器檔位元組零變動） |
| 狀態轉換 | 適用 | EBSH_S01_1（`closed` → 同錯震盪或零有效 diff 轉 `open` → `cooldown_elapsed` 轉 `half-open` → 成功探測回 `closed` 並清空視窗） |
| 真實入口路徑 | 適用 | EBSH_S02_1、EBSH_S03_1、EBSH_S04_1、EBSH_S05_1 以子程序端到端呼叫 `l0-circuit-breaker.py`、`hard-stop.sh`、`slice-milestone.sh`、`invoke-auditor.sh`、`pre-audit.sh` 與 `metrics/runner.py` |

## 人工例外申請

無。

## 索取清單

無。

## EBSH_S01 斷路器純領域空轉偵測與遙測白名單對映

```gherkin
Scenario: 純領域層零 I/O 偵測同錯簽章震盪與零有效 diff 空轉並維持 2A 與遙測 13 碼相容
  Given l0-circuit-breaker.py 純領域層與 thresholds.json 頂層 spin_detection 設定（預設視窗 4、同錯門檻 2、無進展門檻 2）
  When 輸入同錯震盪序列、連續無有效 diff 序列、正常多輪收斂序列、冷卻恢復序列與非法設定，並經 l0-routing-telemetry.py 正規化原因碼
  Then 空轉序列觸發 open（should_trip=true 且 executed_abort=false），單輪純驗證與有進展序列不誤報，且遙測維持精確 13 碼白名單相容
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| EBSH_S01_1 | AST 檢查純領域層零 I/O 匯入；驗證 4 輪滑動視窗內同非空 `error_signature` 失敗達 2 次（含 `A -> success -> A` 震盪，且 `consecutive_failures < 3`）及連續 2 輪相同非空 `diff_fingerprint`（含 `"EMPTY"` 與無實質變更重送）時轉 `open`；對照單輪純驗證通過、每輪 `diff_fingerprint` 改變之多輪收斂，以及 `cooldown_elapsed=true` 探測成功後視窗重置 | 空轉案例回傳 `state="open"`、`should_trip=true`、`executed_abort=false`，`reasons` 含 `same_error_signature_repeat:2>=2` 或 `no_progress_rounds:2>=2`；單輪純驗證與多輪有進展收斂回傳 `should_trip=false`；冷卻探測成功後視窗清空不誤觸發；`--batch` 正確計算 `spin_detection_recall` 與 `wasted_round_reduction` | 正常 | 新增 | unit | fake（記憶體建構事件序列並以 Python `ast` 掃描純領域區段） |
| EBSH_S01_2 | 傳入 `<= 0`、布林或字串之非法 `spin_detection` 門檻至 `l0-circuit-breaker.py`；並以含 `error_signature`、`diff_fingerprint` 及新空轉原因前綴之資料呼叫 `l0-routing-telemetry.py`（`validate_breaker_input_keys`、`normalize_breaker_reason_codes` 與 `record-breaker` CLI） | 非法門檻拋出 `BreakerFormatError`（CLI exit 2）；遙測允許 `error_signature` 與 `diff_fingerprint` 輸入鍵，將 `same_error_signature_repeat` 與 `no_progress_rounds` 正規化對映至 `consecutive_failures_threshold_reached`，`VALID_BREAKER_REASON_CODES` 維持精確 13 碼，未註冊鍵或 `executed_abort=true` 一律回 exit 2 | 錯誤 | 新增 | integration | fake（記憶體與 `./.scratch/` 隔離目錄建構正反輸入呼叫領域函式與 CLI） |

## EBSH_S02 外層確定性硬停派與派工入口阻斷

```gherkin
Scenario: hard-stop.sh 承接 should_trip=true 寫入停派證據並阻斷後續派工且不回寫 executed_abort
  Given 隔離 run-dir 與斷路器輸出 JSON（should_trip=true 或 false，executed_abort=false）
  When 執行 hard-stop.sh（--from-breaker、--explicit-reason、--guard）以及後續 slice-milestone.sh
  Then 觸發時寫入 hard-stop.json 並回 exit 1 且原斷路器檔零變動；停派生效後 slice-milestone.sh 與 --guard 皆以 exit 1 拒絕派工；越界或竄改輸入回 exit 2
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| EBSH_S02_1 | 以 `should_trip=false`、`should_trip=true`（`executed_abort=false`）及 `--explicit-reason` 呼叫 `hard-stop.sh --run-dir <dir>`，並於停派生效後對該目錄執行 `hard-stop.sh --guard` 與 `slice-milestone.sh` | `should_trip=false` 回 exit 0 且不產生 `hard-stop.json`；`should_trip=true` 與 `--explicit-reason` 寫入合規 `<dir>/hard-stop.json`（`schema="hard-stop/1"`、`breaker_executed_abort=false`）並回 exit 1，輸入斷路器 JSON SHA-256 零變動；停派後 `--guard` 與 `slice-milestone.sh` 皆回 exit 1 且不產出新切片檔 | 正常 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄以子程序執行 `hard-stop.sh` 與 `slice-milestone.sh`） |
| EBSH_S02_2 | 以不存在之 `--run-dir`、指向 `/tmp` 或 `/private/tmp`、`..` 穿越、symlink 逃逸、損毀 JSON、缺少必填參數或 `executed_abort=true` 之斷路器 JSON 呼叫 `hard-stop.sh` | 全部違規呼叫皆 fail-closed 回傳 exit 2，且不在目標內外遺留任何 `hard-stop.json` 或暫存檔 | 權限 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄建構 symlink、越界路徑與違規 JSON 呼叫 CLI） |

## EBSH_S03 invoke-auditor.sh 實戰預設開啟 3C 確認輪閘門

```gherkin
Scenario: invoke-auditor.sh 於非 dry-run 實戰預設強制 confirm-gate 並保留 dry-run 與顯式旗標四象限契約
  Given 合成 git 工作區、review-pack.md、前輪審計報告與 mock 唯讀審計 CLI
  When 分別於實戰模式（非 --dry-run）與 --dry-run 模式搭配預設、--enforce-3c-gate 或 --no-enforce-3c-gate 執行 --confirm-round
  Then 實戰預設未滿足五項資格必回 exit 1 且零下游派發；滿足五項資格或顯式 --no-enforce-3c-gate 回 exit 0；--dry-run 與互斥參數行為精確符合四象限契約
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| EBSH_S03_1 | 非 `--dry-run` 下不帶 `--enforce-3c-gate` 執行 `invoke-auditor.sh --mode milestone --milestone M1 --round 3 --confirm-round --confirm-scope <range>`：測試缺 `--user-authorized`、`review-pack` 含硬阻塞、前輪含第一層硬阻塞、非法 `--confirm-scope`，對照五項資格齊全以及顯式帶 `--no-enforce-3c-gate` | 四種未達資格情境於預設狀態下皆被 `confirm-gate` 攔截回傳 exit 1 且 mock CLI 呼叫次數為 0；五項資格齊全時預設通過回傳 exit 0；顯式帶 `--no-enforce-3c-gate` 時允許假 range prompt 組裝測試通過回傳 exit 0 | 權限 | 新增 | integration | fake（於 `./.scratch/` 建立合成 git repo、產物與計數 mock CLI 執行真實 `invoke-auditor.sh`） |
| EBSH_S03_2 | 測試 `--dry-run` 下不帶 `--enforce-3c-gate`（假 range `abc..def`）與顯式帶 `--enforce-3c-gate`（缺 `--user-authorized`），並測試單獨傳 `--no-enforce-3c-gate`（無 `--confirm-round`）及同時傳 `--enforce-3c-gate --no-enforce-3c-gate` | `--dry-run` 不帶 `--enforce-3c-gate` 回 exit 0；`--dry-run --enforce-3c-gate` 缺授權回 exit 1；單獨傳 `--no-enforce-3c-gate` 或兩互斥旗標並存皆回 exit 1 並輸出錯誤訊息 | 邊界 | 新增 | integration | fake（於 `./.scratch/` 建立合成輸入呼叫 `invoke-auditor.sh`） |

## EBSH_S04 pre-audit.sh --run-dir 自動心跳、記帳與跨輪停派閉環

```gherkin
Scenario: pre-audit.sh 提供 --run-dir 時自動更新心跳、累積熔斷歷史與遙測並於觸發後阻斷下一輪重送
  Given 合成 git 專案、milestones.md 與含 progress.md 之隔離 run-dir
  When 連續多輪執行 pre-audit.sh --run-dir <dir> 直至觸發空轉熔斷，隨後嘗試再次執行 pre-audit.sh --run-dir 或 invoke-auditor.sh
  Then 每輪更新 progress.md Updated-At、breaker-history.json 與 routing-telemetry.jsonl；觸發輪產出 review-pack.md 與 hard-stop.json，且下一輪 pre-audit.sh 與 invoke-auditor.sh 皆被硬停派以 exit 1 阻斷
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| EBSH_S04_1 | 對含過期 `Updated-At` 之 `<dir>/progress.md` 執行兩輪相同錯誤或零有效 diff 之 `pre-audit.sh --run-dir <dir>`，檢查心跳、`breaker-history.json`、`routing-telemetry.jsonl`、`review-pack.md` 與 `hard-stop.json`，並接著嘗試第 3 輪 `pre-audit.sh --run-dir <dir>` 與 `invoke-auditor.sh`（指向該 `<dir>/review-pack.md`） | `progress.md` `Updated-At` 更新並通過 `check-stale.sh`（exit 0）；第 2 輪觸發空轉熔斷落盤 `routing-telemetry.jsonl`（`should_trip=true, executed_abort=false`）、合規 `review-pack.md` 與 `<dir>/hard-stop.json`；隨後第 3 輪 `pre-audit.sh --run-dir <dir>` 與對該 run-dir 之 `invoke-auditor.sh` 皆在入口被硬停派攔截回傳 exit 1 | 入口 | 新增 | integration | fake（於 `./.scratch/` 建立合成 git repo 與隔離 run-dir 端到端呼叫真實腳本鏈） |
| EBSH_S04_2 | 不帶 `--run-dir`（且不帶 `--telemetry-file`）執行 `pre-audit.sh`；另對不存在之 `--run-dir`、指向 `/tmp` 之 `--run-dir` 或含損毀 JSON 之 `<dir>/breaker-history.json` 執行 `pre-audit.sh --run-dir` | 不帶 `--run-dir` 時 exit 0、審查包 `### 路由遙測` 輸出 `- state: unavailable` 且不產生歷史或停派檔；三種違規 `--run-dir` 皆 fail-closed 回傳 exit 2 | 錯誤 | 新增 | integration | fake（於 `./.scratch/` 建立正常與毀損目錄呼叫 `pre-audit.sh`） |

## EBSH_S05 30 組以上軌跡動態重播實驗與品質守門回歸

```gherkin
Scenario: 以 30 組以上未預填結果之標註軌跡動態執行斷路器、metrics/runner.py 與外層停派重播驗證四項量化門檻
  Given tests/fixtures/exp_breaker_spin/replay_corpus.json（正常收斂 >= 20 組、應熔斷空轉 >= 10 組，禁預填 actual_tripped）
  When 動態執行 l0-circuit-breaker.py、metrics/runner.py --metric circuit_breaker_false_positive_rate 與外層停派／3C 攔截重播，並跑全套品質守門
  Then 四項量化指標全數達標且產出結構化實驗報告，所有品質與子系統回歸守門皆回 exit 0
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| EBSH_S05_1 | 檢驗 `replay_corpus.json` 結構（正常收斂 `expected_should_trip=false` `>= 20` 組、應熔斷 `expected_should_trip=true` `>= 10` 組、含 `consecutive_failures < 3` 之震盪與怠惰重送序列、無預填 `actual_tripped`），動態呼叫 `l0-circuit-breaker.py` 產出判定後送 `metrics/runner.py` 並實跑外層停派與未授權 3C 攔截重播 | `metrics/runner.py` 實測 `circuit_breaker_false_positive_rate <= 0.05`（exit 0）；`l0-circuit-breaker.py --batch` 與重播實測 `spin_detection_recall >= 0.95`、`wasted_round_reduction >= 0.40`、`unattended_bypass_rate == 0.0`（分母 `>= 4`），並於 `.scratch/` 輸出含各項分子分母明細之結構化 JSON 報告 | 正常 | 新增 | integration | fake（讀取 repo 內標註軌跡語料並於 `./.scratch/` 動態執行真實 CLI 鏈計算指標） |
| EBSH_S05_2 | 執行 `workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`tests/breaker/run.sh`、`tests/telemetry/run.sh` 與 `tests/metrics/run.sh` | 五項品質與子系統回歸守門全數回傳 exit 0，核心規範文件未超大小上限、無宿主品牌詞洩漏且純領域 AST 守門無回歸 | 正常 | 既有 | integration | fake（於工作區目錄執行真實品質守門與既有子系統測試套件） |
