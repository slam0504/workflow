M6 第 2 輪未發現阻塞問題；上一輪的 dry-run 輸出相容性問題已修正。完整測試採保存證據核對，本次獨立重跑受唯讀沙盒限制。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p9`，實體路徑 `/private/tmp/workflow-p9`。
- 基準：`b86ee58`；受審 HEAD：`32f5bbdf4be3f57b16da57aca4f501d2b7932792`。
- 已讀指定的 `request.md`、`milestones.md` M6、`audit-checklist.md`，以及上一輪報告、此次審查包與 `logs/m6-r2.log`。
- 已核對兩支 wrapper、共用入口、調度器、Claude／Codex adapter 及相關測試。全程未修改檔案，未執行 git 寫入。

以下程式路徑皆相對於 `/tmp/workflow-p9`；執行紀錄路徑相對於指定需求檔所在目錄。

## 2. 驗收標準逐項核對

| 項目 | 核對結果與證據 |
|---|---|
| 修改範圍 | 符合。`git diff --name-only b86ee58..HEAD` 僅列出兩支允許修改的 wrapper；禁止修改的測試、共用入口與 `check-artifacts.sh` 差異為空。 |
| 固定 Agent、不依賴設定檔 | 符合。`invoke-claude-planner.sh:109` 固定 `--agent claude`；`invoke-codex-auditor.sh:167` 固定 `--agent codex`。本次設定 `HOME=/nonexistent WORKFLOW_CONFIG=/nonexistent`，20 組 dry-run 均 exit 0。 |
| 保留選項、usage 與參數轉交 | 已對照基準。Planner 選項與轉交位於 `invoke-claude-planner.sh:30–114`；Auditor 位於 `invoke-codex-auditor.sh:36–182`，包含確認輪與範圍的相依檢查。 |
| 消除重複 prompt | 符合。wrapper 不再組裝 prompt；正式執行分別由 `invoke-claude-planner.sh:158`、`invoke-codex-auditor.sh:226` 直接轉交共用入口。 |
| dry-run 輸出相容性 | 符合本次實測範圍。20 組完整 stdout 位元組比對全部一致，涵蓋 Git／非 Git 目錄、有無模型參數、Planner context、Auditor milestone／final／3C，以及含空白的輸出路徑。 |
| AC-2：唯讀與隔離 | 未發現本次修改削弱護欄。實際呼叫仍經 `lib/wf-dispatch.sh:438–450` 驗證指令；adapter 保留 Claude 工具限制與 Codex `-s read-only`。 |
| AC-4：Bash 相容性 | 本機 `/bin/bash` 為 3.2.57；兩支 wrapper 分別執行 `/bin/bash -n` 均 exit 0，20 組 dry-run 亦由該版本執行。ShellCheck 未安裝。 |
| AC-5：回歸與工作樹 | `logs/m6-r2.log:1` 綁定受審 SHA；重新計數得到 selftest 177 筆 PASS、入口測試 188 筆 PASS，與紀錄的 exit 0 相符（`:183`、`:373–374`）。本次審查前後工作樹均乾淨，`git diff --check b86ee58..HEAD` exit 0。 |

**比對方法限制：**基準腳本使用 heredoc，原樣執行會被沙盒禁止建立暫存檔。本次僅在記憶體中固定基準的腳本目錄，並略過不參與 dry-run 輸出的 prompt 組裝；其參數解析、路徑計算及 dry-run 輸出程式保留原樣。比對器結果為 `EXACT_MATCH_CASES=20`、exit 0；這不是基準完整腳本的原樣重跑。

## 3. 問題清單與對抗查證

**[阻塞] 無。**

上一輪 B1 已重新查證，並非直接採信修正宣告：

- Planner 在 `invoke-claude-planner.sh:128–154`、Auditor 在 `invoke-codex-auditor.sh:196–222` 移除新增的調度資訊、重複欄位及 command 尾端的額外 `--`。
- 本次完整輸出比對支持 B1 已解除。
- 正式執行仍直接轉交共用入口，輸出格式處理沒有改動實際唯讀指令。

反偷懶檢查未發現刪改既有測試、越界修改或新增 stub。入口測試使用 mock CLI 模擬外部程序，但仍實際執行調度與產物檢查，包含拒絕無效產物及傳遞錯誤碼（`teamwork-workflow/tests/test-entries.sh:626–656`）；未將核心調度器替換為 mock。保存紀錄的通過筆數亦與摘要一致。

**[建議] 保留可重跑的完整輸出比對程序。**

`selftest.sh:848–850`、`:862–864` 主要檢查必要片段，不能攔截所有格式差異；`logs/m6-r2.log:375–377` 只保存比對成功摘要。建議另存完整比對命令與案例清單，方便後續重現，維持 M6 禁止修改既有測試的界線。

依雙層判定，未發現第一層產品硬阻塞；上述證據保存建議不符合第二層重大三條件，不列為阻塞。

## 4. 未驗證項目與原因

- 本次兩條完整測試指令均 exit 1，停在建立暫存目錄，尚未進入測試內容：

  ```sh
  /bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/selftest.sh
  /bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-entries.sh
  ```

  原因均為 `mktemp: Operation not permitted`。這是沙盒限制，不能當成產品測試失敗，也不能宣稱本次已獨立重跑通過。

- 未執行 ShellCheck、真實外部 Agent CLI、變異測試及全專案最終驗收套件。
- 未取得能獨立證明「修改前先跑 selftest 基準」的歷史執行證據；此次紀錄綁定的是修改後 SHA。
- Git 出現無法建立 `xcrun` 快取的沙盒訊息，但仍回傳提交、差異與狀態資料。

本結論限於 M6 wrapper 相容性與回歸審計，不代表整個專案已完成最終驗收。

審計結論：通過