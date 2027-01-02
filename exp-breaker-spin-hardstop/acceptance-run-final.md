# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 10 個（規格共 10 個案例，核准例外 0 個）：通過 10 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_*_bdd.py' tests
- 開始：2027-01-03T00:08:29.634+08:00
- 結束：2027-01-03T00:10:26.762+08:00
- 測試指令結束碼：0
- HEAD：0d1f2d81197d218b39ca7fc339b59ea4cdf0bd2c
- 規格：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准紀錄版本：v1
- Python 版本：3.15.3
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：0d1f2d81197d218b39ca7fc339b59ea4cdf0bd2c
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow/.scratch/ac-runs/603227bf

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2 不是 HEAD 的祖先；經 squash commit 5754a6ae15bef810124d6684fca3fc5626e4a969（Phase exp-breaker-spin-hardstop-p1、Reviewed-SHA cd3fdd88b8a3b6752f64065a409764b197cc95e3）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 9b9730b8a9fa463c30f4f8e213e6a02c2193c43a 不是 HEAD 的祖先；經 squash commit 1f47a5f05efa501c3c1f07cd101ed86261200fdb（Phase exp-breaker-spin-hardstop-p2、Reviewed-SHA 9e84e82bad833a7d26cf30defb35808440c684a1）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit bede38c8996a9b0bdd49a061584b92cbeadd3186 不是 HEAD 的祖先；經 squash commit 9118311dfcd4253f43450520b16a180114e58335（Phase exp-breaker-spin-hardstop-p3、Reviewed-SHA d76c386854381b1fe143774d38f55d5ed2563712）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 05612ec704a1c9aaa1f175fd7457c457afb3f5cf 不是 HEAD 的祖先；經 squash commit b75887a6f06563d2eca076e74d531d8b1b49d80a（Phase exp-breaker-spin-hardstop-p4、Reviewed-SHA 8d9442757e1d1bc476e57a58522eddfc4cf773c5）追溯；測試檔 git diff --stat（Reviewed-SHA 到 HEAD）：
     tests/test_exp_breaker_spin_hardstop_p4_bdd.py | 567 +++++++++++++++++++++++++
     1 file changed, 567 insertions(+)

### 以 fake 通過

- EBSH_S01_1｜通過｜預期：空轉案例回傳 `state="open"`、`should_trip=true`、`executed_abort=false`，`reasons` 含 `same_error_signature_repeat:2>=2` 或 `no_progress_rounds:2>=2`；單輪純驗證與多輪有進展收斂回傳 `should_trip=false`；冷卻探測成功後視窗清空不誤觸發；`--batch` 正確計算 `spin_detection_recall` 與 `wasted_round_reduction`｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p1_bdd.py:144 # AC-ASSERT: EBSH_S01_1 純領域層在 # CLI & I/O Outer Layer 之前零 I/O 匯入｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p1.md｜紅燈 commit 9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_1_pure_domain_spin_oscillation_no_progress_and_batch_metrics｜AssertionError｜'spin_detection' not found in {'version': 1, 'min_samples_per_class': 1, 'triage_high_risk_downgrade_max': 0, 'circuit_breaker_consecutive_failures': 3, 'metric…
    - 測試 test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_1_pure_domain_spin_oscillation_no_progress_and_batch_metrics｜tests/test_exp_breaker_spin_hardstop_p1_bdd.py:133｜通過｜資料模式：fake
- EBSH_S01_2｜通過｜預期：非法門檻拋出 `BreakerFormatError`（CLI exit 2）；遙測允許 `error_signature` 與 `diff_fingerprint` 輸入鍵，將 `same_error_signature_repeat` 與 `no_progress_rounds` 正規化對映至 `consecutive_failures_threshold_reached`，`VALID_BREAKER_REASON_CODES` 維持精確 13 碼，未註冊鍵或 `executed_abort=true` 一律回 exit 2｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p1_bdd.py:541 # AC-ASSERT: EBSH_S01_2 非正整數、布林或字串之 spin_detection 門檻必拋 BreakerFormatError 且 CLI 回 exit 2｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p1.md｜紅燈 commit 9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_2_invalid_spin_thresholds_and_telemetry_13_code_mapping｜AssertionError｜0 != 2
    - 測試 test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_2_invalid_spin_thresholds_and_telemetry_13_code_mapping｜tests/test_exp_breaker_spin_hardstop_p1_bdd.py:513｜通過｜資料模式：fake
