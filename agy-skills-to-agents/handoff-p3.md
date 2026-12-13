# 交接紀錄：agy-skills-to-agents-p3-install-legacy-cleanup

- **一句話結論**：通過；已完成 M3 `lib/installer-lib.sh` 共用舊路徑安全清理函式、`install.sh` 接入、雙語 i18n 文案與完整 BDD/TDD 驗證，最新 SHA `1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`
- **關鍵事實（最多 5 行）**：
  1. 先於 `tests/test-installer.sh` 新增 `T13u1`–`T13u9` 與案例 `(a)`–`(h)`（總斷言 295）及 `tests/test_cli_i18n_bdd.py` 新 key 雙語與 token 案例，跑出精準紅燈（`test-installer.sh` 275 passed / 20 failed；`test_cli_i18n_bdd.py` 14 passed / 1 failed）。
  2. 於 `lib/installer-lib.sh` 實作 `wf_legacy_agy_skills_dir`、`wf_paths_equivalent`、`wf_path_has_unsafe_symlink_component`、`wf_legacy_agy_cleanup_status`、`wf_cleanup_legacy_agy_skills` 及 `_wf_is_dir_link`/`_wf_remove_dir_link`（Bash 3.2 相容，僅 `rm -f`/`rmdir`，嚴禁 `rm -r`/`rm -rf`/`<<`/`<<<`/`declare -A`）。
  3. 於 `install.sh` 僅在選取 agents 含 `agy` 時，於 `--dry-run` 輸出 `[DRY-RUN]` 預覽、於實際安裝寫入所有新連結與 `roles.conf` 成功後才清理全部 `WF_ALL_SKILLS` 之本 repo 殘留連結；同步於 `locales/en.sh` 與 `locales/zh-TW.sh` 補齊 3 組 `install.legacy_cleanup.*` key。
  4. 全套驗收通過：`test-installer.sh` 295/295、`test-i18n.sh` 167/167（未改檔）、`test-config-lib.sh` 144/144、`test_cli_i18n_bdd.py` 15/15、`shellcheck -S warning`、`/bin/bash -n` 與禁用語法檢查全數 0 failed。
  5. 下一步：由整合者安排 `agy-skills-to-agents-p3` 唯讀審查（受測 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`），合併後交棒 M5 重用共用函式。

- **目前狀態**：待審查（分支：`feat/agy-skills-to-agents-p3-install-legacy-cleanup`，最新 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`）
- **基準起點**：`agy-skills-to-agents-base-v3`（`6e45a7ae454d777f96a57b35c1d376ec8df6ea08`）
- **相關連結**：規劃書 `workflow-records/agy-skills-to-agents/plan.md` ｜ 票單 `agy-skills-to-agents-plan-v1` ｜ 審查／免審紀錄 待整合者指派

