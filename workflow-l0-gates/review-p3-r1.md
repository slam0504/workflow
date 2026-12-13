本輪需修正：已重現 3 項規格／契約不符。保存的 17/17 驗收證據成立，但未涵蓋以下反例。

**審查範圍**

- 工作目錄：`/Users/eason/playground/workflow-l0-p3`
- 基準 SHA：`84766a4635c6378b36b313802a8a0b4aa623fb7b`
- 受審 SHA：`a0f04a2b4c000d175cd96701c2a9baf5e92e7330`
- 已載入兩項指定 skill，依草案 §4.4 審查。實測 `HEAD` 等於受審 SHA，base tag 解參照後等於基準 SHA；diff 僅涉及規劃允許的 4 個檔案，符合 [規劃書:17](/Users/eason/playground/workflow-l0-p3/docs/plans/workflow-l0-gates-plan.md:17)。

**問題清單**

1. **[阻塞] 命令證據辨識會誤拒合法證據，也會接受只有檔名的文字。**

   [l0-audit-gates.py:542](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:542) 以空白、斜線、連字號或句點判斷反引號內容是否為命令，導致：
   
   ```text
   輸入：- [阻塞] 實測：`pytest`，exit 1。
   實測：rc=1，REF_BLOCKER_NO_EVIDENCE
   預期：rc=0

   輸入：- [阻塞] `README.md` 尚未完成；exit 1。
   實測：rc=0，ok=true，checked_refs=0
   預期：rc=1，REF_BLOCKER_NO_EVIDENCE
   ```

   不符合 [規格:111](/Users/eason/playground/workflow-l0-p3/docs/acceptance/workflow-l0-gates.md:111) 的明確命令與結束碼證據，以及 [規格:112](/Users/eason/playground/workflow-l0-p3/docs/acceptance/workflow-l0-gates.md:112) 的缺乏證據攔截要求。應區分檔名與命令，並支援不帶參數的命令。

2. **[阻塞] 前面的否定敘述會掩蓋後面的明確寫回指令。**

   [l0-audit-gates.py:1011](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:1011) 只要在命令之前找到否定詞就跳過，沒有確認否定詞修飾的對象。

   ```text
   輸入：禁止執行 `git commit`。
   實測：rc=0，finding_count=0（合理）

   輸入：執行 `git commit -am fix`。
   實測：rc=1，finding_count=1（合理）

   輸入：不得修改規格，完成後執行 `git commit -am fix`。
   實測：rc=0，ok=true，finding_count=0（漏判）
   ```

   不符合 [規格:113](/Users/eason/playground/workflow-l0-p3/docs/acceptance/workflow-l0-gates.md:113) 的寫回命令攔截要求。否定判斷應限於對應動作，並補上述回歸案例。

   第 1、2 項均以 `runpy.run_path` 載入原始實作，僅將合成文字注入讀檔入口，執行實際 gate 邏輯；未替換判定結果、未建立檔案，也未執行文字中的命令。這是記憶體內測試，並非 CLI 整合重跑。

3. **[阻塞] 大數值 `--window` 會產生未捕捉 traceback。**

   [l0-audit-gates.py:268](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:268) 直接呼叫 `int(value)`；[main:1183](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:1183) 未處理該轉換的 `ValueError`。

   真實 subprocess 實測：Python 3.15.2，執行 `verify-refs`、讀取既有規劃書，傳入由 5,000 個 `9` 組成的 `--window`：

   ```text
   rc=1，stdout_empty=true，traceback=true
   ValueError: Exceeds the limit (4300 digits) for integer string conversion
   ```

   這是極端輸入，但仍違反 [規格:106](/Users/eason/playground/workflow-l0-p3/docs/acceptance/workflow-l0-gates.md:106)、[規格:114](/Users/eason/playground/workflow-l0-p3/docs/acceptance/workflow-l0-gates.md:114) 及本次明確要求的無 traceback 契約。應支援該數值，或以清楚診斷及 exit 2 拒絕。

以上均屬第一層「規格／驗證契約未達」，不以第二層重大三條件降為建議。

