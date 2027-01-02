# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（2 個）：EBSH_S02_1、EBSH_S02_2
- 必驗案例 2 個（指定共 2 個案例，核准例外 0 個；規格共 10 個案例）：通過 2 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_exp_breaker_spin_hardstop_p2_bdd.py' tests
- 開始：2027-01-02T18:51:52.404+08:00
- 結束：2027-01-02T18:51:55.192+08:00
- 測試指令結束碼：0
- HEAD：9e84e82bad833a7d26cf30defb35808440c684a1
- 規格：docs/acceptance/exp-breaker-spin-hardstop.md
- 規格雜湊：67469716b1dcd2230839368f391a0cb80f229e72
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p2/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：9e84e82bad833a7d26cf30defb35808440c684a1
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p2/.scratch/ac-runs/63443455

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 9b9730b8a9fa463c30f4f8e213e6a02c2193c43a 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_exp_breaker_spin_hardstop_p2_bdd.py | 91 ++++++++++++++++++++++++++
     1 file changed, 91 insertions(+)

### 以 fake 通過

- EBSH_S02_1｜通過｜預期：`should_trip=false` 回 exit 0 且不產生 `hard-stop.json`；`should_trip=true` 與 `--explicit-reason` 寫入合規 `<dir>/hard-stop.json`（`schema="hard-stop/1"`、`breaker_executed_abort=false`）並回 exit 1，輸入斷路器 JSON SHA-256 零變動；停派後 `--guard` 與 `slice-milestone.sh` 皆回 exit 1 且不產出新切片檔｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p2_bdd.py:118 # AC-ASSERT: EBSH_S02_1 hard-stop.sh 存在且可讀，--help 回傳 exit 0｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p2.md｜紅燈 commit 9b9730b8a9fa463c30f4f8e213e6a02c2193c43a｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_1_hard_stop_breaker_explicit_guard_and_slice_block｜AssertionError｜False is not true : Missing script: /Users/eason/playground/workflow-p2/teamwork-workflow/skill/scripts/hard-stop.sh
    - 測試 test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_1_hard_stop_breaker_explicit_guard_and_slice_block｜tests/test_exp_breaker_spin_hardstop_p2_bdd.py:109｜通過｜資料模式：fake
- EBSH_S02_2｜通過｜預期：全部違規呼叫皆 fail-closed 回傳 exit 2，且不在目標內外遺留任何 `hard-stop.json` 或暫存檔｜關鍵斷言：tests/test_exp_breaker_spin_hardstop_p2_bdd.py:337 # AC-ASSERT: EBSH_S02_2 hard-stop.sh 存在以確保紅燈為乾淨斷言失敗｜紅燈證據：../workflow-records/exp-breaker-spin-hardstop/red-p2.md｜紅燈 commit 9b9730b8a9fa463c30f4f8e213e6a02c2193c43a｜規格雜湊 67469716b1dcd2230839368f391a0cb80f229e72｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_2_hard_stop_rejects_escape_tmp_symlink_corrupt_and_abort_true｜AssertionError｜False is not true : Missing script: /Users/eason/playground/workflow-p2/teamwork-workflow/skill/scripts/hard-stop.sh
    - 測試 test_exp_breaker_spin_hardstop_p2_bdd.ExpBreakerSpinHardstopP2BddTests::test_EBSH_S02_2_hard_stop_rejects_escape_tmp_symlink_corrupt_and_abort_true｜tests/test_exp_breaker_spin_hardstop_p2_bdd.py:327｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
