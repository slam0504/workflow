本輪需修正：發現兩項未滿足核准規格的問題。既存 6/6 綠燈證據有效，但未涵蓋下列反例。

基準 SHA：338246bbe6632c08f2cefae967916e7ed5812194
受審 SHA：f928b908a3d5f08529174d34545bedea9029ec03

**1. 問題清單**

1. **[阻塞] 分類標題下的阻塞項仍能跨項借用建議項的證據。**

   以下問題清單搭配四個完整審計章節及「需修正」結論時，受審版本的原始驗證 awk 回傳 **exit 0**；同一輸入在基準版本回傳 **exit 1，missing structured evidence**：

   ```markdown
   ### [阻塞]
   - [阻塞] 缺少檢核，沒有證據
     - [建議] 可改善（scripts/ok.sh:10）
   ```

   新分類分支遇到已標記的阻塞清單時，略過當下驗證，交由外層逐行處理；但外層收集縮排內容時，沒有在 `[建議]`／`[領域提醒]` 處中斷，因此將建議項的位置證據算給阻塞項。依據：`teamwork-workflow/skill/scripts/check-artifacts.sh:584`、`:594`、`:660`、`:670`、`:682`。

   這違反 `docs/acceptance/sandbox-subtask-compat.md:84` 的禁止跨項借證據要求，也反駁交接紀錄 `../workflow-records/sandbox-subtask-compat/handoff-p3.md:15` 的完整防護宣稱。既有測試只覆蓋未縮排的建議項，未覆蓋此組合：`tests/test_sandbox_subtask_compat_p3_bdd.py:720`。

   應讓已標記、未標記阻塞項採用一致的項目邊界，並補上上述反例。

2. **[阻塞] Planner 正規化後驗證失敗，`.rejected` 保存的是改寫後內容，原始輸出會遺失。**

   `normalize_pure_h1_milestones` 先直接改寫候選檔，接著才驗證；驗證失敗則將同一檔案移至 `.rejected`。依據：`teamwork-workflow/skill/scripts/invoke-planner.sh:595`、`:621`、`:623`。

   唯讀試跑使用完整四個 H1 固定章節，但讓 `M1` 缺少必要欄位：

   - 原始正規化 awk：**exit 0，輸出與原文不同**。
   - 將結果送入原始里程碑驗證 awk：**exit 1**，指出缺少子任務或目標與驗收指令。

   因此依目前控制流程，`.rejected` 必定收到已改寫的版本。這未滿足「未通過之原始輸出完整保留」：`docs/acceptance/sandbox-subtask-compat.md:85`。目前測試使用不會觸發正規化的 `BROKEN_PLAN_CANDIDATE`，故未涵蓋此情況：`tests/test_sandbox_subtask_compat_p3_bdd.py:805`、`:827`。

   應保留原始候選內容，另行正規化及驗證；失敗時仍保存原始輸出。

以上兩項均屬第一層「規格未達」，不以重大三條件降為建議。

3. **[建議] p4 驗收前需釐清 `<<` 靜態契約與既有審查包標記的衝突。**

   共用契約禁止腳本任何位置出現 `<<`，但驗證器含有 `<<<審查包結束>>>` 字串：`docs/plans/sandbox-subtask-compat-plan.md:22`、`teamwork-workflow/skill/scripts/check-artifacts.sh:1105`。已對照基準版本，同一字串原已存在，並非本輪新增。完整靜態驗收列於 p4，不應將本輪語法檢查通過解讀成此條款已達成：`docs/plans/sandbox-subtask-compat-plan.md:19`。

**2. 六個 BDD 案例核對**

| 案例 | 核對結果與證據 |
|---|---|
| SBX_S03_1 | 測試實際呼叫調度腳本、擷取 prompt 並驗證報告；涵蓋預覽、省略輪次及前輪報告。斷言符合案例意圖。`tests/test_sandbox_subtask_compat_p3_bdd.py:240`、`:273`、`:280`、`:328` |
| SBX_S03_2 | 驗證雙語 help、缺 review-pack、非法確認輪與非法輪次；同時檢查結束碼及錯誤原因。`:349`、`:389`、`:404`、`:419` |
| SBX_S04_1 | 涵蓋兩支腳本的預設值、config／環境變數／CLI 優先序、CHECKLIST 內嵌及外部超預算警告。`:494`、`:509`、`:524`、`:553`、`:574`、`:608` |
| SBX_S04_2 | 已涵蓋合法分類、問題標題子清單、缺證據、空分類與未縮排跨項借證據；缺少阻塞標記搭配縮排建議項的反例，見阻塞項 1。`:657`、`:671`、`:685`、`:706`、`:730` |
| SBX_S04_3 | 有檢查兩支腳本不覆寫 `prior`、保存內容及回報路徑；缺少先正規化再驗證失敗的組合，見阻塞項 2。`:792`、`:823` |
| SBX_S04_4 | 檢查 prompt 骨架、四章節與 M1 層級修正、程式碼區塊註解保留，以及缺章節仍拒絕。`:907`、`:914`、`:920`、`:970` |

