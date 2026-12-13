# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_workflow_l0_gates_*_bdd.py' tests
- 開始：2026-12-13T16:55:00.670+08:00
- 結束：2026-12-13T16:55:06.508+08:00
- 測試指令結束碼：1
- HEAD：6e2482cd70f5545f7cd934c0c7c41f36458983b9
- 規格：docs/acceptance/workflow-l0-gates.md
- 規格雜湊：bcbbca38bc2e07b3ee950cfcdc82f25269daa659
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-l0-p2/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：cb363996996c8a993afa8bf1025639b77e72ed8e
- ac_trace.py 所在 commit：6e2482cd70f5545f7cd934c0c7c41f36458983b9
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-l0-p2/.scratch/ac-runs/26737ee1

## 紅燈結果

- WFL0_S03_1｜test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_1_route_plan_milestone_count_and_dag_parallel_tracks｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
- WFL0_S03_2｜test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_2_single_non_skip_milestone_routes_to_final_and_blocks_milestone_mode｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
- WFL0_S03_3｜test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_3_escalation_ladder_fast_default_high_and_round3_flag｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
- WFL0_S04_1｜test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_1_succession_four_thresholds_and_handover_skeleton｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
- WFL0_S04_2｜test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_2_confirm_gate_and_invoke_auditor_enforce_3c_four_conditions｜failure｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
- WFL0_S04_3｜test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_3_invoke_auditor_compat_without_enforce_and_invalid_round_rejected｜failure｜AssertionError｜0 != 1 : confirm-round-2 expected exit 1, got 0:

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "6e2482cd70f5545f7cd934c0c7c41f36458983b9", "spec_path": "docs/acceptance/workflow-l0-gates.md", "spec_hash": "bcbbca38bc2e07b3ee950cfcdc82f25269daa659", "approval_version": "v1", "cases": {"WFL0_S03_1": [{"test": "test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_1_route_plan_milestone_count_and_dag_parallel_tracks", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py"}], "WFL0_S03_2": [{"test": "test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_2_single_non_skip_milestone_routes_to_final_and_blocks_milestone_mode", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py"}], "WFL0_S03_3": [{"test": "test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_3_escalation_ladder_fast_default_high_and_round3_flag", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py"}], "WFL0_S04_1": [{"test": "test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_1_succession_four_thresholds_and_handover_skeleton", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py"}], "WFL0_S04_2": [{"test": "test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_2_confirm_gate_and_invoke_auditor_enforce_3c_four_conditions", "result": "failure", "type": "AssertionError", "message": "False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py"}], "WFL0_S04_3": [{"test": "test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_3_invoke_auditor_compat_without_enforce_and_invalid_round_rejected", "result": "failure", "type": "AssertionError", "message": "0 != 1 : confirm-round-2 expected exit 1, got 0:"}]}, "tool": {"path": "/Users/eason/playground/workflow-l0-p2/bdd-acceptance/tools/ac_trace.py", "commit": "6e2482cd70f5545f7cd934c0c7c41f36458983b9", "hash": "cb363996996c8a993afa8bf1025639b77e72ed8e", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
