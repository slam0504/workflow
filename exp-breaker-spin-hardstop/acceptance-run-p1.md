# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（2 個）：EBSH_S01_1、EBSH_S01_2
- 必驗案例 2 個（指定共 2 個案例，核准例外 0 個；規格共 10 個案例）：通過 2 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_p1_bdd.py' tests
- 開始：2027-01-02T18:06:25.086+08:00
- 結束：2027-01-02T18:06:25.543+08:00
- 測試指令結束碼：0
- HEAD：cd3fdd88b8a3b6752f64065a409764b197cc95e3
- 規格：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：cd3fdd88b8a3b6752f64065a409764b197cc95e3
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p1/.scratch/ac-runs/e21800ab

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_exp_breaker_spin_hardstop_p1_bdd.py | 91 ++++++++++++++++++++++++++
     1 file changed, 91 insertions(+)

### 以 fake 通過

- EBSH_S01_1｜通過｜預期：空轉案例回傳 `state="open"`、`should_trip=true`、`executed_abort=false`，`reasons` 含 `same_error_signature_repeat:2>=2` 或 `no_progress_rounds:2>=2`；單輪純驗證與多輪有進展收斂回傳 `should_trip=false`；冷卻探測成功後視窗清空不誤觸發；`--batch` 正確計算 `spin_detection_recall` 與 `wasted_round_reduction`｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p1_bdd.py:144 # AC-ASSERT: EBSH_S01_1 純領域層在 # CLI & I/O Outer Layer 之前零 I/O 匯入｜紅燈證據：/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/red-p1.md｜紅燈 commit 9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_1_pure_domain_spin_oscillation_no_progress_and_batch_metrics｜AssertionError｜'spin_detection' not found in {'version': 1, 'min_samples_per_class': 1, 'triage_high_risk_downgrade_max': 0, 'circuit_breaker_consecutive_failures': 3, 'metric…
    - 測試 test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_1_pure_domain_spin_oscillation_no_progress_and_batch_metrics｜tests/test_exp_breaker_spin_hardstop_p1_bdd.py:133｜通過｜資料模式：fake
- EBSH_S01_2｜通過｜預期：非法門檻拋出 `BreakerFormatError`（CLI exit 2）；遙測允許 `error_signature` 與 `diff_fingerprint` 輸入鍵，將 `same_error_signature_repeat` 與 `no_progress_rounds` 正規化對映至 `consecutive_failures_threshold_reached`，`VALID_BREAKER_REASON_CODES` 維持精確 13 碼，未註冊鍵或 `executed_abort=true` 一律回 exit 2｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p1_bdd.py:541 # AC-ASSERT: EBSH_S01_2 非正整數、布林或字串之 spin_detection 門檻必拋 BreakerFormatError 且 CLI 回 exit 2｜紅燈證據：/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/red-p1.md｜紅燈 commit 9b5ed1ffeab9e5c42bc92d6de761a862ee1323a2｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_2_invalid_spin_thresholds_and_telemetry_13_code_mapping｜AssertionError｜0 != 2
    - 測試 test_exp_breaker_spin_hardstop_p1_bdd.ExpBreakerSpinHardstopP1BddTests::test_EBSH_S01_2_invalid_spin_thresholds_and_telemetry_13_code_mapping｜tests/test_exp_breaker_spin_hardstop_p1_bdd.py:513｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
