本輪需修正：B1、B2、S1、S2 已有對應修正；B3 仍未完整解決。紅燈後的測試修改沒有削弱既有斷言，保存的 13/13 驗收結果亦與 JUnit 相符，但不足以證明「全程不改動受檢工作樹」。

**1. 審查版本與範圍**

- 基準 SHA：`a4a1beb9c62a488d22307f713e17adc27f43a0c5`
- 受審 SHA：`6c206f0eb1d7a22e848fbc9ad91178decf3656e2`
- 工作目錄：`/Users/eason/playground/workflow-p1`
- 已載入 `git-branch-workflow`、`bdd-acceptance`，依指定草案 §4.4 審查。本輪為 r2，非 3C。
- 已讀交接紀錄、r1 報告、規劃書、核准紀錄、紅燈與兩版驗收報告，並核對基準至受審 SHA 的變更及 `807e5d8..6c206f0` 修正。

實測 `HEAD` 與本機 `origin/feat/tw-ctx-opt-s1-p1-core` 均為受審 SHA；基準與紅燈 SHA 均為其祖先。11 個異動檔符合 [plan.md:21](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/plan.md:21) 的允許範圍。審查前後 `git --no-optional-locks status --porcelain --untracked-files=all` 均無輸出。

**2. 問題清單與前輪複核**

**[阻塞] B3 尚未完整修復：驗收仍可改動原工作樹，狀態字串比較也可能漏判**

證據：

- 已核准規格要求「全程不改動受檢工作樹」：[tw-ctx-opt-s1.md:48](/Users/eason/playground/workflow-p1/docs/acceptance/tw-ctx-opt-s1.md:48)。
- 驗收仍直接在原工作目錄執行任意指令： [pre-audit.sh:466](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:466)。
- 前後只保存 `git status --porcelain`，再用 `cmp` 判斷是否污染：[pre-audit.sh:461](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:461)、[pre-audit.sh:470](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:470)、[pre-audit.sh:528](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:528)。

這留下兩個直接相關的缺口：

1. 即使最後回傳 exit 2，驗收指令已經改動原工作樹，沒有隔離或防止寫入，仍不符合「全程不改動」。
2. 若允許修改的 `src/app.sh` 執行前已是 ` M src/app.sh`，驗收再次改寫其內容，執行後仍可能是相同狀態字串；邊界檢查亦會允許該路徑，因而可能回傳 exit 0。

新增回歸測試刻意改寫禁止檔案並建立殘留檔，但只斷言 exit 2 與診斷文字，沒有檢查原內容受到保護，也未涵蓋「已修改檔案再次被改寫」：[test_tw_ctx_opt_s1_bdd.py:802](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:802)、[test_tw_ctx_opt_s1_bdd.py:805](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:805)。

判定為第一層「規格未達」，不適用第二層重大三條件。應在驗收執行層保護原工作樹，補上內容層級的回歸檢查；若要改變「全程不改動」的契約，須走規格修訂與核准，不能以事後偵測取代。

以上為程式路徑舉證；本輪沒有執行會寫檔的端到端反例。

