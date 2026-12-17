# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（6 個）：SBX_S03_1、SBX_S03_2、SBX_S04_1、SBX_S04_2、SBX_S04_3、SBX_S04_4
- 必驗案例 6 個（指定共 6 個案例，核准例外 0 個；規格共 15 個案例）：通過 6 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_sandbox_subtask_compat_p3_bdd.py' tests
- 開始：2026-12-17T16:50:10.533+08:00
- 結束：2026-12-17T16:50:16.555+08:00
- 測試指令結束碼：0
- HEAD：4b6e4cffe55be82eb4e0fb89bc59095594feda53
- 規格：docs/acceptance/sandbox-subtask-compat.md
- 規格雜湊：5e12ed0224d868d4796699d4b3a45deb2e2876e8
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p3/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：4b6e4cffe55be82eb4e0fb89bc59095594feda53
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p3/.scratch/ac-runs/c21f3dde

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 26eced83f9c9144f9e07fd961fac5cef4d37c97e 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_sandbox_subtask_compat_p3_bdd.py | 116 ++++++++++++++++++++++++++++
     1 file changed, 116 insertions(+)

### 以 fake 通過

- SBX_S03_1｜通過｜預期：`--dry-run` 回傳 `0` 並印出 `[DRY-RUN] mode: plan`；正式執行回傳 `0`，送出的審計 prompt 明確標示規劃與評估審查（Plan Audit）、要求核對 `request.md`/`milestones.md`/`review-pack.md`、重大三條件、領域盲點與未驗證外部路徑誠實揭露，且明確指示不檢查程式碼實作完成度；產出報告通過 `check-artifacts.sh audit`｜關鍵斷言：tests/test_sandbox_subtask_compat_p3_bdd.py:240 # AC-ASSERT: SBX_S03_1 --mode plan --dry-run 應回傳 0 並印出 plan 與 review-pack｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p3.md｜紅燈 commit 26eced83f9c9144f9e07fd961fac5cef4d37c97e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S03_1_auditor_mode_plan_dry_run_and_full_audit｜AssertionError｜1 != 0 : Usage: invoke-auditor.sh [OPTIONS]
    - 測試 test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S03_1_auditor_mode_plan_dry_run_and_full_audit｜tests/test_sandbox_subtask_compat_p3_bdd.py:186｜通過｜資料模式：fake
- SBX_S03_2｜通過｜預期：`--mode plan` 未傳 `--review-pack`、搭配 `--confirm-round`、或 `--round 0` / `--round abc` 時皆回傳結束碼 `1` 並於 stderr 指出原因；`WORKFLOW_LANG=en` 與 `WORKFLOW_LANG=zh-TW` 下 `invoke-auditor.sh --help` 皆列出 `plan` 模式｜關鍵斷言：tests/test_sandbox_subtask_compat_p3_bdd.py:349 # AC-ASSERT: SBX_S03_2 雙語 --help 應回傳 0 且列出 plan 模式｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p3.md｜紅燈 commit 26eced83f9c9144f9e07fd961fac5cef4d37c97e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S03_2_auditor_mode_plan_invalid_args_and_bilingual_help｜AssertionError｜'plan' not found in '用法：invoke-auditor.sh [選項]\n\n呼叫 teamwork-workflow 的獨立唯讀審計者（auditor）。\n\n選項：\n --mode <milestone|final> 審計模式（必填）\n --workdir <dir> 目標工作目錄（必填…
    - 測試 test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S03_2_auditor_mode_plan_invalid_args_and_bilingual_help｜tests/test_sandbox_subtask_compat_p3_bdd.py:336｜通過｜資料模式：fake
- SBX_S04_1｜通過｜預期：未設定時 `--dry-run` 預設 `inline-budget` 仍為 `8192`（Planner 為 `16384`）；`roles.conf` 設 `inline_budget=32768` 或設 `WORKFLOW_INLINE_BUDGET` 時自動套用（CLI `--inline-budget` 最高優先）並將 `CHECKLIST` 內嵌至 prompt；當位於 `--workdir` 外的輸入檔因超預算未能內嵌時，stderr 輸出跨目錄讀取提醒且不阻斷執行｜關鍵斷言：tests/test_sandbox_subtask_compat_p3_bdd.py:494 # AC-ASSERT: SBX_S04_1 未覆寫時預設 inline-budget 應維持 Auditor 8192 與 Planner 16384｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p3.md｜紅燈 commit 26eced83f9c9144f9e07fd961fac5cef4d37c97e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S04_1_inline_budget_override_checklist_inlining_and_external_file_warning｜AssertionError｜'[DRY-RUN] inline-budget: 32768' not found in '[DRY-RUN] mode: final\n[DRY-RUN] confirm-round: 0\n[DRY-RUN] workdir: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw8000…
    - 測試 test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S04_1_inline_budget_override_checklist_inlining_and_external_file_warning｜tests/test_sandbox_subtask_compat_p3_bdd.py:427｜通過｜資料模式：fake
