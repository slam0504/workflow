M8 第 1 輪未發現阻塞問題；兩項文件一致性問題列為建議。測試結論區分本次實測與既有 log，不將唯讀環境下未重跑的測試寫成已重跑。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p10`
- 受審提交：`f1f3f86eb11907853a5e493e35bf16d0c9cf116d`，基準為 `b86ee58`。
- 依據：指定的 `request.md`、`milestones.md` M8、外部 `audit-checklist.md`，以及同一 run 目錄的 `review-pack.md`、`logs/m8-r1.log`。
- 已核對七份文件的變更、相關調度器與新舊入口、測試斷言及原始執行紀錄。提交只變更 M8 允許的七份文件，未修改禁止範圍、測試或大小上限設定。

以下程式庫路徑均相對於 `/tmp/workflow-p10`。

## 2. 驗收標準逐項核對

| M8 驗收項目 | 核對結果與證據 |
|---|---|
| SKILL 改用中立角色與新入口 | 符合。`teamwork-workflow/skill/SKILL.md:29–39` 以角色描述分工；`:52–62`、`:84–101` 使用新入口、`roles.conf` 與 exit 5 處理。frontmatter 保留，必要參照檔仍存在。 |
| 規格中立化與 1-Agent 隔離 | 符合。`teamwork-workflow/teamwork-spec.md:14–44` 明列角色解析、全新唯讀程序、獨立子任務及禁止同對話自審；`:55–84` 更新規劃、里程碑與最終審計入口。 |
| Adapter 說明與模型映射集中 | 符合。`teamwork-workflow/skill/references/runtime-adapters.md:7–46` 說明註冊表、模型等級、角色分配及隔離方式；對照 `agents.d/*.sh` 與 `lib/wf-dispatch.sh:304–439`，主要契約相符。 |
| 其餘參考文件中立化、範例不變 | 符合。`roles.md:46–51,109–115` 改為中立角色；`audit-checklist.md` 僅中立化名稱，雙層阻塞規則保留。`artifacts.md:57–83` 的 milestones 範例未被修改；原始 log 第 48 行記錄範例直接驗證通過。 |
| README 改用統一安裝器 | 符合。`teamwork-workflow/README.md:35–51` 指向 `install.sh`、狀態查詢及卸載，未保留手動建立 symlink 的命令。 |
| 文件門禁與既有測試 | 本次實測：大小門禁 exit 0，SKILL 10,060／16,000 bytes、規格 12,473／24,000 bytes；中立性檢查 exit 0，七份目標、一份 adapter 豁免。既有測試證據見下段。 |

`logs/m8-r1.log:1` 的 SHA 與受審 HEAD 相同；逐行計數也與摘要一致：

- `:3–183`：selftest **177 PASS、0 FAIL**，`RC_SELFTEST=0`。
- `:184–374`：入口測試 **188 PASS、0 FAIL**，`RC_ENTRIES=0`。
- `:375–402`：門禁及大小門禁測試 **19 PASS、0 FAIL**，`RC_QA=0`。

本次另外執行 Teamwork 腳本與測試的 `/bin/bash -n`、`git diff --check HEAD^ HEAD`，均 exit 0。`git status --porcelain --untracked-files=all` exit 0、stdout 為空；git 同時回報沙盒禁止建立 xcrun 快取的 stderr 診斷。

反偷懶核對：M8 未刪改或弱化測試；文件門禁直接檢查真實文件。入口測試雖以 mock CLI 代替外部模型，但仍執行真實入口、調度與產物驗證，並檢查輸出內容及副作用，未見將本次受測邏輯本身 mock 掉的情形。

## 3. 問題清單

**[阻塞] 無。**

1. **[建議] 舊入口已成為 wrapper 的敘述早於本工作樹狀態。**  
   `teamwork-workflow/README.md:33`、`skill/references/runtime-adapters.md:48` 宣稱舊入口已固定 `--agent` 轉呼叫新入口；但目前 `invoke-claude-planner.sh:122–146`、`invoke-codex-auditor.sh:160–189` 仍直接組裝 CLI。對抗查證後確認：wrapper 改寫屬平行的 M6，M8 不依賴 M6，且新流程已指向正確入口，因此不升為阻塞。建議改成符合目前狀態的措辭，或在整合 M6 後核對。

2. **[建議] README 的補驗指令應明確指定工作目錄與子命令。**  
   `teamwork-workflow/README.md:52` 寫成 `bash skill/scripts/check-artifacts.sh milestones|audit <output>`；前文要求從 repo 根目錄操作，此處路徑不一致，`|` 也會被 shell 解讀為管線。建議分別列出從 repo 根目錄可執行的 `milestones`、`audit` 指令。入口本身會印出正確補驗命令（`invoke-planner.sh:270–271`、`invoke-auditor.sh:337–338`），錯誤亦會明確回報，未同時滿足第二層重大三條件。

## 4. 未驗證項目與原因

- **未在本次重跑完整 selftest、入口測試與大小門禁測試**：它們會建立暫存檔、fixture 或測試 repo，違反本次嚴格唯讀限制。依據包括 `tests/scan-quiet.sh:13–24`、`teamwork-workflow/tests/selftest.sh:86–94`、`tests/helpers.sh:15–21`。上述通過數來自已讀取、SHA 相符的既有 log。
- **無法確認「每改完一個檔案即跑測試」的歷史操作**：現有 log 證明最終提交的測試結果，不能證明七次逐檔驗證均發生。
- **未驗證真實 Agent CLI 與人工接續的完整執行**：既有入口測試使用 mock CLI；本次核對其契約與文件一致性，未將其當成真實模型整合驗證。
- **未執行 ShellCheck 或全專案最終驗收**：M8 未修改 shell；本機缺少 ShellCheck 已記錄於審查包。其他里程碑及全部 AC 的整合結果仍須由後續總驗收確認。

審計結論：通過