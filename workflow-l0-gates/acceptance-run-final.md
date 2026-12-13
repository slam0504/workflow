# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 17 個（規格共 17 個案例，核准例外 0 個）：通過 17 個、未通過 0 個
- 指令：python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_workflow_l0_gates_*_bdd.py' tests
- 開始：2026-12-13T19:00:20.797+08:00
- 結束：2026-12-13T19:00:38.331+08:00
- 測試指令結束碼：0
- HEAD：f7aeb31e6a320a6bc18ff2a2d48aa3784d4903d1
- 規格：docs/acceptance/workflow-l0-gates.md
- 規格雜湊：bcbbca38bc2e07b3ee950cfcdc82f25269daa659
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-l0-integ/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：cb363996996c8a993afa8bf1025639b77e72ed8e
- ac_trace.py 所在 commit：f7aeb31e6a320a6bc18ff2a2d48aa3784d4903d1
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-l0-integ/.scratch/ac-runs/6f7dbd0f

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc 不是 HEAD 的祖先；經 squash commit d3066c4f6fc1bfbd81784c57bc7d4cb663e82a26（Phase workflow-l0-gates-p1、Reviewed-SHA 56c0ac3f85aea251b7a039640dab4eadf0d29bb6）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9 不是 HEAD 的祖先；經 squash commit 6bde0ff52a8110d753b8cb4c2d39726e2326518b（Phase workflow-l0-gates-p2、Reviewed-SHA c1948c3d31845f872c8ecd1b02a999f2de538f20）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 19f668489eb05181901f4fa522481d2e0ec5a619 不是 HEAD 的祖先；經 squash commit f7aeb31e6a320a6bc18ff2a2d48aa3784d4903d1（Phase workflow-l0-gates-p3、Reviewed-SHA c4674a052bebd4f564d7c0ff58b906e29fbbc66f）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同

### 以 fake 通過

- WFL0_S01_1｜通過｜預期：`--red --phase` 回傳 exit 0，完整 `--run` 無需任何核准例外即可跨 squash 追溯通過（exit 0、`結論：通過`）｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:253 # AC-ASSERT: WFL0_S01_1 --red --phase demo-p1 應回傳 exit 0 且產出通過之紅燈證據｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_1_red_phase_trailer_and_cross_squash_trace_zero_exceptions｜AssertionError｜2 != 0 : --red --phase failed:
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_1_red_phase_trailer_and_cross_squash_trace_zero_exceptions｜tests/test_workflow_l0_gates_p1_bdd.py:204｜通過｜資料模式：fake
- WFL0_S01_2｜通過｜預期：帶 `--phase` 且缺漏或不符時阻斷（exit 1）並提示正確 trailer；不帶 `--phase` 維持 exit 0 相容且於報告印出未含 `Phase` trailer 之提醒｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:349 # AC-ASSERT: WFL0_S01_2 帶 --phase 但 HEAD 缺 Phase trailer 時應阻斷（exit 1）並提示正確 trailer｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_2_red_phase_mismatch_blocks_and_omitted_phase_compat_warns｜AssertionError｜2 != 1 : expected exit 1 on missing Phase:
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_2_red_phase_mismatch_blocks_and_omitted_phase_compat_warns｜tests/test_workflow_l0_gates_p1_bdd.py:313｜通過｜資料模式：fake
- WFL0_S01_3｜通過｜預期：文件明確載明規範，兩項品質守門皆回傳 exit 0（無超過 36,000 bytes 上限、無代理名稱違規）｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:422 # AC-ASSERT: WFL0_S01_3 bdd-acceptance/skill/SKILL.md 第 3 與第 9 節須明確載明 Phase: trailer 與 --phase 檢核用法｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_3_bdd_skill_documents_phase_trailer_and_passes_qa_gates｜AssertionError｜'Phase:' not found in '## 3. 流程六步\n\n1. **撰寫驗收規格**：依 `../templates/acceptance-spec.md` 寫定 `docs/acceptance/<topic>.md`（專案已有慣例時沿用），含情境（Gherkin）、案例與預期結果、八項案例展開檢查清…
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S01_3_bdd_skill_documents_phase_trailer_and_passes_qa_gates｜tests/test_workflow_l0_gates_p1_bdd.py:408｜通過｜資料模式：fake
- WFL0_S02_1｜通過｜預期：四種合規模式皆回傳 exit 0 並輸出通過摘要｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:584 # AC-ASSERT: WFL0_S02_1 verify-trailers.sh 四種合規模式皆回傳 exit 0 並輸出通過摘要｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_1_verify_trailers_accepts_valid_squash_skip_report_and_red_commit｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p1/git-branch-workflow/skill/scripts/verify-trailers.sh
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_1_verify_trailers_accepts_valid_squash_skip_report_and_red_commit｜tests/test_workflow_l0_gates_p1_bdd.py:443｜通過｜資料模式：fake
- WFL0_S02_2｜通過｜預期：內容違規全數回傳 exit 1 並指出明確違規項；參數錯誤或檔案不存在回傳 exit 2｜關鍵斷言：tests/test_workflow_l0_gates_p1_bdd.py:776 # AC-ASSERT: WFL0_S02_2 內容違規全數回傳 exit 1 並指出明確違規項｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p1.md｜紅燈 commit 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_2_verify_trailers_rejects_broken_trailers_mismatch_and_bad_args｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p1/git-branch-workflow/skill/scripts/verify-trailers.sh
    - 測試 test_workflow_l0_gates_p1_bdd.WorkflowL0GatesP1BddTests::test_WFL0_S02_2_verify_trailers_rejects_broken_trailers_mismatch_and_bad_args｜tests/test_workflow_l0_gates_p1_bdd.py:599｜通過｜資料模式：fake
