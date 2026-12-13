本輪未發現阻塞項。前輪 B1 依本次明確的 AC-3 與雙向縮減測試解除；B2 已修正，完整 CLI 預覽亦確認不再規劃刪除 Codex 使用中的舊目錄連結。

**1. 審查範圍與依據**

- 工作目錄：`/Users/eason/playground/workflow`
- 分支：`feat/agy-skills-to-agents`
- 受審 HEAD：`b48cebfe84cf55446bec537427d399a77a672627`
- 基準：`origin/main`，`f78a17b07a5df8dcfc9179899a7a08061938c4b1`
- 已讀完指定的 [request.md](/Users/eason/playground/.scratch/tw-agy-skills/workflow/request.md:1)、[milestones.md](/Users/eason/playground/.scratch/tw-agy-skills/workflow/milestones.md:1)、[audit-checklist.md](/Users/eason/playground/workflow/teamwork-workflow/skill/references/audit-checklist.md:1)、[review-pack-final-r2.md](/Users/eason/playground/.scratch/tw-agy-skills/workflow/review-pack-final-r2.md:1) 與[前輪報告](/Users/eason/playground/workflow-records/agy-skills-to-agents/audit-final-r1.md:1)。
- 核對全部 13 個變更檔案、直接相依函式、階段審查 SHA 與原始整合日誌。本輪未修改檔案、未執行 git 寫入；審查前後工作樹均乾淨。

**2. 驗收標準逐項核對**

| 驗收標準 | 判定與證據 |
|---|---|
| AC-1：預設目錄與覆寫 | **符合。** [agy.sh:9](/Users/eason/playground/workflow/agents.d/agy.sh:9) 回傳 `.agents/skills`；[workflow-common.sh:355](/Users/eason/playground/workflow/lib/workflow-common.sh:355) 保留環境變數覆寫。本輪直接呼叫實際函式，預設與自訂目錄斷言均成功，exit 0。原始日誌記錄 config-lib **144/144**。 |
| AC-2：新目錄安裝與安全清理 | **符合。** [install.sh:1435](/Users/eason/playground/workflow/install.sh:1435) 安裝連結，成功寫入設定後才於[第 1455 行](/Users/eason/playground/workflow/install.sh:1455)清理。清理須通過目錄安全、連結型態及對應 skill 實體目標比對，見 [installer-lib.sh:430](/Users/eason/playground/workflow/lib/installer-lib.sh:430)、[第 707 行](/Users/eason/playground/workflow/lib/installer-lib.sh:707)。[test-installer.sh:722](/Users/eason/playground/workflow/tests/test-installer.sh:722)起涵蓋新連結、第三方保留、dry-run、舊目錄覆寫、全部 skills、預檢失敗與不安全路徑；原始日誌 **339/339**。 |
| AC-3：共用目錄與雙向縮減 | **符合本次規格。** 安裝與卸載分別於 [install.sh:1038](/Users/eason/playground/workflow/install.sh:1038)、[uninstall.sh:379](/Users/eason/playground/workflow/uninstall.sh:379)依目標路徑去重。雙向 `agy,codex → codex／agy` 測試呼叫實際 installer，檢查三個共用連結及狀態輸出，見 [test-installer.sh:971](/Users/eason/playground/workflow/tests/test-installer.sh:971)。卸載共用、單一 agent 與第三方保留測試見 [test-uninstall.sh:562](/Users/eason/playground/workflow/tests/test-uninstall.sh:562)。參數解析未新增 `--agent`，見 [uninstall.sh:186](/Users/eason/playground/workflow/uninstall.sh:186)。 |
| AC-4：舊目錄卸載預覽與執行 | **符合。** [uninstall.sh:287](/Users/eason/playground/workflow/uninstall.sh:287)預設預覽，只有 `--yes` 且無 `--dry-run` 才執行移除；[第 450 行](/Users/eason/playground/workflow/uninstall.sh:450)重用安全清理函式。[test-uninstall.sh:636](/Users/eason/playground/workflow/tests/test-uninstall.sh:636)起直接檢查預覽保留、正式移除、第三方保留及不安全路徑中止。原始日誌 **235/235**；本輪完整預覽 exit 0，預覽後六個既有新／舊目錄連結仍為 `ok`。 |
| AC-5：文件與全套測試 | **符合既有整合執行證據。** [README.md:105](/Users/eason/playground/workflow/README.md:105)已更新；雙語訊息見 [en.sh:63](/Users/eason/playground/workflow/locales/en.sh:63)、[zh-TW.sh:63](/Users/eason/playground/workflow/locales/zh-TW.sh:63)。原始日誌記錄 20 套 shell 測試、品質檢查及 Python 測試完成，詳見下段；本輪另重跑唯讀靜態檢查成功。 |

