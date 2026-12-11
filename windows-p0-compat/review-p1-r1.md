本輪判定需修正：發現測試未完整驗證核准要求、調度器未完成 Python 回退串接，以及一個未列入計畫允許清單的變更檔案。全程唯讀，未修改檔案或執行 git 寫入。

以下相對路徑均以 `/Users/eason/playground/workflow-win-p0-p1` 為根目錄；`紀錄/` 代表 `/Users/eason/playground/workflow-records/windows-p0-compat/`。

**1. 審查版本與依據**

- 基準 SHA：`117c44affb04e3875c563c9c84ecf0ff274f8dfc`
- 受審 SHA：`fcb715787920e5dd154a4ed486316343e519903b`
- 實測 `git rev-parse HEAD` 與受審 SHA 相同；base tag 指向基準 SHA，規格檔於兩者之間沒有變更。
- 已載入 `git-branch-workflow`、`bdd-acceptance`，並依指定草案第 4.4 節及 `bdd-acceptance/skill/SKILL.md:327–347` 審查。

**2. 問題清單**

1. **[阻塞] WINP0_S02_1 沒有驗證「逐位元組一致」。**

   核准要求是兩種輸出模式收到完整提示與 RAG guidance，且逐位元組一致，見 `docs/acceptance/windows-p0-compat.md:54`。但 `tests/test_windows_p0_bdd.py:424–428`、`:460–464` 僅檢查 argv 不含提示標記，以及 stdin 包含標記、guidance 標題和 harness 路徑。

   本輪在記憶體中執行原有 10 個斷言，將接收內容替換為僅保留上述字串、刪掉 `Analyze strictly read-only.` 與全部 RAG 限制文字的內容，結果仍全部通過：

   ```text
   S02_1: 10 original argv/payload assertions PASS despite deleting
   Analyze strictly read-only. and all RAG restrictions
   ```

   因此現有綠燈不足以驗證核准預期，屬第一層驗收要求未達。應對兩模式直接比較完整預期 bytes，包含 guidance、換行與結尾；預期值應獨立建立。

2. **[阻塞] 調度器的 RAG CLI guidance 仍固定使用 `python3`。**

   規格明列 `wf_python_bin` 供 `lib/wf-dispatch.sh` 呼叫，支援沒有可用 `python3`、僅有 `python` 的環境，見 `docs/acceptance/windows-p0-compat.md:77–79`。實際調度器仍於 `lib/wf-dispatch.sh:268–270` 固定組合 `python3`，沒有呼叫解析函式。

   本輪抽取原函式唯讀試跑，輸出：

   ```text
   - Allowed read-only CLI: python3 /safe/harness/setup/rag-lib/teamwork/tw_adapter.py planner --db /safe/db
   exit 0
   ```

   在本次明確支援的「只有 python」環境，交給代理人的 CLI 指引仍不可執行。這是規格串接未完成，屬第一層阻塞。應使用經解析且正確引號處理的 Python 路徑，並補上 guidance 的回退驗證。

3. **[阻塞] `teamwork-workflow/tests/selftest.sh` 未列入明確允許修改的檔案清單。**

   `紀錄/plan.md:15` 列出的既有 shell 測試為四支，沒有 `selftest.sh`；實際 diff 包含該檔，於 `teamwork-workflow/tests/selftest.sh:994–1037` 調整兩個 mock 的提示輸入方式。

   這些修改確實與 stdin 改造有關，未發現順手重構；但交接改稱「5 支」不能取代原定邊界授權，見 `紀錄/handoff-p1.md:5`、`:17`。依指定的第一層越界修改規則，需先補齊範圍核准與計畫紀錄。

4. **[建議] 修正交接對實作能力的描述。**

   `紀錄/handoff-p1.md:19` 宣稱 `wf_cfg_validate` 拒絕分號、管線、`&`、重導向及雙引號，但實際共用字元檢查只拒絕換行、CR、`$` 與反引號，見 `lib/workflow-common.sh:60–64`、`:404–406`。目前沒有據此證明命令注入缺陷，應修正文案，避免把未實作的檢查寫成已完成。

   同樣，`紀錄/handoff-p1.md:20` 宣稱回退至 `py -3`，實作僅嘗試 `python3`、`python`，見 `lib/workflow-common.sh:97–107`；核准案例並未要求 `py -3`，修正文案即可。

5. **[建議] 移除 sandbox archive 的固定 `/tmp` 路徑。**

   `tests/test_windows_p0_bdd.py:880` 固定使用 `/tmp/winp0-sandbox-test.tar.gz`，`:1057` 寫入、`:1113–1114` 刪除。應依本次全域規則改放工作目錄內的隔離路徑，也可避免平行執行互相覆寫。

**3. BDD 既有七項逐項結果**

| 項目 | 結果與證據 |
|---|---|
| 1. 實際使用情境 | 涵蓋安裝／卸載、長提示、CRLF、路徑、Python 與 Windows 實機；見規格 `:40–99`。 |
| 2. 關鍵斷言 | S02_1 有上述阻塞缺口。其他主要斷言見測試 `:263–279`、`:301–366`、`:517–542`、`:620–621`、`:647–668`、`:683–725`、`:756–818`、`:858–859`、`:1109–1111`。 |
| 3. 紅燈原因 | 11 筆失敗分別對應函式缺失、舊 argv 傳遞、CRLF 拒絕與唯讀物件刪除失敗；與目標變更相符。見 `紀錄/red-p1.md:28–38`。本輪未回放歷史測試。 |
| 4. 規格與核准一致 | `--verify-chain`、`--coverage-only` 均實測通過；規格 hash 為 `93da1d0c16632c7577b7a803158082b7c504e2a2`。 |
| 5. 資料來源宣告 | 已讀取 `.scratch/ac-runs/c2afd946/data-sources.jsonl:1–12`；11 筆 fake、1 筆 sandbox，與測試建立 mock／真實 GCP 操作的程式碼相符，見測試 `:238–286`、`:369–373`、`:821–869`。 |
| 6. 清單完整 | `--coverage-only` 實測：12 案例、12 登記列、無發現；清單見 `docs/acceptance/windows-p0-compat.tests.md:5–16`。 |
| 7. 紅燈後測試修改 | `git diff ed89af7 fcb7157 -- tests/test_windows_p0_bdd.py` 僅增加 SSH 保活參數四行，見測試 `:1093–1096`；沒有削弱斷言。S02_1 缺口自紅燈版本即存在。 |

