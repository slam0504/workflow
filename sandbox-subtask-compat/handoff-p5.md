# 交接紀錄：sandbox-subtask-compat-p5-host-subtask-finalize（p5 / M4.5）

- **階段**：`sandbox-subtask-compat-p5-host-subtask-finalize`（`Phase: sandbox-subtask-compat-p5`，半號里程碑 `M4.5` 回應 `audit-final.md`）
- **Worktree**：`/Users/eason/playground/workflow-p5`
- **分支**：`feat/sandbox-subtask-compat-p5-host-subtask-finalize`
- **起點**：tag `sandbox-subtask-compat-base-v6`（`e804c666930b80e8da83115ac1a0c51abd635649`）
- **紅燈 commit SHA**：`c6246b1535b8ac83f1fcc3d72bde089b361c0c7b`（紅燈報告：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p5.md`，3 tests 皆以目標斷言失敗，且紅燈後測試檔零修改）
- **最新 HEAD SHA（第 1 輪受審 SHA）**：`31dc9634d04ebe4159f526976ace4c7f05967671`
- **狀態**：已完成 `host-subtask` `--finalize-candidate` 候選檔正規化／驗證／`.rejected` 留存閉環與 `install.sh --copy` 快取清理收斂，通過完整 15/15 `ac_trace.py --run` 與全量 `tests/run-all.sh`，送第 1 輪獨立審查與 Teamwork M4.5 審計

## 本階段決策與實作重點（回應 `audit-final.md` 與 `audit-m4-r2.md`）

1. **打通 `invoke-planner.sh` 與 `invoke-auditor.sh` 在 `host-subtask`（exit 5）之候選檔收尾閉環（回應 `audit-final.md` 阻塞項）**：
   - `invoke-planner.sh` 與 `invoke-auditor.sh` 抽離共用候選檔收尾函式並新增 `--finalize-candidate <file>`（搭配 `--output <file>`，於 `locales/en.sh` 與 `locales/zh-TW.sh` 同步補齊 `--help` 說明）：
     - `invoke-planner.sh` 在 exit 5 不再刪除 `$CANDIDATE`（`.pending.*`），而是保留 `$PROMPT_FILE` 與 `$CANDIDATE` 並提示執行 `invoke-planner.sh --finalize-candidate "$CANDIDATE" --output "$OUTPUT"`，使沙盒 `host-subtask` 與 `external-cli` 100% 共用 `Need-Clarification: yes`（exit 6 或缺標題存 `.rejected` exit 1）、純 H1→H2 固定章節正規化（`NORM_CANDIDATE`）、`check-artifacts.sh milestones` 驗證、失敗保留未改寫原文 `${OUTPUT}.rejected` 與不覆寫既有正式 `$OUTPUT` 之原子發布流程。
     - `invoke-auditor.sh` 在 exit 5 同步提示執行 `invoke-auditor.sh --finalize-candidate "$CANDIDATE" --output "$OUTPUT"`，使沙盒審計失敗亦自動保留 `${OUTPUT}.rejected` 且不覆寫既有正式報告。
2. **收斂 `install.sh --copy` 快取清理範圍（回應 `audit-final.md` 建議項）**：
   - 移除 `install.sh` `_copy_project_runtime` 針對整個 `${dst_root}` 的 `find ... __pycache__ / *.pyc` 額外刪除指令（來源清單收集已排除快取檔），避免重裝時誤刪使用者於 `.workflow/` 下自訂工具之快取。
3. **同步規範文件與 `SKILL.md:18` `auto` 限定語意（回應 `audit-m4-r2.md` 建議項）**：
   - 更新 `SKILL.md`（`15764 < 16000` bytes，含 L18 `auto` 缺 CLI 限定語意）、`roles.md`（`13904 < 14000` bytes）、`runtime-adapters.md`（`6857 <= 7000` bytes）與 `teamwork-spec.md`（`19030 < 24000` bytes）之 exit 5 `--finalize-candidate` 收尾指引。

## 驗證與證據結果

- **完整 15/15 BDD 驗收（`ac_trace.py --run`，無 `--cases`／`--regression`）**：`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p5.md`（綁定 commit `31dc9634d04ebe4159f526976ace4c7f05967671`，15/15 必驗案例通過、0 未通過、0 例外、25/25 Python BDD 與回歸測試全綠、exit 0；`test_sandbox_subtask_compat_p1..p4_bdd.py` 零修改，持久綠燈產物保留於 `/Users/eason/playground/workflow-p5/.scratch/ac-runs/`）。
- **前置機械閘門與完整回歸（`pre-audit.sh` M4.5 r1，含 `tests/run-all.sh`）**：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/review-pack.md`（exit 0，完整 log：`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/logs/m4.5-r1-verify.log`；本機未安裝 `shellcheck` 顯示 `SKIP` 交由 CI 驗證，Python 套件含 1 項既有 Windows/GCP skip）。
- **未驗證項目**：本機未安裝 `shellcheck`（由 CI 驗證）；依使用者明確分支策略保留於 `feat/sandbox-subtask-compat`，不執行 4.7 合併回 `main`。

## 下一步

- 執行 `invoke-reviewer.sh`（`review-p5-r1.md`）與 `invoke-auditor.sh`（`audit-m4.5-r1.md`），通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat`、執行最終 4.6 完整驗收並重跑 Teamwork Final Success Audit（`audit-final.md`）。
