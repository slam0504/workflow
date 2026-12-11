本輪需修正：r3 的 POSIX 字元類別反例已修復，但仍重現一項 glob 交集漏配，未達約束篩選規格。保存的 r4 驗收結果確為綠燈；該結果未涵蓋本輪反例。

**1. 審查版本與範圍**

- 基準 SHA：`12a9166f565d8fc8fb8d91198b5f943797e84fdb`
- 受審 SHA：`986699f5adb7b38c235916e6213f403d22d98fe9`
- 工作目錄：`/Users/eason/playground/workflow-s2-p1`
- 依指定草案第 4.4 節審查完整基準至受審變更；本輪為 r4，未套用 3C 範圍縮限。

以下程式路徑相對於工作目錄；紀錄路徑相對於 `/Users/eason/playground/workflow-records/tw-ctx-opt-s2/`。

實測 `HEAD` 與本機 `origin/feat/tw-ctx-opt-s2-p1-opt` 均等於受審 SHA，base tag 等於基準 SHA。`git status --porcelain --untracked-files=all` 回傳 exit 0、無輸出。15 個變更檔案均符合 `plan.md:21` 的允許清單；六個階段 commit 均含 `Phase: tw-ctx-opt-s2-p1`。

**2. 問題清單**

**[阻塞 B1] 星號正規化忽略跳脫語意，造成適用約束被排除**

位置：

- `teamwork-workflow/skill/scripts/slice-milestone.sh:419`：`gsub(/\*\*+/, "*", p)` 在解析跳脫字元前，直接合併連續星號。
- 同檔 `:425`：tokenizer 使用已被正規化的字串。
- 同檔 `:476`：其後才處理反斜線跳脫。
- 同檔 `:701`：雙向匹配及交集判斷均未命中時，排除該約束。

本輪從受審原檔擷取**未修改的** `path_matches_one()`、`patterns_intersect()`，在記憶體中交由 `/bin/bash` 3.2.57、`LC_ALL=C` 執行：

```text
允許路徑：src/\**.sh
約束路徑：src/[*]x.sh
共同具體檔案：src/*x.sh

bidirectional=1,1 DP=1 witness=0,0 EXCLUDE
```

`0` 表示命中，`1` 表示未命中。共同檔案符合兩條 Bash glob，但正式篩選條件判定排除。

原因是 `\**` 原本表示「字面星號＋任意字串」，第 419 行將它改成 `\*`，遺失後面的萬用字元。讀取路徑時使用 `read -r`，不會先移除該反斜線，因此此反例可進入正式判斷路徑（同檔 `:691`、`:699`）。

規格 `docs/acceptance/tw-ctx-opt-s2.md:38` 要求保留匹配允許路徑之 glob 約束；此例未達該要求。依草案第 4.4 節第一層「規格未達」列為硬阻塞，不套用第二層重大三條件。

修正方向：只合併解析後真正的連續 `STAR` token，並保留現有斷言，增補上述跳脫星號與不相交對照案例。

**[建議] 無另列項目。**

**3. r3 修正與交接核對**

| 核對項目 | 結果與證據 |
|---|---|
| r3 POSIX alpha 前綴反例 | `src/auth/` 與 `src/[[:alpha:]]uth/*.sh`：實測 `DP=0`，保留 |
| r3 POSIX alpha 集合反例 | `src/[[:alpha:]]*.sh` 與 `src/[b]*.sh`：實測 `DP=0` |
| r3 POSIX digit 反例 | `src/[[:digit:]]*.sh` 與 `src/[0-9]*.sh`：實測 `DP=0` |
| 不相交集合 | `src/[ab]*.sh` 與 `src/[cd]*.sh`：實測 `DP=1`，排除 |
| r4 修正範圍 | `git diff --stat 46cb173..986699f`：僅切片腳本及測試兩檔，117 insertions、7 deletions |
| 紅燈後斷言保留 | `git diff --numstat eca9d9f..986699f -- tests docs/acceptance`：僅測試檔 `159 0`；未刪除既有測試行 |
| 完整驗收版本 | `acceptance-run-p1-r4.md:7` 記錄 11/11；`:11` exit 0；`:12` 綁定受審 SHA |
| 全套驗證版本 | `run-all-p1-r4.log:1` 綁定受審 SHA；`:2499` 為 `EXIT=0`；`:2500` 為 `STATUS_AFTER=0` |
| 紀錄留存 | 核准檔、r4 報告、全套 log、交接檔均通過 `ls-files --error-unmatch`，且 `diff --exit-code HEAD` 無差異 |