原始證據為 [task-305.log](/Users/eason/.gemini/antigravity-cli/brain/2bbad9a4-0197-4693-9229-0c73ebef3f02/.system_generated/tasks/task-305.log:16)：

- 第 170、750、987 行：config-lib **144/144**、installer **339/339**、uninstall **235/235**。
- 第 1251、1925、2354 行：i18n **167/167**、RAG installer **290/290**、AC installer **105/105**。
- 第 3260–3292 行：20 套 shell 測試、品質檢查、Python **267** 與 **68** 項測試完成；後者跳過 1 項 Windows 專用案例。
- 日誌受測版本為 `3998649`，最後建立驗證 commit `b48cebf`。本輪確認兩者檔案樹完全相同，因此上述結果可對應受審 HEAD。

其他邊界亦符合：

- MCP 路徑仍為 `.gemini/config/mcp_config.json`，見 [agy.sh:50](/Users/eason/playground/workflow/agents.d/agy.sh:50)；變更未涉及 rules 路徑或自動修改權限設定檔。
- 七個階段的變更檔案均在各自規劃範圍內；審查報告 SHA、整合 commit 的 `Reviewed-SHA` 與階段 worktree 相符。

**3. 問題清單與對抗查證**

**[阻塞] 無。**

前輪問題重新查證結果：

- **B1 解除。** 本次 [request.md:24](/Users/eason/playground/.scratch/tw-agy-skills/workflow/request.md:24)明定以 installer 重設縮減 agent 清單驗收，不要求卸載器辨識外部保留者。新增雙向案例均驗證實際連結與最終狀態，原始日誌第 727–748 行全部通過；不沿用前輪較廣的解讀。
- **B2 解除。** [installer-lib.sh:329](/Users/eason/playground/workflow/lib/installer-lib.sh:329)已逐項比對額外受保護目錄；installer 收集全部選取 agent 的目錄並傳入清理函式。本輪重跑完整預覽：

  ```bash
  WORKFLOW_LANG=en \
  WORKFLOW_SKILLS_DIR_CODEX=/Users/eason/.gemini/config/skills \
  /bin/bash install.sh --non-interactive --dry-run \
    --agents agy,codex --skills teamwork-workflow \
    --home /Users/eason \
    --config /Users/eason/playground/workflow/.scratch/final-audit-preview.conf
  ```

  **exit 0**；兩處既有連結均顯示 `unchanged`，未出現舊連結移除預告。
- 前輪 HOME 檢查建議已採納，最終比對位於所有新增案例之後，見 [test-installer.sh:1025](/Users/eason/playground/workflow/tests/test-installer.sh:1025)。

**[建議] 無新增。**

依雙層判定，本輪未發現第一層硬阻塞，亦未發現同時符合第二層重大三條件的問題。新增核心案例使用實際 CLI 與檔案系統結果，未 mock 清理邏輯；既有測試調整係路徑更新與檢查位置移動，未發現為湊通過而刪除驗證。

**4. 本輪實測與未驗證項目**

本輪實際完成：

- Bash **3.2.57**；52 個追蹤 shell 檔案 `bash -n` 全過。
- 52 個 shell 檔案 `shellcheck -S warning` 全過。
- `git diff --check origin/main...HEAD`：exit 0。
- 文件大小與 agent 中立性檢查通過。
- Python AST 解析成功，i18n 測試方法共 16 個。
- 實際函式的預設／覆寫解析、跨 agent 舊目錄保護及 macOS 路徑別名等價判定通過。
- RAG approved 查詢回傳 `NO_HITS`；本機記憶唯讀 CLI exit 0，回傳 `NO_CITATIONS`、`checked=[]`。這不代表已驗證所有外部約束。

未驗證項目與原因：

- **未重跑 AC 測試套件、完整 `tests/run-all.sh` 或 i18n unittest**：會建立、修改及刪除測試資料，與本輪嚴格唯讀要求衝突；寫入位置見 [helpers.sh:17](/Users/eason/playground/workflow/tests/helpers.sh:17)、[scan-quiet.sh:14](/Users/eason/playground/workflow/tests/scan-quiet.sh:14)、[test_cli_i18n_bdd.py:540](/Users/eason/playground/workflow/tests/test_cli_i18n_bdd.py:540)。本報告採用已讀取並核對版本的原始整合日誌，未宣稱本輪重新執行。
- 未執行實際安裝／刪除、磁碟變異測試或歷史失敗重現；因此未獨立重驗 TDD 紅燈紀錄。
- 未驗證真實 agy／codex 載入、Windows NTFS junction 或遠端同步；不將本次通過視為這些項目的使用者驗收。
- 系統 Git 嘗試建立 `xcrun_db` 快取遭沙盒拒絕；相關唯讀命令仍成功回傳結果，未提權。

審計結論：通過