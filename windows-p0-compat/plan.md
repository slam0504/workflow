# 規劃書：windows-p0-compat（Windows Git Bash P0 相容性改造）

- 整合分支：`feat/windows-p0-compat`（隔離 worktree `/Users/eason/playground/workflow-win-p0`，起點 `origin/main` `dde41b8`）
- 驗收規格：`docs/acceptance/windows-p0-compat.md`（commit `117c44a`，核准紀錄 `workflow-records/windows-p0-compat/acceptance-approval-v1.md`）
- 驗證指令：`/bin/bash tests/run-all.sh` ＋ `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run ...` ＋ `ac_trace.py --verify-chain ...`

## 階段清單（單階段批次實作與送審）

### p1 (`feat/windows-p0-compat-p1-impl`)
- **範圍**：
  - `lib/installer-lib.sh`、`install.sh`、`uninstall.sh`（Windows Directory Junction 建立／安全卸載與 `wf_config_state` 忽略 `CRLF`/`LF` 差異）
  - `lib/workflow-common.sh`（`wf_cfg_validate` 去 `\r` 與接受安全磁碟機前綴路徑、`wf_norm_path()`、`wf_python_bin()`）
  - `lib/wf-dispatch.sh`、`lib/rag-mcp-config.sh`、`teamwork-workflow/skill/scripts/{invoke-planner.sh,invoke-auditor.sh}`、`git-branch-workflow/skill/scripts/invoke-reviewer.sh`（`stdin` 傳遞提示詞、路徑正規化、`wf_python_bin()`）
  - `bdd-acceptance/tools/tests/helpers.py`（`remove_loose_object` 先 `chmod 0o600` 再 `unlink`）
  - `tests/run-all.sh`、既有受 `stdin` 傳遞影響之 shell 測試（`tests/test-adapter.sh`、`tests/test-rag-dispatch.sh`、`tests/test-reviewer-adapter.sh`、`teamwork-workflow/tests/test-entries.sh`、`teamwork-workflow/tests/selftest.sh`）
  - （R1 審查補齊範圍核准：`teamwork-workflow/tests/selftest.sh` 內含 `invoke-planner.sh`／`invoke-auditor.sh` 之 `claude`/`codex` mock，配合 P0-2 `stdin` 傳遞改造同步納入 p1 允許清單）
  - `docs/acceptance/windows-p0-compat.tests.md`、`tests/test_windows_p0_bdd.py`
- **前置階段**：無
- **共用檔案負責者**：p1 單階段獨占
- **允許開始條件**：`windows-p0-compat-base-v1` 已建立且 `acceptance-approval-v1.md` 通過 `--verify-chain`
- **完成條件**：
  1. `WINP0_S01_1`、`WINP0_S01_2`、`WINP0_S02_1`、`WINP0_S02_2`、`WINP0_S03_1`、`WINP0_S03_2`、`WINP0_S03_3`、`WINP0_S04_1`、`WINP0_S04_2`、`WINP0_S05_1`、`WINP0_S05_2` 共 11 筆新增案例皆有紅燈證據（`red-p1.md`）並轉綠，`WINP0_S02_3` 既有回歸維持通過。
  2. macOS `/bin/bash tests/run-all.sh` 全通過，且 `ac_trace.py --run`＋`--verify-chain` 全通過。
  3. GCP Windows Server 2022（`wf-win-2022`）實機通過 `WINP0_S05_2`（Junction 安裝／`--status ok`／已安裝 `invoke-planner.sh`／12,000 字多行 `.cmd` `stdin`／`CRLF` `roles.conf`／`C:\Gas` 路徑／267 項 BDD 單元測試全通）。
  4. 獨立唯讀 Codex Reviewer 審查通過。