- WFL0_S03_1｜通過｜預期：2 個線性回傳 `sentinel_inline`；2 個平行或 3 個以上回傳 `orchestrator`（`default`）；5 個里程碑或 `--high-coupling` 回傳 `orchestrator_tier: "high"`｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:299 # AC-ASSERT: WFL0_S03_1 2 個線性回傳 sentinel_inline；2 個平行或 3 個以上回傳 orchestrator（default）；5 個或 --high-coupling 回傳 high｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_1_route_plan_milestone_count_and_dag_parallel_tracks｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_1_route_plan_milestone_count_and_dag_parallel_tracks｜tests/test_workflow_l0_gates_p2_bdd.py:222｜通過｜資料模式：fake
- WFL0_S03_2｜通過｜預期：僅剩 1 個非 skip 時 `audit-route` 回傳 `audit_mode: "final"` 且 `invoke-auditor.sh --mode milestone --progress` 阻斷提示改走 `--mode final`；大於 1 個時回傳 `milestone` 並放行｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:423 # AC-ASSERT: WFL0_S03_2 僅剩 1 個非 skip 時 audit-route 回傳 final 且 invoke-auditor.sh --mode milestone --progress 阻斷提示改走 --mode final；大於 1 個時回傳 milestone 並放行｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_2_single_non_skip_milestone_routes_to_final_and_blocks_milestone_mode｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_2_single_non_skip_milestone_routes_to_final_and_blocks_milestone_mode｜tests/test_workflow_l0_gates_p2_bdd.py:333｜通過｜資料模式：fake
- WFL0_S03_3｜通過｜預期：`round=1` 維持 `fast`；`round=2` 依 `fast -> default -> high` 升級；`high` 不再升且 `round >= 3` 標記 `confirm_round_eligible_round: true`｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:469 # AC-ASSERT: WFL0_S03_3 round=1 維持 fast；round=2 依 fast -> default -> high 升級；high 不再升且 round >= 3 標記 confirm_round_eligible_round: true｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_3_escalation_ladder_fast_default_high_and_round3_flag｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_3_escalation_ladder_fast_default_high_and_round3_flag｜tests/test_workflow_l0_gates_p2_bdd.py:450｜通過｜資料模式：fake
- WFL0_S04_1｜通過｜預期：未達標回傳 `should_handover: false`；四項各自觸發皆回傳 `should_handover: true` 與精確原因清單，且 `--skeleton` 產出含 `handover.md` 必填章節之骨架｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:596 # AC-ASSERT: WFL0_S04_1 未達標回傳 should_handover: false；四項各自觸發皆回傳 should_handover: true 與精確原因清單，且 --skeleton 產出合法 handover.md 骨架｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_1_succession_four_thresholds_and_handover_skeleton｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_1_succession_four_thresholds_and_handover_skeleton｜tests/test_workflow_l0_gates_p2_bdd.py:489｜通過｜資料模式：fake
- WFL0_S04_2｜通過｜預期：四項齊全於 `--dry-run` 回傳 exit 0；缺少 `--user-authorized`、`review-pack` 含硬阻塞、前輪含第一層硬阻塞、`round != 3` 或 `--confirm-scope` 無效時皆阻斷回傳非 0｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:841 # AC-ASSERT: WFL0_S04_2 confirm-gate 四項資格全齊回傳 exit 0；任一缺失或違規回傳 exit 1 並列出 failed_checks｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_2_confirm_gate_and_invoke_auditor_enforce_3c_four_conditions｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_2_confirm_gate_and_invoke_auditor_enforce_3c_four_conditions｜tests/test_workflow_l0_gates_p2_bdd.py:644｜通過｜資料模式：fake
- WFL0_S04_3｜通過｜預期：`--round 3` 維持與既有 `test-entries.sh` 相容回傳 exit 0；`--round 2` 配 `--confirm-round` 或非正整數輪次一律攔截回傳 exit 1｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:966 # AC-ASSERT: WFL0_S04_3 不帶 --enforce-3c-gate 且 --round 3 維持與既有 test-entries.sh 相容回傳 exit 0｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_3_invoke_auditor_compat_without_enforce_and_invalid_round_rejected｜AssertionError｜0 != 1 : confirm-round-2 expected exit 1, got 0:
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_3_invoke_auditor_compat_without_enforce_and_invalid_round_rejected｜tests/test_workflow_l0_gates_p2_bdd.py:922｜通過｜資料模式：fake
- WFL0_S05_1｜通過｜預期：兩者皆回傳 exit 0，維持完全相容｜關鍵斷言：tests/test_workflow_l0_gates_p3_bdd.py:306 # AC-ASSERT: WFL0_S05_1 工作樹僅變更與新增白名單文件檔且自報清單完全吻合時，帶 --workdir 應回傳 exit 0｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p3.md｜紅燈 commit 19f668489eb05181901f4fa522481d2e0ec5a619｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S05_1_check_artifacts_skip_workdir_matches_real_git_changes_and_compat｜AssertionError｜1 != 0 : skip --workdir failed:
    - 測試 test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S05_1_check_artifacts_skip_workdir_matches_real_git_changes_and_compat｜tests/test_workflow_l0_gates_p3_bdd.py:256｜通過｜資料模式：fake
