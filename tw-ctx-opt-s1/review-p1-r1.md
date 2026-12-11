本輪需修正：發現 3 項阻塞，涉及驗收條件遺失、空白允許清單放行，以及驗收後未重新檢查工作樹。既存的 13/13 通過報告不足以排除這些問題。

**1. 審查版本與範圍**

- 基準 SHA：`a4a1beb9c62a488d22307f713e17adc27f43a0c5`
- 受審 SHA：`807e5d85504c88314076a63f983876cd84b91c94`
- 工作目錄：`/Users/eason/playground/workflow-p1`
- 交接紀錄：[handoff-p1.md](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/handoff-p1.md:1)
- 已載入 git-branch-workflow、bdd-acceptance，依指定草案 §4.4 審查；本輪不是 3C。

實測 `git rev-parse HEAD` 與受審 SHA 相同；基準及紅燈 SHA 均為受審 SHA 的祖先。`git diff --numstat` 的 11 個異動檔符合規劃書範圍。審查結束時 `git --no-optional-locks status --porcelain` 輸出為空。

**2. 問題清單**

**[阻塞] B1：切片會遺失所選 AC 的巢狀驗收條件**

位置：[slice-milestone.sh:303](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/slice-milestone.sh:303)，尤其第 307–315 行。

每一個條列項目都會重新判斷是否包含 AC ID。因此，所選 AC 下方沒有重複 ID 的巢狀條列會把 `keep_item` 清為 0，驗收細節隨即消失。

本輪取出原封不動的第 253–321 行 AWK，透過 stdin 輸入：

```markdown
## 可驗證驗收標準
- [ ] AC-2: Transfer validation
  - Reject negative amounts
  - Reject unauthorized users
- [ ] AC-3: unrelated
```

實測結果：

```text
exit 0
## 可驗證驗收標準
- [ ] AC-2: Transfer validation
required_nested_rules_retained= False
```

這會讓依切片工作的 Builder 收不到完整驗收條件；SOP 正要求 Builder 依切片實作（`teamwork-workflow/skill/SKILL.md:79–80`）。既有測試只有單行 AC，沒有涵蓋此情況（`tests/test_tw_ctx_opt_s1_bdd.py:235–239`）。

判定依據：第一層「規格未達」。應保留所選 AC 的完整子內容，加入有巢狀條列的回歸案例。

**[阻塞] B2：「允許修改檔案：無」會放行任意追蹤檔變更**

位置：[pre-audit.sh:337](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:337)、[pre-audit.sh:409](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:409)。

解析器把 `無`、`none` 等值移除；空清單接著令 `HAS_ALLOW=0`，而追蹤檔的範圍檢查只在 `HAS_ALLOW=1` 時執行。結果是「不允許修改任何檔案」被解讀為「不限制追蹤檔」。

本輪直接執行原始解析器及原始追蹤檔檢查迴圈，未建立檔案：

```text
輸入：- **允許修改檔案**：無
解析結果：patterns= ''
輸入變更檔：src/forbidden-by-empty-allowlist.sh
結果：exit 0 HAS_ALLOW=0 HARD_BLOCK=0
```

判定依據：第一層「規格未達」，違反 `TWS1_S02_2` 的範圍外追蹤檔阻斷要求（`docs/acceptance/tw-ctx-opt-s1.md:54`）。應區分「明確不允許任何檔案」「缺少欄位」與「明確允許全部」，不能共同回退成不限範圍。

**[阻塞] B3：驗收指令執行後沒有重新檢查，可能以過期狀態放行**

位置：[pre-audit.sh:387](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:387)、[pre-audit.sh:441](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:441)、[pre-audit.sh:605](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:605)。

程式順序為：

1. 第 389–435 行收集 diff／未追蹤檔並完成邊界判定。
2. 第 447 行在受檢工作目錄執行任意 `--verify-cmd`。
3. 後續沒有重新收集變更，直接依原本的 `HARD_BLOCK` 回傳結果。

