# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p2_bdd.py' tests
- 開始：2026-12-30T13:08:33.112+08:00
- 結束：2026-12-30T13:08:33.316+08:00
- 測試指令結束碼：1
- HEAD：589e143767c46518dd9371a0c9b69f9a7cbe8c09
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
- 執行目錄：/Users/eason/playground/workflow-rt-p2/.scratch/ac-runs/0224dc36

## 紅燈結果

- WFRT_S02_1｜test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize｜failure｜AssertionError｜2 != 0 : record-triage (low+force_route) failed:
- WFRT_S02_2｜test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys｜failure｜AssertionError｜None != 'record-outcome' : [path:dotdot_traversal] expected command='record-outcome', got {'gate': 'l0-routing-telemetry', 'command': None, 'ok': False, 'schema': 'routing-telemetry/1', 'state': 'unknown', 'event_count': None, 'reason': 'invalid_arguments'}

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "事後回放", "head": "589e143767c46518dd9371a0c9b69f9a7cbe8c09", "spec_path": "docs/acceptance/routing-telemetry.md", "spec_hash": "cf73e82bd600398a497ee7068b1a6372a9adb6d7", "approval_version": "v1", "cases": {"WFRT_S02_1": [{"test": "test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize", "result": "failure", "type": "AssertionError", "message": "2 != 0 : record-triage (low+force_route) failed:"}], "WFRT_S02_2": [{"test": "test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys", "result": "failure", "type": "AssertionError", "message": "None != 'record-outcome' : [path:dotdot_traversal] expected command='record-outcome', got {'gate': 'l0-routing-telemetry', 'command': None, 'ok': False, 'schema': 'routing-telemetry/1', 'state': 'unknown', 'event_count': None, 'reason': 'invalid_arguments'}"}]}, "tool": {"path": "/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py", "commit": "10e02df3b0f1a52b958e9f4756825cf8e5e51320", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": true}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