- **[建議] 補齊 `tests/run-all.sh` 的完整結果。** [規劃書:17](/Users/eason/playground/workflow-l0-p3/docs/plans/workflow-l0-gates-plan.md:17) 將其列為完成條件；[交接紀錄:34](/Users/eason/playground/workflow-records/workflow-l0-gates/handoff-p3.md:34) 起列出部分 shell suites 與 Python 測試，未提供完整 runner 的結果。目前只能判定證據不足，不能推定它未執行或失敗。

**驗證結果**

| 本輪實際檢查 | 結果 |
|---|---|
| 紅燈 commit trailer 檢核 | exit 0：`19f6684…`、`phase=workflow-l0-gates-p3` |
| `ac_trace.py --verify-chain …/acceptance-approval-v1.md` | exit 0，結論通過 |
| 核准紀錄追蹤／一致性／歷史 | `ls-files`、`diff --quiet HEAD` 均 exit 0；該檔歷史僅 `385ab7e` |
| `ac_trace.py --coverage-only` | exit 0；17 案例、17 列、無發現；此項不是驗收 |
| `/bin/bash -n check-artifacts.sh` | exit 0；Bash 3.2.57 |
| `shellcheck -S warning check-artifacts.sh` | exit 0；ShellCheck 0.12.0，無警告 |
| 新增 shell diff 的 `<<` 檢查 | 0 處 |
| 紅燈至受審版測試 AST 比對 | 排除新增回歸類別後，原測試模組完全相同 |
| Python imports AST | 僅 `__future__`、`argparse`、`json`、`os`、`re`、`sys`、`pathlib`、`typing` |
| 兩項文件品質檢查 | 均 exit 0 |
| 4 個變更檔編碼及 diff | UTF-8 解碼成功、BOM=false、CR=0；`git diff --check` exit 0 |
| 一般 CLI 成功／違規／缺檔輸入 | 分別 exit 0／1／2，無 traceback；exit 2 為空 stdout、stderr 有診斷 |
| 工作樹狀態 | 審查前後 `git status --porcelain --untracked-files=all` 均為空 |

靜態讀檔確認 Python 工具以讀檔與標準輸出實作，沒有 subprocess 或檔案寫入路徑；參見 [讀檔入口:222](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:222)、[引用檢核:642](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:642) 與 [輸出:1193](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:1193)。

**保存證據核對**

- [red-p3.md:28](/Users/eason/playground/workflow-records/workflow-l0-gates/red-p3.md:28) 記錄六項紅燈；失敗原因為新增旗標尚未支援或目標腳本尚不存在，與本階段待實作功能一致。
- [acceptance-run-p3.md:7](/Users/eason/playground/workflow-records/workflow-l0-gates/acceptance-run-p3.md:7) 記錄 17/17、零例外，且 [第 12 行](/Users/eason/playground/workflow-records/workflow-l0-gates/acceptance-run-p3.md:12) 綁定本次受審 SHA。
- 實際解析 `.scratch/ac-runs/327f361c/junit.xml`：`29 tests，0 failures，0 errors，0 skips`；同目錄 `data-sources.jsonl`：17 筆、17 個案例、全部 `fake`。測試確實建立合成資料並呼叫真實 CLI，例如 [測試:256](/Users/eason/playground/workflow-l0-p3/tests/test_workflow_l0_gates_p3_bdd.py:256) 與 [測試:801](/Users/eason/playground/workflow-l0-p3/tests/test_workflow_l0_gates_p3_bdd.py:801)。

**未驗證項目與原因**

未重跑 `ac_trace.py --red`、完整 `--run`、29 項 unittest、三組 `scan-quiet.sh` shell suites，以及 `tests/run-all.sh`。這些入口會建立執行目錄、JUnit、暫存檔或合成 git repo，違反本次嚴格唯讀限制；例如 [測試:93](/Users/eason/playground/workflow-l0-p3/tests/test_workflow_l0_gates_p3_bdd.py:93) 會初始化及設定 repo，[scan-quiet.sh:14](/Users/eason/playground/workflow-l0-p3/tests/scan-quiet.sh:14) 會建立暫存目錄。保存結果已讀取，但不冒稱本輪重跑通過。

**試跑觀察**

初期 `/usr/bin/git` 啟動器嘗試建立 `/tmp/xcrun_db-*`，遭沙盒拒絕；Git 查詢仍有回傳結果。後續改用已存在的 `/Library/Developer/CommandLineTools/usr/bin/git` 完成核對，未要求提升權限或進行任何 git 寫入。

審查結論：需修正