- WFL0_S05_2｜通過｜預期：回傳 exit 1，stderr 明確列出漏報、多報或非白名單真實路徑｜關鍵斷言：tests/test_workflow_l0_gates_p3_bdd.py:383 # AC-ASSERT: WFL0_S05_2 工作樹實際修改 .py 卻漏報於 skip 清單時應回傳 exit 1 並於 stderr 列出 src/app.py｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p3.md｜紅燈 commit 19f668489eb05181901f4fa522481d2e0ec5a619｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S05_2_check_artifacts_skip_workdir_blocks_unreported_code_and_drift｜AssertionError｜'src/app.py' not found in 'Usage: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/check-artifacts.sh <request|milestones|handover|audit|r…
    - 測試 test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S05_2_check_artifacts_skip_workdir_blocks_unreported_code_and_drift｜tests/test_workflow_l0_gates_p3_bdd.py:347｜通過｜資料模式：fake
- WFL0_S06_1｜通過｜預期：回傳 exit 0、合法 JSON 且 `ok: true`、`finding_count: 0`｜關鍵斷言：tests/test_workflow_l0_gates_p3_bdd.py:495 # AC-ASSERT: WFL0_S06_1 合規審計報告通過 verify-refs 應回傳 exit 0、ok: true 且 finding_count: 0｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p3.md｜紅燈 commit 19f668489eb05181901f4fa522481d2e0ec5a619｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_1_verify_refs_accepts_valid_anchors_window_symbols_and_cmd_evidence｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py
    - 測試 test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_1_verify_refs_accepts_valid_anchors_window_symbols_and_cmd_evidence｜tests/test_workflow_l0_gates_p3_bdd.py:427｜通過｜資料模式：fake
