# 斷言對照表：bdd-acceptance-p1（ac-trace，S01–S11 全部 53 個案例）

規格每個案例的「預期結果」拆成子項，對應到測試識別與斷言所在行號（行號指向 `AC-ASSERT` 註解行，緊接其後的敘述為斷言；沒有註解的以敘述所在行為準）。沒有對應斷言的子項標「缺」。

- 對照的 commit：`f9a3dd38d8c0a4bfde15357006a5c29b78d403aa`（行號以該 commit 的檔案為準）
- 測試識別格式：`<模組>.<類別>::<方法>`


## ACT_S01_1

預期結果：XML 每個 testcase 的 `classname` 為「模組.類別」、`name` 為方法名；失敗為 `failure`、錯誤為 `error`、skip 為 `skipped` 且保留 skip 訊息

| 子項 | 測試識別與行號 |
|---|---|
| classname 為「模組.類別」、name 為方法名 | `test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit` 行 27 |
| 通過為無子元素（輔助） | `test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit` 行 31 |
| 失敗為 failure | `test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit` 行 33 |
| 錯誤為 error | `test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit` 行 38 |
| skip 為 skipped | `test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit` 行 44 |
| 保留 skip 訊息 | `test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit` 行 47 |

## ACT_S01_2

預期結果：有任一 failure 或 error 時結束碼非 0；全部通過或 skip 時為 0

| 子項 | 測試識別與行號 |
|---|---|
| 有 failure 或 error 時結束碼非 0 | `test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_failure` 行 54 |
| 全部通過時結束碼為 0 | `test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_zero_when_all_pass` 行 61 |
| 全部 skip 時結束碼為 0 | `test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_zero_when_all_skipped` 行 69 |

## ACT_S02_1

預期結果：成功；報告標題為 `# ID 對照檢查（非驗收）`，並註明只是原始碼層級對照

| 子項 | 測試識別與行號 |
|---|---|
| 成功 | `test_coverage.CoverageOnlyTests::test_ACT_S02_1_all_match` 行 38；`test_coverage.CoverageOnlyTests::test_ACT_S02_1_crlf_inputs_parse_same` 行 57 |
| 報告標題為 `# ID 對照檢查（非驗收）` | `test_coverage.CoverageOnlyTests::test_ACT_S02_1_all_match` 行 40 |
| 註明只是原始碼層級對照 | `test_coverage.CoverageOnlyTests::test_ACT_S02_1_all_match` 行 42 |

## ACT_S02_2