- EBSH_S02_1｜通過｜預期：`should_trip=false` 回 exit 0 且不產生 `hard-stop.json`；`should_trip=true` 與 `--explicit-reason` 寫入合規 `<dir>/hard-stop.json`（`schema="hard-stop/1"`、`breaker_executed_abort=false`）並回 exit 1，輸入斷路器 JSON SHA-256 零變動；停派後 `--guard` 與 `slice-milestone.sh` 皆回 exit 1 且不產出新切片檔｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p2_bdd.py:118 # AC-ASSERT: EBSH_S02_1 hard-stop.sh 存在且可讀，--help 回傳 exit 0｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p2.md｜紅燈 commit 9b9730b8a9fa463c30f4f8e213e6a02c2193c43a｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_1_hard_stop_breaker_explicit_guard_and_slice_block｜AssertionError｜False is not true : Missing script: /Users/eason/playground/workflow-p2/teamwork-workflow/skill/scripts/hard-stop.sh
    - 測試 test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_1_hard_stop_breaker_explicit_guard_and_slice_block｜tests/test_exp_breaker_spin_hardstop_p2_bdd.py:109｜通過｜資料模式：fake
- EBSH_S02_2｜通過｜預期：全部違規呼叫皆 fail-closed 回傳 exit 2，且不在目標內外遺留任何 `hard-stop.json` 或暫存檔｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p2_bdd.py:337 # AC-ASSERT: EBSH_S02_2 hard-stop.sh 存在以確保紅燈為乾淨斷言失敗｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p2.md｜紅燈 commit 9b9730b8a9fa463c30f4f8e213e6a02c2193c43a｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_2_hard_stop_rejects_escape_tmp_symlink_corrupt_and_abort_true｜AssertionError｜False is not true : Missing script: /Users/eason/playground/workflow-p2/teamwork-workflow/skill/scripts/hard-stop.sh
    - 測試 test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_2_hard_stop_rejects_escape_tmp_symlink_corrupt_and_abort_true｜tests/test_exp_breaker_spin_hardstop_p2_bdd.py:327｜通過｜資料模式：fake
- EBSH_S03_1｜通過｜預期：四種未達資格情境於預設狀態下皆被 `confirm-gate` 攔截回傳 exit 1 且 mock CLI 呼叫次數為 0；五項資格齊全時預設通過回傳 exit 0；顯式帶 `--no-enforce-3c-gate` 時允許假 range prompt 組裝測試通過回傳 exit 0｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p3_bdd.py:354 # AC-ASSERT: EBSH_S03_1 非 --dry-run 預設缺 --user-authorized 必被 confirm-gate 攔截回 exit 1 且零下游呼叫｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p3.md｜紅燈 commit bede38c8996a9b0bdd49a061584b92cbeadd3186｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests::test_EBSH_S03_1_live_confirm_round_enforces_confirm_gate_by_default_with_opt_out｜AssertionError｜0 != 1 : a stderr:
    - 測試 test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests::test_EBSH_S03_1_live_confirm_round_enforces_confirm_gate_by_default_with_opt_out｜tests/test_exp_breaker_spin_hardstop_p3_bdd.py:281｜通過｜資料模式：fake
- EBSH_S03_2｜通過｜預期：`--dry-run` 不帶 `--enforce-3c-gate` 回 exit 0；`--dry-run --enforce-3c-gate` 缺授權回 exit 1；單獨傳 `--no-enforce-3c-gate` 或兩互斥旗標並存皆回 exit 1 並輸出錯誤訊息｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p3_bdd.py:574 # AC-ASSERT: EBSH_S03_2 --dry-run 未帶 --enforce-3c-gate 保留相容預設放行回傳 exit 0 且輸出 [DRY-RUN]｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p3.md｜紅燈 commit bede38c8996a9b0bdd49a061584b92cbeadd3186｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests::test_EBSH_S03_2_dry_run_quadrants_and_mutually_exclusive_3c_flags｜AssertionError｜'Unknown option:' unexpectedly found in 'Unknown option: --no-enforce-3c-gate\nUsage: invoke-auditor.sh [OPTIONS]\n\nInvoke the independent read-only auditor fo…
    - 測試 test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests::test_EBSH_S03_2_dry_run_quadrants_and_mutually_exclusive_3c_flags｜tests/test_exp_breaker_spin_hardstop_p3_bdd.py:537｜通過｜資料模式：fake