- WFL0_S06_2｜通過｜預期：回傳 exit 1、合法 JSON 且逐項列出對應規則 ID（`REF_PATH_MISSING`／`REF_PATH_ESCAPE`／`REF_LINE_OUT_OF_RANGE`／`REF_SYMBOL_NOT_IN_WINDOW`／`REF_BLOCKER_NO_EVIDENCE`）｜關鍵斷言：tests/test_workflow_l0_gates_p3_bdd.py:561 # AC-ASSERT: WFL0_S06_2 五類引用違規應全數被攔截回傳 exit 1 並列出對應 rule_id｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p3.md｜紅燈 commit 19f668489eb05181901f4fa522481d2e0ec5a619｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_2_verify_refs_blocks_missing_escape_oob_symbol_and_no_evidence｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py
    - 測試 test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_2_verify_refs_blocks_missing_escape_oob_symbol_and_no_evidence｜tests/test_workflow_l0_gates_p3_bdd.py:507｜通過｜資料模式：fake
- WFL0_S06_3｜通過｜預期：合規回傳 exit 0；四類違規各自回傳 exit 1 並列出對應規則 ID（`AC_REF_UNREGISTERED`／`RAG_SOURCE_HASH_MISMATCH`／`RAG_DRAFT_CLASS_C_BLOCK`／`READONLY_WRITEBACK_FORBIDDEN`）｜關鍵斷言：tests/test_workflow_l0_gates_p3_bdd.py:660 # AC-ASSERT: WFL0_S06_3 合規 [ac:...]、核准裁示與唯讀指令應通過 audit-preflight 回傳 exit 0｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p3.md｜紅燈 commit 19f668489eb05181901f4fa522481d2e0ec5a619｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_3_audit_preflight_checks_ac_refs_hash_mismatch_draft_and_writeback｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py
    - 測試 test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_3_audit_preflight_checks_ac_refs_hash_mismatch_draft_and_writeback｜tests/test_workflow_l0_gates_p3_bdd.py:585｜通過｜資料模式：fake
- WFL0_S06_4｜通過｜預期：全數符合 `exit 0/1/2` 契約、無未捕捉 traceback、目標 repo 零異動，且跨工作目錄可執行｜關鍵斷言：tests/test_workflow_l0_gates_p3_bdd.py:1081 # AC-ASSERT: WFL0_S06_4 各 L0 CLI 跨目錄執行應符合 exit 0/1/2 契約且無未捕捉 traceback｜紅燈證據：/Users/eason/playground/workflow-records/workflow-l0-gates/red-p3.md｜紅燈 commit 19f668489eb05181901f4fa522481d2e0ec5a619｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_4_e2e_all_l0_clis_exit_codes_cross_cwd_and_readonly_zero_diff｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py
    - 測試 test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_4_e2e_all_l0_clis_exit_codes_cross_cwd_and_readonly_zero_diff｜tests/test_workflow_l0_gates_p3_bdd.py:801｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
