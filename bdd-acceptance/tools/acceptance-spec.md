# 驗收規格：ac-trace（bdd-acceptance 核對腳本）

- 主題：`ac_trace.py` 與 `junit_runner.py` 的行為
- ID 前綴：ACT
- 依據：`bdd-acceptance/bdd-acceptance-design.md` v4（6.3–6.7、第 7 節）
- 核准狀態：不寫在本檔，見核准紀錄 `workflow-records` 分支 `bdd-acceptance/acceptance-approval-v<N>.md`

## 共同約定

- 所有案例的自動化手段都是以 `subprocess` 從命令列呼叫被測腳本（真實入口路徑），被測腳本路徑一律相對於測試檔自己所在的目錄解析。
- 資料計畫全部為 `fake`：每個測試在 `<repo>/.scratch/ac-tests/` 下自建 fixture git repo，用 `tools/tests/fixtures/fake_runner.py` 依情境檔產生 JUnit；不需要任何外部資料，沒有索取清單。
- 行為狀態全部為「新增」：腳本目前不存在，每個案例都要有紅燈證據。
- 「失敗」指結束碼 1，報告第一個結論行為 `結論：不通過`；「成功」指結束碼 0、`結論：通過`。使用錯誤（缺參數、檔案不存在）為結束碼 2。

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | S01、S02、S05、S07 |
| 輸入邊界值 | 適用 | S03（修改時間 1 秒／3 秒）、S05（ID 邊界） |
| 無效輸入 | 適用 | S03（JUnit 缺少、損壞、重複）、S11 |
| 權限不足 | 不適用 | 腳本只讀寫工作目錄與指定的報告路徑，沒有權限模型；檔案寫入失敗屬於一般錯誤 |
| 外部相依失敗 | 適用 | S03（測試指令未產生結果）、S05_7（測試指令結束碼非 0） |
| 重複或併發操作 | 適用 | S03_1（每次新建執行目錄，不沿用前次）、S03_4（同一測試重複出現） |
| 狀態轉換 | 適用 | S04（執行中 HEAD 改變）、S08、S09（核准版本變更、撤銷例外） |
| 真實入口路徑 | 適用 | 全部案例經 CLI 呼叫；S05_1 為完整驗收端到端 |

## 人工例外申請

無。

## 索取清單

無。

## ACT_S01 junit_runner 產生 JUnit

```gherkin
Scenario: 以標準函式庫執行 unittest 並輸出 JUnit XML
  Given 一個含通過、失敗、錯誤、skip 測試的 unittest 目錄
  When 執行 junit_runner.py --out <目錄> <測試目錄>
  Then <目錄> 內產生一個 JUnit XML，逐測試記錄結果
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S01_1 | 混合結果的測試目錄 | XML 每個 testcase 的 `classname` 為「模組.類別」、`name` 為方法名；失敗為 `failure`、錯誤為 `error`、skip 為 `skipped` 且保留 skip 訊息 | 正常 | 新增 | integration | fake（fixtures 內的範例 unittest 模組） |
| ACT_S01_2 | 結束碼 | 有任一 failure 或 error 時結束碼非 0；全部通過或 skip 時為 0 | 錯誤 | 新增 | integration | fake（同上） |

## ACT_S02 ID 對照檢查（--coverage-only）

```gherkin
Scenario: 不執行測試，只核對規格、測試清單與原始碼
  Given 規格、核准紀錄、測試清單與測試原始碼
  When 執行 ac_trace.py --coverage-only
  Then 報告標題為「ID 對照檢查（非驗收）」，並依對照結果決定結束碼
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S02_1 | 全部對得上 | 成功；報告標題為 `# ID 對照檢查（非驗收）`，並註明只是原始碼層級對照 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S02_2 | 非人工案例在測試清單中沒有任何一列 | 失敗；報告列出該案例 ID 為缺少測試 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S02_3 | 測試清單的原始檔不存在，或檔案中找不到該測試名稱 | 失敗；報告列出該列 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S02_4 | 規格在核准後被修改（雜湊與核准紀錄不符） | 失敗；報告寫出兩個雜湊 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S02_5 | 測試清單出現規格裡沒有的案例 ID | 失敗；該 ID 標「孤兒 ID」 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S02_6 | 唯讀使用：沒給 `--report` | 只輸出到 stdout；工作目錄（含 `.scratch/`）沒有新增任何檔案 | 邊界 | 新增 | integration | fake（fixture repo） |

## ACT_S03 本次執行的結果來源

