# 驗收規格：Teamwork Workflow 前置唯讀平行探勘（Read-Only Research Swarm）

- 主題：於 `teamwork-workflow` 導入前置唯讀平行探勘調度腳本 `invoke-swarm.sh`（複用 `lib/wf-dispatch.sh` 唯讀／反續接護欄、支援純文字與 JSON 任務清單、受控並行、`exit 5` 降級與 `--synthesize-only` 彙整、多語系 `--help`），銜接 `invoke-planner.sh --research` 與 `check-artifacts.sh research-synthesis`，同步更新規範文件與自動化測試套件
- ID 前綴：SWARM

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | SWARM_S01_1、SWARM_S01_2、SWARM_S03_2、SWARM_S04_2、SWARM_S05_1 |
| 輸入邊界值 | 適用 | SWARM_S01_3（`--dry-run` 零落盤、空任務清單、非正整數 `--max-parallel`） |
| 無效輸入 | 適用 | SWARM_S01_3（缺必填參數、路徑穿越任務 ID）、SWARM_S03_2（缺漏或空子報告）、SWARM_S04_1（未知選項）、SWARM_S04_2（缺章節／空章節 `research-synthesis.md`） |
| 權限不足 | 適用 | SWARM_S02_1、SWARM_S02_2（CLI 入口層與 `agents.d` adapter 層傳入可寫／續接旗標時一律以 exit `4` 阻斷，禁止寫入工作目錄） |
| 外部相依失敗 | 適用 | SWARM_S01_3（缺 `roles.conf` 回傳 exit `2`、缺外部 CLI 回傳 exit `3`）、SWARM_S03_1（`readonly_cli=unverified` 回傳 exit `5` 降級） |
| 重複或併發操作 | 適用 | SWARM_S01_1（`--max-parallel` 併發上限驗證與獨立輸出檔無競爭）、SWARM_S03_1（唯一暫存 prompt 不覆蓋既有檔或 symlink） |
| 狀態轉換 | 適用 | SWARM_S03_1 → SWARM_S03_2（`exit 5` 降級保留獨立 prompt → Host 補齊子報告 → `--synthesize-only` 彙整並驗收通過） |
| 真實入口路徑 | 適用 | SWARM_S04_1、SWARM_S04_2、SWARM_S05_2（透過 `/bin/bash` 真實執行 `invoke-swarm.sh`、`invoke-planner.sh`、`check-artifacts.sh` 與品質門禁／測試套件） |

## 人工例外申請

無。

## 索取清單

無。

## SWARM_S01 平行唯讀探勘與任務清單解析

```gherkin
Scenario: invoke-swarm.sh 依純文字或 JSON 任務清單受控並行派發唯讀子任務並彙整 Research Synthesis
  Given 一份包含多個探勘子任務的純文字或 JSON 任務清單與合法 roles.conf
  When 以 --workdir、--tasks、--output-dir、--output 與 --max-parallel 執行 invoke-swarm.sh
  Then 透過 lib/wf-dispatch.sh 以唯讀模式且不超過並行上限派發子任務，預設套用 fast 等級（支援 lite 覆寫），收集子報告並彙整為通過 check-artifacts.sh 驗證的 research-synthesis.md
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SWARM_S01_1 | 純文字清單與 `--max-parallel 2` 受控並行派發 3 項探勘子任務 | 忽略空行與 `#` 註解解析 3 項任務；透過 mock CLI 計時／鎖檔確認同時執行數不超過 `2` 且確實發生並行；預設套用 `--tier fast`；各子報告寫入 `--output-dir`、彙整產出 `--output` 並通過 `check-artifacts.sh research-synthesis`；成功後清除暫存 prompt、不改動工作目錄並回傳 exit `0` | 正常 | 新增 | integration | fake（於暫存目錄建立 mock CLI 與併發計數檔、純文字清單與暫存 `roles.conf`，以 `/bin/bash` 執行 `invoke-swarm.sh`） |
| SWARM_S01_2 | JSON 任務清單（陣列與 `{"tasks":[...]}` 物件）解析與 `--tier lite` 覆寫 | 正確解析 JSON 陣列與含 `tasks` 鍵之物件並派發所有子任務；傳入 `--tier lite` 時確實以 `lite` 對應模型呼叫 mock CLI；彙整報告含所有子任務章節與證據；執行過程設定 `PYTHONDONTWRITEBYTECODE=1` 不產生 `__pycache__`；回傳 exit `0` | 正常 | 新增 | integration | fake（於暫存目錄建立 JSON 清單與 mock CLI，以 `/bin/bash` 執行 `invoke-swarm.sh --tier lite`） |
| SWARM_S01_3 | `--dry-run` 零落盤預覽與邊界／錯誤輸入與相依缺失退出碼 | `--dry-run` 於無外部 CLI 的乾淨 `PATH` 下回傳 exit `0`、輸出 `[DRY-RUN]` 摘要（含任務數、並行上限、等級、各子任務調度預覽）且不建立 `--output-dir` 或 `--output`；空清單、非正整數 `--max-parallel`、缺必填參數或含 `..`／`/` 路徑穿越字元之任務 ID 回傳 exit `1`；缺 `roles.conf` 回傳 exit `2`；缺外部 CLI 回傳 exit `3` | 邊界 | 新增 | integration | fake（於暫存目錄以乾淨 `PATH` 與各式異常輸入 fixture 呼叫 `invoke-swarm.sh`） |

