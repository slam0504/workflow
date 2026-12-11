本輪需修正：r3 已修復一般檔案的同狀態改寫偵測，紅燈後也沒有削弱既有斷言；但 B3 的原工作樹保護仍可被保留下來的符號連結繞過，尚不能認定徹底修復。

**1. 審查版本與範圍**

- 基準 SHA：`a4a1beb9c62a488d22307f713e17adc27f43a0c5`
- 受審 SHA：`a84c4f67a3ccbccf33205c7b9907f3d97cda63a1`
- 工作目錄：`/Users/eason/playground/workflow-p1`
- 本輪為 r3，非確認輪 3C。已載入 `git-branch-workflow`、`bdd-acceptance`，依指定草案 §4.4 審查。
- 已核對基準至受審 SHA 的異動，以及 `6c206f0..a84c4f6` 修正、r2 紀錄、交接、規格、核准與驗收證據。

實測 `HEAD`、本機 `origin/feat/tw-ctx-opt-s1-p1-core` 均為受審 SHA；基準及紅燈 SHA 均為其祖先。11 個異動檔符合 [plan.md:21](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/plan.md:21) 的允許範圍。審查前後 `git --no-optional-locks status --porcelain --untracked-files=all` 均無輸出。

**2. 問題清單**

**[阻塞] B3：保留的符號連結仍可能讓驗收指令改動原工作樹，且副本快照漏判**

規格要求「全程不改動受檢工作樹」，見 [tw-ctx-opt-s1.md:48](/Users/eason/playground/workflow-p1/docs/acceptance/tw-ctx-opt-s1.md:48)。

目前有效的 `create_verify_sandbox` 使用 `cp -Rp` 複製工作樹，之後只對 `.git` 檔進行重建，沒有處理工作樹中的符號連結，見 [pre-audit.sh:209](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:209)。本機 [cp.1:108](/usr/share/man/man1/cp.1:108) 明載 `-R` 會複製符號連結本身。

可由現行程式路徑推出以下反例：

1. 原 repo 的 `src/app.sh` 是一般檔案，內容為 A；另有已追蹤的 `src/app-link.sh`，以絕對路徑指向原 repo 的 `src/app.sh`。兩者均在允許範圍內。
2. 複製後，副本中的 `app-link.sh` 仍指向原檔。
3. `--verify-cmd "printf B > src/app-link.sh"` 雖然使用相對路徑、在副本目錄執行，仍會改寫原 repo 的 `app.sh`。
4. 副本的一般檔案仍是 A，連結文字也沒變；目前只比較副本的 Git diff、狀態與未追蹤項目，因此可能完全看不到原檔變更。

執行位置見 [pre-audit.sh:605](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:605)，快照內容見 [pre-audit.sh:240](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:240)，比較位置見 [pre-audit.sh:666](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:666)。`.git` 為目錄或 worktree 檔案時，都先經過同一個保留連結的複製步驟。

這是**程式路徑與本機指令文件查證，未執行寫檔反例**。它直接違反已核准的內容保護要求，屬第一層「規格未達／資料保護缺陷」，不套用第二層重大三條件。

建議在執行驗收前拒絕可能寫回原工作樹的連結，或建立確實限制寫入範圍的隔離方式，並補上普通 repo、linked worktree 的對應回歸案例。交接中「完全隔離、原工作樹全程零寫入」的宣告亦須隨修正結果調整，見 [handoff-p1.md:12](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/handoff-p1.md:12)。

**[建議] S1：移除重複函式定義**

`create_verify_sandbox`、`capture_worktree_snapshot` 各出現兩次，後面的定義會覆蓋前面的定義。目前內容相同，未形成額外功能阻塞，但容易讓後續修正只改到無效版本。見 [pre-audit.sh:108](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:108)、[pre-audit.sh:202](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:202)。

**[建議] S2：補上真正的 linked worktree 測試**

程式已加入 `.git` 檔案處理分支，見 [pre-audit.sh:210](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:210)。但目前前置檢查案例仍使用 `git init` 建立的一般 repo，見 [測試:87](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:87)、[測試:502](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:502)。新增內容改寫案例沿用同一 fixture，並未驗證 linked worktree 分支。

因此本輪只能確認「有 worktree 處理程式」，不能把 13/13 解讀為「worktree 情境已實測通過」。

**3. r3 修正與紅燈後測試複核**

一般檔案的原內容保護與同狀態改寫，已有直接對應的實作及斷言：

- 驗收移至副本執行，前後比較 cached／unstaged binary diff 與未追蹤檔雜湊，見 [pre-audit.sh:234](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:234)、[pre-audit.sh:592](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:592)。
- 新增禁止檔位元組不變、原 repo 不出現殘留檔的斷言，見 [測試:820](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:820)。
- 新增已修改允許檔 A→B 的阻斷與原檔保護斷言，見 [測試:825](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:825)。

對 `7101f12..a84c4f6` 的實測比較：

```text
assertion AST: red=152 r3=184 removed=0 added=32
git diff --numstat: 200 insertions, 1 deletion
```

唯一刪除行是 fixture 的 `AC-3` 字串行；替換後保留相同文字並增補巢狀資料。逐段 diff 與斷言語法樹比較未發現刪除、放寬或繞過既有斷言。r2→r3 僅增加內容保護及同狀態改寫的檢查。

**4. BDD 既有七項（v4 6.2）**

