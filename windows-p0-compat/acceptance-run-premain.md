# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 12 個（規格共 12 個案例，核准例外 0 個）：通過 12 個、未通過 0 個
- 指令：python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir}/junit.xml --pattern test_windows_p0_bdd.py tests
- 開始：2026-12-11T23:21:33.494+08:00
- 結束：2026-12-11T23:39:38.619+08:00
- 測試指令結束碼：0
- HEAD：8eafeaca5d97fbfa7ea8ad4347a3c168427a76d8
- 規格：docs/acceptance/windows-p0-compat.md
- 規格雜湊：93da1d0c16632c7577b7a803158082b7c504e2a2
- 核准紀錄版本：v1
- Python 版本：3.15.2
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-win-p0/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e51f3325bf662f9a2199145ea9eca1ab5c89b46d
- ac_trace.py 所在 commit：8eafeaca5d97fbfa7ea8ad4347a3c168427a76d8
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-win-p0/.scratch/ac-runs/ac030f59

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d 不是 HEAD 的祖先；經 squash commit c78ecb43f9d172d3ad136725cb0c74b075f98d73（Phase windows-p0-compat-p1、Reviewed-SHA 816bd48434599d68a08eaf5ff8d307070f9f72a8）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同

### 以 fake 通過

- WINP0_S01_1｜通過｜預期：透過 `_wf_is_windows` 判定為 Windows 時，連結建立函式呼叫 `cmd //c mklink /J`（並將目標／來源路徑轉為 Windows 路徑格式）；非 Windows 維持 `ln -s`，結束碼皆為 `0`｜關鍵斷言：tests/test_windows_p0_bdd.py:305 # AC-ASSERT: WINP0_S01_1 Windows mode calls cmd //c mklink /J with target and source｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S01_1_dir_link_junction_and_posix_symlink｜AssertionError｜127 != 0 : /bin/bash: line 5: wf_create_dir_link: command not found
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S01_1_dir_link_junction_and_posix_symlink｜tests/test_windows_p0_bdd.py:280｜通過｜資料模式：fake
- WINP0_S01_2｜通過｜預期：執行 `install.sh` 後再執行 `install.sh --status` 全部 skill 顯示 `ok`（不含 `conflict-file`）、從已安裝路徑執行 `invoke-planner.sh --dry-run` 結束碼 `0`；執行 `uninstall.sh --yes` 後連結移除且原 repo `skill/SKILL.md` 仍完整存在｜關鍵斷言：tests/test_windows_p0_bdd.py:395 # AC-ASSERT: WINP0_S01_2 wf_install_skill_link uses wf_create_dir_link and install/status/invoke/uninstall lifecycle preserves source files｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S01_2_install_status_invoke_and_safe_uninstall｜AssertionError｜1 != 0 : missing wf_create_dir_link
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S01_2_install_status_invoke_and_safe_uninstall｜tests/test_windows_p0_bdd.py:324｜通過｜資料模式：fake
- WINP0_S02_1｜通過｜預期：兩模式呼叫外部 CLI 時不再附加 `-- "$PROMPT_TEXT"` 位置參數，mock CLI 從 `stdin` 讀得之內容與提示檔（含啟用 RAG 時附加之 guidance）逐位元組一致，結束碼 `0`｜關鍵斷言：tests/test_windows_p0_bdd.py:478 # AC-ASSERT: WINP0_S02_1 stdout and file modes pass prompt and exact RAG guidance bytes via stdin without -- <prompt> in argv｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_1_dispatch_stdin_prompt_and_rag_guidance｜AssertionError｜'ARG=--' unexpectedly found in ['ARG=-p', 'ARG=--permission-mode', 'ARG=plan', 'ARG=--tools', 'ARG=Read,Glob,Grep', 'ARG=--output-format', 'ARG=text', 'ARG=--no…
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_1_dispatch_stdin_prompt_and_rag_guidance｜tests/test_windows_p0_bdd.py:411｜通過｜資料模式：fake
- WINP0_S02_2｜通過｜預期：傳入 >12,000 字元多行 UTF-8 提示檔（內含 `--continue`、`--write` 等字串）時，CLI 從 `stdin` 收到完整長度與換行數、未觸發錯誤或誤判為 CLI 旗標，結束碼 `0`｜關鍵斷言：tests/test_windows_p0_bdd.py:566 # AC-ASSERT: WINP0_S02_2 mock claude and codex receive exact byte count and newline count via stdin｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_2_dispatch_stdin_long_utf8_multiline_and_flag_text｜AssertionError｜0 != 97702
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_2_dispatch_stdin_long_utf8_multiline_and_flag_text｜tests/test_windows_p0_bdd.py:516｜通過｜資料模式：fake
- WINP0_S02_3｜通過｜預期：若 adapter 回傳含 `--resume`、`--continue`、`-c` 或可寫旗標之命令，`lib/wf-dispatch.sh` 仍回傳結束碼 `4` 並中止執行｜關鍵斷言：tests/test_windows_p0_bdd.py:636 # AC-ASSERT: WINP0_S02_3 malicious adapter returning continuation or writable flag exits 4｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_3_readonly_and_continuation_guardrail_exit4｜tests/test_windows_p0_bdd.py:594｜通過｜資料模式：fake
- WINP0_S03_1｜通過｜預期：`wf_cfg_validate` 回傳結束碼 `0`；`wf_config_state` 比對相同內容之 `CRLF` 設定檔回傳 `ok`（非 `conflict-file`）｜關鍵斷言：tests/test_windows_p0_bdd.py:669 # AC-ASSERT: WINP0_S03_1 CRLF roles.conf passes wf_cfg_validate (exit 0) and wf_config_state returns ok｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_1_crlf_roles_conf_validate_and_state_ok｜AssertionError｜'conflict-file' != 'ok'
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_1_crlf_roles_conf_validate_and_state_ok｜tests/test_windows_p0_bdd.py:639｜通過｜資料模式：fake
- WINP0_S03_2｜通過｜預期：含 `$(id)` 或反引號之 `CRLF` `roles.conf` 經 `wf_cfg_validate` 驗證仍回傳結束碼 `2` 且 stderr 含 `unsafe character`｜關鍵斷言：tests/test_windows_p0_bdd.py:696 # AC-ASSERT: WINP0_S03_2 CRLF roles.conf rejects unsafe char with exit 2 naming the offending key｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_2_crlf_roles_conf_rejects_unsafe_char_on_target_key｜AssertionError｜'in key "skills"' not found in 'Error: unsafe character ($ or backtick or CR) in key "version"\n'
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_2_crlf_roles_conf_rejects_unsafe_char_on_target_key｜tests/test_windows_p0_bdd.py:673｜通過｜資料模式：fake
- WINP0_S03_3｜通過｜預期：`wf_norm_path 'C:\Gas\sub'` 與 `wf_norm_path 'C:/Gas/sub'` 皆正規化為 `/c/Gas/sub`；`wf_cfg_validate` 接受 `repo_root=/c/Gas/workflow` 與 `repo_root=C:/Gas/workflow`；`invoke-planner.sh --dry-run` 傳入 Windows 形式路徑時不再誤拼成 `${PWD}/C:/...`｜關鍵斷言：tests/test_windows_p0_bdd.py:732 # AC-ASSERT: WINP0_S03_3 wf_norm_path converts Windows drive paths and invoke-planner/wf_cfg_validate handle them without ${PWD}/C:/｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_3_windows_drive_path_normalization_and_invoke_planner｜AssertionError｜127 != 0 : /bin/bash: line 1: wf_norm_path: command not found
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_3_windows_drive_path_normalization_and_invoke_planner｜tests/test_windows_p0_bdd.py:720｜通過｜資料模式：fake
- WINP0_S04_1｜通過｜預期：`wf_python_bin` 跳過不可用 `python3`、回傳指向可用 Python 3.9+ 的 `python` 指令路徑且結束碼 `0`｜關鍵斷言：tests/test_windows_p0_bdd.py:805 # AC-ASSERT: WINP0_S04_1 wf_python_bin skips failing python3 and resolves working python｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S04_1_wf_python_bin_fallback_to_python｜AssertionError｜127 != 0 : /bin/bash: wf_python_bin: command not found
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S04_1_wf_python_bin_fallback_to_python｜tests/test_windows_p0_bdd.py:779｜通過｜資料模式：fake
- WINP0_S04_2｜通過｜預期：隔離 `PATH` 內無 `python3`／`python`／`py`（或僅有回報 3.8 之 stub）時，`wf_python_bin` 回傳非 `0` 且 stderr 輸出錯誤訊息｜關鍵斷言：tests/test_windows_p0_bdd.py:886 # AC-ASSERT: WINP0_S04_2 wf_python_bin returns non-zero with explicit error when no Python 3.9+ exists｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S04_2_wf_python_bin_fails_without_python39｜AssertionError｜99 == 99 : wf_python_bin is not defined
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S04_2_wf_python_bin_fails_without_python39｜tests/test_windows_p0_bdd.py:869｜通過｜資料模式：fake
- WINP0_S05_1｜通過｜預期：建立權限設為 `0o444` 的 loose object 並呼叫 `remove_loose_object` 時，檔案成功刪除且不拋出 `PermissionError`｜關鍵斷言：tests/test_windows_p0_bdd.py:955 # AC-ASSERT: WINP0_S05_1 FixtureProject.remove_loose_object clears read-only attribute before deleting｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S05_1_remove_loose_object_readonly_chmod｜PermissionError｜[Errno 13] Simulated Windows read-only unlink failure: '/var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmpo11ql_t7/repo/.git/objects/f4/0861005f843cea6f07e3ac…
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S05_1_remove_loose_object_readonly_chmod｜tests/test_windows_p0_bdd.py:918｜通過｜資料模式：fake

