# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_workflow_l0_gates_*_bdd.py' tests
- 開始：2026-12-13T17:24:15.185+08:00
- 結束：2026-12-13T17:24:24.971+08:00
- 測試指令結束碼：1
- HEAD：19f668489eb05181901f4fa522481d2e0ec5a619
- 規格：docs/acceptance/workflow-l0-gates.md
- 規格雜湊：bcbbca38bc2e07b3ee950cfcdc82f25269daa659
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-l0-p3/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：cb363996996c8a993afa8bf1025639b77e72ed8e
- ac_trace.py 所在 commit：19f668489eb05181901f4fa522481d2e0ec5a619
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-l0-p3/.scratch/ac-runs/c26ea8be

## 紅燈結果

- WFL0_S05_1｜test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S05_1_check_artifacts_skip_workdir_matches_real_git_changes_and_compat｜failure｜AssertionError｜1 != 0 : skip --workdir failed:
- WFL0_S05_2｜test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S05_2_check_artifacts_skip_workdir_blocks_unreported_code_and_drift｜failure｜AssertionError｜'src/app.py' not found in 'Usage: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/check-artifacts.sh <request|milestones|handover|audit|review-pack|skip|research-synthesis> <file-path>\n'
- WFL0_S06_1｜test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_1_verify_refs_accepts_valid_anchors_window_symbols_and_cmd_evidence｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py
- WFL0_S06_2｜test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_2_verify_refs_blocks_missing_escape_oob_symbol_and_no_evidence｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py
- WFL0_S06_3｜test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_3_audit_preflight_checks_ac_refs_hash_mismatch_draft_and_writeback｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py
- WFL0_S06_4｜test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_4_e2e_all_l0_clis_exit_codes_cross_cwd_and_readonly_zero_diff｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "19f668489eb05181901f4fa522481d2e0ec5a619", "spec_path": "docs/acceptance/workflow-l0-gates.md", "spec_hash": "bcbbca38bc2e07b3ee950cfcdc82f25269daa659", "approval_version": "v1", "cases": {"WFL0_S05_1": [{"test": "test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S05_1_check_artifacts_skip_workdir_matches_real_git_changes_and_compat", "result": "failure", "type": "AssertionError", "message": "1 != 0 : skip --workdir failed:"}], "WFL0_S05_2": [{"test": "test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S05_2_check_artifacts_skip_workdir_blocks_unreported_code_and_drift", "result": "failure", "type": "AssertionError", "message": "'src/app.py' not found in 'Usage: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/check-artifacts.sh <request|milestones|handover|audit|review-pack|skip|research-synthesis> <file-path>\\n'"}], "WFL0_S06_1": [{"test": "test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_1_verify_refs_accepts_valid_anchors_window_symbols_and_cmd_evidence", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py"}], "WFL0_S06_2": [{"test": "test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_2_verify_refs_blocks_missing_escape_oob_symbol_and_no_evidence", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py"}], "WFL0_S06_3": [{"test": "test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_3_audit_preflight_checks_ac_refs_hash_mismatch_draft_and_writeback", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py"}], "WFL0_S06_4": [{"test": "test_workflow_l0_gates_p3_bdd.WorkflowL0GatesP3BddTests::test_WFL0_S06_4_e2e_all_l0_clis_exit_codes_cross_cwd_and_readonly_zero_diff", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py"}]}, "tool": {"path": "/Users/eason/playground/workflow-l0-p3/bdd-acceptance/tools/ac_trace.py", "commit": "19f668489eb05181901f4fa522481d2e0ec5a619", "hash": "cb363996996c8a993afa8bf1025639b77e72ed8e", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
