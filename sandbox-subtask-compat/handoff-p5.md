# 交接紀錄：sandbox-subtask-compat-p5-host-subtask-finalize（p5 / M4.5）

- **階段**：`sandbox-subtask-compat-p5-host-subtask-finalize`（`Phase: sandbox-subtask-compat-p5`，半號里程碑 `M4.5` 回應 `audit-final.md`）
- **Worktree**：`/Users/eason/playground/workflow-p5`
- **分支**：`feat/sandbox-subtask-compat-p5-host-subtask-finalize`
- **起點**：tag `sandbox-subtask-compat-base-v6`（`e804c666930b80e8da83115ac1a0c51abd635649`）
- **紅燈 commit SHA**：`c6246b1535b8ac83f1fcc3d72bde089b361c0c7b`（紅燈報告：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p5.md`，3 tests 皆以目標斷言失敗，且原 `SandboxSubtaskCompatP5HostSubtaskTests` 類別 AST 與紅燈版本 100% 完全一致）
- **最新 HEAD SHA（第 2 輪受審 SHA）**：`4079ee93886c20a6fe17cf6a015047ac3f5bf10d`
- **狀態**：已依 `review-p5-r1.md` 與 `audit-m4.5-r1.md` 修正收尾函式檔案操作回傳碼傳遞與發布順序、補齊唯讀輸出目錄真實 I/O 失敗測試並通過完整 15/15 `ac_trace.py --run` 與全量 `tests/run-all.sh`，送第 2 輪獨立審查與 Teamwork M4.5 審計

## 第 2 輪修正重點（回應 `review-p5-r1.md` 與 `audit-m4.5-r1.md`）

1. **顯式檢查收尾函式內所有 `mktemp`／`mv`／`mkdir -p` 結束碼，且於發布成功後才清理原始候選檔（回應 `review-p5-r1.md` 阻塞項與 `audit-m4.5-r1.md` 阻塞項）**：
   - 因呼叫端採用 `finalize_*_candidate ... || fin_rc=$?` 會停用 Bash 函式內之 `set -e`，已在 `invoke-planner.sh` 之 `finalize_planner_candidate()` 與 `invoke-auditor.sh` 之 `finalize_auditor_candidate()`（以及 `--finalize-candidate` 前置 `mkdir -p`）對每一處檔案建立與搬移加上顯式 `if ! ...; then printf 'Error: ...' >&2; return 1; fi` 檢查，杜絕發布或保存 `.rejected` 失敗時仍印出成功訊息並回傳 `0`。
   - `invoke-planner.sh` 正規化暫存檔 `norm_cand` 改建立於 `${TMPDIR:-/tmp}/wf-planner-norm.XXXXXX`，並於 `norm_rc -eq 0` 驗證通過後**先執行 `mv "$norm_cand" "$out"` 確認成功，才刪除原始 `"$cand"`**；若發布失敗則清理 `norm_cand`、完整保留原始候選檔並回傳 `1`。
2. **新增真實檔案系統權限失敗回歸測試且原紅燈測試 AST 零修改**：
   - 保留原 `SandboxSubtaskCompatP5HostSubtaskTests` AST 與紅燈 commit `c6246b1535b8ac83f1fcc3d72bde089b361c0c7b` 100% 一致；於 `tests/test_sandbox_subtask_compat_p5_bdd.py` 底部新增 `SandboxSubtaskCompatP5PublishFailureTests`，以真實唯讀輸出目錄（`0555`）驗證 Planner 純 H1 正規化發布失敗與 Auditor 發布失敗均回傳 `1`、不輸出成功訊息且原始候選檔逐字完好保留。
3. **精確綁定實際成功驗證日誌路徑（回應 `review-p5-r1.md` 建議項）**：由管線於 `pre-audit.sh` 通過後直接擷取 `review-pack.md` 記錄之實際日誌路徑寫入本交接紀錄，確保引用與當輪成功日誌一致。

## 驗證與證據結果

- **完整 15/15 BDD 驗收（`ac_trace.py --run`，無 `--cases`／`--regression`）**：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p5.md`（綁定 commit `4079ee93886c20a6fe17cf6a015047ac3f5bf10d`，15/15 必驗案例通過、0 未通過、0 例外、26/26 Python BDD 與回歸測試全綠、exit 0；`test_sandbox_subtask_compat_p1..p4_bdd.py` 零修改，持久綠燈產物保留於 `/Users/eason/playground/workflow-p5/.scratch/ac-runs/`）。
- **前置機械閘門與完整回歸（`pre-audit.sh` M4.5 r2，含 `tests/run-all.sh`）**：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/review-pack.md`（exit 0，完整 log：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/logs/m4.5-r2-verify.log`；本機未安裝 `shellcheck` 顯示 `SKIP` 交由 CI 驗證，Python 套件含 1 項既有 Windows/GCP skip）。
- **未驗證項目**：本機未安裝 `shellcheck`（由 CI 驗證）；依使用者明確分支策略保留於 `feat/sandbox-subtask-compat`，不執行 4.7 合併回 `main`。

## 下一步

- 執行第 2 輪 `invoke-reviewer.sh`（`review-p5-r2.md`）與 `invoke-auditor.sh`（`audit-m4.5-r2.md`），通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat`、執行最終 4.6 完整驗收並重跑 Teamwork Final Success Audit（`audit-final.md`）。
