本輪仍需修正：B2、S1 與 `--ephemeral` 契約相容性已修復；B1 原反例已修復，但字元集合 glob 仍會造成約束漏配。

**1. 審查版本與範圍**

- 基準 SHA：`12a9166f565d8fc8fb8d91198b5f943797e84fdb`
- 受審 SHA：`7f6dee109662a91c325ebd2c5ece698895c9e449`
- 工作目錄：`/Users/eason/playground/workflow-s2-p1`
- 本輪依 `git-branch-workflow` 4.4、`bdd-acceptance` 審查完整基準至受審 diff，並重點複核 `8d59f74..7f6dee1`；不適用 3C 範圍縮限。

以下程式路徑相對於工作目錄；紀錄路徑相對於 `/Users/eason/playground/workflow-records/tw-ctx-opt-s2/`。

實測 HEAD 與本機 `origin/feat/tw-ctx-opt-s2-p1-opt` 均為受審 SHA，工作樹乾淨。15 個變更檔案均落在 `plan.md:21` 的允許範圍；四個階段 commit 均含 `Phase: tw-ctx-opt-s2-p1`。未連線確認遠端即時狀態。

**2. 問題清單**

**[阻塞 B1] 交集 DP 未涵蓋既有字元集合 glob，仍會靜默遺漏適用約束**

位置：

- `teamwork-workflow/skill/scripts/slice-milestone.sh:402`：既有匹配函式接受包含 `[` 的 shell glob。
- 同檔 `:427`、`:437`：DP 逐字元處理，只辨識 `*`、`?`，沒有解析 `[a]`、`[ab]` 等字元集合。
- 同檔 `:524`：雙向匹配與 DP 全部不命中時，直接排除約束。

本輪從受審原檔擷取未修改的 `path_matches_one`、`patterns_intersect`，在 `/bin/bash` 3.2 執行唯讀探測：

```text
允許路徑：src/auth/
約束路徑：src/[a]uth/*.sh
共同具體檔案：src/auth/token.sh

bidirectional=1,1 DP=1
concrete=0,0
```

`0` 表示命中、`1` 表示未命中。具體檔案符合兩條規則，但正式篩選使用的三項判斷全部未命中。另一組反例亦成立：

```text
允許路徑：src/[ab]*.sh
約束路徑：src/[bc]*.sh
共同具體檔案：src/b.sh

bidirectional=1,1 DP=1
concrete=0,0
```

這不是新增語法要求：原有里程碑邊界比對也明確使用 shell 字元集合 glob（`teamwork-workflow/skill/scripts/pre-audit.sh:201`）。規格 `docs/acceptance/tw-ctx-opt-s2.md:38` 要求保留匹配允許路徑之 glob 約束，未將 glob 限縮為 `*`、`?`。

新增回歸測試確實覆蓋原反例及兩種不相交情況，但沒有涵蓋字元集合（`tests/test_tw_ctx_opt_s2_bdd.py:258`、`:303`）。

**判定：第一層硬阻塞——規格未達。** 請使交集判斷符合現有路徑匹配語意，並保留既有斷言、增補上述回歸案例。

**[建議] 無新增項目。**

**3. 前輪修正核對**

| 項目 | 結果與證據 |
|---|---|
| B1 原反例 | 已修復。`src/auth/` 與 `src/*.sh` 的 DP 實測回傳 `0`；兩種不相交組合均回傳 `1`。但仍有上述阻塞 |
| B2 完整驗證證據 | 已補齊。`run-all-p1-r2.log:1` 綁定受審 SHA，`:2466` 記錄 17 組 shell suites 通過，`:2484`、`:2489` 記錄 267＋38 個 Python 測試通過，`:2499` 為 `EXIT=0` |
| r2 完整 BDD 驗收 | 已核對。`acceptance-run-p1-r2.md:7` 記錄 11/11 通過、無例外，`:12` 綁定受審 SHA；原始 `.scratch/ac-runs/208fb0e1/junit.xml` 實際為 11 tests、0 failures、0 errors、0 skipped |
| S1 隔離說明 | 已補述可能略過使用者非預設設定，以及 `WORKFLOW_DISABLE_MCP_ISOLATION=1` 的用途。`teamwork-workflow/skill/references/memory-rag.md:56` |
| `--ephemeral` 移動 | 相容性修復成立。實測 `agent_codex_readonly_argv` 與基準版本內容完全相同；新函式固定輸出 `--ephemeral`，按上下文狀態決定是否附加 `--ignore-user-config`（`agents.d/codex.sh:88`） |
| 調度與安全檢查 | 新函式接收 RAG、AC、停用隔離狀態（`lib/wf-dispatch.sh:895`）；組裝後仍經唯讀命令檢查（`:944`）。既存紀錄顯示 `test-config-lib.sh` 123/123 通過（`run-all-p1-r2.log:135`） |

兩份 r2 證據與交接檔均已追蹤，與紀錄分支 HEAD 一致；歷史顯示由 `2775ee2` 留存。本輪沒有代跑完整驗收。

**4. 本輪實際驗證結果**

