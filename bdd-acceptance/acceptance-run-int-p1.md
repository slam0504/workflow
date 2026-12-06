# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 53 個（規格共 53 個案例，核准例外 0 個）：通過 53 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} bdd-acceptance/tools/tests
- 開始：2026-12-06T21:47:48.715+08:00
- 結束：2026-12-06T21:49:27.165+08:00
- 測試指令結束碼：0
- HEAD：5564bb0fff385ff071f91a55679ed35e341364f1
- 規格：bdd-acceptance/tools/acceptance-spec.md
- 規格雜湊：c2811c62924026e09c3cd41985d7fc84a034574c
- 核准紀錄版本：v1
- Python 版本：3.15.2
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-int-bdd/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e98905b6de090328ecc9c0e641816e05c3989ddf
- ac_trace.py 所在 commit：5564bb0fff385ff071f91a55679ed35e341364f1
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-int-bdd/.scratch/ac-runs/0d7fa8d5

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f 不是 HEAD 的祖先；經 squash commit 5564bb0fff385ff071f91a55679ed35e341364f1（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同

### 以 fake 通過

- ACT_S01_1｜通過｜預期：XML 每個 testcase 的 `classname` 為「模組.類別」、`name` 為方法名；失敗為 `failure`、錯誤為 `error`、skip 為 `skipped` 且保留 skip 訊息｜關鍵斷言：bdd-acceptance/tools/tests/test_junit_runner.py:31 # AC-ASSERT: ACT_S01_1 通過的測試沒有任何子元素｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/junit_runner.py
    - 測試 test_junit_runner.JunitRunnerTests::test_ACT_S01_1_mixed_results_written_to_junit｜bdd-acceptance/tools/tests/test_junit_runner.py:23｜通過｜資料模式：來源未確認
- ACT_S01_2｜通過｜預期：有任一 failure 或 error 時結束碼非 0；全部通過或 skip 時為 0｜關鍵斷言：bdd-acceptance/tools/tests/test_junit_runner.py:54 # AC-ASSERT: ACT_S01_2 有 failure 或 error 時結束碼非 0｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_failure｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/junit_runner.py
    - 紅燈失敗訊息：test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_zero_when_all_pass｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/junit_runner.py
    - 紅燈失敗訊息：test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_zero_when_all_skipped｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/junit_runner.py
    - 紅燈失敗訊息：test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_failure_only｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/junit_runner.py
    - 紅燈失敗訊息：test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_error_only｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/junit_runner.py
    - 測試 test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_failure｜bdd-acceptance/tools/tests/test_junit_runner.py:49｜通過｜資料模式：來源未確認
    - 測試 test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_zero_when_all_pass｜bdd-acceptance/tools/tests/test_junit_runner.py:77｜通過｜資料模式：來源未確認
    - 測試 test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_zero_when_all_skipped｜bdd-acceptance/tools/tests/test_junit_runner.py:84｜通過｜資料模式：來源未確認
    - 測試 test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_failure_only｜bdd-acceptance/tools/tests/test_junit_runner.py:67｜通過｜資料模式：來源未確認
    - 測試 test_junit_runner.JunitRunnerTests::test_ACT_S01_2_exit_code_nonzero_on_error_only｜bdd-acceptance/tools/tests/test_junit_runner.py:72｜通過｜資料模式：來源未確認