| 前輪項目 | 本輪複核 |
|---|---|
| B1：巢狀 AC 遺失 | 原反例已修復。直接抽取現行 AWK、以 stdin 測試，exit 0；保留所選 AC 的巢狀條列與空白後縮排續行，排除其他 AC 子內容。程式見 [slice-milestone.sh:329](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/slice-milestone.sh:329)，新增斷言見 [測試:318](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:318)。 |
| B2：明確「無」卻放行 | 原問題已修復。原始解析器實測：`patterns='' declared=1 explicit_none=1`；後續轉成 `ALLOW_MODE=none`，追蹤與未追蹤變更均阻斷。見 [pre-audit.sh:447](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:447)、[pre-audit.sh:500](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:500)、[pre-audit.sh:514](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:514)。未重跑需寫檔的完整案例。 |
| B3：過期快照及輸出污染 | 已加入輸出／log 路徑拒絕與驗收後重新收集 diff，但仍有上述阻塞。見 [pre-audit.sh:262](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:262)、[pre-audit.sh:473](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:473)。 |
| [建議] S1：首輪傳入不存在的 r0 | 已修正 SOP，限 `R >= 2` 且有前輪報告時使用；三份文件一致。見 [SKILL.md:110](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/SKILL.md:110)、[roles.md:79](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/references/roles.md:79)、[teamwork-spec.md:76](/Users/eason/playground/workflow-p1/teamwork-workflow/teamwork-spec.md:76)。 |
| [建議] S2：缺少基準指引 | 已補 `--base-ref <milestone-base-sha>` 及已提交變更的說明。見 [SKILL.md:86](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/SKILL.md:86)、[roles.md:79](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/references/roles.md:79)、[teamwork-spec.md:70](/Users/eason/playground/workflow-p1/teamwork-workflow/teamwork-spec.md:70)。 |

沒有新增建議項目。

**3. 紅燈後測試修改核對**

已逐段核對 `7101f12..6c206f0 -- tests/test_tw_ctx_opt_s1_bdd.py`，並以 AST（程式語法樹）比較所有 `self.assert*` 呼叫：

```text
assertion AST: red=152 r2=176 removed=0 added=24
git diff --numstat: 156 insertions, 1 deletion
```

唯一刪除行是原 fixture 的 `AC-3` 字串行；新版本保留相同文字，接續新增巢狀資料。其餘新增內容為回歸案例、斷言及案例間清理。沒有刪除、替換或放寬既有斷言。

但「未削弱斷言」不等於涵蓋完整需求；B3 的內容保護仍缺測試。

**4. BDD 既有七項（v4 6.2）**

| 項目 | 核對結果與證據 |
|---|---|
| 1. 對應實際情境 | 切片、前置檢查、附檔組裝及 SOP 對應實際入口；B3 保護要求仍未完整涵蓋。見規格第 38–86 行及上述阻塞。 |
| 2. 關鍵斷言有效 | 具內容包含／排除、退出碼、log、prompt 等斷言；新增污染案例僅檢查事後阻斷，見測試第 805–818 行。 |
| 3. 紅燈原因正確 | 保存 JUnit：13 tests、12 failures、0 errors、0 skipped。報告顯示缺少新腳本、新旗標未支援及 SOP 未更新，符合目標尚未實作；見 `red-p1.md:28–39`。未重跑歷史紅燈。 |
| 4. 規格與核准一致 | 本輪 `--verify-chain`、`--coverage-only` 均通過；規格 blob 為 `aa06c6abba2a0d38699f2751e21401c76a9b544d`，與核准及 r2 報告一致。 |
| 5. 資料宣告符合程式 | r2 保存 13 筆皆為 fake，符合 fixture、隔離 repo 與 mock CLI 寫法。見 `.scratch/ac-runs/17d0eca2/data-sources.jsonl:1–13`、測試第 87–201 行。mock 僅能支持調度／prompt 組裝結論。 |
| 6. 測試清單完整 | coverage-only：13 案、13 列、無發現；AST 測試方法名稱與 r2 JUnit 名稱集合一致。 |
| 7. 紅燈後未削弱斷言 | AST 比較：152 個原斷言全部保留，新增 24 個；詳見上節及實際 diff。 |

**5. BDD 新增六項（v5 6.8）**

