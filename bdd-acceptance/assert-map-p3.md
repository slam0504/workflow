# 斷言對照表：bdd-acceptance-p3（per-case，S12–S22 全部 80 個案例 + 3 個修改的既有案例，共 83 個案例）

規格每個案例的「預期結果」拆成子項，對應到測試識別與實際斷言所在檔案與精確行號（同時列出 `AC-ASSERT` 標記行與實際 `self.assert*` 敘述行；若斷言位於輔助函式內，則同時指向方法內呼叫行／標記行與輔助函式內實際的斷言行號）。沒有對應斷言的子項標「缺」。

- 對照的 worktree 狀態：`/Users/eason/playground/workflow-bdd-p3`（基底 `bfa28141cdbf4efa42e0098d7cb1aeb3c5ad2828` + M5 前半段 `test_red_fingerprint.py`、`test_partial.py`、`test_verify_chain.py`）
- 測試識別格式：`<模組>.<類別>::<方法>`

---

## 修改的既有案例（3 個）

## ACT_S02_4

預期結果：失敗；報告列出該案例 ID 並標「核准後被修改」

（分兩區：先列修改後的原案例要求，再列保留不改的補充格式檢查）

| 子項 | 測試識別與行號 |
|---|---|
| 【原案例要求】案例指紋與核准紀錄的指紋表不符 → 失敗（結束碼 1、`結論：不通過`） | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_spec_changed_after_approval`（`test_coverage.py` 標記行 97，斷言行 98–99） |
| 【原案例要求】報告列出該案例 ID 並標「核准後被修改」（且未修改案例不標示） | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_spec_changed_after_approval`（`test_coverage.py` 標記行 100，斷言行 101–102） |
| 【補充格式檢查】必填欄位「版本」缺少或空白 → 結束碼 2 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_version`（`test_coverage.py` 標記行 118、呼叫行 119；斷言在 `_check_missing_field` 行 111） |
| 【補充格式檢查】必填欄位「版本」缺少或空白 → 輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_version`（`test_coverage.py` 標記行 118、呼叫行 119；斷言在 `_check_missing_field` 行 112） |
| 【補充格式檢查】必填欄位「規格路徑」缺少或空白 → 結束碼 2 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_path`（`test_coverage.py` 標記行 122、呼叫行 123；斷言在 `_check_missing_field` 行 111） |
| 【補充格式檢查】必填欄位「規格路徑」缺少或空白 → 輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_path`（`test_coverage.py` 標記行 122、呼叫行 123；斷言在 `_check_missing_field` 行 112） |
| 【補充格式檢查】必填欄位「規格 commit」缺少或空白 → 結束碼 2 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_commit`（`test_coverage.py` 標記行 126、呼叫行 127；斷言在 `_check_missing_field` 行 111） |
| 【補充格式檢查】必填欄位「規格 commit」缺少或空白 → 輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_commit`（`test_coverage.py` 標記行 126、呼叫行 127；斷言在 `_check_missing_field` 行 112） |
| 【補充格式檢查】必填欄位「規格雜湊」缺少或空白 → 結束碼 2 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_hash`（`test_coverage.py` 標記行 130、呼叫行 131；斷言在 `_check_missing_field` 行 111） |
| 【補充格式檢查】必填欄位「規格雜湊」缺少或空白 → 輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_hash`（`test_coverage.py` 標記行 130、呼叫行 131；斷言在 `_check_missing_field` 行 112） |
| 【補充格式檢查】必填欄位「核准日期」缺少或空白 → 結束碼 2 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_approved_on`（`test_coverage.py` 標記行 134、呼叫行 135；斷言在 `_check_missing_field` 行 111） |
| 【補充格式檢查】必填欄位「核准日期」缺少或空白 → 輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_approved_on`（`test_coverage.py` 標記行 134、呼叫行 135；斷言在 `_check_missing_field` 行 112） |
| 【補充格式檢查】必填欄位「使用者原話」缺少或空白 → 結束碼 2 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_user_quote`（`test_coverage.py` 標記行 138、呼叫行 139；斷言在 `_check_missing_field` 行 111） |
| 【補充格式檢查】必填欄位「使用者原話」缺少或空白 → 輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_user_quote`（`test_coverage.py` 標記行 138、呼叫行 139；斷言在 `_check_missing_field` 行 112） |
| 【補充格式檢查】必填欄位「核准範圍」缺少或空白 → 結束碼 2 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_scope`（`test_coverage.py` 標記行 142、呼叫行 143；斷言在 `_check_missing_field` 行 111） |
| 【補充格式檢查】必填欄位「核准範圍」缺少或空白 → 輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_scope`（`test_coverage.py` 標記行 142、呼叫行 143；斷言在 `_check_missing_field` 行 112） |

## ACT_S08_2

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 「新增」案例沒有紅燈報告 → 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_2_no_red_report`（`test_red_binding.py` 標記行 45、斷言行 46–48；變體迴圈標記行 72、斷言行 73–75；error 可採用標記行 78、斷言行 79–80） |
| 紅燈報告重算出的案例指紋與指紋表不同 → 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_2_red_spec_hash_differs`（`test_red_binding.py` 標記行 89，斷言行 90–92） |

## ACT_S08_5

預期結果：成功；報告列出 `Reviewed-SHA` 到 `HEAD` 之間這些測試檔的 `git diff --stat`

| 子項 | 測試識別與行號 |
|---|---|
| 可追溯但測試檔在 `Reviewed-SHA` 與 `HEAD` 不同 → 成功 | `test_red_binding.RedBindingTests::test_ACT_S08_5_integration_test_file_changed`（`test_red_binding.py` 標記行 123，斷言行 124–125） |
| 報告列出 `Reviewed-SHA` 到 `HEAD` 之間這些測試檔的 `git diff --stat`（含檔案行、摘要行與 `Reviewed-SHA` 完整 SHA） | `test_red_binding.RedBindingTests::test_ACT_S08_5_integration_test_file_changed`（`test_red_binding.py` 標記行 126，斷言行 127–129） |

---

## 新增案例：ACT_S12–ACT_S22（80 個）

## ACT_S12_1

預期結果：不被當成案例：`--coverage-only` 成功，不報案例 ID 重複，也不要求這些列有測試

| 子項 | 測試識別與行號 |
|---|---|
| `--coverage-only` 成功 | `test_spec_sections.SpecSectionTests::test_ACT_S12_1_non_scenario_table_rows_ignored`（`test_spec_sections.py` 標記行 43，斷言行 44–45） |
| 不報案例 ID 重複 | `test_spec_sections.SpecSectionTests::test_ACT_S12_1_non_scenario_table_rows_ignored`（`test_spec_sections.py` 標記行 46，斷言行 50） |
| 不被當成案例，也不要求這些列有測試 | `test_spec_sections.SpecSectionTests::test_ACT_S12_1_non_scenario_table_rows_ignored`（`test_spec_sections.py` 標記行 46，斷言行 47–49） |

## ACT_S12_2

預期結果：結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 案例 ID 的情境編號與所在情境區段 ID 不同 → 結束碼 2（無 Traceback） | `test_spec_sections.SpecSectionTests::test_ACT_S12_2_case_scenario_mismatch`（`test_spec_sections.py` 標記行 57，斷言行 58–59） |

## ACT_S12_3

預期結果：結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 情境區段內沒有 Gherkin 區塊 → 結束碼 2（無 Traceback） | `test_spec_sections.SpecSectionTests::test_ACT_S12_3_scenario_missing_gherkin`（`test_spec_sections.py` 標記行 74，斷言行 75–76） |

## ACT_S12_4

預期結果：各自結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 同一案例 ID 出現兩次 → 結束碼 2（無 Traceback） | `test_spec_sections.SpecSectionTests::test_ACT_S12_4_duplicate_case_id`（`test_spec_sections.py` 標記行 85，斷言行 86–87） |
| 同一情境 ID 出現兩次 → 結束碼 2（無 Traceback） | `test_spec_sections.SpecSectionTests::test_ACT_S12_4_duplicate_scenario_id`（`test_spec_sections.py` 標記行 107，斷言行 108–109） |

## ACT_S12_5

