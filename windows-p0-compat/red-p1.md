# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：PYTHONDONTWRITEBYTECODE=1 WINP0_RUN_GCP_SANDBOX=1 python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir}/junit.xml --pattern test_windows_p0_bdd.py tests
- 開始：2026-12-11T16:42:24.953+08:00
- 結束：2026-12-11T16:42:57.073+08:00
- 測試指令結束碼：1
- HEAD：ed89af77af2515483be0ef1a6a470d8e31d3bcb1
- 規格：docs/acceptance/windows-p0-compat.md
- 規格雜湊：93da1d0c16632c7577b7a803158082b7c504e2a2
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-win-p0-p1/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e51f3325bf662f9a2199145ea9eca1ab5c89b46d
- ac_trace.py 所在 commit：ed89af77af2515483be0ef1a6a470d8e31d3bcb1
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-win-p0-p1/.scratch/ac-runs/c28b58d2

## 紅燈結果

- WINP0_S01_1｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S01_1_dir_link_junction_and_posix_symlink｜failure｜AssertionError｜127 != 0 : /bin/bash: line 5: wf_create_dir_link: command not found
- WINP0_S01_2｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S01_2_install_status_invoke_and_safe_uninstall｜failure｜AssertionError｜1 != 0 : missing wf_create_dir_link
- WINP0_S02_1｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_1_dispatch_stdin_prompt_and_rag_guidance｜failure｜AssertionError｜'ARG=--' unexpectedly found in ['ARG=-p', 'ARG=--permission-mode', 'ARG=plan', 'ARG=--tools', 'ARG=Read,Glob,Grep', 'ARG=--output-format', 'ARG=text', 'ARG=--no-session-persistence', 'ARG=--', 'ARG=Analyze strictly read-only.', 'PROMPT_MARKER_STDIN_ONLY_WINP0', '', 'Read-Only RAG Context Guidance:', '- WORKFLOW_RAG_HARNESS_ROOT: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmps90_dnji/harness', '- WORKFLOW_RAG_DB: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmps90_dnji/index.sqlite', '- Allowed read-only MCP tools: rag_query, rag_verify', '- Allowed read-only CLI: python3 /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmps90_dnji/harness/setup/rag-lib/teamwork/tw_adapter.py planner --db /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmps90_dnji/index.sqlite', '- Strictly read-only: any write, draft, or index-modification operations are forbidden.']
- WINP0_S02_2｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_2_dispatch_stdin_long_utf8_multiline_and_flag_text｜failure｜AssertionError｜0 != 97702
- WINP0_S03_1｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_1_crlf_roles_conf_validate_and_state_ok｜failure｜AssertionError｜'conflict-file' != 'ok'
- WINP0_S03_2｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_2_crlf_roles_conf_rejects_unsafe_char_on_target_key｜failure｜AssertionError｜'in key "skills"' not found in 'Error: unsafe character ($ or backtick or CR) in key "version"\n'
- WINP0_S03_3｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_3_windows_drive_path_normalization_and_invoke_planner｜failure｜AssertionError｜127 != 0 : /bin/bash: line 1: wf_norm_path: command not found
- WINP0_S04_1｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S04_1_wf_python_bin_fallback_to_python｜failure｜AssertionError｜127 != 0 : /bin/bash: wf_python_bin: command not found
- WINP0_S04_2｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S04_2_wf_python_bin_fails_without_python39｜failure｜AssertionError｜99 == 99 : wf_python_bin is not defined
- WINP0_S05_1｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S05_1_remove_loose_object_readonly_chmod｜error｜PermissionError｜[Errno 13] Simulated Windows read-only unlink failure: '/var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5u1iktz2/repo/.git/objects/f4/0861005f843cea6f07e3acff7c84343bb312ac'
- WINP0_S05_2｜test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S05_2_e2e_macos_and_gcp_windows_sandbox｜failure｜AssertionError｜1 != 0 : [OK] ln -s /c/Gas/winp0-verify/teamwork-workflow/skill /c/Gas/winp0-home/.claude/skills/teamwork-workflow

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "ed89af77af2515483be0ef1a6a470d8e31d3bcb1", "spec_path": "docs/acceptance/windows-p0-compat.md", "spec_hash": "93da1d0c16632c7577b7a803158082b7c504e2a2", "approval_version": "v1", "cases": {"WINP0_S01_1": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S01_1_dir_link_junction_and_posix_symlink", "result": "failure", "type": "AssertionError", "message": "127 != 0 : /bin/bash: line 5: wf_create_dir_link: command not found"}], "WINP0_S01_2": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S01_2_install_status_invoke_and_safe_uninstall", "result": "failure", "type": "AssertionError", "message": "1 != 0 : missing wf_create_dir_link"}], "WINP0_S02_1": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_1_dispatch_stdin_prompt_and_rag_guidance", "result": "failure", "type": "AssertionError", "message": "'ARG=--' unexpectedly found in ['ARG=-p', 'ARG=--permission-mode', 'ARG=plan', 'ARG=--tools', 'ARG=Read,Glob,Grep', 'ARG=--output-format', 'ARG=text', 'ARG=--no-session-persistence', 'ARG=--', 'ARG=Analyze strictly read-only.', 'PROMPT_MARKER_STDIN_ONLY_WINP0', '', 'Read-Only RAG Context Guidance:', '- WORKFLOW_RAG_HARNESS_ROOT: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmps90_dnji/harness', '- WORKFLOW_RAG_DB: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmps90_dnji/index.sqlite', '- Allowed read-only MCP tools: rag_query, rag_verify', '- Allowed read-only CLI: python3 /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmps90_dnji/harness/setup/rag-lib/teamwork/tw_adapter.py planner --db /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmps90_dnji/index.sqlite', '- Strictly read-only: any write, draft, or index-modification operations are forbidden.']"}], "WINP0_S02_2": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S02_2_dispatch_stdin_long_utf8_multiline_and_flag_text", "result": "failure", "type": "AssertionError", "message": "0 != 97702"}], "WINP0_S03_1": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_1_crlf_roles_conf_validate_and_state_ok", "result": "failure", "type": "AssertionError", "message": "'conflict-file' != 'ok'"}], "WINP0_S03_2": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_2_crlf_roles_conf_rejects_unsafe_char_on_target_key", "result": "failure", "type": "AssertionError", "message": "'in key \"skills\"' not found in 'Error: unsafe character ($ or backtick or CR) in key \"version\"\\n'"}], "WINP0_S03_3": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S03_3_windows_drive_path_normalization_and_invoke_planner", "result": "failure", "type": "AssertionError", "message": "127 != 0 : /bin/bash: line 1: wf_norm_path: command not found"}], "WINP0_S04_1": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S04_1_wf_python_bin_fallback_to_python", "result": "failure", "type": "AssertionError", "message": "127 != 0 : /bin/bash: wf_python_bin: command not found"}], "WINP0_S04_2": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S04_2_wf_python_bin_fails_without_python39", "result": "failure", "type": "AssertionError", "message": "99 == 99 : wf_python_bin is not defined"}], "WINP0_S05_1": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S05_1_remove_loose_object_readonly_chmod", "result": "error", "type": "PermissionError", "message": "[Errno 13] Simulated Windows read-only unlink failure: '/var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5u1iktz2/repo/.git/objects/f4/0861005f843cea6f07e3acff7c84343bb312ac'"}], "WINP0_S05_2": [{"test": "test_windows_p0_bdd.WindowsP0BddTests::test_WINP0_S05_2_e2e_macos_and_gcp_windows_sandbox", "result": "failure", "type": "AssertionError", "message": "1 != 0 : [OK] ln -s /c/Gas/winp0-verify/teamwork-workflow/skill /c/Gas/winp0-home/.claude/skills/teamwork-workflow"}]}, "tool": {"path": "/Users/eason/playground/workflow-win-p0-p1/bdd-acceptance/tools/ac_trace.py", "commit": "ed89af77af2515483be0ef1a6a470d8e31d3bcb1", "hash": "e51f3325bf662f9a2199145ea9eca1ab5c89b46d", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