- ACT_S02_1｜通過｜預期：成功；報告標題為 `# ID 對照檢查（非驗收）`，並註明只是原始碼層級對照｜關鍵斷言：bdd-acceptance/tools/tests/test_coverage.py:38 # AC-ASSERT: ACT_S02_1 全部對得上時結論為通過｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_1_all_match｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_1_crlf_inputs_parse_same｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_1_all_match｜bdd-acceptance/tools/tests/test_coverage.py:34｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_1_crlf_inputs_parse_same｜bdd-acceptance/tools/tests/test_coverage.py:45｜通過｜資料模式：來源未確認
- ACT_S02_2｜通過｜預期：失敗；報告列出該案例 ID 為缺少測試｜關鍵斷言：bdd-acceptance/tools/tests/test_coverage.py:63 # AC-ASSERT: ACT_S02_2 缺少測試時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_2_case_without_manifest_row｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_2_case_without_manifest_row｜bdd-acceptance/tools/tests/test_coverage.py:60｜通過｜資料模式：來源未確認
- ACT_S02_3｜通過｜預期：失敗；報告列出該列｜關鍵斷言：bdd-acceptance/tools/tests/test_coverage.py:74 # AC-ASSERT: ACT_S02_3 原始檔不存在時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_3_name_not_in_source｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_3_source_file_missing｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_3_name_not_in_source｜bdd-acceptance/tools/tests/test_coverage.py:80｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_3_source_file_missing｜bdd-acceptance/tools/tests/test_coverage.py:69｜通過｜資料模式：來源未確認
- ACT_S02_4｜通過｜預期：失敗；報告寫出兩個雜湊｜關鍵斷言：bdd-acceptance/tools/tests/test_coverage.py:101 # AC-ASSERT: ACT_S02_4 雜湊不符時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_approved_on｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_scope｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_commit｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_hash｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_path｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_user_quote｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_version｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_4_spec_changed_after_approval｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_approved_on｜bdd-acceptance/tools/tests/test_coverage.py:137｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_scope｜bdd-acceptance/tools/tests/test_coverage.py:145｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_commit｜bdd-acceptance/tools/tests/test_coverage.py:129｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_hash｜bdd-acceptance/tools/tests/test_coverage.py:133｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_spec_path｜bdd-acceptance/tools/tests/test_coverage.py:125｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_user_quote｜bdd-acceptance/tools/tests/test_coverage.py:141｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_4_approval_missing_version｜bdd-acceptance/tools/tests/test_coverage.py:121｜通過｜資料模式：來源未確認
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_4_spec_changed_after_approval｜bdd-acceptance/tools/tests/test_coverage.py:92｜通過｜資料模式：來源未確認
- ACT_S02_5｜通過｜預期：失敗；該 ID 標「孤兒 ID」｜關鍵斷言：bdd-acceptance/tools/tests/test_coverage.py:154 # AC-ASSERT: ACT_S02_5 測試清單有規格沒有的案例 ID 時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_5_orphan_id_in_manifest｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_5_orphan_id_in_manifest｜bdd-acceptance/tools/tests/test_coverage.py:149｜通過｜資料模式：來源未確認
- ACT_S02_6｜通過｜預期：只輸出到 stdout；工作目錄（含 `.scratch/`）沒有新增任何檔案｜關鍵斷言：bdd-acceptance/tools/tests/test_coverage.py:166 # AC-ASSERT: ACT_S02_6 執行前後工作目錄的檔案清單完全相同｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_coverage.CoverageOnlyTests::test_ACT_S02_6_read_only_without_report｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_coverage.CoverageOnlyTests::test_ACT_S02_6_read_only_without_report｜bdd-acceptance/tools/tests/test_coverage.py:160｜通過｜資料模式：來源未確認
- ACT_S03_1｜通過｜預期：{junit_dir}` 被替換成新建目錄，測試指令看得到環境變數 `AC_RUN_DIR` 指向同一目錄；連續執行兩次得到不同目錄；`.scratch/` 未被 ignore 時腳本把它加進 `.git/info/exclude｜關鍵斷言：bdd-acceptance/tools/tests/test_run_source.py:42 # AC-ASSERT: ACT_S03_1 AC_RUN_DIR 與 {junit_dir} 替換後的目錄相同｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_1_junit_dir_with_space_in_path｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_1_run_dir_created_and_exposed｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_1_junit_dir_with_space_in_path｜bdd-acceptance/tools/tests/test_run_source.py:53｜通過｜資料模式：來源未確認
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_1_run_dir_created_and_exposed｜bdd-acceptance/tools/tests/test_run_source.py:31｜通過｜資料模式：來源未確認
- ACT_S03_2｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_run_source.py:63 # AC-ASSERT: ACT_S03_2 測試指令沒有產生 JUnit 檔時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_2_no_junit_file｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_2_no_junit_file｜bdd-acceptance/tools/tests/test_run_source.py:60｜通過｜資料模式：來源未確認
- ACT_S03_3｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_run_source.py:70 # AC-ASSERT: ACT_S03_3 JUnit 檔無法解析時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_3_corrupt_junit｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_3_corrupt_junit｜bdd-acceptance/tools/tests/test_run_source.py:67｜通過｜資料模式：來源未確認
- ACT_S03_4｜通過｜預期：失敗；報告列出重複的測試識別｜關鍵斷言：bdd-acceptance/tools/tests/test_run_source.py:79 # AC-ASSERT: ACT_S03_4 同一測試識別出現兩次時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_across_files｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_in_one_file｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_4_multiple_files_merged｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_across_files｜bdd-acceptance/tools/tests/test_run_source.py:93｜通過｜資料模式：來源未確認
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_4_duplicate_in_one_file｜bdd-acceptance/tools/tests/test_run_source.py:75｜通過｜資料模式：來源未確認
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_4_multiple_files_merged｜bdd-acceptance/tools/tests/test_run_source.py:85｜通過｜資料模式：來源未確認
- ACT_S03_5｜通過｜預期：早 1 秒：採用；早 3 秒（例如複製進來的舊檔）：拒絕採用並判定失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_run_source.py:106 # AC-ASSERT: ACT_S03_5 早 1 秒的 JUnit 檔採用｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_5_one_second_early_accepted｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_source.RunSourceTests::test_ACT_S03_5_three_seconds_early_rejected｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_5_one_second_early_accepted｜bdd-acceptance/tools/tests/test_run_source.py:103｜通過｜資料模式：來源未確認
    - 測試 test_run_source.RunSourceTests::test_ACT_S03_5_three_seconds_early_rejected｜bdd-acceptance/tools/tests/test_run_source.py:110｜通過｜資料模式：來源未確認
