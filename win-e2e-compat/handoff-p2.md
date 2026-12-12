# 交接紀錄：win-e2e-compat-p2-installer-mcp

- **一句話結論**：已完成 M6（BUG-2）修補並通過全套本機驗證，最新 SHA 為 `1f734079e1a7aba669fa2c8ce6910d39df30fec2`（已推送至 `origin/feat/win-e2e-compat-p2-installer-mcp`）。
- **關鍵事實（最多 5 行）**：
  1. 修改範圍：`install.sh`、`uninstall.sh`、`lib/installer-lib.sh`、`lib/rag_mcp_config.py`、`lib/rag-mcp-config.sh`、`lib/ac_mcp_config.py`、`lib/ac-mcp-config.sh`，以及 4 個測試檔新增回歸案例（`test-rag-mcp-config.sh`、`test-rag-installer.sh`、`test-installer.sh`、`test-uninstall.sh`）。
  2. 路徑正規化：`install.sh`／`uninstall.sh` 對 `--home`、`--config`、`WORKFLOW_HOME`、`WORKFLOW_CONFIG`、`--rag-repo-url` 與 RAG／AC 路徑僅在符合 `^[A-Za-z]:[/\\]` 且安全時以 `wf_norm_path` 轉為 `/c/...`，非磁碟機路徑夾帶 `\` 仍維持拒絕。
  3. MCP Python 指令與 Windows 路徑：`lib/rag_mcp_config.py` 新增 `--python-bin`（預設 `python3`）並支援 `/...` 與 `^[A-Za-z]:[/\\]` 絕對路徑；`lib/rag-mcp-config.sh` 與 `lib/ac-mcp-config.sh` 於 Windows／`WF_TEST_FORCE_WINDOWS=1` 透過 `cygpath -m` 轉正斜線並傳遞可用 Python。
  4. 本機全套驗證：`/bin/bash tests/run-all.sh` 通過（52 `.sh` `bash -n`、20 shell suites、2 quality gates、267+66 Python unittests、clean working tree；`shellcheck` 本機未安裝，依 runner 機制跳過交由 CI）。
  5. 下一步：整合者依 `git-branch-workflow` 第 5 節送交獨立唯讀審查者審查 `1f734079e1a7aba669fa2c8ce6910d39df30fec2`（並在 M8 於 Windows VM 實機複測）。

- **目前狀態**：待審查（分支：`feat/win-e2e-compat-p2-installer-mcp`，最新 SHA：`1f734079e1a7aba669fa2c8ce6910d39df30fec2`）
- **基準起點**：`win-e2e-compat-base-v1`（`2a64895d2c2f8e9ac5b4fb45edf6f9703f02e7d8`）
- **相關連結**：規劃書 `/Users/eason/playground/workflow-records/win-e2e-compat/plan.md`（對應 tag `win-e2e-compat-plan-v1`，階段邊界見檔尾「階段與里程碑對照」） ｜ 票單 `win-e2e-compat-plan-v1` ｜ 審查／免審紀錄 `/Users/eason/playground/workflow-records/win-e2e-compat/review-p2-r1.md`（已補齊正式規劃書連結後送 r2）

## 1. 已做的決定
- **共用 Windows 輔助函式放進 `lib/installer-lib.sh`**：新增 `_wf_norm_win_drive_path` 與 `_wf_to_py_path`，供 `install.sh`、`uninstall.sh`、`lib/rag-mcp-config.sh`、`lib/ac-mcp-config.sh` 共用，避免在多處重複邏輯，且不觸動禁止修改的 `lib/workflow-common.sh`。
- **`lib/rag_mcp_config.py` `--python-bin` 預設 `python3`**：所有現有 6-arg 位置呼叫與 POSIX `rag-mcp-config.sh` 行為 100% 不變；僅於 Windows（`MINGW*|MSYS*|CYGWIN*` 或 `WF_TEST_FORCE_WINDOWS=1`）解析 `wf_python_bin` 並以 `cygpath -m` 轉成 `C:/...` 傳入。
- **嚴格區分磁碟機路徑與一般 POSIX 反斜線**：`_wf_norm_win_drive_path` 僅轉換符合 `^[A-Za-z]:[/\\]`（或 `[A-Za-z]:`）且無引號／控制字元／`$`／反引號的值，確保 `/tmp/bad\dir` 與 `foo\bar` 仍被既有安全驗證拒絕。

## 2. 已驗證／未驗證
- **已驗證**：
  - `/bin/bash tests/run-all.sh` → 通過（受測 SHA：`1f734079e1a7aba669fa2c8ce6910d39df30fec2`；長輸出檔：`/Users/eason/.gemini/antigravity-cli/brain/5abeb53f-5a41-436b-859a-a17fae6ca7b8/.system_generated/steps/120/output.txt`）
  - 含 `tests/test-rag-mcp-config.sh`（212 passed）、`tests/test-rag-installer.sh`（283 passed）、`tests/test-ac-installer.sh`（105 passed）、`tests/test-installer.sh`（208 passed）、`tests/test-uninstall.sh`（123 passed）、`tests/test-ac-mcp-config.sh`（195 passed）及全數 20 shell suites、267 `bdd-acceptance/tools/tests`、66 `tests/test_*_bdd.py`（1 skipped）。
- **未驗證**：
  - `shellcheck -S warning` → macOS 本機未安裝 `shellcheck`（`tests/run-all.sh` 標記 SKIPPED，待 CI 驗證）。
  - Windows Server 2022（`wf-win-2022`）Git Bash + 原生 Python 3.12 實機複測 → 屬 M8 整合重測範圍，macOS 已透過單元與 `WF_TEST_FORCE_WINDOWS=1` 模擬驗證。

## 3. 下一步
1. 整合者對 `feat/win-e2e-compat-p2-installer-mcp`（SHA `1f734079e1a7aba669fa2c8ce6910d39df30fec2`）執行 `./scripts/invoke-reviewer.sh` 送交獨立唯讀審查。
2. 審查通過並依 M3 → M6 順序 squash 合併至 `feat/win-e2e-compat` 後，於 M8 在 Windows VM 實機重測 `install.sh --with-rag C:/... --ac-root C:/...` 與 `uninstall.sh`。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 測試注入旗標：`WF_TEST_FORCE_WINDOWS=1`（僅供 POSIX 主機單元測試模擬 Windows 行為，預設為 `0`）。
