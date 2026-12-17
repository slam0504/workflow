# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（1 個）：SBX_S02_4
- 必驗案例 1 個（指定共 1 個案例，核准例外 0 個；規格共 15 個案例）：通過 1 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_sandbox_subtask_compat_p2_bdd.py' tests
- 開始：2026-12-17T15:50:22.418+08:00
- 結束：2026-12-17T15:50:30.080+08:00
- 測試指令結束碼：0
- HEAD：751b944b458db618dfb9f01903d87a7b43e15b47
- 規格：docs/acceptance/sandbox-subtask-compat.md
- 規格雜湊：5e12ed0224d868d4796699d4b3a45deb2e2876e8
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p2/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：751b944b458db618dfb9f01903d87a7b43e15b47
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p2/.scratch/ac-runs/e41adc49

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit c487b77f39afec4cac2bcab47696a2899035244f 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_sandbox_subtask_compat_p2_bdd.py | 111 ++++++++++++++++++++++++++++
     1 file changed, 111 insertions(+)

### 以 fake 通過

- SBX_S02_4｜通過｜預期：未帶 `--yes` 時僅預覽不刪檔；帶 `--yes` 時僅移除經驗證指向原 repo 或 `<proj>/.workflow/<skill>/skill` 的 symlink，保留實體目錄（含 `<proj>/.workflow/`）與指向外部的 symlink 並絕不遞迴刪目錄；搭配 `--purge-config` 時一併移除正則檔案 `<proj>/.workflow/roles.conf`，遇 symlink `roles.conf` 或混用 `--home` 時回傳非 `0` 拒絕｜關鍵斷言：tests/test_sandbox_subtask_compat_p2_bdd.py:51 # AC-ASSERT: SBX_S02_4 uninstall.sh 不得含遞迴 rm 與 << 且雙語 --help 應顯示 --project-dir｜紅燈證據：/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p2.md｜紅燈 commit c487b77f39afec4cac2bcab47696a2899035244f｜規格雜湊 5e12ed0224d868d4796699d4b3a45deb2e2876e8｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_sandbox_subtask_compat_p2_bdd.SandboxSubtaskCompatP2BddTests::test_SBX_S02_4_uninstall_project_dir_safe_preview_execute_and_no_recursive_delete｜AssertionError｜'--project-dir' not found in 'Usage: /Users/eason/playground/workflow-p2/uninstall.sh [OPTIONS]\n\nSafely uninstall workflow skill symlinks pointing to this rep…
    - 測試 test_sandbox_subtask_compat_p2_bdd.SandboxSubtaskCompatP2BddTests::test_SBX_S02_4_uninstall_project_dir_safe_preview_execute_and_no_recursive_delete｜tests/test_sandbox_subtask_compat_p2_bdd.py:39｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