預期結果：失敗；報告列出該案例 ID 為缺少測試

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_coverage.CoverageOnlyTests::test_ACT_S02_2_case_without_manifest_row` 行 63 |
| 報告列出該案例 ID 為缺少測試 | `test_coverage.CoverageOnlyTests::test_ACT_S02_2_case_without_manifest_row` 行 66 |

## ACT_S02_3

預期結果：失敗；報告列出該列

| 子項 | 測試識別與行號 |
|---|---|
| 原始檔不存在 → 失敗 | `test_coverage.CoverageOnlyTests::test_ACT_S02_3_source_file_missing` 行 74 |
| 找不到該測試名稱 → 失敗 | `test_coverage.CoverageOnlyTests::test_ACT_S02_3_name_not_in_source` 行 86 |
| 報告列出該列（原始檔不存在） | `test_coverage.CoverageOnlyTests::test_ACT_S02_3_source_file_missing` 行 77 |
| 報告列出該列（找不到名稱） | `test_coverage.CoverageOnlyTests::test_ACT_S02_3_name_not_in_source` 行 89 |

## ACT_S02_4

預期結果：失敗；報告寫出兩個雜湊

（分兩區：先列原案例要求，再列補充格式檢查；補充區七個測試各一列）

| 子項 | 測試識別與行號 |
|---|---|
| 【原案例要求】規格雜湊不符 → 結束碼 1（失敗） | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_spec_changed_after_approval` 行 101 |
| 【原案例要求】報告寫出兩個雜湊 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_spec_changed_after_approval` 行 104 |
| 【補充格式檢查】必填欄位「版本」缺少或空白 → 結束碼 2，輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_version` 行 115（經 _check_missing_field）；`test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_version` 行 117（經 _check_missing_field） |
| 【補充格式檢查】必填欄位「規格路徑」缺少或空白 → 結束碼 2，輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_path` 行 115（經 _check_missing_field）；`test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_path` 行 117（經 _check_missing_field） |
| 【補充格式檢查】必填欄位「規格 commit」缺少或空白 → 結束碼 2，輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_commit` 行 115（經 _check_missing_field）；`test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_commit` 行 117（經 _check_missing_field） |
| 【補充格式檢查】必填欄位「規格雜湊」缺少或空白 → 結束碼 2，輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_hash` 行 115（經 _check_missing_field）；`test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_hash` 行 117（經 _check_missing_field） |
| 【補充格式檢查】必填欄位「核准日期」缺少或空白 → 結束碼 2，輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_approved_on` 行 115（經 _check_missing_field）；`test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_approved_on` 行 117（經 _check_missing_field） |
| 【補充格式檢查】必填欄位「使用者原話」缺少或空白 → 結束碼 2，輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_user_quote` 行 115（經 _check_missing_field）；`test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_user_quote` 行 117（經 _check_missing_field） |
| 【補充格式檢查】必填欄位「核准範圍」缺少或空白 → 結束碼 2，輸出指出欄位名稱 | `test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_scope` 行 115（經 _check_missing_field）；`test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_scope` 行 117（經 _check_missing_field） |

## ACT_S02_5

預期結果：失敗；該 ID 標「孤兒 ID」

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_coverage.CoverageOnlyTests::test_ACT_S02_5_orphan_id_in_manifest` 行 149 |
| 該 ID 標「孤兒 ID」 | `test_coverage.CoverageOnlyTests::test_ACT_S02_5_orphan_id_in_manifest` 行 152 |

## ACT_S02_6

預期結果：只輸出到 stdout；工作目錄（含 `.scratch/`）沒有新增任何檔案

| 子項 | 測試識別與行號 |
|---|---|
| 只輸出到 stdout | `test_coverage.CoverageOnlyTests::test_ACT_S02_6_read_only_without_report` 行 165 |
| 工作目錄（含 `.scratch/`）沒有新增任何檔案 | `test_coverage.CoverageOnlyTests::test_ACT_S02_6_read_only_without_report` 行 161；`test_coverage.CoverageOnlyTests::test_ACT_S02_6_read_only_without_report` 行 163 |

## ACT_S03_1

預期結果：`{junit_dir}` 被替換成新建目錄，測試指令看得到環境變數 `AC_RUN_DIR` 指向同一目錄；連續執行兩次得到不同目錄；`.scratch/` 未被 ignore 時腳本把它加進 `.git/info/exclude`

| 子項 | 測試識別與行號 |
|---|---|
| `{junit_dir}` 被替換成新建目錄 | `test_run_source.RunSourceTests::test_ACT_S03_1_run_dir_created_and_exposed` 行 38；`test_run_source.RunSourceTests::test_ACT_S03_1_run_dir_created_and_exposed` 行 40；`test_run_source.RunSourceTests::test_ACT_S03_1_junit_dir_with_space_in_path` 行 52 |
| 測試指令看得到 `AC_RUN_DIR` 指向同一目錄 | `test_run_source.RunSourceTests::test_ACT_S03_1_run_dir_created_and_exposed` 行 38 |
| 連續執行兩次得到不同目錄 | `test_run_source.RunSourceTests::test_ACT_S03_1_run_dir_created_and_exposed` 行 42 |
| `.scratch/` 未被 ignore 時加進 `.git/info/exclude` | `test_run_source.RunSourceTests::test_ACT_S03_1_run_dir_created_and_exposed` 行 46 |

## ACT_S03_2

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_source.RunSourceTests::test_ACT_S03_2_no_junit_file` 行 59 |

## ACT_S03_3

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_source.RunSourceTests::test_ACT_S03_3_corrupt_junit` 行 66 |

## ACT_S03_4

預期結果：失敗；報告列出重複的測試識別

| 子項 | 測試識別與行號 |
|---|---|
| 同一測試識別出現兩次 → 失敗 | `test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_in_one_file` 行 75；`test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_across_files` 行 93 |
| 報告列出重複的測試識別 | `test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_in_one_file` 行 78；`test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_across_files` 行 96 |

