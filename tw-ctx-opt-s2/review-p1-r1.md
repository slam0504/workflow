本輪結論為「需修正」：已重現約束路徑漏配，且規劃書要求的完整驗證尚缺足夠證據。審查全程未修改檔案，未執行 git 寫入操作。

**1. 審查版本與範圍**

- 基準 SHA：`12a9166f565d8fc8fb8d91198b5f943797e84fdb`
- 受審 SHA：`8d59f74c56cd611e228345ee4e78de9eb8895c27`
- 工作目錄：`/Users/eason/playground/workflow-s2-p1`
- 交接紀錄：`/Users/eason/playground/workflow-records/tw-ctx-opt-s2/handoff-p1.md`
- 本次為第 1 輪，審查完整基準至受審 diff，不適用 3C 範圍縮限。

以下程式路徑均相對於工作目錄；紀錄檔路徑均相對於 `/Users/eason/playground/workflow-records/tw-ctx-opt-s2/`。

實測 HEAD 與受審 SHA 一致，工作樹乾淨；15 個變更檔案均落在 `plan.md:21` 允許範圍內。兩個階段 commit 均含 `Phase: tw-ctx-opt-s2-p1`，本機遠端追蹤 ref 亦指向受審 SHA。未連線查驗遠端即時狀態。

**2. 問題清單**

**[阻塞 B1] 目錄前綴與 glob 有交集時，切片會靜默遺漏相關約束**

位置：`teamwork-workflow/skill/scripts/slice-milestone.sh:388`、`:487`。

目前將兩個路徑規則互相當成「具體檔名」比對，無法涵蓋以下合法組合：

- 里程碑允許修改：`src/auth/`
- 約束適用路徑：`src/*.sh`
- 同時符合兩者的檔案：`src/auth/token.sh`

從原檔擷取未修改的 `path_matches_one`，以本機 `/bin/bash` 3.2 執行，結果為：

```text
slice-milestone.sh concrete prefix=0 glob=0
bidirectional=1,1
```

也就是具體檔案符合兩條規則，但 `:487` 使用的雙向判斷皆失敗，約束因此不會寫入切片。

規格 `docs/acceptance/tw-ctx-opt-s2.md:38` 要求保留精確路徑、目錄前綴與 glob 的匹配約束；現有 fixture 僅以兩個精確檔案作為里程碑邊界，未覆蓋此組合（`tests/test_tw_ctx_opt_s2_bdd.py:130`、`:142`、`:247`）。

此問題也符合第二層重大三條件：發生於核心派工切片、會遺漏適用規則、目前不報錯且既有測試無法攔截。請修正匹配策略並補上此反例，不能僅將測試預期改成不命中。

**[阻塞 B2] 尚不足以核定完整驗證完成條件已達成**

位置：`plan.md:7`、`:25`；`handoff-p1.md:17`；`acceptance-run-p1.md:8`。

規劃書明確要求 `/bin/bash tests/run-all.sh` 全數通過。目前交接列出的內容為：

- 7 支異動腳本的靜態檢查；
- CLI BDD 38 案；
- 兩個品質門禁；
- 5 組 shell 回歸。

完整驗收報告則執行 `test_tw_ctx_opt_s2_bdd.py`，不能替代 `run-all.sh`。後者包含全部追蹤腳本檢查、17 組 shell suites，以及 `bdd-acceptance/tools/tests`（`tests/run-all.sh:23`、`:65`、`:103`）。

這是**完成條件的證據缺口**，不是斷言該指令歷史上未曾執行或已失敗。請補交綁定受審 SHA 的完整執行結果；若尚未執行，須由具寫入權限的執行者完成。Reviewer 本輪不能代跑其中會建立檔案及操作隔離 git repository 的測試。

**[建議 S1] 說明 Codex 隔離旗標對其他設定的影響**

位置：`agents.d/codex.sh:89`；`docs/acceptance/tw-ctx-opt-s2.md:54`。

本機 `codex exec --help` 確認支援兩個新增旗標，但其中：

```text
--ignore-user-config
    Do not load `$CODEX_HOME/config.toml`; auth still uses `CODEX_HOME`
```

它會忽略整份使用者設定，影響不限於 MCP。建議在使用說明補述此行為與既有 `WORKFLOW_DISABLE_MCP_ISOLATION=1` 的用途，避免把「省略 `-m`」解讀為完整保留原設定行為。新增旗標本身符合已核准規格，因此此項不列阻塞。

**3. 本輪實際驗證結果**

| 檢查 | 實測結果 |
|---|---|
| `git diff --check 12a9166 8d59f74` | exit 0，無輸出 |
| 7 支異動腳本 `/bin/bash -n` | 全部 exit 0；Bash `3.2.57` |
| 同上 `shellcheck -S warning` | exit 0 |
| `ac_trace.py --coverage-only` | exit 0；11 案例、11 列測試，無發現；非驗收 |
| `ac_trace.py --verify-chain acceptance-approval-v1.md` | exit 0，v1 通過 |
| 核准紀錄追蹤與一致性 | `ls-files --error-unmatch`、`diff HEAD` 均通過；歷史僅見建立 commit `bc2e8c0` |
| 規格物件雜湊 | `bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4`，與核准紀錄一致 |
| `doc-size-gate.sh --ci` | exit 0；5 份 reference 均受上限管控並通過 |
| `check-agent-neutrality.sh --ci` | exit 0；11 targets checked、1 exempted |
| 缺少 `--constraints` 檔案 | 兩支入口均 exit 1，明確顯示 `constraints file not found`，未建立 output |
| scaffold 對既有檔案、不帶 `--force` | exit 1；前後 SHA-256 相同 |
| MCP／Tier dry-run | 無上下文時加入隔離旗標；RAG、AC 或停用隔離時略過對應旗標；`codex-mini` 映射正確；`-evil` 遭 exit 4 阻擋 |
| 3C dry-run | 預設 `sonnet`；顯式 high 為 `opus`；顯式 model 為 `custom-m`，均 exit 0 |
| 審查結束工作樹 | `git status --porcelain --untracked-files=all` 為空 |

