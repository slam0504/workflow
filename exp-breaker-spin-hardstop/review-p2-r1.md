本輪判定需修正：發現一項違反斷路器來源檔不得變動的缺陷。保存的兩案通過紀錄未涵蓋此情況。

基準 SHA：dbf53f21d9a694b782d404dec0e22004b5baa60c
受審 SHA：845e8d5c32f68c96422cd921a80cbea82278f144

以下相對路徑以 `/Users/eason/playground/workflow-p2` 為起點。

**問題清單**

1. **[阻塞] 輸入與輸出同一路徑時，會覆寫斷路器來源檔。**  
   `--from-breaker` 可以指向 `<run-dir>/hard-stop.json`。來源讀取只檢查一般檔案、JSON 與必要欄位，沒有排除此路徑；當內容為合法的 `should_trip=true, executed_abort=false` 時，程式會讀完來源，再以停派證據取代同一個檔案。
   
   證據：來源檢查位於 `teamwork-workflow/skill/scripts/hard-stop.sh:404`，讀取後寫入位於 `:515`、`:555`，實際取代目標位於 `:389`。這會違反 `docs/acceptance/exp-breaker-spin-hardstop.md:52` 的「輸入斷路器 JSON SHA-256 零變動」，屬第一層硬阻塞。
   
   現有測試將輸入放在 `scratch/tripped.json`、輸出放在 `scratch/run-main/hard-stop.json`，因此 SHA-256 斷言無法發現此問題（`tests/test_exp_breaker_spin_hardstop_p2_bdd.py:192`、`:219`、`:226`、`:228`）。
   
   修正要求：寫入前拒絕來源與停派輸出為同一路徑的情況，並新增回傳錯誤且來源位元組不變的回歸測試。本項為讀碼確認，未執行會覆寫檔案的重現。

**BDD 第 9 節完整對照**

