M6 有一項阻塞：兩支 wrapper 的 dry-run 輸出與改前不同，未達本里程碑明定的相容性要求。固定 Agent 與唯讀參數仍有保留。

**1. 審查範圍與依據**

- 工作目錄：`/tmp/workflow-p9`，實體路徑為 `/private/tmp/workflow-p9`。
- 基準：`b86ee58`；受審提交：`73850c6bf20e5c44dcc2c4bbd0c41b86baedc931`。
- 已讀指定的 `request.md`、`milestones.md` M6、`audit-checklist.md`，以及 `review-pack.md`、`logs/m6-r1.log`。
- 已核對兩支 wrapper、共用入口、調度器、Agent adapter 與相關測試。本次未修改檔案、未執行 git 寫入。

**2. 驗收標準逐項核對**

以下程式路徑皆相對於 `/tmp/workflow-p9`。

| 核對項目 | 結果與證據 |
|---|---|
| 僅修改允許的兩支舊入口 | 符合。`git diff --name-only HEAD^ HEAD` 僅列出 `invoke-claude-planner.sh`、`invoke-codex-auditor.sh`；禁止修改的測試與共用入口之 diff 為空。 |
| 固定 Agent、不依賴設定檔 | 符合。Planner wrapper 第 109、120 行固定傳入 `--agent claude`；Auditor wrapper 第 169、192 行固定傳入 `--agent codex`。本次以 `HOME=/nonexistent WORKFLOW_CONFIG=/nonexistent` 執行兩者 dry-run，皆 exit 0。 |
| 保留選項與 usage | 已核對原始碼。兩支 wrapper 保留原選項及 usage；Auditor 的確認輪相依檢查位於第 130–144 行。無效參數的完整執行矩陣未獨立重跑。 |
| 消除重複 prompt | 符合。兩支 wrapper 不再組裝 prompt，改由 `invoke-planner.sh:213`、`invoke-auditor.sh:277` 的共用實作產生。 |
| dry-run 與改前完全一致 | **不符合，見阻塞 B1。** 必要參數仍存在，但輸出新增調度資訊，command 行也新增 `--`。 |
| AC-4：Bash 相容性與檢查 | 本機 `/bin/bash` 為 3.2.57；兩支 wrapper 的 `bash -n` exit 0，dry-run 實測成功。ShellCheck 未安裝，未驗證。 |
| AC-2／AC-5：測試與乾淨工作樹 | 保存紀錄綁定受審 SHA，記載 selftest 177 項及入口測試 188 項通過。本次重新計數與紀錄一致，但完整測試無法在唯讀沙盒重跑。審查前後 `git status --porcelain --untracked-files=all` 均為空。 |

**3. 問題清單與對抗查證**

**[阻塞] B1：舊入口直接轉出共用調度器的 dry-run 格式，破壞 M6 明定的輸出相容性。**

證據定位：

- `teamwork-workflow/skill/scripts/invoke-claude-planner.sh:120`
- `teamwork-workflow/skill/scripts/invoke-codex-auditor.sh:192`
- 轉呼叫後，共用入口直接輸出調度器內容：`invoke-planner.sh:202`、`invoke-auditor.sh:263`。
- 新增資訊及 command 尾端 `--` 來自 `lib/wf-dispatch.sh:442–450`。

已讀取基準版本核實：Planner 原第 127–136 行在未提供 context 時只輸出四行；Auditor 原第 168–181 行同樣沒有新增的調度資訊，command 尾端均為 ` <prompt>`。

本次實測：

```sh
HOME=/nonexistent WORKFLOW_CONFIG=/nonexistent \
/bin/bash teamwork-workflow/skill/scripts/invoke-claude-planner.sh \
  --workdir . --request teamwork-workflow/README.md \
  --output .scratch/m6-plan.md --dry-run
```

wrapper exit 0，但實際輸出九行，新增 `agent`、`isolation`、`prompt-file` 等資訊，command 結尾為 ` -- <prompt>`。Auditor dry-run 也有相同差異。

對抗查證結果：`--permission-mode plan`、工具限制、`--no-session-persistence`、`-s read-only`、`-o` 均仍存在，**沒有據此認定唯讀保護失效**。然而 M6 明確要求「保留完全相同的……dry-run 輸出」，因此屬第一層「規格未達」，不適用第二層重大三條件降為建議。應在允許修改的 wrapper 層恢復相容輸出。

**[建議] 增加完整輸出的相容性比對證據。**

`teamwork-workflow/tests/selftest.sh:848–850`、`:862–864` 主要檢查必要片段是否存在，無法攔截 B1。這些斷言有驗證價值，不能因此稱為假測試；但不足以證明輸出完全一致。可補充獨立比對證據，勿修改 M6 明令禁止變更的既有測試。

未發現本次提交刪改測試、加入 stub 或越界修改。保存紀錄中的通過筆數亦無漏計跡象；未執行變異測試。

**4. 未驗證項目與原因**

- 下列兩條驗收指令本次均 exit 1，原因為 `mktemp: Operation not permitted`，尚未進入測試內容；這是沙盒限制，不列為產品測試失敗：

  ```sh
  /bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/selftest.sh
  /bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-entries.sh
  ```

- `logs/m6-r1.log:182–183`、`:373–374` 記載的 177／188 項通過，屬已讀取的保存證據，並非本次獨立重跑結果。
- 未取得可證明「修改前先跑基準」的 M6 執行紀錄；現有 M6 log 已綁定修改後 SHA。
- ShellCheck、真實外部 CLI 呼叫及全專案 AC-5 套件未執行；本報告不宣稱整體專案驗收完成。
- Git 指令出現無法建立 `xcrun` 快取的沙盒訊息，但仍回傳提交、差異及狀態資料。

審計結論：需修正