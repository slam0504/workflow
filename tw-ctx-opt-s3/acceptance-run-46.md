# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 5 個（規格共 5 個案例，核准例外 0 個）：通過 5 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_tw_ctx_opt_s3_bdd.py tests
- 開始：2026-12-11T23:16:09.382+08:00
- 結束：2026-12-11T23:16:37.334+08:00
- 測試指令結束碼：0
- HEAD：87149bb21c47fb2b413db5ca136081b48ceb9937
- 規格：docs/acceptance/tw-ctx-opt-s3.md
- 規格雜湊：4a0332a3b78019c65de05ea8ebb403180776081e
- 核准紀錄版本：v1
- Python 版本：3.15.2
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e51f3325bf662f9a2199145ea9eca1ab5c89b46d
- ac_trace.py 所在 commit：87149bb21c47fb2b413db5ca136081b48ceb9937
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow/.scratch/ac-runs/33dda2b2

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit e4fee33e2bc5f08746d4b9199892e53d505d4148 不是 HEAD 的祖先；經 squash commit 87149bb21c47fb2b413db5ca136081b48ceb9937（Phase tw-ctx-opt-s3-p1、Reviewed-SHA dc81c517f23a3234239c3ee2ba50f2d894c4fef3）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同

### 以 fake 通過

- TWS3_S01_1｜通過｜預期：帶 `--alert-only` 執行三種正常狀態皆回傳 exit `0` 且 **stdout 與 stderr 均完全為空**；不帶 `--alert-only` 時仍維持原行為（`FRESH` 印出 `FRESH:`、`done`／`waiting-handover` 印出 `OK:` 並回傳 exit `0`）｜關鍵斷言：tests/test_tw_ctx_opt_s3_bdd.py:116 # AC-ASSERT: TWS3_S01_1 check-stale.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s3/red-p1.md｜紅燈 commit e4fee33e2bc5f08746d4b9199892e53d505d4148｜規格雜湊 4a0332a3b78019c65de05ea8ebb403180776081e｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S01_1_check_stale_alert_only_silent_normal_states｜AssertionError｜1 != 0 : running failed with --alert-only: stderr='Unexpected argument: --alert-only\nUsage: /Users/eason/playground/workflow-s3-p1/teamwork-workflow/skill/scri…
    - 測試 test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S01_1_check_stale_alert_only_silent_normal_states｜tests/test_tw_ctx_opt_s3_bdd.py:109｜通過｜資料模式：fake
- TWS3_S01_2｜通過｜預期：逾時之 `running` `progress.md` 帶 `--alert-only --max-minutes 20` 回傳 exit `1`、stdout 為空且 stderr 含 `STALE:`；缺檔、空檔、非數字 `--max-minutes` 或非法時間戳回傳 exit `2` 並於 stderr 印錯誤；`--max-minutes` 缺值或未知選項回傳 exit `1` 並於 stderr 印用法錯誤｜關鍵斷言：tests/test_tw_ctx_opt_s3_bdd.py:224 # AC-ASSERT: TWS3_S01_2 stale running progress returns exit 1 with empty stdout and STALE: in stderr｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s3/red-p1.md｜紅燈 commit e4fee33e2bc5f08746d4b9199892e53d505d4148｜規格雜湊 4a0332a3b78019c65de05ea8ebb403180776081e｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S01_2_check_stale_alert_only_stale_and_errors｜AssertionError｜'STALE:' not found in 'Unexpected argument: --alert-only\nUsage: /Users/eason/playground/workflow-s3-p1/teamwork-workflow/skill/scripts/check-stale.sh <progress…
    - 測試 test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S01_2_check_stale_alert_only_stale_and_errors｜tests/test_tw_ctx_opt_s3_bdd.py:189｜通過｜資料模式：fake
- TWS3_S02_1｜通過｜預期：三檔均明確規範「事件驅動為主＋單次條件逾時防呆（收到子代理回覆即取消）」與僅於 `check-stale.sh --alert-only` 回傳 exit `1`（`STALE`）時喚醒 Sentinel，並保留週期／交接點被動巡檢之宿主降級策略；不再將「固定每 10 分鐘喚醒主 session 輪詢」列為首選預設｜關鍵斷言：tests/test_tw_ctx_opt_s3_bdd.py:298 # AC-ASSERT: TWS3_S02_1 patrol doc exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s3/red-p1.md｜紅燈 commit e4fee33e2bc5f08746d4b9199892e53d505d4148｜規格雜湊 4a0332a3b78019c65de05ea8ebb403180776081e｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S02_1_event_driven_patrol_docs_synced｜AssertionError｜'事件驅動' not found in '---\nname: teamwork-workflow\ndescription: >-\n Agent-agnostic multi-agent autonomous teamwork workflow for large,\n multi-milestone engine…
    - 測試 test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S02_1_event_driven_patrol_docs_synced｜tests/test_tw_ctx_opt_s3_bdd.py:283｜通過｜資料模式：fake
- TWS3_S02_2｜通過｜預期：三檔均一致載明四項觸發條件：每完成 **3–4 個輕量里程碑**、累計派發 **> 8 次子任務**（或超過 8 次）、單一里程碑退回 **≥ 2 輪**、或宿主回報 context 使用率 **> 55%**；且三檔皆不再殘留舊版固定門檻（「每完成 2 個里程碑」、「>6 次」／「超過 6 次」、「超過 3 輪」／「>3 輪」）｜關鍵斷言：tests/test_tw_ctx_opt_s3_bdd.py:346 # AC-ASSERT: TWS3_S02_2 succession doc exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s3/red-p1.md｜紅燈 commit e4fee33e2bc5f08746d4b9199892e53d505d4148｜規格雜湊 4a0332a3b78019c65de05ea8ebb403180776081e｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S02_2_context_aware_self_succession_docs_synced｜AssertionError｜False is not true : SKILL.md missing 3–4 lightweight milestones threshold
    - 測試 test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S02_2_context_aware_self_succession_docs_synced｜tests/test_tw_ctx_opt_s3_bdd.py:327｜通過｜資料模式：fake
- TWS3_S03_1｜通過｜預期：`workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`teamwork-workflow/tests/selftest.sh`、`teamwork-workflow/tests/test-entries.sh`、`/bin/bash -n` 與 `shellcheck -S warning`（對 `check-stale.sh`）全數以 exit `0` 通過，且 `check-stale.sh` 不含 `<<`｜關鍵斷言：tests/test_tw_ctx_opt_s3_bdd.py:392 # AC-ASSERT: TWS3_S03_1 check-stale.sh contains no here-doc or here-string (<<)｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_tw_ctx_opt_s3_bdd.TwCtxOptS3BddTests::test_TWS3_S03_1_quality_gates_static_checks_and_suites｜tests/test_tw_ctx_opt_s3_bdd.py:382｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
