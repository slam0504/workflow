# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（2 個）：WFRT_S03_1、WFRT_S03_2
- 必驗案例 2 個（指定共 2 個案例，核准例外 0 個；規格共 10 個案例）：通過 2 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p3_bdd.py' tests
- 開始：2026-12-30T13:47:32.294+08:00
- 結束：2026-12-30T13:47:33.904+08:00
- 測試指令結束碼：0
- HEAD：e8c5c1defa43184ae87a4dd3da0012667c6cf09b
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
- 執行目錄：/Users/eason/playground/workflow-rt-p3/.scratch/ac-runs/e8cc4f4b

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit e4b2e32990fdc626e7d07b1ba8b11fd542f4291f 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
    無差異

### 以 fake 通過

- WFRT_S03_1｜通過｜預期：合規呼叫回 exit 0，產生 `request.md`、`progress.md` 與含 `task_id=<topic>` 之 `<run-dir>/routing-telemetry.jsonl`；違規呼叫回非 0 且不遺留半成品 `routing-telemetry.jsonl`｜關鍵斷言：tests/test_routing_telemetry_p3_bdd.py:161 # AC-ASSERT: WFRT_S03_1 合規呼叫 init-run.sh --triage-input 與 --adopted-route 回 exit 0 並寫入合法 triage 遙測｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p3.md｜紅燈 commit e4b2e32990fdc626e7d07b1ba8b11fd542f4291f｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests::test_WFRT_S03_1_init_run_records_triage_and_rejects_invalid_without_partial｜AssertionError｜1 != 0 : init-run.sh (normal A) failed:
    - 測試 test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests::test_WFRT_S03_1_init_run_records_triage_and_rejects_invalid_without_partial｜tests/test_routing_telemetry_p3_bdd.py:112｜通過｜資料模式：fake
- WFRT_S03_2｜通過｜預期：回 exit 0，產生合規 `request.md` 與 `progress.md`，且不預先建立空的 `routing-telemetry.jsonl`｜關鍵斷言：tests/test_routing_telemetry_p3_bdd.py:403 # AC-ASSERT: WFRT_S03_2 不帶新旗標執行 init-run.sh 時維持原產物並不得預建空的 routing-telemetry.jsonl｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests::test_WFRT_S03_2_init_run_without_new_flags_is_backward_compatible｜tests/test_routing_telemetry_p3_bdd.py:370｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