- SBX_S04_2｜通過｜預期：(1) `### [阻塞]` 純分類標題下接多條皆含結構化證據之 `- ` 清單，以及 `### [阻塞] <問題>` 下接 `- 位置：scripts/foo.sh:42` 子清單時，回傳 `0`；(2) 分類標題下任一條阻塞清單缺證據、分類標題下無阻塞項卻判 `需修正`、或 `### [阻塞] <問題>` 後緊接 `- [建議] ...（scripts/ok.sh:10）` 時，皆回傳 `1`，且 stderr 保留 `missing structured evidence` 並印出兩種合法證據格式範例｜關鍵斷言：tests/test_sandbox_subtask_compat_p3_bdd.py:657 # AC-ASSERT: SBX_S04_2 合規 A：純 ### [阻塞] 分類標題下各清單項皆有結構化證據應回傳 0｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p3.md｜紅燈 commit 26eced83f9c9144f9e07fd961fac5cef4d37c97e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S04_2_check_artifacts_audit_category_blocking_heading_sublist_and_evidence_examples｜AssertionError｜1 != 0 : Error: audit blocking heading at line 13 missing structured evidence (file:line/#L<n> or labeled command + exit code): ### [阻塞]
    - 測試 test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S04_2_check_artifacts_audit_category_blocking_heading_sublist_and_evidence_examples｜tests/test_sandbox_subtask_compat_p3_bdd.py:619｜通過｜資料模式：fake
- SBX_S04_3｜通過｜預期：當預先存在舊版正式 `$OUTPUT`（內容為 `prior`）且 mock CLI 輸出不合規內容導致 `check-artifacts.sh` 失敗時，兩支腳本皆回傳非 `0`、原 `$OUTPUT` 內容維持 `prior` 不變、未通過之原始輸出完整保留於 `${OUTPUT}.rejected`，且 stderr 印出 `.rejected` 檔案路徑｜關鍵斷言：tests/test_sandbox_subtask_compat_p3_bdd.py:792 # AC-ASSERT: SBX_S04_3 Auditor 驗證失敗應回傳非 0、不覆寫 prior、並保留 .rejected 且於 stderr 印出路徑｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p3.md｜紅燈 commit 26eced83f9c9144f9e07fd961fac5cef4d37c97e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S04_3_rejected_candidate_preserved_without_overwriting_prior_output｜AssertionError｜False is not true : missing rejected file: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmpg3g28igm/audit-out.md.rejected
    - 測試 test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S04_3_rejected_candidate_preserved_without_overwriting_prior_output｜tests/test_sandbox_subtask_compat_p3_bdd.py:740｜通過｜資料模式：fake
- SBX_S04_4｜通過｜預期：Planner prompt 明確包含 `# Milestones:` 首行範例與禁止將四個 `##` 章節升為 `#` 之規則；當 mock Planner 輸出四個單井號 `# 規劃總覽`／`# 介面契約與共用規範`／`# 里程碑清單`／`# 平行工作軌與風險控管` 與 `## M1:`（程式碼區塊內含 `# comment`）時，`invoke-planner.sh` 自動正規化標題層級（程式碼區塊與內文不變）並通過 `check-artifacts.sh milestones` 回傳 `0`；若缺任一固定章節仍回傳非 `0` 並保留 `${OUTPUT}.rejected`｜關鍵斷言：tests/test_sandbox_subtask_compat_p3_bdd.py:907 # AC-ASSERT: SBX_S04_4 Planner prompt 應包含 # Milestones: 骨架範例並禁止將四個 ## 章節升為單井號 #｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p3.md｜紅燈 commit 26eced83f9c9144f9e07fd961fac5cef4d37c97e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S04_4_planner_prompt_h1_header_and_pure_h1_to_h2_normalization｜AssertionError｜'# Milestones:' not found in '你是 Teamwork 工作流的資深技術架構師（Planner，嚴格唯讀）。\n請閱讀以下檔案，並在目標工作目錄（/var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmpx15kxy6z/workdir）內唯讀查…
    - 測試 test_sandbox_subtask_compat_p3_bdd.SandboxSubtaskCompatP3BddTests::test_SBX_S04_4_planner_prompt_h1_header_and_pure_h1_to_h2_normalization｜tests/test_sandbox_subtask_compat_p3_bdd.py:833｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
