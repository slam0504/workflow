本輪通過：B1 與 S1 已關閉；紅燈後的測試修改未削弱既有斷言，完整驗收報告已綁定本輪受審 SHA。

**1. 審查範圍**

- 基準 SHA：`e8e84c5081e43ab6ae35416349d6b76986effc96`
- 受審 SHA：`76e7a8410c74324824d2a3cf70a089bcdd608345`
- 工作目錄：`/private/tmp/workflow-cli-i18n-p1`
- 核對基準至受審 SHA 的變更，重點複審 `be12886..76e7a84`。後者僅修改 `tests/test_cli_i18n_bdd.py`，實測 `git diff --numstat` 為 `20 insertions、10 deletions`；整體變更檔案符合 `/Users/eason/playground/workflow-records/cli-i18n/plan.md:18` 的範圍。
- 全程唯讀，未修改檔案、未執行 git 寫入。結束時原始碼工作樹 `git status --porcelain --untracked-files=all` 輸出空白，exit 0。

以下紀錄檔均位於 `/Users/eason/playground/workflow-records/cli-i18n/`。

**2. 問題清單與修正查核**

**[阻塞]：無未結案項目。**

| 項目 | 查核結果與證據 |
|---|---|
| B1：`WORKFLOW_CONFIG` 隔離 | 已關閉。`tests/test_cli_i18n_bdd.py:59` 清除繼承值，`:96` 將清理後環境傳給真實 CLI。實測注入外部變數後，dry-run 設定檔路徑為指定測試 HOME 下的 `.config/workflow/roles.conf`，exit 0，輸出未含外部路徑。 |
| B1：外部哨兵驗證 | 已補齊。`:351` 建立獨立於測試 HOME 的暫存目錄，`:353` 在父程序注入外部 `WORKFLOW_CONFIG`，`:361` 斷言外部檔案不存在；`:373`、`:376` 同時保留預期設定檔及 symlink 必須存在的斷言。保存的 r2 JUnit 顯示此案例通過。 |
| S1：`WORKFLOW_AGENTS_DIR` | 已關閉。`:61` 清除該變數；本輪實測注入後 `_clean_env()` 不再包含它。`XDG_CONFIG_HOME` 與任意 `WORKFLOW_SKILLS_DIR_*` 亦同，證據為 `:60`、`:64` 及實測輸出。 |
| 紅燈後斷言是否削弱 | 未削弱。比對 `93a612a..76e7a84` 的語法樹：`old assertion calls: 58 new assertion calls: 59 removed/changed: 0 added: 1`。只有 `_clean_env` 與 S04_1 的函式內容改變，沒有移除函式；新增的 mock 僅設定父程序環境，CLI 仍由 `subprocess.run` 真實執行（`:93`）。 |
| 驗收 SHA 綁定 | 正確。`acceptance-run-p1.md:12` 記錄完整受審 SHA，`:7` 記錄 14/14 通過，`:39` 列出紅燈 commit 至本輪 HEAD 的測試差異。實際 `git rev-parse HEAD` 與報告一致。 |

**[建議]：無新增項目。**

**3. BDD 第 9 節查核**

| 查核內容 | 結果與證據 |
|---|---|
| 使用情境與關鍵斷言 | 規格涵蓋語系優先序、回退、非法輸入、八支 CLI、互動安裝及擴充；見 `docs/acceptance/cli-i18n.md:27`、`:43`、`:58`、`:73`、`:87`。測試實際檢查輸出、結束碼、marker、設定檔及 symlink；見 `tests/test_cli_i18n_bdd.py:149`、`:253`、`:283`、`:297`、`:340`、`:361`、`:373`、`:460`。 |
| 紅燈原因與行為分類 | `red-p1.md:28` 起記錄缺少引擎、中文輸出及 README 說明。保存的紅燈 JUnit 實測解析為 14 tests、13 failures、0 errors；唯一通過者為規格標示「既有」的 S04_2（規格 `:85`）。紅燈 commit 為受審 SHA 祖先，檢查 exit 0。 |
| 規格、核准及測試清單 | `--verify-chain` 通過；`--coverage-only` 回報 14 案例、14 列、無發現。規格自基準 SHA 起無變更；清單見 `docs/acceptance/cli-i18n.tests.md:5`。非情境區段未另加放寬判定規則，見規格 `:1`、`:19`。 |
| 資料宣告與修改追溯 | r2 保存產物 `.scratch/ac-runs/297c89dc/data-sources.jsonl` 實測解析為 14 個不同案例、全部 `fake`，符合測試的受控環境與暫存資料宣告。紅燈到 r1 的測試及清單無差異；紅燈到 r2 的修改已逐項核對，原有斷言完整保留。 |
| 核准歷史與正式指令 | 目錄僅有 v1；核准檔已追蹤、與紀錄分支 HEAD 相同，相關檢查 exit 0，歷史僅 `69ff46a` 建立紀錄。無核准例外（`acceptance-approval-v1.md:11`）。`plan.md:10`、`:11` 包含完整 `--run` 與 `--verify-chain`，未使用 `--cases`、`--regression` 或改寫結束碼。 |

**4. 驗證結果與未驗證項目**

本輪實際執行：

| 測試／檢查 | 實測結果 |
|---|---|
| 唯讀 BDD 子集：S01_1–4、S02_1、S03_1–3、S05_2 | `Ran 9 tests in 1.202s`，`OK` |
| 注入外部設定、Agent 及 skills 路徑後檢查 `_clean_env()`，再執行安裝 dry-run | 七個注入變數全部移除；dry-run exit 0，設定檔定位於指定測試 HOME |
| 全部追蹤中 shell 腳本 `/bin/bash -n` | `36 scripts, failures: []`；Bash 3.2.57 |
| `ac_trace.py --verify-chain`、`--coverage-only` | 均 exit 0；後者僅為對照檢查 |
| 文件大小、Agent 中立性及 `git diff --check` | 全部通過；中立性輸出 `10 targets checked, 1 exempted` |

另外直接解析保存的 r2 `.scratch/ac-runs/297c89dc/junit.xml`：**14 tests、0 failure/error/skipped**。這是既有執行證據，並非本輪重新執行完整安裝測試。

因嚴格唯讀，未執行下列會建立檔案或其他產物的指令：

- 完整 `tests/run-all.sh`、`tests/test-i18n.sh`、267 項工具測試。
- 其餘五個需暫存檔或實際安裝的 BDD 案例。
- `ac_trace.py --red`、`--run`，以及實際寫入式哨兵重驗。

ShellCheck 本機未安裝，未執行；本輪也未重新查詢 CI。r1 的完整測試與 CI 紀錄見 `review-p1-r1.md:71`，其受審 SHA 為 `be12886`，不當作本輪 SHA 的新執行結果。本輪修正僅涉及上述測試環境與新增斷言，完整 BDD 結果由綁定 `76e7a84` 的報告及保存產物支持。

**5. 試跑觀察**

初始系統 git 嘗試建立 xcrun 快取而遭唯讀限制拒絕；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成查核，未提升權限。紀錄 worktree 原有未追蹤的 r2 審查輸出及 prompt，本輪未修改。

審查結論：通過