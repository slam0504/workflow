# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（2 個）：WFRT_S02_1、WFRT_S02_2
- 必驗案例 2 個（指定共 2 個案例，核准例外 0 個；規格共 10 個案例）：通過 2 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p*.py' tests
- 開始：2026-12-30T13:24:48.896+08:00
- 結束：2026-12-30T13:24:52.630+08:00
- 測試指令結束碼：0
- HEAD：9370ecaeb0d037aebb29fcb2c5e1fa1680102c8c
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
- 執行目錄：/Users/eason/playground/workflow-rt-p2/.scratch/ac-runs/568c7aeb

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 589e143767c46518dd9371a0c9b69f9a7cbe8c09 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
    無差異

### 以 fake 通過

- WFRT_S02_1｜通過｜預期：`record-triage` 還原並寫入真實未升級之 `l0_route` 與合法 `adopted_route`；`record-breaker` 僅呼叫純領域邏輯（不在 `workflow/.scratch/` 產生額外 trace 檔）且恆寫 `executed_abort=false`，觸發時落盤並回 exit 1；`validate` 與 `summarize --json` 回 exit 0 且統計與事件吻合｜關鍵斷言：tests/test_routing_telemetry_p2_bdd.py:273 # AC-ASSERT: WFRT_S02_1 record-triage 必須還原未升級的真實 l0_route="fast" 並保留升級後 adopted_route="mcts"｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p2.md｜紅燈 commit 589e143767c46518dd9371a0c9b69f9a7cbe8c09｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize｜AssertionError｜2 != 0 : record-triage (low+force_route) failed:
    - 測試 test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize｜tests/test_routing_telemetry_p2_bdd.py:228｜通過｜資料模式：fake
- WFRT_S02_2｜通過｜預期：所有違規寫入一律回 exit 2 且既有目標檔 SHA-256 零變動；超過 1 MiB 或毀損檔案於 `validate` 回 exit 2、於 `summarize --json` 回報 `state="unknown"`（含 `file_too_large` 等合法 reason）與 exit 2｜關鍵斷言：tests/test_routing_telemetry_p2_bdd.py:565 # AC-ASSERT: WFRT_S02_2 所有路徑穿越、/tmp、symlink 與授權邊界外寫入必須回傳 exit 2 且原檔 SHA-256 零變動｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p2.md｜紅燈 commit 589e143767c46518dd9371a0c9b69f9a7cbe8c09｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys｜AssertionError｜None != 'record-outcome' : [path:dotdot_traversal] expected command='record-outcome', got {'gate': 'l0-routing-telemetry', 'command': None, 'ok': False, 'schema…
    - 測試 test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys｜tests/test_routing_telemetry_p2_bdd.py:493｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
