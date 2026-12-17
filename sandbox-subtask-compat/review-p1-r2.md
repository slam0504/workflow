本輪需修正：前輪兩個指定反例已有對應修正，原六個 BDD 測試未削弱；但專案安裝仍有一項父目錄 symlink 可導致寫出專案範圍的安全缺陷。

基準 SHA：bfd83e2315cbea108deb9b6080b1266a57b5266f
受審 SHA：6b4385945ec69c168462e944471742dd25a8cf35

**問題清單**

1. **[阻塞] skill 安裝目的地的父目錄 symlink 尚未受到專案邊界保護。**

   具體反例：`<proj>/.claude/skills` 指向專案外目錄，且外部目錄尚無 `teamwork-workflow` 時，執行 `install.sh --non-interactive --project-dir <proj> --copy --agents claude`。

   `install.sh:1130` 由專案路徑組合 `skills_dir`，但 `install.sh:1147` 只檢查目的檔位於該 `skills_dir` 內，沒有檢查其實體位置仍位於 `proj_phys` 內。`lib/installer-lib.sh:630`、`:637` 將兩者解析到同一個外部目錄後，`:645` 仍會判定通過。當目的檔不存在，`lib/installer-lib.sh:770` 回報 `missing`，接著 `:859`、`:860` 建立目錄與連結，會沿父目錄 symlink 寫到專案外。

   新增的複製預檢僅遍歷 runtime 複製計畫（`install.sh:1449`、`:1452`），未涵蓋上述 skill 目的目錄。

   **對抗查證：**使用本機既有 symlink，實際唯讀呼叫上述 helper，取得：

   ```text
   within symlinked parent exit=0
   within original root exit=1
   missing
   [DRY-RUN] ln -s … …
   ```

   這確認「位於 symlink 目錄內」的檢查不能代替「仍位於原始根目錄內」的檢查；探測未建立連結。完整安裝反例因唯讀限制未執行。

   此項屬第一層路徑安全缺陷。應在任何寫入前檢查 skill 目的地及父目錄的實體路徑，並補測外部父目錄 symlink，確認拒絕時不產生任何安裝內容。

**前輪修正複核**

- **`--copy` runtime 目的檔衝突與目錄 symlink：指定反例已處理。** `install.sh:1401`、`:1409` 檢查目錄 symlink；`:1479` 檢查目的檔 symlink；`:1484` 比對既有內容。衝突未允許備份時於 `:1875` 拒絕，允許備份時先於 `:1950` 備份再複製。新增測試檢查原檔保留、備份內容、冪等重跑及外部 sentinel 未遭覆寫，見 `tests/test_sandbox_subtask_compat_p1_bdd.py:985`、`:1003`、`:1011`、`:1035`、`:1053`。此結論限於 runtime 目的地，不涵蓋上述剩餘缺陷。
- **XDG 搜尋優先序：修正符合契約。** `lib/wf-dispatch.sh:650` 先選工作目錄設定，`lib/workflow-common.sh:207` 再選 runtime 根目錄設定，最後回退 XDG；兩處均不再以 `XDG_CONFIG_HOME` 非空停用搜尋。新增測試保留 XDG 設定，分別檢查專案、runtime 與 XDG 回退結果，見測試檔 `:1120`、`:1141`、`:1194`、`:1216`。
- **原六個測試未削弱。** 實際 AST 比對結果為：移除新增回歸類別後，整份測試模組與紅燈 commit `1a6f0aa` 完全一致，命令 exit 0；共六個 `test_SBX_*`。共用 helper 與測試清單的 `git diff --exit-code 1a6f0aa HEAD -- …` 亦為 exit 0。

**驗證結果**

本輪實際執行：

- `git diff --check bfd83e2 HEAD`：exit 0。
- 53 支已追蹤 shell 腳本執行 `/bin/bash -n`：全部通過，檢查命令 exit 0。
- 五支調度 CLI 的英文、繁中 `--help`：共 10 次，全部 exit 0，皆包含 `--isolation`。
- `ac_trace.py --verify-chain …/acceptance-approval-v1.md`：exit 0、結論通過。核准目錄僅有 v1；核准檔已追蹤且與紀錄分支 HEAD 相同，兩項 git 檢查均 exit 0，歷史僅有 `d90e73e`。
- 規格 commit 祖先檢查：exit 0；目前規格雜湊為 `5e12ed0224d868d4796699d4b3a45deb2e2876e8`，符合核准紀錄第 5–6 行。
- 紅燈 commit 的 Phase trailer 檢查：exit 0。
- 工作樹狀態檢查：exit 0、輸出空白。

已讀取保存證據，**以下不是本輪重跑結果**：

- `.scratch/ac-runs/0aefff9a/junit.xml`：6 tests、6 failures、0 errors、0 skipped；失敗原因是新參數尚未支援，符合 `red-p1.md:28–33`。
- `.scratch/ac-runs/b61d21b2/junit.xml`：8 tests、0 failures、0 errors、0 skipped，包含兩個新增回歸測試。
- 兩次 `data-sources.jsonl` 均各有六筆 `fake`，符合測試建立設定、專案及 mock CLI 的方式。mock 位於外部 CLI 邊界，未替換安裝或調度邏輯（測試檔 `:124`、`:733`、`:789`）。
- 六個案例清單登記完整，見 `docs/acceptance/sandbox-subtask-compat.tests.md:5–10`。關鍵斷言涵蓋設定優先序、exit 3／5、參數轉傳、安裝結構、冪等性與衝突拒絕，見測試檔 `:199`、`:327`、`:421`、`:467`、`:548`、`:704`、`:735`、`:802`、`:879`、`:950`。
- 變更共 12 個檔案，均位於 p1 白名單（`docs/plans/sandbox-subtask-compat-plan.md:16`）；規格未修改，沒有新增核准版本或改標既有案例。

**未驗證項目與原因**

- 未重跑八個測試、`ac_trace.py --red`／`--run --cases`、`tests/run-all.sh`、`test-config-lib.sh`、`test-rag-config.sh`、`pre-audit.sh` 或完整安裝反例：這些操作會建立或修改檔案；部分測試還會執行測試用 git 寫入（測試檔 `:36–69`），不符合嚴格唯讀限制。
- 交接紀錄第 21 行宣告的 pre-audit、144/144 與 128/128 結果，本輪未取得其所稱審查包原始 log，不能列為已獨立驗證。
- 尚未執行 4.6 整合驗收。保存報告明確標示為部分驗收、不可代替 4.6／4.7（`acceptance-run-p1.md:1–3`）；規劃書第 8–10 行保留逐版核對、完整驗收與全套回歸要求。

**試跑觀察**

系統 git 包裝器嘗試建立 xcrun 快取時遭唯讀環境拒絕；後續直接使用 CommandLineTools git 完成主要唯讀檢查。全程未修改檔案、未執行 git 寫入。

審查結論：需修正