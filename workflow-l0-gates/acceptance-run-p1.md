# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（5 個）：WFL0_S01_1、WFL0_S01_2、WFL0_S01_3、WFL0_S02_1、WFL0_S02_2
- 必驗案例 5 個（指定共 5 個案例，核准例外 0 個；規格共 17 個案例）：通過 5 個、未通過 0 個
- 指令：python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_workflow_l0_gates_*_bdd.py' tests
- 開始：2026-12-13T16:20:16.375+08:00
- 結束：2026-12-13T16:20:21.629+08:00
- 測試指令結束碼：0
- HEAD：56c0ac3f85aea251b7a039640dab4eadf0d29bb6
- 規格：docs/acceptance/workflow-l0-gates.md
- 規格雜湊：bcbbca38bc2e07b3ee950cfcdc82f25269daa659
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-l0-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：cb363996996c8a993afa8bf1025639b77e72ed8e
- ac_trace.py 所在 commit：56c0ac3f85aea251b7a039640dab4eadf0d29bb6
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-l0-p1/.scratch/ac-runs/dfb18496

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_workflow_l0_gates_p1_bdd.py | 147 +++++++++++++++++++++++++++++++++
     1 file changed, 147 insertions(+)

### 以 fake 通過

- WFL0_S01_1｜通過｜預期：`--red --phase` 回傳 exit 0，完整 `--run` 無需任何核准例外即可跨 squash 追溯通過（exit 0、`結論：通過`）｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:253 # AC-ASSERT: WFL0_S01_1 --red --phase demo-p1 應回傳 exit 0 且產出通過之紅燈證據｜紅燈證據：../workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_1_red_phase_trailer_and_cross_squash_trace_zero_exceptions｜AssertionError｜2 != 0 : --red --phase failed:
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_1_red_phase_trailer_and_cross_squash_trace_zero_exceptions｜tests/test_workflow_l0_gates_p1_bdd.py:204｜通過｜資料模式：fake
- WFL0_S01_2｜通過｜預期：帶 `--phase` 且缺漏或不符時阻斷（exit 1）並提示正確 trailer；不帶 `--phase` 維持 exit 0 相容且於報告印出未含 `Phase` trailer 之提醒｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:349 # AC-ASSERT: WFL0_S01_2 帶 --phase 但 HEAD 缺 Phase trailer 時應阻斷（exit 1）並提示正確 trailer｜紅燈證據：../workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_2_red_phase_mismatch_blocks_and_omitted_phase_compat_warns｜AssertionError｜2 != 1 : expected exit 1 on missing Phase:
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_2_red_phase_mismatch_blocks_and_omitted_phase_compat_warns｜tests/test_workflow_l0_gates_p1_bdd.py:313｜通過｜資料模式：fake
- WFL0_S01_3｜通過｜預期：文件明確載明規範，兩項品質守門皆回傳 exit 0（無超過 36,000 bytes 上限、無代理名稱違規）｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:422 # AC-ASSERT: WFL0_S01_3 bdd-acceptance/skill/SKILL.md 第 3 與第 9 節須明確載明 Phase: trailer 與 --phase 檢核用法｜紅燈證據：../workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_3_bdd_skill_documents_phase_trailer_and_passes_qa_gates｜AssertionError｜'Phase:' not found in '## 3. 流程六步\n\n1. **撰寫驗收規格**：依 `../templates/acceptance-spec.md` 寫定 `docs/acceptance/<topic>.md`（專案已有慣例時沿用），含情境（Gherkin）、案例與預期結果、八項案例展開檢查清…
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_3_bdd_skill_documents_phase_trailer_and_passes_qa_gates｜tests/test_workflow_l0_gates_p1_bdd.py:408｜通過｜資料模式：fake
- WFL0_S02_1｜通過｜預期：四種合規模式皆回傳 exit 0 並輸出通過摘要｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:584 # AC-ASSERT: WFL0_S02_1 verify-trailers.sh 四種合規模式皆回傳 exit 0 並輸出通過摘要｜紅燈證據：../workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_1_verify_trailers_accepts_valid_squash_skip_report_and_red_commit｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p1/git-branch-workflow/skill/scripts/verify-trailers.sh
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_1_verify_trailers_accepts_valid_squash_skip_report_and_red_commit｜tests/test_workflow_l0_gates_p1_bdd.py:443｜通過｜資料模式：fake
- WFL0_S02_2｜通過｜預期：內容違規全數回傳 exit 1 並指出明確違規項；參數錯誤或檔案不存在回傳 exit 2｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:776 # AC-ASSERT: WFL0_S02_2 內容違規全數回傳 exit 1 並指出明確違規項｜紅燈證據：../workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_2_verify_trailers_rejects_broken_trailers_mismatch_and_bad_args｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p1/git-branch-workflow/skill/scripts/verify-trailers.sh
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_2_verify_trailers_rejects_broken_trailers_mismatch_and_bad_args｜tests/test_workflow_l0_gates_p1_bdd.py:599｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