預期結果：各自結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 情境區段一開始就沒有任何案例列 → 結束碼 2（無 Traceback） | `test_spec_sections.SpecSectionTests::test_ACT_S12_5_no_rows`（`test_spec_sections.py` 標記行 128，斷言行 129–130） |
| 情境區段移除了最後一列 → 結束碼 2（無 Traceback） | `test_spec_sections.SpecSectionTests::test_ACT_S12_5_last_row_removed`（`test_spec_sections.py` 標記行 140，斷言行 141–142） |

## ACT_S12_6

預期結果：各自結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 非情境區段名稱重複 → 結束碼 2（無 Traceback） | `test_spec_sections.SpecSectionTests::test_ACT_S12_6_duplicate_section_name`（`test_spec_sections.py` 標記行 152，斷言行 153–154） |
| 有區段取名為「開頭」 → 結束碼 2（無 Traceback） | `test_spec_sections.SpecSectionTests::test_ACT_S12_6_section_named_preamble`（`test_spec_sections.py` 標記行 164，斷言行 165–166） |

## ACT_S13_1

預期結果：其餘案例不出現在「本版差異」，指紋與「核准於」和前一版相同

| 子項 | 測試識別與行號 |
|---|---|
| 同一情境新增一列 → 其餘案例不出現在「本版差異」，指紋與「核准於」和前一版相同 | `test_fingerprint.FingerprintTests::test_ACT_S13_1_row_added`（`test_fingerprint.py` 標記行 235、呼叫行 240；斷言在行 232、236–239 及 `_assert_unchanged` 行 206–212） |
| 同一情境移除一列 → 其餘案例不出現在「本版差異」，指紋與「核准於」和前一版相同 | `test_fingerprint.FingerprintTests::test_ACT_S13_1_row_removed`（`test_fingerprint.py` 標記行 251、呼叫行 256；斷言在行 248、252–255 及 `_assert_unchanged` 行 206–212） |
| 調換同一情境兩列順序 → 沒有異動，指紋與「核准於」和前一版相同 | `test_fingerprint.FingerprintTests::test_ACT_S13_1_rows_swapped`（`test_fingerprint.py` 標記行 269、呼叫行 271；斷言在行 266、270 及 `_assert_unchanged` 行 206–212） |
| 在最後一個情境後面新增情境 → 原最後情境與其餘案例不出現在「本版差異」，指紋與「核准於」和前一版相同 | `test_fingerprint.FingerprintTests::test_ACT_S13_1_scenario_appended_after_last`（`test_fingerprint.py` 標記行 295、呼叫行 299；斷言在行 292、296–298 及 `_assert_unchanged` 行 206–212） |

## ACT_S13_2

預期結果：該情境的全部案例列為 `修改`，其他情境的案例不受影響；Gherkin 區塊內的行一律原樣計入，不當成標題或表格列

| 子項 | 測試識別與行號 |
|---|---|
| 修改情境標題 → 該情境全部案例列為 `修改`，其他情境不受影響 | `test_fingerprint.FingerprintTests::test_ACT_S13_2_title`（`test_fingerprint.py` 標記行 311、呼叫行 313–314；斷言在行 308、312、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 修改 Gherkin 文字 → 該情境全部案例列為 `修改`，其他情境不受影響 | `test_fingerprint.FingerprintTests::test_ACT_S13_2_gherkin`（`test_fingerprint.py` 標記行 328、呼叫行 330–331；斷言在行 325、329、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 修改案例表的表頭列 → 該情境全部案例列為 `修改`，其他情境不受影響 | `test_fingerprint.FingerprintTests::test_ACT_S13_2_header_row`（`test_fingerprint.py` 標記行 348、呼叫行 350–351；斷言在行 345、349、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 修改區段內的其他文字 → 該情境全部案例列為 `修改`，其他情境不受影響 | `test_fingerprint.FingerprintTests::test_ACT_S13_2_other_text`（`test_fingerprint.py` 標記行 365、呼叫行 367–368；斷言在行 362、366、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| Gherkin 區塊內的 `## ` 不當成標題、`|` 行原樣計入（補空白改變指紋） | `test_fingerprint.FingerprintTests::test_ACT_S13_2_fenced_lines_are_verbatim`（`test_fingerprint.py` 標記行 384、斷言行 385；標記行 392、斷言行 389、393、396 及呼叫行 394–395 `_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |

## ACT_S13_3

預期結果：各自只有該案例列為 `修改`

| 子項 | 測試識別與行號 |
|---|---|
| 只修改「描述」欄 → 只有該案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_3_desc`（`test_fingerprint.py` 標記行 413、呼叫行 414；斷言在 `_check_single_column_change` 行 405、408、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 只修改「預期結果」欄 → 只有該案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_3_expected`（`test_fingerprint.py` 標記行 417、呼叫行 418；斷言在 `_check_single_column_change` 行 405、408、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 只修改「類型」欄 → 只有該案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_3_kind`（`test_fingerprint.py` 標記行 421、呼叫行 422；斷言在 `_check_single_column_change` 行 405、408、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 只修改「行為狀態」欄 → 只有該案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_3_status`（`test_fingerprint.py` 標記行 430、呼叫行 431；斷言在 `_check_single_column_change` 行 405、408、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 只修改「自動化手段」欄 → 只有該案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_3_automation`（`test_fingerprint.py` 標記行 438、呼叫行 439；斷言在 `_check_single_column_change` 行 405、408、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 只修改「資料計畫」欄 → 只有該案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_3_data_plan`（`test_fingerprint.py` 標記行 445、呼叫行 446；斷言在 `_check_single_column_change` 行 405、408、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |

## ACT_S13_4

預期結果：前四種各自沒有任何異動；後五種各自把受影響的案例列為 `修改`、受影響的非情境區段列為 `區段修改`

| 子項 | 測試識別與行號 |
|---|---|
| 換行由 LF 改成 CRLF → 沒有任何異動 | `test_fingerprint.FingerprintTests::test_ACT_S13_4_crlf`（`test_fingerprint.py` 標記行 463、呼叫行 465；斷言在行 457、460、464 及 `_assert_unchanged` 行 206–212） |
| 表格欄位前後補半形空格或 Tab → 沒有任何異動 | `test_fingerprint.FingerprintTests::test_ACT_S13_4_cell_padding`（`test_fingerprint.py` 標記行 479、呼叫行 481；斷言在行 476、480 及 `_assert_unchanged` 行 206–212） |
| 區段結尾增減空白行（含半形空格與 Tab 的行）→ 沒有任何異動 | `test_fingerprint.FingerprintTests::test_ACT_S13_4_trailing_blank_lines`（`test_fingerprint.py` 標記行 497、呼叫行 499；斷言在行 491、494、498 及 `_assert_unchanged` 行 206–212） |
| 檔案開頭加上 BOM → 沒有任何異動 | `test_fingerprint.FingerprintTests::test_ACT_S13_4_bom_added`（`test_fingerprint.py` 標記行 512、呼叫行 514；斷言在行 506、509、513 及 `_assert_unchanged` 行 206–212） |
| 欄位文字中間多一個空白 → 受影響案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_4_inner_space`（`test_fingerprint.py` 標記行 525、呼叫行 527–528；斷言在行 522、526、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 區段中間增減空白行 → 受影響情境全部案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_4_blank_line_mid_section`（`test_fingerprint.py` 標記行 545、呼叫行 547–548；斷言在行 542、546、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| Gherkin 區塊內增減空白行 → 受影響情境全部案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_4_blank_line_in_fence`（`test_fingerprint.py` 標記行 562、呼叫行 564–565；斷言在行 559、563、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 換行改為九種其他分隔字元 → 九個非情境區段各自列為 `區段修改`，受影響情境案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_4_other_line_separators`（`test_fingerprint.py` 標記行 590、601，斷言行 587、594–596 及呼叫行 602–603 `_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 欄位前後補全形空白、區段結尾加只含全形空白的行 → 受影響案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_4_fullwidth_space`（`test_fingerprint.py` 標記行 629、呼叫行 631–632；斷言在行 626、630、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |

## ACT_S13_5

預期結果：全部案例列為 `修改`，另列一筆 `區段修改`

| 子項 | 測試識別與行號 |
|---|---|
| 全部案例列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_5_common_modified`（`test_fingerprint.py` 標記行 644、呼叫行 645；斷言在行 641 及 `_assert_modified` 行 217–221） |
| 另列一筆 `區段修改`（共同約定，說明為「全部案例的指紋隨之改變」） | `test_fingerprint.FingerprintTests::test_ACT_S13_5_common_modified`（`test_fingerprint.py` 標記行 644、斷言行 647–650，及呼叫行 651 `_assert_unchanged` 行 206–212） |

