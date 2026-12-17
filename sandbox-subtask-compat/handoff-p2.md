# 交接紀錄：sandbox-subtask-compat-p2-project-uninstall（p2）

- **階段**：`sandbox-subtask-compat-p2-project-uninstall`（`Phase: sandbox-subtask-compat-p2`，高風險檔案移除獨立切片）
- **Worktree**：`/Users/eason/playground/workflow-p2`
- **分支**：`feat/sandbox-subtask-compat-p2-project-uninstall`
- **起點**：tag `sandbox-subtask-compat-base-v2`（`79bd2151d675ddac652d5a2a4f04eef56bfaa757`）
- **紅燈 commit SHA**：`c487b77f39afec4cac2bcab47696a2899035244f`（紅燈報告：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p2.md`）
- **最新 HEAD SHA（第 2 輪受審 SHA）**：`751b944b458db618dfb9f01903d87a7b43e15b47`
- **狀態**：已依 `review-p2-r1.md` 補齊 `--copy` 來源路徑元件 symlink 與邊界檢查，並依 `audit-m2-r1.md` 補跑完整 `tests/run-all.sh`，送第 2 輪獨立審查與 Teamwork M2 審計

## 第 2 輪修正重點（回應 `review-p2-r1.md` 與 `audit-m2-r1.md`）

1. **`--copy` 來源路徑元件 symlink 與邊界保護（`uninstall.sh` L393-405、L475-491）**：於解析來源目錄前逐層檢查 `.workflow/<skill>/skill` 不含任何 symlink 元件，並於 `wf_skill_source_dir` 解析後確認實體來源位於 `${proj_phys}/.workflow`（或原 `$REPO_ROOT`）邊界內；任一違規即於移除任何連結前 `exit 2` 中止。
2. **獨立回歸測試且原 `SBX_S02_4` 測試零修改（`tests/test_sandbox_subtask_compat_p2_bdd.py` L381-490）**：原 `SandboxSubtaskCompatP2BddTests` AST 與紅燈 commit `c487b77` 完全一致；新增 `SandboxSubtaskCompatP2Regressions.test_r1_copy_source_symlink_escape_rejected` 覆蓋 `.workflow/<skill>/skill` 與 `.workflow/<skill>` 被替換為外部 symlink 雙情境（2/2 OK）。

## 驗證與證據結果

- **BDD 部分驗收轉綠**：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p2.md`（綁定 commit `751b944b458db618dfb9f01903d87a7b43e15b47`，`SBX_S02_4` 1/1 通過、外層結束碼 3）。
- **前置機械閘門與完整回歸（`pre-audit.sh` M2 r2，含完整 `tests/run-all.sh`）**：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/review-pack.md`（exit 0，原始完整 log：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/logs/m2-r2-verify.log`，包含 `tests/run-all.sh` 全量 20 組 shell 套件、2 項品質門禁、270 + 126 項 Python 測試全綠）。
- **未驗證項目**：全部 15 個 BDD 案例之完整 `ac_trace.py --run` 待 `p4` 全部案例實作後於 4.6 執行。

## 下一步

- 執行第 2 輪 `invoke-reviewer.sh`（`review-p2-r2.md`）與 `invoke-auditor.sh`（`audit-m2-r2.md`），通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat` 並打 `sandbox-subtask-compat-base-v3`。
