本輪判定需修正：發現兩項阻塞，分別是兩欄任務格式與文件契約不一致，以及規劃書的完整驗證指令無法執行。本次未修改任何檔案，也未執行 git 寫入。

**審查版本**

- 基準 SHA：`e19362bcb008a6843e041910d5a3e662a0b602d6`
- 受審 SHA：`7f4b42403f7571d2520de6ee1f056445b240c7dc`
- 本次實測 `git rev-parse HEAD` 與受審 SHA 相符；`git status --porcelain --untracked-files=all` 輸出為空。
- 審查範圍為兩個 SHA 間的全部 14 個檔案，均在規劃書允許範圍內。依據：`../workflow-records/swarm-research/plan.md:20`、實測 `git diff --stat e19362b 7f4b424`。

**問題清單**

1. **[阻塞] 兩欄格式將合法的調研目標誤判為任務 ID。**

   文件定義兩欄格式為 `<goal> | <scope>`，但 parser 對第一欄額外套用部分 ID 檢查，導致不含空白的路徑目標遭拒絕。依據：`teamwork-workflow/skill/references/artifacts.md:168`、`teamwork-workflow/skill/scripts/invoke-swarm.sh:353`、`:356`、`:358`。

   本次將原始 `trim_ws`、`parse_tasks_plaintext`、`load_tasks` 函式載入記憶體，以 Bash 3.2、stdin 試跑，沒有建立檔案：

   ```text
   'src/auth | src/auth'
   rc=1
   Error: invalid task ID "src/auth" (only [A-Za-z0-9_-] allowed)

   'Inspect src/auth | src/auth'
   rc=0
   count=1 goal=Inspect src/auth

   '../evil | Escape | src/'
   rc=1
   Error: invalid task ID "../evil" ...
   ```

   現有穿越路徑測試使用 `../evil | Escape`、`a/b | Slash`，依兩欄契約，第一欄其實是目標，並非 ID；因此測試正在要求拒絕合法格式。依據：`tests/test_swarm_research_bdd.py:605`、`:607`、`:609`，shell 測試亦同：`teamwork-workflow/tests/test-swarm.sh:203`。

   應讓兩欄第一欄依目標解析，將非法 ID 測試改成三欄格式，並補上含路徑目標的成功案例。此項屬第一層「規格／文件契約未達」。

2. **[阻塞] 規劃書的完整驗證指令使用不存在的 runner 參數。**

   `../workflow-records/swarm-research/plan.md:11` 使用：

   ```text
   junit_runner.py --junit ... --start-dir tests --pattern ...
   ```

   現行 runner 要求 `--out DIR` 與位置參數 `start_dir`，沒有上述兩個選項。依據：`bdd-acceptance/tools/junit_runner.py:98`。

   本次直接執行規劃書中的 runner 參數形式，實測：

   ```text
   exit=2
   usage: junit_runner.py [-h] --out OUT [--pattern PATTERN] start_dir
   junit_runner.py: error: the following arguments are required: --out
   ```

   程式在參數解析時結束，未建立輸出目錄。交接與既有驗收報告使用的是正確的 `--out {junit_dir} --pattern ... tests`，因此既有通過報告不能證明規劃書指令可用。依據：`../workflow-records/swarm-research/handoff-p1.md:17`、`acceptance-run-p1-r1.md:8`。

   應同步修正規劃書，確保後續 4.6／4.7 使用同一組可執行指令。此項屬第一層「驗證指令失敗」。

3. **[建議] 交接清單漏列兩個 BDD 檔案。**

   交接列 12 個檔案，實際 diff 為 14 個，漏列 `docs/acceptance/swarm-research.tests.md`、`tests/test_swarm_research_bdd.py`。兩者都在授權範圍，沒有越界。依據：`../workflow-records/swarm-research/handoff-p1.md:7`、`plan.md:20`，以及實測 diff 清單。

4. **[建議] Planner 銜接測試可核對完整路徑與精確行數。**

   現在只檢查檔名及任意「行」字，無法單獨證明注入的是正確絕對路徑與行數。依據：`tests/test_swarm_research_bdd.py:1274`。實作確有計算並注入這些資訊：`teamwork-workflow/skill/scripts/invoke-planner.sh:382`，本項不構成已確認的行為缺陷。

**BDD 第 9 節：既有七項**

| 項目 | 審查結果與證據 |
|---|---|
| 1. 實際使用情境 | 涵蓋並行、JSON、預覽、護欄、降級、彙整、Planner 與文件檢查；但兩欄非法 ID fixture 的語意錯誤，見阻塞 1。規格：`docs/acceptance/swarm-research.md:27`、`:42`、`:56`、`:70`、`:84`。 |
| 2. 關鍵斷言 | 有實際檢查並行上下限、輸出、清理、退出碼及 prompt，並非只有存在性檢查；兩欄格式斷言仍須修正。依據：`tests/test_swarm_research_bdd.py:410`、`:419`、`:436`、`:799`、`:947`、`:1269`。 |
| 3. 紅燈原因 | 記錄的失敗為尚無 swarm 腳本、驗證分支、文件及測試腳本，符合尚未實作的狀態。依據：`../workflow-records/swarm-research/red-p1.md:28`。未重新執行歷史紅燈。 |
| 4. 規格與核准一致 | `--verify-chain` 實測通過；規格基準至受審版無差異，雜湊為 `d908b3bc43d734a84bfef28ef20e550f8d33db6d`。核准來源：`../workflow-records/swarm-research/acceptance-approval-v1.md:5`。 |
| 5. 資料來源宣告 | 既有執行目錄內有 11 筆資料來源，全部為 `fake`，測試名稱與 JUnit 完全吻合；程式確實建立 fixture／mock CLI，保留真實 shell 調度路徑。依據：`tests/test_swarm_research_bdd.py:255`、`:342`；實測讀取 `.scratch/ac-runs/1b93d29c/data-sources.jsonl`。 |
| 6. 測試清單完整性 | `--coverage-only` 實測通過：11 案例、11 列、無發現。依據：`docs/acceptance/swarm-research.tests.md:5`。此結果不是行為驗收。 |
| 7. 紅燈後測試修改 | `git diff --quiet 5d742b6 7f4b424 -- tests/test_swarm_research_bdd.py docs/acceptance/swarm-research.tests.md` 回傳 0，沒有紅燈後削弱斷言的差異。 |

