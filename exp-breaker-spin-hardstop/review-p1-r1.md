本輪需修正：空轉觸發原因會在後續事件中遺失；實作 commit 另缺少草案要求的 `Phase` trailer。

基準 SHA：ba405e12d10f8acd7b48d9f321f052c8c2160633
受審 SHA：9d8c1eec78ff5d5dfb4a28ccc0ddd100e4e39ea6

本次僅審查 p1 的六個變更檔案，範圍符合 `docs/plans/exp-breaker-spin-hardstop-plan.md:15`。全程未修改檔案，未執行 git 寫入；結束時 `git status --porcelain --untracked-files=all` exit 0、輸出為空。

**問題清單**

1. **[阻塞] 空轉序列超過觸發輪後，輸出不再保留規格要求的空轉原因。**

   唯讀實測連續輸入相同 `diff_fingerprint="EMPTY"`：

   | 事件數 | `should_trip` | `reasons` | 負向約束 |
   |---|---|---|---|
   | 2 | true | `no_progress_rounds:2>=2` | 含 `spin_detection` |
   | 3、4 | true | `circuit_already_open` | 空陣列 |

   `teamwork-workflow/skill/scripts/l0-circuit-breaker.py:437` 在後續事件改用 `circuit_already_open`；`:614` 只回傳最後一次 decision，導致 `:937` 新增的空轉負向約束無法產生。這不符合 `docs/acceptance/exp-breaker-spin-hardstop.md:38` 對空轉案例 `reasons` 的要求。

   現有測試已有四輪空轉資料，但只核對統計數字，未核對其原因與約束，見 `tests/test_exp_breaker_spin_hardstop_p1_bdd.py:379`、`:391`。應保留尚未經成功冷卻探測解除的空轉原因，並補上三輪以上序列的斷言。此項屬第一層「規格未達」。

2. **[阻塞] 實作 commit 缺少必填 `Phase` trailer。**

   本輪執行 `git log -1 --format='%(trailers:key=Phase,valueonly)' HEAD` exit 0、輸出為空；完整訊息只有 `Refs`。紅燈 commit 的相同查詢則有 `exp-breaker-spin-hardstop-p1`，並通過 trailer 檢核。

   草案一般 commit 格式要求 `Phase`，見 `git-branch-workflow/git-branch-workflow-draft.md:478`。交付尚未符合 skill 所要求的 commit 完成條件；不能以紅燈 commit 合規代替實作 commit 的核對。

3. **[建議] 明訂批次指標遇到冷卻恢復時，判定的是最後狀態還是曾經觸發。**

   五輪序列於第三輪觸發、第四輪冷卻恢復、最後維持 closed；若標註 `expected_should_trip=true`，實測召回率與節省率均為 `0.0`。原因是 `teamwork-workflow/skill/scripts/l0-circuit-breaker.py:747` 先依最後狀態分類，才使用首次觸發輪次。

   `teamwork-workflow/skill/docs/l0-circuit-breaker-spec.md:40` 寫的是依首次觸發輪次計算；但既有冷卻案例以恢復後不觸發為預期，見 `tests/test_exp_breaker_spin_hardstop_p1_bdd.py:328`。這個反例涉及標註語意，證據不足以直接列為計算缺陷，建議先補清定義與對照案例。

**BDD 第 9 節核對**

下列紀錄檔均位於 `../workflow-records/exp-breaker-spin-hardstop/`。

