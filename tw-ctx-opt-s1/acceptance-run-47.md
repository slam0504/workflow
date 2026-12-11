# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 13 個（規格共 13 個案例，核准例外 0 個）：通過 13 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_tw_ctx_opt_s1_bdd.py tests
- 開始：2026-12-11T17:58:26.638+08:00
- 結束：2026-12-11T17:58:58.569+08:00
- 測試指令結束碼：0
- HEAD：44d9d5ae3ea8edaae19b4c4e29f520f257d2f644
- 規格：docs/acceptance/tw-ctx-opt-s1.md
- 規格雜湊：aa06c6abba2a0d38699f2751e21401c76a9b544d
- 核准紀錄版本：v1
- Python 版本：3.15.2
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e51f3325bf662f9a2199145ea9eca1ab5c89b46d
- ac_trace.py 所在 commit：44d9d5ae3ea8edaae19b4c4e29f520f257d2f644
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow/.scratch/ac-runs/bbdf44b3

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e 不是 HEAD 的祖先；經 squash commit 327dc216ba3b8668eeb237e4a8ba38d9f5567bdf（Phase tw-ctx-opt-s1-p1、Reviewed-SHA 87d73a350a5ba0dc6120f9e5df84088b3b072d7f）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同

### 以 fake 通過

