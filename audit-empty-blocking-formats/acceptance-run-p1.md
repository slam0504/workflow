# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 7 個（規格共 7 個案例，核准例外 0 個）：通過 7 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_audit_empty_blocking_formats_bdd.py tests
- 開始：2026-12-31T00:43:00.733+08:00
- 結束：2026-12-31T00:43:07.098+08:00
- 測試指令結束碼：0
- HEAD：b18873b08d9e1451e228afc6de3c77ec8f496bb2
- 規格：docs/acceptance/audit-empty-blocking-formats.md
- 規格雜湊：2e6a52326c685d268cb39f8788cbc200272c1066
- 核准紀錄版本：v2
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：b18873b08d9e1451e228afc6de3c77ec8f496bb2
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p1/.scratch/ac-runs/a7791756

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 7d439cbe0c38b8c70112baa34269289332952f41 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_audit_empty_blocking_formats_bdd.py | 18 ++++++++++++++++++
     1 file changed, 18 insertions(+)

### 以 fake 通過

- AEBF_S01_1｜通過｜預期：`- [阻塞] 問題：無`、`- **[阻塞] 項目**：無`、`- [阻塞] 阻塞項目：無`、`- [阻塞] 清單：無`、`- [阻塞] 項：無` 執行 `check-artifacts.sh audit` 皆回傳 exit `0`｜關鍵斷言：tests/test_audit_empty_blocking_formats_bdd.py:147 # AC-ASSERT: AEBF_S01_1 [阻塞] with optional category noun + empty keyword exits 0 under 審計結論：通過｜紅燈證據：/Users/eason/playground/workflow-records/audit-empty-blocking-formats/red-p1.md｜紅燈 commit 7d439cbe0c38b8c70112baa34269289332952f41｜規格雜湊 2e6a52326c685d268cb39f8788cbc200272c1066｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_1_list_category_empty_placeholders｜AssertionError｜1 != 0 : cat_problem ('- [阻塞] 問題：無') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\n'
    - 測試 test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_1_list_category_empty_placeholders｜tests/test_audit_empty_blocking_formats_bdd.py:126｜通過｜資料模式：fake
- AEBF_S01_2｜通過｜預期：`- [阻塞]（無）`、`- [阻塞](無)`、`- **[阻塞]**（無）`、`- [阻塞] (none)`、`- [阻塞]（無阻塞問題）` 執行 `check-artifacts.sh audit` 皆回傳 exit `0`｜關鍵斷言：tests/test_audit_empty_blocking_formats_bdd.py:175 # AC-ASSERT: AEBF_S01_2 [阻塞] followed by parenthesized empty keyword exits 0 under 審計結論：通過｜紅燈證據：/Users/eason/playground/workflow-records/audit-empty-blocking-formats/red-p1.md｜紅燈 commit 7d439cbe0c38b8c70112baa34269289332952f41｜規格雜湊 2e6a52326c685d268cb39f8788cbc200272c1066｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_2_parenthesized_empty_placeholders｜AssertionError｜1 != 0 : paren_fw_wu ('- [阻塞]（無）') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\n'
    - 測試 test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_2_parenthesized_empty_placeholders｜tests/test_audit_empty_blocking_formats_bdd.py:154｜通過｜資料模式：fake
- AEBF_S02_1｜通過｜預期：表格列欄位分別為 `[阻塞]`／`無`、`**[阻塞]**`／`None`、`[阻塞]`／`無（本輪無阻塞）`、`[阻塞]`／`無`／`—` 時，執行 `check-artifacts.sh audit` 皆回傳 exit `0`｜關鍵斷言：tests/test_audit_empty_blocking_formats_bdd.py:219 # AC-ASSERT: AEBF_S02_1 Section 3 Markdown table [阻塞] empty row exits 0 under 審計結論：通過｜紅燈證據：/Users/eason/playground/workflow-records/audit-empty-blocking-formats/red-p1.md｜紅燈 commit 7d439cbe0c38b8c70112baa34269289332952f41｜規格雜湊 2e6a52326c685d268cb39f8788cbc200272c1066｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_1_markdown_table_empty_blocking_rows｜AssertionError｜1 != 0 : tbl_basic_wu failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 12\n'
    - 測試 test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_1_markdown_table_empty_blocking_rows｜tests/test_audit_empty_blocking_formats_bdd.py:182｜通過｜資料模式：fake
- AEBF_S02_2｜通過｜預期：`本輪無 [阻塞] 項。`、`無 [阻塞] 問題。`、`未發現 [阻塞] 項目。`、`本輪未發現任何 [阻塞] 項。`、`- 本輪無 [阻塞] 項。` 執行 `check-artifacts.sh audit` 皆回傳 exit `0`｜關鍵斷言：tests/test_audit_empty_blocking_formats_bdd.py:246 # AC-ASSERT: AEBF_S02_2 Section 3 single-line negation statement exits 0 under 審計結論：通過｜紅燈證據：/Users/eason/playground/workflow-records/audit-empty-blocking-formats/red-p1.md｜紅燈 commit 7d439cbe0c38b8c70112baa34269289332952f41｜規格雜湊 2e6a52326c685d268cb39f8788cbc200272c1066｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_2_section3_single_line_negation_statements｜AssertionError｜1 != 0 : neg_benlun_wu ('本輪無 [阻塞] 項。') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\n'
    - 測試 test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_2_section3_single_line_negation_statements｜tests/test_audit_empty_blocking_formats_bdd.py:226｜通過｜資料模式：fake
- AEBF_S03_1｜通過｜預期：`- [阻塞] 問題：缺少參數驗證`、`- [阻塞]（無）但缺整合測試`、表格列 `[阻塞]` 對應 `缺少參數驗證`、表格列 `[阻塞]`／`無`／`缺少整合測試`、`本輪無 [阻塞] 項，但 [阻塞] 缺測試`、`存在 1 個 [阻塞] 項`、`- [阻塞] 問題：無` 緊接無縮排 `缺少核心驗證` 皆回傳非 `0` 且 stderr 含 `Error:`｜關鍵斷言：tests/test_audit_empty_blocking_formats_bdd.py:295 # AC-ASSERT: AEBF_S03_1 anti-bypass sample exits non-zero with Error: on stderr｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S03_1_anti_bypass_rejects_substantive_blocking_and_body｜tests/test_audit_empty_blocking_formats_bdd.py:253｜通過｜資料模式：fake
- AEBF_S03_2｜通過｜預期：`- [阻塞] 問題：無` 與 `- [阻塞]（無）` 搭配 `審計結論：需修正` 執行 `check-artifacts.sh audit` 皆回傳非 `0` 且 stderr 含 `Error:`｜關鍵斷言：tests/test_audit_empty_blocking_formats_bdd.py:326 # AC-ASSERT: AEBF_S03_2 empty [阻塞] format under 審計結論：需修正 exits non-zero with Error: on stderr｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S03_2_verdict_fix_rejects_empty_blocking_formats｜tests/test_audit_empty_blocking_formats_bdd.py:307｜通過｜資料模式：fake
- AEBF_S04_1｜通過｜預期：`/bin/bash -n`、`shellcheck -S warning`（對 `check-artifacts.sh`）與 `bash teamwork-workflow/tests/selftest.sh` 全數以 exit `0` 通過｜關鍵斷言：tests/test_audit_empty_blocking_formats_bdd.py:382 # AC-ASSERT: AEBF_S04_1 static check and regression suite exits 0｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S04_1_syntax_shellcheck_and_selftest_pass｜tests/test_audit_empty_blocking_formats_bdd.py:338｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
