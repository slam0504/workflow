# 交接紀錄：windows-p0-compat-p1-impl

- **一句話結論**：已完成 R1 審查修正並於 `8ce619184ce5ac3cb84141804d8a806f4be94179` 全數通過 macOS `tests/run-all.sh`（6/6）與含 GCP Windows 實機之完整 `ac_trace.py --run`（12/12），待 R2 獨立唯讀審查。
- **關鍵事實（最多 5 行）**：
  1. R1 修正範圍：`lib/wf-dispatch.sh`（`_wf_build_rag_guidance()` 改用 `wf_python_bin 2>/dev/null || printf 'python3\n'` 並以 `_wf_shell_quote` 引號處理 Python 路徑）、`tests/test_windows_p0_bdd.py`，以及 `workflow-records/windows-p0-compat/handoff-p1.md`；`plan.md` 已補列 `teamwork-workflow/tests/selftest.sh`。
  2. R1 修正後測試檔 diff 僅強化 `WINP0_S02_1`（獨立構造完整預期 bytes 逐位元組比對 `claude` stdout 與 `codex` file 模式）、補充 `WINP0_S04_1`（隔離 PATH 下檢查 `lib/wf-dispatch.sh` `Allowed read-only CLI:` 回退至 `python` 路徑）、改善 `WINP0_S05_2`（`archive_path` 改置 `TemporaryDirectory`），無任何斷言削弱。
  3. macOS 完整測試 `PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin /bin/bash tests/run-all.sh` 於 `8ce619184ce5ac3cb84141804d8a806f4be94179` 通過（6/6 階段全綠：42 腳本 `bash -n` 與 `shellcheck -S warning`、16 shell 套件含 `test-rag-dispatch.sh` 123/123、2 品質閘門、267 BDD 單元測試、25 本地測試 + 1 sandbox skip、工作目錄乾淨）。
  4. 完整 BDD 驗收 `ac_trace.py --run` 於 `8ce619184ce5ac3cb84141804d8a806f4be94179` 通過（12/12 案例全綠，含 `WINP0_S05_2` 於 GCP `wf-win-2022` 實機通過 267/267 `bdd-acceptance` 測試；報告：`windows-p0-compat/acceptance-run-p1.md`，紅燈報告：`windows-p0-compat/red-p1.md`）。
  5. 下一步：送交獨立唯讀 Codex Reviewer 執行 R2 審查（`windows-p0-compat/review-p1-r2.md`），通過後進行 4.5 squash 合併與 4.6 整合驗證。

- **目前狀態**：待 R2 審查（分支：`feat/windows-p0-compat-p1-impl`，最新 SHA：`8ce619184ce5ac3cb84141804d8a806f4be94179`）
- **基準起點**：`windows-p0-compat-base-v1`（`117c44affb04e3875c563c9c84ecf0ff274f8dfc`）
- **相關連結**：規劃書 `windows-p0-compat-plan-v1`（`windows-p0-compat/plan.md`）｜ 核准紀錄 `windows-p0-compat/acceptance-approval-v1.md` ｜ 票單 `windows-p0-compat-plan-v1` ｜ R1 審查紀錄 `windows-p0-compat/review-p1-r1.md`

