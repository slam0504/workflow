# 交接紀錄：sandbox-subtask-compat-p5-host-subtask-finalize（p5 / M4.5）

- **階段**：`sandbox-subtask-compat-p5-host-subtask-finalize`（`Phase: sandbox-subtask-compat-p5`，半號里程碑 `M4.5` 回應 `audit-final.md`）
- **Worktree**：`/Users/eason/playground/workflow-p5`
- **分支**：`feat/sandbox-subtask-compat-p5-host-subtask-finalize`
- **起點**：tag `sandbox-subtask-compat-base-v6`（`e804c666930b80e8da83115ac1a0c51abd635649`）
- **紅燈 commit SHA**：`c6246b1535b8ac83f1fcc3d72bde089b361c0c7b`（紅燈報告：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p5.md`，3 tests 皆以目標斷言失敗，且原 `SandboxSubtaskCompatP5HostSubtaskTests` 類別 AST 與紅燈版本 100% 完全一致）
- **最新 HEAD SHA（第 3 輪受審 SHA）**：`42b8f6585feb889a0f81309ea2a33a547fb43db5`
- **狀態**：已依 `review-p5-r2.md` 與 `audit-m4.5-r2.md` 將正規化暫存檔改回輸出同目錄 `${out}.norm.XXXXXX`（消除 `/tmp` 沙盒外依賴並保證同檔案系統原子 `mv -f` 發布），補齊區分暫存檔建立失敗與最終發布失敗之實測斷言並通過完整 15/15 `ac_trace.py --run` 與全量 `tests/run-all.sh`，送第 3 輪獨立審查與 Teamwork M4.5 審計

## 第 3 輪修正重點（回應 `review-p5-r2.md` 與 `audit-m4.5-r2.md`）

1. **將 Planner 正規化暫存檔改回目標輸出同目錄 `${out}.norm.XXXXXX` 並統一使用 `mv -f`（回應 `review-p5-r2.md` 阻塞項與 `audit-m4.5-r2.md` 阻塞項）**：
   - `invoke-planner.sh` 之 `finalize_planner_candidate()` 將 `norm_cand` 建立位置由 `${TMPDIR:-/tmp}` 改回輸出同目錄 `mktemp "${out}.norm.XXXXXX"`，徹底移除對 `/tmp`／系統暫存區之沙盒外寫入依賴，並確保 `mv -f "$norm_cand" "$out"` 必定在同檔案系統內完成原子 `rename(2)`（不會退化為跨掛載點複製刪除或破壞既有正式輸出）。
   - `invoke-planner.sh` 與 `invoke-auditor.sh` 收尾函式內之所有搬移均改用非互動 `mv -f` 並保留第 2 輪顯式錯誤碼檢查與「先發布成功才刪除原始候選檔」順序。
2. **強化發布失敗回歸測試，明確區分暫存檔建立失敗與最終發布步驟失敗（回應 `review-p5-r2.md` 建議項與 `audit-m4.5-r2.md` 建議項）**：
   - 原 `SandboxSubtaskCompatP5HostSubtaskTests` AST 與紅燈 commit `c6246b1535b8ac83f1fcc3d72bde089b361c0c7b` 100% 完全一致。
   - `SandboxSubtaskCompatP5PublishFailureTests` 區分兩類真實檔案系統失敗並核對階段診斷訊息：
     1. 唯讀輸出目錄（`0555`）：核對 Auditor 先輸出 `OK: audit artifact valid` 再於發布步驟報 `Error: failed to publish audit report to:`；Planner 則於建檔步驟明確報 `Error: failed to create temporary normalization file in`。
     2. 可寫輸出目錄（`0755`）搭配不可變既有目標檔（macOS `UF_IMMUTABLE`）：核對 Planner 同目錄 `mktemp`、H1→H2 正規化與 `OK: milestones artifact valid` 皆成功通過後，於最終 `mv -f` 步驟報 `Error: failed to publish normalized milestones output to:`、自動清理 `.norm.*`、保護既有正式輸出完好無損且完整保留原始純 H1 候選檔。

## 驗證與證據結果

- **完整 15/15 BDD 驗收（`ac_trace.py --run`，無 `--cases`／`--regression`）**：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p5.md`（綁定 commit `42b8f6585feb889a0f81309ea2a33a547fb43db5`，15/15 必驗案例通過、0 未通過、0 例外、27/27 Python BDD 與回歸測試全綠、exit 0；`test_sandbox_subtask_compat_p1..p4_bdd.py` 零修改，持久綠燈產物保留於 `/Users/eason/playground/workflow-p5/.scratch/ac-runs/`）。
- **前置機械閘門與完整回歸（`pre-audit.sh` M4.5 r3，含 `tests/run-all.sh`）**：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/review-pack.md`（exit 0，完整 log：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/logs/m4.5-r3-verify.log`；本機未安裝 `shellcheck` 顯示 `SKIP` 交由 CI 驗證，Python 套件含 1 項既有 Windows/GCP skip）。
- **未驗證項目**：本機未安裝 `shellcheck`（由 CI 驗證）；依使用者明確分支策略保留於 `feat/sandbox-subtask-compat`，不執行 4.7 合併回 `main`。

## 下一步

- 執行第 3 輪 `invoke-reviewer.sh`（`review-p5-r3.md`）與 `invoke-auditor.sh`（`audit-m4.5-r3.md`），通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat`、執行最終 4.6 完整驗收並重跑 Teamwork Final Success Audit（`audit-final.md`）。