**4. BDD 新增六項逐項結果**

| 項目 | 結果與證據 |
|---|---|
| 1. 全版本逐版核對 | 目錄僅有 v1；對該檔執行 `--verify-chain`，結論通過、exit 0。 |
| 2. 非情境區段變動 | 受審範圍內規格檔沒有變更；核准記錄的初版區段見 `紀錄/acceptance-approval-v1.md:34–37`。沒有以額外區段修改案例判定。 |
| 3. 4.6／4.7 驗證指令 | 計畫指定完整 `--run` 加逐版核對，未使用 `--cases`、`--regression` 或改寫結束碼；見 `紀錄/plan.md:5`、`紀錄/handoff-p1.md:31`。合併後執行尚未發生。 |
| 4. 跨階段／紅燈後斷言 | 本次單階段，紅燈後該 BDD 測試只有四行保活參數。既有 shell 測試改為檢查 stdin，保留唯讀及禁止續接檢查；例如 `tests/test-adapter.sh` 的 diff 保留 T10 提示旗標隔離斷言。範圍問題另列阻塞 3。 |
| 5. 既有 S02_3 行為 | 護欄函式與基準版本逐字相同；抽取原函式實測 `--resume`、`--continue`、`-c`、`--write` 均回傳 4。見 `lib/wf-dispatch.sh:108–220`，且執行前仍於 `:694–695` 驗證。 |
| 6. 紀錄分支追蹤 | 實測分支為 `workflow-records`；`git ls-files --error-unmatch` 成功，`git diff --exit-code HEAD -- acceptance-approval-v1.md` 為 0；該檔歷史僅 `7b34a31` 初次新增，沒有較早版本。本版無延後驗證例外，見核准紀錄 `:11–14`。 |

**5. 安全性與相容性查核**

- **設定防注入**：CRLF 僅移除行末一個 CR，之後仍執行既有安全檢查；未新增 `eval` 或 source 設定檔，見 `lib/workflow-common.sh:388–406`。未發現這次變更放寬 `$`／反引號限制。
- **連結建立**：Windows 呼叫 `cmd //c mklink /J`，來源與目標以獨立引號參數傳遞；POSIX 保留 `ln -s`，見 `lib/installer-lib.sh:45–62`。本輪未在 Windows 重跑。
- **Junction 卸載**：先核對連結狀態，刪除時再檢查 `-L`，僅使用 `rm -f`／`rmdir`，沒有遞迴刪除來源，見 `uninstall.sh:346–359`。沒有發現本次新增的遞迴刪除缺陷。
- **CLI 解析**：先解析原名稱，僅 Windows 再嘗試 `.cmd`；執行採陣列，見 `lib/workflow-common.sh:110–130`、`lib/wf-dispatch.sh:713–718`、`:757`、`:778`。
- **stdin 傳遞**：原提示以 `cat` 複製到暫存檔，兩模式皆用 stdin 重導向；沒有以命令字串重新解析提示，見 `lib/wf-dispatch.sh:744–778`。實作靜態檢查與測試缺口須分開判定。

**6. 驗證結果與限制**

本輪實際執行：

| 檢查 | 結果 |
|---|---|
| Bash 3.2.57 `bash -n` | 42 支腳本，0 失敗 |
| `shellcheck -S warning` | 42 支腳本，exit 0 |
| 兩個變更 Python 檔案 AST 解析 | 通過 |
| `git diff --check 117c44a fcb7157` | exit 0 |
| `ac_trace.py --verify-chain` | 通過，exit 0 |
| `ac_trace.py --coverage-only` | 通過，exit 0；非驗收 |
| 基準與受審護欄比較及四旗標試跑 | 函式相同；四項皆回傳 4 |
| S02_1 原斷言反例 | 內容受損仍通過 10 個斷言，確認驗證缺口 |

另已讀取保存的 JUnit：`.scratch/ac-runs/c2afd946/junit.xml/junit.xml:3` 記錄 **12 tests、0 failures、0 errors、0 skipped**，與 `紀錄/acceptance-run-p1.md:7–12` 一致。這是既有執行證據，並非本輪重新執行。

未執行 `/bin/bash tests/run-all.sh`、完整 `ac_trace.py --run`、歷史紅燈回放及 GCP sandbox：這些操作會建立／修改檔案，sandbox 還會傳送檔案並變更遠端測試目錄，不符合本輪嚴格唯讀限制。macOS 完整測試與 Windows 267 項測試的既有宣稱見 `紀錄/handoff-p1.md:24–25`；本輪沒有獨立重現。4.6／4.7 合併驗證亦尚待後續階段執行。

試跑觀察：系統 git wrapper 嘗試建立 `/tmp/xcrun_db-*` 快取時被唯讀環境拒絕；所列 git 讀取命令仍取得結果。未要求升權或繞過限制。紀錄 worktree 原有未追蹤審查輸出，本輪未修改；核准檔本身的追蹤及 HEAD 一致性檢查通過。

審查結論：需修正