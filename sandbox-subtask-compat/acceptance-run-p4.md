# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 15 個（規格共 15 個案例，核准例外 0 個）：通過 15 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_sandbox_subtask_compat_*_bdd.py' tests
- 開始：2026-12-17T18:08:48.240+08:00
- 結束：2026-12-17T18:11:06.796+08:00
- 測試指令結束碼：0
- HEAD：719a284261472d46933bea5ec4582162fe04fb49
- 規格：docs/acceptance/sandbox-subtask-compat.md
- 規格雜湊：5e12ed0224d868d4796699d4b3a45deb2e2876e8
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p4/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：719a284261472d46933bea5ec4582162fe04fb49
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p4/.scratch/ac-runs/99c0dc5e

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 1a6f0aaaa97051ebade8f5f3089d3c147511975e 不是 HEAD 的祖先；經 squash commit 7578c64a743cd3e9769a87911d11d0c6e9c0889e（Phase sandbox-subtask-compat-p1、Reviewed-SHA 198502b91e472c8d10a3d9f3bebc15d471776b4a）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit c487b77f39afec4cac2bcab47696a2899035244f 不是 HEAD 的祖先；經 squash commit d5174bf6887f27ee5715bb3f426bcad07a92b6c4（Phase sandbox-subtask-compat-p2、Reviewed-SHA 751b944b458db618dfb9f01903d87a7b43e15b47）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 26eced83f9c9144f9e07fd961fac5cef4d37c97e 不是 HEAD 的祖先；經 squash commit 0436652ce0a81902d9d7a1d9b075ba66b024e9eb（Phase sandbox-subtask-compat-p3、Reviewed-SHA 4b6e4cffe55be82eb4e0fb89bc59095594feda53）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同
- 紅燈 commit 76e74654607d6c7e4f847bd893636038779f2ca9 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_sandbox_subtask_compat_p4_bdd.py | 58 ++++++++++++++++++-----------
     1 file changed, 36 insertions(+), 22 deletions(-)

### 以 fake 通過

- SBX_S01_1｜通過｜預期：`--dry-run` 輸出 `[DRY-RUN] isolation: host-subtask`；在清空外部 Agent CLI 的 `PATH` 下正式執行不報 exit 3，回傳結束碼 `5` 並保留 prompt 檔與候選路徑；同時設定三層來源時優先序嚴格為 `--isolation` > `WORKFLOW_ISOLATION` > `roles.conf`｜關鍵斷言：tests/test_sandbox_subtask_compat_p1_bdd.py:199 # AC-ASSERT: SBX_S01_1 --isolation host-subtask 應使 wf-dispatch.sh --dry-run 輸出 [DRY-RUN] isolation: host-subtask｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p1.md｜紅燈 commit 1a6f0aaaa97051ebade8f5f3089d3c147511975e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S01_1_isolation_host_subtask_and_precedence｜AssertionError｜1 != 0 : Error: unknown option: --isolation
    - 測試 test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S01_1_isolation_host_subtask_and_precedence｜tests/test_sandbox_subtask_compat_p1_bdd.py:151｜通過｜資料模式：fake
- SBX_S01_2｜通過｜預期：設定 `isolation=auto` 時：`PATH` 含 mock CLI 則走 `external-cli` 並以結束碼 `0` 產出結果；`PATH` 不含該 CLI 則自動降級走 `host-subtask` 並回傳結束碼 `5`；未設 `isolation` 或設 `isolation=external-cli` 且 `PATH` 無該 CLI 時，仍回傳結束碼 `3`｜關鍵斷言：tests/test_sandbox_subtask_compat_p1_bdd.py:421 # AC-ASSERT: SBX_S01_2 isolation=auto 且 PATH 含 mock claude CLI 時應走 external-cli 並回傳 exit 0｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p1.md｜紅燈 commit 1a6f0aaaa97051ebade8f5f3089d3c147511975e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S01_2_isolation_auto_fallback_and_default_exit3_compat｜AssertionError｜1 != 5 : Unknown option: --isolation
    - 測試 test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S01_2_isolation_auto_fallback_and_default_exit3_compat｜tests/test_sandbox_subtask_compat_p1_bdd.py:370｜通過｜資料模式：fake