## 1. 已做的決定與共用函式介面（供 M5 重用）
- **共用函式一覽（`lib/installer-lib.sh`）**：
  - `wf_legacy_agy_skills_dir [home_override]`：解析 `${home_override:-${WORKFLOW_HOME:-${HOME:-}}}`（經 `_wf_norm_win_drive_path` 與 `_wf_strip_trailing_slash`），輸出 `<effective_home>/.gemini/config/skills`。
  - `wf_paths_equivalent <p1> <p2>`：同時比對詞法正規化（Windows 磁碟機路徑、去尾斜線、相對轉絕對、`_wf_lex_norm_path`）與實體路徑（目錄存在時 `cd -P && pwd`，否則 `_wf_resolve_dir_phys`），處理尾端 `/`、`/tmp` vs `/private/tmp` 與 symlinked home；等價回傳 `0`。
  - `wf_path_has_unsafe_symlink_component <dir_path>`：與 `uninstall.sh` 現有 `_path_has_symlink_component` 語意一致（允許 macOS 系統 `/tmp`、`/var`、`/etc` symlink，拒絕空值、`/`、`..` 穿越、目錄自身或任一非系統父層為 symlink）；不安全回傳 `0`，安全回傳 `1`。
  - `wf_legacy_agy_cleanup_status [home_override]`：回傳 5 種明確狀態：`skip-equivalent`（`wf_agent_skills_dir agy` 與舊路徑等價）、`absent`（不存在且非 symlink）、`unsafe-symlink`（本身或父層為不安全 symlink）、`not-a-dir`（存在但非目錄）、`ready`（安全真實目錄）。M5 `uninstall.sh` 可在 pre-flight 階段直接呼叫此函式，遇 `unsafe-symlink` 或 `not-a-dir` 即置 `has_unsafe=1` 並以 exit 2 中止。
  - `wf_cleanup_legacy_agy_skills <repo_root> <home_override> [dry_run=0] [strict_unsafe=0] [skills_csv=$WF_ALL_SKILLS]`：
    - `strict_unsafe=0`（`install.sh` 使用）：遇 `unsafe-symlink` 於 stderr 印出 `[WARN]` 並安全跳過回傳 `0`；遇 `not-a-dir` 靜默保留第三方檔案回傳 `0`。
    - `strict_unsafe=1`（供 M5 `uninstall.sh` 使用）：遇 `unsafe-symlink` 或 `not-a-dir` 印出錯誤至 stderr 並回傳 `2`。
    - 僅對通過 `wf_path_within_dir`、`_wf_is_dir_link`（`[ -L ]`）且 `wf_symlink_state == ok` 的項目執行移除（`rm -f`，失敗 fallback `rmdir` 相容 Windows junction）；絕不刪除 `~/.gemini/config/skills` 目錄、`mcp_config.json` 或任何第三方項目。
- **i18n 訊息 key（`locales/en.sh`、`locales/zh-TW.sh`）**：
  - `install.legacy_cleanup.dry_run_remove`（保留 `[DRY-RUN]` token）
  - `install.legacy_cleanup.removed`（保留 `[OK]` token）
  - `install.legacy_cleanup.skip_unsafe`（保留 `[WARN]` token）
  - `_wf_legacy_msg` 會在 `wf_msgln` 未載入時自動退回英文格式，確保單獨 source `lib/installer-lib.sh` 的單元測試不受影響。

## 2. 已驗證／未驗證
- **已驗證**：
  - 紅燈檢查：`/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` → 275 passed, 20 failed（`T13u1`–`T13u9`, `T13a3`×3, `T13b2`, `T13c2`, `T13e4`×3, `T13h2`, `T13h6`, `T13h7`）；`test_cli_i18n_bdd.py` → 14 passed, 1 failed（`test_I18N_legacy_cleanup_bilingual_and_tokens`）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` → 通過（295 passed, 0 failed, EXPECTED=295；受測 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-i18n.sh` → 通過（167 passed, 0 failed, EXPECTED=167；受測 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`）
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh` → 通過（144 passed, 0 failed, EXPECTED=144；受測 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`）
  - `PATH="/opt/homebrew/bin:$PATH" PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py` → 通過（15 tests OK；受測 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`）
  - `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning lib/installer-lib.sh install.sh locales/en.sh locales/zh-TW.sh tests/test-installer.sh` → 通過（exit 0；受測 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`）
  - `/bin/bash -n lib/installer-lib.sh install.sh locales/en.sh locales/zh-TW.sh tests/test-installer.sh` 與 `! grep -nE 'rm -r|rm -rf|<<|<<<|declare -A' lib/installer-lib.sh install.sh locales/en.sh locales/zh-TW.sh` → 通過（exit 0；受測 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`）
- **未驗證**：
  - `uninstall.sh` 舊路徑清理整合（M5 範圍）與 Windows NTFS junction 實機執行（本機為 macOS，僅透過 POSIX symlink 與路徑正規化單元測試覆蓋）。

## 3. 下一步
1. 整合者對 `1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04` 執行 `agy-skills-to-agents-p3` 唯讀審查。
2. 審查通過並合併後，M5 直接重用 `wf_legacy_agy_cleanup_status` 與 `wf_cleanup_legacy_agy_skills`（`strict_unsafe=1`）完成 `uninstall.sh` 舊路徑清理。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無新增環境變數或相依服務；執行 `shellcheck` 與 `python3` 需包含 `/opt/homebrew/bin` 於 `PATH`。
