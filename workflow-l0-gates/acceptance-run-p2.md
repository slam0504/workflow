# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（6 個）：WFL0_S03_1、WFL0_S03_2、WFL0_S03_3、WFL0_S04_1、WFL0_S04_2、WFL0_S04_3
- 必驗案例 6 個（指定共 6 個案例，核准例外 0 個；規格共 17 個案例）：通過 6 個、未通過 0 個
- 指令：python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_workflow_l0_gates_*_bdd.py' tests
- 開始：2026-12-13T16:58:42.103+08:00
- 結束：2026-12-13T16:58:51.272+08:00
- 測試指令結束碼：0
- HEAD：ab166ce6ce804b07e2d885bc3d87ac38bd8d6476
- 規格：docs/acceptance/workflow-l0-gates.md
- 規格雜湊：bcbbca38bc2e07b3ee950cfcdc82f25269daa659
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-l0-p2/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：cb363996996c8a993afa8bf1025639b77e72ed8e
- ac_trace.py 所在 commit：ab166ce6ce804b07e2d885bc3d87ac38bd8d6476
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-l0-p2/.scratch/ac-runs/2c4d9fe5

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_workflow_l0_gates_p2_bdd.py | 206 +++++++++++++++++++++++++++++++++
     1 file changed, 206 insertions(+)

### 以 fake 通過

- WFL0_S03_1｜通過｜預期：2 個線性回傳 `sentinel_inline`；2 個平行或 3 個以上回傳 `orchestrator`（`default`）；5 個里程碑或 `--high-coupling` 回傳 `orchestrator_tier: "high"`｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:299 # AC-ASSERT: WFL0_S03_1 2 個線性回傳 sentinel_inline；2 個平行或 3 個以上回傳 orchestrator（default）；5 個或 --high-coupling 回傳 high｜紅燈證據：../workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_1_route_plan_milestone_count_and_dag_parallel_tracks｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_1_route_plan_milestone_count_and_dag_parallel_tracks｜tests/test_workflow_l0_gates_p2_bdd.py:222｜通過｜資料模式：fake
- WFL0_S03_2｜通過｜預期：僅剩 1 個非 skip 時 `audit-route` 回傳 `audit_mode: "final"` 且 `invoke-auditor.sh --mode milestone --progress` 阻斷提示改走 `--mode final`；大於 1 個時回傳 `milestone` 並放行｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:423 # AC-ASSERT: WFL0_S03_2 僅剩 1 個非 skip 時 audit-route 回傳 final 且 invoke-auditor.sh --mode milestone --progress 阻斷提示改走 --mode final；大於 1 個時回傳 milestone 並放行｜紅燈證據：../workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_2_single_non_skip_milestone_routes_to_final_and_blocks_milestone_mode｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_2_single_non_skip_milestone_routes_to_final_and_blocks_milestone_mode｜tests/test_workflow_l0_gates_p2_bdd.py:333｜通過｜資料模式：fake
- WFL0_S03_3｜通過｜預期：`round=1` 維持 `fast`；`round=2` 依 `fast -> default -> high` 升級；`high` 不再升且 `round >= 3` 標記 `confirm_round_eligible_round: true`｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:469 # AC-ASSERT: WFL0_S03_3 round=1 維持 fast；round=2 依 fast -> default -> high 升級；high 不再升且 round >= 3 標記 confirm_round_eligible_round: true｜紅燈證據：../workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_3_escalation_ladder_fast_default_high_and_round3_flag｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S03_3_escalation_ladder_fast_default_high_and_round3_flag｜tests/test_workflow_l0_gates_p2_bdd.py:450｜通過｜資料模式：fake
- WFL0_S04_1｜通過｜預期：未達標回傳 `should_handover: false`；四項各自觸發皆回傳 `should_handover: true` 與精確原因清單，且 `--skeleton` 產出含 `handover.md` 必填章節之骨架｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:596 # AC-ASSERT: WFL0_S04_1 未達標回傳 should_handover: false；四項各自觸發皆回傳 should_handover: true 與精確原因清單，且 --skeleton 產出合法 handover.md 骨架｜紅燈證據：../workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_1_succession_four_thresholds_and_handover_skeleton｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_1_succession_four_thresholds_and_handover_skeleton｜tests/test_workflow_l0_gates_p2_bdd.py:489｜通過｜資料模式：fake
- WFL0_S04_2｜通過｜預期：四項齊全於 `--dry-run` 回傳 exit 0；缺少 `--user-authorized`、`review-pack` 含硬阻塞、前輪含第一層硬阻塞、`round != 3` 或 `--confirm-scope` 無效時皆阻斷回傳非 0｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:841 # AC-ASSERT: WFL0_S04_2 confirm-gate 四項資格全齊回傳 exit 0；任一缺失或違規回傳 exit 1 並列出 failed_checks｜紅燈證據：../workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_2_confirm_gate_and_invoke_auditor_enforce_3c_four_conditions｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-l0-p2/teamwork-workflow/skill/scripts/l0-state-gate.py
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_2_confirm_gate_and_invoke_auditor_enforce_3c_four_conditions｜tests/test_workflow_l0_gates_p2_bdd.py:644｜通過｜資料模式：fake
- WFL0_S04_3｜通過｜預期：`--round 3` 維持與既有 `test-entries.sh` 相容回傳 exit 0；`--round 2` 配 `--confirm-round` 或非正整數輪次一律攔截回傳 exit 1｜關鍵斷言：tests/test_workflow_l0_gates_p2_bdd.py:966 # AC-ASSERT: WFL0_S04_3 不帶 --enforce-3c-gate 且 --round 3 維持與既有 test-entries.sh 相容回傳 exit 0｜紅燈證據：../workflow-records/workflow-l0-gates/red-p2.md｜紅燈 commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9｜規格雜湊 bcbbca38bc2e07b3ee950cfcdc82f25269daa659｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_3_invoke_auditor_compat_without_enforce_and_invalid_round_rejected｜AssertionError｜0 != 1 : confirm-round-2 expected exit 1, got 0:
    - 測試 test_workflow_l0_gates_p2_bdd.WorkflowL0GatesP2BddTests::test_WFL0_S04_3_invoke_auditor_compat_without_enforce_and_invalid_round_rejected｜tests/test_workflow_l0_gates_p2_bdd.py:922｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
