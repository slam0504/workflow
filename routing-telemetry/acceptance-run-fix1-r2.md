# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 10 個（規格共 10 個案例，核准例外 0 個）：通過 10 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p*.py' tests
- 開始：2026-12-30T17:33:55.246+08:00
- 結束：2026-12-30T17:34:17.096+08:00
- 測試指令結束碼：0
- HEAD：690c2043e2517b9724301ed82d7609add963fd9b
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
- 執行目錄：/Users/eason/playground/workflow-rt-fix1/.scratch/ac-runs/4cf9c26f

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit cbd93103e15775e3cc6568816b8c0d641d897346 不是 HEAD 的祖先；經 squash commit 5d61f24e4be28ab8a19e33d8f40f6c68a9aa32cc（Phase routing-telemetry-p1、Reviewed-SHA 444c2424cc9f453d281a097cca6fe02497c0ebdc）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 589e143767c46518dd9371a0c9b69f9a7cbe8c09 不是 HEAD 的祖先；經 squash commit 3d84026ec9df2472e3d95ce206255331274228bc（Phase routing-telemetry-p2、Reviewed-SHA 19a9565d7d846bf0e880112e43be9b077657fac0）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit e4b2e32990fdc626e7d07b1ba8b11fd542f4291f 不是 HEAD 的祖先；經 squash commit aec536d26c42add4835c759102dcfeed0eaf8b7e（Phase routing-telemetry-p3、Reviewed-SHA 6bb01c738259ef88641ff6d853f502bfeffeb558）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 2cefe76fa60775bed4edb39165382f043ceced78 不是 HEAD 的祖先；經 squash commit 2826420a188ec7941d910d9ef1f91088c00c478d（Phase routing-telemetry-p4、Reviewed-SHA 0e931a6add968321c4492a78afc02e23b80314cb）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit b95431062fe7faf2a7c2eb58aef948cac87fc17a 不是 HEAD 的祖先；經 squash commit 4308983220a91ab7f75809b90d6fe53befce41c3（Phase routing-telemetry-p5、Reviewed-SHA b38af76c2c0dd7ac60ec776ab873d99c0fd885a0）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同

### 以 fake 通過

- WFRT_S01_1｜通過｜預期：AST 檢查零 I/O 違規；`summarize_events` 精準回傳 `state="available"`、`event_count`、`task_count`、`triage_count`、`breaker_event_count`、`outcome_count`、`l0_route_distribution`、`adopted_route_distribution`、`breaker_recommend_count`、`downgrade_violations=0`、`executed_abort_all_false=true`｜關鍵斷言：tests/test_routing_telemetry_p1_bdd.py:231 # AC-ASSERT: WFRT_S01_1 純領域層（# CLI & I/O Outer Layer 之前）不得匯入 I/O 模組或呼叫 open()｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p1.md｜紅燈 commit cbd93103e15775e3cc6568816b8c0d641d897346｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_1_pure_domain_whitelist_no_downgrade_summary_and_readonly_cli｜AssertionError｜False is not true : Missing target telemetry module: /Users/eason/playground/workflow-rt-p1/teamwork-workflow/skill/scripts/l0-routing-telemetry.py
    - 測試 test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_1_pure_domain_whitelist_no_downgrade_summary_and_readonly_cli｜tests/test_routing_telemetry_p1_bdd.py:203｜通過｜資料模式：fake
- WFRT_S01_2｜通過｜預期：全部違規輸入均拋出領域驗證錯誤；合法 0 筆空清單回傳 `state="zero"` 且各數值計數為整數 `0`、`downgrade_violations=0`、`executed_abort_all_false=true`｜關鍵斷言：tests/test_routing_telemetry_p1_bdd.py:384 # AC-ASSERT: WFRT_S01_2 全等級降級組合（mcts->standard、mcts->fast、standard->fast）皆遭拒絕｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p1.md｜紅燈 commit cbd93103e15775e3cc6568816b8c0d641d897346｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_2_rejects_downgrade_abort_leaks_and_handles_zero_state｜AssertionError｜False is not true : Missing target telemetry module: /Users/eason/playground/workflow-rt-p1/teamwork-workflow/skill/scripts/l0-routing-telemetry.py
    - 測試 test_routing_telemetry_p1_bdd.RoutingTelemetryP1BddTests::test_WFRT_S01_2_rejects_downgrade_abort_leaks_and_handles_zero_state｜tests/test_routing_telemetry_p1_bdd.py:372｜通過｜資料模式：fake
