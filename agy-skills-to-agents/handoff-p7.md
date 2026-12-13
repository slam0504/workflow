# 交接紀錄：agy-skills-to-agents-p7-audit-fixes

- **一句話結論**：通過；已完成 M7.5（Final Audit r1 阻塞項 B2 修正、B1 雙向縮減保留回歸測試與 `REAL_HOME_AFTER` 移至檔尾）並通過全套 BDD/TDD 驗收，最新 SHA `4e045176485b5161aa42e03dfa75dce30a26f0c6`
- **關鍵事實（最多 5 行）**：
  1. TDD 紅燈驗證：先於 `tests/test-installer.sh`（`T14u1`–`T14d8`）與 `tests/test-uninstall.sh`（`T10g1`–`T10g12`）補齊 B2/B1 回歸案例，實測紅燈精準重現 B2（`test-installer.sh` 10 失敗：`--dry-run` 誤印 `[DRY-RUN] remove legacy symlink` 且正式安裝刪除 Codex 連結；`test-uninstall.sh` 231/235、4 失敗：重複印出同路徑清理並誤刪非規劃連結）。
  2. 修正阻塞項 B2：擴充 `lib/installer-lib.sh` 的 `wf_legacy_agy_cleanup_status` 與 `wf_cleanup_legacy_agy_skills`（向後相容既有參數，支援選填受保護目錄清單 `protected_dirs_nl` 及位置參數，任一與舊路徑經 `wf_paths_equivalent` 判定等價即回傳 `skip-equivalent`）；`install.sh`（`--dry-run` 與執行）及 `uninstall.sh`（pre-flight 與執行）皆傳入全部選取 agents 解析之 `wf_agent_skills_dir` 清單，並維持舊目錄不存在但祖先為外部 symlink 時 `exit 2` 中止保障。
  3. 補足 B1 雙向回歸（遵守 Planner 裁決 1，`uninstall.sh` 不新增 `--agent`）：`tests/test-installer.sh` 新增 `agy,codex` → `codex` 與 `agy,codex` → `agy` 重設保留全部 `~/.agents/skills/<skill>` 連結、`--status` 僅保留剩餘 agent 及舊目錄不觸動驗證；並採納 r1 建議將 `REAL_HOME_AFTER` 檢查移至 `tests/test-installer.sh` 檔尾。
  4. 嚴守範圍與 Bash 3.2 規範：僅修改 `lib/installer-lib.sh`、`install.sh`、`uninstall.sh`、`tests/test-installer.sh`、`tests/test-uninstall.sh`（未觸及 `agents.d/*`、`locales/*`、`README.md`、`lib/workflow-common.sh`），零 `rm -r`/`rm -rf`/`<<`/`<<<`/`declare -A`（`uninstall.sh` 靜態守衛通過）。
  5. 全套驗收通過：`test-installer.sh` 339/339、`test-uninstall.sh` 235/235、`test-config-lib.sh` 144/144、`test-i18n.sh` 167/167、`test_cli_i18n_bdd.py` 16/16、`shellcheck -S warning`、`/bin/bash -n` 與禁用語法檢查全數 0 failed。

- **目前狀態**：待複審 r1（分支：`feat/agy-skills-to-agents-p7-audit-fixes`，最新 SHA：`4e045176485b5161aa42e03dfa75dce30a26f0c6`）
- **基準起點**：`agy-skills-to-agents-base-v5`（`379305d9e0ca0efedd9b74c63e6899a7eb03e163`）
- **相關連結**：切片 `.scratch/tw-agy-skills/workflow/slice-m7.5.md` ｜ 票單 `agy-skills-to-agents-plan-v1` ｜ 審計紀錄 `workflow-records/agy-skills-to-agents/audit-final-r1.md`

