# 測試清單：workflow 動態模型分流與連敗熔斷遙測串接（WFRT）

| 案例 ID | 測試識別 | 原始檔 |
|---|---|---|
| WFRT_S01_1 | test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_1_pure_domain_whitelist_no_downgrade_summary_and_readonly_cli | tests/test_routing_telemetry_p1_bdd.py |
| WFRT_S01_2 | test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_2_rejects_downgrade_abort_leaks_and_handles_zero_state | tests/test_routing_telemetry_p1_bdd.py |
| WFRT_S02_1 | test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize | tests/test_routing_telemetry_p2_bdd.py |
| WFRT_S02_2 | test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys | tests/test_routing_telemetry_p2_bdd.py |
| WFRT_S03_1 | test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests::test_WFRT_S03_1_init_run_records_triage_and_rejects_invalid_without_partial | tests/test_routing_telemetry_p3_bdd.py |
| WFRT_S03_2 | test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests::test_WFRT_S03_2_init_run_without_new_flags_is_backward_compatible | tests/test_routing_telemetry_p3_bdd.py |
| WFRT_S04_1 | test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_1_pre_audit_four_states_breaker_outcome_and_review_pack | tests/test_routing_telemetry_p4_bdd.py |
| WFRT_S04_2 | test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_2_pre_audit_fail_closed_invalid_telemetry_and_fixture_only | tests/test_routing_telemetry_p4_bdd.py |
| WFRT_S05_1 | test_routing_telemetry_p5_bdd.RoutingTelemetryP5BddTests::test_WFRT_S05_1_e2e_daily_loop_consistency_and_manual_doc | tests/test_routing_telemetry_p5_bdd.py |
| WFRT_S05_2 | test_routing_telemetry_p5_bdd.RoutingTelemetryP5BddTests::test_WFRT_S05_2_quality_gates_and_l0_regressions | tests/test_routing_telemetry_p5_bdd.py |
