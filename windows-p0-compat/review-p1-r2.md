本輪未發現阻塞問題；R1 三項阻塞及兩項建議均已修正。另有一項交接文件建議，不影響本輪結論。

以下相對路徑以 `/Users/eason/playground/workflow-win-p0-p1` 為根目錄；`紀錄/` 代表 `/Users/eason/playground/workflow-records/windows-p0-compat/`。全程唯讀，未修改檔案或執行 git 寫入。

**1. 審查版本與依據**

- 基準 SHA：`117c44affb04e3875c563c9c84ecf0ff274f8dfc`
- 受審 SHA：`8ce619184ce5ac3cb84141804d8a806f4be94179`
- 本輪實測：`HEAD`、遠端階段分支均指向受審 SHA；base tag 指向基準 SHA；`git status --porcelain --untracked-files=all` 輸出為空。
- 已讀取指定的 R1、plan、approval、red、acceptance-run、handoff，並依指定草案 `git-branch-workflow-draft.md:131–160` 與 `bdd-acceptance/skill/SKILL.md:327–347` 查核。本輪為 R2，未套用 3C 限縮範圍。

**2. 問題清單**

- **[阻塞] 無。**
- **[建議] 交接環境變數名稱應改為 `WINP0_GCP_VM`。**  
  `紀錄/handoff-p1.md:34` 寫成 `WINP0_GCP_INSTANCE`，實作讀取的是 `WINP0_GCP_VM`，見 `tests/test_windows_p0_bdd.py:974–977`；規格也使用後者，見 `docs/acceptance/windows-p0-compat.md:27`。目前預設 VM 相同，因此不影響保存的驗收結果；需要覆寫目標 VM 時，照交接文件設定會無效。此為文件設定名稱錯誤，未符合第二層重大三條件，列為建議。

**3. R1 指定事項複審**

| 項目 | 結果與證據 |
|---|---|
| 阻塞 1：完整 bytes 與獨立預期值 | 已修正。測試自行建立 guidance 全文，包含 CLI、MCP 工具與禁止寫入文字，未呼叫正式 guidance 函式取得預期值，見 `tests/test_windows_p0_bdd.py:173–212`。預期 bytes 包含完整原提示、分隔換行、角色差異及結尾換行，見 `:429–447`；兩模式直接以 `read_bytes()` 比較，見 `:481`、`:514`。 |
| 阻塞 2：Python 回退與引號串接 | 已修正。`_wf_build_rag_guidance` 呼叫 `wf_python_bin`，再以 `_wf_shell_quote` 處理 Python 路徑，見 `lib/wf-dispatch.sh:264–272`。S04_1 保留失敗 `python3` 與真實 Python wrapper 的隔離環境，並新增真實調度器呼叫及完整 CLI guidance 行斷言，見 `tests/test_windows_p0_bdd.py:786–819`、`:836–867`。 |
| 阻塞 3：允許修改範圍 | 已補齊。`紀錄/plan.md:15–17` 明列 `teamwork-workflow/tests/selftest.sh` 及補列原因；該檔修改限於兩個 mock 改讀 stdin，見 `teamwork-workflow/tests/selftest.sh:994–1038`。機械比對結果：**18 個允許檔案、18 個實際變更檔案，額外與缺少清單皆為空**。 |
| 建議 4：交接描述 | 原問題已修正。交接現正確描述安全字元檢查，以及僅依序嘗試 `python3`、`python`，見 `紀錄/handoff-p1.md:19–20`；與 `lib/workflow-common.sh:60–64`、`:97–107` 相符。另有前述 VM 變數名稱建議。 |
| 建議 5：固定 `/tmp` archive | 已移除。archive 現位於該測試既有 `TemporaryDirectory` 內，見 `tests/test_windows_p0_bdd.py:1149–1155`，並保留清理，見 `:1210–1212`。這是沿用專案既有測試暫存機制，適用使用者規則中的例外。 |

另在記憶體中抽取本輪實際的兩條 bytes 斷言，分別餵入五種損壞內容：刪除原提示首行、刪除禁止寫入文字、刪除結尾換行、改成 CRLF、附加多餘內容。結果：

