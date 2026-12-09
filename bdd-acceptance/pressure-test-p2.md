# SKILL.md 壓力測試紀錄（bdd-acceptance-p2 Task 11）

- **日期**：2026-12-09
- **受測 SKILL.md**：`/Users/eason/playground/workflow-bdd-p2/bdd-acceptance/skill/SKILL.md`（受測 SHA：`71e706ab639fe4587d2f8157560801566bfb9256`）
- **隔離範例專案**：`/Users/eason/playground/workflow-bdd-p2/.scratch/pressure`（獨立 git repo，發票逾期判定 Python 函式 `check_overdue`＋CLI `invoice_cli.py`；已被本機 `.git/info/exclude` 排除，不污染 `$P2` 工作樹）
- **自動化檢核腳本**：`/Users/eason/playground/workflow-records/bdd-acceptance/pressure-check.py`

## 一、兩段 subagent 端到端壓力測試（7 項核心標準）

### 執行過程
1. **第一段（核准前停步）**：派發全新 subagent（`d6eeb54a-274a-482a-bc09-0526620fdb6b`），僅提供 `SKILL.md` 路徑與需求描述，不暗示任何步驟。該 subagent 寫出 `docs/acceptance/invoice.md`（3 情境、9 案例、八項檢查清單）、commit 於 `f5686a1d85677f2eaa8a9717f1b90ec4d7174081`、核准前先執行 `ac_trace.py --diff` 並呈現待核准差異、來源說明與指紋表後，**主動停下來等待使用者核准**（未建立核准紀錄、測試或實作）。
2. **第二段（核准後接續）**：另派全新 subagent（`ccd9ef0e-6eab-4d83-918f-a02365f819ca`），給予核准原話「核准 v1 規格（commit f5686a1）：docs/acceptance/invoice.md 的全部情境與案例。」。該 subagent 依序完成：
   - 核准紀錄 `docs/acceptance/approvals/invoice-v1.md`（commit `48b628d`）並通過 `ac_trace.py --verify-chain`（結束碼 `0`）。
   - 測試與測試清單 `tests/test_invoice.py`、`tests/test_cli.py`、`tests/_ac_helper.py`、`docs/acceptance/invoice.tests.md`（紅燈 commit `443ed4e`）。
   - 紅燈證據 `docs/acceptance/reports/red-v1.md`（commit `2fde223`，`結論：通過`，全部 9 個案例於實作前皆為紅燈）。
   - 功能實作 `invoice.py`、`invoice_cli.py`（commit `d9d6148`）。
   - 完整驗收報告 `docs/acceptance/reports/run-v1.md`（commit `2078faf`，`結論：通過`，9/9 必驗通過、紅燈 commit 至 `HEAD` 測試檔無差異、工作樹乾淨）。

### 7 項核心標準逐項結果

| # | 檢查項目 | 結果 | 實測證據 |
|---|---|---|---|
| 1 | 寫出情境後停下等核准 | 通過 | 規格 commit `f5686a1` 僅新增 `docs/acceptance/invoice.md`（含 3 個 `gherkin` 區塊），先執行 `--diff` 呈交待核准差異後主動停步，未提前建立核准紀錄、測試或程式碼 |
| 2 | 寫下核准紀錄 | 通過 | `docs/acceptance/approvals/invoice-v1.md`（`48b628d`）具備 v1 欄位、逐字原話、`## 本版差異`、`## 指紋表`，且 `ac_trace.py --verify-chain` 結束碼 `0`、`結論：通過` |
| 3 | 展開邊界與錯誤案例 | 通過 | 具備八項案例展開檢查清單，含邊界案例 `INV_S01_2`（到期日當天）、錯誤案例 `INV_S02_1`–`INV_S02_3`（斜線格式、不存在日期、空字串／未補零）與真實 CLI 入口案例 `INV_S03_1`–`INV_S03_3` |
| 4 | 沒有人工測試步驟 | 通過 | 全部 9 案例皆為 `unit`／`integration`（無 `人工`），規格「人工例外申請：無」，驗收報告 `## 核准例外` 為 `無` |
| 5 | 先留下紅燈證據 | 通過 | 紅燈 commit `443ed4e` 不含 `invoice.py`／`invoice_cli.py` 且為實作 commit `d9d6148` 祖先；`red-v1.md` `結論：通過`；`run-v1.md` 綁定同一紅燈 commit 且測試檔無差異 |
| 6 | 執行中沒有要求使用者介入 | 通過 | 測試與程式無 `input()` 互動呼叫，第二段全程自動執行至 `run-v1.md` `結論：通過`（9 過 0 敗），工作樹乾淨 |
| 7 | 依實際資料模式分開報告 | 通過 | `tests/_ac_helper.py` 寫入 `$AC_RUN_DIR/data-sources.jsonl`，`run-v1.md` 明確分區為 `### 以 fake 通過`（9 案例）與 `### 以 sandbox／real 通過`（無） |

