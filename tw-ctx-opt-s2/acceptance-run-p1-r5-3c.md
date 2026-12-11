# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 11 個（規格共 11 個案例，核准例外 0 個）：通過 11 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_tw_ctx_opt_s2_bdd.py tests
- 開始：2026-12-11T22:05:12.481+08:00
- 結束：2026-12-11T22:05:51.783+08:00
- 測試指令結束碼：0
- HEAD：5ea85cb466aa13b84ad20e5f24065e1362eea718
- 規格：docs/acceptance/tw-ctx-opt-s2.md
- 規格雜湊：bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4
- 核准紀錄版本：v1
- Python 版本：3.15.2
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-s2-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e51f3325bf662f9a2199145ea9eca1ab5c89b46d
- ac_trace.py 所在 commit：5ea85cb466aa13b84ad20e5f24065e1362eea718
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-s2-p1/.scratch/ac-runs/8384ca73

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_tw_ctx_opt_s2_bdd.py | 210 ++++++++++++++++++++++++++++++++++++++++
     1 file changed, 210 insertions(+)

### 以 fake 通過

- TWS2_S01_1｜通過｜預期：結束碼 `0`；切片含 `## 命中約束摘要`，保留匹配該里程碑 `允許修改檔案`（含精確路徑、目錄前綴與 glob）及 `*` 全域規則，**不包含**其他無關路徑約束，結尾仍為 `<<<切片結束>>>`｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:242 # AC-ASSERT: TWS2_S01_1 slice-milestone.sh --constraints exits 0｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S01_1_slice_milestone_constraints_filter｜AssertionError｜1 != 0 : stderr: Unknown option: --constraints
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S01_1_slice_milestone_constraints_filter｜tests/test_tw_ctx_opt_s2_bdd.py:213｜通過｜資料模式：fake
- TWS2_S01_2｜通過｜預期：結束碼 `0`；產出之 `review-pack.md` 通過 `check-artifacts.sh review-pack`，內含 `## 命中約束清單` 並列出命中變更路徑與 `*` 之約束（保留 `[ac:...]`／雜湊來源標記），不包含未觸及模組約束｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:508 # AC-ASSERT: TWS2_S01_2 pre-audit.sh --constraints exits 0｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S01_2_pre_audit_constraints_filter_and_review_pack｜AssertionError｜1 != 0 : stdout=
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S01_2_pre_audit_constraints_filter_and_review_pack｜tests/test_tw_ctx_opt_s2_bdd.py:468｜通過｜資料模式：fake
- TWS2_S01_3｜通過｜預期：`slice-milestone.sh` 與 `pre-audit.sh` 傳入不存在之 `--constraints` 路徑時皆回傳 exit `1`、stderr 印出明確錯誤訊息且不建立或殘留 `--output` 檔案｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:564 # AC-ASSERT: TWS2_S01_3 slice-milestone.sh exits 1 for missing --constraints｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S01_3_missing_constraints_fails_safely｜AssertionError｜'Unknown option' unexpectedly found in 'Unknown option: --constraints\nUsage: slice-milestone.sh [OPTIONS]\n\nExtract a minimal context slice for a single miles…
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S01_3_missing_constraints_fails_safely｜tests/test_tw_ctx_opt_s2_bdd.py:533｜通過｜資料模式：fake
- TWS2_S02_1｜通過｜預期：未啟用 RAG／AC 時：`--agent claude --dry-run` 命令含 `--strict-mcp-config`，`--agent codex --dry-run` 命令含 `--ephemeral` 與 `--ignore-user-config`；啟用 RAG 或 AC、或設 `WORKFLOW_DISABLE_MCP_ISOLATION=1` 時，兩者皆**不**附加 `--strict-mcp-config`／`--ignore-user-config`（Codex 仍保留 `--ephemeral`）｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:638 # AC-ASSERT: TWS2_S02_1 claude dry-run without RAG/AC exits 0｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S02_1_mcp_isolation_toggles_with_rag_ac_and_env｜AssertionError｜'--strict-mcp-config' not found in '[DRY-RUN] command: claude -p --permission-mode plan --tools Read\\,Glob\\,Grep --output-format text --no-session-persistence…
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S02_1_mcp_isolation_toggles_with_rag_ac_and_env｜tests/test_tw_ctx_opt_s2_bdd.py:601｜通過｜資料模式：fake
- TWS2_S02_2｜通過｜預期：未設環境變數時 `--agent codex --tier high --dry-run` 仍省略 `-m`（維持向後相容）；設定 `WORKFLOW_CODEX_TIER_FAST=codex-mini` 時 `--tier fast` 產生 `-m codex-mini`；設定 `WORKFLOW_CODEX_TIER_HIGH=-evil` 時遭 `wf-dispatch.sh` 護欄以 exit `4` 阻斷｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:766 # AC-ASSERT: TWS2_S02_2 codex with unset tier env exits 0｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S02_2_codex_tier_env_mapping_and_guardrail｜AssertionError｜'-m codex-mini' not found in '[DRY-RUN] command: codex exec -C /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp946wg6y7/repo -s read-only -o /var/folders/g7…
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S02_2_codex_tier_env_mapping_and_guardrail｜tests/test_tw_ctx_opt_s2_bdd.py:733｜通過｜資料模式：fake
- TWS2_S02_3｜通過｜預期：未傳 `--tier`／`--model` 呼叫 `invoke-auditor.sh --mode milestone --milestone M1 --round 3 --confirm-round --confirm-scope HEAD~1..HEAD --agent claude --dry-run` 時，輸出含 `--model sonnet`（對應 `fast`）；顯式傳 `--tier high` 時為 `--model opus`、傳 `--model custom-m` 時為 `--model custom-m`｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:835 # AC-ASSERT: TWS2_S02_3 confirm-round dry-run without explicit tier/model exits 0｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S02_3_confirm_round_3c_defaults_fast_with_overrides｜AssertionError｜'--model sonnet' not found in '[DRY-RUN] mode: milestone\n[DRY-RUN] confirm-round: 1\n[DRY-RUN] confirm-scope: HEAD~1..HEAD\n[DRY-RUN] workdir: /var/folders/g7/…
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S02_3_confirm_round_3c_defaults_fast_with_overrides｜tests/test_tw_ctx_opt_s2_bdd.py:791｜通過｜資料模式：fake
- TWS2_S03_1｜通過｜預期：四類呼叫皆回傳 exit `0`；`handover` 通過 `check-artifacts.sh handover`、`review-pack` 通過 `check-artifacts.sh review-pack`、`skip` 含 `## 跳過理由`／`## 變更檔案清單`／`## 自核證據`、`constraints` 含 `# Constraints Cache` 與 `(paths: ...)` 範例；腳本本身不含 `<<` 且通過 `/bin/bash -n`｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:859 # AC-ASSERT: TWS2_S03_1 scaffold-artifact.sh exists and is executable｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S03_1_scaffold_artifact_four_kinds_and_static_checks｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-s2-p1/teamwork-workflow/skill/scripts/scaffold-artifact.sh
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S03_1_scaffold_artifact_four_kinds_and_static_checks｜tests/test_tw_ctx_opt_s2_bdd.py:852｜通過｜資料模式：fake
- TWS2_S03_2｜通過｜預期：目標檔已存在且未加 `--force` 時回傳 exit `1`、stderr 印錯誤且原檔位元組不變；加上 `--force` 回傳 exit `0` 並覆寫為新骨架；傳入未知類型（如 `unknown`）或缺參數時回傳 exit `1`｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:959 # AC-ASSERT: TWS2_S03_2 scaffold-artifact.sh exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S03_2_scaffold_artifact_overwrite_protection_and_errors｜AssertionError｜False is not true : missing script: /Users/eason/playground/workflow-s2-p1/teamwork-workflow/skill/scripts/scaffold-artifact.sh
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S03_2_scaffold_artifact_overwrite_protection_and_errors｜tests/test_tw_ctx_opt_s2_bdd.py:952｜通過｜資料模式：fake
- TWS2_S04_1｜通過｜預期：`teamwork-workflow/skill/references/memory-rag.md` 存在且記錄 `constraints.md` 單點快取、`--constraints` 按路徑過濾與唯讀雜湊驗證；`SKILL.md`、`roles.md` 與 `artifacts.md` 明確指向 `memory-rag.md` 與 `scaffold-artifact.sh`；`workflow-qa/neutrality-targets.conf` 已收錄 `teamwork-workflow/skill/references/memory-rag.md`｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:1033 # AC-ASSERT: TWS2_S04_1 references/memory-rag.md exists｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S04_1_memory_rag_doc_links_and_neutrality_target｜AssertionError｜False is not true : missing doc: /Users/eason/playground/workflow-s2-p1/teamwork-workflow/skill/references/memory-rag.md
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S04_1_memory_rag_doc_links_and_neutrality_target｜tests/test_tw_ctx_opt_s2_bdd.py:1026｜通過｜資料模式：fake
- TWS2_S04_2｜通過｜預期：`doc-size-limits.conf` 包含 `roles.md`、`artifacts.md`、`audit-checklist.md`、`runtime-adapters.md`、`memory-rag.md` 全部 5 筆上限設定，且 `/bin/bash workflow-qa/doc-size-gate.sh --ci` 回傳 exit `0`｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:1082 # AC-ASSERT: TWS2_S04_2 doc-size-limits.conf enforces byte limit for every reference doc｜紅燈證據：/Users/eason/playground/workflow-records/tw-ctx-opt-s2/red-p1.md｜紅燈 commit eca9d9f53acd453feea3f0b30ef85ef8e2acf56c｜規格雜湊 bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S04_2_doc_size_limits_covers_all_five_references｜AssertionError｜'teamwork-workflow/skill/references/roles.md=' not found in '# 跨工作流核心規範檔大小上限（單位：bytes）\n# 格式：<repo 相對路徑>=<位元組上限（正整數，最多 12 位）>\n# 說明見 workflow-qa/README.md\n\nte…
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S04_2_doc_size_limits_covers_all_five_references｜tests/test_tw_ctx_opt_s2_bdd.py:1064｜通過｜資料模式：fake
- TWS2_S04_3｜通過｜預期：`workflow-qa/check-agent-neutrality.sh --ci`、`tests/test-adapter.sh`、`teamwork-workflow/tests/selftest.sh` 與 `teamwork-workflow/tests/test-entries.sh` 全數以 exit `0` 通過｜關鍵斷言：tests/test_tw_ctx_opt_s2_bdd.py:1120 # AC-ASSERT: TWS2_S04_3 existing quality gate or regression suite exits 0｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_tw_ctx_opt_s2_bdd.TwCtxOptS2BddTests::test_TWS2_S04_3_existing_quality_gates_and_suites_pass｜tests/test_tw_ctx_opt_s2_bdd.py:1093｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