## ACT_S13_6

預期結果：相關案例仍列為 `修改`

| 子項 | 測試識別與行號 |
|---|---|
| Gherkin 區塊與案例列之間搬移文字（拼起來完全相同）→ 相關案例仍列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_6_gherkin_to_row`（`test_fingerprint.py` 標記行 734、呼叫行 735–736；前置結構化指紋驗證行 684–727、斷言行 731、737–740、`_assert_modified` 行 217–221、`_assert_unchanged` 行 206–212） |
| 「共同約定」與情境之間搬移文字（拼起來完全相同）→ 相關案例仍列為 `修改` | `test_fingerprint.FingerprintTests::test_ACT_S13_6_common_to_scenario`（`test_fingerprint.py` 標記行 793、呼叫行 794、801；前置結構化指紋驗證行 762–786、斷言行 790、795–800、`_assert_modified` 行 217–221） |

## ACT_S13_7

預期結果：正常輸出，結束碼 0

| 子項 | 測試識別與行號 |
|---|---|
| 規格沒有「共同約定」區段 → 正常輸出、結束碼 0 | `test_fingerprint.FingerprintTests::test_ACT_S13_7_no_common_section`（`test_fingerprint.py` 標記行 807，斷言行 808–809、811、813–814） |

## ACT_S13_8

預期結果：各列一筆 `區段修改`、`區段新增`、`區段移除`；案例全部未變

| 子項 | 測試識別與行號 |
|---|---|
| 開頭內容被修改 → 列一筆 `區段修改`、案例全部未變 | `test_fingerprint.FingerprintTests::test_ACT_S13_8_preamble`（`test_fingerprint.py` 標記行 826、呼叫行 834；斷言行 823、827、829–833、`_assert_unchanged` 行 206–212） |
| 新增一個非情境區段 → 列一筆 `區段新增`、案例全部未變 | `test_fingerprint.FingerprintTests::test_ACT_S13_8_section_added`（`test_fingerprint.py` 標記行 845、呼叫行 853；斷言行 842、846、848–852、`_assert_unchanged` 行 206–212） |
| 移除一個非情境區段 → 列一筆 `區段移除`、案例全部未變 | `test_fingerprint.FingerprintTests::test_ACT_S13_8_section_removed`（`test_fingerprint.py` 標記行 864、呼叫行 871；斷言行 861、865、867–870、`_assert_unchanged` 行 206–212） |

## ACT_S14_1

預期結果：全部列為新增，指紋表全部 `有效`，「核准於」都是 `v1`

| 子項 | 測試識別與行號 |
|---|---|
| stdout 只有「本版差異」與「指紋表」兩節 | `test_diff.DiffTests::test_ACT_S14_1_no_prev`（`test_diff.py` 標記行 55，斷言行 54、56） |
| 全部列為新增（來源欄空白、摘要數字正確） | `test_diff.DiffTests::test_ACT_S14_1_no_prev`（`test_diff.py` 標記行 60，斷言行 62–64、69） |
| 指紋表全部 `有效`，「核准於」都是 `v1` | `test_diff.DiffTests::test_ACT_S14_1_no_prev`（`test_diff.py` 標記行 60，斷言行 65、67–68） |

## ACT_S14_2

預期結果：異動欄正確；移除的案例在指紋表為 `作廢`；未變的「核准於」沿用原版本，新增與修改的為新版本；摘要行的數字正確

| 子項 | 測試識別與行號 |
|---|---|
| 異動欄正確（新增、修改、移除各一，未變不出現，來源為空） | `test_diff.DiffTests::test_ACT_S14_2_with_prev_all_change_types`（`test_diff.py` 標記行 86，斷言行 81–82、87–91、93） |
| 移除的案例在指紋表為 `作廢` | `test_diff.DiffTests::test_ACT_S14_2_with_prev_all_change_types`（`test_diff.py` 標記行 94，斷言行 95–96） |
| 未變的「核准於」沿用原版本，新增與修改的為新版本 | `test_diff.DiffTests::test_ACT_S14_2_with_prev_all_change_types`（`test_diff.py` 標記行 94，斷言行 97–103） |
| 摘要行的數字正確 | `test_diff.DiffTests::test_ACT_S14_2_with_prev_all_change_types`（`test_diff.py` 標記行 104，斷言行 106–107） |

## ACT_S14_3

預期結果：v3、v4 的輸出仍保留該案例的作廢列

| 子項 | 測試識別與行號 |
|---|---|
| v2 作廢的案例在 v3、v4 的指紋表仍保留作廢列且「核准於」為 v2 | `test_diff.DiffTests::test_ACT_S14_3_retired_persists_across_versions`（`test_diff.py` 標記行 130，斷言行 121、127、131–138） |

## ACT_S14_4

預期結果：異動欄為 `修改（既有，不要求紅燈）`

| 子項 | 測試識別與行號 |
|---|---|
| 行為狀態為「既有」的案例被修改時，異動欄為 `修改（既有，不要求紅燈）` | `test_diff.DiffTests::test_ACT_S14_4_existing_case_modified`（`test_diff.py` 標記行 151，斷言行 149、152–154） |

## ACT_S14_5

預期結果：執行前後，工作目錄每個檔案的路徑與內容雜湊都相同（含 `.scratch/`）

| 子項 | 測試識別與行號 |
|---|---|
| 執行前後工作目錄每個檔案的路徑與內容雜湊都相同（含預置的 `.scratch/existing.txt`） | `test_diff.DiffTests::test_ACT_S14_5_read_only`（`test_diff.py` 標記行 164，斷言行 160、162、165） |

## ACT_S14_6

預期結果：正常輸出，結束碼 0

| 子項 | 測試識別與行號 |
|---|---|
| 規格與前一版核准紀錄不符 → 正常輸出，結束碼 0 | `test_diff.DiffTests::test_ACT_S14_6_spec_differs_from_prev`（`test_diff.py` 標記行 172，斷言行 173–175） |

## ACT_S14_7

預期結果：正常輸出，結束碼 0；舊版有而本版規格沒有的案例列為 `作廢`；規格自舊版核准後沒有變動時沒有任何異動，規格內容含單獨的 CR 與 U+2028 時也一樣

| 子項 | 測試識別與行號 |
|---|---|
| 前一版為舊格式核准紀錄 → 正常輸出，結束碼 0 | `test_diff.DiffTests::test_ACT_S14_7_legacy_prev`（`test_diff.py` 標記行 188，斷言行 189、192–197） |
| 舊版有而本版規格沒有的案例列為移除並在指紋表為 `作廢` | `test_diff.DiffTests::test_ACT_S14_7_legacy_prev_removed_case`（`test_diff.py` 標記行 211，斷言行 208、212–216） |
| 含單獨 CR 與 U+2028 且自舊版核准後無變動時沒有任何異動 | `test_diff.DiffTests::test_ACT_S14_7_legacy_prev_special_chars_unchanged`（`test_diff.py` 標記行 231，斷言行 230、233–235、238–239） |

## ACT_S14_8

預期結果：各自結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 舊格式前一版的規格 blob 取不到 → 結束碼 2 | `test_diff.DiffTests::test_ACT_S14_8_blob_missing`（`test_diff.py` 標記行 248、呼叫行 249；斷言在 `_assert_usage_error_not_argparse` 行 46–49） |
| 舊格式前一版的規格 blob 無法依規則解析 → 結束碼 2 | `test_diff.DiffTests::test_ACT_S14_8_blob_unparsable`（`test_diff.py` 標記行 272、呼叫行 273；斷言在 `_assert_usage_error_not_argparse` 行 46–49） |
| 舊格式前一版的規格雜湊不等於規格 commit 中規格路徑的 blob → 結束碼 2 | `test_diff.DiffTests::test_ACT_S14_8_hash_not_in_commit`（`test_diff.py` 標記行 288、呼叫行 289；斷言在行 282 及 `_assert_usage_error_not_argparse` 行 46–49） |

## ACT_S14_9

預期結果：結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 前一版有「前一版」欄卻沒有「指紋表」一節 → 結束碼 2 | `test_diff.DiffTests::test_ACT_S14_9_prev_has_prev_field_without_table`（`test_diff.py` 標記行 303、呼叫行 304；斷言在行 300–301 及 `_assert_usage_error_not_argparse` 行 46–49） |

## ACT_S15_1

預期結果：前者結束碼 1，不輸出兩節，標 `已作廢的情境 ID 被重新使用`；後者結束碼 0

| 子項 | 測試識別與行號 |
|---|---|
| 已作廢情境 ID 再次出現 → 結束碼 1、第一行結論不通過、不輸出兩節、標 `已作廢的情境 ID 被重新使用` | `test_diff.IdRuleTests::test_ACT_S15_1_retired_scenario_reused`（`test_diff.py` 標記行 348、呼叫行 349；斷言在 `_assert_id_rule_rejected` 行 310、312–316、318） |
| 同一版移除情境一個案例並新增另一個（情境仍有有效列）→ 結束碼 0 | `test_diff.IdRuleTests::test_ACT_S15_1_scenario_still_active`（`test_diff.py` 標記行 359，斷言行 360–361、363–364） |

## ACT_S15_2

預期結果：第一種結束碼 1 並指出該 ID；後兩種結束碼 0

| 子項 | 測試識別與行號 |
|---|---|
| 新增案例流水號小於或等於前一版最大流水號（含作廢最大與有效最大）→ 結束碼 1 並指出該 ID | `test_diff.IdRuleTests::test_ACT_S15_2_number_not_greater`（`test_diff.py` 標記行 378、呼叫行 379 與標記行 386、呼叫行 387；斷言在 `_assert_id_rule_rejected` 行 310、312–316、320） |
| 使用最大號碼加二 → 結束碼 0 | `test_diff.IdRuleTests::test_ACT_S15_2_gap_allowed`（`test_diff.py` 標記行 396，斷言行 397–398） |
| 同一版新增兩筆 → 結束碼 0 | `test_diff.IdRuleTests::test_ACT_S15_2_two_new_rows`（`test_diff.py` 標記行 408，斷言行 409、411–412） |

## ACT_S15_3

預期結果：前者結束碼 1；後者結束碼 0

| 子項 | 測試識別與行號 |
|---|---|
| 新增情境號碼小於或等於前一版最大情境號碼 → 結束碼 1 並指出該 ID | `test_diff.IdRuleTests::test_ACT_S15_3_scenario_number_not_greater`（`test_diff.py` 標記行 431、呼叫行 432；斷言在 `_assert_id_rule_rejected` 行 310、312–316、320） |
| 新情境底下的案例流水號從 1 開始 → 結束碼 0 | `test_diff.IdRuleTests::test_ACT_S15_3_new_scenario_starts_at_one`（`test_diff.py` 標記行 451，斷言行 452–453） |

## ACT_S15_4

預期結果：不套用號碼規則

| 子項 | 測試識別與行號 |
|---|---|
| 第一版（沒有前一版）→ 不套用號碼規則，正常輸出且結束碼 0 | `test_diff.IdRuleTests::test_ACT_S15_4_first_version_no_id_rules`（`test_diff.py` 標記行 459，斷言行 460、463–464） |

## ACT_S15_5

預期結果：號碼規則同樣適用：新增案例的流水號、新增情境的號碼違反規則時各自結束碼 1

| 子項 | 測試識別與行號 |
|---|---|
| 以舊格式 v1 為前一版時，新增案例流水號違反規則 → 結束碼 1 | `test_diff.IdRuleTests::test_ACT_S15_5_legacy_case_number`（`test_diff.py` 標記行 477、呼叫行 478；斷言在 `_assert_id_rule_rejected` 行 310、312–316、320） |
| 以舊格式 v1 為前一版時，新增情境號碼違反規則 → 結束碼 1 | `test_diff.IdRuleTests::test_ACT_S15_5_legacy_scenario_number`（`test_diff.py` 標記行 501、呼叫行 502；斷言在 `_assert_id_rule_rejected` 行 310、312–316、320） |

## ACT_S15_6

預期結果：結束碼 1，標 `已作廢的 ID 被重新使用`

| 子項 | 測試識別與行號 |
|---|---|
| 前一版指紋表中已作廢案例 ID 再次出現在規格 → 結束碼 1、標 `已作廢的 ID 被重新使用` | `test_diff.IdRuleTests::test_ACT_S15_6_retired_case_id_reused`（`test_diff.py` 標記行 514、呼叫行 515；斷言在 `_assert_id_rule_rejected` 行 310、312–316、318） |

## ACT_S16_1

預期結果：結束碼 2，訊息含 `需要新格式`

| 子項 | 測試識別與行號 |
|---|---|
| 以舊格式核准紀錄當作目前核准紀錄 → 結束碼 2、訊息含 `需要新格式` | `test_approval_format.ApprovalFormatTests::test_ACT_S16_1_legacy_approval_rejected`（`test_approval_format.py` 標記行 33、呼叫行 34、斷言行 35；結束碼斷言在 `_assert_usage_error` 行 25–26） |

## ACT_S16_2

預期結果：結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 有「前一版」欄卻沒有「指紋表」一節 → 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_2_prev_field_without_fingerprint_table`（`test_approval_format.py` 標記行 47、呼叫行 48；斷言在行 44–45 及 `_assert_usage_error` 行 25–26） |

