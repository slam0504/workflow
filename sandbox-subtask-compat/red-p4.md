# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_sandbox_subtask_compat_p4_bdd.py' tests
- 開始：2026-12-17T17:15:34.037+08:00
- 結束：2026-12-17T17:17:37.922+08:00
- 測試指令結束碼：1
- HEAD：76e74654607d6c7e4f847bd893636038779f2ca9
- 規格：docs/acceptance/sandbox-subtask-compat.md
- 規格雜湊：5e12ed0224d868d4796699d4b3a45deb2e2876e8
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p4/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：76e74654607d6c7e4f847bd893636038779f2ca9
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p4/.scratch/ac-runs/0330e7bf

## 紅燈結果

- SBX_S05_1｜test_sandbox_subtask_compat_p4_bdd.SandboxSubtaskCompatP4BddTests::test_SBX_S05_1_core_docs_sync_sandbox_subtask_copy_plan_workdir_and_redaction｜failure｜AssertionError｜Lists differ: [] != ['teamwork-workflow/skill/SKILL.md: missin[1699 chars]ail']

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "76e74654607d6c7e4f847bd893636038779f2ca9", "spec_path": "docs/acceptance/sandbox-subtask-compat.md", "spec_hash": "5e12ed0224d868d4796699d4b3a45deb2e2876e8", "approval_version": "v1", "cases": {"SBX_S05_1": [{"test": "test_sandbox_subtask_compat_p4_bdd.SandboxSubtaskCompatP4BddTests::test_SBX_S05_1_core_docs_sync_sandbox_subtask_copy_plan_workdir_and_redaction", "result": "failure", "type": "AssertionError", "message": "Lists differ: [] != ['teamwork-workflow/skill/SKILL.md: missin[1699 chars]ail']"}]}, "tool": {"path": "/Users/eason/playground/workflow-p4/bdd-acceptance/tools/ac_trace.py", "commit": "76e74654607d6c7e4f847bd893636038779f2ca9", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