- WFRT_S02_1｜通過｜預期：`record-triage` 還原並寫入真實未升級之 `l0_route` 與合法 `adopted_route`；`record-breaker` 僅呼叫純領域邏輯（不在 `workflow/.scratch/` 產生額外 trace 檔）且恆寫 `executed_abort=false`，觸發時落盤並回 exit 1；`validate` 與 `summarize --json` 回 exit 0 且統計與事件吻合｜關鍵斷言：tests/test_routing_telemetry_p2_bdd.py:273 # AC-ASSERT: WFRT_S02_1 record-triage 必須還原未升級的真實 l0_route="fast" 並保留升級後 adopted_route="mcts"｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p2.md｜紅燈 commit 589e143767c46518dd9371a0c9b69f9a7cbe8c09｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize｜AssertionError｜2 != 0 : record-triage (low+force_route) failed:
    - 測試 test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_1_record_triage_breaker_outcome_and_summarize｜tests/test_routing_telemetry_p2_bdd.py:228｜通過｜資料模式：fake
- WFRT_S02_2｜通過｜預期：所有違規寫入一律回 exit 2 且既有目標檔 SHA-256 零變動；超過 1 MiB 或毀損檔案於 `validate` 回 exit 2、於 `summarize --json` 回報 `state="unknown"`（含 `file_too_large` 等合法 reason）與 exit 2｜關鍵斷言：tests/test_routing_telemetry_p2_bdd.py:565 # AC-ASSERT: WFRT_S02_2 所有路徑穿越、/tmp、symlink 與授權邊界外寫入必須回傳 exit 2 且原檔 SHA-256 零變動｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p2.md｜紅燈 commit 589e143767c46518dd9371a0c9b69f9a7cbe8c09｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys｜AssertionError｜None != 'record-outcome' : [path:dotdot_traversal] expected command='record-outcome', got {'gate': 'l0-routing-telemetry', 'command': None, 'ok': False, 'schema…
    - 測試 test_routing_telemetry_p2_bdd.RoutingTelemetryP2BddTests::test_WFRT_S02_2_rejects_path_escape_oversize_downgrade_and_forbidden_keys｜tests/test_routing_telemetry_p2_bdd.py:493｜通過｜資料模式：fake
- WFRT_S03_1｜通過｜預期：合規呼叫回 exit 0，產生 `request.md`、`progress.md` 與含 `task_id=<topic>` 之 `<run-dir>/routing-telemetry.jsonl`；違規呼叫回非 0 且不遺留半成品 `routing-telemetry.jsonl`｜關鍵斷言：tests/test_routing_telemetry_p3_bdd.py:161 # AC-ASSERT: WFRT_S03_1 合規呼叫 init-run.sh --triage-input 與 --adopted-route 回 exit 0 並寫入合法 triage 遙測｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p3.md｜紅燈 commit e4b2e32990fdc626e7d07b1ba8b11fd542f4291f｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests::test_WFRT_S03_1_init_run_records_triage_and_rejects_invalid_without_partial｜AssertionError｜1 != 0 : init-run.sh (normal A) failed:
    - 測試 test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests::test_WFRT_S03_1_init_run_records_triage_and_rejects_invalid_without_partial｜tests/test_routing_telemetry_p3_bdd.py:112｜通過｜資料模式：fake
