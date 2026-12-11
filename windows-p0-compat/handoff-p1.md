# 交接紀錄：windows-p0-compat-p1-impl

- **一句話結論**：已完成 Windows Git Bash P0 全部 5 項相容性改造與 12 筆 BDD 驗收（含 GCP Windows Server 2022 實機 267/267 BDD 測試全綠），待 4.4 獨立唯讀審查（最新 SHA：`fcb715787920e5dd154a4ed486316343e519903b`）。
- **關鍵事實（最多 5 行）**：
  1. 變更範圍：`lib/installer-lib.sh`、`install.sh`、`uninstall.sh`、`lib/workflow-common.sh`、`lib/wf-dispatch.sh`、`lib/rag-mcp-config.sh`、`teamwork-workflow/skill/scripts/{invoke-planner.sh,invoke-auditor.sh}`、`git-branch-workflow/skill/scripts/invoke-reviewer.sh`、`bdd-acceptance/tools/tests/helpers.py`、`tests/run-all.sh`、既有受 `stdin` 影響之 5 支 shell 測試，以及 `docs/acceptance/windows-p0-compat.tests.md`、`tests/test_windows_p0_bdd.py`。
  2. macOS 完整測試 `/bin/bash tests/run-all.sh` 通過（6/6 階段全綠：42 腳本 `bash -n` 與 `shellcheck -S warning`、16 shell 套件、2 品質閘門、267 BDD 單元測試、25 本地測試 + 1 sandbox skip、工作目錄乾淨；受測 SHA `fcb715787920e5dd154a4ed486316343e519903b`）。
  3. 完整 BDD 驗收 `ac_trace.py --run` 通過（12/12 案例全綠，含 `WINP0_S05_2` 於 GCP `wf-win-2022` 實機通過 Junction 安裝／`--status ok`／已安裝 `invoke-planner.sh`／12,000 字多行 `.cmd` `stdin` 零截斷／CRLF `roles.conf`／`C:\Gas` 路徑／安全卸載／267/267 `bdd-acceptance` 測試；報告：`windows-p0-compat/acceptance-run-p1.md`，紅燈報告：`windows-p0-compat/red-p1.md`）。
  4. 紅燈 commit `ed89af77af2515483be0ef1a6a470d8e31d3bcb1` 之後，`tests/test_windows_p0_bdd.py` 僅於 commit `fcb7157` 增加 4 行 `gcloud compute ssh` 的 `ServerAliveInterval=30`／`ServerAliveCountMax=40` 連線保活參數，未更動任何斷言、測試條件或資料來源宣告。
  5. 下一步：由獨立唯讀審查者執行 4.4 審查（含 `bdd-acceptance` 既有 7 項＋新增 6 項），通過後進入 4.5 squash 合併與 4.6 整合驗證。

- **目前狀態**：待審查（分支：`feat/windows-p0-compat-p1-impl`，最新 SHA：`fcb715787920e5dd154a4ed486316343e519903b`）
- **基準起點**：`windows-p0-compat-base-v1`（`117c44affb04e3875c563c9c84ecf0ff274f8dfc`）
- **相關連結**：規劃書 `windows-p0-compat-plan-v1`（`windows-p0-compat/plan.md`）｜ 核准紀錄 `windows-p0-compat/acceptance-approval-v1.md` ｜ 票單 `windows-p0-compat-plan-v1` ｜ 審查紀錄 `windows-p0-compat/review-p1-r1.md`（待產出）

