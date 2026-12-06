本輪 p1 完整審查通過。第 2 輪 PHPUnit 時間統計問題已修正，未發現新增的阻擋問題。

- 基準 SHA：`99fec75a4778960cb783265ef6704702a56b56a7`
- 受審 SHA：`ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a`
- 依據：git-branch-workflow 草案 4.4、`d20cb4e` 設計 6.2–6.7、規劃書、前兩輪審查及交接紀錄 T8-R2、T8-R2-A、T8-R2-1。
- 全程唯讀，未修改檔案或執行 git 寫入。HEAD 與本機遠端追蹤階段分支均等於受審 SHA；p1 工作目錄乾淨。未重新查詢遠端。

**問題清單與前輪修正**

無待修正問題。

1. **PHPUnit 時間統計已修正，符合本次授權。**  
   `git diff f2a75a9..ba1f9b4` 只有兩個檔案：

   - [phpunit.xml:3](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/tests/fixtures/junit/phpunit.xml:3)：兩層 testsuite 的 `time` 均由 `0.012345` 改為 `0.008500`，其他內容未變。
   - [SOURCES.md:30](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/tests/fixtures/junit/SOURCES.md:30)：新增時間累計對照，修正「樣本不需修改」的結論，保留手寫及真實輸出未驗證標示。

   本輪使用 XML parser 與 `decimal.Decimal` 獨立核對：內層時間為 `0.004100 + 0.003900 + 0.000500 = 0.008500`，外層等於其子 suite 的 `0.008500`；兩層 tests、assertions、failures、errors、skipped 均與 testcase 一致。

   本輪亦實際讀取 [PHPUnit 13.5.1 官方 logger](https://raw.githubusercontent.com/sebastianbergmann/phpunit/13.5.1/src/Logging/JUnit/JunitXmlLogger.php)：`handleFinish()` 將時間寫入 testcase 並累加至 suite，子 suite 結束時再累加至父 suite。修正與此實作相符。

2. **前輪 P1 修正維持有效。**  
   [採用條件](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/ac_trace.py:674)仍要求 `mode == "red"`，且對應測試的所有結果皆為 `failure`／`error`。本輪重新進行八組記憶體補驗：failure、error 各採用一筆；pass、skipped、缺 result、bogus、mode=green、缺 mode 均拒絕採用並產生致命發現。

3. **測試凍結與授權範圍維持。**  
   已完整讀取 `git diff 0b6ec79..ba1f9b4 -- bdd-acceptance/tools/tests`，差異只有：

   - `helpers.py`：新增 `rewrite_evidence`。
   - `test_red_binding.py`：擴充既有 ACT_S08_2 方法的反例與合法 error 斷言。
   - `fixtures/junit/SOURCES.md`：官方來源、對照及時間修正說明。
   - `fixtures/junit/phpunit.xml`：兩處 suite 時間修正。

   原有斷言保留，未發現削弱。AST 核對目前與 T 的測試方法集合完全相同，共 89 個；沒有新增或改名。T 之後清單與規格均無修改歷史。

**驗收報告與紀錄保存**

[新版驗收報告](/Users/eason/playground/workflow-records/bdd-acceptance/acceptance-run-p1-r3.md:1)已由紀錄分支 commit `766a921` 新增，內容與目前檔案相同：

- HEAD 與工具所在 commit 均為受審 SHA。
- ac_trace 內容雜湊為 `e98905b6de090328ecc9c0e641816e05c3989ddf`，與目前檔案一致。
- 規格雜湊為 `c2811c62924026e09c3cd41985d7fc84a034574c`，與核准紀錄一致。
- 報告記載 53／53 必驗案例通過；其執行目錄保存的 JUnit 含 89 筆 testcase，全部通過。

已比對 workflow-records 歷史與目前內容：

- 原始紅燈、回放、逐筆比對、比較腳本及第一份驗收報告，自 `c126acd` 後沒有修改。
- 第二份驗收報告與斷言對照表，維持 `e331a21` 的內容。
- 前兩輪審查紀錄維持各自首次提交的內容。

**設計七項與額外要求**

| 審查項目 | 結果 |
|---|---|
| 案例對應實際使用情境 | 維持前輪判定；涵蓋工具 CLI、逐筆核對、完整性、紅燈追溯及跨格式用途。真實專案試跑未驗證。 |
| 關鍵斷言檢查預期結果 | 對照表涵蓋 53 案例；未變更部分沿用前輪審查，本輪變更未削弱斷言。 |
| 原始失敗原因 | 本輪重新解析保存證據，89 筆均為 `failure／AssertionError／被測腳本不存在`。 |
| 規格與核准版本一致 | 雜湊相符，規格未改。 |
| 資料來源符合程式碼 | 維持自建 fixture、fake runner 與 XML 樣本，符合全部 fake 的核准範圍；不代表真實整合已驗證。 |
| 測試清單完整 | 89 個方法集合與 T 相同；coverage 核對 89 列、53 案例，無發現。 |
| 紅燈後測試修改 | 已查核完整測試目錄差異，符合授權，沒有削弱既有斷言。 |

另確認：

- 保存的原始結果列、錯誤區塊、回放及清單皆為相同的 89 筆；正規化只替換兩個 worktree 路徑，結果類型、例外類型及訊息全文全部一致。
- `execute()` 仍在測試前後檢查 HEAD 與 Git status。保證範圍限於 Git status 可見的變動，不能涵蓋其他被 ignore 的檔案。
- ACT_S08_6 仍從同一 commit 的有效 trailer 取得 Phase、Reviewed-SHA；本輪未改此流程，沿用前輪靜態審查結果。
- 報告仍只列清單登記的原始檔差異，且每案例只顯示第一個 AC-ASSERT。本輪已用完整目錄 diff 補足查核；依授權不要求擴充工具。
- p1 差異僅在 `bdd-acceptance/tools/`，不含規格；七份必要紀錄齊備。p1 完成條件在本輪授權範圍內符合。

**驗證結果**

本輪實際執行：

- `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --coverage-only`，帶齊規格、核准紀錄、清單及測試目錄，不給 `--report`：結束碼 0，53 案例、89 列、無發現。此結果只代表 ID 對照。
- XML 時間與統計精確核對：通過。
- 八組紅燈採用條件補驗：通過。
- Python 原始碼語法解析、`git diff --check`：通過。
- 紀錄保存、報告版本與保存 JUnit：核對相符。

讀取保存結果，**未在本輪重跑**：

- 格式測試：4 測，OK。
- 完整 unittest：89 測，OK。
- 真實規格完整 `--run`：53／53 通過，對應受審 SHA。
- 既有模擬檢查：68 過、0 敗。

**未驗證項目與試跑觀察**

- 上述會建立 fixture 或執行產物的測試，依唯讀界線未重跑；保存結果不能稱為本輪重新執行。
- Windows 實機、shell 引號與反斜線路徑、cp950 主控台、真實 PHPUnit 輸出、真實專案試跑、實際 squash 後整合分支追溯及 p2 模板檢查仍未驗證。
- **S09「例外列在報告最前面」與 ACT_S05_1 的衝突維持未決，不列為已符合。**
- 本輪未重做原始紅燈與回放，符合授權，不列為問題。
- Git 查詢出現 xcrun 暫存快取建立失敗訊息，但引用的查詢均成功取得結果；未提升權限。
- 未建立 worktree或安裝相依，無新增環境準備時間。未合併、未進 Task 9。

審查結論：通過

