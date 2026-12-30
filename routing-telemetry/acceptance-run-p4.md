# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（2 個）：WFRT_S04_1、WFRT_S04_2
- 必驗案例 2 個（指定共 2 個案例，核准例外 0 個；規格共 10 個案例）：通過 2 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p4_bdd.py' tests
- 開始：2026-12-30T14:02:12.997+08:00
- 結束：2026-12-30T14:02:19.524+08:00
- 測試指令結束碼：0
- HEAD：0e931a6add968321c4492a78afc02e23b80314cb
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
- 執行目錄：/Users/eason/playground/workflow-rt-p4/.scratch/ac-runs/22d38365

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 2cefe76fa60775bed4edb39165382f043ceced78 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
    無差異

### 以 fake 通過

- WFRT_S04_1｜通過｜預期：(1)(2) 回 exit 0 且審查包 `### 路由遙測` 標 `unavailable`；(3) 落盤 `breaker`（`executed_abort=false`）與 `outcome`，於 `<<<審查包結束>>>` 前嵌入 `### 路由遙測` 統計摘要（`should_trip=true` 亦不中止審查包產出）並通過 `check-artifacts.sh review-pack`｜關鍵斷言：tests/test_routing_telemetry_p4_bdd.py:295 # AC-ASSERT: WFRT_S04_1 情境(1) 未傳遙測旗標回 exit 0 且審查包於 <<<審查包結束>>> 前呈現 unavailable 並通過 check-artifacts.sh｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p4.md｜紅燈 commit 2cefe76fa60775bed4edb39165382f043ceced78｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_1_pre_audit_four_states_breaker_outcome_and_review_pack｜AssertionError｜'### 路由遙測' not found in '# Review Pack: M1 (Round 1)\n\n## 審查範圍\n- 目標里程碑：M1（第 1 輪）\n- 工作目錄：/Users/eason/playground/workflow-rt-p4/.scratch/wfrt-s04-1-086e47d3/s…
    - 測試 test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_1_pre_audit_four_states_breaker_outcome_and_review_pack｜tests/test_routing_telemetry_p4_bdd.py:261｜通過｜資料模式：fake
- WFRT_S04_2｜通過｜預期：明確指定之四類違規遙測皆 fail-closed 回 exit 2；`pre-audit.sh --fixture-only` 維持 exit 0｜關鍵斷言：tests/test_routing_telemetry_p4_bdd.py:515 # AC-ASSERT: WFRT_S04_2 明確指定毀損、越界（含 ..、tmp 與 symlink）、降級或 executed_abort=true 遙測檔皆 fail-closed 回 exit 2｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p4.md｜紅燈 commit 2cefe76fa60775bed4edb39165382f043ceced78｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_2_pre_audit_fail_closed_invalid_telemetry_and_fixture_only｜AssertionError｜1 != 2 : [corrupt_jsonl] expected fail-closed exit 2, got 1
    - 測試 test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_2_pre_audit_fail_closed_invalid_telemetry_and_fixture_only｜tests/test_routing_telemetry_p4_bdd.py:453｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
