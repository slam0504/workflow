# 交接紀錄：sandbox-subtask-compat-p4-docs-gates（p4）

- **階段**：`sandbox-subtask-compat-p4-docs-gates`（`Phase: sandbox-subtask-compat-p4`）
- **Worktree**：`/Users/eason/playground/workflow-p4`
- **分支**：`feat/sandbox-subtask-compat-p4-docs-gates`
- **起點**：tag `sandbox-subtask-compat-base-v4`（`a711cc7e10b03a7e8125962188a4cbbb5850ed75`）；已依 4.2／4.3 同步整合分支最新規劃更新 `52a3dc9cdc82a10285c9cf20df3fa99fde4fc08a`（第 2 輪基準 SHA）
- **紅燈 commit SHA**：`76e74654607d6c7e4f847bd893636038779f2ca9`（紅燈報告：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p4.md`，僅驗新增案例 `SBX_S05_1`；既有案例 `SBX_S05_2` 於紅燈 commit 已直接綠燈通過）
- **最新 HEAD SHA（第 2 輪受審 SHA）**：`719a284261472d46933bea5ec4582162fe04fb49`
- **狀態**：已依 `review-p4-r1.md` 與 `audit-m4-r1.md` 完成全部阻塞與建議修正、保留持久 `.scratch/ac-runs/` 綠燈產物並通過完整 15/15 `ac_trace.py --run` 與全量回歸，送第 2 輪獨立審查與 Teamwork M4 審計

## 第 2 輪修正重點（回應 `review-p4-r1.md` 與 `audit-m4-r1.md`）

1. **徹底消除 `check-artifacts.sh` 哨兵字面量中的 `<<` 並收緊 `SBX_S05_2` 為全 12 支 `.sh` 零例外無 `<<`（回應 `review-p4-r1.md` 阻塞項 1）**：
   - 整合者依 4.2／4.3 於 `docs/plans/sandbox-subtask-compat-plan.md:19` 與 `milestones.md` M4 明確授權修改 `teamwork-workflow/skill/scripts/check-artifacts.sh` 之審查包哨兵組裝（L1103-1108 改以 `RP_LT='<'` 組裝 `RP_SENTINEL`，執行期比對值與錯誤訊息逐字完全不變），使全部 12 支受影響 `.sh` 原始碼（含註解與字串）達成嚴格零 `<<`。
   - `tests/test_sandbox_subtask_compat_p4_bdd.py` 之 `test_SBX_S05_2_...`（既有案例）移除字串例外分支，對 12 支 `.sh` 無條件執行 `assertNotIn("<<", script_text)`；新增案例 `test_SBX_S05_1_...` 之 AST 與紅燈 commit `76e74654607d6c7e4f847bd893636038779f2ca9` 經 Python `ast.dump()` 比對 100% 完全一致（零修改）。
2. **修正文件對 `auto` 降級條件的描述並新增回歸守護測試（回應 `audit-m4-r1.md` 阻塞項 1／建議項，及 `review-p4-r1.md` 建議項 2）**：
   - 修正 `runtime-adapters.md:48`（`6770 <= 7000` bytes）、`teamwork-spec.md:43`（`18564 < 24000` bytes）與 `README.md:140`：明確說明 `auto` 僅於沙盒**缺外部 CLI** 時自動降級為 `host-subtask`（exit 5）；若 CLI 存在但沙盒封鎖網路，請明確指定 `host-subtask`（與 `lib/wf-dispatch.sh:922` 實作一致）。
   - 於 `tests/test_sandbox_subtask_compat_p4_bdd.py` 底部新增獨立類別 `SandboxSubtaskCompatP4Regressions`，驗證四份核心文件均不再宣稱「無網路自動降級／切換」。
3. **保留持久綠燈 JUnit／`data-sources.jsonl` 執行目錄（回應 `review-p4-r1.md` 未驗證項第 2 點）**：先於 `/Users/eason/playground/workflow-p4` 直接執行完整 15/15 `ac_trace.py --run --report .../acceptance-run-p4.md`，使報告綁定之 `/Users/eason/playground/workflow-p4/.scratch/ac-runs/<id>` 持久留存於磁碟供唯讀審查直接查閱，隨後再由 `pre-audit.sh` 獨立重跑全套驗證指令寫入 `m4-r2-verify.log`。

## 驗證與證據結果

- **完整 15/15 BDD 驗收（`ac_trace.py --run`，無 `--cases`／`--regression`）**：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p4.md`（綁定 commit `719a284261472d46933bea5ec4582162fe04fb49`，15/15 必驗案例通過、0 未通過、0 例外、結束碼 0，並完成 `red-p1.md`..`red-p4.md` 追溯與 `--verify-chain` 核對）。
- **前置機械閘門與完整回歸（`pre-audit.sh` M4 r2，含 `doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci`、`ac_trace.py --verify-chain`、`ac_trace.py --run`、`tests/run-all.sh` 與 `main` 零異動核對）**：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/review-pack.md`（exit 0，原始完整 log：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/logs/m4-r2-verify.log`；本機未安裝 `shellcheck` 顯示 `SKIP` 交由 CI 驗證，Python 套件含 1 項既有 skip）。
- **未驗證項目**：本機未安裝 `shellcheck`（由 GitHub Actions Ubuntu CI 驗證）；依使用者明確分支策略保留於 `feat/sandbox-subtask-compat`，不執行 4.7 合併回 `main`。

## 下一步

- 執行第 2 輪 `invoke-reviewer.sh`（`review-p4-r2.md`）與 `invoke-auditor.sh`（`audit-m4-r2.md`），通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat`、執行最終 4.6 完整驗收與 Teamwork Final Success Audit（`audit-final.md`）。
