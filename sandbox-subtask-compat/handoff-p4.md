# 交接紀錄：sandbox-subtask-compat-p4-docs-gates（p4）

- **階段**：`sandbox-subtask-compat-p4-docs-gates`（`Phase: sandbox-subtask-compat-p4`）
- **Worktree**：`/Users/eason/playground/workflow-p4`
- **分支**：`feat/sandbox-subtask-compat-p4-docs-gates`
- **起點**：tag `sandbox-subtask-compat-base-v4`（`a711cc7e10b03a7e8125962188a4cbbb5850ed75`）；已依 4.2／4.3 同步整合分支最新規劃更新 `44a1ddcdc0db3218cc363de08dbbd4a445a3df68`（基準 SHA）
- **紅燈 commit SHA**：`76e74654607d6c7e4f847bd893636038779f2ca9`（紅燈報告：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p4.md`，僅驗新增案例 `SBX_S05_1`；既有案例 `SBX_S05_2` 於紅燈 commit 已直接綠燈通過）
- **最新 HEAD SHA（第 1 輪受審 SHA）**：`2b832a7fbeb1224f643655f8efa42bd03eede82d`
- **狀態**：已完成六份規範文件同步、補齊全套 15 案例測試清單並通過完整 15/15 `ac_trace.py --run` 與全量回歸驗證，送第 1 輪獨立審查與 Teamwork M4 審計

## 本階段決策與實作重點

1. **核心規範文件同步（`SKILL.md`、`runtime-adapters.md`、`teamwork-spec.md`、`README.md`）與參考文件一行指標（`roles.md`、`artifacts.md`）**：
   - 四份核心文件一致記載 `--isolation <auto|external-cli|host-subtask>`（含 `WORKFLOW_ISOLATION`／`roles.conf` `isolation=` 優先序）、`install.sh`／`uninstall.sh` `--project-dir <dir> [--copy]` 與三段 `roles.conf` 自動探測（`<workdir>/.workflow/roles.conf` → `<repo_root>/roles.conf` → `${XDG_CONFIG_HOME:-$HOME/.config}/workflow/roles.conf`，並移除 `README.md` 過時的「不支援複製檔案安裝」敘述）、`invoke-auditor.sh --mode plan --review-pack` 純規劃／評估審計、多專案共同上層 `--workdir` 指引、敏感／憑證設定去識別化掃描原則（僅記錄檔案行號與鍵名、不得輸出原值或明文，且不含任何私有網域），並明文保留嚴格唯讀與禁止於同一對話（session）自我審查護欄。
   - `roles.md` 與 `artifacts.md` 依 M4 子任務 2 補上 `invoke-auditor.sh --mode plan`（將舊版「兩種模式」更新為 `milestone`／`final`／`plan` 三種模式）、`audit-plan.md` 與指向 `runtime-adapters.md` 的單行指標。
2. **文件位元組與 Agent 中立性門禁相容**：`SKILL.md` 為 `15943` bytes（`< 16000`）、`roles.md` 為 `13883` bytes（`< 14000`）、`artifacts.md` 為 `7886` bytes（`< 8000`）、`runtime-adapters.md` 為 `6720` bytes（`<= 7000`）、`teamwork-spec.md` 為 `18504` bytes（`< 24000`）；非白名單區段零特定 Agent／模型品牌詞彙。
3. **回應 `review-p3-r1.md` 建議項（`<<` 靜態契約與既有審查包哨兵）**：`tests/test_sandbox_subtask_compat_p4_bdd.py` 之 `SBX_S05_2` 對本次受影響 12 支 `.sh` 逐一驗證 `/bin/bash -n` 及無 `<<` 檢查，明確界定 `check-artifacts.sh` 僅保留基準既有 2 處 `"<<<審查包結束>>>"` 哨兵字面量（依 `milestones.md:8`「既有例外不得擴大」移除該哨兵字串後全文零 `<<`），其餘 11 支 `.sh` 全文零 `<<`。

## 驗證與證據結果

- **完整 15/15 BDD 驗收（`ac_trace.py --run`，無 `--cases`／`--regression`）**：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p4.md`（綁定 commit `2b832a7fbeb1224f643655f8efa42bd03eede82d`，15/15 必驗案例通過、0 未通過、0 例外、結束碼 0，並完成 `red-p1.md`..`red-p4.md` 跨 squash 追溯與 `--verify-chain` 核對）。
- **前置機械閘門與完整回歸（`pre-audit.sh` M4 r1，含 `doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci`、`ac_trace.py --verify-chain`、`ac_trace.py --run`、`tests/run-all.sh` 與 `main` 零異動核對）**：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/review-pack.md`（exit 0，原始完整 log：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/logs/m4-r1-verify.log`；本機未安裝 `shellcheck` 顯示 `SKIP` 交由 CI 驗證，Python 套件含 1 項既有 skip）。
- **未驗證項目**：本機未安裝 `shellcheck`（由 GitHub Actions Ubuntu CI 驗證）；依使用者明確分支策略保留於 `feat/sandbox-subtask-compat`，不執行 4.7 合併回 `main`。

## 下一步

- 執行 `invoke-reviewer.sh`（`review-p4-r1.md`）與 `invoke-auditor.sh`（`audit-m4-r1.md`），通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat`、執行最終 4.6 完整驗收與 Teamwork Final Success Audit（`audit-final.md`）。
