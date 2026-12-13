# 交接紀錄：agy-skills-to-agents-p5-uninstall-legacy-cleanup

- **一句話結論**：通過；已完成 M5 r2 審查修正（補齊舊目錄不存在時之祖先 symlink 預檢中止與 `/tmp` 測試目錄 EXIT 清理）並通過全套 BDD/TDD 驗收，最新 SHA `1ca87c45b10919e2e8b2db2bf5ff27cad0746f2e`
- **關鍵事實（最多 5 行）**：
  1. 依 `review-p5-r1.md` [阻塞] 1，先於 `tests/test-uninstall.sh` 新增回歸案例（`T10e19`–`T10e22`：`.gemini` 為外部 symlink 且 `config/skills` 不存在、`WORKFLOW_SKILLS_DIR_AGY` 指向安全路徑；`T10e23`–`T10e25`：`--home` 本身為外部 symlink 且 `.gemini` 不存在；`T10d14`–`T10d15`：macOS `/tmp` 白名單下 `.gemini` 不存在放行），確認紅燈（`216 passed, 7 failed`，舊實作誤以 exit 0 刪除新連結與 `roles.conf`）。
  2. 修正 `uninstall.sh` pre-flight：先檢查 `legacy_agy_dir` 是否與 `agy_actual_dir` 等價（等價由正常 plan 之 `_path_has_symlink_component` 保護並置 `skip-equivalent`）；不等價時先以 `_path_has_symlink_component "$legacy_agy_dir"` 獨立檢查所有路徑元件安全性（保留 `/tmp -> /private/tmp` 系統白名單，非系統祖先 symlink 即設 `has_unsafe=1` 並以 exit 2 原子性中止），再呼叫 `wf_legacy_agy_cleanup_status`。
  3. 採納 `review-p5-r1.md` [建議] 2：於 `tests/test-uninstall.sh` 建立 `_uninstall_test_cleanup` 註冊為 `EXIT` trap，將額外 `/tmp/wf-uninst-equiv.*` 納入失敗時清理並保留 `/tmp` vs `/private/tmp` 等價性測試目的，`wf_test_summary` 更新為 `223`。
  4. 嚴守範圍與安全守衛：r2 僅改 `uninstall.sh`、`tests/test-uninstall.sh`（全階段總變更限 `uninstall.sh`、`tests/test-uninstall.sh`、`tests/test_cli_i18n_bdd.py`，未改 `lib/installer-lib.sh`、`install.sh`、`agents.d/*`、`README.md`），無 `rm -r`／`rm -rf`／`<<`／`<<<`／`declare -A`。
  5. 全套驗收通過：`test-uninstall.sh` 223/223、`test-installer.sh` 295/295、`test-i18n.sh` 167/167、`test_cli_i18n_bdd.py` 16/16、`shellcheck -S warning`、`/bin/bash -n` 與禁用語法掃描全數 0 failed。

- **目前狀態**：待複審 r2（分支：`feat/agy-skills-to-agents-p5-uninstall-legacy-cleanup`，最新 SHA：`1ca87c45b10919e2e8b2db2bf5ff27cad0746f2e`）
- **基準起點**：`agy-skills-to-agents-base-v4`（`5d372d06a4e2f5fbf0cfb74ea807907838e92073`）
- **相關連結**：規劃書 `workflow-records/agy-skills-to-agents/plan.md` ｜ 票單 `agy-skills-to-agents-plan-v1` ｜ 審查紀錄 `workflow-records/agy-skills-to-agents/review-p5-r1.md`

