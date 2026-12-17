# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（6 個）：SBX_S01_1、SBX_S01_2、SBX_S01_3、SBX_S02_1、SBX_S02_2、SBX_S02_3
- 必驗案例 6 個（指定共 6 個案例，核准例外 0 個；規格共 15 個案例）：通過 6 個、未通過 0 個
- 指令：/usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_sandbox_subtask_compat_p1_bdd.py' tests
- 開始：2026-12-17T15:08:21.487+08:00
- 結束：2026-12-17T15:08:43.780+08:00
- 測試指令結束碼：0
- HEAD：198502b91e472c8d10a3d9f3bebc15d471776b4a
- 規格：docs/acceptance/sandbox-subtask-compat.md
- 規格雜湊：5e12ed0224d868d4796699d4b3a45deb2e2876e8
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：198502b91e472c8d10a3d9f3bebc15d471776b4a
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p1/.scratch/ac-runs/00010db2

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 1a6f0aaaa97051ebade8f5f3089d3c147511975e 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_sandbox_subtask_compat_p1_bdd.py | 372 ++++++++++++++++++++++++++++
     1 file changed, 372 insertions(+)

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

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
