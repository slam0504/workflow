# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（2 個）：WFRT_S01_1、WFRT_S01_2
- 必驗案例 2 個（指定共 2 個案例，核准例外 0 個；規格共 10 個案例）：通過 2 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p1_bdd.py' tests
- 開始：2026-12-30T12:45:33.007+08:00
- 結束：2026-12-30T12:45:33.618+08:00
- 測試指令結束碼：0
- HEAD：444c2424cc9f453d281a097cca6fe02497c0ebdc
- 規格：docs/acceptance/routing-telemetry.md
- 規格雜湊：cf73e82bd600398a497ee7068b1a6372a9adb6d7
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：10e02df3b0f1a52b958e9f4756825cf8e5e51320
- ac_trace.py 位於受測工作目錄之外：是
- 執行型態：事後回放
- 執行目錄：/Users/eason/playground/workflow-rt-p1/.scratch/ac-runs/c1b5cc57

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit cbd93103e15775e3cc6568816b8c0d641d897346 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_routing_telemetry_p1_bdd.py | 194 +++++++++++++++++++++------------
     1 file changed, 125 insertions(+), 69 deletions(-)

### 以 fake 通過

- WFRT_S01_1｜通過｜預期：AST 檢查零 I/O 違規；`summarize_events` 精準回傳 `state="available"`、`event_count`、`task_count`、`triage_count`、`breaker_event_count`、`outcome_count`、`l0_route_distribution`、`adopted_route_distribution`、`breaker_recommend_count`、`downgrade_violations=0`、`executed_abort_all_false=true`｜關鍵斷言：tests/test_routing_telemetry_p1_bdd.py:231 # AC-ASSERT: WFRT_S01_1 純領域層（# CLI & I/O Outer Layer 之前）不得匯入 I/O 模組或呼叫 open()｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p1.md｜紅燈 commit cbd93103e15775e3cc6568816b8c0d641d897346｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_1_pure_domain_whitelist_no_downgrade_summary_and_readonly_cli｜AssertionError｜False is not true : Missing target telemetry module: /Users/eason/playground/workflow-rt-p1/teamwork-workflow/skill/scripts/l0-routing-telemetry.py
    - 測試 test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_1_pure_domain_whitelist_no_downgrade_summary_and_readonly_cli｜tests/test_routing_telemetry_p1_bdd.py:203｜通過｜資料模式：fake
- WFRT_S01_2｜通過｜預期：全部違規輸入均拋出領域驗證錯誤；合法 0 筆空清單回傳 `state="zero"` 且各數值計數為整數 `0`、`downgrade_violations=0`、`executed_abort_all_false=true`｜關鍵斷言：tests/test_routing_telemetry_p1_bdd.py:384 # AC-ASSERT: WFRT_S01_2 全等級降級組合（mcts->standard、mcts->fast、standard->fast）皆遭拒絕｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p1.md｜紅燈 commit cbd93103e15775e3cc6568816b8c0d641d897346｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_2_rejects_downgrade_abort_leaks_and_handles_zero_state｜AssertionError｜False is not true : Missing target telemetry module: /Users/eason/playground/workflow-rt-p1/teamwork-workflow/skill/scripts/l0-routing-telemetry.py
    - 測試 test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_2_rejects_downgrade_abort_leaks_and_handles_zero_state｜tests/test_routing_telemetry_p1_bdd.py:372｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
