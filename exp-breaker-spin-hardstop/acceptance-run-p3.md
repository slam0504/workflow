# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（2 個）：EBSH_S03_1、EBSH_S03_2
- 必驗案例 2 個（指定共 2 個案例，核准例外 0 個；規格共 10 個案例）：通過 2 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_p3_bdd.py' tests
- 開始：2027-01-02T19:42:59.982+08:00
- 結束：2027-01-02T19:43:04.998+08:00
- 測試指令結束碼：0
- HEAD：d76c386854381b1fe143774d38f55d5ed2563712
- 規格：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p3/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：d76c386854381b1fe143774d38f55d5ed2563712
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p3/.scratch/ac-runs/deab6115

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit bede38c8996a9b0bdd49a061584b92cbeadd3186 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_exp_breaker_spin_hardstop_p3_bdd.py | 158 +++++++++++++++++++++++++
     1 file changed, 158 insertions(+)

### 以 fake 通過

- EBSH_S03_1｜通過｜預期：四種未達資格情境於預設狀態下皆被 `confirm-gate` 攔截回傳 exit 1 且 mock CLI 呼叫次數為 0；五項資格齊全時預設通過回傳 exit 0；顯式帶 `--no-enforce-3c-gate` 時允許假 range prompt 組裝測試通過回傳 exit 0｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p3_bdd.py:354 # AC-ASSERT: EBSH_S03_1 非 --dry-run 預設缺 --user-authorized 必被 confirm-gate 攔截回 exit 1 且零下游呼叫｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p3.md｜紅燈 commit bede38c8996a9b0bdd49a061584b92cbeadd3186｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests::test_EBSH_S03_1_live_confirm_round_enforces_confirm_gate_by_default_with_opt_out｜AssertionError｜0 != 1 : a stderr:
    - 測試 test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests::test_EBSH_S03_1_live_confirm_round_enforces_confirm_gate_by_default_with_opt_out｜tests/test_exp_breaker_spin_hardstop_p3_bdd.py:281｜通過｜資料模式：fake
- EBSH_S03_2｜通過｜預期：`--dry-run` 不帶 `--enforce-3c-gate` 回 exit 0；`--dry-run --enforce-3c-gate` 缺授權回 exit 1；單獨傳 `--no-enforce-3c-gate` 或兩互斥旗標並存皆回 exit 1 並輸出錯誤訊息｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p3_bdd.py:574 # AC-ASSERT: EBSH_S03_2 --dry-run 未帶 --enforce-3c-gate 保留相容預設放行回傳 exit 0 且輸出 [DRY-RUN]｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p3.md｜紅燈 commit bede38c8996a9b0bdd49a061584b92cbeadd3186｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests::test_EBSH_S03_2_dry_run_quadrants_and_mutually_exclusive_3c_flags｜AssertionError｜'Unknown option:' unexpectedly found in 'Unknown option: --no-enforce-3c-gate\nUsage: invoke-auditor.sh [OPTIONS]\n\nInvoke the independent read-only auditor fo…
    - 測試 test_exp_breaker_spin_hardstop_p3_bdd.ExpBreakerSpinHardstopP3BddTests::test_EBSH_S03_2_dry_run_quadrants_and_mutually_exclusive_3c_flags｜tests/test_exp_breaker_spin_hardstop_p3_bdd.py:537｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
