本輪需修正：r1 的原始反例已修復，但命令證據辨識仍有漏判，否定範圍修正也引入回歸。原六個驗收測試 AST 未改，保存的 17/17 零例外驗收資料核對一致。

**審查範圍**

- 基準 SHA：`84766a4635c6378b36b313802a8a0b4aa623fb7b`
- 受審 SHA：`44a6398354c0f789e1543f854b1e20dd80aa72a5`
- 工作目錄：`/Users/eason/playground/workflow-l0-p3`
- 依 git-branch-workflow 草案 §4.4，審查完整基準差異並重點複驗 r1 修正。
- 實測 HEAD 等於受審 SHA，`workflow-l0-gates-base-v3^{}` 等於基準 SHA。差異僅涉及[規劃書第 17 行](/Users/eason/playground/workflow-l0-p3/docs/plans/workflow-l0-gates-plan.md:17)允許的四個檔案；審查結束時工作樹為空白狀態。

**問題清單**

1. **[阻塞] 無參數命令仍依賴特定標籤或白名單，會拒絕明確的執行證據。**

   [命令辨識第 706 行](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:706)與[第 718 行](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:718)要求單詞命令位於白名單，或前綴符合帶冒號的命令標籤。實際透過 `main()` 測得：

   ```text
   - [阻塞] 實測執行 `uname`，exit 0。
   rc=1，REF_BLOCKER_NO_EVIDENCE

   - [阻塞] 實測：`uname`，exit 0。
   rc=0，findings=[]
   ```

   兩者都明確描述同一個命令及結束碼，卻僅因敘述形式不同而得到相反結果。不符合[規格第 111 行](/Users/eason/playground/workflow-l0-p3/docs/acceptance/workflow-l0-gates.md:111)接受明確命令與結束碼證據的要求。r1 的 `pytest` 案例已修復，但一般無參數命令尚未完整解決。

   應讓明確執行語境支援無參數命令，同時保留純檔名拒絕測試。

2. **[阻塞] 子句切分會移除仍然有效的禁止語意，誤判合規禁止敘述。**

   [分隔規則第 300 行](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:300)無條件切開逗號及「完成後」；[第 1198 行](/Users/eason/playground/workflow-l0-p3/teamwork-workflow/skill/scripts/l0-audit-gates.py:1198)只保留最後一段，因此以下明確禁止寫回的文字被回報為違規：

   ```text
   禁止完成後執行 `git commit`。
   rc=1，READONLY_WRITEBACK_FORBIDDEN

   禁止執行 `git commit`，`git push`。
   rc=1，READONLY_WRITEBACK_FORBIDDEN

   do not run `git commit`, `git push`, or `git add`.
   rc=1，READONLY_WRITEBACK_FORBIDDEN
   ```

   對照首輪受審版 `a0f04a2` 的實際判定函式，上述三項均為零發現；受審版則各產生一項發現，確認為本次修正引入的回歸。這些文字沒有要求執行寫回，卻無法通過[規格第 113 行](/Users/eason/playground/workflow-l0-p3/docs/acceptance/workflow-l0-gates.md:113)的合規檢核。

   應區分「禁止事項列舉／禁止動作中的時間修飾」與「後續肯定執行子句」，補齊上述回歸測試。

以上均為已實測的規格／驗證契約未達，依第一層硬阻塞判定需修正。

- **[建議] 保存完整 runner 原始輸出。** [交接紀錄第 40 行](/Users/eason/playground/workflow-records/workflow-l0-gates/handoff-p3.md:40)已補上完整 `tests/run-all.sh` 指令、exit 0 與分項結果，r1 的「未提供完整結果」已有補件。不過目前提供的是交接摘要，未附完整 stdout／stderr；建議保留原始輸出路徑，方便獨立核對。

**本輪驗證結果**