| 項目 | 審查結果與證據 |
|---|---|
| v4-1 實際使用情境 | 涵蓋未觸發、觸發、明確停派、後續切片阻斷及非法輸入，符合 S02 情境。規格 `docs/acceptance/exp-breaker-spin-hardstop.md:44`；測試 `tests/test_exp_breaker_spin_hardstop_p2_bdd.py:156`、`:243`、`:360`。 |
| v4-2 關鍵斷言 | 確實檢查退出碼、schema、來源 SHA-256 與切片未產出；但缺少上述同路徑保護案例，不能判定完整達標。測試 `:225`、`:232`、`:260`、`:277`。 |
| v4-3 紅燈原因 | 兩案因目標腳本不存在而失敗，與尚未實作相符。`../workflow-records/exp-breaker-spin-hardstop/red-p2.md:28`；另以 `git show` 查核紅燈 commit，確認當時沒有該腳本。 |
| v4-4 規格與核准版本 | `ac_trace.py --verify-chain …/acceptance-approval-v1.md` 實測 exit 0，v1 通過。核准案例見 `../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:24`、`:43`。 |
| v4-5 資料來源宣告 | 保存的兩筆宣告均為 fake，與合成 JSON、隔離目錄及真實子程序呼叫相符，未替換受測腳本。`.scratch/ac-runs/4b689b61/data-sources.jsonl:1`；測試 `:50`、`:110`、`:330`。 |
| v4-6 測試清單 | S02 兩個測試均有登記，名稱與原始碼一致。`docs/acceptance/exp-breaker-spin-hardstop.tests.md:7`；測試 `:109`、`:327`。 |
| v4-7 紅燈後測試修改 | 紅燈 commit 至 HEAD 的測試檔差異檢查 exit 0、無輸出，沒有修改或削弱斷言。 |
| v5-1 全部核准版本 | 紀錄目錄只有 v1；對該版本執行逐版核對 exit 0。 |
| v5-2 非情境區段 | 本輪沒有修改規格；指定基準至 HEAD 的規格差異檢查 exit 0、無輸出。 |
| v5-3 整合驗證指令 | 規劃保留完整 `--run`、`--verify-chain` 與 `tests/run-all.sh`，未使用 `--cases`／`--regression`。`docs/plans/exp-breaker-spin-hardstop-plan.md:6`。本次部分驗收明示不得取代 4.6／4.7（`../workflow-records/exp-breaker-spin-hardstop/acceptance-run-p2.md:3`）。 |
| v5-4 跨階段測試修改 | 本輪未修改 p1 測試；相關差異檢查 exit 0。p2 測試自紅燈後亦無差異。 |
| v5-5 「既有」案例 | 本輪未修改案例行為狀態；S02 兩案均標為新增。`docs/acceptance/exp-breaker-spin-hardstop.md:52`。 |
| v5-6 核准紀錄身分 | `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit 0；歷史只有建立紀錄的 `8eeae48`。前輪已審查該身分（`../workflow-records/exp-breaker-spin-hardstop/review-p1-r3.md:48`），目前沒有後續修改；核准例外表為空（`acceptance-approval-v1.md:11`）。 |

**驗證結果**

本輪實際執行：

- 兩支變更腳本分別執行 `bash -n`：均 exit 0。
- `shellcheck -S warning` 檢查兩支腳本：exit 0。
- 新測試檔 Python AST 解析：exit 0，輸出 `Python AST: OK`。
- 指定 SHA 範圍執行 `git diff --check`：exit 0。
- `hard-stop.sh --help`：exit 0。
- `hard-stop.sh --guard --run-dir /Users/eason/playground/workflow-p2`：exit 0，輸出 `ok=true, stopped=false`。
- `--guard --run-dir /tmp`：依契約回 exit 2，輸出禁止路徑錯誤。
- `--guard` 指向不存在目錄：依契約回 exit 2，輸出目錄無法存取。
- 紅燈 commit 祖先檢查：exit 0；紅燈 commit 的解析後 trailer 包含正確 `Phase` 與 `Refs`。
- `git status --porcelain`：無輸出。差異只有規劃允許的四檔，符合 `docs/plans/exp-breaker-spin-hardstop-plan.md:16`。

保存證據另行核讀，未冒充本輪重跑：

- 原始 JUnit：2 tests、0 failures、0 errors、0 skipped（`.scratch/ac-runs/4b689b61/junit.xml:3`）。
- pre-audit 原始 log：兩案通過、selftest `PASS=236 FAIL=0`、中立性檢查通過（`/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m2-r1-verify.log:3`、`:243`）。
- 交接所述部分驗收與上述保存結果一致，但其完成判定仍須修正前述來源檔缺陷（`../workflow-records/exp-breaker-spin-hardstop/handoff-p2.md:3`、`:11`）。

**未驗證項目與原因**

- 未重跑兩案 unittest、`ac_trace.py --red`／`--run --cases`、selftest、pre-audit：會建立、修改或清除測試檔案，不符合本輪嚴格唯讀限制。測試寫入及清理位置見 `tests/test_exp_breaker_spin_hardstop_p2_bdd.py:30`、`:40`。
- 未動態執行停派寫入、有效停派後切片阻斷，以及同路徑覆寫重現：均涉及檔案寫入；已完成靜態檢查與保存證據核對。
- 未執行完整十案驗收、`tests/run-all.sh`、跨倉 E2E；交接將其列為後續整合工作，本輪不能宣稱已完成整合驗收（`../workflow-records/exp-breaker-spin-hardstop/handoff-p2.md:13`）。
- 未獨立查核使用者核准原話的對話來源；本輪核對的是已追蹤、未修改的核准紀錄及其規格鏈（`acceptance-approval-v1.md:8`）。

**試跑觀察**

初始系統 Git 啟動時嘗試建立 `/tmp/xcrun_db-*` 快取，遭唯讀沙盒拒絕；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀檢查，未要求放寬權限，未修改任何檔案。

審查結論：需修正