## ACT_S03_5

預期結果：早 1 秒：採用；早 3 秒（例如複製進來的舊檔）：拒絕採用並判定失敗

| 子項 | 測試識別與行號 |
|---|---|
| 早 1 秒：採用 | `test_run_source.RunSourceTests::test_ACT_S03_5_one_second_early_accepted` 行 101 |
| 早 3 秒：拒絕採用並判定失敗 | `test_run_source.RunSourceTests::test_ACT_S03_5_three_seconds_early_rejected` 行 108 |

## ACT_S04_1

預期結果：失敗；報告含 `非正式證據`

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_source.IntegrityTests::test_ACT_S04_1_uncommitted_modification` 行 119；`test_run_source.IntegrityTests::test_ACT_S04_1_untracked_file` 行 129 |
| 報告含「非正式證據」 | `test_run_source.IntegrityTests::test_ACT_S04_1_uncommitted_modification` 行 121；`test_run_source.IntegrityTests::test_ACT_S04_1_untracked_file` 行 131 |

## ACT_S04_2

預期結果：失敗；報告含 `非正式證據`

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_source.IntegrityTests::test_ACT_S04_2_commit_created_during_run` 行 140；`test_run_source.IntegrityTests::test_ACT_S04_2_file_left_in_worktree` 行 150 |
| 報告含「非正式證據」 | `test_run_source.IntegrityTests::test_ACT_S04_2_commit_created_during_run` 行 142；`test_run_source.IntegrityTests::test_ACT_S04_2_file_left_in_worktree` 行 152 |

## ACT_S04_3

預期結果：報告記錄指令、開始與結束時間、`HEAD` SHA、規格路徑與雜湊、核准紀錄版本、Python 版本、作業系統、`ac_trace.py` 的路徑與內容雜湊、它是否位於受測工作目錄之外

| 子項 | 測試識別與行號 |
|---|---|
| 指令 | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 163 |
| 開始與結束時間（只檢查「開始」「結束」字樣，未檢查時間值） | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 164；`test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 165 |
| `HEAD` SHA | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 167 |
| 規格路徑 | **缺** |
| 規格雜湊 | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 168 |
| 核准紀錄版本 | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 169 |
| Python 版本 | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 171 |
| 作業系統 | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 172 |
| `ac_trace.py` 的路徑與內容雜湊 | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 174；`test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 175 |
| 是否位於受測工作目錄之外 | `test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report` 行 173 |

## ACT_S05_1

預期結果：成功；報告標題 `# 完整驗收（--run）`，依序含結論與執行資訊、未通過案例、核准例外、逐案例證據表、保證範圍說明

| 子項 | 測試識別與行號 |
|---|---|
| 成功 | `test_run_matching.MatchingTests::test_ACT_S05_1_full_pass_report_sections` 行 45 |
| 報告標題 `# 完整驗收（--run）` | `test_run_matching.MatchingTests::test_ACT_S05_1_full_pass_report_sections` 行 47 |
| 依序含結論與執行資訊、未通過案例、核准例外、逐案例證據表、保證範圍說明 | `test_run_matching.MatchingTests::test_ACT_S05_1_full_pass_report_sections` 行 51 |

## ACT_S05_2

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_matching.MatchingTests::test_ACT_S05_2_all_skipped` 行 58 |

## ACT_S05_3

預期結果：失敗；標「未執行」

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_matching.MatchingTests::test_ACT_S05_3_test_not_in_results` 行 65 |
| 標「未執行」 | `test_run_matching.MatchingTests::test_ACT_S05_3_test_not_in_results` 行 68 |

## ACT_S05_4

預期結果：失敗；B 標「未執行」

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_matching.MatchingTests::test_ACT_S05_4_one_of_two_tests_missing` 行 80 |
| B 標「未執行」 | `test_run_matching.MatchingTests::test_ACT_S05_4_one_of_two_tests_missing` 行 83 |

## ACT_S05_5

預期結果：失敗；標「未登記」

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_matching.MatchingTests::test_ACT_S05_5_unregistered_test` 行 91 |
| 標「未登記」 | `test_run_matching.MatchingTests::test_ACT_S05_5_unregistered_test` 行 94 |

