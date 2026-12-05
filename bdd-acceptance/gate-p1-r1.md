# 整合者閘門 第 1 輪：bdd-acceptance-p1（凍結測試名稱前）

- 受核對：p1 分支 `f9a3dd38d8c0a4bfde15357006a5c29b78d403aa`、`assert-map-p1.md`（`90eb72d`）、規格 `99fec75`、規劃書 `bdd-acceptance-plan-v2`（`07be5bd`）
- 方式：sonnet subagent 唯讀逐列核對（147 個子項、86 個測試方法），整合者親自複核標「已複核」的項目
- 結論：**不通過**，有缺口；`T` 尚未確定，Step 9 不得執行

## 一致的部分
- 測試清單 86 列 = 實際 `test_` 方法 86 個，集合相同、無重複；53 個案例都至少一列。
- 規劃書點名的測試都存在（S07_5、S08_6 三個、S02_4 七個、Review Focus 1–5）。
- 對照表引用的行號都落在對應方法內（經輔助函式的 S02_4、S05_6、S11 除外，對照表已註明）。

## 缺口（依嚴重度）
| # | 案例 | 問題 | 位置 | 狀態 |
|---|---|---|---|---|
| 1 | ACT_S04_3 | 缺：規格要求「規格路徑」，沒有斷言 | `test_run_source.py:155-176` | 已複核 |
| 2 | ACT_S08_5 | 過弱：`assertIn(SRC)` 在證據表本來就成立，沒有列出差異檔也會通過 | `test_red_binding.py:95` | 已複核 |
| 3 | ACT_S08_6 | 對應不實：`trailer_gap=True` 時被隔開的是 `Phase`，`Reviewed-SHA` 仍讀得到，沒有測到「`Reviewed-SHA` 被空行隔開而讀不到」 | `test_red_binding.py:111-115`、helpers `squash_into_integration` | 已複核 |
| 4 | ACT_S04_3 | 過弱：`v1`、`受測工作目錄之外`、`開始`／`結束` 只檢查字樣，沒檢查值 | `test_run_source.py:165-176` | 已複核 |
| 5 | ACT_S11_1–4 | 標記 ID 寫成 `ACT_S11`，與案例 ID 不符，屬交付證據缺口（ACT_S10_2 明定缺標記不因此使驗收失敗，所以不能斷言 Task 8 會失敗；使用者 2026-12-06 更正） | `test_formats.py:42,46,48` | 已複核 |
| 6 | ACT_S03_4 | 過弱：只檢查測試識別出現，沒有檢查標成重複 | `test_run_source.py:79,96` | subagent |
| 7 | ACT_S05_8 | 過弱：只斷言整體結束碼 1，無法分辨兩種 skip 是否各自讓案例未通過 | `test_run_matching.py:148-150` | subagent |
| 8 | ACT_S05_6 | 過弱：第 108–117 行已使用 `INV_S03_1`／`INV_S03_12`，但兩個案例都有登記測試，錯誤的前綴配對（`INV_S03_12…` 被歸給 `INV_S03_1`）不會讓測試失敗。只替換 fixture ID 不足，須讓錯誤配對確實造成失敗（使用者 2026-12-06 更正描述） | `test_run_matching.py:108-117` | subagent |
| 9 | ACT_S08_3 | 過弱：「紅燈」字樣在證據表本來就有 | `test_red_binding.py:73` | subagent |
| 10 | ACT_S01_2 | 過弱：樣本同時有 failure 與 error，無法分辨是否兩種都算 | `test_junit_runner.py:49-55` | subagent |
| 11 | ACT_S02_1 | 過弱：`assertIn("原始碼")` 太寬 | `test_coverage.py:43` | subagent |
| 12 | ACT_S02_3 | 過弱：沒有要求該行指出「找不到」 | `test_coverage.py:78,90` | subagent |
| 13 | S02_4、S05_6 | 標記在輔助函式內，不在各方法內 | `test_coverage.py:115-117`、`test_run_matching.py:123` | subagent |

## 不列為缺口，記錄待決
- 規格內部不一致：S09 Gherkin 寫「例外列在報告最前面」，ACT_S05_1 表格的段落順序中「核准例外」是第三段。測試依表格。改規格需要重新核准。
- S11 Gherkin 寫 `--run`，規劃書刻意用 `--run --regression`。
- ACT_S02_4 補充格式檢查只要求同一行含欄位名稱與「缺少／空白」（低）。
- `test_report.py:50` 的 fixture 字串含 `# AC-ASSERT: INV_S01_1`，前綴是 INV，不影響 ACT 案例的標記擷取。

## 未核對
- 沒有執行測試；斷言面對真正的 `ac_trace.py` 是否可行，要等實作後才知道。
- 沒讀 `sample_suite/*.py` 與設計文件。

## 使用者核定（2026-12-06）
- 修正清單與新增呈現約定核准，併入規劃書 v4.2；S04_3、S05_8 的驗證方式依核定補強（見規劃書）。
- S08_6：新增真正讀不到 `Reviewed-SHA` 的情境，用 `git interpret-trailers --parse` 的結果確認測試前提；保留現有情境並修正註解。
- S01_2：只有 failure、只有 error 各一個測試，各自確認 XML 含對應結果且沒有另一種，再核對結束碼。
- S11、S02_4、S05_6：標記用完整案例 ID 並放在方法內，對應實際驗證該要求的斷言或輔助函式呼叫。
- S09 本輪不改規格，記入未決事項；ACT_S02_4 補充格式檢查維持既有強度。
- 這是修訂與派工授權，不是修正通過；`T` 未確定，Step 9、Task 3 暫停，待第 2 輪閘門。
