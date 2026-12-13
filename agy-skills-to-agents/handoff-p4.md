# 交接紀錄：agy-skills-to-agents-p4-uninstall-dedup

- **一句話結論**：通過；已完成 M4 `uninstall.sh` `target_path` 去重與 `tests/test-uninstall.sh` 路徑同步及新增案例，最新 SHA `681acae0645368fce5c76d0640d708b4ca441017`
- **關鍵事實（最多 5 行）**：
  1. 依 BDD -> TDD 先更新 `tests/test-uninstall.sh`（同步 L22、L121、L147-149、L527、L530、L541 至 `.agents/skills` 並新增 `T9a`-`T9x`），紅燈精準落在去重斷言 `T9b`/`T9d`/`T9g`/`T9h`（143 passed, 4 failed, EXPECTED=147）。
  2. 修改 `uninstall.sh` L347-388，在 pre-flight 建置 `plan_*` 並通過安全檢查後依 `target_path` 字串去重（保留第一筆），嚴守 Bash 3.2、無 `rm -r`/`rm -rf`/`<<`/`<<<`/`declare -A`，且未新增 `--agent` 旗標。
  3. `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh` 通過（147 passed, 0 failed, EXPECTED=147；受測 SHA：`681acae0645368fce5c76d0640d708b4ca441017`）。
  4. `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning uninstall.sh tests/test-uninstall.sh` 與 `/bin/bash -n` 皆通過（exit 0）。
  5. 下一步：由整合者安排 `agy-skills-to-agents-p4` 唯讀審查（受測 SHA：`681acae0645368fce5c76d0640d708b4ca441017`）。

- **目前狀態**：待審查（分支：`feat/agy-skills-to-agents-p4-uninstall-dedup`，最新 SHA：`681acae0645368fce5c76d0640d708b4ca441017`）
- **基準起點**：`agy-skills-to-agents-base-v2`（`48757047e4c7a1dbda1add082aeaeaaec5cf0a4a`）
- **相關連結**：規劃書 `workflow-records/agy-skills-to-agents/plan.md` ｜ 票單 `agy-skills-to-agents-plan-v1` ｜ 審查／免審紀錄 待整合者指派

## 1. 已做的決定
- **plan 去重實作位置與方式**：在 `uninstall.sh` 完成所有 agent 的 pre-flight 目錄與路徑安全檢核（`has_unsafe` 檢查）後，建立 `dedup_*` 陣列依 `target_path` 字串比對保留第一筆，再進入處理迴圈；採索引 `while` 迴圈避免 Bash 3.2 `set -u` 下空陣列展開錯誤，並保留所有 agent 的安全預檢與 `WORKFLOW_SKILLS_DIR_*` 分離路徑獨立卸載行為。
- **測試同步策略**：於 `tests/test-uninstall.sh` 移除 `_snapshot_home_paths` 重複項目並將 T1g/T2h-j 與 T7 sentinel 測試同步至 `.agents/skills`，保留非本 repo 項目不被誤刪驗證，另新增 `T9a`-`T9x` 涵蓋 `agy,codex` 共用去重、單一 agent（`agy` 或 `codex`）範圍精確度及 `WORKFLOW_SKILLS_DIR_AGY` 覆寫分離卸載。

## 2. 已驗證／未驗證
- **已驗證**：
  - 紅燈檢查：`/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh` → 143 passed, 4 failed（`T9b`、`T9d`、`T9g`、`T9h` 依預期失敗）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh` → 通過（147 passed, 0 failed, EXPECTED=147；受測 SHA：`681acae0645368fce5c76d0640d708b4ca441017`）
  - `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning uninstall.sh tests/test-uninstall.sh` → 通過（exit 0；受測 SHA：`681acae0645368fce5c76d0640d708b4ca441017`）
  - `/bin/bash -n uninstall.sh tests/test-uninstall.sh` 與靜態禁令檢查（無 `rm -r`/`rm -rf`/`<<`/`<<<`/`declare -A`） → 通過（受測 SHA：`681acae0645368fce5c76d0640d708b4ca441017`）
- **未驗證**：
  - AC-4 舊路徑 `~/.gemini/config/skills` 殘留清理與 `tests/run-all.sh` 全套整合測試 → 依切片規劃屬 M5／整合階段範圍

## 3. 下一步
1. 整合者依 `git-branch-workflow` 執行 `agy-skills-to-agents-p4`（`681acae0645368fce5c76d0640d708b4ca441017`）唯讀 Codex 審查。
2. 審查通過後依規劃併回整合分支並交棒 M5 接手 `tests/test-uninstall.sh`。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無新增環境變數或相依服務；沿用 Bash 3.2、`/opt/homebrew/bin/shellcheck` 與既有 `WORKFLOW_SKILLS_DIR_*`。
