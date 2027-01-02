# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（4 個）：EBSH_S04_1、EBSH_S04_2、EBSH_S05_1、EBSH_S05_2
- 必驗案例 4 個（指定共 4 個案例，核准例外 0 個；規格共 10 個案例）：通過 4 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_p4_bdd.py' tests
- 開始：2027-01-02T21:13:47.936+08:00
- 結束：2027-01-02T21:15:22.514+08:00
- 測試指令結束碼：0
- HEAD：8d9442757e1d1bc476e57a58522eddfc4cf773c5
- 規格：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p4/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：8d9442757e1d1bc476e57a58522eddfc4cf773c5
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p4/.scratch/ac-runs/908bef4f

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 05612ec704a1c9aaa1f175fd7457c457afb3f5cf 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_exp_breaker_spin_hardstop_p4_bdd.py | 434 +++++++++++++++++++++++++
     1 file changed, 434 insertions(+)

### 以 fake 通過

- EBSH_S04_1｜通過｜預期：`progress.md` `Updated-At` 更新並通過 `check-stale.sh`（exit 0）；第 2 輪觸發空轉熔斷落盤 `routing-telemetry.jsonl`（`should_trip=true, executed_abort=false`）、合規 `review-pack.md` 與 `<dir>/hard-stop.json`；隨後第 3 輪 `pre-audit.sh --run-dir <dir>` 與對該 run-dir 之 `invoke-auditor.sh` 皆在入口被硬停派攔截回傳 exit 1｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p4_bdd.py:431 # AC-ASSERT: EBSH_S04_1 子情境A第1輪 pre-audit.sh --run-dir 回傳 exit 0、更新心跳並記錄首筆 EMPTY diff 歷史與遙測｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p4.md｜紅燈 commit 05612ec704a1c9aaa1f175fd7457c457afb3f5cf｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_1_pre_audit_run_dir_heartbeat_history_telemetry_and_hard_stop_loop｜AssertionError｜1 != 0 : Sub-scenario A round 1 failed (1):
    - 測試 test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_1_pre_audit_run_dir_heartbeat_history_telemetry_and_hard_stop_loop｜tests/test_exp_breaker_spin_hardstop_p4_bdd.py:378｜通過｜資料模式：fake
- EBSH_S04_2｜通過｜預期：不帶 `--run-dir` 時 exit 0、審查包 `### 路由遙測` 輸出 `- state: unavailable` 且不產生歷史或停派檔；三種違規 `--run-dir` 皆 fail-closed 回傳 exit 2｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1107 # AC-ASSERT: EBSH_S04_2 未帶 --run-dir 時 exit 0、審查包輸出 - state: unavailable 且不產生歷史與停派檔｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p4.md｜紅燈 commit 05612ec704a1c9aaa1f175fd7457c457afb3f5cf｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_2_pre_audit_without_run_dir_compat_and_invalid_run_dir_fail_closed｜AssertionError｜'Unknown option:' unexpectedly found in 'Unknown option: --run-dir\nUsage: pre-audit.sh [OPTIONS]\n\nRun zero-token mechanical boundary, worktree red-flag, and …
    - 測試 test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_2_pre_audit_without_run_dir_compat_and_invalid_run_dir_fail_closed｜tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1070｜通過｜資料模式：fake
- EBSH_S05_1｜通過｜預期：`metrics/runner.py` 實測 `circuit_breaker_false_positive_rate <= 0.05`（exit 0）；`l0-circuit-breaker.py --batch` 與重播實測 `spin_detection_recall >= 0.95`、`wasted_round_reduction >= 0.40`、`unattended_bypass_rate == 0.0`（分母 `>= 4`），並於 `.scratch/` 輸出含各項分子分母明細之結構化 JSON 報告｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1182 # AC-ASSERT: EBSH_S05_1 replay_corpus.json 存在、總數 >= 30（負例 >= 20、正例 >= 10）、未預填 actual_tripped 且含震盪與空轉正例｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p4.md｜紅燈 commit 05612ec704a1c9aaa1f175fd7457c457afb3f5cf｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S05_1_dynamic_replay_30_plus_trajectories_meets_four_quantitative_thresholds｜AssertionError｜False is not true : Missing replay corpus: /Users/eason/playground/workflow-p4/tests/fixtures/exp_breaker_spin/replay_corpus.json
    - 測試 test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S05_1_dynamic_replay_30_plus_trajectories_meets_four_quantitative_thresholds｜tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1171｜通過｜資料模式：fake
- EBSH_S05_2｜通過｜預期：五項品質與子系統回歸守門全數回傳 exit 0，核心規範文件未超大小上限、無宿主品牌詞洩漏且純領域 AST 守門無回歸｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1719 # AC-ASSERT: EBSH_S05_2 五項品質與子系統回歸守門全部通過 (exit 0)｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S05_2_quality_and_subsystem_regression_gates_pass｜tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1704｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
