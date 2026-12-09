# 驗收規格：ac-trace（bdd-acceptance 核對腳本）

- 主題：`ac_trace.py` 與 `junit_runner.py` 的行為
- ID 前綴：ACT
- 依據：`bdd-acceptance/bdd-acceptance-design.md` v5（v4 本文 6.3–6.7、第 7 節；修訂文件 `bdd-acceptance/bdd-acceptance-design-v5-per-case.md` 6.1–6.6、6.8、第 7 節）
- 核准狀態：不寫在本檔，見核准紀錄 `workflow-records` 分支 `bdd-acceptance/acceptance-approval-v<N>.md`

## 共同約定

- 所有案例的自動化手段都是以 `subprocess` 從命令列呼叫被測腳本（真實入口路徑），被測腳本路徑一律相對於測試檔自己所在的目錄解析。
- 資料計畫全部為 `fake`：每個測試在 `<repo>/.scratch/ac-tests/` 下自建 fixture git repo，用 `tools/tests/fixtures/fake_runner.py` 依情境檔產生 JUnit；不需要任何外部資料，沒有索取清單。
- 行為狀態全部為「新增」：腳本目前不存在，每個案例都要有紅燈證據。
- 「失敗」指結束碼 1，報告第一個結論行為 `結論：不通過`；「成功」指結束碼 0、`結論：通過`。使用錯誤（缺參數、檔案不存在）為結束碼 2。

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | S01、S02、S05、S07、S14、S20、S21、S22 |
| 輸入邊界值 | 適用 | S03（修改時間 1 秒／3 秒）、S05（ID 邊界）、S13（換行、空白、BOM）、S15（案例流水號與情境號碼） |
| 無效輸入 | 適用 | S03（JUnit 缺少、損壞、重複）、S11、S12（規格的區段結構）、S16（核准紀錄的格式）、S21_3 |
| 權限不足 | 不適用 | 腳本只讀寫工作目錄與指定的報告路徑，沒有權限模型；檔案寫入失敗屬於一般錯誤 |
| 外部相依失敗 | 適用 | S03（測試指令未產生結果）、S05_7（測試指令結束碼非 0）、S14_8、S19_4、S20_3、S22_9（git 物件、commit 或紀錄檔取不到） |
| 重複或併發操作 | 適用 | S03_1（每次新建執行目錄，不沿用前次）、S03_4（同一測試重複出現）、S12_4（案例 ID、情境 ID 重複）、S16_3（指紋表同一項目兩列）、S20_5（同一測試有兩份紅燈報告） |
| 狀態轉換 | 適用 | S04（執行中 HEAD 改變）、S08、S09（核准版本變更、撤銷例外）、S14_3（作廢歷史跨多版）、S17、S18（規格在核准後變動、分支同步）、S22_5（核對通過後改寫紀錄） |
| 真實入口路徑 | 適用 | 全部案例經 CLI 呼叫；S05_1 為完整驗收端到端；S21_8、S22_12 以 shell 串接指令確認結束碼的效果 |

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
| ACT_S02_4 | 規格在核准後被修改（案例的指紋與核准紀錄的指紋表不符） | 失敗；報告列出該案例 ID 並標「核准後被修改」 | 錯誤 | 新增 | integration | fake（fixture repo） |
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
| ACT_S08_2 | 「新增」案例沒有紅燈報告，或紅燈報告重算出的案例指紋與指紋表不同 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S08_3 | 紅燈之後才加進測試清單的測試 | 失敗；該測試找不到紅燈紀錄 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S08_4 | 整合分支：squash commit 的 `Phase`、`Reviewed-SHA` 可追溯到紅燈 commit，測試檔在 `Reviewed-SHA` 與 `HEAD` 相同 | 成功 | 正常 | 新增 | integration | fake（fixture repo 模擬 squash） |
| ACT_S08_5 | 整合分支：可追溯，但該案例的測試檔在 `Reviewed-SHA` 與 `HEAD` 不同 | 成功；報告列出 `Reviewed-SHA` 到 `HEAD` 之間這些測試檔的 `git diff --stat` | 正常 | 新增 | integration | fake（fixture repo 模擬 squash） |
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