## SWARM_S02 嚴格唯讀與防續接護欄阻擋

```gherkin
Scenario: 任何可寫旗標或 session 續接參數皆於入口層或派發護欄以 exit 4 阻斷
  Given 使用者於 CLI 傳入可寫／續接參數，或透過自訂 agent adapter 回傳含可寫／續接旗標之命令
  When 執行 invoke-swarm.sh
  Then 立即以 exit 4 阻斷執行，不留下暫存 prompt 且不對工作目錄做任何修改
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SWARM_S02_1 | CLI 入口層直接傳入可寫或續接旗標（`--allow-write`、`--full-auto`、`--yolo`、`--dangerously-skip-permissions`、`--resume`、`--continue`、`--model -bad`） | 任一違規參數皆回傳 exit `4` 且 stderr 含護欄違規錯誤訊息，不啟動子任務亦不建立輸出檔 | 權限 | 新增 | integration | fake（於暫存目錄以違規 CLI 參數呼叫 `invoke-swarm.sh`） |
| SWARM_S02_2 | 自訂 `WORKFLOW_AGENTS_DIR` adapter 夾帶可寫或續接旗標（`--full-auto`、`-s workspace-write`、`--resume`） | `lib/wf-dispatch.sh` 護欄攔截並使 `invoke-swarm.sh` 傳播 exit `4`；清除暫存 prompt 檔；目標 git 工作目錄 `git status --porcelain` 維持空白 | 權限 | 新增 | integration | fake（於暫存目錄建立夾帶違規旗標之假 adapter 並透過 `WORKFLOW_AGENTS_DIR` 注入測試） |

## SWARM_S03 `readonly_cli=unverified`（`exit 5`）降級與 `--synthesize-only` 彙整

```gherkin
Scenario: 目標 Agent 無已驗證唯讀 CLI 時，降級輸出各子任務獨立 prompt 與指引，並支援後續 --synthesize-only 彙整
  Given roles.conf 指向 readonly_cli=unverified 的 Agent，且任務清單含多個探勘子任務
  When 執行 invoke-swarm.sh，待 Host 寫入各子任務輸出後再執行 --synthesize-only
  Then 首輪回傳 exit 5 並為每個子任務保留獨立唯一 prompt 檔與指引；補齊子報告後 --synthesize-only 彙整為合法 research-synthesis.md 並回傳 exit 0
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SWARM_S03_1 | `readonly_cli=unverified` Agent 降級輸出多份獨立 prompt 並保護既有檔與 symlink | 回傳 exit `5`；每個子任務皆產生獨立唯一且非空的 prompt 檔（不覆蓋輸出目錄內既有同名檔案或 symlink 目標）；輸出含每項子任務的 `[HOST-SUBTASK]` prompt 路徑、目標輸出路徑與 `--synthesize-only` 執行指引 | 狀態轉換 | 新增 | integration | fake（於暫存目錄使用 `readonly_cli=unverified` 之設定與預先存在的檔案／symlink 呼叫 `invoke-swarm.sh`） |
| SWARM_S03_2 | `--synthesize-only` 收集子報告產出並驗證 `research-synthesis.md`（含缺檔錯誤攔截） | 當 `--output-dir` 具備所有子任務非空報告時，`--synthesize-only` 彙整產出 `--output`、通過 `check-artifacts.sh research-synthesis` 並回傳 exit `0`；若缺少任一子報告或某子報告為空檔則回傳 exit `1` 且 stderr 指出缺漏任務 | 正常 | 新增 | integration | fake（於暫存目錄寫入完整與缺漏子報告 fixture，呼叫 `invoke-swarm.sh --synthesize-only`） |

