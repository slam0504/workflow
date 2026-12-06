# 紅燈紀錄逐筆比對（p1）

- 原始紀錄：ac-trace-red-bootstrap.txt
- 回放報告：red-p1-replay.md
- 測試清單：/Users/eason/playground/workflow-bdd-p1/bdd-acceptance/tools/test-manifest.md
- 正規化：只把 `/Users/eason/playground/workflow-bdd-p1`、`/Users/eason/playground/workflow-bdd-replay` 換成 `<WT>`；時間戳不比對，其餘文字原樣比較。
- 每筆核對四項：結果類型、例外類型、缺少的腳本路徑（須為 `<WT>/bdd-acceptance/tools/ac_trace.py` 或 `junit_runner.py`）、正規化後訊息全文。
- 測試數：原始紀錄 89、回放 89、測試清單 89

| 測試識別 | 原始紀錄 | 回放報告 | 相符 |
|---|---|---|---|
| test_coverage.CoverageOnlyTests::test_ACT_S02_1_all_match | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_1_crlf_inputs_parse_same | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_2_case_without_manifest_row | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_3_name_not_in_source | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_3_source_file_missing | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_approved_on | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_scope | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_commit | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_hash | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_path | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_user_quote | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_version | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_4_spec_changed_after_approval | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_5_orphan_id_in_manifest | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_coverage.CoverageOnlyTests::test_ACT_S02_6_read_only_without_report | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_exceptions.ExceptionTests::test_ACT_S09_1_deferred_case_without_test_or_red | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_exceptions.ExceptionTests::test_ACT_S09_2_exception_case_test_fails | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_exceptions.ExceptionTests::test_ACT_S09_3_exception_revoked_in_new_version | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_exceptions.ExceptionTests::test_ACT_S09_4_exception_case_skipped | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_formats.FormatTests::test_ACT_S11_1_pytest_sample | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_formats.FormatTests::test_ACT_S11_2_phpunit_sample_nested_testsuite | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_formats.FormatTests::test_ACT_S11_3_jest_sample | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_formats.FormatTests::test_ACT_S11_4_go_sample | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py | 是 |
| test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_error_only | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py | 是 |
| test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_failure | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py | 是 |
| test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_failure_only | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py | 是 |
| test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_zero_when_all_pass | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py | 是 |
| test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_zero_when_all_skipped | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/junit_runner.py | 是 |
| test_red.RedModeTests::test_ACT_S07_1_all_selected_fail | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red.RedModeTests::test_ACT_S07_1_error_result_counts_as_red | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red.RedModeTests::test_ACT_S07_1_in_repo_run_type | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red.RedModeTests::test_ACT_S07_2_one_test_not_executed | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red.RedModeTests::test_ACT_S07_2_one_test_passes | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red.RedModeTests::test_ACT_S07_2_one_test_skipped | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red.RedModeTests::test_ACT_S07_3_other_cases_without_tests | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red.RedModeTests::test_ACT_S07_4_selected_case_has_no_manifest_row | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red.RedModeTests::test_ACT_S07_5_replay_records_external_tools | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_1_stage_ancestor_with_test_diff | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_2_no_red_report | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_2_red_spec_hash_differs | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_3_test_added_after_red | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_4_integration_traced_through_squash | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_5_integration_test_file_changed | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_6_no_trailer | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_6_phase_mismatch | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_6_phase_missing | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_6_reviewed_sha_after_blank_line | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_6_reviewed_sha_object_missing | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_6_trailer_after_blank_line | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_7_regression_other_rules_apply | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_red_binding.RedBindingTests::test_ACT_S08_7_regression_skips_red_evidence | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_report.ReportTests::test_ACT_S10_1_evidence_table_with_ac_assert | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_report.ReportTests::test_ACT_S10_2_no_ac_assert_marker | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_report.ReportTests::test_ACT_S10_3_non_utf8_console | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_report.ReportTests::test_ACT_S10_3_report_file_equals_stdout | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.DataSourceTests::test_ACT_S06_1_declarations_match_plan | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.DataSourceTests::test_ACT_S06_2_declared_mode_differs_from_plan | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_declared_fake | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_without_declaration | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.DataSourceTests::test_ACT_S06_4_fake_plan_without_declaration | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_10_orphan_id_in_manifest | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_1_full_pass_report_sections | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_2_all_skipped | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_3_test_not_in_results | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_4_one_of_two_tests_missing | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_5_unregistered_test | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_6_capital_test_prefix_matches | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_6_id_does_not_match_longer_id | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_6_id_followed_by_words_matches | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_6_lowercase_test_prefix_matches | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_6_x_prefix_not_matched | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_7_command_exit_code_nonzero | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_8_skip_reasons | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_matching.MatchingTests::test_ACT_S05_9_spec_modified_after_approval | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.IntegrityTests::test_ACT_S04_1_uncommitted_modification | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.IntegrityTests::test_ACT_S04_1_untracked_file | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.IntegrityTests::test_ACT_S04_2_commit_created_during_run | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.IntegrityTests::test_ACT_S04_2_file_left_in_worktree | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_1_junit_dir_with_space_in_path | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_1_run_dir_created_and_exposed | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_2_no_junit_file | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_3_corrupt_junit | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_across_files | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_in_one_file | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_4_multiple_files_merged | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_5_one_second_early_accepted | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |
| test_run_source.RunSourceTests::test_ACT_S03_5_three_seconds_early_rejected | 原始：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py／訊息全文相同=True | 回放：failure／AssertionError／<WT>/bdd-acceptance/tools/ac_trace.py | 是 |

比對結論：一致