## ACT_S16_3

預期結果：各自結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 指紋表同一項目出現兩列 → 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_3_duplicate_item_in_fingerprint_table`（`test_approval_format.py` 標記行 57、呼叫行 58；斷言在 `_assert_usage_error` 行 25–26） |
| 狀態不是 `有效` 或 `作廢` → 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_3_invalid_status_in_fingerprint_table`（`test_approval_format.py` 標記行 66、呼叫行 67；斷言在 `_assert_usage_error` 行 25–26） |
| 「核准於」不是 `v<數字>` → 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_3_invalid_approved_in_format`（`test_approval_format.py` 標記行 75、呼叫行 76；斷言在 `_assert_usage_error` 行 25–26） |
| 「核准於」大於本紀錄版本 → 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_3_approved_in_greater_than_record_version`（`test_approval_format.py` 標記行 84、呼叫行 85；斷言在 `_assert_usage_error` 行 25–26） |

## ACT_S16_4

預期結果：各自結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| v2 以後缺「前一版」→ 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_4_v2_missing_prev_version`（`test_approval_format.py` 標記行 93、呼叫行 94；斷言在 `_assert_usage_error` 行 25–26） |
| v2 以後缺「前一版雜湊」或值為空 → 各自結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_4_v2_missing_or_empty_prev_hash`（`test_approval_format.py` 標記行 103、呼叫行 104；斷言在 `_assert_usage_error` 行 25–26） |
| v2 以後「前一版雜湊」不是 40 碼十六進位 → 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_4_v2_invalid_prev_hash`（`test_approval_format.py` 標記行 113、呼叫行 114；斷言在 `_assert_usage_error` 行 25–26） |

## ACT_S16_5

預期結果：各自結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 「規格 commit」不是 40 碼十六進位 → 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_5_invalid_spec_commit_hex`（`test_approval_format.py` 標記行 121、呼叫行 122；斷言在 `_assert_usage_error` 行 25–26） |
| 「版本」不是 `v<數字>` → 結束碼 2 | `test_approval_format.ApprovalFormatTests::test_ACT_S16_5_invalid_version_format`（`test_approval_format.py` 標記行 129、呼叫行 130；斷言在 `_assert_usage_error` 行 25–26） |

## ACT_S16_6

預期結果：各自失敗；分別標 `缺少版本號`、`缺少規格 commit`