| 項目 | 核對結果與證據 |
|---|---|
| 1. 案例對應實際情境 | 涵蓋切片、邊界、驗收、prompt 與 SOP；B3 仍缺上述連結情境。規格見 `docs/acceptance/tw-ctx-opt-s1.md:38、54、68、85`。 |
| 2. 關鍵斷言有效 | 切片有包含／排除檢查；污染案例有退出碼、診斷及原內容檢查。見測試 `:300、312、806、820、851`。仍不足以涵蓋完整隔離要求。 |
| 3. 紅燈原因正確 | 保存 JUnit 實測解析為 **13 tests、12 failures、0 errors/skips**；失敗為缺少新腳本、新旗標不支援及 SOP 未更新，符合目標尚未實作。見 `red-p1.md:28` 起。未重跑歷史紅燈。 |
| 4. 規格與核准一致 | 本輪 `--verify-chain`、`--coverage-only` 均 exit 0；規格 blob 為 `aa06c6abba2a0d38699f2751e21401c76a9b544d`，符合核准檔 `:5–8`。 |
| 5. 資料宣告符合程式 | r3 保存 13 筆皆為 fake，名稱集合與測試一致；符合隔離 repo、fixture、mock CLI。見測試 `:87、155、183`。mock 結果僅支持調度及 prompt 組裝。 |
| 6. 測試清單完整 | coverage-only：13 案、13 列、無發現；原始碼與 r3 JUnit 測試名稱集合一致。 |
| 7. 紅燈後未削弱斷言 | 原 152 個斷言全部保留，新增 32 個；詳見上節實測輸出。 |

**5. BDD 新增六項（v5 6.8）**

| 項目 | 核對結果與證據 |
|---|---|
| 1. 完整核准鏈 | 目錄僅有 v1；本輪以該檔執行 `--verify-chain`，exit 0。 |
| 2. 非情境區段未改變判定 | 基準至受審 SHA 的規格 diff 為空；初版區段一併核准，見核准檔 `:8–9、35–38`。 |
| 3. 4.6／4.7 指令合法 | [plan.md:7](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/plan.md:7) 要求全套測試、完整 `--run` 與逐版核對，禁止 `--cases`／`--regression`；未驗證未來實際整合執行。 |
| 4. 跨階段測試未削弱 | 本案為 p1；已核對紅燈至受審 SHA 的完整測試差異，原斷言無刪減。 |
| 5. 「既有」案例行為未變 | 僅 `TWS1_S04_2` 標為既有，仍執行既有品質檢查與 Teamwork 套件，見 [測試:1574](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:1574)。原套件不在異動清單中。 |
| 6. 核准檔為紀錄分支版本 | `git ls-files --error-unmatch` 通過、`git diff --exit-code HEAD` 無差異；歷史僅建立紀錄的 `63b8ae4`，沒有後續改寫。核准例外為空，見核准檔 `:11–14`。 |

**6. 本輪驗證結果**

| 實際執行項目 | 實測結果 |
|---|---|
| 46 個追蹤中 `.sh` 的 `/bin/bash -n` | 0 failures |
| 6 個異動 Shell 檔的 `shellcheck -S warning` | exit 0，無輸出 |
| `workflow-qa/doc-size-gate.sh --ci` | exit 0，四份文件皆符合上限 |
| `workflow-qa/check-agent-neutrality.sh --ci` | exit 0，10 targets checked |
| BDD `TWS1_S03_4`、`TWS1_S04_1` | `Ran 2 tests … OK` |
| 核准鏈、coverage-only | 均 exit 0；coverage-only 非驗收 |
| `git diff --check a4a1beb a84c4f6` | exit 0，無輸出 |
| r3 保存 JUnit／資料來源解析 | 13 tests、0 failures/errors/skips；13 筆 fake；名稱集合一致 |

[acceptance-run-p1-r3.md:7](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/acceptance-run-p1-r3.md:7) 的 13/13 與保存 JUnit 相符；HEAD、規格與工具雜湊亦吻合。這是保存證據核對，並非本輪重新執行完整驗收，也不能消除 B3 的未覆蓋缺口。

**7. 未驗證項目與原因**

- 未重跑完整 `ac_trace.py --run`、`tests/run-all.sh`、其餘 BDD、Teamwork `test-entries.sh`／`selftest.sh`：會建立檔案、隔離 repo、mock CLI 或執行 git 寫入，與嚴格唯讀限制衝突。副作用例見 [測試:87](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:87)。
- 未執行符號連結寫檔反例、linked worktree 端到端測試、歷史紅燈回放或變異測試。
- 未確認真實 Planner／Auditor CLI 執行、遠端即時推送狀態及後續 4.6／4.7 整合驗證。
- 交接中的全套測試與 `scan-quiet.sh` 通過宣告，未列為本輪獨立重驗結果。

**8. 試跑觀察**

- 系統 git 啟動器嘗試建立 xcrun 暫存快取而被拒絕；後續使用 CommandLineTools git 完成唯讀檢查。
- 紅燈證據解析首次假設程式碼區塊格式而失敗，改按實際 JSON 行解析後完成核對。
- RAG auditor 首次缺 `--report` 回傳 exit 64；補入 r2 紀錄後 exit 0，但只比對到泛用 `acceptance` draft，未據此採用任何本案裁示。
- 全程未修改檔案、未執行 git 寫入；完整審查紀錄以本回覆交付。

審查結論：需修正