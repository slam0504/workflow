本輪需修正：前輪 P1 已修正；P2 已補上有效的官方來源，但 PHPUnit 樣本的時間統計與該來源不符，「樣本不需修改」的結論尚不正確。

- 基準 SHA：`99fec75a4778960cb783265ef6704702a56b56a7`
- 受審 SHA：`f2a75a920da531e31cd811755c0d3b3ea0ff1162`
- 範圍：p1 完整審查，包含本輪 `a2ff774..f2a75a9`，依 git-branch-workflow 草案 4.4、指定設計 6.2–6.7、規劃書及 T8-R1-A 授權。
- 全程唯讀，未修改檔案、未執行 git 寫入。HEAD 與本機遠端追蹤分支均等於受審 SHA，p1 工作目錄乾淨。

**問題清單**

1. **[P2] PHPUnit 對照漏掉時間統計的不一致，不能據此認定樣本不需修改。**

   [SOURCES.md:31](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/tests/fixtures/junit/SOURCES.md:31) 宣稱依 PHPUnit 13.5.1 原始碼對照後，`phpunit.xml` 不需修改。但[樣本:3](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/tests/fixtures/junit/phpunit.xml:3)兩層 testsuite 的 `time` 都是 `0.012345`，三筆 testcase 的時間卻合計為：

   `0.004100 + 0.003900 + 0.000500 = 0.008500`

   官方 logger 在 `handleFinish()` 將同一筆時間同時寫入 testcase 並累加到 suite，結束子 suite 時再向父 suite 累加。此樣本只有這三筆 testcase，差額也遠超過六位小數的捨入誤差。因此目前數值無法符合所引用版本的累計方式。[PHPUnit 13.5.1 官方原始碼](https://raw.githubusercontent.com/sebastianbergmann/phpunit/13.5.1/src/Logging/JUnit/JunitXmlLogger.php)

   最小修正是讓兩層 suite 時間與 testcase 合計一致，並在 SOURCES.md 補記這項對照及必要修正。使用者已允許依官方資料修正樣本的必要部分。這不影響目前通過／失敗／skip 的解析結果，但會影響本輪要求的來源對照正確性；P2 尚不能完全結案。

**前輪修正與授權範圍**

- **P1 已修正。** [採用條件](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/ac_trace.py:674)在 commit 追溯前要求 `mode == "red"`，且對應測試的所有項目均為 `failure`／`error`。本輪以記憶體內證據物件呼叫 `bind_red_evidence()`：failure、error 各採用一筆；pass、skipped、缺 result、bogus、green 模式及缺 mode 均產生致命發現，沒有採用證據。
- **P2 的來源補件大部分符合。** 本輪實際讀取官方 13.5.1 logger；根元素、屬性、巢狀方式、classname 轉換、failure 及 skipped 表示方式與文件對照相符。仍明確標為手寫、真實輸出未驗證。剩餘問題是上述時間統計。
- 測試內容只擴充既有 `test_ACT_S08_2_no_red_report`；`helpers.py` 新增的 `rewrite_evidence` 僅支援這項反例，不改既有輔助流程。沒有新增或改名測試方法，沒有修改 `test-manifest.md`、`acceptance-spec.md`，沒有使用 subTest，原有斷言保留。
- [修正前輸出](/Users/eason/playground/workflow-records/bdd-acceptance/s08-2-prefix-p1-r1.txt:1)對應 `05ea560`，記載新增斷言因接受 pass 而得到 `0 != 1`，並顯示被測報告「結論：通過」。明確標示為 T 之後新增的開發中證據，沒有宣稱原始 T 涵蓋此反例。
- 修正前只取得第一個 pass 變體的失敗；其他變體沒有各自的修正前執行證據。交接紀錄已揭露此限制，符合此次要求保存 pass 反例的授權。

**多個 AC-ASSERT 與測試目錄差異**

- `case_views()` 每個案例只取第一個 AC-ASSERT。[新版報告:225](/Users/eason/playground/workflow-records/bdd-acceptance/acceptance-run-p1-r2.md:225)因此仍顯示 ACT_S08_2 行 45，不會額外顯示行 72、78。這是既有呈現方式，沒有造成測試結果重複或綁定錯誤；不能把該報告當成全部斷言的清單。
- [斷言對照表:375](/Users/eason/playground/workflow-records/bdd-acceptance/assert-map-p1.md:375)保留原始 T 的行號基準，新增兩列另明載以 `f2a75a9` 行號為準。行 72、78 與目前程式相符，版本區分正確。
- 本輪自行核對 `git diff 0b6ec79..f2a75a9 -- bdd-acceptance/tools/tests`，全部差異只有：
  - `test_red_binding.py`：既有方法新增反例及合法 error 斷言。
  - `helpers.py`：新增證據複製修改函式。
  - `fixtures/junit/SOURCES.md`：PHPUnit 來源與對照文件。
- 新報告只列測試清單登記的原始檔，因此**單看報告確實無法掌握全部測試相依檔差異**。本輪已以完整目錄 diff 補足人工查核，沒有發現削弱既有斷言或改動既有 fixture 行為；此項不另列阻擋問題。這仍是工具自動呈現的限制。

**設計七項與高風險要求**

- 案例涵蓋工具的實際 CLI、結果核對、完整性、紅燈追溯及跨格式用途；真實專案使用仍未驗證。
- 斷言對照表涵蓋全部 53 個案例；本輪新增斷言與其對照相符。未變更部分沿用前輪審查結果。
- 重新解析原始紅燈與回放，89 筆集合及正規化後訊息全文一致，均為 `failure／AssertionError／被測腳本不存在`。
- 規格與清單沒有變更；規格雜湊仍為 `c2811c62924026e09c3cd41985d7fc84a034574c`，與核准紀錄一致。
- 測試使用自建 fixture、fake runner 與 XML 樣本，符合核准的 fake 範圍；報告中的「來源未確認」不等於真實整合驗證。
- AST 核對目前與 T 的測試方法集合相同，共 89 個；沒有新增或改名。
- T 後測試變更已完整核對，沒有削弱既有斷言；新增反例的證據來源已分別標示。
- `execute()` 仍在測試前後分別檢查 HEAD 與工作目錄。其保證限於 Git status 可見的變動，不能宣稱其他被 ignore 的檔案也會被擋下。
- ACT_S08_6 仍從同一 commit 的有效 trailer 取得 Phase 與 Reviewed-SHA；本輪未變更此流程，未重新執行會建立 fixture 的測試。

**驗證結果**

本輪實際執行或重新核對：

- `PYTHONDONTWRITEBYTECODE=1 python3 …/ac_trace.py --coverage-only`，帶齊輸入、不給 `--report`：結束碼 0，53 案例、89 列，無發現。這只代表 ID 對照。
- 紅燈採用條件的八組記憶體補驗：全部符合預期。
- Python 原始碼語法解析及 `git diff --check`：通過。
- 14 個階段 commit 的必要 trailer：均可解析。
- 原始紀錄、回放、比對、舊驗收報告及比較腳本：目前內容與紀錄分支 `c126acd` 相同，之後沒有修改歷史。
- 新驗收報告 HEAD 與 ac_trace 內容雜湊對應受審版本；保存的本次 JUnit 有 89 筆，failure、error、skipped 均為 0。
- 保存的補驗結果共 17 組，在正規化時間、fixture SHA 與兩種隨機執行目錄後相同。

另讀取保存紀錄，未在本輪重跑：

- unittest：89 測、OK。
- 真實規格完整 `--run`：53／53 通過，對應 `f2a75a9`。
- 既有模擬檢查：68 過、0 敗。

上述三項會建立 fixture 或執行產物，依唯讀界線未重新執行，不能稱為本輪重跑結果。

**未驗證項目與試跑觀察**

- Windows 實機、shell 引號與反斜線路徑、cp950 主控台、真實 PHPUnit 輸出、真實專案試跑、實際 squash 後的整合分支追溯，以及 p2 模板檢查仍未驗證。
- S09「例外列在報告最前面」與 ACT_S05_1 的衝突維持未決，不列為已符合。
- `cmp-result.txt` 原本仍有隨機 `ac-runs` 路徑差異；本輪補正規化後確認其餘內容相同。交接紀錄所稱「全部相同」需要附帶這項正規化條件。
- Git 查詢出現 xcrun 暫存快取建立失敗訊息，但所用查詢均成功取得結果；未提升權限。
- p1 變更範圍、測試方法凍結及紀錄保存要求符合；因 PHPUnit 對照問題尚未解決，目前不能核定 p1 完成。

審查結論：需修正

