本輪通過，無阻塞問題；有一項契約說明建議。審查全程未修改檔案、未執行 git 寫入。

1. **審查範圍與版本**

   - 目標：`readme-guide-p1` 第 1 輪。
   - 工作目錄：`/private/tmp/workflow-readme-p1`。
   - 基準 SHA：`ff7d7787032e014fed763f5bfff245b40ed14249`
   - 受審 SHA：`e0ac5129299527f2d8081686551ee7ee8e12bf17`，與本次查詢 HEAD 相符。
   - 已讀指定草案第 3 節、共同規則及第 4.4 節，並核對交接紀錄；交接中的兩個 SHA 與變更範圍一致（`/Users/eason/playground/workflow-records/readme-guide/handoff-p1.md:3–6`）。

2. **問題清單**

   **[阻塞] 無。**

   **[建議] 補充 `readonly_argv` 必須輸出完整命令列。**  
   `README.md:146` 目前只寫「每行輸出一個唯讀 CLI 參數」。實際調度器要求第一行等於 `agent_<id>_cli_bin` 的輸出，否則回傳 exit 4（`lib/wf-dispatch.sh:420–422`）；內建 adapter 也先輸出指令名稱（`agents.d/claude.sh:20–23`、`agents.d/codex.sh:25–27`）。建議補上：「第一行為 CLI 指令名稱，其後每行一個參數」。

   此說明沿用基準版本；誤用會明確報錯，未符合第二層重大三條件，因此列為建議。

3. **驗證結果**

   | 檢查 | 本輪結果與證據 |
   |---|---|
   | 變更範圍 | `git diff --name-status <基準> <受審>` 僅輸出 `M README.md`；`--numstat` 為 `113 179 README.md`，無其他檔案變更。 |
   | Agent 中立性 | `/bin/bash workflow-qa/check-agent-neutrality.sh --ci` 通過：`OK: agent-neutrality check passed (10 targets checked, 1 exempted by file allowlist)`。 |
   | 文件大小 | `/bin/bash workflow-qa/doc-size-gate.sh --ci` 通過：四項分別為 `10060 <= 16000`、`12473 <= 24000`、`14326 <= 20000`、`29320 <= 36000 bytes`。 |
   | README 格式 | 直接執行本機快取的 `readme-guide` 0.1.0，參數為 `check README.md --type web-app --lang zh-TW`；exit 0，`0 個錯誤、1 個警告`，僅 `IMG005` 缺少畫面／線上展示。與交接紀錄第 8 行一致。 |
   | 路徑、連結及差異格式 | 唯讀 Python 檢查輸出 `RELATIVE_LINKS 9 missing []`、`PATHS 22 missing []`；`git diff --check <基準> <受審>` exit 0。 |

   內容核對結果：

   - **指令、旗標及測試入口一致**：已執行安裝／卸載器 `--help` 核對旗標；README 所述 11 項 shell 套件、兩項品質檢查與 Python 測試入口符合 `tests/run-all.sh:65–103`。
   - **環境變數與角色配置一致**：設定路徑、skills 目錄覆寫分別符合 `install.sh:66–82`、`lib/workflow-common.sh:77–94`、`:180–199`；語言優先序與回退符合 `lib/i18n.sh:140–151`、`:191–203`。七種 Agent 組合已直接呼叫 `wf_default_assignment`，輸出皆符合 `README.md:113–117`。
   - **adapter 契約與授權有實際依據**：六個必要函式及兩個可選函式符合 `lib/workflow-common.sh:115–157`；註冊表實測輸出僅 `agy`、`claude`、`codex`。MIT 授權與作者名稱符合 `LICENSE:1–13`，clone URL 符合本機 `remote.origin.url`。
   - **測試數量僅作靜態核對**：AST 計數為 267 個 unittest 方法；規格案例 ID 計數為 133。這不代表本輪已執行這些測試。

4. **未驗證項目與原因**

   - 未重跑 `/bin/bash tests/run-all.sh`、完整 shell／Python 測試及交接所列的 14 項 CLI i18n 測試：它們會建立檔案或設定，例如 `tests/scan-quiet.sh:13–24`、`tests/test_cli_i18n_bdd.py:237–244`、`:351–358`，不符合本輪嚴格唯讀限制。交接的 14/14 結果僅視為提交者紀錄。
   - 未實際安裝、卸載、執行外部 Agent 或平台合併；本輪採原始碼與唯讀查詢核對。
   - 未執行 `npx --yes readme-guide@latest`，避免下載或寫入快取；改用已存在的 0.1.0 套件完成檢查，未確認它是否仍為 latest。
   - 外部 GitHub 個人頁面與 Issues 網址未連線驗證；相對連結已全部檢查。

5. **試跑觀察**

   - 系統 Git 多次顯示無法建立 `/tmp/xcrun_db-*` 快取的警告；查詢仍成功回傳，未提升權限。
   - 首次 Python 檢查因 zsh heredoc 需要暫存檔而被唯讀環境拒絕；改用 `python3 -c` 後完成相同檢查。
   - 審查前後 `git status --porcelain --untracked-files=all` 均無輸出。完整紀錄以本回覆交付，未寫入紀錄檔。

審查結論：通過