## ACT_S05_6

預期結果：`INV_S03_1` 不配對 `INV_S03_12`；`XINV_S03_1` 不配對；`testINV_S03_1`、`TestINV_S03_1`、`INV_S03_1RejectsOverdue` 會配對

| 子項 | 測試識別與行號 |
|---|---|
| `INV_S03_1` 不配對 `INV_S03_12` | `test_run_matching.MatchingTests::test_ACT_S05_6_id_does_not_match_longer_id` 行 114 |
| `XINV_S03_1` 不配對 | `test_run_matching.MatchingTests::test_ACT_S05_6_x_prefix_not_matched` 行 104 |
| `testINV_S03_1` 會配對 | `test_run_matching.MatchingTests::test_ACT_S05_6_lowercase_test_prefix_matches` 行 123（經 _unregistered_matches） |
| `TestINV_S03_1` 會配對 | `test_run_matching.MatchingTests::test_ACT_S05_6_capital_test_prefix_matches` 行 123（經 _unregistered_matches） |
| `INV_S03_1RejectsOverdue` 會配對 | `test_run_matching.MatchingTests::test_ACT_S05_6_id_followed_by_words_matches` 行 123（經 _unregistered_matches） |

## ACT_S05_7

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_matching.MatchingTests::test_ACT_S05_7_command_exit_code_nonzero` 行 138 |

## ACT_S05_8

預期結果：訊息以 `AC-MISSING:` 開頭的 skip 在報告列出缺少的內容；沒有寫原因的 skip 標「原因未說明」；兩者都讓必驗案例未通過

| 子項 | 測試識別與行號 |
|---|---|
| `AC-MISSING:` 開頭的 skip 在報告列出缺少的內容 | `test_run_matching.MatchingTests::test_ACT_S05_8_skip_reasons` 行 151 |
| 沒有寫原因的 skip 標「原因未說明」 | `test_run_matching.MatchingTests::test_ACT_S05_8_skip_reasons` 行 155 |
| 兩者都讓必驗案例未通過 | `test_run_matching.MatchingTests::test_ACT_S05_8_skip_reasons` 行 148 |

## ACT_S05_9

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_matching.MatchingTests::test_ACT_S05_9_spec_modified_after_approval` 行 163 |

## ACT_S05_10

預期結果：失敗；標「孤兒 ID」

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_matching.MatchingTests::test_ACT_S05_10_orphan_id_in_manifest` 行 171 |
| 標「孤兒 ID」 | `test_run_matching.MatchingTests::test_ACT_S05_10_orphan_id_in_manifest` 行 174 |

## ACT_S06_1

預期結果：成功；逐案例證據表分成「以 fake 通過」與「以 sandbox／real 通過」兩區

| 子項 | 測試識別與行號 |
|---|---|
| 成功 | `test_run_matching.DataSourceTests::test_ACT_S06_1_declarations_match_plan` 行 191 |
| 證據表分成「以 fake 通過」與「以 sandbox／real 通過」兩區 | `test_run_matching.DataSourceTests::test_ACT_S06_1_declarations_match_plan` 行 196；`test_run_matching.DataSourceTests::test_ACT_S06_1_declarations_match_plan` 行 199 |

## ACT_S06_2

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_run_matching.DataSourceTests::test_ACT_S06_2_declared_mode_differs_from_plan` 行 208 |

## ACT_S06_3

預期結果：失敗；沒有宣告的標「來源未確認」

| 子項 | 測試識別與行號 |
|---|---|
| 失敗（沒有宣告 / 宣告為 fake） | `test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_without_declaration` 行 217；`test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_declared_fake` 行 226 |
| 沒有宣告的標「來源未確認」 | `test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_without_declaration` 行 220 |

## ACT_S06_4

預期結果：不因此失敗；標「來源未確認」

| 子項 | 測試識別與行號 |
|---|---|
| 不因此失敗 | `test_run_matching.DataSourceTests::test_ACT_S06_4_fake_plan_without_declaration` 行 233 |
| 標「來源未確認」 | `test_run_matching.DataSourceTests::test_ACT_S06_4_fake_plan_without_declaration` 行 236 |

