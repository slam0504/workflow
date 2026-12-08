claude-dd-p0-p2 第 1 輪審查需修正：新增的 trailer 互斥規則尚未完整落實至 commit 前核對。

- 基準 SHA：`9cdfd7d3e62adf6cce0620912d2d5f411e92f1e8`
- 受審 SHA：`e186bd9f8eafef1146bbab576ab7edbd2b878227`
- 依據：指定的 [plan.md](/Users/eason/playground/workflow-records/claude-dd-p0/plan.md)、[handoff-p2.md](/Users/eason/playground/workflow-records/claude-dd-p0/handoff-p2.md) 與草案 §4.4。
- 本次 HEAD 等於受審 SHA，工作目錄乾淨；差異僅含規劃範圍內四個檔案。

**問題清單**

1. **[阻塞／第一層：契約完成條件未達] 一般審查路徑仍接受混用免審 trailer。**  
   草案 [§5.2](/Users/eason/playground/workflow-p0-p2/git-branch-workflow/git-branch-workflow-draft.md:510) 要求 `Reviewed-SHA` 與 `Skip-Review`／`Skip-Reviewed-SHA` 嚴格互斥，但 [skill 的一般訊息核對](/Users/eason/playground/workflow-p0-p2/git-branch-workflow/skill/SKILL.md:109) 只核對 `Phase`、`Reviewed-SHA`、`Refs`，未拒絕另外兩個欄位。

   本次直接擷取該核對區塊，以 stdin 提供訊息、未建立檔案，得到：

   ```text
   regular_valid: exit=0
   regular_mixed_skip: exit=0
   ```

   因此同時包含三個欄位的訊息仍通過 commit 前檢查；直到 §4.8 才被拒絕，屆時錯誤紀錄已經提交。請在一般路徑明確拒絕兩個免審欄位，並補上對應負向測試；目前新增測試只驗證免審核對拒絕 `Reviewed-SHA`，未涵蓋反方向。

2. **[建議] 免審理由欄位應核對唯一性與階段。**  
   [免審訊息核對](/Users/eason/playground/workflow-p0-p2/git-branch-workflow/skill/SKILL.md:123) 僅檢查 `Skip-Review` 非空。本次提供兩行互相矛盾、其中一行指向其他階段的值，結果仍為 `exit=0`。建議核對只有一行、階段相符且理由非空。

3. **[建議] 說明免審是否限於本機合併。**  
   新增免審路徑使用 `SKIP_REVIEWED`，但 [§4.9 同步核對](/Users/eason/playground/workflow-p0-p2/git-branch-workflow/git-branch-workflow-draft.md:370) 仍只接受 `$REVIEWED` 與 `Reviewed-SHA`。合法免審 commit 走 MR 時會被擋下。建議明訂目前限制，或補齊對應路徑與模擬。

**驗證結果**

- `/bin/bash -n git-branch-workflow/sim-v0.6.sh`：通過。
- `git diff --check <基準 SHA> <受審 SHA>`：通過。
- skill 大小：`13656 bytes`，低於 `20000 bytes`。
- 執行環境：`/bin/bash 3.2.57`。
- 四組唯讀訊息核對：合法一般訊息、合法免審訊息均通過；混用欄位、重複矛盾理由也通過，結果如上述問題。
- 已逐項檢查差異：版本更新、規劃審查包、高風險獨立階段、舉證原則、雙層阻塞、`3C`、驗證警訊與精簡交接格式均有對應內容。

**未驗證項目**

- 完整 `sim-v0.6.sh`：依唯讀審查規範未執行，因其會建立 repo、commit、push 與刪除分支。交接所載「85 過 0 敗」屬執行者回報，本次未獨立重現。
- ShellCheck：本機未找到指令。
- GitHub Actions、跨階段整合與實際 MR 操作：本次未執行。

**試跑觀察**

Git 唯讀命令產生 macOS `xcrun_db` 暫存快取權限訊息，但仍取得 SHA、差異與狀態；未因此改用寫入操作。本次未修改檔案、未執行 Git 寫入。建議整合者將上述核對缺口與驗證限制轉記至 `trial-log.md`。

審查結論：需修正