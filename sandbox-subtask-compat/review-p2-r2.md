本輪通過。前輪唯一阻塞已修正，原 SBX_S02_4 測試未削弱；動態結果依保存證據複核，本輪未重跑會寫檔的測試。

基準 SHA：79bd2151d675ddac652d5a2a4f04eef56bfaa757
受審 SHA：751b944b458db618dfb9f01903d87a7b43e15b47

以下程式路徑相對於受審工作目錄；紀錄檔相對於 `/Users/eason/playground/workflow-records/sandbox-subtask-compat/`。

**審查判定與問題清單**

- 前輪來源 symlink 缺陷已修正：`uninstall.sh:393–406` 在來源驗證、實體路徑解析前，逐層檢查 `.workflow/<skill>/skill`；helper 於 `:203–216` 拒絕路徑穿越、symlink 與非目錄元件。解析後另於 `:475–491` 檢查來源邊界；違規於 `:541–543` 中止，早於 `:590` 的移除操作。
- 新增回歸測試確實構造前輪反例：來源末端及中間目錄分別替換成外部 symlink，檢查非零結束碼、錯誤路徑、連結與設定保留、外部內容不變（`tests/test_sandbox_subtask_compat_p2_bdd.py:395–489`）。測試透過實際 Bash subprocess 呼叫安裝／卸載，未 mock 移除邏輯（`tests/_sbx_helpers.py:54–68`）。
- 原 SBX_S02_4 未削弱：記憶體內比對紅燈 commit 與本輪內容，原類別 AST 及新增類別之前的程式碼逐字相同，檢查 exit 0；`git diff --numstat c487b77 HEAD -- tests` 僅顯示新增 111 行、刪除 0 行。
- 修改範圍符合規劃：5 個變更檔案全部落於 `docs/plans/sandbox-subtask-compat-plan.md:17` 白名單，機械核對 exit 0。
- **[建議] 交接摘要應揭露回歸中的 skip。** `handoff-p2.md:19` 寫「270 + 126 項 Python 測試全綠」，但原始 `m2-r2-verify.log:3335–3337` 記錄第二組 `OK (skipped=1)`。建議改寫為「270 項通過；126 項中 1 項跳過，其餘通過」。此為證據摘要精確度問題，不影響本輪 p2 兩項測試均通過的紀錄。

**本輪實際驗證**

以下均為 exit 0：

- `git diff --check 79bd215 751b944`。
- `/bin/bash -n uninstall.sh locales/en.sh locales/zh-TW.sh`。
- `shellcheck -S warning uninstall.sh locales/en.sh locales/zh-TW.sh`。
- 英文、繁中 `uninstall.sh --help`：均包含 `--project-dir`。
- Python AST、原測試逐字比對、修改白名單，以及無 `<<`／遞迴 `rm` 靜態檢查。
- `ac_trace.py --verify-chain …/acceptance-approval-v1.md`：通過；紀錄目錄僅有 v1。核准檔已追蹤、與紀錄分支 HEAD 相同，歷史僅有建立紀錄的 `d90e73e`。
- 規格與核准 commit 內容相同；規格及工具雜湊符合紅綠報告；規格、紅燈 commit 均為 HEAD 祖先，紅燈 commit 含正確 Phase trailer。
- 最後 `git status --porcelain --untracked-files=all` 輸出空白。

另以記憶體抽取 helper，對既有路徑進行唯讀探測：合法目錄 exit 0；一般檔案、symlink 元件及 `..` 各 exit 2；邊界內路徑 exit 0、邊界外路徑 exit 1，全部符合預期。

**保存證據複核，非本輪重跑**

- `.scratch/ac-runs/e41adc49/junit.xml:3–5`：原 BDD 與新增回歸共 2 項，0 failure／error／skip；`acceptance-run-p2.md:9–26` 綁定本輪版本。
- `.scratch/ac-runs/06b3749f/junit.xml:3`：原紅燈為 1 failure；原因是尚未提供 `--project-dir` help，與 `red-p2.md:28` 及測試 `:64–67` 一致。這能證明入口功能尚未實作，不能單獨證明後續每項安全斷言曾失敗。
- 測試清單 `docs/acceptance/sandbox-subtask-compat.tests.md:11` 正確登記 p2 案例；`data-sources.jsonl:1` 的 fake 宣告符合自行建立隔離資料並呼叫實際腳本的寫法。
- 完整回歸 log `m2-r2-verify.log:3312–3344` 記錄 20 組 shell 套件、2 項品質檢查及兩組 Python 套件通過，含上述 1 項 skip。當時跳過 ShellCheck（`:10–11`）；本輪已補查受影響三支腳本。
- 部分驗收明確禁止代替 4.6／4.7（`acceptance-run-p2.md:1–3`）；完整驗收仍保留於規劃書 `:8–10`，未以部分結果冒充完整驗收。

**未驗證項目與原因**

- 未重跑 BDD、新增回歸、安裝／卸載反例、`tests/run-all.sh` 或 pre-audit：均會建立、修改或刪除檔案，不符合嚴格唯讀要求；測試寫入位置見測試檔 `:70`、`:385–419`。
- 未執行 `ac_trace.py --red`／`--run`：會建立執行目錄，並可能更新本機 exclude（`bdd-acceptance/tools/ac_trace.py:1067–1079`）。
- 未執行全部 15 案例完整驗收：交接 `handoff-p2.md:20` 明列待 p4 完成後執行；本次結論僅涵蓋 p2。
- 部分驗收外層 exit 3 僅有交接 `:18` 記載；保存報告 `acceptance-run-p2.md:14` 證明的是測試子程序 exit 0，本輪未量測外層結束碼。

**試跑觀察**

系統 git 包裝器嘗試建立 xcrun 快取時遭唯讀環境拒絕；後續改用 CommandLineTools 的 git 執行檔完成檢查，未解除限制、未執行 git 寫入。

審查結論：通過