- ACT_S04_1｜通過｜預期：失敗；報告含 `非正式證據｜關鍵斷言：bdd-acceptance/tools/tests/test_run_source.py:123 # AC-ASSERT: ACT_S04_1 執行前有未 commit 的修改時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_source.IntegrityTests::test_ACT_S04_1_uncommitted_modification｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_source.IntegrityTests::test_ACT_S04_1_untracked_file｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_source.IntegrityTests::test_ACT_S04_1_uncommitted_modification｜bdd-acceptance/tools/tests/test_run_source.py:119｜通過｜資料模式：來源未確認
    - 測試 test_run_source.IntegrityTests::test_ACT_S04_1_untracked_file｜bdd-acceptance/tools/tests/test_run_source.py:129｜通過｜資料模式：來源未確認
- ACT_S04_2｜通過｜預期：失敗；報告含 `非正式證據｜關鍵斷言：bdd-acceptance/tools/tests/test_run_source.py:144 # AC-ASSERT: ACT_S04_2 測試指令執行中建立新 commit 時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_source.IntegrityTests::test_ACT_S04_2_commit_created_during_run｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_source.IntegrityTests::test_ACT_S04_2_file_left_in_worktree｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_source.IntegrityTests::test_ACT_S04_2_commit_created_during_run｜bdd-acceptance/tools/tests/test_run_source.py:139｜通過｜資料模式：來源未確認
    - 測試 test_run_source.IntegrityTests::test_ACT_S04_2_file_left_in_worktree｜bdd-acceptance/tools/tests/test_run_source.py:150｜通過｜資料模式：來源未確認