| 子項 | 測試識別與行號 |
|---|---|
| 使用者原話缺少版本號（含 `v12` 但缺 `v1`）→ 失敗並標 `缺少版本號` | `test_approval_format.ApprovalFormatTests::test_ACT_S16_6_user_quote_missing_version`（`test_approval_format.py` 標記行 140，斷言行 141–143） |
| 使用者原話缺少規格 commit 前 7 碼 → 失敗並標 `缺少規格 commit` | `test_approval_format.ApprovalFormatTests::test_ACT_S16_6_user_quote_missing_spec_commit`（`test_approval_format.py` 標記行 152，斷言行 153–155） |

## ACT_S17_1

預期結果：失敗；標 `尚未核准的案例`

| 子項 | 測試識別與行號 |
|---|---|
| 規格中有案例不在指紋表 → 失敗、標 `尚未核准的案例` | `test_spec_binding.SpecBindingTests::test_ACT_S17_1_unapproved_case_in_spec`（`test_spec_binding.py` 標記行 38，斷言行 39–41） |

## ACT_S17_2

預期結果：失敗；標 `已核准的案例被移除，尚未重新核准`

| 子項 | 測試識別與行號 |
|---|---|
| 指紋表中有效案例從規格消失 → 失敗、標 `已核准的案例被移除，尚未重新核准` | `test_spec_binding.SpecBindingTests::test_ACT_S17_2_approved_case_removed_from_spec`（`test_spec_binding.py` 標記行 51，斷言行 52–54） |

## ACT_S17_3

預期結果：失敗；標 `已作廢的 ID 被重新使用`

| 子項 | 測試識別與行號 |
|---|---|
| 指紋表標為作廢的 ID 出現在規格 → 失敗、標 `已作廢的 ID 被重新使用` | `test_spec_binding.SpecBindingTests::test_ACT_S17_3_retired_id_reused`（`test_spec_binding.py` 標記行 70，斷言行 71–73） |
| 把規格中仍存在的案例在指紋表標成作廢 → 失敗、標 `已作廢的 ID 被重新使用` | `test_spec_binding.SpecBindingTests::test_ACT_S17_3_retired_id_reused`（`test_spec_binding.py` 標記行 81，斷言行 82–84） |

## ACT_S17_4

預期結果：各自失敗；分別標 `核准後被修改`、`尚未核准的區段`、`已核准的區段被移除`

| 子項 | 測試識別與行號 |
|---|---|
| 「共同約定」以外區段核准後被修改 → 失敗、標 `核准後被修改` | `test_spec_binding.SpecBindingTests::test_ACT_S17_4_section_modified`（`test_spec_binding.py` 標記行 91，斷言行 92–94） |
| 「共同約定」以外區段核准後多出 → 失敗、標 `尚未核准的區段` | `test_spec_binding.SpecBindingTests::test_ACT_S17_4_section_added`（`test_spec_binding.py` 標記行 104，斷言行 105–107） |
| 「共同約定」以外區段核准後缺少 → 失敗、標 `已核准的區段被移除` | `test_spec_binding.SpecBindingTests::test_ACT_S17_4_section_removed`（`test_spec_binding.py` 標記行 114，斷言行 115–117） |

## ACT_S17_5

預期結果：各自失敗

| 子項 | 測試識別與行號 |
|---|---|
| 規格與指紋表不符時 ID 對照模式失敗 | `test_spec_binding.SpecBindingTests::test_ACT_S17_5_coverage_fails_on_mismatch`（`test_spec_binding.py` 標記行 127，斷言行 128–130） |
| 規格與指紋表不符時紅燈模式失敗 | `test_spec_binding.SpecBindingTests::test_ACT_S17_5_red_fails_on_mismatch`（`test_spec_binding.py` 標記行 136，斷言行 137–139） |
| 規格與指紋表不符時完整驗收失敗 | `test_spec_binding.SpecBindingTests::test_ACT_S17_5_run_fails_on_mismatch`（`test_spec_binding.py` 標記行 146，斷言行 147–149） |
| 規格與指紋表不符時回歸執行失敗 | `test_spec_binding.SpecBindingTests::test_ACT_S17_5_regression_fails_on_mismatch`（`test_spec_binding.py` 標記行 155，斷言行 156–158） |
| 規格與指紋表不符時只驗指定案例失敗 | `test_spec_binding.SpecBindingTests::test_ACT_S17_5_cases_fails_on_mismatch`（`test_spec_binding.py` 標記行 165，斷言行 166–168） |

## ACT_S17_6

預期結果：不視為修改，`--coverage-only` 成功

| 子項 | 測試識別與行號 |
|---|---|
| 已 commit 規格只改換行形式或表格欄位前後空白 → 不視為修改，`--coverage-only` 成功 | `test_spec_binding.SpecBindingTests::test_ACT_S17_6_format_only_change`（`test_spec_binding.py` 標記行 176，斷言行 177–178；標記行 183，斷言行 184–185） |
| 核准紀錄以 CRLF 儲存 → 解析與 LF 相同，`--coverage-only` 成功 | `test_spec_binding.SpecBindingTests::test_ACT_S17_6_crlf_record_parses_same`（`test_spec_binding.py` 標記行 193，斷言行 191、194–195） |

## ACT_S18_1

預期結果：失敗；標 `與規格 commit 的內容不符`

| 子項 | 測試識別與行號 |
|---|---|
| 指紋表與目前規格吻合但與「規格 commit」內容不符 → 失敗、標 `與規格 commit 的內容不符` | `test_spec_binding.SpecCommitTests::test_ACT_S18_1_table_differs_from_spec_commit`（`test_spec_binding.py` 標記行 219，斷言行 220–222） |

## ACT_S18_2

預期結果：ID 對照、紅燈、完整驗收、回歸執行、只驗指定案例各自失敗

| 子項 | 測試識別與行號 |
|---|---|
| 「規格 commit」取不到 → 失敗、標 `找不到規格 commit` | `test_spec_binding.SpecCommitTests::test_ACT_S18_2_missing_commit`（`test_spec_binding.py` 標記行 229，斷言行 230–232） |
| 「規格 commit」不是 `HEAD` 祖先 → ID 對照失敗、標 `不是 HEAD 的祖先` | `test_spec_binding.SpecCommitTests::test_ACT_S18_2_not_ancestor_coverage`（`test_spec_binding.py` 標記行 237，斷言行 238–240） |
| 「規格 commit」不是 `HEAD` 祖先 → 紅燈模式失敗、標 `不是 HEAD 的祖先` | `test_spec_binding.SpecCommitTests::test_ACT_S18_2_not_ancestor_red`（`test_spec_binding.py` 標記行 248，斷言行 249–251） |
| 「規格 commit」不是 `HEAD` 祖先 → 完整驗收失敗、標 `不是 HEAD 的祖先` | `test_spec_binding.SpecCommitTests::test_ACT_S18_2_not_ancestor_run`（`test_spec_binding.py` 標記行 257，斷言行 258–260） |
| 「規格 commit」不是 `HEAD` 祖先 → 回歸執行失敗、標 `不是 HEAD 的祖先` | `test_spec_binding.SpecCommitTests::test_ACT_S18_2_not_ancestor_regression`（`test_spec_binding.py` 標記行 265，斷言行 266–268） |
| 「規格 commit」不是 `HEAD` 祖先 → 只驗指定案例失敗、標 `不是 HEAD 的祖先` | `test_spec_binding.SpecCommitTests::test_ACT_S18_2_not_ancestor_cases`（`test_spec_binding.py` 標記行 274，斷言行 275–277） |

## ACT_S18_3

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 規格、指紋表與規格 commit 一起改寫為不存在 SHA 後回歸執行 → 失敗 | `test_spec_binding.SpecCommitTests::test_ACT_S18_3_rewritten_spec_table_and_missing_commit_regression`（`test_spec_binding.py` 標記行 286，斷言行 287–289） |

## ACT_S18_4

預期結果：尚未同步時完整驗收失敗；以 `git merge` 同步後成功；以 cherry-pick 帶入時仍然失敗

| 子項 | 測試識別與行號 |
|---|---|
| 整合分支新增規格修訂而階段分支尚未同步 → 完整驗收失敗 | `test_spec_binding.SpecCommitTests::test_ACT_S18_4_not_synced`（`test_spec_binding.py` 標記行 308，斷言行 309–311） |
| 以 `git merge` 同步後 → 完整驗收成功 | `test_spec_binding.SpecCommitTests::test_ACT_S18_4_synced_by_merge`（`test_spec_binding.py` 標記行 317，斷言行 318–319） |
| 以 cherry-pick 帶入規格內容 → 仍然失敗 | `test_spec_binding.SpecCommitTests::test_ACT_S18_4_cherry_pick`（`test_spec_binding.py` 標記行 325，斷言行 326–328） |

