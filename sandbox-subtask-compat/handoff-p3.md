# 交接紀錄：sandbox-subtask-compat-p3-auditor-validator（p3）

- **階段**：`sandbox-subtask-compat-p3-auditor-validator`（`Phase: sandbox-subtask-compat-p3`）
- **Worktree**：`/Users/eason/playground/workflow-p3`
- **分支**：`feat/sandbox-subtask-compat-p3-auditor-validator`
- **起點**：tag `sandbox-subtask-compat-base-v3`（`338246bbe6632c08f2cefae967916e7ed5812194`）
- **紅燈 commit SHA**：`26eced83f9c9144f9e07fd961fac5cef4d37c97e`（紅燈報告：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p3.md`）
- **最新 HEAD SHA（第 1 輪受審 SHA）**：`f928b908a3d5f08529174d34545bedea9029ec03`
- **狀態**：已完成 `SBX_S03_1..2` 與 `SBX_S04_1..4` 共 6 項實作、BDD 轉綠與全量回歸驗證，送第 1 輪獨立審查與 Teamwork M3 審計

## 本階段決策與實作重點

1. **純規劃審計模式（`invoke-auditor.sh`、`locales/{en,zh-TW}.sh`）**：新增 `--mode plan`（強制要求 `--review-pack`，選填正整數 `--round`，拒絕 `--confirm-round`），產出專注規劃完整性、重大三條件、領域盲點與未驗證路徑誠實揭露之 Plan Audit prompt，明確指示不檢查尚未開始的程式碼實作進度，同步雙語 `--help`。
2. **`inline_budget` 優先序、`CHECKLIST` 內嵌與跨目錄提醒（`invoke-auditor.sh`、`invoke-planner.sh`）**：支援 `--inline-budget` > `WORKFLOW_INLINE_BUDGET` > `roles.conf` `inline_budget=` > 預設值（Auditor `8192`／Planner `16384`）；顯式設定預算或 `--checklist` 時內嵌 `CHECKLIST`（維持舊預設 `T8.29` 相容），對位於 `--workdir` 外且超預算未能內嵌之檔案輸出 stderr Warning 不阻斷執行。
3. **驗證器 `### [阻塞]` 修復、`.rejected` 保留與 Planner 純 H1→H2 正規化（`check-artifacts.sh`、`invoke-auditor.sh`、`invoke-planner.sh`）**：`check_audit_detail()` 區分純分類標題 `### [阻塞]`（逐條驗證子清單證據並阻斷空分類標題）與特定問題標題（支援無標籤子清單、維持遇到 `[建議]`／`[領域提醒]` 立即斷開不跨項借證據），錯誤訊息保留 `missing structured evidence` 並附兩種合法範例；Auditor／Planner 驗證失敗時保留 `${OUTPUT}.rejected` 不覆寫既有輸出；Planner prompt 補 `# Milestones:` 首行範例並對 code fence 外完整四章節純 H1→H2 偏移自動正規化。

## 驗證與證據結果

- **BDD 部分驗收轉綠**：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p3.md`（綁定 commit `f928b908a3d5f08529174d34545bedea9029ec03`，6/6 通過、外層結束碼 3，紅燈 commit 到 HEAD 測試檔無差異）。
- **前置機械閘門與完整回歸（`pre-audit.sh` M3 r1，含完整 `tests/run-all.sh`）**：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/review-pack.md`（exit 0，原始完整 log：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/logs/m3-r1-verify.log`）。
- **未驗證項目**：全部 15 個 BDD 案例之完整 `ac_trace.py --run` 待 `p4` 全部案例實作後於 4.6 執行。

## 下一步

- 執行 `invoke-reviewer.sh`（`review-p3-r1.md`）與 `invoke-auditor.sh`（`audit-m3-r1.md`），通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat` 並打 `sandbox-subtask-compat-base-v4`。