- ACT_S04_3｜通過｜預期：報告記錄指令、開始與結束時間、`HEAD` SHA、規格路徑與雜湊、核准紀錄版本、Python 版本、作業系統、`ac_trace.py` 的路徑與內容雜湊、它是否位於受測工作目錄之外｜關鍵斷言：bdd-acceptance/tools/tests/test_run_source.py:181 # AC-ASSERT: ACT_S04_3 報告記錄指令（含測試指令的路徑）｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_source.IntegrityTests::test_ACT_S04_3_execution_info_in_report｜bdd-acceptance/tools/tests/test_run_source.py:160｜通過｜資料模式：來源未確認
- ACT_S05_1｜通過｜預期：成功；報告標題 `# 完整驗收（--run）`，依序含結論與執行資訊、未通過案例、核准例外、逐案例證據表、保證範圍說明｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:45 # AC-ASSERT: ACT_S05_1 全部通過且紅燈證據有效時成功｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_1_full_pass_report_sections｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_1_full_pass_report_sections｜bdd-acceptance/tools/tests/test_run_matching.py:41｜通過｜資料模式：來源未確認
- ACT_S05_2｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:58 # AC-ASSERT: ACT_S05_2 全部案例都被 skip 時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_2_all_skipped｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_2_all_skipped｜bdd-acceptance/tools/tests/test_run_matching.py:55｜通過｜資料模式：來源未確認
- ACT_S05_3｜通過｜預期：失敗；標「未執行」｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:65 # AC-ASSERT: ACT_S05_3 必驗案例的測試沒有出現在結果中時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_3_test_not_in_results｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_3_test_not_in_results｜bdd-acceptance/tools/tests/test_run_matching.py:62｜通過｜資料模式：來源未確認
- ACT_S05_4｜通過｜預期：失敗；B 標「未執行」｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:80 # AC-ASSERT: ACT_S05_4 同一案例兩個測試只有 A 出現在結果時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_4_one_of_two_tests_missing｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_4_one_of_two_tests_missing｜bdd-acceptance/tools/tests/test_run_matching.py:72｜通過｜資料模式：來源未確認
- ACT_S05_5｜通過｜預期：失敗；標「未登記」｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:91 # AC-ASSERT: ACT_S05_5 名稱含案例 ID 但未登記的測試使驗收失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_5_unregistered_test｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_5_unregistered_test｜bdd-acceptance/tools/tests/test_run_matching.py:87｜通過｜資料模式：來源未確認
- ACT_S05_6｜通過｜預期：INV_S03_1` 不配對 `INV_S03_12`；`XINV_S03_1` 不配對；`testINV_S03_1`、`TestINV_S03_1`、`INV_S03_1RejectsOverdue` 會配對｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:104 # AC-ASSERT: ACT_S05_6 XINV_S03_1 不配對 INV_S03_1，所以不算未登記｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_6_capital_test_prefix_matches｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_6_id_does_not_match_longer_id｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_6_id_followed_by_words_matches｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_6_lowercase_test_prefix_matches｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_6_x_prefix_not_matched｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_6_capital_test_prefix_matches｜bdd-acceptance/tools/tests/test_run_matching.py:133｜通過｜資料模式：來源未確認
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_6_id_does_not_match_longer_id｜bdd-acceptance/tools/tests/test_run_matching.py:108｜通過｜資料模式：來源未確認
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_6_id_followed_by_words_matches｜bdd-acceptance/tools/tests/test_run_matching.py:137｜通過｜資料模式：來源未確認
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_6_lowercase_test_prefix_matches｜bdd-acceptance/tools/tests/test_run_matching.py:129｜通過｜資料模式：來源未確認
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_6_x_prefix_not_matched｜bdd-acceptance/tools/tests/test_run_matching.py:97｜通過｜資料模式：來源未確認
- ACT_S05_7｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:144 # AC-ASSERT: ACT_S05_7 測試全部通過但測試指令結束碼非 0 時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_7_command_exit_code_nonzero｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_7_command_exit_code_nonzero｜bdd-acceptance/tools/tests/test_run_matching.py:141｜通過｜資料模式：來源未確認
- ACT_S05_8｜通過｜預期：訊息以 `AC-MISSING:` 開頭的 skip 在報告列出缺少的內容；沒有寫原因的 skip 標「原因未說明」；兩者都讓必驗案例未通過｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:158 # AC-ASSERT: ACT_S05_8 兩種 skip 的案例都出現在未通過案例段落｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_8_skip_reasons｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_8_skip_reasons｜bdd-acceptance/tools/tests/test_run_matching.py:148｜通過｜資料模式：來源未確認
- ACT_S05_9｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:173 # AC-ASSERT: ACT_S05_9 規格在核准後被修改時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_9_spec_modified_after_approval｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_9_spec_modified_after_approval｜bdd-acceptance/tools/tests/test_run_matching.py:168｜通過｜資料模式：來源未確認
- ACT_S05_10｜通過｜預期：失敗；標「孤兒 ID」｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:181 # AC-ASSERT: ACT_S05_10 測試清單有孤兒 ID 時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.MatchingTests::test_ACT_S05_10_orphan_id_in_manifest｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.MatchingTests::test_ACT_S05_10_orphan_id_in_manifest｜bdd-acceptance/tools/tests/test_run_matching.py:177｜通過｜資料模式：來源未確認
- ACT_S06_1｜通過｜預期：成功；逐案例證據表分成「以 fake 通過」與「以 sandbox／real 通過」兩區｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:201 # AC-ASSERT: ACT_S06_1 宣告與資料計畫相符時成功｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.DataSourceTests::test_ACT_S06_1_declarations_match_plan｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.DataSourceTests::test_ACT_S06_1_declarations_match_plan｜bdd-acceptance/tools/tests/test_run_matching.py:197｜通過｜資料模式：來源未確認
- ACT_S06_2｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:218 # AC-ASSERT: ACT_S06_2 宣告的模式與資料計畫不符時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.DataSourceTests::test_ACT_S06_2_declared_mode_differs_from_plan｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.DataSourceTests::test_ACT_S06_2_declared_mode_differs_from_plan｜bdd-acceptance/tools/tests/test_run_matching.py:215｜通過｜資料模式：來源未確認
- ACT_S06_3｜通過｜預期：失敗；沒有宣告的標「來源未確認」｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:227 # AC-ASSERT: ACT_S06_3 資料計畫為 sandbox 而沒有宣告時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_declared_fake｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_without_declaration｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_declared_fake｜bdd-acceptance/tools/tests/test_run_matching.py:233｜通過｜資料模式：來源未確認
    - 測試 test_run_matching.DataSourceTests::test_ACT_S06_3_sandbox_plan_without_declaration｜bdd-acceptance/tools/tests/test_run_matching.py:224｜通過｜資料模式：來源未確認
- ACT_S06_4｜通過｜預期：不因此失敗；標「來源未確認」｜關鍵斷言：bdd-acceptance/tools/tests/test_run_matching.py:243 # AC-ASSERT: ACT_S06_4 資料計畫為 fake 而沒有宣告時不因此失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_run_matching.DataSourceTests::test_ACT_S06_4_fake_plan_without_declaration｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_run_matching.DataSourceTests::test_ACT_S06_4_fake_plan_without_declaration｜bdd-acceptance/tools/tests/test_run_matching.py:240｜通過｜資料模式：來源未確認
- ACT_S07_1｜通過｜預期：成功；測試指令結束碼非 0 不影響；報告標題 `# 紅燈證據（--red）`，記錄案例 ID、每個測試識別與失敗摘要、`HEAD`、規格雜湊、核准紀錄版本、執行型態「當時執行」，並含可機器讀取的證據區塊｜關鍵斷言：bdd-acceptance/tools/tests/test_red.py:50 # AC-ASSERT: ACT_S07_1 選定案例的測試全部失敗時成功（測試指令結束碼為 1 不影響）｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_1_all_selected_fail｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_1_error_result_counts_as_red｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_1_in_repo_run_type｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red.RedModeTests::test_ACT_S07_1_all_selected_fail｜bdd-acceptance/tools/tests/test_red.py:41｜通過｜資料模式：來源未確認
    - 測試 test_red.RedModeTests::test_ACT_S07_1_error_result_counts_as_red｜bdd-acceptance/tools/tests/test_red.py:77｜通過｜資料模式：來源未確認
    - 測試 test_red.RedModeTests::test_ACT_S07_1_in_repo_run_type｜bdd-acceptance/tools/tests/test_red.py:155｜通過｜資料模式：來源未確認
