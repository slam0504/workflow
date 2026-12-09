M9 第 1 輪需修正：原始執行紀錄中的模擬測試失敗，與送審摘要宣稱的「90/90 通過」不符。目前無法認定這是程式碼回歸，但驗收尚未完成。

### 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p8`
- 基準：`3b3cc109b98fd2c242e3c6ccc46e433d6f06deb3`
- 受審：`2041484c649c13bb3269bd84d4155ac5945f0e6b`
- 依據：指定的 `request.md`、`milestones.md` M9、`audit-checklist.md`，以及 `git-branch-workflow/git-branch-workflow-draft.md` 第 4.4、5.2 節。

已讀取三個變更檔案、共用調度器、Agent adapter、測試 helper、送審摘要與原始 log。以下程式路徑相對於工作目錄；執行證據見 [m9-r1.log](/Users/eason/.gemini/antigravity-cli/brain/b30df15f-9918-4e76-a782-931adda38ef6/scratch/teamwork-agent-agnostic-installer/logs/m9-r1.log)。

全程未修改檔案，未執行任何 git 寫入。

### 2. 驗收標準逐項核對

| 項目 | 結果與證據 |
|---|---|
| 修改範圍與既有契約 | 符合。`git diff-tree --no-commit-id --name-only -r HEAD` 僅列 M9 允許的三個檔案；草案、模擬測試、大小設定與 `lib/**` 未變更。 |
| Reviewer 調度與隔離，對應 AC-2 | 靜態核對符合。`invoke-reviewer.sh:325–345` 委派 `--role reviewer`；`:347–352` 保留 host-subtask prompt 並回傳 5。`lib/wf-dispatch.sh:321–338` 實作 reviewer 回退及設定檢查，`:438–456` 執行唯讀護欄與缺 CLI 檢查。 |
| 3／2／1 Agent 與錯誤測試 | 既有紀錄通過，未獨立重跑。`tests/test-reviewer-adapter.sh:180–359` 涵蓋 Agent 組合及隔離；`:450–507` 涵蓋缺設定、缺 CLI、CLI 失敗與非法結論。原始 log 第 80–81 行為 `76 passed, 0 failed (EXPECTED=76)`、`RC_REVIEWER=0`。 |
| 文件中立化與大小，對應 AC-3 | 本次實測通過。中立性檢查 exit 0，檢查 1 個目標、無整檔豁免；大小門禁 exit 0。`SKILL.md` 從 14,036 增至 14,326 bytes，淨增 **290 bytes**，符合 +1,500 bytes 預算。角色與送審入口見 `SKILL.md:28–32、78–101`。 |
| 語法、相容性及既有回歸，對應 AC-4／AC-5 | 部分完成。本次 `/bin/bash -n git-branch-workflow/skill/scripts/invoke-reviewer.sh tests/test-reviewer-adapter.sh` exit 0；本機 Bash 為 3.2.57。原始模擬測試卻在 S14 中止、exit 2，故回歸驗收未達。ShellCheck 未安裝。 |

反偷懶核對：未發現刪改既有測試、實作 stub 或測試輸入硬編碼於正式邏輯。新增測試使用真正入口及調度器，只替換外部 CLI，適合驗證轉接契約；不能據此證明真實 CLI 整合完成。測試以 `wf_test_summary 76` 核對斷言總數，但本次未執行變異測試。

### 3. 問題清單

**[阻塞] 必要模擬測試失敗，送審摘要錯報通過。**

證據：

- 原始 [m9-r1.log:148](/Users/eason/.gemini/antigravity-cli/brain/b30df15f-9918-4e76-a782-931adda38ef6/scratch/teamwork-agent-agnostic-installer/logs/m9-r1.log:148) 顯示 S14 的 `git clone` 發生 `SETUP FAIL`。
- 第 149–150 行記錄：`/bin/bash tests/scan-quiet.sh /bin/bash git-branch-workflow/sim-v0.6.sh` **exit 2**、`RC_SIM=2`。
- [review-pack.md:17](/Users/eason/.gemini/antigravity-cli/brain/b30df15f-9918-4e76-a782-931adda38ef6/scratch/teamwork-agent-agnostic-installer/review-pack.md:17) 卻宣稱同項測試 exit 0、90/90 通過。

這是第一層「驗證失敗」，必須阻塞。失敗發生在測試環境準備，不能推論 M9 功能有錯，也不能當成預期失敗案例。應保留原失敗紀錄，查明原因、完整重跑，再更正摘要。

**[建議] 增加審查報告 SHA 一致性檢查。**

`invoke-reviewer.sh:361–370` 目前只檢查非空輸出及結論；測試 mock 回傳 `abc1234／def5678`（`tests/test-reviewer-adapter.sh:92、144`），與輸入 SHA（`:151–152`）不同仍預期成功。可增加缺少或錯誤 SHA 的拒絕案例。

此項不列阻塞：`SKILL.md:95` 已要求整合者人工核對 SHA，因此尚不符合第二層「後續關卡抓不到」的條件。

### 4. 未驗證項目與原因

- **未獨立重跑 reviewer 套件及模擬測試**：前者需建立 fixture、暫存檔與測試 repo；後者會建立 repo 並執行 git 寫入，超出本次嚴格唯讀限制。上述成功／失敗結果均明確引用既有原始 log。
- **未執行 ShellCheck**：本機未安裝；沒有取得 CI 通過證據。
- **未執行真實 Agent CLI 整合及 AGY 子任務交接**：現有證據僅涵蓋 mock CLI 與降級提示。
- **未重跑整體 AC-1～AC-5 全套測試**：本輪限定 M9，不代表最終整合驗收完成。

本次 `git status --porcelain --untracked-files=all` 無狀態項目；git 同時輸出受沙盒限制的 xcrun 快取建立錯誤，未將其視為安靜、無錯誤的執行結果。

審計結論：需修正