### 以 sandbox／real 通過

- WINP0_S05_2｜通過｜預期：macOS 本機 `/bin/bash tests/run-all.sh` 結束碼 `0`；於 `wf-win-2022` 實機 Git Bash 驗證 `install.sh`（Junction）＋`--status` 全 `ok`＋已安裝 `invoke-planner.sh --dry-run` `exit 0`＋12,000 字多行 `.cmd` `stdin` 零截斷＋`CRLF` `roles.conf` 驗證 `exit 0`＋`python -m unittest discover -s bdd-acceptance/tools/tests` **267／267 全通過**｜關鍵斷言：tests/test_windows_p0_bdd.py:1206 # AC-ASSERT: WINP0_S05_2 Windows Server 2022 sandbox passes P0 checks and 267 bdd-acceptance tests｜紅燈證據：/Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md｜紅燈 commit e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d｜規格雜湊 93da1d0c16632c7577b7a803158082b7c504e2a2｜規格資料計畫：sandbox｜實際資料模式：sandbox
    - 紅燈失敗訊息：test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S05_2_e2e_macos_and_gcp_windows_sandbox｜AssertionError｜1 != 0 : [OK] ln -s /c/Gas/winp0-verify/teamwork-workflow/skill /c/Gas/winp0-home/.claude/skills/teamwork-workflow
    - 測試 test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S05_2_e2e_macos_and_gcp_windows_sandbox｜tests/test_windows_p0_bdd.py:962｜通過｜資料模式：sandbox

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