- EBSH_S04_1｜通過｜預期：`progress.md` `Updated-At` 更新並通過 `check-stale.sh`（exit 0）；第 2 輪觸發空轉熔斷落盤 `routing-telemetry.jsonl`（`should_trip=true, executed_abort=false`）、合規 `review-pack.md` 與 `<dir>/hard-stop.json`；隨後第 3 輪 `pre-audit.sh --run-dir <dir>` 與對該 run-dir 之 `invoke-auditor.sh` 皆在入口被硬停派攔截回傳 exit 1｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p4_bdd.py:431 # AC-ASSERT: EBSH_S04_1 子情境A第1輪 pre-audit.sh --run-dir 回傳 exit 0、更新心跳並記錄首筆 EMPTY diff 歷史與遙測｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p4.md｜紅燈 commit 05612ec704a1c9aaa1f175fd7457c457afb3f5cf｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_1_pre_audit_run_dir_heartbeat_history_telemetry_and_hard_stop_loop｜AssertionError｜1 != 0 : Sub-scenario A round 1 failed (1):
    - 測試 test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_1_pre_audit_run_dir_heartbeat_history_telemetry_and_hard_stop_loop｜tests/test_exp_breaker_spin_hardstop_p4_bdd.py:378｜通過｜資料模式：fake
- EBSH_S04_2｜通過｜預期：不帶 `--run-dir` 時 exit 0、審查包 `### 路由遙測` 輸出 `- state: unavailable` 且不產生歷史或停派檔；三種違規 `--run-dir` 皆 fail-closed 回傳 exit 2｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1637 # AC-ASSERT: EBSH_S04_2 未帶 --run-dir 時 exit 0、審查包輸出 - state: unavailable 且不產生歷史與停派檔｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p4.md｜紅燈 commit 05612ec704a1c9aaa1f175fd7457c457afb3f5cf｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_2_pre_audit_without_run_dir_compat_and_invalid_run_dir_fail_closed｜AssertionError｜'Unknown option:' unexpectedly found in 'Unknown option: --run-dir\nUsage: pre-audit.sh [OPTIONS]\n\nRun zero-token mechanical boundary, worktree red-flag, and …
    - 測試 test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S04_2_pre_audit_without_run_dir_compat_and_invalid_run_dir_fail_closed｜tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1600｜通過｜資料模式：fake
- EBSH_S05_1｜通過｜預期：`metrics/runner.py` 實測 `circuit_breaker_false_positive_rate <= 0.05`（exit 0）；`l0-circuit-breaker.py --batch` 與重播實測 `spin_detection_recall >= 0.95`、`wasted_round_reduction >= 0.40`、`unattended_bypass_rate == 0.0`（分母 `>= 4`），並於 `.scratch/` 輸出含各項分子分母明細之結構化 JSON 報告｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1712 # AC-ASSERT: EBSH_S05_1 replay_corpus.json 存在、總數 >= 30（負例 >= 20、正例 >= 10）、未預填 actual_tripped 且含震盪與空轉正例｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p4.md｜紅燈 commit 05612ec704a1c9aaa1f175fd7457c457afb3f5cf｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S05_1_dynamic_replay_30_plus_trajectories_meets_four_quantitative_thresholds｜AssertionError｜False is not true : Missing replay corpus: /Users/eason/playground/workflow-p4/tests/fixtures/exp_breaker_spin/replay_corpus.json
    - 測試 test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S05_1_dynamic_replay_30_plus_trajectories_meets_four_quantitative_thresholds｜tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1701｜通過｜資料模式：fake
- EBSH_S05_2｜通過｜預期：五項品質與子系統回歸守門全數回傳 exit 0，核心規範文件未超大小上限、無宿主品牌詞洩漏且純領域 AST 守門無回歸｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2286 # AC-ASSERT: EBSH_S05_2 五項品質與子系統回歸守門全部通過 (exit 0)｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_exp_breaker_spin_hardstop_p4_bdd.ExpBreakerSpinHardstopP4BddTests::test_EBSH_S05_2_quality_and_subsystem_regression_gates_pass｜tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2271｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
