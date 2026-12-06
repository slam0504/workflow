本輪需修正：紅燈綁定會接受非失敗結果的證據，且 PHPUnit 樣本尚未補齊規劃書要求的文件對照。

- 基準 SHA：`99fec75a4778960cb783265ef6704702a56b56a7`
- 受審 SHA：`a2ff77411e66493fc4c064c503830ca9875f677a`
- 範圍：p1 完整審查；依 git-branch-workflow 草案 4.4、指定版本設計 6.2–6.7、規劃書及交接紀錄 T7-R3-0、T8-1。
- 本次全程唯讀，未修改檔案、未執行 git 寫入。目前 HEAD 與本機遠端追蹤分支均等於受審 SHA，工作目錄乾淨。

**問題清單**

1. **[P1] 紅燈綁定未驗證證據項目的結果，會接受 `pass`。**  
   [`_covers()`](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/ac_trace.py:534) 只確認測試識別存在；後續 [`bind_red_evidence()`](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/ac_trace.py:650) 核對規格雜湊、commit 與測試檔關係，沒有要求該項目的 `result` 為 `failure` 或 `error`。

   本次以記憶體內的證據物件補驗：使用有效的 T、目前規格雜湊與已登記測試，但把結果設成 `pass`。實際回傳 `findings=[]`，且該項目被採用為紅燈證據。這違反規劃書「證據區塊」的 `result: failure|error` 契約，讓完整驗收可能接受未曾失敗的測試。

   應在採用前驗證證據模式及對應項目的結果，拒絕缺值、通過、skip 或其他無效結果。現有測試沒有涵蓋此反例。永久測試已凍結，補測及紅燈證據的處理須遵守規劃書既定程序。

2. **[P2] PHPUnit 樣本未完成送審前必補的文件依據與逐項對照。**  
   [SOURCES.md:10](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/tests/fixtures/junit/SOURCES.md:10) 仍只提供 PHPUnit 文件首頁，並明載作者未實際擷取或對照文件；沒有具體頁面／schema、版本，以及元素、屬性、巢狀、failure、skip 的逐項對照。

   [規劃書 Task 1 Step 5](/Users/eason/playground/workflow-records/bdd-acceptance/plan.md:233) 明確要求完整 p1 送審前補齊，不能僅以「未驗證」代替這項交付。補齊後仍須保留「真實 PHPUnit 整合未驗證」。

   另外，T8-1 將所有框架樣本稱為「目前只有手寫樣本」，與 SOURCES.md 對 pytest、Jest、Go「實際產生」的記載矛盾，應一併更正。

**設計 6.2 七項審查**

| 項目 | 核對結果 |
|---|---|
| 案例對應實際使用情境 | 53 個案例涵蓋 CLI、結果來源、完整性、逐筆核對、資料模式、紅燈綁定、例外及跨格式；符合此工具用途。真實專案試跑仍未驗證。 |
| 關鍵斷言檢查預期結果 | assert-map 涵蓋全部 53 個案例；已對照測試與輔助函式，表列預期結果子項有實際斷言。問題 1 是既有案例未涵蓋的反例，不能由對照表無缺口推論實作完整。 |
| 紅燈原因為尚未實作 | 確認全部 89 筆均為 `failure / AssertionError / 被測腳本不存在`，未發現測試準備錯誤。 |
| 規格與核准版本一致 | 核准紀錄含使用者原話；規格雜湊為 `c2811c62924026e09c3cd41985d7fc84a034574c`，與目前內容一致；基準至受審 SHA 未修改規格。 |
| 資料來源宣告符合程式碼 | 測試使用自建 fixture repo、fake runner 與 XML 樣本，符合全部 fake 的核准範圍；不代表 sandbox／real 整合已驗證。 |
| 測試清單完整 | AST 掃描得到 89 個測試方法，與測試清單及兩份紅燈紀錄的集合完全相同。 |
| 紅燈後測試是否削弱 | T 之後沒有 commit 修改測試目錄或清單；無新增、改名方法或削弱斷言的變更。 |

**額外高風險核對**