## ACT_S12 規格的情境區段

```gherkin
Scenario: 只有情境區段內的表格列才是案例
  Given 新格式核准紀錄（含指紋表）
  And 規格以二級標題「<前綴>_S<兩位數> <標題>」劃分情境區段
  When 執行 ac_trace.py --coverage-only
  Then 情境區段以外的表格列不被當成案例；區段結構不合規則時為結束碼 2
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S12_1 | 情境區段以外的區段（索取清單、人工例外申請）有以案例 ID 開頭的表格列 | 不被當成案例：`--coverage-only` 成功，不報案例 ID 重複，也不要求這些列有測試 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S12_2 | 案例 ID 的情境編號與所在情境區段的 ID 不同 | 結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S12_3 | 情境區段內沒有 Gherkin 區塊 | 結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S12_4 | 同一案例 ID 出現兩次；同一情境 ID 出現兩次 | 各自結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S12_5 | 情境區段沒有任何案例列（一開始就沒有；移除了最後一列） | 各自結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S12_6 | 非情境區段的名稱重複；有區段取名為「開頭」 | 各自結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |

## ACT_S13 指紋的組成

```gherkin
Scenario: 案例指紋由共同約定、所屬情境的其餘內容與案例自己那一列組成
  Given 新格式核准紀錄（含指紋表）
  And 規格在核准後依各案例的描述修改並 commit
  When 以該核准紀錄為前一版執行 ac_trace.py --diff --prev
  Then 「本版差異」只列出指紋改變的案例與區段；其餘項目在「指紋表」的指紋與「核准於」和前一版相同
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S13_1 | 同一情境新增一列、移除一列、調換兩列的順序；在最後一個情境後面新增情境 | 其餘案例不出現在「本版差異」，指紋與「核准於」和前一版相同 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S13_2 | 修改情境的標題、Gherkin 文字、案例表的表頭列、區段內的其他文字 | 該情境的全部案例列為 `修改`，其他情境的案例不受影響；Gherkin 區塊內的行一律原樣計入，不當成標題或表格列 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S13_3 | 只修改一個案例的描述、預期結果、類型、行為狀態、自動化手段、資料計畫其中一欄 | 各自只有該案例列為 `修改` | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S13_4 | 不影響指紋的變動：換行由 LF 改成 CRLF；表格欄位前後補半形空格或 Tab；區段結尾增減空白行（空字串，或只含半形空格與 Tab 的行）；檔案開頭加上 BOM。影響指紋的變動：欄位文字中間多一個空白；區段中間或 Gherkin 區塊內增減空白行；把一個換行改成其他分隔字元（單獨的 CR、U+2028、U+2029、U+0085、U+000B、U+000C、U+001C、U+001D、U+001E）；欄位前後補全形空白（U+3000）；區段結尾加一行只含全形空白的行 | 前四種各自沒有任何異動；後五種各自把受影響的案例列為 `修改`、受影響的非情境區段列為 `區段修改` | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S13_5 | 修改「共同約定」 | 全部案例列為 `修改`，另列一筆 `區段修改` | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S13_6 | 一段文字在兩項輸入之間搬移，拼起來的字完全相同（Gherkin 區塊與案例列之間；「共同約定」與情境之間） | 相關案例仍列為 `修改` | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S13_7 | 規格沒有「共同約定」區段 | 正常輸出，結束碼 0 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S13_8 | 開頭（第一個二級標題之前）的內容被修改；新增一個非情境區段；移除一個非情境區段 | 各列一筆 `區段修改`、`區段新增`、`區段移除`；案例全部未變 | 正常 | 新增 | integration | fake（fixture repo） |

## ACT_S14 差異輸出（--diff）

