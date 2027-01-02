本輪需修正：主入口的兩個指定案例有完整紅綠燈證據，但新的預設檢查使舊 Codex wrapper 無法執行任何實戰 3C 確認輪；既有成功測試改呼叫主入口，未保留這條路徑的驗證。

基準 SHA：1e8e7120c7efd695c5ad71f886da3c58a529f7f0
受審 SHA：45388d8b008e17dd2fe1034f594b7c90bc9b9200

以下相對路徑以 `/Users/eason/playground/workflow-p3` 為起點；紀錄目錄為 `../workflow-records/exp-breaker-spin-hardstop/`。

**問題清單**

1. **[阻塞] 舊 Codex wrapper 的實戰 3C 路徑失去可用性，原成功測試也已移離該入口。**

   `invoke-auditor.sh` 現在於實戰確認輪預設執行資格檢查，要求授權、審查包及前輪報告；但 `invoke-codex-auditor.sh` 不接受或轉送這些參數，也不接受 `--no-enforce-3c-gate`。因此使用者即使具備全部資格，也無法經 wrapper 提供必要證據。文件仍稱它是「向後相容 wrapper」。

   證據：`teamwork-workflow/skill/scripts/invoke-auditor.sh:450`、`:638`；`teamwork-workflow/skill/scripts/invoke-codex-auditor.sh:52`、`:115`、`:167`；`teamwork-workflow/skill/references/runtime-adapters.md:53`。

   本輪以有效 `HEAD~1..HEAD` 範圍實測 wrapper，exit **1**，輸出三項失敗：`review_pack_clean`、`prev_audit_no_tier1_blocker`、`user_authorized`。分別傳入 `--user-authorized`、`--no-enforce-3c-gate`，也都 exit **1**，輸出 `Unknown option`。

   原 selftest 的 wrapper 成功案例改成直接呼叫 `invoke-auditor.sh --agent codex`，故套件通過不能證明 wrapper 相容性。證據：`teamwork-workflow/tests/selftest.sh:1289`、`:1290`、`:1297`。

   此項屬第一層的功能退化及既有測試覆蓋流失。修正應保留 wrapper 的成功路徑驗證，並讓必要參數能到達主入口；wrapper 不在目前允許修改清單內，須由整合者先調整修正範圍。允許清單見 `docs/plans/exp-breaker-spin-hardstop-plan.md:17`。

**BDD 第 9 節完整對照**

