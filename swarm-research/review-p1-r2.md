本輪覆審通過：前輪兩項阻塞與兩項建議均已修正；未發現新增阻塞。本次未修改任何檔案，未執行 git 寫入操作。

**1. 審查版本與範圍**

- 基準 SHA：`e19362bcb008a6843e041910d5a3e662a0b602d6`
- 受審 SHA：`60ec4ab945d86ee26a43aeb49183782e8061bd6e`
- 實測 `git rev-parse HEAD`、`origin/feat/swarm-research-p1-impl` 均為受審 SHA；`swarm-research-base-v1` 為基準 SHA。
- 審查基準至受審版全部 14 個變更檔案，均符合 `../workflow-records/swarm-research/plan.md:20` 的允許範圍；兩個共用 library 未修改。
- 審查前後 `git status --porcelain --untracked-files=all` 輸出皆為空。

已依 `git-branch-workflow` 草案第 4.4 節及 `bdd-acceptance` 第 9 節核對。

**2. 問題清單與前輪修正**

- **[阻塞]：無未解決項目。**
- **[建議]：本輪無新增項目。**

| 前輪項目 | 本輪查證與判定 |
|---|---|
| [阻塞] 兩欄目標誤套 ID 檢查 | 已修正。兩欄自動編號並保留目標／範圍；三欄與 JSON 仍經共同 ID 檢查。依據：`teamwork-workflow/skill/scripts/invoke-swarm.sh:353`、`:501`，及下列實測。 |
| [阻塞] 規劃書 runner 參數無效 | 已修正為 `--out {junit_dir} --pattern test_swarm_research_bdd.py tests`，與 r2 報告一致。依據：`../workflow-records/swarm-research/plan.md:11`、`acceptance-run-p1-r2.md:8`、`bdd-acceptance/tools/junit_runner.py:98`。 |
| [建議] 交接漏列 BDD 檔案 | 已補齊 14 個檔案，與實測 diff 清單相符。依據：`../workflow-records/swarm-research/handoff-p1.md:15`，包含 `:16`、`:19` 的兩個 BDD 檔案。 |
| [建議] Planner 測試未核對完整路徑及精確行數 | 已加入絕對路徑與精確行數斷言，原有斷言保留。依據：`tests/test_swarm_research_bdd.py:1304`。 |

將實際解析函式載入記憶體，以 Bash 3.2、stdin 試跑，未建立檔案：

```text
src/auth | src/auth
exit=0 id=01 goal=src/auth scope=src/auth

Inspect src/auth | src/auth
exit=0 id=01 goal=Inspect src/auth scope=src/auth

../evil | Escape | src/
exit=1 Error: invalid task ID "../evil" ...

a/b | Slash | src/
exit=1 Error: invalid task ID "a/b" ...
```

因此，前輪解析問題確實修正，非法 ID 防護仍有效。

**3. 紅燈後測試修改與 BDD 查證**

實際檢查：

```text
git diff 5d742b6 60ec4ab -- tests/test_swarm_research_bdd.py
37 insertions(+), 3 deletions(-)

斷言 AST 比對：
old=96 new=103 removed=0 added=7

git diff --quiet 5d742b6 60ec4ab -- docs/acceptance/swarm-research.tests.md
exit=0
```

刪除內容僅為一行註解與兩個錯用兩欄格式的 fixture；非法 ID 改用三欄輸入，原本要求 exit `1` 的斷言仍在。新增兩欄解析成功、預覽內容、不建立輸出，以及 Planner 路徑／行數斷言。依據：`tests/test_swarm_research_bdd.py:602`、`:636`、`:730`、`:1305`。**未發現削弱斷言、刪除測試或新增 skip。**

其餘 BDD 必查項目如下：

| 項目 | 查證結果與證據 |
|---|---|
| 情境與關鍵斷言 | 包含實際 shell 入口、並行上下限、子報告、清理、退出碼及 Planner prompt；不是只有檔案存在性檢查。依據：`tests/test_swarm_research_bdd.py:402`、`:410`、`:419`、`:436`、`:830`、`:907`、`:978`、`:1300`。 |
| mock 與資料來源 | mock 替代外部模型 CLI，保留實際 swarm／dispatcher／artifact checker 執行路徑；符合核准的 fake 資料計畫。依據：`tests/test_swarm_research_bdd.py:255`、`:890`、`docs/acceptance/swarm-research.md:38`。 |
| 紅燈原因 | 歷史報告顯示缺少 swarm 腳本、artifact 分支、文件及 shell 測試，符合尚未實作狀態。依據：`../workflow-records/swarm-research/red-p1.md:28`；`git merge-base --is-ancestor 5d742b6 60ec4ab` exit `0`。 |
| 規格與非情境區段 | `git diff --exit-code e19362b 60ec4ab -- docs/acceptance/swarm-research.md` exit `0`；沒有規格變動或另藏判定規則。11 案例皆為新增，無「修改仍標既有」問題。 |
| 清單完整性 | `--coverage-only` exit `0`：11 案例、11 列、無發現。依據：`docs/acceptance/swarm-research.tests.md:5`。此項不是行為驗收。 |
| 既有測試保留 | `selftest.sh` 僅新增 49 行，`tests/run-all.sh` 僅新增 1 行；未刪改既有測試。依據：實測 `git diff --numstat e19362b 60ec4ab`。 |