```gherkin
Scenario: 結果只來自腳本本次新建的執行目錄
  Given 一個已 commit 且乾淨的 fixture repo
  When 執行 ac_trace.py --run 或 --red，--cmd 含 {junit_dir}
  Then 腳本新建空的 .scratch/ac-runs/<時間戳>-<隨機碼>/，只從這裡讀取 JUnit
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S03_1 | 執行目錄的建立 | `{junit_dir}` 被替換成新建目錄，測試指令看得到環境變數 `AC_RUN_DIR` 指向同一目錄；連續執行兩次得到不同目錄；`.scratch/` 未被 ignore 時腳本把它加進 `.git/info/exclude` | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S03_2 | 測試指令沒有產生 JUnit 檔 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S03_3 | JUnit 檔無法解析 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S03_4 | 同一個 `classname::name` 在結果中出現兩次 | 失敗；報告列出重複的測試識別 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S03_5 | JUnit 檔修改時間早於執行開始 | 早 1 秒：採用；早 3 秒（例如複製進來的舊檔）：拒絕採用並判定失敗 | 邊界 | 新增 | integration | fake（fixture repo） |

## ACT_S04 受測內容必須等於指定 commit

```gherkin
Scenario: 執行前後 HEAD 不變、工作目錄乾淨
  Given 一個 fixture repo
  When 執行 ac_trace.py --run 或 --red
  Then 任一檢查不符時，報告標「非正式證據」並失敗
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S04_1 | 執行前工作目錄有未 commit 的修改或未追蹤檔 | 失敗；報告含 `非正式證據` | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S04_2 | 測試指令執行中建立新 commit，或在工作目錄留下檔案 | 失敗；報告含 `非正式證據` | 狀態轉換 | 新增 | integration | fake（fixture repo） |
| ACT_S04_3 | 報告的執行資訊 | 報告記錄指令、開始與結束時間、`HEAD` SHA、規格路徑與雜湊、核准紀錄版本、Python 版本、作業系統、`ac_trace.py` 的路徑與內容雜湊、它是否位於受測工作目錄之外 | 正常 | 新增 | integration | fake（fixture repo） |

## ACT_S05 完整驗收的逐筆核對（--run）

```gherkin
Scenario: 以測試清單為準，逐筆核對本次 JUnit 結果
  Given 規格、核准紀錄、測試清單、紅燈證據都有效
  When 執行 ac_trace.py --run
  Then 只有每個必驗案例在本次執行都通過時才成功，所有缺口集中列在報告
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S05_1 | 全部案例通過、紅燈證據有效 | 成功；報告標題 `# 完整驗收（--run）`，依序含結論與執行資訊、未通過案例、核准例外、逐案例證據表、保證範圍說明 | 入口 | 新增 | integration | fake（fixture repo） |
| ACT_S05_2 | 全部案例都被 skip | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S05_3 | 必驗案例的測試沒有出現在結果中 | 失敗；標「未執行」 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S05_4 | 同一案例登記 A、B 兩個測試，只有 A 出現在結果 | 失敗；B 標「未執行」 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S05_5 | 結果中有名稱含案例 ID、但未登記在測試清單的測試 | 失敗；標「未登記」 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S05_6 | 案例 ID 比對邊界 | `INV_S03_1` 不配對 `INV_S03_12`；`XINV_S03_1` 不配對；`testINV_S03_1`、`TestINV_S03_1`、`INV_S03_1RejectsOverdue` 會配對 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S05_7 | 測試全部通過，但測試指令結束碼非 0 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S05_8 | skip 的原因 | 訊息以 `AC-MISSING:` 開頭的 skip 在報告列出缺少的內容；沒有寫原因的 skip 標「原因未說明」；兩者都讓必驗案例未通過 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S05_9 | 規格在核准後被修改 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S05_10 | 測試清單有孤兒 ID | 失敗；標「孤兒 ID」 | 錯誤 | 新增 | integration | fake（fixture repo） |

## ACT_S06 實際資料來源

```gherkin
Scenario: 依測試執行時宣告的 data-sources.jsonl 呈現實際資料模式
  Given 測試在 $AC_RUN_DIR/data-sources.jsonl 寫入宣告
  When 執行 ac_trace.py --run
  Then 報告逐測試列出實際模式，並與規格的資料計畫比對
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S06_1 | 宣告與資料計畫相符，含 fake 與 sandbox 案例 | 成功；逐案例證據表分成「以 fake 通過」與「以 sandbox／real 通過」兩區 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S06_2 | 宣告的模式與資料計畫不符 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S06_3 | 資料計畫為 sandbox／real，但沒有宣告或宣告為 fake | 失敗；沒有宣告的標「來源未確認」 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S06_4 | 資料計畫為 fake 而沒有宣告 | 不因此失敗；標「來源未確認」 | 邊界 | 新增 | integration | fake（fixture repo） |

## ACT_S07 紅燈證據（--red）

```gherkin
Scenario: 實作前只檢查選定案例的測試都失敗
  Given 測試已 commit、實作尚未存在
  When 執行 ac_trace.py --red <案例 ID…>
  Then 選定案例的每個已登記測試都在本次結果中失敗時才成功
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S07_1 | 選定案例的測試全部 failure 或 error | 成功；測試指令結束碼非 0 不影響；報告標題 `# 紅燈證據（--red）`，記錄案例 ID、每個測試識別與失敗摘要、`HEAD`、規格雜湊、核准紀錄版本、執行型態「當時執行」，並含可機器讀取的證據區塊 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S07_2 | 選定案例有一個測試通過、skip 或未執行 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S07_3 | 其他案例還沒有測試 | 不影響結果 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S07_4 | 選定案例在測試清單中沒有任何一列 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S07_5 | 事後回放：`ac_trace.py` 位於受測工作目錄之外，並以 `--external-tool` 登記其他外部工具 | 報告執行型態為「事後回放」，記錄 `ac_trace.py` 與每個外部工具的路徑、所在 commit、內容雜湊 | 正常 | 新增 | integration | fake（fixture repo） |