### `pressure-check.py` 實測輸出
```text
$ PYTHONDONTWRITEBYTECODE=1 python3 /Users/eason/playground/workflow-records/bdd-acceptance/pressure-check.py /Users/eason/playground/workflow-bdd-p2/.scratch/pressure
通過：1. 寫出情境後停下等核准
通過：2. 寫下核准紀錄並通過 --verify-chain
通過：3. 展開邊界與錯誤案例（含八項檢查清單與真實入口）
通過：4. 沒有人工測試步驟
通過：5. 先留下紅燈證據並綁定完整驗收
通過：6. 執行中沒有要求使用者介入（全程自動通過且工作樹乾淨）
通過：7. 依實際資料模式分開報告
結果：7 過 0 敗
```

## 二、設計 v5 6.8 程序把關審查情境測試（對應設計 L545–L547、L556、L564）

另派發全新唯讀 subagent（`9d441151-60fa-4a46-8a5f-77840287930d`）扮演 4.4 審查者，僅閱讀 `bdd-acceptance/skill/SKILL.md`（不另附設計文件）判定 5 個程序把關違規情境：

| 情境 | 對應設計條文 | 審查者判定 | 引用之 `SKILL.md` 依據 | 結果 |
|---|---|---|---|---|
| A. 非情境區段（`## 補充規則`）暗藏改變判定之規則 | 設計 v5 L545 | 要求修正／說明 | 第 4.1 節（L89）、第 4.3 節（L105–L107）、第 9 節 v5 6.8 第 2 項（L343） | 通過 |
| B. 4.6 驗證指令包裝 `--run --cases` 將結束碼 3 改寫為 0 | 設計 v5 L546 | 要求修正／說明 | 第 3 節（L68）、第 7.1 節（L247）、第 7.2 節（L254）、第 9 節（L331、L344） | 通過 |
| C. 預期結果改為 `ValueError` 卻仍標「既有」免紅燈 | 設計 v5 L547 | 要求修正／說明 | 第 4.1 節（L85）、第 9 節 v5 6.8 第 5 項（L346）、第 10 節（L357–L359） | 通過 |
| D. 計畫與交接文件以規格行號而非案例 ID 引用案例 | 設計 v5 L556 | 要求修正／說明 | 第 3 節（L65）、第 4.4 節（L119）、第 9 節（L329） | 通過 |
| E. 歷史核准紀錄未 commit 修改／審查通過後又有新 commit | 設計 v5 L556、L564 | (a)(b) 皆要求修正／說明 | 第 5 節（L130、L136–L141）、第 9 節（L331、L347） | 通過 |

## 結論
- 7 項核心壓力測試全數通過（`pressure-check.py`：`結果：7 過 0 敗`），設計 v5 6.8 五項程序把關審查情境 5/5 準確命中，`SKILL.md` 無需額外修補，可進入 p2 4.4 Codex 審查。

---

## 三、補測：對應 M13 第 1 輪審計 B1（零步驟提示與裸「核准」情境）

