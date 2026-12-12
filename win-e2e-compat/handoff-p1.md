# 交接紀錄：win-e2e-compat-p1-core

- **一句話結論**：通過（依審查 r2 對齊 `plan.md:27,109` Windows 磁碟機路徑 `normalize → validate → test` 契約，`PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh` 含 `shellcheck -S warning` 6/6 全綠並已推送，最新 SHA：`dcd93b2aca994fc31e2dcbb83aff577da900e9e8`）
- **關鍵事實（最多 5 行）**：
  1. 變更範圍（8 檔，皆在 `plan.md:281` 邊界內）：`lib/workflow-common.sh`、`lib/wf-dispatch.sh`、`teamwork-workflow/skill/scripts/{slice-milestone,pre-audit,invoke-auditor}.sh` 及對應 3 支測試檔（`tests/test-config-lib.sh`、`tests/test-ac-dispatch.sh`、`teamwork-workflow/tests/selftest.sh`）。
  2. 審查 r2 阻塞項修正（對齊 `plan.md:27` 與 `:109` 契約）：`_wf_validate_safe_abs_path`、`_wf_rag_path_is_valid`、`wf_cfg_validate` 與 `lib/wf-dispatch.sh` 讀取 `roles.conf`／`WORKFLOW_AC_*` 環境變數時，皆先驗安全字元（leading `-`、`_wf_value_is_safe`、quote/`[[:cntrl:]]`），再對合法磁碟機前綴（`[A-Za-z]:/*`、`[A-Za-z]:\\*`）執行 `wf_norm_path` 正規化為 `/c/...`，隨後檢驗絕對路徑、非磁碟機反斜線（`exit 4`/`exit 2`）、`..` 穿越（`exit 4`）與單引號護欄。
  3. 測試更新與補強：`tests/test-ac-dispatch.sh`（219/219 PASS，零 heredoc）改測 `WORKFLOW_AC_ROOT='C:\Gas\ac'` 與 `roles.conf` `ac_root=C:\Gas\ac` 通過並正規化為 `/c/Gas/ac`，並補測 `C:\Gas\..\escape`、`/tmp/bad\ac`、`foo\bar` 與 `C:\Gas'sq\ac` 仍以 `exit 4` 拒絕；`tests/test-config-lib.sh`（144/144 PASS）新增 `T11a–T11g` 驗證單獨呼叫 `wf_cfg_validate` 接受 `C:\` 磁碟機路徑並拒絕非磁碟機反斜線／引號。
  4. 實測驗證：`PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh` 於受審 SHA 實測 6/6 全綠（52 `.sh` `bash -n`、52 `.sh` `shellcheck -S warning` PASS、20/20 shell suites、2 quality gates、267 `bdd-acceptance` + 66 `test_*_bdd.py`（1 skipped）、clean working tree）；且審查 r2 探針指令實測 exit 0 並輸出 `root=/c/Gas/ac`。
  5. M3（`wf_resolve_cli_bin`）、M5（teamwork 腳本 `abspath()` 與存在性檢查順序）及前輪 r1 修正均保留不變；Windows VM 實機複測與存在路徑完整產出流程留待 M8。

- **目前狀態**：待審查 r3（分支：`feat/win-e2e-compat-p1-core`，最新 SHA：`dcd93b2aca994fc31e2dcbb83aff577da900e9e8`）
- **基準起點**：`win-e2e-compat-base-v1`（`2a64895d2c2f8e9ac5b4fb45edf6f9703f02e7d8`）
- **相關連結**：規劃書與裁示紀錄 `/Users/eason/playground/workflow-records/win-e2e-compat/plan.md`（tag `win-e2e-compat-plan-v1`） ｜ 票單 `win-e2e-compat-plan-v1` ｜ 審查紀錄 `/Users/eason/playground/workflow-records/win-e2e-compat/review-p1-r1.md`、`/Users/eason/playground/workflow-records/win-e2e-compat/review-p1-r2.md`

## 1. 已做的決定
- **審查 r2 阻塞項修正（對齊 `plan.md:27` 與 `:109` 契約）**：
  - `lib/wf-dispatch.sh`：
    - `_wf_validate_safe_abs_path`：先驗 leading `-`、`_wf_value_is_safe`（攔截 `\n`/`\r`/`$`/反引號）與 double-quote/`[[:cntrl:]]`；若值符合 `[A-Za-z]:/*|[A-Za-z]:\\*` 則先呼叫 `wf_norm_path` 正規化為 `/x/...`；再檢查殘餘 `\`（攔截非磁碟機路徑如 `/tmp/bad\ac`、`foo\bar`）、絕對路徑（`/*`）與 `..` 穿越（`..|../*|*/..|*/../*`，攔截 `C:\Gas\..\escape` → `/c/Gas/../escape`），違規一律 `exit 4`。
    - `roles.conf` 解析（`ac_*`）與 `WORKFLOW_AC_*` 環境變數合併處：均先以 `_wf_value_is_safe` 保護（避免命令替換吞掉尾端換行）並對合法磁碟機前綴執行 `wf_norm_path`，再呼叫 `_wf_validate_ac_value`／`_wf_validate_ac_bundle`，確保全程符合 `normalize → validate → test`。
  - `lib/workflow-common.sh`：
    - `_wf_rag_path_is_valid` 與 `wf_cfg_validate`（`repo_root`）：比照套用「安全字元 → 合法磁碟機前綴 `wf_norm_path` → 絕對路徑與殘餘反斜線檢查」，使單獨呼叫 `wf_cfg_validate` 同時接受 `repo_root=C:\Gas\workflow`、`rag_*=C:\...`、`ac_*=C:\...`，且維持對 `/tmp/bad\dir`、`foo\bar`、單／雙引號與控制字元的 `exit 2` 拒絕；同時不於 `_wf_ac_path_is_valid` 提前攔截 `..`，以保留 `install.sh`（`test-rag-installer.sh` T18l）先驗原始輸入再正規化 dot-segment 的契約。
- **審查 r1 阻塞項修正（`lib/wf-dispatch.sh:321`）**：移除被 `*/..` 與 `*/../*` 涵蓋的重複 case 模式 `[A-Za-z]:/..` 與 `[A-Za-z]:/../*`，消除 ShellCheck `SC2221`/`SC2222` 警告。
- **`T6.11` 與 `WINP0_S03_1` 對齊裁示（M4）**：依 `plan.md:278` 整合者裁示於 `lib/wf-dispatch.sh` 僅剝除單一尾端 `\r`，`T6.11` 改測內嵌 `\r`（`exit 4`），保留雙 `\r`、`$` 與反引號防護。
- **M3 `PATH` 逐目錄解析**：`wf_resolve_cli_bin` 僅在 Windows（`MINGW*|MSYS*|CYGWIN*` 或 `WF_TEST_FORCE_WINDOWS=1`）且指令不含 `/` 時走冒號分隔 `PATH` 逐目錄檢查（先 `$dir/$bin` 再 `$dir/${bin}.cmd`）。
- **M5 獨立執行相容性**：`slice-milestone.sh`、`pre-audit.sh`、`invoke-auditor.sh` 於存在性檢查前呼叫 `wf_norm_path`（前兩者含純 Bash 3.2 fallback）。

## 2. 已驗證／未驗證
- **已驗證（本輪受測 SHA：`dcd93b2aca994fc31e2dcbb83aff577da900e9e8`）**：
  - `PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh` → 6/6 全數實測通過（exit 0，無任何步驟 SKIP）：
    - 1/6 `bash -n`（52 scripts）→ PASS
    - 2/6 `shellcheck -S warning`（52 scripts，含 `/opt/homebrew/bin/shellcheck`）→ PASS
    - 3/6 20/20 shell test suites + `tests/scan-quiet.sh`（含 `test-config-lib.sh` 144/144、`test-rag-config.sh` 128/128、`test-rag-installer.sh` 270/270、`test-ac-dispatch.sh` 219/219）→ PASS
    - 4/6 Core quality gates（`doc-size-gate`、`agent-neutrality`）→ PASS
    - 5/6 Python unittest suites：267 `bdd-acceptance` tests OK + 66 `test_*_bdd.py` tests OK（1 skipped）→ PASS
    - 6/6 Clean working tree check → PASS
  - 審查 r2 探針實測（`WORKFLOW_AC_ROOT='C:\Gas\ac' WORKFLOW_AC_PYTHON=/usr/bin/python3 /bin/bash lib/wf-dispatch.sh ... --dry-run`）：exit 0，輸出 `Warning: agent-context runtime missing or invalid (root=/c/Gas/ac)` 與 `[DRY-RUN]` 區塊。
  - heredoc 檢查：`! grep -n '<<' lib/wf-dispatch.sh tests/test-ac-dispatch.sh` → PASS（零命中）。
- **尚未在本輪實測（未驗證）**：
  - Windows Server 2022（`wf-win-2022`）實機複測（真實 `.cmd` 執行、真實 Git Bash 環境下的 `CRLF`、`C:\`、`C:/`、存在路徑完整產出流程與整合端到端流程）→ 屬 M8 整合後於 VM 執行之範圍。

## 3. 下一步
1. 整合者依 `git-branch-workflow` 執行審查 r3，確認 `feat/win-e2e-compat-p1-core`（SHA：`dcd93b2aca994fc31e2dcbb83aff577da900e9e8`）阻塞項已解除。
2. 審查通過後依整合順序合併回 `feat/win-e2e-compat` 並於 M8 在 Windows VM 實機重測 `CRLF`、`C:\`、`C:/`（含存在路徑產出流程）與 `.cmd` 解析。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 本階段無新增 `.env`、憑證或外部服務依賴；測試模擬旗標僅 `WF_TEST_FORCE_WINDOWS=1`（測試用環境變數）。
- 本機執行完整門禁需於 `PATH` 包含 `/opt/homebrew/bin`（例如 `PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"`）以啟用 `shellcheck`。