## 1. 已做的決定
- **Windows 目錄連結（P0-1）**：`_wf_is_windows` 偵測 MSYS/MINGW/CYGWIN，新增 `wf_create_dir_link()` 以 `MSYS2_ARG_CONV_EXCL="/J" cmd //c mklink /J` 建立 NTFS Directory Junction（POSIX 維持 `ln -s`）；實測 MSYS2 將 Junction 視為符號連結（`[ -L ]` 為真、`rmdir` 回報 `Not a directory`），因此 `uninstall.sh` 改先 `rm -f` 再回退 `rmdir`，確保不遞迴刪除原 repo 檔案。
- **Prompt 傳遞改走 `stdin`（P0-2）**：`lib/wf-dispatch.sh` 呼叫 `claude` 與 `codex`（stdout 與 file 雙模式）全面移除 `-- "$PROMPT_TEXT"` 位置參數，改以暫存檔 `< "$PROMPT_TMP"` 經 `stdin` 傳遞提示詞與 RAG guidance，消除 Windows `.cmd` `%*` 換行截斷與 8,191 字元上限；並同步調整受影響之 5 支既有 shell 測試（`tests/test-adapter.sh`、`tests/test-rag-dispatch.sh`、`tests/test-reviewer-adapter.sh`、`teamwork-workflow/tests/test-entries.sh`、`teamwork-workflow/tests/selftest.sh`）改檢查 `stdin` 負載且斷言無 `--`／prompt 於 argv。
- **Windows `.cmd` CLI 解析（P0-2 實機修正）**：實機發現 Git Bash `command -v claude` 不自動匹配 `claude.cmd`，於 `lib/workflow-common.sh` 新增 `wf_resolve_cli_bin()` 並在 `lib/wf-dispatch.sh` 與 `install.sh` 採用，於 Windows 回退解析 `${bin}.cmd`。
- **CRLF 與 Windows 磁碟機路徑（P0-3）**：`wf_cfg_validate` 去除行末 `\r` 並接受安全 Windows 磁碟機前綴路徑（`[A-Za-z]:/...`），維持共用字元檢查 `_wf_value_is_safe`（拒絕換行、CR、`$` 與反引號）；`wf_config_state` 忽略 CRLF/LF 差異；新增 `wf_norm_path()` 並接線於 `invoke-planner.sh`、`invoke-auditor.sh`、`invoke-reviewer.sh` 與 `lib/rag-mcp-config.sh`。
- **Python 3.9+ 解析與唯讀 git 物件清理（P0-4／P0-5）**：新增 `wf_python_bin()` 依序嘗試 `python3`、`python`（跳過 exit 9009 stub 與 <3.9 版本），並於 `lib/wf-dispatch.sh` 之 `_wf_build_rag_guidance()` 改採 `wf_python_bin 2>/dev/null || printf 'python3\n'` 與 `_wf_shell_quote` 組成 `Allowed read-only CLI:`；`bdd-acceptance/tools/tests/helpers.py` 之 `remove_loose_object()` 刪除前先 `os.chmod(obj, 0o600)` 避免 Windows `WinError 5`。

## 2. 已驗證／未驗證
- **已驗證**：
  - `PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin /bin/bash tests/run-all.sh` → 通過（受測 SHA：`8ce619184ce5ac3cb84141804d8a806f4be94179`；6/6 階段全綠）
  - `PYTHONDONTWRITEBYTECODE=1 WINP0_RUN_GCP_SANDBOX=1 python3 bdd-acceptance/tools/ac_trace.py --run ...` → 通過（受測 SHA：`8ce619184ce5ac3cb84141804d8a806f4be94179`；12/12 案例全綠，含 `WINP0_S05_2` Windows 實機 267/267 測試；報告：`windows-p0-compat/acceptance-run-p1.md`）
- **未驗證**：
  - 整合分支 `feat/windows-p0-compat` 上 squash 合併後之 4.6 整合驗證與 `--verify-chain` → 須待 R2 審查通過與 4.5 合併後執行。

## 3. 下一步
1. 送交獨立唯讀 Codex Reviewer 執行 R2 審查（`windows-p0-compat/review-p1-r2.md`）。
2. 通過後依 4.5 squash 合併至 `feat/windows-p0-compat` 並執行 4.6 整合驗證。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 執行 `WINP0_S05_2` 實機 Windows 驗收須設定 `WINP0_RUN_GCP_SANDBOX=1`、`WINP0_GCP_PROJECT=wf-win-test-20261211`、`WINP0_GCP_ZONE=asia-east1-b`、`WINP0_GCP_INSTANCE=wf-win-2022`（預設值同此）；未設 `WINP0_RUN_GCP_SANDBOX=1` 時該測試以 `AC-MISSING:` skip。