## ACT_S18_5

預期結果：祖先檢查與規格檔檢查都不造成失敗

| 子項 | 測試識別與行號 |
|---|---|
| 由含規格 commit 的 base 分出的階段分支 → 成功 | `test_spec_binding.SpecCommitTests::test_ACT_S18_5_stage_branch`（`test_spec_binding.py` 標記行 335，斷言行 336–337） |
| 模擬 squash 之後的整合分支 → 成功 | `test_spec_binding.SpecCommitTests::test_ACT_S18_5_after_squash`（`test_spec_binding.py` 標記行 344，斷言行 345–346） |
| 以 `--no-ff` 合併回主線之後 → 成功 | `test_spec_binding.SpecCommitTests::test_ACT_S18_5_after_no_ff_merge`（`test_spec_binding.py` 標記行 355，斷言行 356–357） |
| 規格檔位於子目錄以相對路徑呼叫 → 成功 | `test_spec_binding.SpecCommitTests::test_ACT_S18_5_spec_in_subdirectory`（`test_spec_binding.py` 標記行 363，斷言行 364–366） |

## ACT_S18_6

預期結果：各自失敗

| 子項 | 測試識別與行號 |
|---|---|
| 在早於規格 commit 的 commit 上另建回放 commit 執行 `--red` → 失敗 | `test_spec_binding.SpecCommitTests::test_ACT_S18_6_replay_red`（`test_spec_binding.py` 標記行 380，斷言行 381–383） |
| 在早於規格 commit 的 commit 上另建回放 commit 執行完整驗收 → 失敗 | `test_spec_binding.SpecCommitTests::test_ACT_S18_6_replay_run`（`test_spec_binding.py` 標記行 396，斷言行 397–399） |

## ACT_S18_7

預期結果：成功；該報告被之後的完整驗收採用

| 子項 | 測試識別與行號 |
|---|---|
| 另一目錄檢出晚於規格 commit 的歷史 commit 以外部路徑執行 `--red` → 成功 | `test_spec_binding.SpecCommitTests::test_ACT_S18_7_bootstrap_replay_at_historical_commit`（`test_spec_binding.py` 標記行 423，斷言行 424–425、427–428） |
| 該報告被之後的完整驗收採用 | `test_spec_binding.SpecCommitTests::test_ACT_S18_7_bootstrap_replay_at_historical_commit`（`test_spec_binding.py` 標記行 430，斷言行 431–433） |

## ACT_S19_1

預期結果：`--red`、完整驗收、回歸執行、只驗指定案例各自結束碼 1；stdout 有 `結論：不通過`，並有一行同時含 `非正式證據` 與 `與 HEAD 不同`；不執行測試指令；不附證據區塊；不寫入 `--report` 指定的檔案（原本不存在的不建立，原本存在的內容不變）

| 子項 | 測試識別與行號 |
|---|---|
| `--red`：結束碼 1、`結論：不通過`、同一行含 `非正式證據` 與 `與 HEAD 不同`、不執行指令、不附證據區塊、不建立 `--report` | `test_spec_binding.SpecFileTests::test_ACT_S19_1_red`（`test_spec_binding.py` 標記行 462、呼叫行 463、斷言行 464；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |
| `--run`（完整驗收）：同上 | `test_spec_binding.SpecFileTests::test_ACT_S19_1_run`（`test_spec_binding.py` 標記行 476、呼叫行 477、斷言行 478；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |
| `--run --regression`：同上 | `test_spec_binding.SpecFileTests::test_ACT_S19_1_regression`（`test_spec_binding.py` 標記行 489、呼叫行 490、斷言行 491；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |
| `--run --cases`：同上 | `test_spec_binding.SpecFileTests::test_ACT_S19_1_cases`（`test_spec_binding.py` 標記行 503、呼叫行 504、斷言行 505；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |
| 只改欄位空白（指紋不變）未 commit 修改：同上 | `test_spec_binding.SpecFileTests::test_ACT_S19_1_whitespace_only_change`（`test_spec_binding.py` 標記行 516、呼叫行 517、斷言行 518；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |
| `--report` 指向已存在檔案時內容保持不變 | `test_spec_binding.SpecFileTests::test_ACT_S19_1_existing_report_untouched`（`test_spec_binding.py` 標記行 531、呼叫行 532、斷言行 533；主斷言在 `_assert_spec_file_rejected` 行 439–444） |

## ACT_S19_2

預期結果：同上（規格檔位於另一個 worktree 且該處有未 commit 修改）

| 子項 | 測試識別與行號 |
|---|---|
| 另一 worktree 未 commit 修改 → 結束碼 1、`結論：不通過`、同一行含 `非正式證據` 與 `與 HEAD 不同`、不執行指令、不附證據區塊、不建立 `--report` | `test_spec_binding.SpecFileTests::test_ACT_S19_2_spec_in_other_worktree_uncommitted`（`test_spec_binding.py` 標記行 550、呼叫行 551、斷言行 552；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |

## ACT_S19_3

預期結果：各自失敗；標 `未追蹤`

| 子項 | 測試識別與行號 |
|---|---|
| 規格檔未被追蹤 → 結束碼 1、標 `非正式證據` 與 `未追蹤`、不執行指令、不附證據區塊、不建報告 | `test_spec_binding.SpecFileTests::test_ACT_S19_3_untracked`（`test_spec_binding.py` 標記行 566、呼叫行 567、斷言行 568；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |
| 被 git 忽略的未追蹤規格檔（內容與核准相同）→ 同上 | `test_spec_binding.SpecFileTests::test_ACT_S19_3_ignored`（`test_spec_binding.py` 標記行 585、呼叫行 586、斷言行 576、587；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |

## ACT_S19_4

預期結果：結束碼 1；有一行同時含 `非正式證據` 與 `沒有對應的物件`；其他檢查全部成立時，這是唯一的不符項目

| 子項 | 測試識別與行號 |
|---|---|
| 規格雜湊沒有對應物件 → 結束碼 1、同一行含 `非正式證據` 與 `沒有對應的物件`、不執行指令、不附證據區塊 | `test_spec_binding.SpecFileTests::test_ACT_S19_4_object_missing`（`test_spec_binding.py` 標記行 600、呼叫行 601、斷言行 602；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |
| 其他檢查全部成立時，這是唯一的不符項目（含對照組、前提自我檢查與排除其他標記） | `test_spec_binding.SpecFileTests::test_ACT_S19_4_object_missing_only`（`test_spec_binding.py` 標記行 639、呼叫行 640、斷言行 614–615、641、651；主斷言在 `_assert_spec_file_rejected` 行 439–444、446–447） |

## ACT_S19_5

預期結果：不因此失敗

| 子項 | 測試識別與行號 |
|---|---|
| 規格檔位於另一個 worktree 且已提交無修改 → 不因此失敗 | `test_spec_binding.SpecFileTests::test_ACT_S19_5_spec_in_other_worktree_committed_clean`（`test_spec_binding.py` 標記行 664，斷言行 657、665–666） |

## ACT_S20_1

預期結果：成功；證據表寫出各案例採用的紅燈報告路徑

| 子項 | 測試識別與行號 |
|---|---|
| 規格新增一列並重核，其餘案例只有舊紅燈報告 → 成功、證據表寫出各案例採用的紅燈報告路徑 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_1_row_added`（`test_red_fingerprint.py` 標記行 52，斷言行 42、53–54、57–59） |
| 非情境區段變動並重核，其餘案例只有舊紅燈報告 → 成功、證據表寫出各案例採用的紅燈報告路徑 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_1_section_changed`（`test_red_fingerprint.py` 標記行 70，斷言行 68、71–72、75） |

## ACT_S20_2

預期結果：失敗；受影響的每個案例都標缺少紅燈證據

