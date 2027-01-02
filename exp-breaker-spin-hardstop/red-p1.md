# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_p1_bdd.py' tests
- 開始：2027-01-02T17:40:23.193+08:00
- 結束：2027-01-02T17:40:23.355+08:00
- 測試指令結束碼：1
- HEAD：9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2
- 規格：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p1/.scratch/ac-runs/522097c5

## 紅燈結果

- EBSH_S01_1｜test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_1_pure_domain_spin_oscillation_no_progress_and_batch_metrics｜failure｜AssertionError｜'spin_detection' not found in {'version': 1, 'min_samples_per_class': 1, 'triage_high_risk_downgrade_max': 0, 'circuit_breaker_consecutive_failures': 3, 'metrics': {'triage_misroute_rate': {'op': '<=', 'value': 0.1}, 'circuit_breaker_false_positive_rate': {'op': '<=', 'value': 0.05}, 'approval_queue_surface_rate': {'op': '==', 'value': 1.0}, 'multi_corpus_rebuild_integrity': {'op': '==', 'value': 1.0}, 'stale_conflict_detection_recall': {'op': '>=', 'value': 0.9}, 'draft_candidate_valid_rate': {'op': '>=', 'value': 0.9}, 'ece_calibrated': {'op': '<=', 'value': 0.05}, 'abstain_rate': {'op': '<=', 'value': 0.35}, 'system1_calls_after_rollback': {'op': '==', 'value': 0}, 'shadow_obs_persistence_rate': {'op': '==', 'value': 1.0}, 'distill_bridge_schema_pass_rate': {'op': '==', 'value': 1.0}, 'split_zero_leakage': {'op': '==', 'value': True}}}
- EBSH_S01_2｜test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_2_invalid_spin_thresholds_and_telemetry_13_code_mapping｜failure｜AssertionError｜0 != 2

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2", "spec_path": "docs/acceptance/exp-breaker-spin-hardstop.md", "spec_hash": "67469716b1dcd2230839368f391a0cb80f229e72", "approval_version": "v1", "cases": {"EBSH_S01_1": [{"test": "test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_1_pure_domain_spin_oscillation_no_progress_and_batch_metrics", "result": "failure", "type": "AssertionError", "message": "'spin_detection' not found in {'version': 1, 'min_samples_per_class': 1, 'triage_high_risk_downgrade_max': 0, 'circuit_breaker_consecutive_failures': 3, 'metrics': {'triage_misroute_rate': {'op': '<=', 'value': 0.1}, 'circuit_breaker_false_positive_rate': {'op': '<=', 'value': 0.05}, 'approval_queue_surface_rate': {'op': '==', 'value': 1.0}, 'multi_corpus_rebuild_integrity': {'op': '==', 'value': 1.0}, 'stale_conflict_detection_recall': {'op': '>=', 'value': 0.9}, 'draft_candidate_valid_rate': {'op': '>=', 'value': 0.9}, 'ece_calibrated': {'op': '<=', 'value': 0.05}, 'abstain_rate': {'op': '<=', 'value': 0.35}, 'system1_calls_after_rollback': {'op': '==', 'value': 0}, 'shadow_obs_persistence_rate': {'op': '==', 'value': 1.0}, 'distill_bridge_schema_pass_rate': {'op': '==', 'value': 1.0}, 'split_zero_leakage': {'op': '==', 'value': True}}}"}], "EBSH_S01_2": [{"test": "test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_2_invalid_spin_thresholds_and_telemetry_13_code_mapping", "result": "failure", "type": "AssertionError", "message": "0 != 2"}]}, "tool": {"path": "/Users/eason/playground/workflow-p1/bdd-acceptance/tools/ac_trace.py", "commit": "9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
