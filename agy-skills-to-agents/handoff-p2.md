# 交接紀錄：agy-skills-to-agents-p2-install-dedup

- **一句話結論**：通過；已完成 M2 `install.sh` target_path 去重與 `tests/test-installer.sh` 路徑同步及去重案例，最新 SHA `86faca8ac50b3e0cb56422fa6e76d30508e67754`
- **關鍵事實（最多 5 行）**：
  1. 先於 `tests/test-installer.sh` 同步 `T2-1agent_claude`（`.agents/skills` + 保留檢查 `.gemini/config/skills`）、`T9` 覆寫與 sentinel 路徑並新增 `T12a`–`T12r`（`agy,codex` 去重），跑出精準紅燈（225 passed, 6 failed: `T12b`/`T12c`/`T12e`/`T12f`/`T12m`/`T12o`）。
  2. 於 `install.sh` L1032–1063（`plan_targets` 建立後）以 Bash 3.2 相容索引陣列迴圈依 `target_path` 字串去重（保留第一筆，無 `declare -A`/`<<`/`<<<`/`rm -r`），確保衝突預檢、`--dry-run`、實際寫入皆用去重清單，並維持 `run_status`（`--status`）不去重。
  3. `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` 通過（231 passed, 0 failed, EXPECTED=231）。
  4. `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh` 通過（144 passed, 0 failed, EXPECTED=144），`PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning install.sh tests/test-installer.sh` 與 `/bin/bash -n` 通過。
  5. 下一步：由整合者安排 `agy-skills-to-agents-p2` 唯讀審查（受測 SHA：`86faca8ac50b3e0cb56422fa6e76d30508e67754`）。

- **目前狀態**：待審查（分支：`feat/agy-skills-to-agents-p2-install-dedup`，最新 SHA：`86faca8ac50b3e0cb56422fa6e76d30508e67754`）
- **基準起點**：`agy-skills-to-agents-base-v2`（`48757047e4c7a1dbda1add082aeaeaaec5cf0a4a`）
- **相關連結**：規劃書 `workflow-records/agy-skills-to-agents/plan.md` ｜ 票單 `agy-skills-to-agents-plan-v1` ｜ 審查／免審紀錄 待整合者指派

## 1. 已做的決定
- **plan_targets 字串去重（保留第一筆）**：在 `install.sh` 建立 `plan_sources`/`plan_targets` 後以雙層索引陣列比對去重，僅於 `dedup_count -gt 0` 時展開 `"${dedup_sources[@]}"` 以相容 Bash 3.2 `set -u`；`run_status` 維持遍歷 `cfg_agents` × `cfg_skills` 輸出，確保 `--status` 仍同時顯示 `agy/<skill>` 與 `codex/<skill>`。
- **測試路徑同步與保護**：`_snapshot_home_paths`（L20–21）與 `sentinel-fixture` 同時涵蓋 `.agents/skills` 與 `.gemini/config/skills`；`T9` 補充 `WORKFLOW_SKILLS_DIR_AGY` 單邊覆寫時不誤去重 `codex`（`T9h`–`T9j`）。

## 2. 已驗證／未驗證
- **已驗證**：
  - 紅燈檢查：`/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` → 225 passed, 6 failed（`T12b`, `T12c`, `T12e`, `T12f`, `T12m`, `T12o`）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` → 通過（231 passed, 0 failed, EXPECTED=231；受測 SHA：`86faca8ac50b3e0cb56422fa6e76d30508e67754`）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh` → 通過（144 passed, 0 failed, EXPECTED=144；受測 SHA：`86faca8ac50b3e0cb56422fa6e76d30508e67754`）
  - `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning install.sh tests/test-installer.sh` → 通過（exit 0；受測 SHA：`86faca8ac50b3e0cb56422fa6e76d30508e67754`）
  - `/bin/bash -n install.sh tests/test-installer.sh` → 通過（exit 0；受測 SHA：`86faca8ac50b3e0cb56422fa6e76d30508e67754`）
- **未驗證**：
  - 舊路徑清理（`~/.gemini/config/skills/<skill>`）、i18n 文案與 `uninstall.sh` 去重 → 依規劃屬 M3–M6 範圍。

## 3. 下一步
1. 整合者對 `86faca8ac50b3e0cb56422fa6e76d30508e67754` 執行 `agy-skills-to-agents-p2` 唯讀審查。
2. 審查通過後合併至整合分支並進入 M3。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無新增環境變數或相依服務；執行 `shellcheck` 需包含 `/opt/homebrew/bin` 於 `PATH`。