**BDD 第 9 節：新增六項**

| 項目 | 審查結果與證據 |
|---|---|
| 1. 完整核准歷史鏈 | 紀錄目錄目前只有 v1；以該檔執行 `--verify-chain` 通過。 |
| 2. 非情境區段 | 基準至受審 SHA 的規格完全未變；沒有新增藏在非情境區段的判定規則。實測 `git diff --quiet e19362b 7f4b424 -- docs/acceptance/swarm-research.md` 回傳 0。 |
| 3. 4.6／4.7 指令 | 規劃包含完整 `--run` 與逐版核對，未使用 `--cases`、`--regression` 或改寫結束碼；但 runner 參數無效，見阻塞 2。依據：`../workflow-records/swarm-research/plan.md:10`。 |
| 4. 跨階段測試削弱 | 本輪為 p1 首輪；紅燈至受審版測試無差異。既有 `selftest.sh` 與 `run-all.sh` 分別僅新增 49 行、1 行，沒有刪除既有測試。實測 diff。 |
| 5. 修改仍標既有的案例 | 不適用；11 案例全為新增，沒有修改後仍標既有的案例。依據：`docs/acceptance/swarm-research.md:38`、`:53`、`:67`、`:81`、`:95`。 |
| 6. 核准紀錄來源與版本 | 紀錄 worktree 分支為 `workflow-records`；v1 通過 `git ls-files --error-unmatch` 及 `git diff --quiet HEAD`。其檔案歷史只有 `82f25d5` 一次新增。無較早核准版本、無延後驗證例外。依據：`../workflow-records/swarm-research/acceptance-approval-v1.md:11` 及本次 git 輸出。 |

**驗證結果**

本次實際執行：

- Bash 版本為 **3.2.57**；8 個變更 shell 檔逐一執行 `/bin/bash -n`，全部 exit 0。
- `shellcheck -S warning` 檢查 swarm、swarm 測試、Planner、artifact checker，exit 0。
- 新增 swarm 腳本與 shell 測試均不含 `<<`；git mode 均為 `100755`。
- `doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci` 均 exit 0。
- 唯讀重跑 `SWARM_S04_1`、`SWARM_S05_1`：`Ran 2 tests ... OK`，涵蓋雙語 help、未知選項與文件檢查。
- `--verify-chain`、`--coverage-only` 均 exit 0。
- `git diff --check e19362b 7f4b424` exit 0；紅燈 commit 為受審 SHA 的祖先。
- 讀取既有 JUnit：11 tests、0 failure、0 error、0 skipped。這是既有執行證據，並非本次重跑完整驗收。

唯讀／防續接與 exit 5 的實作查證：

- 入口明確拒絕可寫、續接及不合法 model 參數：`teamwork-workflow/skill/scripts/invoke-swarm.sh:89`、`:142`。
- 實際派發仍經既有 dispatcher 的 argv 護欄：`invoke-swarm.sh:802`、`lib/wf-dispatch.sh:130`、`:144`、`:214`。
- prompt 使用 `mktemp`；exit 5 保留對應 prompt、列出目標及後續彙整指引：`invoke-swarm.sh:784`、`:855`、`:862`、`:871`、`:877`。
- 四份規範文件已加入 swarm／Planner 銜接說明；兩欄格式一致性仍受阻塞 1 影響。依據：`teamwork-workflow/README.md:8`、`skill/SKILL.md:52`、`teamwork-spec.md:55`、`skill/references/artifacts.md:168`。

**未驗證項目與原因**

- 未執行完整 `ac_trace.py --run`／`--red`：會建立執行目錄、JUnit、資料來源紀錄，可能寫入 `.git/info/exclude`。依據：`bdd-acceptance/tools/ac_trace.py:987`、`:1005`、`:1068`。
- 未重跑其餘 BDD 整合案例、`test-swarm.sh`、`selftest.sh`、`test-entries.sh`、`tests/run-all.sh`：會建立 fixture、寫入檔案，部分會執行 fixture repo 的 git init/add/commit，違反本次嚴格唯讀限制。依據：`tests/test_swarm_research_bdd.py:135`、`teamwork-workflow/tests/test-swarm.sh:60`。
- 未呼叫真實外部模型 CLI；既有驗收明確使用 fake，不能據此宣稱真實服務整合已驗證。
- 交接所述全套測試數與結果僅核對紀錄，未獨立重跑。依據：`../workflow-records/swarm-research/handoff-p1.md:21`。

**試跑觀察**

macOS git 啟動時出現無法建立 `/tmp/xcrun_db-*` 快取的診斷；相關唯讀 git 查詢仍回傳 0 並取得結果。本次未提升權限或放寬唯讀限制。受審工作目錄最後狀態仍為空；紀錄 worktree 中現有的未追蹤審查／prompt 檔未由本次修改或清理。

審查結論：需修正