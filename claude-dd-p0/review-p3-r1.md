本輪需修正：CI 的 ShellCheck 未覆蓋全部腳本，新增的 hook 安裝指令也無法用於 linked worktree。

- 審查對象：`claude-dd-p0-p3` 第 1 輪
- 基準 SHA：`9cdfd7d3e62adf6cce0620912d2d5f411e92f1e8`
- 受審 SHA：`5271332e453861249764e3f07f9035548ddb9b6b`
- 依據：已讀指定 skill、草案第 3 節、第 4 節共同規則及 4.4、規劃書與 `handoff-p3.md`。
- 範圍核對：HEAD 等於受審 SHA；工作樹乾淨；六個變更檔案均在 p3 授權範圍內。本輪未修改檔案或執行 git 寫入。

**問題清單**

1. **[P2／需修正] ShellCheck 漏檢一支既有腳本，未達規劃書要求。**  
   [ci.yml:29](/Users/eason/playground/workflow-p0-p3/.github/workflows/ci.yml:29) 使用固定清單，只涵蓋九支腳本。以 `git ls-files '*.sh'` 比對，受審版本共有十支，漏掉 `git-branch-workflow/sim-v0.5.sh`。規劃書 p3 完成條件要求 `shellcheck -S warning` 覆蓋所有腳本；目前漏檢檔案即使出現 warning，這個 CI 步驟仍不會檢查。請以完整腳本清單執行 ShellCheck，並驗證涵蓋範圍。

2. **[P2／需修正] hook 安裝範例無法在本工作流的 linked worktree 使用。**  
   [workflow-qa/README.md:51](/Users/eason/playground/workflow-p0-p3/workflow-qa/README.md:51) 指示直接寫入 `.git/hooks/pre-commit`，但 linked worktree 的 `.git` 是一般檔案；本次工作目錄也已確認如此，因此照做會因路徑不是目錄而失敗，無法安裝檢查。請透過 git 查詢有效 hooks 路徑，並說明既有 hook 的整合方式，避免直接附加內容到既有腳本。

**驗證結果**

本輪實際執行：

- 全部十支 `.sh` 分別以 `/bin/bash -n` 檢查：通過。
- `/bin/bash` 版本：`3.2.57(1)-release`。
- `doc-size-gate.sh --ci`：通過；三個列管檔案分別為 `6545/16000`、`7316/24000`、`10744/20000` bytes。
- `doc-size-gate.sh --staged`：通過，輸出確認使用 `HEAD:workflow-qa/doc-size-limits.conf`。
- 同時指定 `--ci --staged`：如預期拒絕，exit code 為 `2`。
- 指定 SHA 區間的 `git diff --check`：通過。
- CI ShellCheck 清單與受版控腳本清單比對：確認漏檢上述一支腳本。

靜態檢查已確認：設定值符合規劃書；腳本包含數值格式、最多十二位數、正整數檢查，以及直接目標／設定檔的 symlink 拒絕邏輯。

**未驗證項目**

- 未重跑 `test-doc-size-gate.sh`、`teamwork-workflow/tests/selftest.sh`、`sim-v0.6.sh`：它們會建立暫存檔或測試 repo，受本輪唯讀限制。
- 未執行 ShellCheck：本機未安裝。
- 未執行完整 YAML／Actions schema 驗證：本機未提供相關解析工具。
- 未查證遠端 GitHub Actions runner 結果。
- 交接紀錄所載「19 項通過」及四組 quiet-error 掃描結果，本輪未獨立重現；不列為本輪實測。
- p1／p2 合併後的整合驗證與使用者驗收不在本輪證據範圍內。

**試跑觀察**

- 初始使用系統 `git` 時，出現 sandbox 禁止建立 `/tmp/xcrun_db-*` 快取的訊息；改用已安裝的 Command Line Tools git 直接完成唯讀核對，未提高權限。
- README 的 `bash -n script1 script2` 寫法只會解析第一支腳本，後者是位置參數。建議改為逐檔檢查；本輪已逐檔檢查全部十支。
- 本輪無環境安裝、無 git 寫入，也未請求放寬唯讀限制。

審查結論：需修正