- **紅燈逐筆比對：符合。** 本次重新解析兩份原始紀錄，原始結果列、錯誤區塊、回放證據及清單皆為相同的 89 筆；結果類型、例外類型、腳本路徑及正規化後訊息全文全部一致。83 筆缺少 `ac_trace.py`，6 筆缺少 `junit_runner.py`。`compare-red.py` 的訊息正規化只替換兩個 worktree 絕對路徑；時間戳未參與比較。比對報告有 89 列，結論一致。
- **完整性檢查：前後各執行一次。** [`execute()`](/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/ac_trace.py:397) 在測試指令前後分別取得 HEAD 與 status；HEAD 改變、追蹤檔修改及 Git 可見的未追蹤檔會造成非正式證據並失敗。  
  但不能宣稱「`.scratch/` 以外所有變動都會擋下」：目前依設計使用一般 `git status`，其他被 ignore 的檔案不在其檢查範圍。這是現有指定檢查方式的保證限制，本次未建立 fixture 實測此反例。
- **ACT_S08_6 trailer：靜態核對符合。** 同一次 `git log` 輸出按 commit 分段，從同一 commit 的有效 trailer 取得唯一且非空的 Phase、Reviewed-SHA，再核對紅燈 commit 的 Phase。既有測試包含兩種空行分隔、缺少 Phase、Phase 不符及物件不存在；本次未重跑這些會寫入 fixture 的測試。
- **Windows：未驗證。** 程式有 Windows 雙引號分支、Path 路徑處理及 UTF-8 stdout／stderr 設定，測試包含空白路徑、CRLF、`PYTHONIOENCODING=ascii`；這些不能代替 Windows `shell=True`、反斜線路徑及 cp950 主控台實測。

**p1 完成條件核對**

1. **變更範圍符合：** 差異為 `bdd-acceptance/tools/` 下 24 個檔案，不含 `acceptance-spec.md`。
2. **凍結要求符合：** T=`0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f` 之後，測試與清單沒有任何 commit 變更。
3. **紀錄齊備，但目前不能核定完成：** 七份指定紀錄均存在，紅燈比對一致。T8-1 記載 unittest 89 測通過、完整驗收通過、既有模擬檢查 68 過 0 敗；保存的完整驗收報告綁定受審 SHA，列出 53／53 通過。然而問題 1、2 尚未解決。

**本次驗證結果**

- 實際執行 `PYTHONDONTWRITEBYTECODE=1 python3 …/ac_trace.py --coverage-only`，帶齊規格、核准紀錄、清單與測試目錄，不給 `--report`：結束碼 0，53 案例、89 列，無發現。這只代表 ID 對照。
- 實際重新解析紅燈紀錄、回放、清單及 AST：集合一致，訊息差異 0 筆。
- 回放所載兩支外部工具的內容雜湊與目前檔案相符。
- 18 個 Python 檔案語法解析成功；`git diff --check` 通過；11 個階段 commit 的必要 trailer 可解析。
- 記憶體補驗確認問題 1。未寫入補驗檔或覆寫原始證據。
- 未重跑 unittest、完整 `--run` 或 `sim-v0.6.sh`：它們會建立 fixture／執行產物，超出本輪唯讀界線。上述正式執行結果來自本次讀取的保存紀錄，不是本輪重跑結果。

**未驗證與未決事項**

- **S09「例外列在報告最前面」仍為未決衝突。** 本輪依已核定安排採 ACT_S05_1 與設計 6.6，例外為第三段；測試只核對例外區，沒有驗證「最前面」。不得將兩種要求同時列為已符合。
- PHPUnit 真實輸出、Windows 實機、真實專案試跑、實際 squash 後的整合分支驗證，以及 p2 模板檢查均未由本輪驗證。
- 依已核定契約，JUnit `type`、`message` 只取屬性。本次讀取既有樣本確認 Jest、PHPUnit 的 failure 內文不會成為訊息摘要。這符合目前計畫，但不能宣稱所有框架的失敗原因摘要都完整保留。

**試跑觀察**

- T8-1 記載 zsh 首次未拆開 53 個 ID，結束碼 2、未產生報告；改用陣列後成功。可在操作說明補充陣列展開方式。
- 本輪 shell heredoc 因唯讀環境無法建立暫存檔而未執行，改用不寫檔的 `python3 -c` 完成相同核對。
- Git 命令曾輸出 xcrun 暫存快取建立失敗訊息；所引用的 Git 查詢仍回傳 0 並取得結果，未提升權限。

審查結論：需修正