- ACT_S07_2｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_red.py:88 # AC-ASSERT: ACT_S07_2 選定案例有一個測試通過時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_2_one_test_not_executed｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_2_one_test_passes｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_2_one_test_skipped｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red.RedModeTests::test_ACT_S07_2_one_test_not_executed｜bdd-acceptance/tools/tests/test_red.py:99｜通過｜資料模式：來源未確認
    - 測試 test_red.RedModeTests::test_ACT_S07_2_one_test_passes｜bdd-acceptance/tools/tests/test_red.py:85｜通過｜資料模式：來源未確認
    - 測試 test_red.RedModeTests::test_ACT_S07_2_one_test_skipped｜bdd-acceptance/tools/tests/test_red.py:92｜通過｜資料模式：來源未確認
- ACT_S07_3｜通過｜預期：不影響結果｜關鍵斷言：bdd-acceptance/tools/tests/test_red.py:110 # AC-ASSERT: ACT_S07_3 其他案例還沒有測試時不影響結果｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_3_other_cases_without_tests｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red.RedModeTests::test_ACT_S07_3_other_cases_without_tests｜bdd-acceptance/tools/tests/test_red.py:107｜通過｜資料模式：來源未確認
- ACT_S07_4｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_red.py:117 # AC-ASSERT: ACT_S07_4 選定案例在測試清單中沒有任何一列時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_4_selected_case_has_no_manifest_row｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red.RedModeTests::test_ACT_S07_4_selected_case_has_no_manifest_row｜bdd-acceptance/tools/tests/test_red.py:114｜通過｜資料模式：來源未確認
- ACT_S07_5｜通過｜預期：報告執行型態為「事後回放」，記錄 `ac_trace.py` 與每個外部工具的路徑、所在 commit、內容雜湊｜關鍵斷言：bdd-acceptance/tools/tests/test_red.py:138 # AC-ASSERT: ACT_S07_5 報告執行型態為事後回放｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red.RedModeTests::test_ACT_S07_5_replay_records_external_tools｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red.RedModeTests::test_ACT_S07_5_replay_records_external_tools｜bdd-acceptance/tools/tests/test_red.py:122｜通過｜資料模式：來源未確認
- ACT_S08_1｜通過｜預期：成功；報告列出紅燈 commit 到 `HEAD` 之間測試檔的 `git diff --stat｜關鍵斷言：bdd-acceptance/tools/tests/test_red_binding.py:35 # AC-ASSERT: ACT_S08_1 紅燈 commit 是 HEAD 的祖先時成功｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_1_stage_ancestor_with_test_diff｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_1_stage_ancestor_with_test_diff｜bdd-acceptance/tools/tests/test_red_binding.py:27｜通過｜資料模式：來源未確認
- ACT_S08_2｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_red_binding.py:45 # AC-ASSERT: ACT_S08_2 新增案例沒有紅燈報告時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_2_no_red_report｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_2_red_spec_hash_differs｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_2_no_red_report｜bdd-acceptance/tools/tests/test_red_binding.py:41｜通過｜資料模式：來源未確認
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_2_red_spec_hash_differs｜bdd-acceptance/tools/tests/test_red_binding.py:82｜通過｜資料模式：來源未確認
- ACT_S08_3｜通過｜預期：失敗；該測試找不到紅燈紀錄｜關鍵斷言：bdd-acceptance/tools/tests/test_red_binding.py:101 # AC-ASSERT: ACT_S08_3 紅燈之後才加進測試清單的測試使驗收失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_3_test_added_after_red｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_3_test_added_after_red｜bdd-acceptance/tools/tests/test_red_binding.py:94｜通過｜資料模式：來源未確認
- ACT_S08_4｜通過｜預期：成功｜關鍵斷言：bdd-acceptance/tools/tests/test_red_binding.py:112 # AC-ASSERT: ACT_S08_4 整合分支上 squash commit 的 Phase、Reviewed-SHA 可追溯到紅燈 commit，且測試檔相同時成功｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_4_integration_traced_through_squash｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_4_integration_traced_through_squash｜bdd-acceptance/tools/tests/test_red_binding.py:107｜通過｜資料模式：來源未確認
- ACT_S08_5｜通過｜預期：失敗；報告列出差異的檔案｜關鍵斷言：bdd-acceptance/tools/tests/test_red_binding.py:123 # AC-ASSERT: ACT_S08_5 可追溯但測試檔在 Reviewed-SHA 與 HEAD 不同時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_5_integration_test_file_changed｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_5_integration_test_file_changed｜bdd-acceptance/tools/tests/test_red_binding.py:116｜通過｜資料模式：來源未確認
- ACT_S08_6｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_red_binding.py:140 # AC-ASSERT: ACT_S08_6 整合分支的 commit 完全沒有 trailer 時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_6_no_trailer｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_6_phase_mismatch｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_6_phase_missing｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_6_reviewed_sha_object_missing｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_6_trailer_after_blank_line｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_6_reviewed_sha_after_blank_line｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_6_no_trailer｜bdd-acceptance/tools/tests/test_red_binding.py:136｜通過｜資料模式：來源未確認
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_6_phase_mismatch｜bdd-acceptance/tools/tests/test_red_binding.py:168｜通過｜資料模式：來源未確認
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_6_phase_missing｜bdd-acceptance/tools/tests/test_red_binding.py:162｜通過｜資料模式：來源未確認
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_6_reviewed_sha_object_missing｜bdd-acceptance/tools/tests/test_red_binding.py:174｜通過｜資料模式：來源未確認
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_6_trailer_after_blank_line｜bdd-acceptance/tools/tests/test_red_binding.py:143｜通過｜資料模式：來源未確認
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_6_reviewed_sha_after_blank_line｜bdd-acceptance/tools/tests/test_red_binding.py:149｜通過｜資料模式：來源未確認
- ACT_S08_7｜通過｜預期：不核對紅燈證據，其餘規則照常；報告標題 `# 回歸執行（未核對紅燈證據）｜關鍵斷言：bdd-acceptance/tools/tests/test_red_binding.py:194 # AC-ASSERT: ACT_S08_7 沒給 --red-evidence 也能通過｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_7_regression_other_rules_apply｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_red_binding.RedBindingTests::test_ACT_S08_7_regression_skips_red_evidence｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_7_regression_other_rules_apply｜bdd-acceptance/tools/tests/test_red_binding.py:199｜通過｜資料模式：來源未確認
    - 測試 test_red_binding.RedBindingTests::test_ACT_S08_7_regression_skips_red_evidence｜bdd-acceptance/tools/tests/test_red_binding.py:190｜通過｜資料模式：來源未確認
