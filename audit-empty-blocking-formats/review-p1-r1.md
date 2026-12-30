本輪發現兩項反繞過缺陷，依草案 §4.4 第一層「規格未達」判定需修正。

基準 SHA：fa0ce7a6c2a11737dab72aa02cbfc232c6b04e03
受審 SHA：05bd944392dedbcfa93235259d613b9af24765e4

**問題清單**

1. **[阻塞] 表格空值列未檢查緊接的實質本文。**  
   `teamwork-workflow/skill/scripts/check-artifacts.sh:475` 的表格豁免只檢查當列；`:610` 直接採用結果，沒有清單與否定敘述使用的 `has_raw_body_after` 檢查。以下問題清單搭配有效四章節、AC 證據及通過結論時，受審版原始 AWK 檢核回傳 **exit 0、stderr 空白**；基準版回傳 **exit 1**：

   ```text
   | 類別 | 說明 |
   |---|---|
   | [阻塞] | 無 |
   缺少核心驗證
   ```

   這違反 `docs/acceptance/audit-empty-blocking-formats.md:66`「借新格式夾帶實質阻塞或緊接無縮排文字行一律拒絕」。現有測試只涵蓋清單空值後續本文，未涵蓋表格後續本文（`tests/test_audit_empty_blocking_formats_bdd.py:269`）。應補上表格的後續本文檢查及對應拒絕測試。

2. **[阻塞] 共用空值解析器允許夾帶實質問題的附註與尾句。**  
   `teamwork-workflow/skill/scripts/check-artifacts.sh:453`–`:455` 只檢查括號位置與結尾，未限制括號內文；`:430` 則允許空值關鍵字加句號後接任意文字。新表格與分類詞格式分別透過 `:473`、`:527` 使用這些規則，造成以下兩個反例均被放行：

   ```text
   | 類別 | 說明 |
   |---|---|
   | [阻塞] | 無（缺少核心驗證） |
   ```

   ```text
   - [阻塞] 問題：無。缺少核心驗證
   ```

   實測兩例均為：**基準版 exit 1；受審版 exit 0、stderr 空白**。這違反規格 `docs/acceptance/audit-empty-blocking-formats.md:58`–`:66` 的實質問題拒絕契約。應限縮附註與尾句的豁免範圍，保留規格 `:52` 已核准的 `無（本輪無阻塞）`，並新增上述反例測試。

**驗證結果**

- `/bin/bash -n teamwork-workflow/skill/scripts/check-artifacts.sh`：**exit 0**。
- `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/check-artifacts.sh`：**exit 0**。
- `git diff --check <本輪基準> <本輪受審>`：**exit 0**。
- 變更範圍核對：`git diff --name-status` 為兩個新增檔、一個修改檔，與交接紀錄列出的三檔一致；未修改既有測試檔。證據：`/Users/eason/playground/workflow-records/audit-empty-blocking-formats/handoff-p1.md:5`。
- 唯讀重播：以 `python3 -B -c` 從測試 AST 讀取樣本，將腳本內原始 AWK 程式交給 `/usr/bin/awk`，透過 stdin 輸入完整報告，設定 `LC_ALL=C`。**39 個既有樣本全部符合預期**；上述三個新增反例均錯誤回傳 exit 0。此為解析器實測，未冒稱完整 CLI 驗收。
- 保存證據核對：`.scratch/ac-runs/97713570/junit.xml:3` 記載 **7 tests、0 failures、0 errors、0 skipped**，與交接相符；這是既有執行紀錄。
- 紅燈 commit 是受審版祖先；紅燈至受審版的測試及清單 `git diff --exit-code`：**exit 0，無差異**。規格 `git hash-object` 結果也與 `acceptance-approval-v2.md:8` 相符。
- 最後 `git status --porcelain`：**exit 0、無輸出**。

**未驗證項目與原因**

- 未重跑 `bash teamwork-workflow/tests/selftest.sh`：腳本會建立、修改及刪除暫存檔，見 `teamwork-workflow/tests/selftest.sh:88`–`:93`，不符合本輪嚴格唯讀限制。交接所列 PASS=235、FAIL=0 未於本輪獨立重現。
- 未重跑 BDD unittest、`junit_runner.py` 或 `ac_trace.py --run`：測試會寫入 fixture，執行器會產出報告；見 `tests/test_audit_empty_blocking_formats_bdd.py:110`–`:114`、`:143`。
- 未連線核實遠端推送狀態；僅確認本機 HEAD 與本機遠端追蹤分支相符。

**試跑觀察**

首次使用 heredoc 執行唯讀探測時，shell 嘗試建立暫存檔而遭拒，exit 1；改以 `python3 -B -c` 後完成記憶體內探測。未要求提高權限，也未修改檔案。

審查結論：需修正