交接紀錄所述 r3 POSIX 問題修正與保存測試結果有證據支持（`handoff-p1.md:13`、`:19`、`:20`）；但本輪 B1 表示 glob 篩選尚未全面符合完成條件。

**4. 本輪實際執行的驗證**

| 檢查 | 實測結果 |
|---|---|
| `git diff --check <基準> <受審>` | exit 0 |
| 七支異動腳本逐支 `/bin/bash -n` | 全部 exit 0 |
| 七支異動腳本 `shellcheck -S warning` | exit 0 |
| Python 測試檔 AST 解析 | 通過 |
| `ac_trace.py --coverage-only` | exit 0；11 案例、11 列，無發現；屬對照檢查，非驗收 |
| `ac_trace.py --verify-chain …/acceptance-approval-v1.md` | exit 0，v1 通過 |
| 規格一致性 | 基準至受審無差異；雜湊 `bb4c2a5781fbb6a5d1d11e39666dd4498d3228a4`，符合核准檔 `:6` |
| 紅燈祖先關係 | `merge-base --is-ancestor eca9d9f 986699f`：exit 0 |
| `doc-size-gate.sh --ci` | exit 0；五份 references 全部通過 |
| `check-agent-neutrality.sh --ci` | exit 0；11 targets checked、1 exempted |
| 異動文件相對連結 | SKILL／roles／artifacts 共 17 個連結，缺失 0 |
| Glob 對抗探測 | r3 反例通過；跳脫星號反例漏配，詳見 B1 |
| 結束工作樹檢查 | exit 0、無輸出 |

另直接解析原始 JUnit 與資料來源紀錄：

```text
紅燈 f6d8c711：11 cases，10 failures，0 errors，0 skips
r4   d664aadb：11 cases， 0 failures，0 errors，0 skips
兩次 data-sources：各 11 筆、11 個案例，全部為 fake
```

紅燈失敗內容為未知 `--constraints`、缺少隔離／模型旗標、新腳本或文件缺席，與待實作行為相符。r4 全套 log 保存 17 組 shell suites 通過（`:2466`）、267＋38 個 Python tests 通過（`:2484`、`:2489`）；此處為核對既存輸出，並非本輪重跑。

**5. BDD 審查核對**

- 案例與斷言涵蓋正式腳本內容、退出碼、排除項及覆寫前後位元組；S01_1 仍有 B1 缺口。依據：規格 `:38`、`:53`、`:68`，測試 `:242`、`:513`、`:625`。
- 測試清單完整、規格與核准一致：coverage／chain 實測通過；規格從基準至受審未變，未新增非情境判定規則。
- 紅燈原因與資料模式符合宣告：上述原始 JUnit、11 筆 `fake` 紀錄及測試內 fixture／dry-run 實作相符。
- 紅燈後只增加 159 行測試，未刪減原有斷言；既有案例 S04_3 未改變行為。
- 核准目錄只有 v1；其歷史僅建立 commit `bc2e8c0`，追蹤與 HEAD 一致性檢查通過。
- 本階段保存報告為完整 `--run`，非 `--cases`／`--regression`（`acceptance-run-p1-r4.md:1`）。4.6／4.7 尚不在本輪範圍。

**6. 未驗證項目與原因**

- 未重跑 `/bin/bash tests/run-all.sh`、11 案例整合測試及 `ac_trace.py --run`：會建立測試目錄、Git fixture、JUnit 或報告，違反本輪嚴格唯讀限制。
- 未實際啟動 Claude／Codex 模型工作、驗證冷啟動 token 節省或完整 MCP 連線；保存案例主要驗證 dry-run 參數組裝（規格 `:53`–`:55`）。
- 未查詢實際 RAG／AC 資料庫，也未連線確認遠端即時分支；本機追蹤 ref 不代表即時遠端狀態。
- Glob 探測僅執行原始函式與正式篩選條件，未執行會寫出切片的完整 CLI。

**7. 試跑觀察**

Git 讀取命令出現 Apple 工具鏈建立 `/tmp/xcrun_db-*` 快取遭拒訊息；相關讀取仍回傳 exit 0 並取得結果。首次 heredoc 探測亦因 shell 嘗試建立暫存檔而遭拒，之後改用 `python3 -c` 全程在記憶體執行。未要求提升權限，未修改任何檔案，未執行 git 寫入。

審查結論：需修正