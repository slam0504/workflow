teamwork-workflow-p1 第 1 輪審查需修正，發現兩項會阻礙實際使用的問題。

- 基準 SHA：`3725f6bd3ec82e427b8abc0f9ccbd103b66f8915`
- 受審 SHA：`2d75e7712eded810f483f3d433bfa40a5c4a07b2`
- 依據：git-branch-workflow 草案 4.4、[規劃書](/Users/eason/playground/workflow-records/teamwork-workflow/plan.md)、[交接紀錄](/Users/eason/playground/workflow-records/teamwork-workflow/handoff-p1.md)。
- 範圍：兩個 SHA 間全部 14 個變更檔案；本輪未修改檔案或執行 git 寫入。

**問題清單**

1. **[P2，需修正] 切換工作目錄前未固定相對路徑。**  
   [invoke-claude-planner.sh:92](/Users/eason/playground/workflow-tw-p1/teamwork-workflow/skill/scripts/invoke-claude-planner.sh:92) 在呼叫端建立輸出目錄，接著 `cd "$WORKDIR"`，才以相對的 `TMP_OUT` 寫檔；離開子 shell 後，又回到呼叫端尋找該檔案。當工作目錄不同、`--output` 使用相對路徑時，會寫入錯誤位置或直接失敗。`REQUEST`、`CONTEXT` 也只在切換前檢查，傳給 Claude 後可能指向其他位置。[invoke-codex-auditor.sh:81](/Users/eason/playground/workflow-tw-p1/teamwork-workflow/skill/scripts/invoke-codex-auditor.sh:81) 同樣將未固定的輸入路徑傳入切換目錄後的 session。  
   請在切換目錄前統一固定路徑，並加入「呼叫端與目標目錄不同、輸入輸出使用相對路徑」的回歸測試。此項由程式路徑確認，尚未完成非 dry-run 重現。

2. **[P2，需修正] auditor 無法支援文件列出的非 Git 目錄。**  
   [runtime-adapters.md:38](/Users/eason/playground/workflow-tw-p1/teamwork-workflow/skill/references/runtime-adapters.md:38) 明列非 Git 目錄的執行方式，但 [invoke-codex-auditor.sh:81](/Users/eason/playground/workflow-tw-p1/teamwork-workflow/skill/scripts/invoke-codex-auditor.sh:81) 未傳入 `--skip-git-repo-check`。本機 `codex exec --help` 確認該選項用於允許在 Git repository 外執行。因此這類目標無法依文件完成必要審計；現有 dry-run 測試僅檢查參數字串，未涵蓋此條件。  
   請補上非 Git 目錄的呼叫處理與測試。

**驗證結果**

- HEAD 等於受審 SHA；基準 SHA 為其祖先。
- 本機遠端追蹤 refs 分別符合指定基準與受審 SHA；未連線刷新遠端。
- 工作樹乾淨，變更範圍符合規劃書。
- `git diff --check` 通過。
- 5 個輔助腳本與 `selftest.sh` 的 `bash -n` 全部通過。
- 執行 `bash teamwork-workflow/tests/selftest.sh`：前 **22 項通過**，隨後 `mktemp` 因唯讀沙盒拒絕建立暫存目錄而中止，exit 1。本輪未完成 42 項重跑。
- 交接紀錄記載 `PASS=42, FAIL=0`；此為執行者回報，不等同本輪獨立驗證。

**未驗證項目**

- selftest 後續功能測試：受唯讀限制阻擋。
- planner／auditor dry-run：已嘗試，但 Bash 建立 heredoc 暫存檔時受阻，未到達 dry-run 輸出。
- 真實 Claude／Codex 呼叫、兩項問題的端到端重現、跨宿主與接班流程：本輪未執行。

**試跑觀察**

- 2026-12-07，審查者，草案 4.4：唯讀環境阻擋暫存檔建立；依 skill 規定列為未驗證，未提升權限。
- Git 指令附帶 `xcrun` 暫存快取寫入失敗訊息，但上述查詢與核對仍成功回傳。
- `plan.md` 實際位於紀錄 worktree，規劃書 tag 中沒有該檔案；本輪已讀取實際紀錄路徑完成範圍核對。

審查結論：需修正