- TWS1_S01_1｜通過｜預期：結束碼 `0`；輸出檔包含 `# Milestone Slice: M2`、原始檔路徑與行數、`## 介面契約與共用規範`、`### M2:` 完整區段、對應 `AC-2`、`## 邊界條件與限制`，最後非空行為 `<<<切片結束>>>`；且**不包含** `### M1:`、`### M3:` 與非對應的 `AC-1`、`AC-3`｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:223 # AC-ASSERT: TWS1_S01_1 slice-milestone.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S01_1_slice_milestone_normal｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1-v2/teamwork-workflow/skill/scripts/slice-milestone.sh
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S01_1_slice_milestone_normal｜tests/test_tw_ctx_opt_s1_bdd.py:216｜通過｜資料模式：fake
- TWS1_S01_2｜通過｜預期：指定 `M1` 時不誤匹配 `### M10:` 或 `### M1.5:`；指定 `M2.5` 時精準切出 `### M2.5:` 區段；當目標里程碑未填 `- **對應驗收標準**` 且有提供 `--request` 時，回退附上完整 `## 可驗證驗收標準` 區段｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:332 # AC-ASSERT: TWS1_S01_2 slice-milestone.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S01_2_prefix_half_number_and_ac_fallback｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1-v2/teamwork-workflow/skill/scripts/slice-milestone.sh
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S01_2_prefix_half_number_and_ac_fallback｜tests/test_tw_ctx_opt_s1_bdd.py:325｜通過｜資料模式：fake
- TWS1_S01_3｜通過｜預期：缺 `--milestones`/`--milestone`/`--output`、輸入檔不存在、或指定不存在的 `M99` 時，結束碼為 `1`、stderr 印出明確錯誤訊息，且不建立或殘留 `--output` 檔案｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:435 # AC-ASSERT: TWS1_S01_3 slice-milestone.sh exists (avoids exit 127 false red)｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S01_3_invalid_args_missing_file_and_unknown_id｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1-v2/teamwork-workflow/skill/scripts/slice-milestone.sh
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S01_3_invalid_args_missing_file_and_unknown_id｜tests/test_tw_ctx_opt_s1_bdd.py:428｜通過｜資料模式：fake
- TWS1_S02_1｜通過｜預期：結束碼 `0`；輸出之 `review-pack.md` 通過 `check-artifacts.sh review-pack` 檢核，內含 `## 審查範圍`、`## 純事實清單`、變更檔清單與行數、diff stat、`--verify-cmd` exit 0 與 log 檔路徑，最後非空行為 `<<<審查包結束>>>`｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:497 # AC-ASSERT: TWS1_S02_1 pre-audit.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S02_1_pre_audit_pass_and_review_pack｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1-v2/teamwork-workflow/skill/scripts/pre-audit.sh
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S02_1_pre_audit_pass_and_review_pack｜tests/test_tw_ctx_opt_s1_bdd.py:490｜通過｜資料模式：fake
- TWS1_S02_2｜通過｜預期：修改 `禁止修改檔案`、修改 `允許修改檔案` 之外的追蹤檔、或存在範圍外未追蹤檔時，結束碼皆為 `2`；輸出檔仍通過 `check-artifacts.sh review-pack` 並明確記載 `[硬阻塞:越界修改]` 或 `[硬阻塞:未追蹤殘留檔]` 與確切檔案路徑｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:558 # AC-ASSERT: TWS1_S02_2 pre-audit.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S02_2_pre_audit_blocks_boundary_and_untracked｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1-v2/teamwork-workflow/skill/scripts/pre-audit.sh
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S02_2_pre_audit_blocks_boundary_and_untracked｜tests/test_tw_ctx_opt_s1_bdd.py:551｜通過｜資料模式：fake
- TWS1_S02_3｜通過｜預期：當 `--verify-cmd` 噴出 80 行輸出並以 exit 1 失敗（`--max-log-lines 10`）時，`pre-audit.sh` 回傳 exit `2`；完整 80 行輸出保存於 `--log-dir` 下的 `m<N>-r<R>-verify.log`；`review-pack.md` 標記 `[硬阻塞:驗收指令失敗]`、附 log 絕對路徑且內嵌摘要不超過 10 行輸出｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:1144 # AC-ASSERT: TWS1_S02_3 pre-audit.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S02_3_pre_audit_verify_fail_and_log_truncation｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1-v2/teamwork-workflow/skill/scripts/pre-audit.sh
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S02_3_pre_audit_verify_fail_and_log_truncation｜tests/test_tw_ctx_opt_s1_bdd.py:1137｜通過｜資料模式：fake
- TWS1_S02_4｜通過｜預期：新增行含 `TODO`／`not implemented`／`pytest.mark.skip` 且 repo 有 `git stash` 時，回傳 exit `0`（不因程式碼或測試含關鍵字誤判硬阻斷），於 `review-pack.md` 的 `## 機械檢查紅旗` 列出確切 `檔案:行號` 與 stash 警示；執行前後受檢 repo 的 `git status --porcelain` 完全一致｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:1221 # AC-ASSERT: TWS1_S02_4 pre-audit.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S02_4_pre_audit_red_flags_and_readonly_worktree｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1-v2/teamwork-workflow/skill/scripts/pre-audit.sh
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S02_4_pre_audit_red_flags_and_readonly_worktree｜tests/test_tw_ctx_opt_s1_bdd.py:1214｜通過｜資料模式：fake
- TWS1_S03_1｜通過｜預期：`--dry-run` 輸出顯示 `review-pack`、`slice`、`prev-audit` 與 `inline-budget`；以 mock CLI 實際執行時，送給 Auditor 的 prompt 包含三份附檔路徑、`(N 行)` 行數標註，以及預算內之 `--- BEGIN ... ---` 內嵌內容，且腳本無 `<<`/`<<<`、符合唯讀護欄｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:1361 # AC-ASSERT: TWS1_S03_1 invoke-auditor.sh --dry-run exits 0 and prints new attachment/budget fields｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S03_1_auditor_attachments_and_safe_inlining｜AssertionError｜1 != 0 : Unknown option: --slice
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S03_1_auditor_attachments_and_safe_inlining｜tests/test_tw_ctx_opt_s1_bdd.py:1287｜通過｜資料模式：fake
- TWS1_S03_2｜通過｜預期：傳入 `--inline-budget 0` 或輸入檔大小超過 `--inline-budget 200` 時，prompt 不內嵌超限檔案全文（不含其獨有內容標記與 `--- BEGIN` 區塊），改以「絕對路徑＋`(N 行)`」列出；`invoke-planner.sh` 對 `--request`／`--context` 亦具備相同預算內嵌與超限降級行為｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:1489 # AC-ASSERT: TWS1_S03_2 invoke-auditor.sh with --inline-budget 0 omits file bodies and keeps path + line count｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S03_2_inline_budget_zero_and_overflow_degradation｜AssertionError｜1 != 0 : Unknown option: --slice
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S03_2_inline_budget_zero_and_overflow_degradation｜tests/test_tw_ctx_opt_s1_bdd.py:1417｜通過｜資料模式：fake
- TWS1_S03_3｜通過｜預期：`--review-pack`/`--slice`/`--prev-audit` 指向不存在路徑，或 `--inline-budget abc` / `-1` 時，結束碼為 `1` 且 stderr 印出錯誤；不傳新旗標呼叫仍維持既有行為與回傳碼｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:1637 # AC-ASSERT: TWS1_S03_3 nonexistent attachment flag returns exit 1 with file-not-found error (not Unknown option)｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S03_3_invalid_attachment_or_budget_and_compat｜AssertionError｜'Unknown option' unexpectedly found in 'Unknown option: --review-pack\nUsage: invoke-auditor.sh [OPTIONS]\n\nInvoke the independent read-only auditor for teamwo…
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S03_3_invalid_attachment_or_budget_and_compat｜tests/test_tw_ctx_opt_s1_bdd.py:1594｜通過｜資料模式：fake
- TWS1_S03_4｜通過｜預期：在 `WORKFLOW_LANG=en` 與 `WORKFLOW_LANG=zh-TW` 下執行 `--help` 皆回傳 exit `0`；`invoke-auditor.sh` 列出 `--review-pack`、`--slice`、`--prev-audit`、`--inline-budget`，`invoke-planner.sh` 列出 `--inline-budget`，且無缺失鍵或語系殘留｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:1759 # AC-ASSERT: TWS1_S03_4 en --help exits 0, lists all new flags, and has no CJK characters｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S03_4_bilingual_help_includes_new_flags｜AssertionError｜'--review-pack' not found in 'Usage: invoke-auditor.sh [OPTIONS]\n\nInvoke the independent read-only auditor for teamwork-workflow.\n\nOptions:\n --mode <milest…
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S03_4_bilingual_help_includes_new_flags｜tests/test_tw_ctx_opt_s1_bdd.py:1744｜通過｜資料模式：fake
- TWS1_S04_1｜通過｜預期：三份文件皆明確記載：(1) `slice-milestone.sh` 與 `pre-audit.sh` 前置流程及 `invoke-auditor.sh --slice --review-pack` 用法；(2) 單里程碑審計合併（僅 1 個非 skip 里程碑時直接跑 `--mode final`）；(3) 里程碑數 ≤ 2 且無平行軌時由 Sentinel 兼任編排；且仍保留獨立唯讀與禁止同對話自審規則｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:1807 # AC-ASSERT: TWS1_S04_1 doc contains slice-milestone.sh, pre-audit.sh, and --review-pack｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1-v2.md｜紅燈 commit 4bf551ec1ad6bc9235955e8c9fc700b22763ed7e｜規格雜湊 aa06c6abba2a0d38699f2751e21401c76a9b544d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S04_1_sop_docs_synced_and_anti_self_review_preserved｜AssertionError｜'slice-milestone.sh' not found in '---\nname: teamwork-workflow\ndescription: >-\n Agent-agnostic multi-agent autonomous teamwork workflow for large,\n multi-mi…
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S04_1_sop_docs_synced_and_anti_self_review_preserved｜tests/test_tw_ctx_opt_s1_bdd.py:1793｜通過｜資料模式：fake
- TWS1_S04_2｜通過｜預期：`workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`bash -n`（涵蓋新增與異動 `.sh`）、`teamwork-workflow/tests/test-entries.sh` 與 `teamwork-workflow/tests/selftest.sh` 全數以 exit `0` 通過｜關鍵斷言：tests/test_tw_ctx_opt_s1_bdd.py:1875 # AC-ASSERT: TWS1_S04_2 bash -n syntax check passes for every teamwork script｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_tw_ctx_opt_s1_bdd.TwCtxOptS1BddTests::test_TWS1_S04_2_project_gates_and_existing_tests_pass｜tests/test_tw_ctx_opt_s1_bdd.py:1840｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