## ACT_S07_1

預期結果：成功；測試指令結束碼非 0 不影響；報告標題 `# 紅燈證據（--red）`，記錄案例 ID、每個測試識別與失敗摘要、`HEAD`、規格雜湊、核准紀錄版本、執行型態「當時執行」，並含可機器讀取的證據區塊

| 子項 | 測試識別與行號 |
|---|---|
| 成功；測試指令結束碼非 0 不影響 | `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 50；`test_red.RedModeTests::test_ACT_S07_1_error_result_counts_as_red` 行 80 |
| 報告標題 `# 紅燈證據（--red）` | `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 54 |
| 記錄案例 ID、每個測試識別與失敗摘要 | `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 56；`test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 74 |
| 記錄 `HEAD` | `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 59；`test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 67 |
| 記錄規格雜湊 | `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 60；`test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 68 |
| 記錄核准紀錄版本 | `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 61；`test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 69 |
| 執行型態「當時執行」 | `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 62；`test_red.RedModeTests::test_ACT_S07_1_in_repo_run_type` 行 163 |
| 含可機器讀取的證據區塊 | `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail` 行 63 |

## ACT_S07_2

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 有一個測試通過 → 失敗 | `test_red.RedModeTests::test_ACT_S07_2_one_test_passes` 行 88 |
| 有一個測試 skip → 失敗 | `test_red.RedModeTests::test_ACT_S07_2_one_test_skipped` 行 95 |
| 有一個測試未執行 → 失敗 | `test_red.RedModeTests::test_ACT_S07_2_one_test_not_executed` 行 102 |

## ACT_S07_3

預期結果：不影響結果

| 子項 | 測試識別與行號 |
|---|---|
| 其他案例還沒有測試不影響結果 | `test_red.RedModeTests::test_ACT_S07_3_other_cases_without_tests` 行 110 |

## ACT_S07_4

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 選定案例沒有任何一列 → 失敗 | `test_red.RedModeTests::test_ACT_S07_4_selected_case_has_no_manifest_row` 行 117 |

## ACT_S07_5

預期結果：報告執行型態為「事後回放」，記錄 `ac_trace.py` 與每個外部工具的路徑、所在 commit、內容雜湊

| 子項 | 測試識別與行號 |
|---|---|
| 報告執行型態為「事後回放」 | `test_red.RedModeTests::test_ACT_S07_5_replay_records_external_tools` 行 138 |
| 記錄 `ac_trace.py` 的路徑、所在 commit、內容雜湊 | `test_red.RedModeTests::test_ACT_S07_5_replay_records_external_tools` 行 142 |
| 記錄每個外部工具的路徑、所在 commit、內容雜湊 | `test_red.RedModeTests::test_ACT_S07_5_replay_records_external_tools` 行 147 |

## ACT_S08_1

預期結果：成功；報告列出紅燈 commit 到 `HEAD` 之間測試檔的 `git diff --stat`

| 子項 | 測試識別與行號 |
|---|---|
| 成功（紅燈 commit 是 HEAD 的祖先、之後有測試檔被修改） | `test_red_binding.RedBindingTests::test_ACT_S08_1_stage_ancestor_with_test_diff` 行 35 |
| 報告列出紅燈 commit 到 `HEAD` 之間測試檔的 `git diff --stat` | `test_red_binding.RedBindingTests::test_ACT_S08_1_stage_ancestor_with_test_diff` 行 37 |

## ACT_S08_2

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 「新增」案例沒有紅燈報告 → 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_2_no_red_report` 行 45 |
| 紅燈報告的規格雜湊與目前核准的不同 → 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_2_red_spec_hash_differs` 行 57 |

## ACT_S08_3

預期結果：失敗；該測試找不到紅燈紀錄

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_3_test_added_after_red` 行 69 |
| 該測試找不到紅燈紀錄 | `test_red_binding.RedBindingTests::test_ACT_S08_3_test_added_after_red` 行 72 |

## ACT_S08_4

預期結果：成功

