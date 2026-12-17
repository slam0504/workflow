本輪通過：前輪兩項阻塞均已修正，原六個 `test_SBX_*` 測試未削弱；保留一項既有建議及下列驗證限制。

基準 SHA：338246bbe6632c08f2cefae967916e7ed5812194
受審 SHA：4b6e4cffe55be82eb4e0fb89bc59095594feda53

**1. 審查結果與問題清單**

已依草案 4.4、BDD 審查要求，檢查完整基準差異、前輪修正、完成條件與交接紀錄。變更共七個檔案，均在 p3 允許範圍內。依據：`git diff --stat 338246b 4b6e4cf` exit 0；`docs/plans/sandbox-subtask-compat-plan.md:18`。

- **前輪問題一已修正：阻塞項不能再借用縮排建議／領域提醒的證據。**  
  清單收集、空行預看及後續內容判定，均已納入帶標籤項目的邊界。依據：`teamwork-workflow/skill/scripts/check-artifacts.sh:417`、`:670`、`:674`。本輪直接擷取受審版本原始 awk，在記憶體執行十八組輸入：十二組跨項借證據全部 exit 1，其餘合法／非法對照均符合預期。新增回歸測試亦檢查拒絕碼及 `missing structured evidence`：`tests/test_sandbox_subtask_compat_p3_bdd.py:997`、`:1026`。

- **前輪問題二已修正：H1 正規化後驗證失敗，保存未改寫的原始 `.rejected`。**  
  正規化輸出改存獨立候選檔；驗證失敗時移轉原始 `$CANDIDATE`，只有成功才發布正規化結果。依據：`teamwork-workflow/skill/scripts/invoke-planner.sh:615`、`:619`、`:622`、`:629`。記憶體試跑確認：完整 H1 章節但缺驗收欄位的輸入，正規化 exit 0、里程碑驗證 exit 1；補齊欄位後兩者均 exit 0。新增測試逐字比對原始內容並確認正式輸出仍為 `prior`：`tests/test_sandbox_subtask_compat_p3_bdd.py:1087`、`:1090`。檔案移轉結果採既存測試證據，未於本輪重新寫檔試跑。

- **原六個測試未削弱。**  
  與紅燈 commit `26eced8` 比對，原測試類別 AST 完全相同；六個測試及前置 imports、輔助程式的文字也逐字一致。比對程式 exit 0，輸出 `original six tests AND preceding helpers/imports byte-for-byte unchanged: OK`。本輪只另外新增兩個回歸測試。

- **[建議] p4 驗收前仍須處理 `<<` 靜態契約與既有標記的衝突。**  
  規劃書禁止腳本任何位置出現 `<<`，驗證器仍含 `<<<審查包結束>>>`。依據：`docs/plans/sandbox-subtask-compat-plan.md:22`；`teamwork-workflow/skill/scripts/check-artifacts.sh:1104`。已核對基準版本，同一字串原已存在於第 945 行；此為前輪保留事項，相關靜態驗收安排於 p4（規劃書 `:19`），本輪未新增此問題。

**2. BDD 與完成條件複核**

| 案例 | 核對結果與證據 |
|---|---|
| SBX_S03_1 | 實際呼叫調度入口，檢查預覽、正式報告及純規劃 prompt。`tests/test_sandbox_subtask_compat_p3_bdd.py:240`、`:273`、`:280` |
| SBX_S03_2 | 檢查雙語 help、缺 review-pack、非法確認輪及輪次的拒絕結果。`:349`、`:389`、`:404`、`:419` |
| SBX_S04_1 | 檢查預設預算、三層優先序、CHECKLIST 內嵌及外部檔案提醒。`:494`、`:509`、`:524`、`:553`、`:574`、`:608` |
| SBX_S04_2 | 合法分類／子清單與拒絕條件均有斷言；本輪另補縮排跨項反例。`:657`、`:671`、`:685`、`:997` |
| SBX_S04_3 | 檢查原正式輸出不變及 rejected 內容；本輪補正規化後失敗情境。`:792`、`:823`、`:1029` |
| SBX_S04_4 | 檢查 prompt 骨架、標題正規化、程式碼註解保留及缺章節拒絕。`:907`、`:914`、`:920`、`:970` |

