# 測試清單模板

使用方式：複製「測試清單骨架」到專案的 `docs/acceptance/<topic>.tests.md`（與規格同目錄）。測試清單是「本次預期執行的測試」的唯一來源，`ac_trace.py` 用它與 JUnit 結果逐筆核對。它不屬於核准範圍，修改不需要使用者再次核准，由審查檢查是否完整。

填寫規則（`ac_trace.py` 實際行為）：

- 表格欄位依序為：案例 ID｜測試識別｜原始檔。第一欄不符合案例 ID 格式的列（表頭、分隔列、說明文字）會略過。
- 測試識別為 `<classname>::<name>`，以第一個 `::` 切開：`classname` 與 `name` 取自 JUnit 結果（pytest／unittest 為模組與類別、PHPUnit 為類別、Jest 為 describe 路徑、Go 為 package），`name` 必須出現在原始檔內。
- 原始檔為相對於 git toplevel 的路徑。
- 一個案例可以有多列；一個測試涵蓋多個案例時，每個案例各一列。自動化手段為「人工」的案例不需要列。
- 規格中的非人工案例沒有任何一列，或名稱含案例 ID 的測試沒有登記，完整驗收都會判定失敗；規格沒有的案例 ID 會被標為孤兒 ID。

## 測試清單骨架

````markdown
# 測試清單：<主題>（<PREFIX>）

| 案例 ID | 測試識別 | 原始檔 |
|---|---|---|
| <PREFIX>_S01_1 | <classname>::<name> | <原始檔相對路徑> |
````

## 範例（INV）

下面的區塊會被 `template-check.py` 取出；它會依這些列在 fixture repo 產生含有對應測試名稱的原始檔，再執行 `ac_trace.py --coverage-only`。

````ac-example
# 測試清單：INV 範例

| 案例 ID | 測試識別 | 原始檔 |
|---|---|---|
| INV_S01_1 | test_overdue.OverdueTests::test_INV_S01_1_day_after_due_is_overdue | tests/test_overdue.py |
| INV_S01_2 | test_overdue.OverdueTests::test_INV_S01_2_due_day_is_not_overdue | tests/test_overdue.py |
| INV_S02_1 | test_overdue.OverdueTests::test_INV_S02_1_bad_date_format_rejected | tests/test_overdue.py |
| INV_S03_1 | test_cli.CliTests::test_INV_S03_1_cli_reports_overdue | tests/test_cli.py |
````
