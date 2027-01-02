# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_p2_bdd.py' tests
- 開始：2027-01-02T18:34:36.958+08:00
- 結束：2027-01-02T18:34:37.025+08:00
- 測試指令結束碼：1
- HEAD：9b9730b8a9fa463c30f4f8e213e6a02c2193c43a
- 規格：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p2/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：9b9730b8a9fa463c30f4f8e213e6a02c2193c43a
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p2/.scratch/ac-runs/0784a448

## 紅燈結果

- EBSH_S02_1｜test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_1_hard_stop_breaker_explicit_guard_and_slice_block｜failure｜AssertionError｜False is not true : Missing script: /Users/eason/playground/workflow-p2/teamwork-workflow/skill/scripts/hard-stop.sh
- EBSH_S02_2｜test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_2_hard_stop_rejects_escape_tmp_symlink_corrupt_and_abort_true｜failure｜AssertionError｜False is not true : Missing script: /Users/eason/playground/workflow-p2/teamwork-workflow/skill/scripts/hard-stop.sh

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "9b9730b8a9fa463c30f4f8e213e6a02c2193c43a", "spec_path": "docs/acceptance/exp-breaker-spin-hardstop.md", "spec_hash": "67469716b1dcd2230839368f391a0cb80f229e72", "approval_version": "v1", "cases": {"EBSH_S02_1": [{"test": "test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_1_hard_stop_breaker_explicit_guard_and_slice_block", "result": "failure", "type": "AssertionError", "message": "False is not true : Missing script: /Users/eason/playground/workflow-p2/teamwork-workflow/skill/scripts/hard-stop.sh"}], "EBSH_S02_2": [{"test": "test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_2_hard_stop_rejects_escape_tmp_symlink_corrupt_and_abort_true", "result": "failure", "type": "AssertionError", "message": "False is not true : Missing script: /Users/eason/playground/workflow-p2/teamwork-workflow/skill/scripts/hard-stop.sh"}]}, "tool": {"path": "/Users/eason/playground/workflow-p2/bdd-acceptance/tools/ac_trace.py", "commit": "9b9730b8a9fa463c30f4f8e213e6a02c2193c43a", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