```gherkin
Scenario: 唯讀輸出待核准的「本版差異」與「指紋表」
  Given 新格式核准紀錄（含指紋表）
  And 紀錄的「本版差異」與「指紋表」兩節是本模式的輸出
  When 執行 ac_trace.py --diff --spec <規格>，有前一版時加上 --prev <前一版核准紀錄>
  Then stdout 只有「本版差異」與「指紋表」兩節；不執行測試，不寫入任何檔案
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S14_1 | 沒有前一版 | 全部列為新增，指紋表全部 `有效`，「核准於」都是 `v1` | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S14_2 | 有前一版，案例有新增、修改、移除、未變各一 | 異動欄正確；移除的案例在指紋表為 `作廢`；未變的「核准於」沿用原版本，新增與修改的為新版本；摘要行的數字正確 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S14_3 | 作廢歷史跨多版：v2 作廢的案例 | v3、v4 的輸出仍保留該案例的作廢列 | 狀態轉換 | 新增 | integration | fake（fixture repo） |
| ACT_S14_4 | 行為狀態為「既有」的案例被修改 | 異動欄為 `修改（既有，不要求紅燈）` | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S14_5 | 唯讀 | 執行前後，工作目錄每個檔案的路徑與內容雜湊都相同（含 `.scratch/`） | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S14_6 | 規格與前一版核准紀錄不符 | 正常輸出，結束碼 0 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S14_7 | 前一版是舊格式的核准紀錄（使用者原話沒有版本字串） | 正常輸出，結束碼 0；舊版有而本版規格沒有的案例列為 `作廢`；規格自舊版核准後沒有變動時沒有任何異動，規格內容含單獨的 CR 與 U+2028 時也一樣 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S14_8 | 前一版是舊格式，而它的規格 blob 取不到、無法依規則解析，或它的規格雜湊不等於「規格 commit」中「規格路徑」那個檔案的 blob | 各自結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S14_9 | 前一版有「前一版」欄卻沒有「指紋表」一節 | 結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |

## ACT_S15 ID 規則

```gherkin
Scenario: 新的案例 ID 與情境 ID 以前一版的指紋表為基準檢查
  Given 新格式核准紀錄（含指紋表）
  And 規格在核准後新增或移除案例與情境並 commit
  When 以該核准紀錄為前一版執行 ac_trace.py --diff --prev
  Then 違反 ID 規則時結束碼 1，stdout 第一行為「結論：不通過」，不輸出兩節，並指出是哪一個 ID
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S15_1 | 前一版中案例全部作廢的情境 ID 再次出現在規格（底下使用沒用過的流水號）；同一版移除情境的一個案例並新增另一個（情境在前一版仍有有效列） | 前者結束碼 1，不輸出兩節，標 `已作廢的情境 ID 被重新使用`；後者結束碼 0 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S15_2 | 新增案例的流水號小於或等於前一版同情境用過的最大流水號（作廢的號碼算用過；小於最大號碼的空號也不能用）；使用最大號碼加二；同一版新增兩筆 | 第一種結束碼 1 並指出該 ID；後兩種結束碼 0 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S15_3 | 新增情境的號碼小於或等於前一版出現過的最大情境號碼；新情境底下的案例流水號從 1 開始 | 前者結束碼 1；後者結束碼 0 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S15_4 | 第一版（沒有前一版） | 不套用號碼規則 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S15_5 | 以舊格式的 v1 為前一版 | 號碼規則同樣適用：新增案例的流水號、新增情境的號碼違反規則時各自結束碼 1 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S15_6 | 前一版指紋表中已作廢的案例 ID 再次出現在規格 | 結束碼 1，標 `已作廢的 ID 被重新使用` | 錯誤 | 新增 | integration | fake（fixture repo） |

## ACT_S16 新格式核准紀錄的格式

