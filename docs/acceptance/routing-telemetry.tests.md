# 測試清單：workflow 動態模型分流與連敗熔斷遙測串接（WFRT）

| 案例 ID | 測試識別 | 原始檔 |
|---|---|---|
| WFRT_S01_1 | test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_1_pure_domain_whitelist_no_downgrade_summary_and_readonly_cli | tests/test_routing_telemetry_p1_bdd.py |
| WFRT_S01_2 | test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_2_rejects_downgrade_abort_leaks_and_handles_zero_state | tests/test_routing_telemetry_p1_bdd.py |
| WFRT_S02_1 | test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize | tests/test_routing_telemetry_p2_bdd.py |
| WFRT_S02_2 | test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys | tests/test_routing_telemetry_p2_bdd.py |