因此，驗收指令若產生範圍外檔案或修改禁止檔後回傳 0，程式仍可回傳 0，審查包也不會記載該項變更。此外，輸出及 log 路徑沒有排除受檢 repo；第 442、448、599–602 行可能直接寫入受檢工作樹。

這與規格的「全程不改動受檢工作樹」及越界阻斷承諾不符（`docs/acceptance/tw-ctx-opt-s1.md:48、54、56`）。目前唯讀測試使用 `echo verify-ok`，沒有驗證會改動狀態的驗收指令（`tests/test_tw_ctx_opt_s1_bdd.py:774–813`）。

判定依據：第一層「規格未達」。至少須在驗收後重新檢查邊界，並拒絕輸出／log 污染受檢 repo；若維持全程不改動的承諾，驗收本身也須有相應隔離。此項為程式路徑舉證，未執行會寫檔的端到端重現。

**[建議] S1：首輪 SOP 不應無條件傳入前輪報告**

`teamwork-workflow/skill/SKILL.md:105` 無條件列出 `--prev-audit ...r<R-1>.md`；首輪通常沒有 `r0`。`invoke-auditor.sh:257–259` 會直接拒絕。

本輪以 `--round 1 --prev-audit .../audit-m1-r0.md --dry-run` 實測得到：

```text
Error: prev-audit file not found: .../audit-m1-r0.md
```

應註明僅有前輪報告時才帶入。此問題會明確報錯，未符合第二層重大三條件，歸建議。

**[建議] S2：SOP 應說明如何選擇 `--base-ref`**

`pre-audit.sh:252–253` 預設比較 `HEAD`，但 SOP 範例沒有指定基準（`SKILL.md:83–86`）。Builder 已提交的修改將不在預設 diff 內。

本輪同一工作樹實測：

- `git diff --name-only HEAD`：空輸出。
- `git diff --name-only a4a1beb…`：列出本輪全部 11 個檔案。

建議要求呼叫方保存里程碑起點並傳入基準，避免把工作樹檢查誤認為完整階段差異檢查。

**3. BDD 既有七項與新增六項核對**

以下「通過」限於列出的檢查範圍，不代表完整功能驗收。

| 既有七項 | 核對結果與證據 |
|---|---|
| 1. 案例對應實際情境 | 規格涵蓋切片、邊界、驗收失敗、附檔與 SOP；但缺 B1–B3 的情境。見規格第 38–86 行及上述發現。 |
| 2. 關鍵斷言檢查預期結果 | 有內容、排除內容、退出碼、log、prompt 斷言；仍不足以排除 B1–B3。見測試第 283–311、519–537、716–740、926–943、797–813 行。 |
| 3. 紅燈原因正確 | 保存報告顯示新腳本不存在、新旗標不支援及 SOP 未更新；符合當時尚未實作的原因。見 `red-p1.md:28–39`，並核對紅燈 commit。未重跑歷史紅燈。 |
| 4. 規格與核准一致 | 本輪 `--verify-chain`、`--coverage-only` 均通過；規格雜湊為 `aa06c6abba2a0d38699f2751e21401c76a9b544d`。 |
| 5. 資料宣告符合程式 | 保存的 13 筆皆為 fake，與 fixture、隔離 repo、mock CLI 寫法相符。見 `.scratch/ac-runs/d440cfb2/data-sources.jsonl:1–13`、測試第 87–201 行。mock 通過僅證明 prompt 組裝。 |
| 6. 測試清單完整 | 本輪 coverage 核對通過：13 案、13 列；另以 AST／JUnit 名稱比對，結果 `True`。 |
| 7. 紅燈後修改未削弱斷言 | `git diff --exit-code 7101f12… 807e5d8… -- tests/test_tw_ctx_opt_s1_bdd.py` 為 0、無輸出，測試檔未變。 |

