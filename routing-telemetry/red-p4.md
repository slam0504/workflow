# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p4_bdd.py' tests
- 開始：2026-12-30T13:42:43.663+08:00
- 結束：2026-12-30T13:42:44.344+08:00
- 測試指令結束碼：1
- HEAD：2cefe76fa60775bed4edb39165382f043ceced78
- 規格：docs/acceptance/routing-telemetry.md
- 規格雜湊：cf73e82bd600398a497ee7068b1a6372a9adb6d7
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：10e02df3b0f1a52b958e9f4756825cf8e5e51320
- ac_trace.py 位於受測工作目錄之外：是
- 執行型態：事後回放
- 執行目錄：/Users/eason/playground/workflow-rt-p4/.scratch/ac-runs/77560ace

## 紅燈結果

- WFRT_S04_1｜test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_1_pre_audit_four_states_breaker_outcome_and_review_pack｜failure｜AssertionError｜'### 路由遙測' not found in '# Review Pack: M1 (Round 1)\n\n## 審查範圍\n- 目標里程碑：M1（第 1 輪）\n- 工作目錄：/Users/eason/playground/workflow-rt-p4/.scratch/wfrt-s04-1-086e47d3/synth-repo\n- 里程碑規劃：/Users/eason/playground/workflow-rt-p4/.scratch/wfrt-s04-1-086e47d3/milestones.md（5 行）\n- 允許修改檔案：`README.md`\n- 禁止修改檔案：（無限制／未指定）\n\n## 純事實清單\n### 變更檔案與行數\n- 無工作樹變更\n\n### Git Diff Stat\n- （無 tracked diff）\n\n### 自動化驗收結果\n- 驗收指令：`true` -> exit 0\n- 完整 log：/Users/eason/playground/workflow-rt-p4/.scratch/wfrt-s04-1-086e47d3/run-1/logs/m1-r1-verify.log（0 行）\n\n### 硬阻塞判定\n- 無硬阻塞\n\n### 待審知識庫佇列\n- Pending RAG Approvals: unavailable\n\n## 機械檢查紅旗\n- 無紅旗\n\n<<<審查包結束>>>\n' : [scenario-1] review-pack missing section heading '### 路由遙測'
- WFRT_S04_2｜test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_2_pre_audit_fail_closed_invalid_telemetry_and_fixture_only｜failure｜AssertionError｜1 != 2 : [corrupt_jsonl] expected fail-closed exit 2, got 1

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "事後回放", "head": "2cefe76fa60775bed4edb39165382f043ceced78", "spec_path": "docs/acceptance/routing-telemetry.md", "spec_hash": "cf73e82bd600398a497ee7068b1a6372a9adb6d7", "approval_version": "v1", "cases": {"WFRT_S04_1": [{"test": "test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_1_pre_audit_four_states_breaker_outcome_and_review_pack", "result": "failure", "type": "AssertionError", "message": "'### 路由遙測' not found in '# Review Pack: M1 (Round 1)\\n\\n## 審查範圍\\n- 目標里程碑：M1（第 1 輪）\\n- 工作目錄：/Users/eason/playground/workflow-rt-p4/.scratch/wfrt-s04-1-086e47d3/synth-repo\\n- 里程碑規劃：/Users/eason/playground/workflow-rt-p4/.scratch/wfrt-s04-1-086e47d3/milestones.md（5 行）\\n- 允許修改檔案：`README.md`\\n- 禁止修改檔案：（無限制／未指定）\\n\\n## 純事實清單\\n### 變更檔案與行數\\n- 無工作樹變更\\n\\n### Git Diff Stat\\n- （無 tracked diff）\\n\\n### 自動化驗收結果\\n- 驗收指令：`true` -> exit 0\\n- 完整 log：/Users/eason/playground/workflow-rt-p4/.scratch/wfrt-s04-1-086e47d3/run-1/logs/m1-r1-verify.log（0 行）\\n\\n### 硬阻塞判定\\n- 無硬阻塞\\n\\n### 待審知識庫佇列\\n- Pending RAG Approvals: unavailable\\n\\n## 機械檢查紅旗\\n- 無紅旗\\n\\n<<<審查包結束>>>\\n' : [scenario-1] review-pack missing section heading '### 路由遙測'"}], "WFRT_S04_2": [{"test": "test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_2_pre_audit_fail_closed_invalid_telemetry_and_fixture_only", "result": "failure", "type": "AssertionError", "message": "1 != 2 : [corrupt_jsonl] expected fail-closed exit 2, got 1"}]}, "tool": {"path": "/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py", "commit": "10e02df3b0f1a52b958e9f4756825cf8e5e51320", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": true}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
