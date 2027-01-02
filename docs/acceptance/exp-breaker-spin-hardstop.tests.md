# 測試清單：反向止損閉環與空轉量化重播實驗（EBSH）

| 案例 ID | 測試識別 | 原始檔 |
|---|---|---|
| EBSH_S01_1 | test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_1_pure_domain_spin_oscillation_no_progress_and_batch_metrics | tests/test_exp_breaker_spin_hardstop_p1_bdd.py |
| EBSH_S01_2 | test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_2_invalid_spin_thresholds_and_telemetry_13_code_mapping | tests/test_exp_breaker_spin_hardstop_p1_bdd.py |
| EBSH_S02_1 | test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_1_hard_stop_breaker_explicit_guard_and_slice_block | tests/test_exp_breaker_spin_hardstop_p2_bdd.py |
| EBSH_S02_2 | test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_2_hard_stop_rejects_escape_tmp_symlink_corrupt_and_abort_true | tests/test_exp_breaker_spin_hardstop_p2_bdd.py |