| 新增六項 | 核對結果與證據 |
|---|---|
| 1. 全版本逐版核對 | 目錄僅有 v1；本輪以該檔執行 `--verify-chain`，通過。 |
| 2. 非情境區段未偷改判定 | 基準至受審 SHA 沒有修改規格；初版區段與案例一併列入核准紀錄（`acceptance-approval-v1.md:8–9`）。 |
| 3. 4.6／4.7 指令合法 | 規劃書第 7–11 行要求完整 `--run`、逐版核對並禁止 `--cases`／`--regression`。本階段尚未執行 4.6／4.7，不能確認未來執行結果。 |
| 4. 跨階段測試修改未削弱 | 本次是 p1 首輪，沒有先前 Reviewed-SHA；紅燈至受審 SHA 的測試差異為空。 |
| 5. 「既有」案例行為未變 | 僅 `TWS1_S04_2` 標為既有，呼叫原有品質門檻與測試；原有測試檔未修改。見規格第 86 行、測試第 1375–1409 行及 diff 清單。 |
| 6. 核准輸入為紀錄分支版本 | `git ls-files --error-unmatch` 通過；`git diff HEAD -- acceptance-approval-v1.md` 無輸出；歷史只有建立紀錄的 `63b8ae4`。本輪為首次審查，無較早已審版本；核准例外為空。 |

**4. 驗證結果與假綠三問**

本輪實際執行：

| 檢查 | 結果 |
|---|---|
| `/bin/bash --version` | Bash `3.2.57` |
| 46 個 `.sh` 的 `/bin/bash -n` | 全部通過 |
| 6 個新增／異動 Shell 檔的 `shellcheck -S warning` | exit 0，無輸出 |
| `workflow-qa/doc-size-gate.sh --ci` | exit 0 |
| `workflow-qa/check-agent-neutrality.sh --ci` | exit 0，10 targets checked |
| BDD `TWS1_S03_4`、`TWS1_S04_1` | `Ran 2 tests … OK` |
| 核准鏈、coverage-only | 均通過；coverage-only 非驗收 |
| `git diff --check` | exit 0 |
| 原始解析器唯讀反例 | 重現 B1、B2 |
| 既存 JUnit 解析 | 紅燈 13 tests／12 failures；綠燈 13 tests／0 failures；均無 error／skip |

唯讀及安全邊界方面，Auditor／Planner 仍透過原有 dispatcher；唯讀參數驗證位於 `lib/wf-dispatch.sh:925–927`。新增內嵌使用固定格式 `printf` 與 `cat`，沒有把附檔內容當成 Shell 程式執行（`invoke-auditor.sh:437–452`、`invoke-planner.sh:308–323`）。實際 CLI 沙盒未重跑。

假綠三問：

- **變異是否生效**：本輪沒有修改檔案做變異測試；B1、B2 使用原始程式區段及反例輸入，已確認解析／判定結果錯誤。
- **測試總數是否吻合**：吻合。原始碼 13 個測試方法、manifest 13 列、綠燈 JUnit 13 筆，名稱一致。
- **是否到達目標狀態**：現有切片測試只有單行 AC；唯讀測試的驗收指令只有 `echo`，沒有到達 B1、B3 所需狀態。因此 13/13 不能排除這些缺陷。

**5. 未驗證項目與試跑觀察**

- 未重跑完整 `ac_trace.py --run`、`tests/run-all.sh`、其餘 BDD、Teamwork test-entries／selftest：這些會建立檔案、mock CLI 或執行 git 寫入，與本輪嚴格唯讀限制衝突。相關副作用可見 `tests/test_tw_ctx_opt_s1_bdd.py:87–109、225`、`teamwork-workflow/tests/test-entries.sh:22`。
- 未執行 B3 的寫檔反例，也未重新呼叫真實 Planner／Auditor。
- 交接所述「267 + 27」全套結果仍屬交接宣告；本輪沒有將它列為獨立重驗通過。
- 目前可使用 ShellCheck，本輪已補做異動 Shell 檔檢查；交接第 17 行「本機未安裝」不代表目前環境。
- 系統 `git` 啟動器起初出現 xcrun 暫存快取遭沙盒拒絕的訊息；改用 CommandLineTools 的 git 執行檔完成唯讀檢查，未提升權限。
- 未修改任何檔案、未執行 git 寫入；完整審查紀錄以本回覆交付。

審查結論：需修正