| 項目 | 核對結果與證據 |
|---|---|
| 既有 1：實際使用情境 | 同錯震盪、重複 diff、單輪驗證與冷卻恢復均有對照，符合 p1 範圍。`docs/acceptance/exp-breaker-spin-hardstop.md:38`；`tests/test_exp_breaker_spin_hardstop_p1_bdd.py:176`。 |
| 既有 2：關鍵斷言 | 已核對 AST、狀態、原因、非法門檻及真實 CLI 斷言；仍缺問題 1 的後續事件斷言。`tests/test_exp_breaker_spin_hardstop_p1_bdd.py:144`、`:197`、`:450`、`:563`。 |
| 既有 3：紅燈原因 | 缺少 `spin_detection`、未拒絕非法門檻，均對應尚未實作的目標行為。`../workflow-records/exp-breaker-spin-hardstop/red-p1.md:28`；另已讀取 `.scratch/ac-runs/522097c5/junit.xml` 核對失敗內容。 |
| 既有 4：規格與核准一致 | 規格自基準至 HEAD 無差異；核准版本與報告均為 v1。`git diff --exit-code ba405e1 HEAD -- docs/acceptance/exp-breaker-spin-hardstop.md` exit 0；`../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:4`。 |
| 既有 5：資料來源一致 | 兩筆資料宣告均為 fake，符合記憶體事件與隔離 CLI 資料，未以 mock 代替受測邏輯。`.scratch/ac-runs/887edadb/data-sources.jsonl:1`；`tests/test_exp_breaker_spin_hardstop_p1_bdd.py:136`、`:425`。 |
| 既有 6：測試清單 | p1 兩個方法均已登記，未發現不相干登記。`docs/acceptance/exp-breaker-spin-hardstop.tests.md:5`。完整規格其餘八案屬後續階段。 |
| 既有 7：紅燈後修改 | 測試與清單均無差異，沒有削弱既有斷言。`git diff --exit-code 9b5ed1f HEAD -- tests/test_exp_breaker_spin_hardstop_p1_bdd.py docs/acceptance/exp-breaker-spin-hardstop.tests.md` exit 0。 |
| 新增 1：完整版本鏈 | 目錄只有 v1 核准紀錄；本輪 `ac_trace.py --verify-chain …/acceptance-approval-v1.md` exit 0、結論通過。 |
| 新增 2：非情境區段 | 開頭、展開檢查清單與例外區段未新增隱藏判定規則；與案例內容相符。`docs/acceptance/exp-breaker-spin-hardstop.md:3`、`:10`、`:19`。 |
| 新增 3：整合驗證指令 | 規劃使用完整 `--run` 與逐版核對，沒有 `--cases`、`--regression` 或改寫結束碼。`docs/plans/exp-breaker-spin-hardstop-plan.md:6`。尚未執行整合驗證。 |
| 新增 4：跨階段測試修改 | 本輪尚無跨階段合併；紅燈至 HEAD 的測試差異為空，前述 `git diff --exit-code` exit 0。 |
| 新增 5：「既有」案例 | 本階段兩案均標新增並具紅燈；S05_2 標既有，未於本輪修改。`docs/acceptance/exp-breaker-spin-hardstop.md:38`、`:95`。 |
| 新增 6：核准紀錄身分與例外 | v1 已追蹤、與紀錄分支 HEAD 相同；檔案歷史僅一筆建立 commit。對該檔執行 `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit 0；無較早版本或延後驗證例外。`../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:11`。 |

**本輪驗證結果**

| 測試／檢查 | 實測結果 |
|---|---|
| `git diff --check ba405e1 HEAD` | exit 0 |
| 紅燈 commit 祖先關係、base tag | 核對通過；base tag 指向基準版本 |
| `verify-trailers.sh --red-commit 9b5ed1f --phase exp-breaker-spin-hardstop-p1 …` | exit 0 |
| `ac_trace.py --verify-chain …/acceptance-approval-v1.md` | exit 0 |
| `python3 -m unittest tests.breaker.test_breaker.TestArchitectureAndSpec -v` | exit 0，2 tests 通過 |
| `bash workflow-qa/check-agent-neutrality.sh --ci` | exit 0，12 targets |
| `bash workflow-qa/doc-size-gate.sh --ci` | exit 0，9 個受控文件通過 |
| 唯讀領域函式查驗 | 七組既有事件 fixture、12 組非法門檻、13 碼與新鍵對映均通過；既有批次 fixture 得召回率 `1.0`、節省率 `0.375` |
| 空轉延長反例 | 重現問題 1；查驗程序 exit 0，輸出如上表 |
| 既有驗收產物 | `.scratch/ac-runs/887edadb/junit.xml:3` 記錄 2 tests、0 failures、0 errors、0 skipped；屬既有執行證據 |
| `ac_trace.py --coverage-only …` | exit 1，只列後續階段八案未登記；依 `docs/plans/exp-breaker-spin-hardstop-plan.md:16` 的分工，不列為 p1 驗收失敗 |

**未驗證項目與原因**

- 未重跑 BDD 全測試與 `ac_trace.py --red／--run`：會建立驗收目錄、寫入資料與 JUnit；BDD 測試亦會建立及刪除檔案，見 `tests/test_exp_breaker_spin_hardstop_p1_bdd.py:74`、`:84`、`:401`。
- 未重跑 `tests/breaker/run.sh`、`tests/telemetry/run.sh`、跨倉遙測 E2E 與 `tests/run-all.sh`：包含檔案寫入或清理，超出嚴格唯讀範圍。交接所載通過結果不能算成本輪實測，見 `../workflow-records/exp-breaker-spin-hardstop/handoff-p1.md:31`。
- 未執行 4.6／4.7；現有部分驗收明確不能代替整合驗收，見 `../workflow-records/exp-breaker-spin-hardstop/acceptance-run-p1.md:3`。

試跑觀察：系統 git 包裝入口曾嘗試建立 `/tmp/xcrun_db-*` 快取，被沙箱拒絕；改用 Xcode 內的 git 執行檔後，唯讀核對正常且無該警告。未申請寫入權限。

審查結論：需修正