```gherkin
Scenario: 目前的核准紀錄必須是格式正確的新格式紀錄
  Given 新格式核准紀錄（含指紋表）
  And 紀錄的欄位或「指紋表」一節依各案例的描述被改寫
  When 以它作為 --approval 執行 ac_trace.py
  Then 格式不合時為結束碼 2；使用者原話缺少版本號或規格 commit 時失敗
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S16_1 | 以舊格式的核准紀錄當作目前的核准紀錄 | 結束碼 2，訊息含 `需要新格式` | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S16_2 | 核准紀錄有「前一版」欄卻沒有「指紋表」一節 | 結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S16_3 | 指紋表同一項目出現兩列；狀態不是 `有效` 或 `作廢`；「核准於」不是 `v<數字>`；「核准於」大於本紀錄的版本 | 各自結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S16_4 | v2 以後的紀錄缺「前一版」；缺「前一版雜湊」或值為空；「前一版雜湊」不是 40 碼十六進位 | 各自結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S16_5 | 「規格 commit」不是 40 碼十六進位；「版本」不是 `v<數字>` | 各自結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S16_6 | 使用者原話缺少版本號；使用者原話缺少規格 commit 的前 7 碼 | 各自失敗；分別標 `缺少版本號`、`缺少規格 commit` | 錯誤 | 新增 | integration | fake（fixture repo） |

## ACT_S17 規格與指紋表的核對

```gherkin
Scenario: ID 對照、紅燈、完整驗收、回歸執行、只驗指定案例都以指紋表核對目前的規格
  Given 新格式核准紀錄（含指紋表）
  And 規格或指紋表在核准後依各案例的描述變動
  When 以 ID 對照、紅燈、完整驗收、回歸執行、只驗指定案例其中一種模式執行 ac_trace.py
  Then 規格與指紋表有任何一項不符就失敗，報告逐項列出不符的項目
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S17_1 | 規格中有案例不在指紋表 | 失敗；標 `尚未核准的案例` | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S17_2 | 指紋表中有效的案例從規格消失 | 失敗；標 `已核准的案例被移除，尚未重新核准` | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S17_3 | 指紋表標為作廢的 ID 出現在規格（含把規格中仍存在的案例標成作廢） | 失敗；標 `已作廢的 ID 被重新使用` | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S17_4 | 「共同約定」以外的區段在核准後被修改、多出、缺少 | 各自失敗；分別標 `核准後被修改`、`尚未核准的區段`、`已核准的區段被移除` | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S17_5 | 規格與指紋表不符時，分別執行 ID 對照、紅燈、完整驗收、回歸執行、只驗指定案例 | 各自失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S17_6 | 已 commit 的規格只改了換行形式或表格欄位前後的空白；核准紀錄以 CRLF 儲存 | 不視為修改，`--coverage-only` 成功 | 邊界 | 新增 | integration | fake（fixture repo） |

## ACT_S18 核准紀錄與規格 commit 的核對

```gherkin
Scenario: 指紋表必須能從規格 commit 重算，而且規格 commit 是 HEAD 的祖先
  Given 新格式核准紀錄（含指紋表）
  And 紀錄的「規格 commit」欄指向規格檔所在 repo 的一個 commit
  When 以 ID 對照、紅燈、完整驗收、回歸執行、只驗指定案例其中一種模式執行 ac_trace.py
  Then 指紋表中有效的列與規格 commit 的內容不符、規格 commit 取不到或不是 HEAD 的祖先時失敗
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S18_1 | 指紋表與目前的規格吻合，但與「規格 commit」的內容不符 | 失敗；標 `與規格 commit 的內容不符` | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S18_2 | 「規格 commit」取不到，或取得到但不是 `HEAD` 的祖先 | ID 對照、紅燈、完整驗收、回歸執行、只驗指定案例各自失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S18_3 | 規格、指紋表、「規格 commit」欄位一起改寫（commit 欄位改成不存在的 SHA），以回歸執行 | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S18_4 | 整合分支新增規格修訂，階段分支尚未同步；以 `git merge` 同步；以 cherry-pick 帶入規格內容 | 尚未同步時完整驗收失敗；以 `git merge` 同步後成功；以 cherry-pick 帶入時仍然失敗 | 狀態轉換 | 新增 | integration | fake（fixture repo） |
| ACT_S18_5 | 祖先關係成立的時點：由含規格 commit 的 base 分出的階段分支；模擬 squash 之後的整合分支；以 `--no-ff` 合併回主線之後 | 祖先檢查與規格檔檢查都不造成失敗 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S18_6 | 在早於規格 commit 的 commit 上另建回放 commit，執行 `--red` 或完整驗收 | 各自失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S18_7 | 啟動回放：在另一個目錄檢出歷史上既有、晚於規格 commit 的 commit，腳本由外部路徑呼叫，執行 `--red` | 成功；該報告被之後的完整驗收採用 | 正常 | 新增 | integration | fake（fixture repo） |

## ACT_S19 規格檔必須是 HEAD 已提交的內容

```gherkin
Scenario: 產生報告前確認規格檔已追蹤、與 HEAD 相同、規格雜湊有對應的物件
  Given 新格式核准紀錄（含指紋表）
  And 規格檔位於受測工作目錄或另一個 worktree
  When 執行 ac_trace.py --red、--run、--run --regression 或 --run --cases
  Then 三項檢查各自獨立執行；任一項不符時結束碼 1，不執行測試指令、不附證據區塊、不寫入 --report 指定的檔案
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S19_1 | 規格檔有未 commit 的修改（含只改表格欄位空白、指紋不變的修改） | `--red`、完整驗收、回歸執行、只驗指定案例各自結束碼 1；stdout 有 `結論：不通過`，並有一行同時含 `非正式證據` 與 `與 HEAD 不同`；不執行測試指令；不附證據區塊；不寫入 `--report` 指定的檔案（原本不存在的不建立，原本存在的內容不變） | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S19_2 | 規格檔位於另一個 worktree，該處有未 commit 的修改 | 同上 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S19_3 | 規格檔未被追蹤；被 git 忽略的未追蹤規格檔（內容與核准的相同） | 各自失敗；標 `未追蹤` | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S19_4 | 規格雜湊沒有對應的物件 | 結束碼 1；有一行同時含 `非正式證據` 與 `沒有對應的物件`；其他檢查全部成立時，這是唯一的不符項目 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S19_5 | 規格檔位於另一個 worktree，已提交且沒有修改 | 不因此失敗 | 正常 | 新增 | integration | fake（fixture repo） |

