本次發現 **2 項阻塞**：部分卸載缺少保留共用連結的機制；舊路徑清理可能刪除另一個已選取 agent 的有效安裝。既有全套測試通過，但未涵蓋這兩種情境。

**1. 審查範圍與依據**

- 工作目錄：`/Users/eason/playground/workflow`
- 分支：`feat/agy-skills-to-agents`
- 受審 HEAD：`379305d9e0ca0efedd9b74c63e6899a7eb03e163`
- 基準：`origin/main`，`f78a17b07a5df8dcfc9179899a7a08061938c4b1`
- 已讀完指定的 `request.md`、`milestones.md`、`audit-checklist.md`、`review-pack-final.md`；另核對 13 個變更檔案、相關共用函式、階段審查紀錄與原始測試日誌。
- 審查前後 `git status --porcelain --untracked-files=all` 均無變更。本輪未修改檔案、未執行 git 寫入。

以下依檢查清單的雙層標準判定：規格未達屬第一層阻塞；一般品質建議另行列示。

**2. 驗收標準逐項核對**

| 標準 | 判定與證據 |
|---|---|
| **AC-1 預設路徑與覆寫** | **符合。** [agents.d/agy.sh:9](/Users/eason/playground/workflow/agents.d/agy.sh:9) 回傳 `.agents/skills`；覆寫解析保留於 [workflow-common.sh:355](/Users/eason/playground/workflow/lib/workflow-common.sh:355)。本輪直接呼叫實際函式，確認預設 `/Users/eason/.agents/skills`、自訂覆寫與舊目錄尾斜線等價判定，exit 0。原始日誌第 169 行記錄 config-lib **144/144**。 |
| **AC-2 新路徑安裝與安全遷移** | **基本遷移符合，但有阻塞 B2。** 安裝後清理位於 [install.sh:1449](/Users/eason/playground/workflow/install.sh:1449)；清理前檢查連結及實體目標，見 [installer-lib.sh:402](/Users/eason/playground/workflow/lib/installer-lib.sh:402)。測試涵蓋第三方項目、dry-run、agy 舊路徑覆寫及預檢失敗，見 [test-installer.sh:725](/Users/eason/playground/workflow/tests/test-installer.sh:725)、[:799](/Users/eason/playground/workflow/tests/test-installer.sh:799)、[:845](/Users/eason/playground/workflow/tests/test-installer.sh:845)。未保護其他 agent 正在使用的舊目錄。 |
| **AC-3 共用目錄、全卸載與部分卸載** | **未達。** 安裝與全卸載的去重已實作，見 [install.sh:1032](/Users/eason/playground/workflow/install.sh:1032)、[uninstall.sh:379](/Users/eason/playground/workflow/uninstall.sh:379)。但部分卸載未辨識保留 agent，見阻塞 B1；新增單一 agent 案例使用 Claude 的不同目錄，不能證明 agy／codex 共用連結會保留。 |
| **AC-4 舊路徑卸載預覽與執行** | **指定基本情境符合。** [uninstall.sh:287](/Users/eason/playground/workflow/uninstall.sh:287) 預設預覽；[:450](/Users/eason/playground/workflow/uninstall.sh:450) 傳入預覽旗標及嚴格安全檢查。測試直接檢查預覽不刪、執行刪除與第三方保留，見 [test-uninstall.sh:638](/Users/eason/playground/workflow/tests/test-uninstall.sh:638)、[:665](/Users/eason/playground/workflow/tests/test-uninstall.sh:665)、[:687](/Users/eason/playground/workflow/tests/test-uninstall.sh:687)。原始日誌第 930 行記錄 **223/223**。 |
| **AC-5 文件與全套測試** | **既有測試套件通過，有原始證據。** README 第 105 行已更新，雙語訊息與 AC/RAG 測試同步修改。原始日誌記錄 installer **295/295**、AC installer **105/105**、RAG installer **290/290**、i18n **167/167**，以及 Python **267**、**68** 項測試通過，後者跳過 1 項 Windows 案例。全套通過不代表 AC-3 已完整覆蓋。 |

原始日誌為 [task-264.log](/Users/eason/.gemini/antigravity-cli/brain/2bbad9a4-0197-4693-9229-0c73ebef3f02/.system_generated/tasks/task-264.log:17)。第 3203–3235 行記錄全套成功；第 3236 行才建立目前驗證 commit。實測該 commit 與父 commit `e458f69` 的檔案樹相同，因此測試內容可對應目前 HEAD。

其他邊界核對：

- MCP 路徑維持 `.gemini/config/mcp_config.json`，見 [agy.sh:50](/Users/eason/playground/workflow/agents.d/agy.sh:50)；diff 未修改 rules 路徑或新增修改 `antigravity-cli/settings.json` 的程式。
- `git worktree list --porcelain` 顯示六個階段 worktree，SHA 與審查包相符；整合 commit 附有對應 `Reviewed-SHA` 與審查紀錄。
- 前輪 M5「舊目錄不存在時略過祖先 symlink 檢查」已修正：[uninstall.sh:349](/Users/eason/playground/workflow/uninstall.sh:349) 在接受 `absent` 前獨立檢查元件，失敗於 [:374](/Users/eason/playground/workflow/uninstall.sh:374) 中止；未沿用舊批評列為本輪阻塞。

**3. 問題清單**

**[阻塞 B1] 部分卸載沒有保留 agy／codex 共用連結的機制。**