| 檢查 | 實測結果 |
|---|---|
| r1 無參數 `pytest` 證據 | rc=0，無發現 |
| r1 純檔名 `README.md`、帶標籤的 `README.md`、`src/a.py` | 均 rc=1，`REF_BLOCKER_NO_EVIDENCE` |
| `禁止執行 git commit` | rc=0，無發現 |
| 明確執行 `git commit -am fix` | rc=1，`READONLY_WRITEBACK_FORBIDDEN` |
| r1 跨子句案例「不得修改規格，完成後執行…」 | rc=1，正確攔截 |
| 5,000 位 `--window`，真實 subprocess、Python 3.15.2 | exit 2、stdout 空、stderr 有診斷、無 traceback |
| 5,000 位報告行號，透過 `main()` | exit 1、`REF_LINE_OUT_OF_RANGE`、無 traceback |
| 紅燈版至受審版六個 `test_WFL0_*` AST | `RED_TEST_AST 6 True` |
| 首輪版既有十一個測試 AST | `R1_TEST_AST 11 True`；僅新增一個 r1 回歸測試 |
| `ac_trace.py --verify-chain …/acceptance-approval-v1.md` | exit 0，結論通過 |
| 紅燈 commit Phase trailer | exit 0，確認 `workflow-l0-gates-p3` |
| `/bin/bash -n check-artifacts.sh` | exit 0 |
| `shellcheck -S warning check-artifacts.sh` | exit 0，無輸出 |
| 兩項文件品質檢查 | 均 exit 0 |
| 編碼、標準函式庫與 diff 檢查 | 四檔 UTF-8、無 BOM、CR=0；新增 shell `<<` 為 0；Python imports 僅標準函式庫；`git diff --check` exit 0 |
| 結束時 `git status --porcelain --untracked-files=all` | exit 0、輸出空白 |

合成報告測試以 `runpy` 載入原始實作，只將讀檔入口替換為記憶體文字，執行真實判定及 `main()` 輸出；未替換判定結果、未建立檔案，也未執行報告中的命令。此部分不冒稱完整檔案型 CLI 整合重跑。

**保存驗收證據核對**

[驗收報告第 7 行](/Users/eason/playground/workflow-records/workflow-l0-gates/acceptance-run-p3.md:7)記錄 17/17、核准例外 0、未通過 0；[第 12 行](/Users/eason/playground/workflow-records/workflow-l0-gates/acceptance-run-p3.md:12)綁定本次受審 SHA。

本輪實際解析報告指定目錄，得到：

```text
.scratch/ac-runs/3d6efd9c/junit.xml
JUNIT 30 failures 0 errors 0 skips 0

.scratch/ac-runs/3d6efd9c/data-sources.jsonl
DATA 17 17 ['fake']
```

因此，保存資料確實支持「30 項測試通過、17 個不同案例、全部使用 fake 資料」；但未涵蓋本輪發現的反例，不能據此判定所有需求已達成。

**未驗證項目與原因**

未重跑完整 `tests/run-all.sh`、30 項 unittest、`ac_trace.py --run`／`--red` 及 shell suites。這些入口會建立暫存目錄、執行產生檔案的測試或初始化合成 git repo，違反本次嚴格唯讀限制，參見[測試第 93 行](/Users/eason/playground/workflow-l0-p3/tests/test_workflow_l0_gates_p3_bdd.py:93)及[scan-quiet.sh 第 14 行](/Users/eason/playground/workflow-l0-p3/tests/scan-quiet.sh:14)。

交接所述雙版 Python 與完整 runner 通過結果已讀取；其中完整 runner 的歷史執行結果未由本輪獨立重跑確認。

**試跑觀察**

系統 Git／Python 啟動器曾嘗試建立 `/tmp/xcrun_db-*`，遭沙盒拒絕；後續主要檢查改用既有的 CommandLineTools Git 與 Homebrew Python。另有一次審查用解析指令誤用 `case_id` 欄位而失敗，改依實際 `case` 欄位重跑後確認 17 個不同案例；該錯誤屬審查指令，不是受審工具缺陷。全程未修改檔案、未執行 git 寫入。

審查結論：需修正