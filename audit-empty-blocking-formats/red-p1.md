# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_audit_empty_blocking_formats_bdd.py tests
- 開始：2026-12-31T00:30:47.635+08:00
- 結束：2026-12-31T00:30:53.836+08:00
- 測試指令結束碼：1
- HEAD：7d439cbe0c38b8c70112baa34269289332952f41
- 規格：docs/acceptance/audit-empty-blocking-formats.md
- 規格雜湊：2e6a52326c685d268cb39f8788cbc200272c1066
- 核准紀錄版本：v2
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：7d439cbe0c38b8c70112baa34269289332952f41
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p1/.scratch/ac-runs/08812830

## 紅燈結果

- AEBF_S01_1｜test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_1_list_category_empty_placeholders｜failure｜AssertionError｜1 != 0 : cat_problem ('- [阻塞] 問題：無') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\n'
- AEBF_S01_2｜test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_2_parenthesized_empty_placeholders｜failure｜AssertionError｜1 != 0 : paren_fw_wu ('- [阻塞]（無）') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\n'
- AEBF_S02_1｜test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_1_markdown_table_empty_blocking_rows｜failure｜AssertionError｜1 != 0 : tbl_basic_wu failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 12\n'
- AEBF_S02_2｜test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_2_section3_single_line_negation_statements｜failure｜AssertionError｜1 != 0 : neg_benlun_wu ('本輪無 [阻塞] 項。') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\n'

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "7d439cbe0c38b8c70112baa34269289332952f41", "spec_path": "docs/acceptance/audit-empty-blocking-formats.md", "spec_hash": "2e6a52326c685d268cb39f8788cbc200272c1066", "approval_version": "v2", "cases": {"AEBF_S01_1": [{"test": "test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_1_list_category_empty_placeholders", "result": "failure", "type": "AssertionError", "message": "1 != 0 : cat_problem ('- [阻塞] 問題：無') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\\n'"}], "AEBF_S01_2": [{"test": "test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_2_parenthesized_empty_placeholders", "result": "failure", "type": "AssertionError", "message": "1 != 0 : paren_fw_wu ('- [阻塞]（無）') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\\n'"}], "AEBF_S02_1": [{"test": "test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_1_markdown_table_empty_blocking_rows", "result": "failure", "type": "AssertionError", "message": "1 != 0 : tbl_basic_wu failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 12\\n'"}], "AEBF_S02_2": [{"test": "test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_2_section3_single_line_negation_statements", "result": "failure", "type": "AssertionError", "message": "1 != 0 : neg_benlun_wu ('本輪無 [阻塞] 項。') failed: rc=1, stderr='Error: audit pass conflicts with blocking item at line 10\\n'"}]}, "tool": {"path": "/Users/eason/playground/workflow-p1/bdd-acceptance/tools/ac_trace.py", "commit": "7d439cbe0c38b8c70112baa34269289332952f41", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