## 1. 已做的決定
- **多 agent 舊路徑保護機制（B2 修正）**：`wf_legacy_agy_cleanup_status` 在既有 `agy` 等價比對後，逐筆掃描額外傳入的受保護目錄清單（純 Bash 3.2 參數展開切割換行、支援多個位置參數且在 `set -u` 下僅於 `$# > 0` 時展開 `"$@"`），只要任一作用中 agent 的目標目錄與 `<home>/.gemini/config/skills` 等價（含尾斜線與 `/tmp` vs `/private/tmp`）即回傳 `skip-equivalent`。
- **`install.sh` 與 `uninstall.sh` 傳遞全量作用中目錄**：
  - `install.sh` 於建立 install plan 時同步累積所有選取 agents（`agents_csv`）的 `wf_agent_skills_dir` 至 `protected_skills_dirs_nl`，並在 `--dry-run` 與正式執行兩處傳入 `wf_cleanup_legacy_agy_skills`。
  - `uninstall.sh` 於 pre-flight 迴圈累積所有 `unique_agents` 的 `skills_dir` 至 `protected_skills_dirs_nl`，先呼叫 `wf_legacy_agy_cleanup_status "$opt_home" "$protected_skills_dirs_nl"`；若為 `skip-equivalent`（由主 plan 已完成安全檢查與單次清理）直接跳過；若為 `absent` 仍補執行 `_path_has_symlink_component "$legacy_agy_dir"` 以保留「舊目錄不存在但祖先為外部 symlink 時 `exit 2` 原子中止」保障；執行階段僅在 `ready` 時傳入 `protected_skills_dirs_nl` 呼叫 `wf_cleanup_legacy_agy_skills`。
- **B1 雙向共用縮減保留回歸（遵循 Planner 裁決 1）**：不在 `uninstall.sh` 新增 `--agent` 旗標；於 `tests/test-installer.sh` 以 `install.sh --non-interactive --backup --agents codex` / `--agents agy` 驗證由 `agy,codex` 雙向縮減為單一 agent 時，`~/.agents/skills/<skill>` 全數維持 `ok`、`--status` 精準排除移除的 agent，且縮減為 `codex` 時不觸動舊 `~/.gemini/config/skills/` 內第三方或預放連結。
- **測試隔離完整覆蓋**：依 Final Audit r1 建議將 `tests/test-installer.sh` 的 `REAL_HOME_AFTER` 快照比對移至所有測試（T1–T14）尾端，並同步更新 `wf_test_summary`（`test-installer.sh`: `339`、`test-uninstall.sh`: `235`）。

## 2. 已驗證／未驗證
- **已驗證（受測 SHA：`4e045176485b5161aa42e03dfa75dce30a26f0c6`）**：
  - TDD 紅燈驗證：`test-installer.sh` 失敗 10 項（`T14u1`/`T14u3`/`T14a2`/`T14a5`/`T14b2`/`T14b3`x3/`T14b7`/`T14b9`）；`test-uninstall.sh` 失敗 4 項（231 passed, 4 failed：`T10g2`/`T10g4`/`T10g6`/`T10g12`）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` → 通過（339 passed, 0 failed, EXPECTED=339）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh` → 通過（235 passed, 0 failed, EXPECTED=235）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh` → 通過（144 passed, 0 failed, EXPECTED=144）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-i18n.sh` → 通過（167 passed, 0 failed, EXPECTED=167）
  - `PATH="/opt/homebrew/bin:$PATH" PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py` → 通過（16 tests OK）
  - `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning lib/installer-lib.sh install.sh uninstall.sh tests/test-installer.sh tests/test-uninstall.sh` → 通過（exit 0）
  - `/bin/bash -n lib/installer-lib.sh install.sh uninstall.sh tests/test-installer.sh tests/test-uninstall.sh` → 通過（exit 0）
  - `! grep -nE 'rm -r|rm -rf|<<<|declare -A' lib/installer-lib.sh install.sh uninstall.sh` 與 `git diff --check` → 通過（exit 0）
- **未驗證**：
  - 全量 `tests/run-all.sh`（合併至整合分支後之最終回歸與 Final Audit r2 驗收）、Windows NTFS junction 與實機 `agy`/`codex` 載入行為。

## 3. 下一步
1. 整合者對 `4e045176485b5161aa42e03dfa75dce30a26f0c6` 執行 `agy-skills-to-agents-p7` 獨立唯讀審查。
2. 審查通過後併回整合分支 `feat/agy-skills-to-agents` 並重跑全套 `tests/run-all.sh` 與 Final Audit r2。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無新增環境變數或相依服務；執行 `shellcheck` 與 `python3` 需於 `PATH` 包含 `/opt/homebrew/bin`。