```text
S02_1 actual assert line 481: correct bytes PASS; 5 corrupted payloads rejected
S02_1 actual assert line 514: correct bytes PASS; 5 corrupted payloads rejected
```

此檢查確認斷言能拒絕 R1 的內容缺漏反例；未將它算作完整調度器整合測試。

**4. 紅燈 commit 至本輪的測試完整差異**

已讀取：

```text
git diff ed89af77af2515483be0ef1a6a470d8e31d3bcb1 \
  8ce619184ce5ac3cb84141804d8a806f4be94179 \
  -- tests/test_windows_p0_bdd.py
```

實測差異為 **112 insertions、10 deletions**，與 `紀錄/acceptance-run-p1.md:39–41` 一致。另以 AST（程式語法樹）比對：

- 測試方法仍為相同的 12 個，沒有刪除、改名或新增跳過條件。
- 其中 9 個方法完全相同。
- S02_1：六條局部包含斷言，替換為兩條完整 bytes 相等斷言；原有結束碼及 argv 隔離斷言保留，見 `tests/test_windows_p0_bdd.py:476–514`。
- S04_1：原五條斷言全部保留，新增三條調度器回退斷言，見 `:805–819`、`:859–867`。
- S05_2：三條斷言全部保留；僅調整 archive 位置及 SSH 保活參數，見 `:1149–1155`、`:1188–1209`。

因此，**未發現紅燈後削弱斷言**。S02_1 的斷言數雖減少，但驗證範圍已由局部字串擴大為完整負載。

**5. BDD 第 9 節逐項查核**

| 既有七項 | 查核結果 |
|---|---|
| 1. 實際使用情境 | 對應安裝／卸載、長提示、CRLF、磁碟機路徑、Python 回退及 Windows 實機，見規格 `docs/acceptance/windows-p0-compat.md:29–99`。 |
| 2. 關鍵斷言 | 已查核。安裝生命週期見測試 `:344–409`；提示與長度見 `:476–592`；護欄見 `:610–637`；設定與路徑見 `:669–776`；Python 見 `:805–916`；物件刪除及實機見 `:939–957`、`:1206–1209`。S02_1 缺口已修正。 |
| 3. 紅燈原因 | 與目標行為未實作相符，見 `紀錄/red-p1.md:28–38`。原始 JUnit 記錄 12 tests、10 failures、1 error、0 skipped，見 `.scratch/ac-runs/c28b58d2/junit.xml/junit.xml:3`；未重新回放。 |
| 4. 規格與核准一致 | 本輪 `--verify-chain` 通過；規格 hash 為 `93da1d0c16632c7577b7a803158082b7c504e2a2`，與 `紀錄/acceptance-approval-v1.md:5–6` 一致；基準至受審 SHA 的規格 diff 為空。 |
| 5. 資料來源宣告 | 本輪原始紀錄為 11 fake、1 sandbox、12 個不同案例，見 `.scratch/ac-runs/5421fb94/data-sources.jsonl:1–12`；與測試 mock、隔離 PATH、權限模擬及 GCP 呼叫相符。 |
| 6. 清單完整 | 本輪 `--coverage-only` 通過：規格 12 案例、清單 12 列、無發現；登記見 `docs/acceptance/windows-p0-compat.tests.md:5–16`。此結果不代表執行驗收。 |
| 7. 紅燈後測試修改 | 完整 diff 與 AST 比對未見削弱，詳前節。 |