## 1. 已做的決定
- **Pre-flight 原子性安全中止（r2 補強）**：在 `uninstall.sh` 所有刪除動作之前，若 `unique_agents` 含 `agy`，先解析 `agy_actual_dir` 與 `legacy_agy_dir`；若 `wf_paths_equivalent` 為真則標記 `skip-equivalent`（安全性由主 plan 迴圈之 `_path_has_symlink_component` 保證）；若不等價則先獨立以 `_path_has_symlink_component "$legacy_agy_dir"` 驗證所有祖先元件與末端路徑（白名單僅放行 macOS 系統 symlink `/tmp`、`/var`、`/etc`），即使末端 `config/skills` 不存在，只要祖先含非系統 symlink 即設 `has_unsafe=1` 並以 exit 2 原子性中止，確保新路徑安全連結與 `roles.conf` 全數不被動到；通過後再呼叫 `wf_legacy_agy_cleanup_status "$opt_home"` 處理 `unsafe-symlink`、`not-a-dir`、`ready`、`absent`。
- **執行階段重用與 TOCTOU 防護**：完成去重後的新路徑預覽／移除迴圈後（且在 `--purge-config` 刪除 `roles.conf` 之前），僅在 `legacy_agy_status=ready` 時呼叫 `wf_cleanup_legacy_agy_skills "$REPO_ROOT" "$opt_home" "$is_dry_run" 1 "$WF_ALL_SKILLS" || exit $?`，以 `strict_unsafe=1` 再次驗證並於 `--yes` 清理全部 `WF_ALL_SKILLS` 指向本 repo 的舊 symlink；`skip-equivalent`（含尾端 `/` 與 `/tmp` vs `/private/tmp`）或 `absent` 或不含 `agy` 時均安全跳過不重複處理。
- **i18n 重用策略**：`wf_cleanup_legacy_agy_skills` 透過 `_wf_legacy_msg` 直接重用 M3 已同步於 `locales/en.sh` 與 `locales/zh-TW.sh` 的 `install.legacy_cleanup.dry_run_remove`／`install.legacy_cleanup.removed`，無需新增冗餘 key，並於 `tests/test_cli_i18n_bdd.py` 補齊 `uninstall.sh` 預覽與 `--yes` 雙語（`en`／`zh-TW`）及機器 token 驗收測試。
- **測試隔離與清理強化**：將 `REAL_HOME_AFTER` 比對移至 `tests/test-uninstall.sh` 檔尾並監控 `.gemini/config/skills`；於 r2 新增 `_uninstall_test_cleanup` 掛載 `EXIT` trap 確保額外 `/tmp/wf-uninst-equiv.*` 於中途失敗時亦會清理。

## 2. 已驗證／未驗證
- **已驗證（r2，受測 SHA：`1ca87c45b10919e2e8b2db2bf5ff27cad0746f2e`）**：
  - r2 紅燈檢查：`/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh` → 216 passed, 7 failed（`T10e19`–`T10e25` 均精準重現 exit 0 與誤刪安全連結／`roles.conf`）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh` → 通過（223 passed, 0 failed, EXPECTED=223）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` → 通過（295 passed, 0 failed, EXPECTED=295）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-i18n.sh` → 通過（167 passed, 0 failed, EXPECTED=167）
  - `PATH="/opt/homebrew/bin:$PATH" PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py` → 通過（16 tests OK）
  - `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning uninstall.sh tests/test-uninstall.sh` → 通過（exit 0）
  - `/bin/bash -n uninstall.sh tests/test-uninstall.sh`、`! grep -nE 'rm -r|rm -rf|<<|<<<|declare -A' uninstall.sh` 與 `git diff --check` → 通過（exit 0）
- **未驗證**：
  - 全套整合回歸 `tests/run-all.sh`（屬後續整合驗證里程碑）及 Windows NTFS junction／實機 agy 行為（本機為 macOS）。

## 3. 下一步
1. 整合者對 `1ca87c45b10919e2e8b2db2bf5ff27cad0746f2e` 執行 `agy-skills-to-agents-p5` 第 2 輪唯讀審查。
2. 審查通過後併回整合分支 `feat/agy-skills-to-agents` 並執行整合回歸與最終驗證。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無新增環境變數或相依服務；執行 `shellcheck` 與 `python3` 需於 `PATH` 包含 `/opt/homebrew/bin`。