- ACT_S09_1｜通過｜預期：不因此失敗；例外與剩餘風險列在報告的例外區｜關鍵斷言：bdd-acceptance/tools/tests/test_exceptions.py:37 # AC-ASSERT: ACT_S09_1 延後驗證例外的案例測試未執行、也沒有紅燈證據時不因此失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_exceptions.ExceptionTests::test_ACT_S09_1_deferred_case_without_test_or_red｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_exceptions.ExceptionTests::test_ACT_S09_1_deferred_case_without_test_or_red｜bdd-acceptance/tools/tests/test_exceptions.py:33｜通過｜資料模式：來源未確認
- ACT_S09_2｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_exceptions.py:46 # AC-ASSERT: ACT_S09_2 例外案例的測試實際執行並且失敗時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_exceptions.ExceptionTests::test_ACT_S09_2_exception_case_test_fails｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_exceptions.ExceptionTests::test_ACT_S09_2_exception_case_test_fails｜bdd-acceptance/tools/tests/test_exceptions.py:43｜通過｜資料模式：來源未確認
- ACT_S09_3｜通過｜預期：失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_exceptions.py:54 # AC-ASSERT: ACT_S09_3 新版核准紀錄撤銷例外後，該案例沒有紅燈證據時失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_exceptions.ExceptionTests::test_ACT_S09_3_exception_revoked_in_new_version｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_exceptions.ExceptionTests::test_ACT_S09_3_exception_revoked_in_new_version｜bdd-acceptance/tools/tests/test_exceptions.py:50｜通過｜資料模式：來源未確認
- ACT_S09_4｜通過｜預期：不影響結束碼，列在例外區｜關鍵斷言：bdd-acceptance/tools/tests/test_exceptions.py:62 # AC-ASSERT: ACT_S09_4 例外案例被 skip 時不影響結束碼｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_exceptions.ExceptionTests::test_ACT_S09_4_exception_case_skipped｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_exceptions.ExceptionTests::test_ACT_S09_4_exception_case_skipped｜bdd-acceptance/tools/tests/test_exceptions.py:59｜通過｜資料模式：來源未確認
- ACT_S10_1｜通過｜預期：逐案例證據表列出測試原始檔與行號、`AC-ASSERT` 所在行的內容、紅燈報告路徑與 commit｜關鍵斷言：bdd-acceptance/tools/tests/test_report.py:39 # AC-ASSERT: ACT_S10_1 證據表列出測試原始檔與 AC-ASSERT 所在的行號（<原始檔>:<行號>）｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_report.ReportTests::test_ACT_S10_1_evidence_table_with_ac_assert｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_report.ReportTests::test_ACT_S10_1_evidence_table_with_ac_assert｜bdd-acceptance/tools/tests/test_report.py:28｜通過｜資料模式：來源未確認
- ACT_S10_2｜通過｜預期：該案例標「缺少關鍵斷言標記」；不因此失敗｜關鍵斷言：bdd-acceptance/tools/tests/test_report.py:54 # AC-ASSERT: ACT_S10_2 沒有 AC-ASSERT 註解的案例不因此失敗｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_report.ReportTests::test_ACT_S10_2_no_ac_assert_marker｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_report.ReportTests::test_ACT_S10_2_no_ac_assert_marker｜bdd-acceptance/tools/tests/test_report.py:47｜通過｜資料模式：來源未確認
- ACT_S10_3｜通過｜預期：報告寫入該路徑，內容與 stdout 相同；報告結尾固定說明腳本能保證與不能保證的範圍｜關鍵斷言：bdd-acceptance/tools/tests/test_report.py:69 # AC-ASSERT: ACT_S10_3 指定 --report 時報告寫入該路徑且內容與 stdout 相同｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_report.ReportTests::test_ACT_S10_3_non_utf8_console｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 紅燈失敗訊息：test_report.ReportTests::test_ACT_S10_3_report_file_equals_stdout｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_report.ReportTests::test_ACT_S10_3_non_utf8_console｜bdd-acceptance/tools/tests/test_report.py:74｜通過｜資料模式：來源未確認
    - 測試 test_report.ReportTests::test_ACT_S10_3_report_file_equals_stdout｜bdd-acceptance/tools/tests/test_report.py:62｜通過｜資料模式：來源未確認