測試中的外部模型 CLI 為 fake；調度腳本與驗證器未被替換，符合核准的資料計畫。依據：`tests/test_sandbox_subtask_compat_p3_bdd.py:156`、`:187`，以及 `.scratch/ac-runs/a024f535/data-sources.jsonl:1` 至第 6 筆。測試名稱與清單的 6 筆登記也經 AST 對照一致：`docs/acceptance/sandbox-subtask-compat.tests.md:12`。

**3. 驗證結果**

本輪實際執行：

- 三支變更腳本及兩份 locale 分別執行 `/bin/bash -n`：**全部 exit 0**。
- `bash workflow-qa/doc-size-gate.sh --ci`：**exit 0**。
- `bash workflow-qa/check-agent-neutrality.sh --ci`：**exit 0**。
- `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 bdd-acceptance/tools/ac_trace.py --verify-chain /Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-approval-v1.md`：**exit 0，v1 通過**。
- 核准紀錄的 `git ls-files --error-unmatch`、`git diff --quiet HEAD`：**均 exit 0**；目錄只有 v1，該檔歷史只有建立紀錄。
- `git diff --check 338246b f928b90`：**exit 0**。
- `git merge-base --is-ancestor 26eced8 f928b90`：**exit 0**。
- `git diff --exit-code 26eced8 f928b90 -- tests`：**exit 0**，紅燈後未修改測試。
- 規格在基準至受審版本間的 `git diff --exit-code`：**exit 0**。
- 原始審計 awk 的 10 組記憶體內試跑：**9 組符合預期，1 組錯誤接受**，即阻塞項 1。
- 審查前後 `git status --porcelain --untracked-files=all`：**exit 0、無輸出**。

另已讀取原始留存證據：

- 紅燈 JUnit：**6 tests、6 failures、0 errors、0 skipped**；失敗原因分別對應未支援 plan、help 缺 plan、預算未套用、分類標題誤拒、未保存 rejected、缺 Planner 骨架，並非環境失敗。依據：`.scratch/ac-runs/1b788229/junit.xml:3`、`../workflow-records/sandbox-subtask-compat/red-p3.md:28`。
- 綠燈 JUnit：**6 tests、0 failures、0 errors、0 skipped**。依據：`.scratch/ac-runs/a024f535/junit.xml:3`。
- 部分驗收報告綁定本輪受審版本，測試指令 exit 0，明確標示非完整驗收。依據：`../workflow-records/sandbox-subtask-compat/acceptance-run-p3.md:3`、`:10`、`:14`、`:15`。
- 全量回歸留存 log 記錄 20 套 shell suites、270 與 132 個 Python tests 通過，其中 **1 skip、shellcheck 未執行**，不能概括為所有檢查均執行通過。依據：交接所指 `review-pack.md:53`、`:58`、`:60`、`:67`。

變更共 7 個檔案，均落在 p3 允許範圍；紅燈 commit 僅新增測試與清單，含正確 Phase trailer。依據：`docs/plans/sandbox-subtask-compat-plan.md:18`；`git show --format=full --stat 26eced8` **exit 0**。

**4. 未驗證項目與原因**

- 未重跑 p3 unittest、`junit_runner.py`、`ac_trace.py --red／--run --cases` 及 `tests/run-all.sh`：會建立測試目錄、Git fixture 或報告，違反本輪嚴格唯讀要求。上述綠燈與回歸結果是已查閱的既存證據。
- 未端到端執行 Planner／Auditor 正式輸出流程；反例採原始 awk 在記憶體內執行，檔案移轉後果另以控制流程查證。
- 完整 15 案例 `ac_trace.py --run` 尚待 p4；本輪部分驗收不能替代 4.6／4.7。依據：`docs/plans/sandbox-subtask-compat-plan.md:9`、`:19`。
- 外部模型的實際規劃／審計品質未驗證；核准測試使用 fake CLI。既存回歸的單一 skip 原因及 CI shellcheck 結果亦未確認。

**5. 試跑觀察**

macOS 的 Git／系統 Python 啟動器曾輸出無法建立 `/tmp/xcrun_db-*` 快取的警告；相關唯讀命令仍回傳上述結束碼與有效結果，未申請放寬權限。反例試跑未建立任何檔案，亦未執行 Git 寫入。

審查結論：需修正