## ACT_S20 紅燈證據以案例指紋綁定

```gherkin
Scenario: 紅燈報告是否有效，取決於由報告記錄的規格雜湊重算出的案例指紋
  Given 新格式核准紀錄（含指紋表）
  And --red-evidence 提供的紅燈報告記錄了留紅燈當時的規格雜湊
  When 執行 ac_trace.py --run
  Then 腳本讀出該雜湊對應的規格內容重算案例指紋，與指紋表相同的報告才被採用
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S20_1 | 規格新增一列，或非情境區段變動，並重新核准；其餘案例只有舊紅燈報告（報告的規格雜湊與目前不同） | 成功；證據表寫出各案例採用的紅燈報告路徑 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S20_2 | 所屬情境的 Gherkin、標題，或「共同約定」被修改並重新核准，只有舊紅燈報告 | 失敗；受影響的每個案例都標缺少紅燈證據 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S20_3 | 紅燈報告的規格雜湊對應的 blob 取不到；blob 無法依規則解析；blob 中沒有這個案例 | 各自失敗：該報告對這個案例無效，不改用目前的規格 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S20_4 | 案例修改並重新核准後，把舊紅燈報告的規格雜湊改成目前規格的雜湊 | 是否採用只取決於紅燈 commit 與 `HEAD` 的關係等既有規則：紅燈 commit 是 `HEAD` 的祖先時被採用。這是靠程序把關的情況，本案例只確認行為，不宣稱腳本能擋下 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S20_5 | 同一個測試有兩份紅燈報告，分別對應修改前後的規格 | 採用指紋相符的那一份，證據表寫出它的路徑 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S20_6 | 行為狀態為「既有」的案例被修改並重新核准；同一個案例改標「新增」而沒有新的紅燈證據 | 前者不因缺紅燈證據而失敗；後者失敗 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S20_7 | 被修改的案例列在「接受的例外」（延後驗證），沒有指紋相符的紅燈證據 | 測試執行且通過時不因缺紅燈證據而失敗，例外與剩餘風險出現在 `## 核准例外`；測試失敗時失敗 | 邊界 | 新增 | integration | fake（fixture repo） |

## ACT_S21 只驗指定案例（--run --cases）

