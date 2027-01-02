# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_p4_bdd.py' tests
- 開始：2027-01-02T20:19:55.031+08:00
- 結束：2027-01-02T20:20:52.015+08:00
- 測試指令結束碼：1
- HEAD：05612ec704a1c9aaa1f175fd7457c457afb3f5cf
- 規格：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p4/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：05612ec704a1c9aaa1f175fd7457c457afb3f5cf
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p4/.scratch/ac-runs/3f72c0f5

## 紅燈結果

- EBSH_S04_1｜test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_1_pre_audit_run_dir_heartbeat_history_telemetry_and_hard_stop_loop｜failure｜AssertionError｜1 != 0 : Sub-scenario A round 1 failed (1):
- EBSH_S04_2｜test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_2_pre_audit_without_run_dir_compat_and_invalid_run_dir_fail_closed｜failure｜AssertionError｜'Unknown option:' unexpectedly found in 'Unknown option: --run-dir\nUsage: pre-audit.sh [OPTIONS]\n\nRun zero-token mechanical boundary, worktree red-flag, and verify-cmd checks and output review-pack.md.\n\nOptions:\n --workdir <dir> Target git repository directory (required)\n --milestones <file> Milestones plan file (required)\n --milestone <M<N>> Target milestone ID, e.g. M1 or M2.5 (required)\n --round <R> Audit round number (required)\n --output <review-pack.md> Output review-pack file path (required)\n --request <file> Optional request.md path\n --constraints <file> Optional constraints.md cache filtered by changed paths\n --log-dir <dir> Optional log directory (default: <output-dir>/logs)\n --base-ref <ref> Optional git base ref for diff (default: HEAD)\n --verify-cmd <cmd> Required verification command (isolated Bash with pipefail)\n --max-log-lines <N> Max tail lines embedded in review-pack (default: 30)\n --telemetry-file <file> Optional routing-telemetry JSONL path\n --telemetry-allowed-root <dir>\n Optional allowed-root boundary for telemetry operations\n --breaker-input <json> Optional circuit-breaker input JSON (requires --telemetry-file & --task-id)\n --task-id <id> Optional task ID for telemetry writes\n --record-outcome <result> Optional outcome (passed|failed|reworked|escalated; requires --telemetry-file & --task-id)\n --fixture-only Run offline read-only triage & breaker fixture checks and exit\n -h, --help Show this help message\n' : missing_dir
- EBSH_S05_1｜test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S05_1_dynamic_replay_30_plus_trajectories_meets_four_quantitative_thresholds｜failure｜AssertionError｜False is not true : Missing replay corpus: /Users/eason/playground/workflow-p4/tests/fixtures/exp_breaker_spin/replay_corpus.json

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "05612ec704a1c9aaa1f175fd7457c457afb3f5cf", "spec_path": "docs/acceptance/exp-breaker-spin-hardstop.md", "spec_hash": "67469716b1dcd2230839368f391a0cb80f229e72", "approval_version": "v1", "cases": {"EBSH_S04_1": [{"test": "test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_1_pre_audit_run_dir_heartbeat_history_telemetry_and_hard_stop_loop", "result": "failure", "type": "AssertionError", "message": "1 != 0 : Sub-scenario A round 1 failed (1):"}], "EBSH_S04_2": [{"test": "test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_2_pre_audit_without_run_dir_compat_and_invalid_run_dir_fail_closed", "result": "failure", "type": "AssertionError", "message": "'Unknown option:' unexpectedly found in 'Unknown option: --run-dir\\nUsage: pre-audit.sh [OPTIONS]\\n\\nRun zero-token mechanical boundary, worktree red-flag, and verify-cmd checks and output review-pack.md.\\n\\nOptions:\\n  --workdir <dir>           Target git repository directory (required)\\n  --milestones <file>       Milestones plan file (required)\\n  --milestone <M<N>>        Target milestone ID, e.g. M1 or M2.5 (required)\\n  --round <R>               Audit round number (required)\\n  --output <review-pack.md> Output review-pack file path (required)\\n  --request <file>          Optional request.md path\\n  --constraints <file>      Optional constraints.md cache filtered by changed paths\\n  --log-dir <dir>           Optional log directory (default: <output-dir>/logs)\\n  --base-ref <ref>          Optional git base ref for diff (default: HEAD)\\n  --verify-cmd <cmd>        Required verification command (isolated Bash with pipefail)\\n  --max-log-lines <N>       Max tail lines embedded in review-pack (default: 30)\\n  --telemetry-file <file>   Optional routing-telemetry JSONL path\\n  --telemetry-allowed-root <dir>\\n                            Optional allowed-root boundary for telemetry operations\\n  --breaker-input <json>    Optional circuit-breaker input JSON (requires --telemetry-file & --task-id)\\n  --task-id <id>            Optional task ID for telemetry writes\\n  --record-outcome <result> Optional outcome (passed|failed|reworked|escalated; requires --telemetry-file & --task-id)\\n  --fixture-only            Run offline read-only triage & breaker fixture checks and exit\\n  -h, --help                Show this help message\\n' : missing_dir"}], "EBSH_S05_1": [{"test": "test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S05_1_dynamic_replay_30_plus_trajectories_meets_four_quantitative_thresholds", "result": "failure", "type": "AssertionError", "message": "False is not true : Missing replay corpus: /Users/eason/playground/workflow-p4/tests/fixtures/exp_breaker_spin/replay_corpus.json"}]}, "tool": {"path": "/Users/eason/playground/workflow-p4/bdd-acceptance/tools/ac_trace.py", "commit": "05612ec704a1c9aaa1f175fd7457c457afb3f5cf", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