- SBX_S01_3｜通過｜預期：`--isolation`、`WORKFLOW_ISOLATION` 或 `roles.conf` `isolation=` 傳入非法值（如 `yolo`、`invalid`）時回傳非 `0` 並印出錯誤；`wf-dispatch.sh`、`invoke-planner.sh`、`invoke-auditor.sh`、`invoke-swarm.sh`、`invoke-reviewer.sh` 均接受 `--isolation` 且於 `WORKFLOW_LANG=en` 與 `WORKFLOW_LANG=zh-TW` 的 `--help` 顯示 `--isolation` 說明｜關鍵斷言：tests/test_sandbox_subtask_compat_p1_bdd.py:548 # AC-ASSERT: SBX_S01_3 非法 isolation 值（CLI / 環境變數 / roles.conf）應遭攔截並回傳非 0｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p1.md｜紅燈 commit 1a6f0aaaa97051ebade8f5f3089d3c147511975e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S01_3_invalid_isolation_rejected_and_five_clis_bilingual_help｜AssertionError｜'unknown option' unexpectedly found in 'error: unknown option: --isolation\nusage: wf-dispatch.sh [options]\n\ndispatch a workflow role in strict read-only isol…
    - 測試 test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S01_3_invalid_isolation_rejected_and_five_clis_bilingual_help｜tests/test_sandbox_subtask_compat_p1_bdd.py:498｜通過｜資料模式：fake
- SBX_S02_1｜通過｜預期：結束碼 `0`（重複執行亦冪等回傳 `0`）；`<proj>/.workflow/` 具備 `lib/`、`agents.d/`、`locales/`、所選 skill 目錄與 `<proj>/.workflow/roles.conf`（預設含 `isolation=host-subtask` 與 `inline_budget=32768`，可由 `--isolation` 覆寫）；`<proj>/.claude/skills/teamwork-workflow` 為指向 `../../.workflow/teamwork-workflow/skill` 之相對連結；在無全域 `roles.conf` 且無外部 CLI 之 `PATH` 下直接呼叫 `<proj>/.claude/skills/teamwork-workflow/scripts/invoke-planner.sh` 免傳 `--config`/`--agent` 即自動探測 `<proj>/.workflow/roles.conf` 並回傳結束碼 `5`｜關鍵斷言：tests/test_sandbox_subtask_compat_p1_bdd.py:735 # AC-ASSERT: SBX_S02_1 install.sh --project-dir --copy 應回傳 exit 0 且重複執行冪等成功｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p1.md｜紅燈 commit 1a6f0aaaa97051ebade8f5f3089d3c147511975e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S02_1_install_project_dir_copy_self_contained_autodiscovery_and_idempotent｜AssertionError｜1 != 0 : Error: unknown option "--project-dir"
    - 測試 test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S02_1_install_project_dir_copy_self_contained_autodiscovery_and_idempotent｜tests/test_sandbox_subtask_compat_p1_bdd.py:708｜通過｜資料模式：fake
- SBX_S02_2｜通過｜預期：`install.sh --non-interactive --project-dir <proj> --agents claude` 寫出 `<proj>/.workflow/roles.conf` 並建立 `<proj>/.claude/skills/*` 連結；未設 `--config`/`WORKFLOW_CONFIG`/`WORKFLOW_HOME` 時以 `--workdir <proj>` 呼叫原 repo `wf-dispatch.sh --dry-run` 自動讀取 `<proj>/.workflow/roles.conf`；顯式設定 `WORKFLOW_HOME` 時則不讀取 `<proj>/.workflow/roles.conf`（維持既有測試隔離契約），且 `wf_cfg_write_rag_ac` 與 `wf_format_cfg_content_ac` 既有 14/13 參數輸出維持逐位元組不變｜關鍵斷言：tests/test_sandbox_subtask_compat_p1_bdd.py:860 # AC-ASSERT: SBX_S02_2 未設 WORKFLOW_HOME/WORKFLOW_CONFIG/--config 時，wf-dispatch.sh 應自動探測 <workdir>/.workflow/roles.conf｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p1.md｜紅燈 commit 1a6f0aaaa97051ebade8f5f3089d3c147511975e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S02_2_install_project_dir_link_workdir_autodiscovery_and_home_isolation｜AssertionError｜1 != 0 : Error: unknown option "--project-dir"
    - 測試 test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S02_2_install_project_dir_link_workdir_autodiscovery_and_home_isolation｜tests/test_sandbox_subtask_compat_p1_bdd.py:805｜通過｜資料模式：fake