| 子項 | 測試識別與行號 |
|---|---|
| 所屬情境 Gherkin 修改並重核且只有舊紅燈報告 → 失敗，受影響每個案例都標紅燈證據缺漏（未受影響情境不標） | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_2_gherkin`（`test_red_fingerprint.py` 標記行 88，斷言行 89–90、92–94） |
| 所屬情境標題修改並重核且只有舊紅燈報告 → 失敗，受影響每個案例都標紅燈證據缺漏（未受影響情境不標） | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_2_title`（`test_red_fingerprint.py` 標記行 103，斷言行 104–105、107–109） |
| 「共同約定」修改並重核且只有舊紅燈報告 → 失敗，全部受影響案例都標紅燈證據缺漏 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_2_common`（`test_red_fingerprint.py` 標記行 118，斷言行 119–120、123） |

## ACT_S20_3

預期結果：各自失敗：該報告對這個案例無效，不改用目前的規格

| 子項 | 測試識別與行號 |
|---|---|
| 紅燈報告的規格雜湊對應 blob 取不到 → 失敗、無效、不改用目前規格 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_3_blob_missing`（`test_red_fingerprint.py` 標記行 136，斷言行 130、137–139、141） |
| 紅燈報告的規格雜湊對應 blob 無法依規則解析 → 失敗、無效、不改用目前規格 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_3_blob_unparsable`（`test_red_fingerprint.py` 標記行 155，斷言行 149、156–158、160） |
| 紅燈報告的規格雜湊對應 blob 中沒有這個案例 → 失敗、無效、不改用目前規格 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_3_case_not_in_blob`（`test_red_fingerprint.py` 標記行 194，斷言行 195–196、198–199） |

## ACT_S20_4

預期結果：是否採用只取決於紅燈 commit 與 `HEAD` 的關係等既有規則：紅燈 commit 是 `HEAD` 的祖先時被採用

| 子項 | 測試識別與行號 |
|---|---|
| 案例修改重核後將舊紅燈報告 `spec_hash` 改為目前規格雜湊，紅燈 commit 是 `HEAD` 祖先時被採用 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_4_rewritten_spec_hash_adopted_when_ancestor`（`test_red_fingerprint.py` 標記行 214，斷言行 215–216、218） |

## ACT_S20_5

預期結果：採用指紋相符的那一份，證據表寫出它的路徑

| 子項 | 測試識別與行號 |
|---|---|
| 同測試有修改前後兩份紅燈報告 → 採用指紋相符者且證據表寫出該路徑（正反傳入順序皆驗） | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_5_selects_matching_fingerprint_report`（`test_red_fingerprint.py` 標記行 230，斷言行 231–232、234–235） |

## ACT_S20_6

預期結果：前者不因缺紅燈證據而失敗；後者失敗

| 子項 | 測試識別與行號 |
|---|---|
| 行為狀態為「既有」案例修改並重核 → 不因缺紅燈證據而失敗 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_6_existing_modified`（`test_red_fingerprint.py` 標記行 250，斷言行 245、251–252、254） |
| 同案例改標「新增」而沒有新紅燈證據 → 失敗 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_6_relabelled_new`（`test_red_fingerprint.py` 標記行 267，斷言行 268–269、271） |

## ACT_S20_7

預期結果：測試執行且通過時不因缺紅燈證據而失敗，例外與剩餘風險出現在 `## 核准例外`；測試失敗時失敗

| 子項 | 測試識別與行號 |
|---|---|
| 延後驗證例外無相符紅燈但測試通過 → 不因缺紅燈失敗、例外與剩餘風險出現在 `## 核准例外` | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_7_deferred_passes`（`test_red_fingerprint.py` 標記行 282，斷言行 283–284、286） |
| 延後驗證例外無相符紅燈且測試失敗 → 失敗 | `test_red_fingerprint.RedFingerprintTests::test_ACT_S20_7_deferred_test_fails`（`test_red_fingerprint.py` 標記行 299，斷言行 300–301、303） |

## ACT_S21_1

預期結果：結束碼 3；標題整行為 `# 部分驗收（僅指定案例，非完整驗收）`；報告列出指定的案例 ID

| 子項 | 測試識別與行號 |
|---|---|
| 結束碼 3（結論為通過） | `test_partial.PartialRunTests::test_ACT_S21_1_selected_cases_pass`（`test_partial.py` 標記行 67，斷言行 68–69） |
| 標題整行為 `# 部分驗收（僅指定案例，非完整驗收）` | `test_partial.PartialRunTests::test_ACT_S21_1_selected_cases_pass`（`test_partial.py` 標記行 67，斷言行 70） |
| 報告列出指定的案例 ID（且證據表不列未指定案例） | `test_partial.PartialRunTests::test_ACT_S21_1_selected_cases_pass`（`test_partial.py` 標記行 67，斷言行 72–73、75–77） |

## ACT_S21_2

預期結果：前者不標「未執行」，結束碼 3；後者結束碼 1

| 子項 | 測試識別與行號 |
|---|---|
| 未指定案例測試不在結果中 → 不標「未執行」，結束碼 3 | `test_partial.PartialRunTests::test_ACT_S21_2_unselected_absent`（`test_partial.py` 標記行 88，斷言行 89–91） |
| 未指定案例測試失敗（測試指令結束碼非 0）→ 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_2_unselected_fails`（`test_partial.py` 標記行 100，斷言行 101–102） |

## ACT_S21_3

預期結果：各自結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 指定的 ID 不在規格中 → 結束碼 2 | `test_partial.PartialRunTests::test_ACT_S21_3_unknown_case_id`（`test_partial.py` 標記行 109，斷言行 110–111） |
| 與 `--regression` 併用 → 結束碼 2 | `test_partial.PartialRunTests::test_ACT_S21_3_with_regression`（`test_partial.py` 標記行 116，斷言行 117–118） |

## ACT_S21_4

預期結果：各自結束碼 1

| 子項 | 測試識別與行號 |
|---|---|
| 指定案例缺紅燈證據 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_4_missing_red_evidence`（`test_partial.py` 標記行 125，斷言行 126–128） |
| 指定案例測試被 skip → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_4_selected_test_skipped`（`test_partial.py` 標記行 137，斷言行 138–140） |
| 指定案例資料來源與資料計畫不符 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_4_data_source_mismatch`（`test_partial.py` 標記行 156，斷言行 157–159） |
| 指定案例登記的測試沒有出現在結果 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_4_selected_test_not_executed`（`test_partial.py` 標記行 169，斷言行 170–172） |

## ACT_S21_5

預期結果：依指定案例的規則判定

| 子項 | 測試識別與行號 |
|---|---|
| 同一測試同時登記在指定與未指定案例 → 依指定案例規則判定（指定有紅燈通過得 3；被 skip 得 1） | `test_partial.PartialRunTests::test_ACT_S21_5_shared_test_follows_selected_case`（`test_partial.py` 標記行 189，斷言行 190–191、199–200） |

## ACT_S21_6

預期結果：各自結束碼 1

| 子項 | 測試識別與行號 |
|---|---|
| 指定案例在測試清單沒有任何一列 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_6_selected_case_no_manifest_row`（`test_partial.py` 標記行 211，斷言行 212–214） |
| 結果中有未登記的測試 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_6_unregistered_test_in_results`（`test_partial.py` 標記行 230，斷言行 231–233） |
| 測試清單有孤兒 ID → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_6_orphan_id_in_manifest`（`test_partial.py` 標記行 244，斷言行 245–247） |
| JUnit 缺少 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_6_missing_junit`（`test_partial.py` 標記行 258，斷言行 259–260） |
| JUnit 損壞 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_6_corrupt_junit`（`test_partial.py` 標記行 271，斷言行 272–274） |
| 受測內容與指定 commit 不一致 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_6_worktree_dirty`（`test_partial.py` 標記行 285，斷言行 286–288） |

## ACT_S21_7

預期結果：前者結束碼 3；後者結束碼 1

| 子項 | 測試識別與行號 |
|---|---|
| 指定案例有核准例外且測試被 skip → 結束碼 3 | `test_partial.PartialRunTests::test_ACT_S21_7_exception_skipped`（`test_partial.py` 標記行 299，斷言行 300–302） |
| 指定案例有例外但測試實際失敗 → 結束碼 1 | `test_partial.PartialRunTests::test_ACT_S21_7_exception_fails`（`test_partial.py` 標記行 312，斷言行 313–314） |

## ACT_S21_8

預期結果：接在後面的指令不會執行；不會建立該 commit

| 子項 | 測試識別與行號 |
|---|---|
| 指定案例通過（結束碼 3）時，`&&` 後續指令不會執行 | `test_partial.PartialRunTests::test_ACT_S21_8_and_chain_stops`（`test_partial.py` 標記行 335，斷言行 336–337） |
| 接在建立 `chore(verify)` commit 指令之前時，不會建立該 commit | `test_partial.PartialRunTests::test_ACT_S21_8_no_verify_commit`（`test_partial.py` 標記行 352，斷言行 353–355） |

## ACT_S22_1

預期結果：成功；標題 `# 逐版核對`；執行前後每個檔案的路徑與內容雜湊相同

