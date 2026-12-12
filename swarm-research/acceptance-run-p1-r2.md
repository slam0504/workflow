# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 11 個（規格共 11 個案例，核准例外 0 個）：通過 11 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_swarm_research_bdd.py tests
- 開始：2026-12-12T15:53:43.690+08:00
- 結束：2026-12-12T15:54:22.406+08:00
- 測試指令結束碼：0
- HEAD：60ec4ab945d86ee26a43aeb49183782e8061bd6e
- 規格：docs/acceptance/swarm-research.md
- 規格雜湊：d908b3bc43d734a84bfef28ef20e550f8d33db6d
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e51f3325bf662f9a2199145ea9eca1ab5c89b46d
- ac_trace.py 所在 commit：60ec4ab945d86ee26a43aeb49183782e8061bd6e
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p1/.scratch/ac-runs/0bc18a21

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_swarm_research_bdd.py | 40 +++++++++++++++++++++++++++++++++++++---
     1 file changed, 37 insertions(+), 3 deletions(-)

### 以 fake 通過

- SWARM_S01_1｜通過｜預期：忽略空行與 `#` 註解解析 3 項任務；透過 mock CLI 計時／鎖檔確認同時執行數不超過 `2` 且確實發生並行；預設套用 `--tier fast`；各子報告寫入 `--output-dir`、彙整產出 `--output` 並通過 `check-artifacts.sh research-synthesis`；成功後清除暫存 prompt、不改動工作目錄並回傳 exit `0`｜關鍵斷言：tests/test_swarm_research_bdd.py:348 # AC-ASSERT: SWARM_S01_1 invoke-swarm.sh exists and is executable｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S01_1_plaintext_tasks_bounded_parallel_and_synthesis｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/invoke-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S01_1_plaintext_tasks_bounded_parallel_and_synthesis｜tests/test_swarm_research_bdd.py:341｜通過｜資料模式：fake
- SWARM_S01_2｜通過｜預期：正確解析 JSON 陣列與含 `tasks` 鍵之物件並派發所有子任務；傳入 `--tier lite` 時確實以 `lite` 對應模型呼叫 mock CLI；彙整報告含所有子任務章節與證據；執行過程設定 `PYTHONDONTWRITEBYTECODE=1` 不產生 `__pycache__`；回傳 exit `0`｜關鍵斷言：tests/test_swarm_research_bdd.py:447 # AC-ASSERT: SWARM_S01_2 invoke-swarm.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S01_2_json_tasks_and_lite_tier_no_pycache｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/invoke-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S01_2_json_tasks_and_lite_tier_no_pycache｜tests/test_swarm_research_bdd.py:440｜通過｜資料模式：fake
- SWARM_S01_3｜通過｜預期：`--dry-run` 於無外部 CLI 的乾淨 `PATH` 下回傳 exit `0`、輸出 `[DRY-RUN]` 摘要（含任務數、並行上限、等級、各子任務調度預覽）且不建立 `--output-dir` 或 `--output`；空清單、非正整數 `--max-parallel`、缺必填參數或含 `..`／`/` 路徑穿越字元之任務 ID 回傳 exit `1`；缺 `roles.conf` 回傳 exit `2`；缺外部 CLI 回傳 exit `3`｜關鍵斷言：tests/test_swarm_research_bdd.py:557 # AC-ASSERT: SWARM_S01_3 invoke-swarm.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S01_3_dry_run_zero_disk_and_error_exit_codes｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/invoke-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S01_3_dry_run_zero_disk_and_error_exit_codes｜tests/test_swarm_research_bdd.py:550｜通過｜資料模式：fake
- SWARM_S02_1｜通過｜預期：任一違規參數皆回傳 exit `4` 且 stderr 含護欄違規錯誤訊息，不啟動子任務亦不建立輸出檔｜關鍵斷言：tests/test_swarm_research_bdd.py:788 # AC-ASSERT: SWARM_S02_1 invoke-swarm.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S02_1_cli_guardrail_blocks_writable_and_resume_flags｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/invoke-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S02_1_cli_guardrail_blocks_writable_and_resume_flags｜tests/test_swarm_research_bdd.py:781｜通過｜資料模式：fake
- SWARM_S02_2｜通過｜預期：`lib/wf-dispatch.sh` 護欄攔截並使 `invoke-swarm.sh` 傳播 exit `4`；清除暫存 prompt 檔；目標 git 工作目錄 `git status --porcelain` 維持空白｜關鍵斷言：tests/test_swarm_research_bdd.py:847 # AC-ASSERT: SWARM_S02_2 invoke-swarm.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S02_2_adapter_guardrail_blocks_and_cleans_temp_prompts｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/invoke-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S02_2_adapter_guardrail_blocks_and_cleans_temp_prompts｜tests/test_swarm_research_bdd.py:840｜通過｜資料模式：fake
- SWARM_S03_1｜通過｜預期：回傳 exit `5`；每個子任務皆產生獨立唯一且非空的 prompt 檔（不覆蓋輸出目錄內既有同名檔案或 symlink 目標）；輸出含每項子任務的 `[HOST-SUBTASK]` prompt 路徑、目標輸出路徑與 `--synthesize-only` 執行指引｜關鍵斷言：tests/test_swarm_research_bdd.py:924 # AC-ASSERT: SWARM_S03_1 invoke-swarm.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S03_1_unverified_cli_degrades_exit5_with_unique_prompts｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/invoke-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S03_1_unverified_cli_degrades_exit5_with_unique_prompts｜tests/test_swarm_research_bdd.py:917｜通過｜資料模式：fake
- SWARM_S03_2｜通過｜預期：當 `--output-dir` 具備所有子任務非空報告時，`--synthesize-only` 彙整產出 `--output`、通過 `check-artifacts.sh research-synthesis` 並回傳 exit `0`；若缺少任一子報告或某子報告為空檔則回傳 exit `1` 且 stderr 指出缺漏任務｜關鍵斷言：tests/test_swarm_research_bdd.py:1002 # AC-ASSERT: SWARM_S03_2 invoke-swarm.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S03_2_synthesize_only_collects_or_rejects_missing_subreports｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/invoke-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S03_2_synthesize_only_collects_or_rejects_missing_subreports｜tests/test_swarm_research_bdd.py:995｜通過｜資料模式：fake
- SWARM_S04_1｜通過｜預期：`WORKFLOW_LANG=zh-TW` 輸出含「用法」不含 `Usage:`、`WORKFLOW_LANG=en` 輸出含 `Usage:` 不含「用法」，兩種語系皆完整列出 `--workdir`、`--tasks`、`--output-dir`、`--output`、`--max-parallel`、`--tier`、`--synthesize-only`、`--dry-run`；傳入 `--unknown-opt` 於 `zh-TW` 下向 stderr 印出含「用法」的訊息並回傳 exit `1`｜關鍵斷言：tests/test_swarm_research_bdd.py:1100 # AC-ASSERT: SWARM_S04_1 invoke-swarm.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S04_1_bilingual_help_and_unknown_option_stderr｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/invoke-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S04_1_bilingual_help_and_unknown_option_stderr｜tests/test_swarm_research_bdd.py:1093｜通過｜資料模式：fake
- SWARM_S04_2｜通過｜預期：`check-artifacts.sh research-synthesis` 接受含 4 個固定章節且非空的彙整報告、拒絕缺任一章節或章節為空的檔案；`invoke-planner.sh --research <file>` 在 `--dry-run` 輸出 `[DRY-RUN] research:`，實跑時於 Planner prompt 帶入調研報告路徑、行數與「客觀事實與方案選項參考、最終架構決策由 Planner 獨立裁定」指示，且不破壞既有 `--context` 行為｜關鍵斷言：tests/test_swarm_research_bdd.py:1176 # AC-ASSERT: SWARM_S04_2 check-artifacts.sh research-synthesis accepts valid 4-section report｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S04_2_check_artifacts_and_invoke_planner_research_handoff｜AssertionError｜1 != 0 :
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S04_2_check_artifacts_and_invoke_planner_research_handoff｜tests/test_swarm_research_bdd.py:1146｜通過｜資料模式：fake
- SWARM_S05_1｜通過｜預期：四份文件涵蓋前置平行探勘之觸發條件、`invoke-swarm.sh` 呼叫與 `exit 5` 降級、輸入任務清單與 `research-synthesis.md` 結構、以及銜接 `invoke-planner.sh --research`；`workflow-qa/doc-size-gate.sh --ci` 與 `workflow-qa/check-agent-neutrality.sh --ci` 皆以 exit `0` 通過｜關鍵斷言：tests/test_swarm_research_bdd.py:1323 # AC-ASSERT: SWARM_S05_1 teamwork-workflow doc exists and documents invoke-swarm.sh and research-synthesis｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S05_1_docs_synced_and_quality_gates_pass｜AssertionError｜'invoke-swarm.sh' not found in '# teamwork-workflow\n\n跨 AI Agent 通用的多 Agent 自主協作工作流，採**宿主中立（Agent-Agnostic）＋ 角色解耦**：\n\n- **規劃（Planner）**：透過 [invoke-planner.sh…
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S05_1_docs_synced_and_quality_gates_pass｜tests/test_swarm_research_bdd.py:1314｜通過｜資料模式：fake
- SWARM_S05_2｜通過｜預期：`invoke-swarm.sh` 與 `test-swarm.sh` 不含 `<<`（here-doc／here-string）；`/bin/bash -n`、`shellcheck -S warning`（若已安裝）、`tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-swarm.sh`、`teamwork-workflow/tests/selftest.sh` 與 `teamwork-workflow/tests/test-entries.sh` 均以 exit `0` 通過，且 `tests/run-all.sh` 已註冊 `teamwork-workflow/tests/test-swarm.sh`｜關鍵斷言：tests/test_swarm_research_bdd.py:1358 # AC-ASSERT: SWARM_S05_2 test-swarm.sh and invoke-swarm.sh exist and test-swarm.sh is executable｜紅燈證據：/Users/eason/playground/workflow-records/swarm-research/red-p1.md｜紅燈 commit 5d742b637b9282313c609c81578bc4aa579d1863｜規格雜湊 d908b3bc43d734a84bfef28ef20e550f8d33db6d｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S05_2_test_swarm_registered_static_checks_and_suites｜AssertionError｜False is not true : missing test script: /Users/eason/playground/workflow-p1/teamwork-workflow/tests/test-swarm.sh
    - 測試 test_swarm_research_bdd.SwarmResearchBddTests::test_SWARM_S05_2_test_swarm_registered_static_checks_and_suites｜tests/test_swarm_research_bdd.py:1351｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
