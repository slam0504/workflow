本輪未發現阻塞；前輪來源檔覆寫問題已修復，新增測試沒有削弱原有斷言。本次為第 2 輪完整審查，涵蓋指定基準至受審提交的四檔變更。

基準 SHA：dbf53f21d9a694b782d404dec0e22004b5baa60c
受審 SHA：9e84e82bad833a7d26cf30defb35808440c684a1

以下相對路徑均以 `/Users/eason/playground/workflow-p2` 為起點；紀錄檔位於 `../workflow-records/exp-breaker-spin-hardstop/`。

**問題清單與前輪修復核驗**

前輪唯一阻塞已解除：

- `hard-stop.sh` 讀取來源時保存裝置及 inode，隨後以目錄身分及保留檔名拒絕同路徑、大小寫別名與暫存檔名，再比對既有輸出 inode 以拒絕 hardlink。檢查位於 `should_trip=false` 分支及寫入之前，失敗均回 exit 2。證據：`teamwork-workflow/skill/scripts/hard-stop.sh:449`、`:515`、`:523`、`:535`、`:537`、`:574`。
- 新增測試涵蓋同路徑、`HARD-STOP.JSON`、hardlink，以及未觸發斷路器的同路徑與 hardlink；斷言包含 exit 2、原檔位元組及 SHA-256 不變、沒有暫存殘留。證據：`tests/test_exp_breaker_spin_hardstop_p2_bdd.py:522`、`:554`、`:559`、`:587`、`:602`。
- 實測紅燈 commit 至受審版本的測試差異為 **91 additions、0 deletions**；AST 統計斷言呼叫由 **61 增至 69**。原有斷言未刪改。命令：`git diff --numstat 9b9730b8a9fa463c30f4f8e213e6a02c2193c43a HEAD -- tests/test_exp_breaker_spin_hardstop_p2_bdd.py`，exit 0。

1. **[建議] 讓大小寫別名測試在不同檔案系統上都能證明目標檢查有執行到。**  
   測試只建立小寫檔案，隨後傳入大寫路徑；在區分大小寫的檔案系統上，大寫路徑不存在也會回 exit 2，可能使該子案例失去辨識力。建議先確認兩個名稱指向同一檔案，或另建立大寫來源案例。證據：`tests/test_exp_breaker_spin_hardstop_p2_bdd.py:539`、`:547`、`:554`。本機以既有測試檔的大寫名稱查證，結果為 `exists=True, same inode=True`；因此此建議不否定本次 macOS 保存結果，也不阻擋本輪通過。

**BDD 第 9 節完整對照**