| 檢查 | 實測結果 |
|---|---|
| `git diff --check <基準> <受審>` | exit 0，無輸出 |
| 7 支異動腳本 `/bin/bash -n` | 全部通過；Bash 3.2.57 |
| 同上 `shellcheck -S warning` | exit 0 |
| `ac_trace.py --coverage-only` | exit 0；11 案例、11 列測試，無發現；此為對照檢查，非驗收 |
| `ac_trace.py --verify-chain acceptance-approval-v1.md` | exit 0，v1 通過 |
| 核准紀錄追蹤與一致性 | `ls-files --error-unmatch`、`diff --exit-code HEAD` 通過；歷史只有建立 commit `bc2e8c0`，目錄僅有 v1 |
| 規格一致性 | 基準至受審無變更；物件雜湊為 `bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4`，與核准紀錄一致 |
| `doc-size-gate.sh --ci` | exit 0；全部 5 份 references 通過，`memory-rag.md` 為 3993／6000 bytes |
| `check-agent-neutrality.sh --ci` | exit 0；11 targets checked、1 exempted |
| 隔離函式四種狀態 | 無上下文時輸出隔離旗標；RAG、AC 或停用隔離時省略對應旗標；Codex 均保留 `--ephemeral` |
| 紅燈後測試變更 | `git diff --numstat eca9d9f 7f6dee1 -- tests docs/acceptance` 僅列測試檔 `53 0`；移除新增子測試後，檔案與紅燈版本完全一致 |
| 紅燈祖先關係 | `git merge-base --is-ancestor eca9d9f 7f6dee1` exit 0 |
| 結束工作樹檢查 | `git status --porcelain --untracked-files=all` exit 0，無輸出 |

**5. BDD 十三項核對**

| 項目 | 判定與證據 |
|---|---|
| v4-1 實際使用情境 | 四組情境對應正式腳本入口；glob 交集仍有 B1 缺口。規格 `:38`、`:53`、`:68`、`:82` |
| v4-2 關鍵斷言 | 有檢查退出碼、內容、排除項目及原檔位元組；S01_1 覆蓋仍不足。測試 `:242`、`:303`、`:367`、`:823` |
| v4-3 紅燈原因 | 原始 JUnit 為 10 failures、0 errors、0 skipped；失敗來自未知選項、缺少新旗標／映射或新檔缺席，符合功能尚未實作。`red-p1.md:28`；`.scratch/ac-runs/f6d8c711/junit.xml` |
| v4-4 規格與核准版本 | 規格未變、雜湊一致，coverage／chain 實測通過。`acceptance-approval-v1.md:5` |
| v4-5 資料來源宣告 | 紅燈及 r2 原始資料來源各 11 列、全部 fake；符合自建 fixture、mock runtime、dry-run 與讀取 repo 的方式。測試 `:24`、`:96`、`:176`、`:444` |
| v4-6 測試清單完整 | 11 案例對應 11 列，coverage 無漏登記或孤兒 ID。`docs/acceptance/tw-ctx-opt-s2.tests.md:5` |
| v4-7 紅燈後斷言 | 僅新增 53 行回歸子測試；移除該區塊後與紅燈版本完全一致，未削弱既有斷言 |
| v5-1 全版本逐版核對 | 目錄僅 v1，本輪對完整版本集合執行 chain 通過 |
| v5-2 非情境區段規則 | 規格整檔自基準未變；檢查清單、例外與索取區段沒有本輪新增判定規則。規格 `:6`、`:19`、`:23` |
| v5-3 4.6／4.7 指令 | 規劃要求完整 `run-all.sh`、完整 `--run` 與 chain，未使用 `--cases`／`--regression`；尚未進入合併驗證。`plan.md:7` |
| v5-4 跨階段測試修改 | 單一 p1；基準至受審沒有修改既有測試檔，紅燈後僅增補回歸子測試。實測完整 diff／numstat |
| v5-5 修改但標既有案例 | 規格未變；唯一既有案例 S04_3 仍執行原有門禁與套件。規格 `:84`；測試 `:936` |
| v5-6 核准檔版本與例外 | v1 已追蹤且與紀錄 HEAD 一致，歷史只有建立 commit；無較早版本或延後驗證例外。核准紀錄、本輪 git／chain 輸出 |

假綠三問結果：測試確實呼叫正式腳本；原始 r2 JUnit 數量與清單吻合；HEAD 與工作樹符合送審狀態。但 B1 的實測反例證明，現有全綠結果不足以涵蓋完整 glob 契約。

**6. 未驗證項目與原因**

因嚴格唯讀，本輪未執行：

- `tests/run-all.sh`、完整 BDD `--run`／`--red`，以及會建立 fixture 或操作隔離 git repository 的測試；改為查閱已提交紀錄與原始 JUnit。
- 完整切片、pre-audit 成功產檔，以及 scaffold 成功產檔／覆寫；B1 使用原始函式在記憶體中重現，未宣稱完整入口重跑。
- 真實模型呼叫、MCP schemas 載入量與 token 節省量；現有證據主要驗證命令組裝。
- 遠端即時狀態及未來 4.6／4.7 合併驗證。

唯讀 RAG 查詢回傳 `NO_HITS`，索引專案僅列 `gas`，未將其用作本專案約束證據。未呼叫本機記憶工具；本輪判定依據為指定規範、原始碼、核准紀錄及測試證據。

**7. 試跑觀察**

系統 git launcher 曾嘗試建立 `/tmp/xcrun_db-*` 快取並遭 sandbox 拒絕；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀核對。未請求擴權，未修改檔案或執行 git 寫入操作。

審查結論：需修正