| 項目 | 審查結果與證據 |
|---|---|
| v4-1 實際使用情境 | 兩案涵蓋實戰資格不足、資格齊全、明確退出、dry-run 與互斥旗標；符合規格。`docs/acceptance/exp-breaker-spin-hardstop.md:66`、`:67`。另有上述 wrapper 缺陷。 |
| v4-2 關鍵斷言 | 實際檢查退出碼、下游呼叫次數、輸出不存在及成功提示詞；未以 mock 取代資格檢查。`tests/test_exp_breaker_spin_hardstop_p3_bdd.py:354`、`:368`、`:382`、`:400`、`:418`、`:483`、`:500`、`:514`、`:539`。 |
| v4-3 紅燈原因 | S03_1 因未授權仍成功派發而失敗；S03_2 因新旗標尚不存在而失敗，均對應未實作行為。`.scratch/ac-runs/1bc8c926/junit.xml:12`、`:19`、`:25`。 |
| v4-4 規格與核准一致 | `ac_trace.py --verify-chain` exit **0**；規格 commit 為 HEAD 祖先，且本輪規格無變更。核准資料：`../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:3`。 |
| v4-5 資料來源 | 兩案宣告 fake，與合成 Git repo、產物及計數 mock CLI 相符。`.scratch/ac-runs/ec56b7ee/data-sources.jsonl:1`、`:2`；`tests/test_exp_breaker_spin_hardstop_p3_bdd.py:104`、`:166`。 |
| v4-6 測試清單 | S03 兩案識別與原始碼一致，沒有本階段漏登記。`docs/acceptance/exp-breaker-spin-hardstop.tests.md:9`、`:10`。全規格尚缺 M4 四案，詳見下文。 |
| v4-7 紅燈後測試修改 | `git diff --exit-code bede38c HEAD -- tests/test_exp_breaker_spin_hardstop_p3_bdd.py` exit **0**、無差異；但既有 shell 測試移除 wrapper 成功路徑，列為上述阻塞。 |
| v5-1 全部核准版本 | 紀錄目錄只有 v1；對該完整版本集合執行 `--verify-chain`，exit **0**。 |
| v5-2 非情境區段 | 本輪規格沒有變更，未透過非情境區段新增判定規則。`git diff --exit-code 1e8e712 HEAD -- docs/acceptance/exp-breaker-spin-hardstop.md` 無差異。 |
| v5-3 整合驗證指令 | 規劃包含逐版核對及完整 `--run`，未使用 `--cases`、`--regression` 或改寫退出碼；尚未執行後續整合驗證。`docs/plans/exp-breaker-spin-hardstop-plan.md:6`、`:7`、`:8`。 |
| v5-4 跨階段測試修改 | p1、p2 各自 Reviewed-SHA 至 HEAD 的測試差異檢查均 exit **0**、無差異；p3 紅燈後也無差異。既有 selftest 的覆蓋流失另列阻塞。 |
| v5-5 「既有」分類 | S03 兩案仍為新增；本輪沒有修改既有案例的行為或分類。`docs/acceptance/exp-breaker-spin-hardstop.md:66`、`:67`；規格差異檢查無輸出。 |
| v5-6 核准紀錄身分 | 在紀錄 worktree 執行 `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit **0**；`git log -- …/acceptance-approval-v1.md` 只有初次建立 commit `8eeae48`。核准紀錄沒有延後驗證例外：`../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:11`。 |

**驗證結果**

本輪實際執行：

- 三個變更 shell 檔各自 `bash -n`，以及 `shellcheck -S warning`：均 exit **0**。
- `workflow-qa/doc-size-gate.sh --ci`：exit **0**。
- `workflow-qa/check-agent-neutrality.sh --ci`：exit **0**，檢查 12 個目標、1 個檔案例外。
- 紅燈 commit 祖先檢查、規格 commit 祖先檢查及紅燈 `Phase` trailer 檢查：均 exit **0**。
- `git diff --check 1e8e712 HEAD`：exit **0**。
- 變更清單只有核准的五個檔案；既有 WFL0、TWS2 測試及 `l0-state-gate.py` 無差異。範圍依據：`docs/plans/exp-breaker-spin-hardstop-plan.md:17`。
- 全規格 `ac_trace.py --coverage-only`：exit **1**，僅回報 S04_1、S04_2、S05_1、S05_2 尚未登記測試。這四案明列於 p4，故本結果表示完整規格尚未交付，不另算 M3 缺陷。依據：`docs/plans/exp-breaker-spin-hardstop-plan.md:18`。
- wrapper 反例：如問題清單所述，確認有可用性退化。

另已讀取保存產物，未冒稱本輪重跑：

- p3 綠燈 JUnit：2 tests、0 failures、0 errors、0 skipped。`.scratch/ac-runs/ec56b7ee/junit.xml:3`。
- 部分驗收報告：指定兩案通過，測試指令 exit **0**；報告明確標示不能作為 4.6／4.7 完整驗收。`../workflow-records/exp-breaker-spin-hardstop/acceptance-run-p3.md:3`、`:9`、`:14`。
- pre-audit 原始 log：p3 2 tests、既有回歸 22 tests 通過；shell 套件為 252 passed、selftest 為 PASS=238 FAIL=0。證據：`/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m3-r1-verify.log.28NmGP:3`、`:8`、`:263`、`:503`。

**未驗證項目與原因**

- 未重跑 p3 unittest、WFL0／TWS2 回歸、`test-entries.sh`、`selftest.sh`、`pre-audit.sh` 或 `ac_trace.py --red／--run`：這些指令會建立、修改或刪除測試產物；p3 fixture 還會執行 Git 寫入，違反本輪嚴格唯讀限制。證據：`tests/test_exp_breaker_spin_hardstop_p3_bdd.py:32`、`:42`、`:104`。
- 未執行完整 10 案例驗收、30 組以上動態重播、跨倉 E2E 及新硬停派入口的端到端驗收；它們留待 M4。`../workflow-records/exp-breaker-spin-hardstop/handoff-p3.md:14`；`docs/plans/exp-breaker-spin-hardstop-plan.md:18`。
- 未 fetch 或確認遠端伺服器目前狀態；本機階段分支與 remote-tracking ref 相同，只能證明本機引用一致。

**試跑觀察**

Git 唯讀查詢出現 Xcode `/tmp/xcrun_db-*` 快取建立遭拒訊息，但相關查詢仍正常輸出並回 exit **0**；未提升權限。審查結束的 `git status --porcelain=v1` exit **0**、沒有變更輸出。既有 stash 僅列出確認，未套用或修改。

審查結論：需修正