```gherkin
Scenario: 只判定指定的案例，通過時以結束碼 3 與完整驗收區別
  Given 新格式核准紀錄（含指紋表）
  And 規格、測試清單與紅燈證據
  When 執行 ac_trace.py --run --cases <案例 ID…>
  Then 指定的案例適用完整驗收的全部規則；全部通過時結束碼為 3，不是 0
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S21_1 | 指定的案例全部通過 | 結束碼 3；標題整行為 `# 部分驗收（僅指定案例，非完整驗收）`；報告列出指定的案例 ID | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S21_2 | 未指定案例的測試沒有出現在結果；未指定案例的測試失敗（測試指令結束碼非 0） | 前者不標「未執行」，結束碼 3；後者結束碼 1 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S21_3 | 指定的 ID 不在規格中；與 `--regression` 併用 | 各自結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S21_4 | 指定的案例缺紅燈證據、測試被 skip、資料來源與資料計畫不符、登記的測試沒有出現在結果 | 各自結束碼 1 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S21_5 | 一個測試同時登記在指定與未指定的案例下 | 依指定案例的規則判定 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S21_6 | 指定的案例在測試清單沒有任何一列、結果中有未登記的測試、測試清單有孤兒 ID、JUnit 缺少、JUnit 損壞、受測內容與指定 commit 不一致 | 各自結束碼 1 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S21_7 | 指定的案例有核准的例外且測試被 skip；有例外但測試實際失敗 | 前者結束碼 3；後者結束碼 1 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S21_8 | 指定案例通過時，後面以 `&&` 接其他指令；接在建立 `chore(verify)` commit 的指令之前 | 接在後面的指令不會執行；不會建立該 commit | 入口 | 新增 | integration | fake（fixture repo） |

## ACT_S22 逐版核對（--verify-chain）

```gherkin
Scenario: 從第 1 版到最新版逐版重算並比對核准紀錄
  Given 新格式核准紀錄（含指紋表）
  And 呼叫者依序指定第 1 版到最新版的全部核准紀錄
  When 執行 ac_trace.py --verify-chain <v1 紀錄> <v2 紀錄> …
  Then 每一組相鄰兩版的版本號、前一版雜湊與重新輸出的兩節都相符時才成功；只寫 stdout
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| ACT_S22_1 | v1、v2、v3 都由差異輸出產生 | 成功；標題 `# 逐版核對`；執行前後每個檔案的路徑與內容雜湊相同 | 正常 | 新增 | integration | fake（fixture repo） |
| ACT_S22_2 | 新紀錄刪掉前一版的作廢列；把未變項目的「核准於」改成別的版本 | 各自失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S22_3 | 最新一版只有「來源」欄與重新輸出的結果不同；列的順序不同 | 各自成功 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S22_4 | 修改較早版本的內容（只改「來源」欄；刪掉作廢列後再用它產生下一版） | 各自失敗；標 `前一版雜湊不符` 或指出對不上的版本 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S22_5 | 逐版核對通過後改寫最新一版的作廢列 | `--coverage-only` 仍成功（設計明列的限制）；再次逐版核對失敗 | 狀態轉換 | 新增 | integration | fake（fixture repo） |
| ACT_S22_6 | 「前一版」指向不相鄰的版本；版本號沒有逐版加一；少給中間一版；第一份不是 `v1` | 各自失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S22_7 | 起點：舊格式 v1 的規格雜湊指向可解析、但不是「規格 commit」中「規格路徑」的 blob；新格式 v1 多出作廢列；新格式 v1 有「核准於」不是 `v1` 的列 | 各自失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S22_8 | 舊格式 v1（使用者原話沒有版本字串）當第一份；新格式紀錄的使用者原話缺版本號 | 前者成功；後者失敗 | 邊界 | 新增 | integration | fake（fixture repo） |
| ACT_S22_9 | 某一版的紀錄檔不存在；規格 commit 取不到；規格 commit 中沒有「規格路徑」那個檔案 | 各自結束碼 1，stdout 第一個結論行為 `結論：不通過`，訊息含該版本號；本案例的紀錄檔不存在不適用共同約定的結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S22_10 | 鏈中有一份有「前一版」欄卻沒有「指紋表」一節的紀錄 | 結束碼 2 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S22_11 | 某一版重新使用了前一版已作廢的情境 ID | 失敗 | 錯誤 | 新增 | integration | fake（fixture repo） |
| ACT_S22_12 | 逐版核對失敗時，把指令接在建立 `chore(verify)` commit 的指令之前 | 不會建立該 commit | 入口 | 新增 | integration | fake（fixture repo） |
