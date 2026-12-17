# 交接紀錄：sandbox-subtask-compat-p1-isolation-install（p1）

- **階段**：`sandbox-subtask-compat-p1-isolation-install`（`Phase: sandbox-subtask-compat-p1`）
- **Worktree**：`/Users/eason/playground/workflow-p1`
- **分支**：`feat/sandbox-subtask-compat-p1-isolation-install`
- **起點**：tag `sandbox-subtask-compat-base-v1`（`bfd83e2315cbea108deb9b6080b1266a57b5266f`）
- **紅燈 commit SHA**：`1a6f0aaaa97051ebade8f5f3089d3c147511975e`（`verify-trailers.sh --red-commit HEAD` 驗證通過）
- **最新 HEAD SHA（第 2 輪受審 SHA）**：`6b4385945ec69c168462e944471742dd25a8cf35`
- **狀態**：依 r1 審查完成 2 項阻塞修正與回歸測試補強，待第 2 輪獨立審查（4.4）

## 第 2 輪修正摘要（回應 `review-p1-r1.md` 與 `audit-m1-r1.md`）

1. **`--copy` 目的執行檔與目錄 symlink 預檢與備份保護（`install.sh`）**：新增 `_collect_copy_runtime_plan`、`_preflight_copy_runtime_conflicts`、`_backup_copy_runtime_conflicts`；寫檔前逐一檢查 `.workflow` 及其子目錄是否為 symlink（防跨出專案邊界）並以 `cmp -s` 比對既有目的檔（相同內容維持冪等重跑 exit 0；不同內容或 symlink 未帶 `--backup` 時於預檢直接阻斷不寫入任何檔案，帶 `--backup` 時先改名備份再寫入）。
2. **`XDG_CONFIG_HOME` 設定下維持專案設定自動探測優先序（`lib/workflow-common.sh`、`lib/wf-dispatch.sh`）**：移除 `XDG_CONFIG_HOME` 非空即停用自動探測的額外條件；當未傳 `--config`、未設 `WORKFLOW_CONFIG` 且未設 `WORKFLOW_HOME` 時，嚴格依 `<WORKDIR>/.workflow/roles.conf` → `<REPO_ROOT>/roles.conf` → `${XDG_CONFIG_HOME:-$HOME/.config}/workflow/roles.conf` 順序探測。
3. **獨立回歸測試類別（`tests/test_sandbox_subtask_compat_p1_bdd.py`）**：原 `SandboxSubtaskCompatP1BddTests` 內 6 個 `test_SBX_*` 方法維持零修改（AST 與紅燈 commit `1a6f0aa` 完全一致）；僅於檔尾獨立類別 `SandboxSubtaskCompatP1Regressions` 新增 `test_r1_copy_runtime_conflict_and_symlink_dir_protected` 與 `test_r1_xdg_config_home_preserves_project_and_bundle_autodiscovery`（共 8/8 OK）。

## 驗證與證據結果

- **逐版核對**：`ac_trace.py --verify-chain /Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-approval-v1.md` → **exit 0、結論：通過**。
- **部分驗收轉綠**（`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p1.md`）：commit `6b43859` 6/6 必驗案例通過（exit 3、0 例外）。
- **前置機械閘門**：`pre-audit.sh --milestone M1 --round 2` → **exit 0**（含 `test_sandbox_subtask_compat_p1_bdd` 8/8、`test-config-lib.sh` 144/144、`test-rag-config.sh` 128/128 完整實測 log 寫入審查包）。

## 下一步

- 送第 2 輪 `invoke-reviewer.sh` 與 `invoke-auditor.sh --mode milestone --milestone M1 --round 2`；通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat`。