- SBX_S02_3｜通過｜預期：三種無效或衝突呼叫皆回傳非 `0`、stderr 印出明確錯誤路徑或原因，且不覆寫既有實體衝突檔案｜關鍵斷言：tests/test_sandbox_subtask_compat_p1_bdd.py:914 # AC-ASSERT: SBX_S02_3 --copy 未搭配 --project-dir 應回傳非 0 且 stderr 指明需要 --project-dir｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p1.md｜紅燈 commit 1a6f0aaaa97051ebade8f5f3089d3c147511975e｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S02_3_install_copy_without_project_dir_home_conflict_and_file_conflict_rejected｜AssertionError｜'--project-dir' not found in 'Error: unknown option "--copy"\nUsage: /Users/eason/playground/workflow-p1/install.sh [OPTIONS]\n\nOptions:\n --agents <csv> Comma…
    - 測試 test_sandbox_subtask_compat_p1_bdd.SandboxSubtaskCompatP1BddTests::test_SBX_S02_3_install_copy_without_project_dir_home_conflict_and_file_conflict_rejected｜tests/test_sandbox_subtask_compat_p1_bdd.py:886｜通過｜資料模式：fake
- SBX_S02_4｜通過｜預期：未帶 `--yes` 時僅預覽不刪檔；帶 `--yes` 時僅移除經驗證指向原 repo 或 `<proj>/.workflow/<skill>/skill` 的 symlink，保留實體目錄（含 `<proj>/.workflow/`）與指向外部的 symlink 並絕不遞迴刪目錄；搭配 `--purge-config` 時一併移除正則檔案 `<proj>/.workflow/roles.conf`，遇 symlink `roles.conf` 或混用 `--home` 時回傳非 `0` 拒絕｜關鍵斷言：tests/test_sandbox_subtask_compat_p2_bdd.py:51 # AC-ASSERT: SBX_S02_4 uninstall.sh 不得含遞迴 rm 與 << 且雙語 --help 應顯示 --project-dir｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p2.md｜紅燈 commit c487b77f39afec4cac2bcab47696a2899035244f｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p2_bdd.SandboxSubtaskCompatP2BddTests::test_SBX_S02_4_uninstall_project_dir_safe_preview_execute_and_no_recursive_delete｜AssertionError｜'--project-dir' not found in 'Usage: /Users/eason/playground/workflow-p2/uninstall.sh [OPTIONS]\n\nSafely uninstall workflow skill symlinks pointing to this rep…
    - 測試 test_sandbox_subtask_compat_p2_bdd.SandboxSubtaskCompatP2BddTests::test_SBX_S02_4_uninstall_project_dir_safe_preview_execute_and_no_recursive_delete｜tests/test_sandbox_subtask_compat_p2_bdd.py:39｜通過｜資料模式：fake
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
- SBX_S05_1｜通過｜預期：`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/runtime-adapters.md`、`teamwork-workflow/teamwork-spec.md` 與 `README.md` 一致記載上述機制與敏感掃描僅輸出鍵名位置（不印憑證原值）原則，且明確保留獨立唯讀、禁止同對話自審護欄｜關鍵斷言：tests/test_sandbox_subtask_compat_p4_bdd.py:80 # AC-ASSERT: SBX_S05_1 (a) each core doc documents --isolation and host-subtask sandbox flags｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p4.md｜紅燈 commit 76e74654607d6c7e4f847bd893636038779f2ca9｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p4_bdd.SandboxSubtaskCompatP4BddTests::test_SBX_S05_1_core_docs_sync_sandbox_subtask_copy_plan_workdir_and_redaction｜AssertionError｜Lists differ: [] != ['teamwork-workflow/skill/SKILL.md: missin[1699 chars]ail']
    - 測試 test_sandbox_subtask_compat_p4_bdd.SandboxSubtaskCompatP4BddTests::test_SBX_S05_1_core_docs_sync_sandbox_subtask_copy_plan_workdir_and_redaction｜tests/test_sandbox_subtask_compat_p4_bdd.py:60｜通過｜資料模式：fake
- SBX_S05_2｜通過｜預期：全部受影響 `.sh` 腳本不含 `<<` 且通過 `/bin/bash -n`；`workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`teamwork-workflow/tests/test-entries.sh`、`teamwork-workflow/tests/selftest.sh`、`tests/test-installer.sh` 與 `tests/test-uninstall.sh` 皆回傳結束碼 `0`｜關鍵斷言：tests/test_sandbox_subtask_compat_p4_bdd.py:169 # AC-ASSERT: SBX_S05_2 every affected .sh script passes /bin/bash -n syntax check｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_sandbox_subtask_compat_p4_bdd.SandboxSubtaskCompatP4BddTests::test_SBX_S05_2_static_no_heredoc_doc_gates_and_core_suites_green｜tests/test_sandbox_subtask_compat_p4_bdd.py:154｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