- ACT_S11_1｜通過｜預期：測試識別正確，通過、失敗、skip 正確辨識｜關鍵斷言：bdd-acceptance/tools/tests/test_formats.py:54 # AC-ASSERT: ACT_S11_1 pytest 樣本中通過、失敗、skip 的測試分別辨識為通過、失敗、skip｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_formats.FormatTests::test_ACT_S11_1_pytest_sample｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_formats.FormatTests::test_ACT_S11_1_pytest_sample｜bdd-acceptance/tools/tests/test_formats.py:53｜通過｜資料模式：來源未確認
- ACT_S11_2｜通過｜預期：同上｜關鍵斷言：bdd-acceptance/tools/tests/test_formats.py:58 # AC-ASSERT: ACT_S11_2 phpunit（巢狀 testsuite） 樣本中通過、失敗、skip 的測試分別辨識為通過、失敗、skip｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_formats.FormatTests::test_ACT_S11_2_phpunit_sample_nested_testsuite｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_formats.FormatTests::test_ACT_S11_2_phpunit_sample_nested_testsuite｜bdd-acceptance/tools/tests/test_formats.py:57｜通過｜資料模式：來源未確認
- ACT_S11_3｜通過｜預期：同上｜關鍵斷言：bdd-acceptance/tools/tests/test_formats.py:62 # AC-ASSERT: ACT_S11_3 jest 樣本中通過、失敗、skip 的測試分別辨識為通過、失敗、skip｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_formats.FormatTests::test_ACT_S11_3_jest_sample｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_formats.FormatTests::test_ACT_S11_3_jest_sample｜bdd-acceptance/tools/tests/test_formats.py:61｜通過｜資料模式：來源未確認
- ACT_S11_4｜通過｜預期：同上｜關鍵斷言：bdd-acceptance/tools/tests/test_formats.py:66 # AC-ASSERT: ACT_S11_4 go 樣本中通過、失敗、skip 的測試分別辨識為通過、失敗、skip｜紅燈證據：/Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md｜紅燈 commit 0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f｜規格雜湊 c2811c62924026e09c3cd41985d7fc84a034574c｜規格資料計畫：fake｜實際資料模式：來源未確認
    - 紅燈失敗訊息：test_formats.FormatTests::test_ACT_S11_4_go_sample｜AssertionError｜被測腳本不存在：/Users/eason/playground/workflow-bdd-replay/bdd-acceptance/tools/ac_trace.py
    - 測試 test_formats.FormatTests::test_ACT_S11_4_go_sample｜bdd-acceptance/tools/tests/test_formats.py:65｜通過｜資料模式：來源未確認

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