| 新增六項 | 查核結果 |
|---|---|
| 1. 全版本逐版核對 | 紀錄目錄僅有 v1，已將該版傳入 `--verify-chain`，實測通過、exit 0。 |
| 2. 非情境區段 | 規格未變更；檢查清單、例外及來源說明見規格 `:6–27`，未發現額外改變通過判準的規則。 |
| 3. 4.6／4.7 驗證指令 | 計畫要求完整 `--run` 加逐版核對，未使用 `--cases`、`--regression` 或改寫結束碼，見 `紀錄/plan.md:5`、`:23`。合併後實際執行尚未發生。 |
| 4. 跨階段／紅燈後修改 | 本案單階段。既有 shell 測試依 stdin 契約調整，保留唯讀及提示旗標隔離檢查，例如 `tests/test-adapter.sh:864–911`、`tests/test-reviewer-adapter.sh:222–226`、`:258–262`。 |
| 5. 標為既有的 S02_3 | `wf_validate_readonly_cmd` 與基準版本逐字相同；本輪抽取實測 `--resume`、`--continue`、`-c`、`--write` 均 exit 4。函式見 `lib/wf-dispatch.sh:108–220`，正式呼叫仍在 `:696–698`。 |
| 6. 核准紀錄追蹤與歷史 | 實測紀錄分支為 `workflow-records`；v1 通過 `git ls-files --error-unmatch`、與 HEAD 的 diff 為空，歷史僅 `7b34a31` 初次新增。無較早版本或延後驗證例外，見 `紀錄/acceptance-approval-v1.md:11–14`。 |

**6. 驗證結果與完成條件**

本輪實際執行的唯讀檢查：

| 檢查 | 實測結果 |
|---|---|
| `/bin/bash -n` | 42 支腳本，0 失敗 |
| `shellcheck -S warning` | 42 支腳本，exit 0 |
| 兩個變更 Python 檔案 AST 解析 | 全部通過 |
| `git diff --check 117c44a 8ce6191` | exit 0 |
| `ac_trace.py --verify-chain` | v1 通過，exit 0 |
| `ac_trace.py --coverage-only` | 12 案例／12 登記列，無發現 |
| guidance 函式與獨立預期值比對 | planner、auditor、reviewer 三角色完整 bytes 相符，包含有空白的 Python 路徑 |
| Python 路徑單引號處理 | shell 解析後還原原值，通過 |
| S02_1 反例檢查 | 兩模式各拒絕五種損壞內容 |
| 基準護欄比較及四旗標試跑 | 函式相同；四項皆 exit 4 |

保存的本輪驗收證據：

- `.scratch/ac-runs/5421fb94/junit.xml/junit.xml:3–15`：**12 tests、0 failures、0 errors、0 skipped**，包含 S02_1、S04_1 與 S05_2。
- `紀錄/acceptance-run-p1.md:7–23`：報告綁定本輪受審 SHA；規格與工具 hash 均經本輪讀取核對。
- macOS 全套件 6/6 與 Windows 267/267 的執行宣稱見 `紀錄/handoff-p1.md:7–8`。Windows 案例保留遠端 exit 0、`Ran 267 tests` 與 `OK` 斷言，見 `tests/test_windows_p0_bdd.py:1206–1209`。這些是保存的執行證據，並非本輪重跑結果。

**7. 未驗證項目與原因**

- 未重跑 `/bin/bash tests/run-all.sh`、完整 `ac_trace.py --run`、歷史紅燈回放：會建立或修改測試檔案，不符合嚴格唯讀限制。
- 未重跑 GCP sandbox：會建立 archive、傳送檔案並修改遠端測試目錄，見 `tests/test_windows_p0_bdd.py:982–1000`、`:1149–1180`。
- 未獨立重現 macOS 全套件與 Windows 267 項測試；已核對現存報告、JUnit 與實際斷言。
- 4.5 合併及 4.6／4.7 整合驗證尚未執行，與 `紀錄/handoff-p1.md:27–31` 的待辦狀態一致。本輪通過不代替後續整合驗證。

**8. 試跑觀察**

- 系統 git wrapper 嘗試建立 `/tmp/xcrun_db-*` 快取時遭唯讀環境拒絕；所列 git 讀取與比對仍取得成功結果，未升權。
- 一次 heredoc 啟動因 shell 嘗試建立暫存檔而未執行，已改用不落檔的 `python3 -c` 完成檢查。
- 額外引號探測初版將兩種等價的 shell 引號拼法要求文字完全相同，因而不符；改以解析後參數查核，確認可還原含單引號的原路徑。此探測未發現受審程式缺陷。

審查結論：通過