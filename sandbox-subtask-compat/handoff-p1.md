# 交接紀錄：sandbox-subtask-compat-p1-isolation-install（p1）

- **階段**：`sandbox-subtask-compat-p1-isolation-install`（`Phase: sandbox-subtask-compat-p1`）
- **Worktree**：`/Users/eason/playground/workflow-p1`
- **分支**：`feat/sandbox-subtask-compat-p1-isolation-install`
- **起點**：tag `sandbox-subtask-compat-base-v1`（`bfd83e2315cbea108deb9b6080b1266a57b5266f`）
- **紅燈 commit SHA**：`1a6f0aaaa97051ebade8f5f3089d3c147511975e`（`verify-trailers.sh --red-commit HEAD` 驗證通過）
- **最新 HEAD SHA（第 3 輪受審 SHA）**：`198502b91e472c8d10a3d9f3bebc15d471776b4a`
- **狀態**：依 r2 審查補齊 `--project-dir` 下 skills 與設定父目錄 symlink 專案邊界防護，待第 3 輪獨立審查（4.4）

## 第 3 輪修正摘要（回應 `review-p1-r2.md`）

1. **skill 與設定父目錄 symlink 專案邊界保護（`install.sh`）**：新增 `_check_project_rel_dir_safe`（L1112），於寫入任何檔案前逐段檢查 `agent_subdir`（如 `.claude`、`.claude/skills`）不可為 symlink 或非目錄檔，強制核對 `wf_path_within_dir "$proj_phys" "$skills_dir"` 與 `"$target_path"`，並在非 `--copy` 模式一併檢查位於 `proj_phys` 下的 `cfg_path` 父目錄元件（如 `.workflow`），遇外部／斷裂 symlink 直接 `exit 2` 中止且不產生任何安裝內容。
2. **獨立回歸測試補強（`tests/test_sandbox_subtask_compat_p1_bdd.py`）**：原 `SandboxSubtaskCompatP1BddTests` 6 個 `test_SBX_*` 方法零修改；於 `SandboxSubtaskCompatP1Regressions` 新增 `test_r2_project_skills_parent_symlink_escape_rejected`（覆蓋 `.claude/skills`、`.claude`、link 模式 `.workflow` 外部 symlink 及 `--copy`/`--backup` 組合，共 9/9 OK）。

## 驗證與證據結果

- **部分驗收轉綠**（`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p1.md`）：commit `198502b` 6/6 必驗案例通過（exit 3、0 例外）。
- **前置機械閘門與安裝回歸**：`pre-audit.sh --milestone M1 --round 3` → **exit 0**（含 `test_sandbox_subtask_compat_p1_bdd` 9/9 OK 與 `tests/test-installer.sh` 339/339 passed）。
- **Teamwork M1 審計**：`audit-m1-r2.md` 已通過（本輪將同步更新核對或維持通過）。

## 下一步

- 執行第 3 輪 `invoke-reviewer.sh` 複核通過後，依 4.5 squash 合併至 `feat/sandbox-subtask-compat`。