- WFRT_S03_2｜通過｜預期：回 exit 0，產生合規 `request.md` 與 `progress.md`，且不預先建立空的 `routing-telemetry.jsonl`｜關鍵斷言：tests/test_routing_telemetry_p3_bdd.py:403 # AC-ASSERT: WFRT_S03_2 不帶新旗標執行 init-run.sh 時維持原產物並不得預建空的 routing-telemetry.jsonl｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_routing_telemetry_p3_bdd.RoutingTelemetryP3BddTests::test_WFRT_S03_2_init_run_without_new_flags_is_backward_compatible｜tests/test_routing_telemetry_p3_bdd.py:370｜通過｜資料模式：fake
- WFRT_S04_1｜通過｜預期：(1)(2) 回 exit 0 且審查包 `### 路由遙測` 標 `unavailable`；(3) 落盤 `breaker`（`executed_abort=false`）與 `outcome`，於 `<<<審查包結束>>>` 前嵌入 `### 路由遙測` 統計摘要（`should_trip=true` 亦不中止審查包產出）並通過 `check-artifacts.sh review-pack`｜關鍵斷言：tests/test_routing_telemetry_p4_bdd.py:295 # AC-ASSERT: WFRT_S04_1 情境(1) 未傳遙測旗標回 exit 0 且審查包於 <<<審查包結束>>> 前呈現 unavailable 並通過 check-artifacts.sh｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p4.md｜紅燈 commit 2cefe76fa60775bed4edb39165382f043ceced78｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_1_pre_audit_four_states_breaker_outcome_and_review_pack｜AssertionError｜'### 路由遙測' not found in '# Review Pack: M1 (Round 1)\n\n## 審查範圍\n- 目標里程碑：M1（第 1 輪）\n- 工作目錄：/Users/eason/playground/workflow-rt-p4/.scratch/wfrt-s04-1-086e47d3/s…
    - 測試 test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_1_pre_audit_four_states_breaker_outcome_and_review_pack｜tests/test_routing_telemetry_p4_bdd.py:261｜通過｜資料模式：fake
- WFRT_S04_2｜通過｜預期：明確指定之四類違規遙測皆 fail-closed 回 exit 2；`pre-audit.sh --fixture-only` 維持 exit 0｜關鍵斷言：tests/test_routing_telemetry_p4_bdd.py:515 # AC-ASSERT: WFRT_S04_2 明確指定毀損、越界（含 ..、tmp 與 symlink）、降級或 executed_abort=true 遙測檔皆 fail-closed 回 exit 2｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p4.md｜紅燈 commit 2cefe76fa60775bed4edb39165382f043ceced78｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_2_pre_audit_fail_closed_invalid_telemetry_and_fixture_only｜AssertionError｜1 != 2 : [corrupt_jsonl] expected fail-closed exit 2, got 1
    - 測試 test_routing_telemetry_p4_bdd.RoutingTelemetryP4BddTests::test_WFRT_S04_2_pre_audit_fail_closed_invalid_telemetry_and_fixture_only｜tests/test_routing_telemetry_p4_bdd.py:453｜通過｜資料模式：fake
- WFRT_S05_1｜通過｜預期：`routing-telemetry.jsonl`、`review-pack.md`（`### 路由遙測`）與 `summarize --json` 於同一快照下之 `event_count`、`task_count`、雙路由分佈、`breaker_recommend_count`、`downgrade_violations=0`、`executed_abort_all_false=true` 完全一致；新操作手冊完整存在｜關鍵斷言：tests/test_routing_telemetry_p5_bdd.py:325 # AC-ASSERT: WFRT_S05_1 JSONL、review-pack.md 與 summarize --json 同一快照數值完全一致且通過 check-artifacts.sh｜紅燈證據：/Users/eason/playground/workflow-records/routing-telemetry/red-p5.md｜紅燈 commit b95431062fe7faf2a7c2eb58aef948cac87fc17a｜規格雜湊 cf73e82bd600398a497ee7068b1a6372a9adb6d7｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p5_bdd.RoutingTelemetryP5BddTests::test_WFRT_S05_1_e2e_daily_loop_consistency_and_manual_doc｜AssertionError｜False is not true : missing operation manual at /Users/eason/playground/workflow-rt-p5/teamwork-workflow/skill/docs/routing-telemetry.md
    - 測試 test_routing_telemetry_p5_bdd.RoutingTelemetryP5BddTests::test_WFRT_S05_1_e2e_daily_loop_consistency_and_manual_doc｜tests/test_routing_telemetry_p5_bdd.py:196｜通過｜資料模式：fake
- WFRT_S05_2｜通過｜預期：四項既有關卡全數回傳 exit 0，`SKILL.md`／`artifacts.md`／`roles.md` 未超限且既有純領域 AST 守門無回歸｜關鍵斷言：tests/test_routing_telemetry_p5_bdd.py:434 # AC-ASSERT: WFRT_S05_2 既有文件大小、Agent 中立性與 L0 triage/breaker 四項守門全數通過 exit 0｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_routing_telemetry_p5_bdd.RoutingTelemetryP5BddTests::test_WFRT_S05_2_quality_gates_and_l0_regressions｜tests/test_routing_telemetry_p5_bdd.py:421｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