MCP argv 在新增後仍經 `wf_validate_readonly_cmd` 檢查（`lib/wf-dispatch.sh:892`、`:946`）；模型值亦有獨立檢查（`:922`）。3C 預設只在未指定 Tier／model 時套用（`teamwork-workflow/skill/scripts/invoke-auditor.sh:368`）。

**4. BDD 十三項逐項核對**

| 項目 | 核對結果與證據 |
|---|---|
| v4-1 實際使用情境 | 四組情境對應正式腳本入口；路徑交叉情境有 B1 缺口。規格 `:28`、`:42`、`:57`、`:71` |
| v4-2 關鍵斷言 | 有檢查內容、退出碼、排除項目及原檔位元組；S01_1 覆蓋不足，見 B1。測試 `:242`、`:319`、`:770` |
| v4-3 紅燈原因 | 查閱原始紅燈 JUnit：10 failures、0 errors、0 skipped；失敗來自未知選項、缺少新旗標／映射或新檔缺席。`red-p1.md:29`；`.scratch/ac-runs/f6d8c711/junit.xml` |
| v4-4 規格與核准版本 | 指紋核對通過、規格雜湊一致。`acceptance-approval-v1.md:3`；本輪 coverage／chain 輸出 |
| v4-5 資料來源宣告 | 原始紅／綠紀錄各 11 列，均為 fake，符合程式自建 fixture、mock runtime 與 dry-run 的方式。測試 `:24`、`:96`、`:176`；兩次 run 的 `data-sources.jsonl` |
| v4-6 測試清單完整 | 11 案例對應 11 列，coverage 無漏登記／孤兒 ID。`docs/acceptance/tw-ctx-opt-s2.tests.md:5`；本輪 coverage 輸出 |
| v4-7 紅燈後測試修改 | `git diff eca9d9f 8d59f74 -- tests/test_tw_ctx_opt_s2_bdd.py docs/acceptance/tw-ctx-opt-s2.tests.md` 無輸出 |
| v5-1 全版本逐版核對 | 目錄只有 v1；本輪對 v1 執行 chain 通過 |
| v5-2 非情境區段規則 | 檢查清單、例外與索取區段未新增隱藏判定規則。規格 `:6`、`:22`、`:26` |
| v5-3 4.6／4.7 驗證指令 | 規劃要求完整 `--run` 與 chain，無 `--cases`／`--regression`；完整執行證據仍有 B2 缺口。`plan.md:7` |
| v5-4 跨階段斷言削弱 | 本次單一 p1、首輪；基準至受審未修改既有測試，新增測試自紅燈後無差異。diff 檔案清單及上述實測 diff |
| v5-5 修改但標既有案例 | 本次規格未變更；唯一既有案例 S04_3 執行原有門禁／套件，未將本次新增功能改標既有。規格 `:84`；測試 `:883` |
| v5-6 核准檔版本與例外 | v1 已追蹤、與紀錄 HEAD 一致；無較早版本及延後驗證例外。核准紀錄 `:11`；本輪 git 輸出 |

**5. 假綠三問與未驗證項目**

1. **是否真的走過改動？** 新測試確實呼叫正式腳本；本輪 dry-run 也確認新增分支與護欄有作用。但 B1 證明現有綠燈未涵蓋所有適用路徑組合。
2. **總數是否吻合？** 已保存的綠燈 JUnit 為 11 tests、0 failures、0 errors、0 skipped，與清單一致；本輪未重新執行完整測試。
3. **是否到達目標狀態？** HEAD、乾淨工作樹與本機遠端追蹤 ref 均符合受審 SHA；未即時查驗遠端伺服器。

因嚴格唯讀，本輪未執行：

- `tests/run-all.sh`、完整 BDD `--run`／`--red` 及會建立 fixture 的回歸套件。
- scaffold 成功產檔與 `--force` 覆寫；僅重測不覆寫拒絕分支，其他部分查閱程式及既存證據（`scaffold-artifact.sh:123`、`:139`、`:199`）。
- 完整切片／pre-audit 成功產檔；B1 為原始函式的唯讀重現，未宣稱完整入口重跑。
- 真實模型呼叫、MCP schema 載入數與 token 節省量。dry-run 只證明命令組裝；3C 本輪亦僅檢查參數，未執行確認輪審查。

唯讀 RAG 查詢回傳 `NO_HITS`，索引列出的專案僅有 `gas`，因此未將其當成本專案約束證據。

試跑時，系統 git launcher 曾嘗試建立 `/tmp/xcrun_db-*` 快取並遭 sandbox 拒絕；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀核對，未請求擴權。

審查結論：需修正