| 子項 | 測試識別與行號 |
|---|---|
| squash commit 的 `Phase`、`Reviewed-SHA` 可追溯到紅燈 commit，且測試檔在 `Reviewed-SHA` 與 `HEAD` 相同 → 成功 | `test_red_binding.RedBindingTests::test_ACT_S08_4_integration_traced_through_squash` 行 80 |

## ACT_S08_5

預期結果：失敗；報告列出差異的檔案

| 子項 | 測試識別與行號 |
|---|---|
| 可追溯但測試檔在 `Reviewed-SHA` 與 `HEAD` 不同 → 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_5_integration_test_file_changed` 行 91 |
| 報告列出差異的檔案 | `test_red_binding.RedBindingTests::test_ACT_S08_5_integration_test_file_changed` 行 94 |

## ACT_S08_6

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 紅燈 commit 不是祖先且沒有可追溯的 `Reviewed-SHA` → 失敗（完全沒有 trailer） | `test_red_binding.RedBindingTests::test_ACT_S08_6_no_trailer` 行 108 |
| trailer 被空行隔開而讀不到 → 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_6_trailer_after_blank_line` 行 114 |
| （計畫補充）缺少 `Phase` → 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_6_phase_missing` 行 120 |
| （計畫補充）`Phase` 不符 → 失敗 | `test_red_binding.RedBindingTests::test_ACT_S08_6_phase_mismatch` 行 126 |
| （計畫補充）`Reviewed-SHA` commit 已不存在 → 失敗、無 traceback | `test_red_binding.RedBindingTests::test_ACT_S08_6_reviewed_sha_object_missing` 行 138；`test_red_binding.RedBindingTests::test_ACT_S08_6_reviewed_sha_object_missing` 行 142 |

## ACT_S08_7

預期結果：不核對紅燈證據，其餘規則照常；報告標題 `# 回歸執行（未核對紅燈證據）`

| 子項 | 測試識別與行號 |
|---|---|
| 不核對紅燈證據（沒給 `--red-evidence` 也通過） | `test_red_binding.RedBindingTests::test_ACT_S08_7_regression_skips_red_evidence` 行 149 |
| 其餘規則照常 | `test_red_binding.RedBindingTests::test_ACT_S08_7_regression_other_rules_apply` 行 159 |
| 報告標題 `# 回歸執行（未核對紅燈證據）` | `test_red_binding.RedBindingTests::test_ACT_S08_7_regression_skips_red_evidence` 行 151 |

## ACT_S09_1

預期結果：不因此失敗；例外與剩餘風險列在報告的例外區

| 子項 | 測試識別與行號 |
|---|---|
| 不因此失敗 | `test_exceptions.ExceptionTests::test_ACT_S09_1_deferred_case_without_test_or_red` 行 37 |
| 例外與剩餘風險列在報告的例外區 | `test_exceptions.ExceptionTests::test_ACT_S09_1_deferred_case_without_test_or_red` 行 40 |

