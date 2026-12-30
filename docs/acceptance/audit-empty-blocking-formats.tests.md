# 測試清單：審計報告空值 [阻塞] 常見寫法豁免與反繞過（AEBF）

| 案例 ID | 測試識別 | 原始檔 |
|---|---|---|
| AEBF_S01_1 | test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_1_list_category_empty_placeholders | tests/test_audit_empty_blocking_formats_bdd.py |
| AEBF_S01_2 | test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S01_2_parenthesized_empty_placeholders | tests/test_audit_empty_blocking_formats_bdd.py |
| AEBF_S02_1 | test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_1_markdown_table_empty_blocking_rows | tests/test_audit_empty_blocking_formats_bdd.py |
| AEBF_S02_2 | test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S02_2_section3_single_line_negation_statements | tests/test_audit_empty_blocking_formats_bdd.py |
| AEBF_S03_1 | test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S03_1_anti_bypass_rejects_substantive_blocking_and_body | tests/test_audit_empty_blocking_formats_bdd.py |
| AEBF_S03_2 | test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S03_2_verdict_fix_rejects_empty_blocking_formats | tests/test_audit_empty_blocking_formats_bdd.py |
| AEBF_S04_1 | test_audit_empty_blocking_formats_bdd.AuditEmptyBlockingFormatsBddTests::test_AEBF_S04_1_syntax_shellcheck_and_selftest_pass | tests/test_audit_empty_blocking_formats_bdd.py |
