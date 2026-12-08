本輪通過：前輪兩項問題均已修正，未發現本輪修正引入需阻擋合併的問題。

- 審查對象：`claude-dd-p0-p3` 第 2 輪
- 基準 SHA：`9cdfd7d3e62adf6cce0620912d2d5f411e92f1e8`
- 受審 SHA：`075b0f8ebbbdb6cc06cb8a936cbba6bf9cc97833`
- 審查依據：指定 skill、草案第 3 節、第 4 節共同規則與 4.4、規劃書、前輪審查及交接紀錄。
- 範圍：依 4.4 重驗前輪修正及其直接影響。HEAD 等於受審 SHA、工作樹乾淨、基準為受審版本祖先；六個累計變更檔案均在 p3 授權範圍。本輪僅讀取與檢查，未修改檔案或執行 git 寫入。

**問題清單與前輪追蹤**

1. **ShellCheck 漏檢：已修正。**  
   [ci.yml:36](/Users/eason/playground/workflow-p0-p3/.github/workflows/ci.yml:36) 改用 `git ls-files -z '*.sh'` 收集受版控腳本，以陣列傳入 ShellCheck。本輪在 Bash 3.2 實際核對共十支，包含前輪漏掉的 `git-branch-workflow/sim-v0.5.sh`。

2. **linked worktree 的 hook 安裝路徑錯誤：已修正。**  
   [workflow-qa/README.md:51](/Users/eason/playground/workflow-p0-p3/workflow-qa/README.md:51) 改用 `git rev-parse --git-path hooks`，並在既有 hook 存在時改為提示人工整合；另補充 shell hook 與管理工具的整合方式。本輪查詢 linked worktree 回傳共用 hooks 目錄；以命令列設定 `core.hooksPath=.hooks` 時，也正確回傳 `.hooks`。

3. **前輪逐檔語法檢查建議：已處理。**  
   兩份 README 已改為迴圈逐檔執行 `/bin/bash -n`。

本輪新增需修正問題：無。

**驗證結果**

本輪實際執行：

- `/bin/bash`：`3.2.57(1)-release`。
- 全部十支受版控 `.sh` 逐檔執行 `/bin/bash -n`：通過。
- CI 四個多行 `run` 區塊擷取後，以 `/bin/bash -n` 檢查：全部通過；CI 檔無 Tab 字元。
- `doc-size-gate.sh --ci`：通過，三個檔案分別為 `6545/16000`、`7316/24000`、`10744/20000` bytes。
- `doc-size-gate.sh --staged`：通過，輸出確認使用 `HEAD:workflow-qa/doc-size-limits.conf`。
- 指定基準至受審 SHA 的 `git diff --check`：通過。
- r1 至 r2 僅變更 CI 與兩份 README，沒有變更 `.sh` 腳本。

**未驗證項目**

- 未重跑 `test-doc-size-gate.sh`、`teamwork-workflow/tests/selftest.sh`、`sim-v0.6.sh`：會建立測試檔或測試 repo，受本輪唯讀限制。交接所載 `PASS=19 FAIL=0` 未獨立重現。
- 未執行 ShellCheck：本機未安裝；清單涵蓋完整不代表 lint 已通過。
- 未執行完整 YAML／Actions schema 驗證，也未查證遠端 Actions 結果；上述區塊語法檢查不能替代它們。
- 未實際安裝或觸發 hook：避免寫入共用 hooks；本輪驗證限於路徑查詢與範例靜態檢查。
- p1／p2 合併後的整合驗證及使用者驗收尚不在本輪證據範圍內。

**試跑觀察**

初始系統 `git` 出現 sandbox 禁止建立 `/tmp/xcrun_db-*` 快取的訊息；改用已安裝的 Command Line Tools git 後完成唯讀核對，未提高權限。無環境安裝或其他流程核對阻擋。

審查結論：通過