## ACT_S08 紅燈證據的綁定（--run）

```gherkin
Scenario: 每個「新增」且非例外的案例都要有有效的紅燈證據
  Given --red-evidence 提供的紅燈報告
  When 執行 ac_trace.py --run
  Then 依紅燈 commit 與 HEAD 的關係核對，不符就失敗
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S08_1 | 階段內：紅燈 commit 是 `HEAD` 的祖先，之後有測試檔被修改 | 成功；報告列出紅燈 commit 到 `HEAD` 之間測試檔的 `git diff --stat` | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S08_2 | 「新增」案例沒有紅燈報告，或紅燈報告的規格雜湊與目前核准的不同 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S08_3 | 紅燈之後才加進測試清單的測試 | 失敗；該測試找不到紅燈紀錄 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S08_4 | 整合分支：squash commit 的 `Phase`、`Reviewed-SHA` 可追溯到紅燈 commit，測試檔在 `Reviewed-SHA` 與 `HEAD` 相同 | 成功 | 正常 | 新增 | integration | fake（fixture repo 模擬 squash） |
| ACT_S08_5 | 整合分支：可追溯，但該案例的測試檔在 `Reviewed-SHA` 與 `HEAD` 不同 | 失敗；報告列出差異的檔案 | 錯誤 | 新增 | integration | fake（fixture repo 模擬 squash） |
| ACT_S08_6 | 紅燈 commit 不是 `HEAD` 的祖先，歷史中也沒有可追溯的 `Reviewed-SHA`（含 trailer 被空行隔開而讀不到） | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S08_7 | `--run --regression` | 不核對紅燈證據，其餘規則照常；報告標題 `# 回歸執行（未核對紅燈證據）` | 正常 | 新增 | integration | fake（fixture repo） |

## ACT_S09 核准例外

```gherkin
Scenario: 例外只豁免缺測試、未執行、skip 與紅燈證據
  Given 核准紀錄的例外清單
  When 執行 ac_trace.py --run
  Then 例外列在報告最前面附剩餘風險；實際失敗仍判定失敗
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S09_1 | 延後驗證例外的「新增」案例，測試未執行、也沒有紅燈證據 | 不因此失敗；例外與剩餘風險列在報告的例外區 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S09_2 | 例外案例的測試實際執行並且失敗 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S09_3 | 新版核准紀錄撤銷例外，該案例沒有紅燈證據 | 失敗 | 狀態轉換 | 新增 | integration | fake（fixture repo） |
| ACT_S09_4 | 例外案例被 skip | 不影響結束碼，列在例外區 | 邊界 | 新增 | integration | fake（fixture repo） |

## ACT_S10 交付證據與報告輸出

```gherkin
Scenario: 每個案例一列交付證據
  Given 測試原始碼以 AC-ASSERT 註解標出關鍵斷言
  When 執行 ac_trace.py --run --report <路徑>
  Then 報告寫入指定路徑，逐案例列出預期結果、測試位置、關鍵斷言、紅燈證據、本次結果與資料模式
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S10_1 | 測試有 `AC-ASSERT` 註解 | 逐案例證據表列出測試原始檔與行號、`AC-ASSERT` 所在行的內容、紅燈報告路徑與 commit | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S10_2 | 測試沒有 `AC-ASSERT` 註解 | 該案例標「缺少關鍵斷言標記」；不因此失敗 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S10_3 | 指定 `--report` | 報告寫入該路徑，內容與 stdout 相同；報告結尾固定說明腳本能保證與不能保證的範圍 | 正常 | 新增 | integration | fake（fixture repo） |

## ACT_S11 跨格式 JUnit

```gherkin
Scenario: 讀取各框架產生的 JUnit XML
  Given tools/tests/fixtures/junit/ 下各框架的樣本（來源標在 fixtures/junit/SOURCES.md）
  When 測試指令把樣本複製到 {junit_dir} 後執行 ac_trace.py --run
  Then 測試識別依 classname::name 正確對上測試清單
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S11_1 | pytest 樣本 | 測試識別正確，通過、失敗、skip 正確辨識 | 正常 | 新增 | integration | fake（樣本 XML） |
| ACT_S11_2 | PHPUnit 樣本（含巢狀 `testsuite`） | 同上 | 正常 | 新增 | integration | fake（樣本 XML） |
| ACT_S11_3 | Jest（jest-junit）樣本 | 同上 | 正常 | 新增 | integration | fake（樣本 XML） |
| ACT_S11_4 | Go 樣本（`go-junit-report` 或 `gotestsum` 格式） | 同上 | 正常 | 新增 | integration | fake（樣本 XML） |