## 1. 已做的決定
- **Windows 目錄連結（P0-1）**：`_wf_is_windows` 偵測 MSYS/MINGW/CYGWIN，新增 `wf_create_dir_link()` 以 `MSYS2_ARG_CONV_EXCL="/J" cmd //c mklink /J` 建立 NTFS Directory Junction（POSIX 維持 `ln -s`）；實測 MSYS2 將 Junction 視為符號連結（`[ -L ]` 為真、`rmdir` 回報 `Not a directory`），因此 `uninstall.sh` 改先 `rm -f` 再回退 `rmdir`，確保不遞迴刪除原 repo 檔案。
- **Prompt 傳遞改走 `stdin`（P0-2）**：`lib/wf-dispatch.sh` 呼叫 `claude` 與 `codex`（stdout 與 file 雙模式）全面移除 `-- "$PROMPT_TEXT"` 位置參數，改以暫存檔 `< "$PROMPT_TMP"` 經 `stdin` 傳遞提示詞與 RAG guidance，消除 Windows `.cmd` `%*` 換行截斷與 8,191 字元上限；並同步調整受影響之 5 支既有 shell 測試改檢查 `stdin` 負載且斷言無 `--`／prompt 於 argv。
- **Windows `.cmd` CLI 解析（P0-2 實機修正）**：實機發現 Git Bash `command -v claude` 不自動匹配 `claude.cmd`，於 `lib/workflow-common.sh` 新增 `wf_resolve_cli_bin()` 並在 `lib/wf-dispatch.sh` 與 `install.sh` 採用，於 Windows 回退解析 `${bin}.cmd`。
- **CRLF 與 Windows 磁碟機路徑（P0-3）**：`wf_cfg_validate` 去除 `\r` 並接受安全 Windows 磁碟機前綴路徑（`C:/...`、`C:\...`），維持防注入（拒 `$`、`` ` ``、`;`、`|`、`&`、`<`、`>`、換行、雙引號）；`wf_config_state` 忽略 CRLF/LF 差異；新增 `wf_norm_path()` 並接線於 `invoke-planner.sh`、`invoke-auditor.sh`、`invoke-reviewer.sh` 與 `lib/rag-mcp-config.sh`。
- **Python 3.9+ 解析與唯讀 git 物件清理（P0-4／P0-5）**：新增 `wf_python_bin()` 依序驗證 `python3` → `python` → `py -3`（跳過 exit 9009 stub 與 <3.9 版本）；`bdd-acceptance/tools/tests/helpers.py` 之 `remove_loose_object()` 刪除前先 `os.chmod(obj, 0o600)` 避免 Windows `WinError 5`。

## 2. 已驗證／未驗證
- **已驗證**：
  - `PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin /bin/bash tests/run-all.sh` → 通過（受測 SHA：`fcb715787920e5dd154a4ed486316343e519903b`；6/6 階段全綠）
  - `PYTHONDONTWRITEBYTECODE=1 WINP0_RUN_GCP_SANDBOX=1 python3 bdd-acceptance/tools/ac_trace.py --run ...` → 通過（受測 SHA：`fcb715787920e5dd154a4ed486316343e519903b`；12/12 案例全綠，含 `WINP0_S05_2` Windows 實機 267/267 測試；報告：`windows-p0-compat/acceptance-run-p1.md`）
- **未驗證**：
  - 整合分支 `feat/windows-p0-compat` 上 squash 合併後之 4.6 整合驗證與 `--verify-chain` → 須待 4.4 審查通過與 4.5 合併後執行。

## 3. 下一步
1. 由獨立唯讀 Codex Reviewer 執行 4.4 審查（`windows-p0-compat/review-p1-r1.md`）。
2. 審查通過後依 4.5 squash 合併至 `feat/windows-p0-compat`，並執行 4.6 整合驗證（`tests/run-all.sh`＋完整 `ac_trace.py --run`＋`ac_trace.py --verify-chain`）。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 執行 `WINP0_S05_2` 實機 Windows 驗收須設定 `WINP0_RUN_GCP_SANDBOX=1`、`WINP0_GCP_PROJECT=wf-win-test-20261211`、`WINP0_GCP_ZONE=asia-east1-b`、`WINP0_GCP_INSTANCE=wf-win-2022`（預設值同此）；未設 `WINP0_RUN_GCP_SANDBOX=1` 時該測試以 `AC-MISSING:` skip。