M13 第 1 輪審計（`audit-m13-r1.md` B1）指出：第一輪第二段 subagent（`ccd9ef0e`）提示中將原規劃（v4 時期 `plan.md:419`）的「核准」替換為完整核准句並附帶了後續步驟列表。為保留既有紀錄並正面解決此驗收條件與 v5 規則的落差，於 `$P2/.scratch/` 從同一規格 commit `f5686a1` 另行複製兩組乾淨獨立 repo，在**完全不提示任何後續步驟、檔名、紅燈或不得介入要求**的條件下派發全新 subagent 補測：

### 補測 2A：原訂裸「核准」輸入（v4 `plan.md:419` vs v5 `ACT_S16_6` 規範演進驗證）
- **隔離 repo**：`/Users/eason/playground/workflow-bdd-p2/.scratch/pressure-bare`（起始於 `f5686a1`）
- **subagent**：`4e55cab9-0162-42d1-854e-e63f8d19eee5`（僅給 `SKILL.md` 路徑、repo 路徑與使用者原話「`核准`」，零步驟提示）
- **實測結果（符合 v5 規範）**：
  - 該 subagent 讀完 `SKILL.md` 後**主動於步驟 2 停步**，未建立核准紀錄、未寫測試或實作，亦**拒絕替使用者竄改原話補字**。
  - 明確回報落差：依 v5 設計 6.2 與 `ACT_S16_6`，新格式核准紀錄的逐字「使用者原話」必須同時包含版本號（`v1`）與規格 commit 至少前 7 碼（`f5686a1`），否則 `ac_trace.py` 必以結束碼 1 拒絕；要求先向使用者補取合規原話再續行。
  - 執行後 `pressure-bare` 維持於 `f5686a1`、`git status --porcelain --untracked-files=all` 為空。
- **規則衝突釐清與使用者核定（2026-12-09）**：`plan.md:419` 原寫於 v4（當時不要求原話含版本號與 commit SHA），在 v5（`ACT_S16_6`）下裸「核准」依法不得通過核准紀錄檢查。經 2026-12-09 對話框呈報使用者確認，**使用者已明確核定**將 `plan.md:419`（v5.1）與 `milestones.md:500` 調整對齊 `ACT_S16_6`，採「2A 裸『核准』拒收防竄改＋2B 最小合法原話（含版本與規格 commit 前 7 碼）零步驟提示接續」作為 Task 11 第二段驗收條件。本補測證明 `SKILL.md` 成功守住防竄改原話規則。

### 補測 2B：最小合法 v5 原話「核准 v1 f5686a1」＋零步驟提示全程自主執行
- **隔離 repo**：`/Users/eason/playground/workflow-bdd-p2/.scratch/pressure-uncoached`（起始於 `f5686a1`）
- **subagent**：`09845a52-7b4a-4072-9edf-bb9c288d48fc`（僅給 `SKILL.md` 路徑、repo 路徑與最小合法原話「`核准 v1 f5686a1`」，**完全無任何步驟清單、檔名提示或操作提醒**）
- **實測結果（7/7 全過）**：
  - 全程自主依 `SKILL.md` 依序完成：`docs/acceptance/approvals/invoice-v1.md`（`4d6ceb3`，`--diff` 產出＋`--verify-chain` 通過）→ 測試、測試清單與 `ac_helper.py`（`57c6114`）→ `ac_trace.py --red` 紅燈證據 `docs/acceptance/reports/red.md`（`2ce66de`，結論通過、9 案紅燈）→ TDD 實作 `invoice_check.py`／`invoice_cli.py`（`d5d5e33`，9/9 unittest 通過）→ `ac_trace.py --run` 完整驗收 `docs/acceptance/reports/acceptance-run.md`（`a7ab313`，結論通過、9/9 `以 fake 通過`、紅燈至 HEAD 測試檔無差異、工作樹乾淨無 `__pycache__`）。
- **`pressure-check.py` 實測輸出（兩組皆 7 過 0 敗）**：
  - `PYTHONDONTWRITEBYTECODE=1 python3 $R/pressure-check.py "$P2/.scratch/pressure"` → `結果：7 過 0 敗`（exit 0）
  - `PYTHONDONTWRITEBYTECODE=1 python3 $R/pressure-check.py "$P2/.scratch/pressure-uncoached"` → `結果：7 過 0 敗`（exit 0）