| 子項 | 測試識別與行號 |
|---|---|
| v1、v2、v3 皆由差異輸出產生 → 成功（結束碼 0、`結論：通過`） | `test_verify_chain.VerifyChainTests::test_ACT_S22_1_valid_chain`（`test_verify_chain.py` 標記行 82，斷言行 83–84） |
| 標題 `# 逐版核對` | `test_verify_chain.VerifyChainTests::test_ACT_S22_1_valid_chain`（`test_verify_chain.py` 標記行 82，斷言行 85） |
| 執行前後每個檔案的路徑與內容雜湊相同（含 `.scratch/existing.txt`） | `test_verify_chain.VerifyChainTests::test_ACT_S22_1_read_only`（`test_verify_chain.py` 標記行 95，斷言行 92、96–97） |

## ACT_S22_2

預期結果：各自失敗

| 子項 | 測試識別與行號 |
|---|---|
| 新紀錄刪掉前一版作廢列 → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_2_retired_row_deleted`（`test_verify_chain.py` 標記行 112，斷言行 113–114） |
| 把未變項目的「核准於」改成別的版本 → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_2_unchanged_approved_in_tampered`（`test_verify_chain.py` 標記行 125，斷言行 126–127） |

## ACT_S22_3

預期結果：各自成功

| 子項 | 測試識別與行號 |
|---|---|
| 最新一版只有「來源」欄與重新輸出結果不同 → 成功 | `test_verify_chain.VerifyChainTests::test_ACT_S22_3_source_column_only`（`test_verify_chain.py` 標記行 139，斷言行 140–141） |
| 指紋表與本版差異的列順序不同 → 成功 | `test_verify_chain.VerifyChainTests::test_ACT_S22_3_rows_reordered`（`test_verify_chain.py` 標記行 154，斷言行 155–156） |

## ACT_S22_4

預期結果：各自失敗；標 `前一版雜湊不符` 或指出對不上的版本

| 子項 | 測試識別與行號 |
|---|---|
| 修改較早版本的「來源」欄 → 失敗、標 `前一版雜湊不符`（含版本號） | `test_verify_chain.VerifyChainTests::test_ACT_S22_4_older_source_edited`（`test_verify_chain.py` 標記行 166，斷言行 167–169） |
| 刪掉較早版本作廢列後再用它產生下一版 → 失敗、指出對不上的版本 | `test_verify_chain.VerifyChainTests::test_ACT_S22_4_older_rewritten_then_regenerated`（`test_verify_chain.py` 標記行 187，斷言行 188–190） |

## ACT_S22_5

預期結果：`--coverage-only` 仍成功（設計明列的限制）；再次逐版核對失敗

| 子項 | 測試識別與行號 |
|---|---|
| 逐版核對通過後改寫最新版作廢列，`--coverage-only` 仍成功 | `test_verify_chain.VerifyChainTests::test_ACT_S22_5_tampered_retired_row_after_verify`（`test_verify_chain.py` 標記行 204，斷言行 199、205–206） |
| 再次逐版核對失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_5_tampered_retired_row_after_verify`（`test_verify_chain.py` 標記行 204，斷言行 208–209） |

## ACT_S22_6

預期結果：各自失敗

| 子項 | 測試識別與行號 |
|---|---|
| 「前一版」指向不相鄰的版本 → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_6_prev_points_to_non_adjacent`（`test_verify_chain.py` 標記行 218，斷言行 219–220） |
| 版本號沒有逐版加一 → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_6_version_not_incremented_by_one`（`test_verify_chain.py` 標記行 231，斷言行 232–233） |
| 少給中間一版 → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_6_missing_intermediate_version`（`test_verify_chain.py` 標記行 239，斷言行 240–241） |
| 第一份不是 `v1` → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_6_first_record_not_v1`（`test_verify_chain.py` 標記行 247，斷言行 248–249） |

## ACT_S22_7

預期結果：各自失敗

| 子項 | 測試識別與行號 |
|---|---|
| 舊格式 v1 規格雜湊指向可解析但非規格 commit 中規格路徑的 blob → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_7_legacy_v1_hash_not_in_spec_commit`（`test_verify_chain.py` 標記行 272，斷言行 259、273–274） |
| 新格式 v1 多出作廢列 → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_7_table_v1_has_retired_row`（`test_verify_chain.py` 標記行 284，斷言行 285–286） |
| 新格式 v1 有「核准於」不是 `v1` 的列 → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_7_table_v1_approved_in_not_v1`（`test_verify_chain.py` 標記行 295，斷言行 296–297） |

## ACT_S22_8

預期結果：前者成功；後者失敗

| 子項 | 測試識別與行號 |
|---|---|
| 舊格式 v1（原話無版本字串）當第一份 → 成功 | `test_verify_chain.VerifyChainTests::test_ACT_S22_8_legacy_v1_without_version_in_quote`（`test_verify_chain.py` 標記行 310，斷言行 311–312） |
| 新格式紀錄原話缺版本號 → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_8_table_record_quote_missing_version`（`test_verify_chain.py` 標記行 321，斷言行 322–324） |

## ACT_S22_9

預期結果：各自結束碼 1，stdout 第一個結論行為 `結論：不通過`，訊息含該版本號；本案例的紀錄檔不存在不適用共同約定的結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 某一版紀錄檔不存在 → 結束碼 1、第一個結論行為 `結論：不通過`、訊息含該版本號 | `test_verify_chain.VerifyChainTests::test_ACT_S22_9_record_file_missing`（`test_verify_chain.py` 標記行 332，斷言行 333–336） |
| 某一版規格 commit 取不到 → 結束碼 1、第一個結論行為 `結論：不通過`、訊息含該版本號 | `test_verify_chain.VerifyChainTests::test_ACT_S22_9_spec_commit_missing`（`test_verify_chain.py` 標記行 344，斷言行 345–348） |
| 某一版規格 commit 中沒有「規格路徑」檔 → 結束碼 1、第一個結論行為 `結論：不通過`、訊息含該版本號 | `test_verify_chain.VerifyChainTests::test_ACT_S22_9_spec_path_missing_in_commit`（`test_verify_chain.py` 標記行 361，斷言行 362–365） |

## ACT_S22_10

預期結果：結束碼 2

| 子項 | 測試識別與行號 |
|---|---|
| 鏈中有一份有「前一版」欄卻沒有「指紋表」一節的紀錄 → 結束碼 2（stderr 無 Traceback） | `test_verify_chain.VerifyChainTests::test_ACT_S22_10_prev_field_without_fingerprint_table`（`test_verify_chain.py` 標記行 379，斷言行 376–377、380–381） |

## ACT_S22_11

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 某一版重新使用了前一版已作廢的情境 ID → 失敗 | `test_verify_chain.VerifyChainTests::test_ACT_S22_11_retired_scenario_reused`（`test_verify_chain.py` 標記行 449，斷言行 407、450–451） |

## ACT_S22_12

預期結果：不會建立該 commit

| 子項 | 測試識別與行號 |
|---|---|
| 逐版核對失敗時，把指令接在建立 `chore(verify)` commit 指令之前 → 不會建立該 commit | `test_verify_chain.VerifyChainTests::test_ACT_S22_12_no_verify_commit_on_chain_failure`（`test_verify_chain.py` 標記行 477，斷言行 478–480） |