| 項目 | 判定與證據 |
|---|---|
| v4-1 實際使用情境 | 涵蓋未觸發、觸發、明確原因停派、後續切片阻斷及非法輸入。規格 `docs/acceptance/exp-breaker-spin-hardstop.md:44`；測試 `tests/test_exp_breaker_spin_hardstop_p2_bdd.py:156`、`:243`、`:360`。 |
| v4-2 關鍵斷言 | 實際檢查退出碼、schema、來源雜湊及未產生切片；本輪補上來源與輸出重疊案例。測試 `tests/test_exp_breaker_spin_hardstop_p2_bdd.py:225`、`:232`、`:260`、`:554`、`:602`。 |
| v4-3 紅燈原因 | 保存結果為兩案因缺少目標腳本而失敗；實測紅燈 commit 的 `git ls-tree … -- teamwork-workflow/skill/scripts/hard-stop.sh` exit 0、無輸出，與尚未實作相符。`../workflow-records/exp-breaker-spin-hardstop/red-p2.md:28`。 |
| v4-4 規格與核准版本 | 本次 `ac_trace.py --verify-chain` exit 0，v1 通過；指定提交範圍內規格無變更。核准案例見 `../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:24`、`:43`。 |
| v4-5 資料來源宣告 | 兩案宣告 fake，與合成 JSON、隔離目錄及真實子程序呼叫一致，未以 mock 取代受測腳本。`.scratch/ac-runs/63443455/data-sources.jsonl:1`、`:2`；測試 `tests/test_exp_breaker_spin_hardstop_p2_bdd.py:50`、`:110`、`:330`。 |
| v4-6 測試清單 | S02 兩案皆登記，識別與原始碼相符。`docs/acceptance/exp-breaker-spin-hardstop.tests.md:7`、`:8`；測試 `tests/test_exp_breaker_spin_hardstop_p2_bdd.py:109`、`:327`。 |
| v4-7 紅燈後測試修改 | 實測純新增 `+91/-0`；新增的是拒絕覆寫及來源不變斷言，沒有削弱既有檢查。上述 `git diff --numstat` exit 0。 |
| v5-1 全部核准版本 | 紀錄目錄搜尋只有 v1；已對該完整版本集合執行逐版核對，exit 0。 |
| v5-2 非情境區段 | 本輪規格無差異，沒有新增影響案例判定的區段規則。`git diff --exit-code <基準> HEAD -- docs/acceptance/exp-breaker-spin-hardstop.md` exit 0、無輸出。 |
| v5-3 整合驗證指令 | 保留完整 `--run`、逐版核對與 `tests/run-all.sh`，未使用部分驗收旗標或改寫退出碼。`docs/plans/exp-breaker-spin-hardstop-plan.md:6`；部分報告明示不能代替整合驗收，`../workflow-records/exp-breaker-spin-hardstop/acceptance-run-p2.md:3`。 |
| v5-4 跨階段測試修改 | 基準至受審版本的 p1 測試差異檢查 exit 0、無輸出；p2 原有斷言全部保留。 |
| v5-5 「既有」案例 | S02 兩案維持「新增」，規格未變，沒有以重新分類規避紅燈。`docs/acceptance/exp-breaker-spin-hardstop.md:52`、`:53`。 |
| v5-6 核准紀錄身分 | 在紀錄 worktree 執行 `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit 0；歷史只有建立紀錄的 `8eeae48`，與已審查版本一致。前次身分查核見 `../workflow-records/exp-breaker-spin-hardstop/review-p1-r3.md:48`；例外表為空，`acceptance-approval-v1.md:11`。 |

**驗證結果**

本次實際執行：

| 檢查 | 結果 |
|---|---|
| HEAD、變更範圍、工作樹狀態 | HEAD 符合受審版本；只有規劃允許的四檔；開始及結束時 status 均為空。命令均 exit 0。允許範圍：`docs/plans/exp-breaker-spin-hardstop-plan.md:16`。 |
| `git diff --check <基準> <受審>` | exit 0。 |
| 兩支變更腳本的 `bash -n` | 均 exit 0。 |
| `shellcheck -S warning`，兩支變更腳本 | exit 0。 |
| 測試檔及內嵌 Python AST 解析 | exit 0，`Python test + embedded script AST: OK`。 |
| `ac_trace.py --verify-chain …/acceptance-approval-v1.md` | exit 0，v1 通過。 |
| `bash workflow-qa/doc-size-gate.sh --ci` | exit 0，全部受控文件符合大小上限。 |
| `bash workflow-qa/check-agent-neutrality.sh --ci` | exit 0，12 targets checked、1 exempted。 |
| `hard-stop.sh --help` | exit 0。 |
| `hard-stop.sh --guard --run-dir /Users/eason/playground/workflow-p2` | exit 0，`ok=true, stopped=false`。 |
| `--guard --run-dir /tmp`／不存在目錄 | 均依契約回 exit 2，分別回報禁止路徑／目錄無法存取。 |
| 紅燈祖先與階段 trailer | 祖先檢查 exit 0；三筆階段 commit 均含對應 `Refs`、`Phase`。 |

保存證據已另行讀取，**不是本次重跑**：

- JUnit：**2 tests、0 failures、0 errors、0 skipped**。`.scratch/ac-runs/63443455/junit.xml:3`。
- 部分驗收報告綁定本次受審版本，測試指令 exit 0，兩案通過。`../workflow-records/exp-breaker-spin-hardstop/acceptance-run-p2.md:9`、`:14`、`:15`。
- pre-audit 原始 log：兩案通過、selftest **PASS=236 FAIL=0**、中立性檢查通過。`/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m2-r2-verify.log.zGss9i:3`、`:243`、`:244`。
- 審查包的四檔差異與本次 Git 查核一致；交接的修復及部分驗收敘述與上述證據一致。`/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/review-pack-m2.md:18`、`:28`；`../workflow-records/exp-breaker-spin-hardstop/handoff-p2.md:7`。

**未驗證項目與原因**

- 未重跑 unittest、`ac_trace.py --red`／`--run --cases`、selftest、pre-audit 或 `tests/scan-quiet.sh`：會建立、修改或清除檔案，不符合嚴格唯讀限制。寫入與清理位置見 `tests/test_exp_breaker_spin_hardstop_p2_bdd.py:30`、`:40`；`tests/scan-quiet.sh` 使用 `mktemp`。
- 未動態重現停派寫入、同路徑／hardlink 拒絕及有效停派後切片阻斷；本輪採程式碼查核與保存結果核對。切片檢查位於暫存檔建立之前，見 `teamwork-workflow/skill/scripts/slice-milestone.sh:213`、`:257`。
- 未執行完整十案驗收、`tests/run-all.sh` 或跨倉 E2E；完整整合驗證仍須由整合者執行，本輪通過不代表完成 4.6／4.7。`docs/plans/exp-breaker-spin-hardstop-plan.md:6`；`../workflow-records/exp-breaker-spin-hardstop/handoff-p2.md:13`。
- 未獨立取得使用者核准原話的對話來源；已查核的是受追蹤、未變更的核准紀錄與規格鏈。`../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:8`。

**試跑觀察**

系統 Git／Python 啟動及 login shell 曾嘗試建立系統暫存快取，均遭唯讀沙盒拒絕。後續使用 Command Line Tools Git 與非 login shell 完成相關檢查；未放寬權限、未修改檔案、未執行 Git 寫入。結束時 `git status --porcelain --untracked-files=all` exit 0、無輸出。

審查結論：通過