## ACT_S09_2

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_exceptions.ExceptionTests::test_ACT_S09_2_exception_case_test_fails` 行 46 |

## ACT_S09_3

預期結果：失敗

| 子項 | 測試識別與行號 |
|---|---|
| 失敗 | `test_exceptions.ExceptionTests::test_ACT_S09_3_exception_revoked_in_new_version` 行 54 |

## ACT_S09_4

預期結果：不影響結束碼，列在例外區

| 子項 | 測試識別與行號 |
|---|---|
| 不影響結束碼 | `test_exceptions.ExceptionTests::test_ACT_S09_4_exception_case_skipped` 行 62 |
| 列在例外區 | `test_exceptions.ExceptionTests::test_ACT_S09_4_exception_case_skipped` 行 65 |

## ACT_S10_1

預期結果：逐案例證據表列出測試原始檔與行號、`AC-ASSERT` 所在行的內容、紅燈報告路徑與 commit

| 子項 | 測試識別與行號 |
|---|---|
| 測試原始檔與行號 | `test_report.ReportTests::test_ACT_S10_1_evidence_table_with_ac_assert` 行 39 |
| `AC-ASSERT` 所在行的內容 | `test_report.ReportTests::test_ACT_S10_1_evidence_table_with_ac_assert` 行 41 |
| 紅燈報告路徑與 commit | `test_report.ReportTests::test_ACT_S10_1_evidence_table_with_ac_assert` 行 43 |

## ACT_S10_2

預期結果：該案例標「缺少關鍵斷言標記」；不因此失敗

| 子項 | 測試識別與行號 |
|---|---|
| 該案例標「缺少關鍵斷言標記」 | `test_report.ReportTests::test_ACT_S10_2_no_ac_assert_marker` 行 58 |
| 不因此失敗 | `test_report.ReportTests::test_ACT_S10_2_no_ac_assert_marker` 行 54 |

## ACT_S10_3

預期結果：報告寫入該路徑，內容與 stdout 相同；報告結尾固定說明腳本能保證與不能保證的範圍

| 子項 | 測試識別與行號 |
|---|---|
| 報告寫入該路徑，內容與 stdout 相同 | `test_report.ReportTests::test_ACT_S10_3_report_file_equals_stdout` 行 69 |
| 報告結尾固定說明腳本能保證與不能保證的範圍 | `test_report.ReportTests::test_ACT_S10_3_report_file_equals_stdout` 行 71 |
| （Review Focus 3）非 UTF-8 主控台不丟 UnicodeEncodeError、結束碼 0 | `test_report.ReportTests::test_ACT_S10_3_non_utf8_console` 行 78 |

## ACT_S11_1

預期結果：測試識別正確，通過、失敗、skip 正確辨識

| 子項 | 測試識別與行號 |
|---|---|
| 測試識別正確（沒有未執行、未登記） | `test_formats.FormatTests::test_ACT_S11_1_pytest_sample` 行 41（經 check_sample） |
| 通過辨識為通過 | `test_formats.FormatTests::test_ACT_S11_1_pytest_sample` 行 42（經 check_sample） |
| 失敗辨識為失敗 | `test_formats.FormatTests::test_ACT_S11_1_pytest_sample` 行 46（經 check_sample） |
| skip 辨識為 skip | `test_formats.FormatTests::test_ACT_S11_1_pytest_sample` 行 48（經 check_sample） |

## ACT_S11_2

預期結果：同上

| 子項 | 測試識別與行號 |
|---|---|
| 測試識別正確（沒有未執行、未登記） | `test_formats.FormatTests::test_ACT_S11_2_phpunit_sample_nested_testsuite` 行 41（經 check_sample） |
| 通過辨識為通過 | `test_formats.FormatTests::test_ACT_S11_2_phpunit_sample_nested_testsuite` 行 42（經 check_sample） |
| 失敗辨識為失敗 | `test_formats.FormatTests::test_ACT_S11_2_phpunit_sample_nested_testsuite` 行 46（經 check_sample） |
| skip 辨識為 skip | `test_formats.FormatTests::test_ACT_S11_2_phpunit_sample_nested_testsuite` 行 48（經 check_sample） |

## ACT_S11_3

預期結果：同上

| 子項 | 測試識別與行號 |
|---|---|
| 測試識別正確（沒有未執行、未登記） | `test_formats.FormatTests::test_ACT_S11_3_jest_sample` 行 41（經 check_sample） |
| 通過辨識為通過 | `test_formats.FormatTests::test_ACT_S11_3_jest_sample` 行 42（經 check_sample） |
| 失敗辨識為失敗 | `test_formats.FormatTests::test_ACT_S11_3_jest_sample` 行 46（經 check_sample） |
| skip 辨識為 skip | `test_formats.FormatTests::test_ACT_S11_3_jest_sample` 行 48（經 check_sample） |

## ACT_S11_4

預期結果：同上

| 子項 | 測試識別與行號 |
|---|---|
| 測試識別正確（沒有未執行、未登記） | `test_formats.FormatTests::test_ACT_S11_4_go_sample` 行 41（經 check_sample） |
| 通過辨識為通過 | `test_formats.FormatTests::test_ACT_S11_4_go_sample` 行 42（經 check_sample） |
| 失敗辨識為失敗 | `test_formats.FormatTests::test_ACT_S11_4_go_sample` 行 46（經 check_sample） |
| skip 辨識為 skip | `test_formats.FormatTests::test_ACT_S11_4_go_sample` 行 48（經 check_sample） |

## 缺口彙整

- ACT_S04_3：規格路徑