## SWARM_S04 多語系 CLI（`--help`）與銜接 `invoke-planner.sh`

```gherkin
Scenario: invoke-swarm.sh 支援 zh-TW 與 en 多語系用法說明，且調研彙整報告可銜接 invoke-planner.sh 與 check-artifacts.sh
  Given 環境變數 WORKFLOW_LANG=zh-TW 或 en，以及一份結構化 research-synthesis.md
  When 執行 invoke-swarm.sh --help、check-artifacts.sh research-synthesis 與 invoke-planner.sh --research
  Then --help 依語系輸出完整旗標說明；check-artifacts.sh 驗證 research-synthesis 結構；invoke-planner.sh --research 將調研彙整報告安全注入 Planner prompt
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SWARM_S04_1 | `invoke-swarm.sh --help` 雙語輸出（`zh-TW` / `en`）與未知選項錯誤輸出 | `WORKFLOW_LANG=zh-TW` 輸出含「用法」不含 `Usage:`、`WORKFLOW_LANG=en` 輸出含 `Usage:` 不含「用法」，兩種語系皆完整列出 `--workdir`、`--tasks`、`--output-dir`、`--output`、`--max-parallel`、`--tier`、`--synthesize-only`、`--dry-run`；傳入 `--unknown-opt` 於 `zh-TW` 下向 stderr 印出含「用法」的訊息並回傳 exit `1` | 入口 | 新增 | integration | fake（以乾淨語系環境變數呼叫 `/bin/bash teamwork-workflow/skill/scripts/invoke-swarm.sh`） |
| SWARM_S04_2 | `check-artifacts.sh research-synthesis` 結構驗證與 `invoke-planner.sh --research` 銜接 | `check-artifacts.sh research-synthesis` 接受含 4 個固定章節且非空的彙整報告、拒絕缺任一章節或章節為空的檔案；`invoke-planner.sh --research <file>` 在 `--dry-run` 輸出 `[DRY-RUN] research:`，實跑時於 Planner prompt 帶入調研報告路徑、行數與「客觀事實與方案選項參考、最終架構決策由 Planner 獨立裁定」指示，且不破壞既有 `--context` 行為 | 正常 | 新增 | integration | fake（於暫存目錄建立合規／缺章節 `research-synthesis.md` 與 mock CLI，執行 `check-artifacts.sh` 與 `invoke-planner.sh`） |

## SWARM_S05 規範文件同步、品質門禁與全套測試驗證

```gherkin
Scenario: teamwork-workflow 核心文件同步補充前置平行探勘規範，且不違反任何品質門禁與既有測試
  Given 更新後的 teamwork-workflow 文件、腳本與測試套件
  When 檢視規範條款並執行 doc-size-gate.sh、check-agent-neutrality.sh、Bash 靜態檢查與既有測試
  Then 文件涵蓋觸發條件、輸入輸出格式、彙整規則與銜接指令，大小與中立性門禁皆通過，且 Bash 3.2 靜態檢查與既有套件全綠
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SWARM_S05_1 | `teamwork-workflow/README.md`、`skill/SKILL.md`、`teamwork-spec.md` 與 `skill/references/artifacts.md` 同步記錄 Swarm Research 並通過文件大小與中立性門禁 | 四份文件涵蓋前置平行探勘之觸發條件、`invoke-swarm.sh` 呼叫與 `exit 5` 降級、輸入任務清單與 `research-synthesis.md` 結構、以及銜接 `invoke-planner.sh --research`；`workflow-qa/doc-size-gate.sh --ci` 與 `workflow-qa/check-agent-neutrality.sh --ci` 皆以 exit `0` 通過 | 正常 | 新增 | integration | fake（直接讀取 repo 規範檔並以 `/bin/bash` 執行兩支 QA 門禁腳本） |
| SWARM_S05_2 | `teamwork-workflow/tests/test-swarm.sh` 納入 `tests/run-all.sh`，且 Bash 3.2 靜態檢查與既有 Teamwork 測試維持全綠 | `invoke-swarm.sh` 與 `test-swarm.sh` 不含 `<<`（here-doc／here-string）；`/bin/bash -n`、`shellcheck -S warning`（若已安裝）、`tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-swarm.sh`、`teamwork-workflow/tests/selftest.sh` 與 `teamwork-workflow/tests/test-entries.sh` 均以 exit `0` 通過，且 `tests/run-all.sh` 已註冊 `teamwork-workflow/tests/test-swarm.sh` | 入口 | 新增 | integration | fake（於 repo 根目錄以 `/bin/bash` 執行靜態檢查與測試腳本） |