測試只替換外部模型 CLI，實際調度腳本與驗證器保留，符合核准的 fake 資料計畫。依據：測試檔 `:156`；規格 `docs/acceptance/sandbox-subtask-compat.md:69`、`:83` 至 `:86`；`.scratch/ac-runs/c21f3dde/data-sources.jsonl:1` 起六筆。六個測試識別與清單逐一比對，各恰好登記一次，比對程式 exit 0。

規格在基準至受審版本間沒有變更；核准紀錄僅 v1，已追蹤且與紀錄分支 HEAD 一致，歷史只有建立紀錄。相關 Git 核對及 `ac_trace.py --verify-chain` 均 exit 0。紅燈 commit 為受審版本祖先，且含正確 `Phase: sandbox-subtask-compat-p3`；`git show --format=full --stat 26eced8` exit 0。

**3. 驗證結果**

本輪實際執行：

- 三支變更腳本與兩份 locale，分別執行 `/bin/bash -n`：五項均 exit 0。
- `bash workflow-qa/doc-size-gate.sh --ci`：exit 0。
- `bash workflow-qa/check-agent-neutrality.sh --ci`：exit 0。
- `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 bdd-acceptance/tools/ac_trace.py --verify-chain /Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-approval-v1.md`：exit 0，v1 通過。
- `git diff --check 338246b 4b6e4cf`：exit 0。
- 十八組原始審計 awk 記憶體試跑：十八組符合預期。
- 原測試文字／AST 與測試清單比對：exit 0。
- 審查前後 `git status --porcelain --untracked-files=all`：exit 0，stdout 為空。

另已查閱既存證據，以下不是本輪重跑結果：

- 紅燈 JUnit：六個測試、六個 failures、無 errors／skips；失敗原因對應目標功能尚未完成。依據：`.scratch/ac-runs/1b788229/junit.xml:3`；`../workflow-records/sandbox-subtask-compat/red-p3.md:28` 起。
- 本輪綠燈 JUnit：八個測試、無 failures／errors／skips，包含兩個新增回歸測試。依據：`.scratch/ac-runs/c21f3dde/junit.xml:3`、`:10`、`:11`。
- 部分驗收報告綁定受審版本，六個指定案例通過、測試指令 exit 0，明確標為非完整驗收。依據：`../workflow-records/sandbox-subtask-compat/acceptance-run-p3.md:3`、`:10`、`:14`、`:15`。
- 交接所指 `logs/m3-r2-verify.log:1` 起記錄八個測試通過；`:3312` 記錄二十組 shell suites 通過；`:3330`、`:3335` 記錄 270 與 134 個 Python tests，其中一項 skip；`:3344` 明列 shellcheck 未執行。此紀錄與交接描述一致。

**4. 未驗證項目與原因**

- 未重跑 p3 unittest、`junit_runner.py`、`ac_trace.py --red／--run --cases`、`tests/run-all.sh`：會建立測試目錄、Git fixture 或驗收產物，違反嚴格唯讀要求。
- 未端到端重跑 Planner／Auditor 的檔案發布及 `.rejected` 移轉；本輪以控制流程、原始 awk 試跑及既存 JUnit 查證。
- 完整十五案例驗收仍待 p4；本輪部分驗收不能替代 4.6／4.7。依據：`docs/plans/sandbox-subtask-compat-plan.md:9`、`:19`。
- shellcheck 的 CI 結果、全量回歸中單一 skip 的實際觸發原因，以及外部模型真實輸出品質，未於本輪確認。

**5. 試跑觀察**

首次以 heredoc 傳入唯讀試跑程式時，zsh 因無法建立暫存檔而回傳 exit 1；改用 `python3 -c` 後成功，沒有申請放寬權限。Git／系統 Python 啟動器另有無法建立 `/tmp/xcrun_db-*` 快取的警告，相關核對仍取得上述有效輸出與結束碼。全程未修改檔案，未執行 Git 寫入。

審查結論：通過