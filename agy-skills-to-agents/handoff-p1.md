# 交接紀錄：agy-skills-to-agents-p1-default-path

- **一句話結論**：通過；已完成 M1 預設路徑切換與設定測試，最新 SHA `ea2a056565f29a3f76067315bccc16ae405efc60`
- **關鍵事實（最多 5 行）**：
  1. 依 BDD -> TDD 先更新 `tests/test-config-lib.sh` L274 `T7a` 斷言，確認紅燈精準落在 `T7a agy default skills dir`（143 passed, 1 failed），L283/286/287/290 已有 `WORKFLOW_SKILLS_DIR_AGY` override 測試（`T7f`）無需改動。
  2. 修改 `agents.d/agy.sh` L9 使 `agent_agy_skills_subdir` 輸出 `.agents/skills`，確認 L50-52 `agent_agy_mcp_config_relpath` 維持 `.gemini/config/mcp_config.json`。
  3. `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh` 通過（144 passed, 0 failed, EXPECTED=144），兩項 `grep -c` 皆回傳 `1`，`/bin/bash -n` 語法檢查通過。
  4. 限制：執行環境未安裝 `shellcheck`；其餘測試套件依 `slice-m1.md` 待 M2-M6 完成後驗證。
  5. 下一步：由整合者安排 `agy-skills-to-agents-p1` 唯讀審查（受測 SHA：`ea2a056565f29a3f76067315bccc16ae405efc60`）。

- **目前狀態**：待審查（分支：`feat/agy-skills-to-agents-p1-default-path`，最新 SHA：`ea2a056565f29a3f76067315bccc16ae405efc60`）
- **基準起點**：`agy-skills-to-agents-base-v1`（`f78a17b07a5df8dcfc9179899a7a08061938c4b1`）
- **相關連結**：規劃書 `workflow-records/agy-skills-to-agents/plan.md` ｜ 票單 `agy-skills-to-agents-plan-v1` ｜ 審查／免審紀錄 待整合者指派

## 1. 已做的決定
- **agy skills 預設目錄切換**：將 `agents.d/agy.sh` 的 `agent_agy_skills_subdir` 從 `.gemini/config/skills` 改為 `.agents/skills`，同時保留 `agent_agy_mcp_config_relpath` 為 `.gemini/config/mcp_config.json` 與 `WORKFLOW_SKILLS_DIR_AGY` 覆寫機制；`tests/test-config-lib.sh` L283/286/287/290 已使用 `custom-agy-skills` 驗證 `WORKFLOW_SKILLS_DIR_AGY` override（`T7f`），因此僅需更新 L274 `T7a` 預設路徑預期值並維持 `wf_test_summary 144`。

## 2. 已驗證／未驗證
- **已驗證**：
  - 紅燈檢查：`/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh` → `T7a` 失敗（143 passed, 1 failed；expected `${HOME}/.agents/skills`, actual `${HOME}/.gemini/config/skills`）
  - `/bin/bash -n agents.d/agy.sh && /bin/bash -n tests/test-config-lib.sh` → 通過（受測 SHA：`ea2a056565f29a3f76067315bccc16ae405efc60`）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh` → 通過（144 passed, 0 failed, EXPECTED=144；受測 SHA：`ea2a056565f29a3f76067315bccc16ae405efc60`）
  - `grep -c '\.agents/skills' agents.d/agy.sh` → `1`（受測 SHA：`ea2a056565f29a3f76067315bccc16ae405efc60`）
  - `grep -c 'gemini/config/mcp_config.json' agents.d/agy.sh` → `1`（受測 SHA：`ea2a056565f29a3f76067315bccc16ae405efc60`）
- **未驗證**：
  - `shellcheck` 靜態檢查 → 環境未安裝 `shellcheck`
  - `tests/run-all.sh` 其餘測試（含 installer / uninstall） → 依 `slice-m1.md` 屬 M2-M6 範圍

## 3. 下一步
1. 整合者依 `git-branch-workflow` 執行 M1（`ea2a056565f29a3f76067315bccc16ae405efc60`）唯讀審查與 `shellcheck` 補驗。
2. 審查通過後依規劃進入 M2。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無新增環境變數或相依服務；沿用既有 Bash 3.2 測試環境與 `WORKFLOW_SKILLS_DIR_AGY`。
