# 交接紀錄：sandbox-subtask-compat-p2-project-uninstall（p2）

- **階段**：`sandbox-subtask-compat-p2-project-uninstall`（`Phase: sandbox-subtask-compat-p2`，高風險檔案移除獨立切片）
- **Worktree**：`/Users/eason/playground/workflow-p2`
- **分支**：`feat/sandbox-subtask-compat-p2-project-uninstall`
- **起點**：tag `sandbox-subtask-compat-base-v2`（`79bd2151d675ddac652d5a2a4f04eef56bfaa757`）
- **紅燈 commit SHA**：`c487b77f39afec4cac2bcab47696a2899035244f`（紅燈報告：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p2.md`）
- **最新 HEAD SHA（第 1 輪受審 SHA）**：`b71922772591bd990f97e0c012dc7c97d6bdc7d4`
- **狀態**：已完成 `uninstall.sh --project-dir` 安全卸載實作與 BDD 轉綠，送第 1 輪獨立審查（4.4）與 Teamwork M2 審計

## 本階段決策與實作重點

1. **雙模式專案級卸載與防誤刪護欄（`uninstall.sh`）**：支援 `--project-dir <dir>`，預設 dry-run 預覽不刪檔；帶 `--yes` 時僅移除經驗證指向 `$REPO_ROOT/<skill>/skill` 或 `<proj>/.workflow/<skill>/skill` 的 symlink，保留實體目錄（含 `<proj>/.workflow/`）、一般檔案與外部 symlink，全程零遞迴 `rm`，並跳過 `$HOME` legacy 清理。
2. **路徑與設定邊界保護（`uninstall.sh`、`locales/{en,zh-TW}.sh`）**：拒絕 `--project-dir` 混用 `--home`、拒絕 symlink `roles.conf` 及 `_check_project_rel_dir_safe` 檢出的 `.workflow`／`.claude/skills` 父目錄 symlink，同步更新雙語 `--help` 對稱 key `uninstall.usage.opt_project_dir`。

## 驗證與證據結果

- **BDD 部分驗收轉綠**：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p2.md`（`SBX_S02_4` 1/1 通過、exit 3，紅燈 commit 到 HEAD 測試檔無差異）。
- **前置機械閘門（`pre-audit.sh` M2 r1）**：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/review-pack.md`（exit 0，原始 log：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/logs/m2-r1-verify.log`，含 `test-uninstall.sh` 235/235 與 `test-rag-config.sh` 128/128）。
- **未驗證項目**：完整 15/15 `ac_trace.py --run` 與全量 `tests/run-all.sh` 待 `p4` 全部案例合入後於 4.6 執行。

## 下一步

- 執行 `invoke-reviewer.sh`（`review-p2-r1.md`）與 `invoke-auditor.sh`（`audit-m2-r1.md`），通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat` 並打 `sandbox-subtask-compat-base-v3`。
