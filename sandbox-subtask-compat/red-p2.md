# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_sandbox_subtask_compat_p2_bdd.py' tests
- 開始：2026-12-17T15:34:50.156+08:00
- 結束：2026-12-17T15:34:50.246+08:00
- 測試指令結束碼：1
- HEAD：c487b77f39afec4cac2bcab47696a2899035244f
- 規格：docs/acceptance/sandbox-subtask-compat.md
- 規格雜湊：5e12ed0224d868d4796699d4b3a45deb2e2876e8
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow-p2/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：c487b77f39afec4cac2bcab47696a2899035244f
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow-p2/.scratch/ac-runs/06b3749f

## 紅燈結果

- SBX_S02_4｜test_sandbox_subtask_compat_p2_bdd.SandboxSubtaskCompatP2BddTests::test_SBX_S02_4_uninstall_project_dir_safe_preview_execute_and_no_recursive_delete｜failure｜AssertionError｜'--project-dir' not found in 'Usage: /Users/eason/playground/workflow-p2/uninstall.sh [OPTIONS]\n\nSafely uninstall workflow skill symlinks pointing to this repository.\nRuns in preview (dry-run) mode by default until --yes is provided.\n\nOptions:\n --home <dir> Override home directory for config and skills\n --config <path> Override roles.conf path\n --yes Execute removal (without this flag, only previews actions)\n --purge-config Also remove the validated roles.conf (requires --yes to execute)\n --dry-run Preview planned actions without removing anything (default)\n -h, --help Show this help message\n' : en --help missing --project-dir: Usage: /Users/eason/playground/workflow-p2/uninstall.sh [OPTIONS]

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "當時執行", "head": "c487b77f39afec4cac2bcab47696a2899035244f", "spec_path": "docs/acceptance/sandbox-subtask-compat.md", "spec_hash": "5e12ed0224d868d4796699d4b3a45deb2e2876e8", "approval_version": "v1", "cases": {"SBX_S02_4": [{"test": "test_sandbox_subtask_compat_p2_bdd.SandboxSubtaskCompatP2BddTests::test_SBX_S02_4_uninstall_project_dir_safe_preview_execute_and_no_recursive_delete", "result": "failure", "type": "AssertionError", "message": "'--project-dir' not found in 'Usage: /Users/eason/playground/workflow-p2/uninstall.sh [OPTIONS]\\n\\nSafely uninstall workflow skill symlinks pointing to this repository.\\nRuns in preview (dry-run) mode by default until --yes is provided.\\n\\nOptions:\\n  --home <dir>      Override home directory for config and skills\\n  --config <path>   Override roles.conf path\\n  --yes             Execute removal (without this flag, only previews actions)\\n  --purge-config    Also remove the validated roles.conf (requires --yes to execute)\\n  --dry-run         Preview planned actions without removing anything (default)\\n  -h, --help        Show this help message\\n' : en --help missing --project-dir: Usage: /Users/eason/playground/workflow-p2/uninstall.sh [OPTIONS]"}]}, "tool": {"path": "/Users/eason/playground/workflow-p2/bdd-acceptance/tools/ac_trace.py", "commit": "c487b77f39afec4cac2bcab47696a2899035244f", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": false}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