證據：[uninstall.sh:273](/Users/eason/playground/workflow/uninstall.sh:273)、[:300](/Users/eason/playground/workflow/uninstall.sh:300)、[:416](/Users/eason/playground/workflow/uninstall.sh:416)。

卸載器只讀取設定檔列出的 agents，將其全部視為移除對象；去重僅避免重複刪除，未計算「另一個保留 agent 仍使用此路徑」。符合本 repo 目標的連結會直接進入 `rm -f` 分支。

本輪擷取**實際原始規劃及預覽區塊**，使用既有目錄、`unique_agents=agy`，不替換安全函式且不執行刪除，取得：

```text
retained codex uses: /Users/eason/.agents/skills
[DRY-RUN] remove symlink agy/teamwork-workflow: /Users/eason/.agents/skills/teamwork-workflow -> ...
original plan/preview block exit 0
```

這是區塊實測，並非完整部分卸載 CLI 驗收；實際刪除結果依上述原始分支判定。

新增案例 [test-uninstall.sh:595](/Users/eason/playground/workflow/tests/test-uninstall.sh:595)、[:612](/Users/eason/playground/workflow/tests/test-uninstall.sh:612) 分別建立 `agy,claude`、`claude,codex`，只證明不同目錄的 Claude 連結保留。它們沒有覆蓋 request.md 第 24 行要求的 agy／codex 共用保護。

規劃第 23 行將部分卸載解讀為「設定檔只列單一 agent」，仍不足以滿足保留另一個共用使用者的條件。修正需明確區分移除與保留對象，並補上兩個方向的共用連結保留測試；不限定必須新增旗標。

此項屬第一層「AC 未達」。

**[阻塞 B2] 安裝清理只保護 agy 的覆寫，可能刪掉剛確認有效的 Codex 安裝。**

證據：[installer-lib.sh:319](/Users/eason/playground/workflow/lib/installer-lib.sh:319)、[install.sh:1430](/Users/eason/playground/workflow/install.sh:1430)、[:1449](/Users/eason/playground/workflow/install.sh:1449)。

當 agy 使用新預設目錄，而 `WORKFLOW_SKILLS_DIR_CODEX` 指向舊目錄時，安裝計畫會接受兩處連結；後續清理只比較 agy 目錄，會把 Codex 正在使用的連結當成殘留刪除。

本輪以既有連結執行完整 CLI 預覽：

```bash
WORKFLOW_LANG=en \
WORKFLOW_SKILLS_DIR_CODEX=/Users/eason/.gemini/config/skills \
/bin/bash install.sh --non-interactive --dry-run \
  --agents agy,codex --skills teamwork-workflow \
  --home /Users/eason \
  --config /Users/eason/playground/workflow/.scratch/final-audit-preview.conf
```

**exit 0**，同一次輸出先接受、再規劃刪除相同連結：

```text
[OK] (unchanged) /Users/eason/.gemini/config/skills/teamwork-workflow -> ...
[DRY-RUN] remove legacy symlink /Users/eason/.gemini/config/skills/teamwork-workflow -> ...
```

本輪未執行刪除；正式執行會在安裝迴圈完成後，以 `dry_run=0` 呼叫相同清理函式，見上述行號。

清理前應排除其他已選取／保留 agent 的有效目標，並增加對應回歸測試。此項屬第一層安裝正確性與共用連結保護缺陷。

**[建議] 將 installer 的真實 HOME 最終檢查移至所有新增案例之後。**

[test-installer.sh:586](/Users/eason/playground/workflow/tests/test-installer.sh:586) 已完成 HOME 快照比對，但新增 T12／T13 位於其後。卸載測試已將比對放至尾端。現有 HOME 隔離仍有效，未發現實際誤寫，因此不符合第二層阻塞三條件。

**4. 本輪驗證與未驗證項目**

本輪實際完成：

- `/bin/bash` **3.2.57**；52 個追蹤 shell 檔案 `bash -n` 全過。
- 11 個變更 shell 檔案 `shellcheck -S warning`：exit 0。
- Python AST 解析成功，辨識 i18n 測試方法 16 個。
- 文件大小及 agent 中立性檢查通過；`git diff --check` 無診斷。
- 實際路徑解析、等價判定，以及上述兩項唯讀預覽查證。
- RAG approved 查詢回傳 `NO_HITS`。本機記憶 MCP 未能取得互動核准，改用允許的唯讀 CLI，exit 0，回傳 `NO_CITATIONS`、`checked=[]`；這不代表已驗證所有外部約束。

未執行或未驗證：

- **未重跑四項 AC 測試腳本及 `tests/run-all.sh`**：會建立、修改或刪除 fixture。寫入依據見 [helpers.sh:17](/Users/eason/playground/workflow/tests/helpers.sh:17)、[scan-quiet.sh:14](/Users/eason/playground/workflow/tests/scan-quiet.sh:14)、[test_cli_i18n_bdd.py:540](/Users/eason/playground/workflow/tests/test_cli_i18n_bdd.py:540)。本報告將既有原始日誌與本輪實測分開列示。
- 未執行兩項反例的實際刪除、磁碟變異測試或歷史失敗重現，遵守嚴格唯讀限制。
- 未驗證真實 agy／codex 載入、Windows NTFS junction 或遠端分支同步。
- 系統 Git 曾嘗試建立 `xcrun_db` 快取並遭沙盒拒絕；相關唯讀命令仍取得結果，未提權。

審計結論：需修正