| 項目 | 核對結果與證據 |
|---|---|
| 1. 全版本逐版核對 | 目錄僅有 `acceptance-approval-v1.md`；本輪以該檔執行 `--verify-chain` 通過。 |
| 2. 非情境區段未偷改判定 | 基準至受審 SHA 的規格差異為空；初版區段與案例一併核准，見 `acceptance-approval-v1.md:8–9、35–38`。 |
| 3. 4.6／4.7 指令合法 | `plan.md:7–11` 要求完整 `--run`、逐版核對，禁止 `--cases`／`--regression`。尚未執行後續整合階段，未確認未來實際指令。 |
| 4. 跨階段修改未削弱 | 本次為 p1，沒有前階段 Reviewed-SHA；已核對紅燈至最新受審 SHA 的全部測試差異，原斷言無刪減。 |
| 5. 「既有」案例行為未變 | 僅 `TWS1_S04_2` 標為既有，仍呼叫原品質檢查及 Teamwork 測試，原套件未修改。見規格第 86 行、測試第 1530–1568 行及異動清單。 |
| 6. 核准檔為紀錄分支版本 | `git ls-files --error-unmatch` 通過、`git diff --exit-code HEAD` 無差異；歷史僅建立紀錄的 `63b8ae4`，沒有 r1 後改寫。核准例外為空，無延後驗證案例。 |

**6. 驗證結果**

| 本輪實際執行 | 實測結果 |
|---|---|
| 46 個追蹤中 `.sh` 的 `/bin/bash -n` | 全部通過，0 failures |
| 6 個異動 Shell 檔的 `shellcheck -S warning` | exit 0，無輸出 |
| `workflow-qa/doc-size-gate.sh --ci` | exit 0，四份文件皆在上限內 |
| `workflow-qa/check-agent-neutrality.sh --ci` | exit 0，10 targets checked |
| BDD `TWS1_S03_4`、`TWS1_S04_1` | `Ran 2 tests … OK` |
| 核准鏈、coverage-only | 均通過；coverage-only 非驗收 |
| `git diff --check a4a1beb 6c206f0` | exit 0，無輸出 |
| B1 原始 AWK stdin 檢查 | 保留巢狀條列與續行，排除其他 AC |
| B2 原始解析器檢查 | 正確辨識明確「無」 |
| 保存的 r2 JUnit／資料來源解析 | 13 tests、0 failures/errors/skips；13 筆 fake；測試名稱完整一致 |

[acceptance-run-p1-r2.md:7](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/acceptance-run-p1-r2.md:7) 宣告的 13/13 與保存 JUnit 相符；其 HEAD、規格 blob、工具 blob 均與本輪核對一致。這是保存證據核對，並非本輪重跑完整驗收。

假綠三問：

- **變異是否生效**：未修改檔案執行變異測試；B1、B2 採現行原始解析器與 stdin 查證。
- **測試總數是否吻合**：吻合，原始碼、manifest、JUnit 均為 13。
- **是否到達目標狀態**：新增案例到達「驗收後出現新污染」；尚未涵蓋 B3 的原內容保護及相同狀態字串下的再次改寫。

**7. 未驗證項目與試跑觀察**

- 未重跑完整 `ac_trace.py --run`、`tests/run-all.sh`、其餘 BDD、Teamwork `test-entries.sh`／`selftest.sh`：會建立檔案、mock CLI、隔離 repo 或執行 git 寫入，與嚴格唯讀限制衝突。副作用見測試第 87–109 行、`teamwork-workflow/tests/test-entries.sh:22`。
- 未執行 B3 寫檔反例、歷史紅燈回放或真實 Planner／Auditor CLI；未連線確認遠端推送狀態。
- 交接中的其他全套通過宣告，未列為本輪獨立重驗結果。
- coverage-only 首次因漏傳 `--approval` 被拒絕；補齊後通過。
- 系統 git 啟動器出現 xcrun 暫存快取拒絕訊息，改用 CommandLineTools git 完成唯讀檢查。Shell heredoc 亦因需要暫存檔而被拒絕，改用 `python3 -c`，未提升權限。
- 唯讀 RAG 查詢回傳 `NO_HITS`，未據此推論不存在其他規範。
- 全程未修改檔案、未執行 git 寫入；完整紀錄以本回覆交付。

審查結論：需修正