**4. 核准鏈、完成條件與驗收證據**

核准目錄目前只有 v1，沒有缺漏的後續版本。本次實測：

```text
紀錄分支：workflow-records
git ls-files --error-unmatch -- swarm-research/acceptance-approval-v1.md
exit=0

git diff --quiet HEAD -- swarm-research/acceptance-approval-v1.md
exit=0

git log --oneline -- swarm-research/acceptance-approval-v1.md
82f25d5 chore(records): add swarm-research plan and v1 acceptance approval

ac_trace.py --verify-chain ../workflow-records/swarm-research/acceptance-approval-v1.md
exit=0，結論：通過
```

核准紀錄含規格 SHA、雜湊、日期與使用者原話，沒有核准例外；檔案歷史只有一次新增。依據：`../workflow-records/swarm-research/acceptance-approval-v1.md:3`、`:11`。

規劃書使用完整 `--run` 與 `--verify-chain`，沒有 `--cases`、`--regression` 或改寫退出碼的包裝。修正後 runner 參數以原始 argparse 區段在記憶體解析，結果為：

```text
Namespace(out='{junit_dir}', pattern='test_swarm_research_bdd.py', start_dir='tests')
```

這只驗證參數可解析，未執行會寫檔的 runner。

r2 驗收報告綁定本次受審 SHA，記錄測試退出碼 `0`、11／11 通過、0 例外，且明列紅燈後測試差異，沒有隱藏修改。依據：`../workflow-records/swarm-research/acceptance-run-p1-r2.md:5`、`:12`、`:38`。

本次另讀取該報告指向的原始執行目錄 `.scratch/ac-runs/0bc18a21`：

```text
JUnit：11 tests、0 failure、0 error、0 skipped
data-sources.jsonl：11 筆，全部 fake
資料來源與 JUnit 測試識別集合：完全相符
```

全套 `tests/run-all.sh` 的退出碼 `0`、測試數與 shellcheck 補驗記於 `../workflow-records/swarm-research/handoff-p1.md:30`；其中 Python 套件有 `skipped=1`，交接已揭露。**全套結果本次僅核對紀錄，未獨立重跑。**

**5. 本次實際驗證結果**

| 檢查 | 實測結果 |
|---|---|
| Bash 版本 | `3.2.57` |
| 8 個變更 shell 檔逐一 `/bin/bash -n` | 全部 exit `0` |
| `shellcheck -S warning`：swarm、swarm 測試、Planner、artifact checker | exit `0` |
| 唯讀重跑 `SWARM_S04_1`、`SWARM_S05_1` | `Ran 2 tests ... OK`；包含雙語 help、未知選項及兩項品質檢查 |
| 新增 swarm 腳本與 shell 測試不含 `<<` | 兩者皆符合；git mode 均為 `100755` |
| `git diff --check e19362b 60ec4ab` | exit `0` |
| 核准鏈、案例／清單對照 | 均 exit `0` |
| 解析函式對抗輸入 | 合法兩欄成功；非法三欄 ID 拒絕，詳見前述輸出 |

**6. 未驗證項目與原因**

- 未重跑完整 `ac_trace.py --run`／`--red`：會建立執行目錄、JUnit、資料來源紀錄，並可能修改 `.git/info/exclude`。依據：`bdd-acceptance/tools/ac_trace.py:987`、`:1006`、`:1068`。
- 未重跑其餘 BDD 整合案例、`test-swarm.sh`、`selftest.sh`、`test-entries.sh`、`tests/run-all.sh`：會建立 fixture、寫檔，部分執行 fixture repo 的 git init／add／commit。依據：`tests/test_swarm_research_bdd.py:128`、`:793`、`tests/run-all.sh:92`。
- 未重新執行歷史紅燈；本輪核對保存報告、祖先關係及測試差異。
- 未呼叫真實外部模型 CLI。核准驗收採 fake，不能據此宣稱真實服務整合已驗證。依據：`docs/acceptance/swarm-research.md:38`。

**7. 試跑觀察**

macOS git 查詢出現無法建立 `/tmp/xcrun_db-*` 快取的診斷；相關唯讀查詢仍成功取得結果。本次未提升權限。記憶體參數檢查初次因輔助程式多擷取一行而發生 `NameError`，縮至純 argparse 區段後通過，未進入寫檔程式碼。最後工作樹狀態仍為空。

審查結論：通過