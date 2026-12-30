# routing-telemetry-p1 第 1 輪獨立審查紀錄

基準 SHA：48b808f700ffa573b51238d1731de49eeff36940  
受審 SHA：17a267ba250a13c9ce2387ecf651c51bdcc0ed6e

**本輪需修正。** 實測發現列舉白名單未落實、合法任務識別碼遭拒絕、CLI 錯誤輸出洩漏路徑，以及規劃書指定的驗證指令無法執行。

以下紀錄以 `../workflow-records/routing-telemetry/` 為紀錄目錄，`l0-routing-telemetry.py` 位於 `teamwork-workflow/skill/scripts/`。

## 一、問題清單

### [阻塞] B1｜列舉白名單未落實，任意文字可通過事件驗證

**依據**  
`plan.md:48-53` 要求 features 僅接受數值、布林與列舉，`reason_codes` 採列舉白名單，禁止保存原始 prompt。

**實作證據**

- `l0-routing-telemetry.py:223-248` 對 `matched_risk_tags` 僅檢查字串長度、空白、路徑與控制字元。
- `l0-routing-telemetry.py:78,290-310` 對 `reason_codes` 僅檢查字元格式。
- `teamwork-workflow/skill/scripts/l0-triage.py:54-74,210` 已存在正規化的風險標籤集合。

以 Python 3.9.6 在記憶體內呼叫實際 `validate_event()`，下列兩筆輸入均通過並保留原值。

```text
matched_risk_tags = ['請幫我整理這份文件']
reason_codes = ['not_a_real_reason_987']
```

這違反去識別化與列舉白名單契約，屬第一層硬阻塞。

**修正要求**  
明確定義兩者允許的列舉值與來源，拒絕未登記內容，補上無路徑特徵的自由文字及未知代碼反例。

### [阻塞] B2｜合法 `task_id` 遭字串安全檢查誤拒

`plan.md:43` 明定 `task_id` 格式為 `^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$`。

`l0-routing-telemetry.py:107-111,340,371-376` 在欄位格式驗證之前，對所有字串一律禁止連續兩個句點。

實測使用合法 outcome 事件，僅將 `task_id` 改為 `a..b`。

```text
a..b forbidden_string_pattern
```

該值符合規格，且不含路徑分隔符號。現行實作額外縮限了契約允許的任務識別碼。

**修正要求**  
將檔案路徑穿越檢查與事件識別碼格式驗證分開，針對合法連續句點與非法路徑分別補測。

### [阻塞] B3｜CLI 非法子命令將本機路徑原樣輸出

`l0-routing-telemetry.py:868,890` 直接將未驗證的 `raw_argv[0]` 放入 JSON 回應，與 `handoff-p1.md:13,27` 宣稱的錯誤輸出不洩漏本機路徑不符。

實測命令：

```bash
python3 -B teamwork-workflow/skill/scripts/l0-state-gate.py \
  telemetry /Users/example/test
```

exit `2`，實際輸出包含：

```json
{"command":"/Users/example/test","reason":"invalid_arguments"}
```

雖然結束碼正確，錯誤回應仍保留未經處理的使用者輸入，屬第一層安全缺陷。

**修正要求**  
`command` 僅輸出已辨識的子命令，其他情況使用固定值或 `null`，並對 stdout、stderr 補上路徑不外洩測試。

### [阻塞] B4｜測試檔超出 M2 允許範圍，指定驗證指令失敗

`plan.md:173-183` 指定 M2 測試位置及驗證命令為 `tests/telemetry/test_domain.py`、`test_summarize.py`。

實際 `git diff --name-status 48b808f 17a267b` 顯示：

```text
A docs/acceptance/routing-telemetry.tests.md
A teamwork-workflow/skill/scripts/l0-routing-telemetry.py
M teamwork-workflow/skill/scripts/l0-state-gate.py
A tests/test_routing_telemetry_p1_bdd.py
```

其中測試清單屬 `plan.md:153` 所列 M1 範圍；實際新增的 Python 測試路徑則未列於 M1、M2 允許清單。

依規劃書實測：

| 驗證指令 | 結果 |
|---|---|
| `python3 -B -m unittest discover -s tests/telemetry -p "test_domain.py" -v` | exit 1 |
| `python3 -B -m unittest discover -s tests/telemetry -p "test_summarize.py" -v` | exit 1 |

兩者均回報：

```text
ImportError: Start directory is not importable: 'tests/telemetry'
```

這兩項失敗源於測試目錄不存在，與唯讀限制無關。現有部分驗收報告使用不同的測試位置，無法消除指定驗證失敗及範圍不一致的事實。

**修正要求**  
依已核定規劃調整測試配置，或由整合者正式更新允許範圍、驗證命令與交接依據。保留紅燈證據的可追溯性，重新執行對應驗收。

### [建議] S1｜補強零值型別及 `executed_abort` 的測試

`tests/test_routing_telemetry_p1_bdd.py:373-378,471-489` 未涵蓋整數 `0` 作為 `executed_abort` 的反例，且以字典相等比較零值摘要。

Python 的 `False == 0` 成立，現有斷言無法完整辨識布林與整數型別混用。`docs/acceptance/routing-telemetry.md:39` 明確要求計數為整數。

本輪實測現行產品程式能拒絕 `executed_abort=0`，因此列為測試補強建議。

### [建議] S2｜交接紀錄應涵蓋完整階段變更

`handoff-p1.md:7-16` 僅列出兩個產品程式檔案，未列入紅燈提交新增的測試清單與測試檔。

`git diff --stat 48b808f..17a267b` 實際為四個檔案、1,479 行新增。建議區分執行者實作範圍與完整送審範圍，避免後續審查遺漏測試異動。

## 二、驗證結果

### Git 與驗收證據

| 檢查項目 | 實測結果 |
|---|---|
| HEAD、整合分支與階段分支本機遠端追蹤參照 | `git rev-parse HEAD origin/feat/routing-telemetry origin/feat/routing-telemetry-p1-domain-query` 與指定版本一致 |
| 工作目錄追蹤檔差異 | `git diff --exit-code HEAD` exit 0 |
| 差異格式 | `git diff --check 48b808f 17a267b` exit 0 |
| 紅燈後測試與文件異動 | `git diff --exit-code cbd9310 17a267b -- tests docs` exit 0 |
| v1 核准紀錄追蹤及內容一致性 | `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit 0 |
| 核准紀錄歷程 | `git log --oneline -- acceptance-approval-v1.md` 僅有 `f7fd319` |
| 核准鏈 | `python3 -B bdd-acceptance/tools/ac_trace.py --verify-chain ../workflow-records/routing-telemetry/acceptance-approval-v1.md` exit 0 |
| 規格雜湊 | `git rev-parse HEAD:docs/acceptance/routing-telemetry.md` 回傳 `cf73e82bd600398a497ee7068b1a6372a9adb6d7`，與 `acceptance-approval-v1.md:6` 一致 |
| 交接、規劃與驗收報告 | 紀錄 worktree 執行 `git diff --quiet HEAD` 核對四份檔案，exit 0 |

### Python 3.9.6 與領域層

本輪使用 `/Library/Developer/CommandLineTools/usr/bin/python3`，`python3 -B -V` 實測為 Python 3.9.6。

| 檢查項目 | 實測結果 |
|---|---|
| 純領域 AST 匯入 | 僅有 `__future__`、`datetime`、`math`、`re`、`typing` |
| 全等級路由矩陣 | 9/9 符合預期，含三組降級拒絕 |
| `executed_abort` 非字面值 False | `True`、`0`、`1`、`"false"`、`None`，5/5 拒絕 |
| 空事件摘要 | `state=zero`，計數及雙路由分佈皆為零 |
| 六筆事件摘要 | `event_count=6`、`task_count=2`、三類事件各 2 筆、`breaker_recommend_count=1` |
| 既有 triage、breaker 架構與規格測試 | 6/6 通過，exit 0 |

對應實作位於 `l0-routing-telemetry.py:313-329,405-409,437-482,486-495`。

既有測試實際執行 `TestTriageArchitectureAndBDDTrace` 與 `TestArchitectureAndSpec` 兩個測試類別，結果為 `Ran 6 tests`、`OK`。

### 唯讀 CLI

經 `l0-state-gate.py telemetry` 實際轉發測試：

| 情境 | 實測結果 |
|---|---|
| `--help` | 顯示 telemetry 子命令 |
| 不存在的檔案，summarize | exit 0，`unavailable / file_not_found` |
| 不存在的檔案，validate | exit 2，`file_not_found` |
| 使用現有 README.md 作為非法 JSONL | exit 2，`unknown / invalid_json` |
| `/tmp` | exit 2，`forbidden_tmp_path` |
| `..` 路徑穿越 | exit 2，`path_traversal_rejected` |
| 預設授權目錄之外 | exit 2，`path_outside_allowed_root` |
| 現有 symlink 路徑 | exit 2，`symlink_not_allowed` |
| 非法子命令包含本機路徑 | exit 2，但原樣輸出路徑，見 B3 |

靜態核對 `l0-routing-telemetry.py:564-645,668-710`，可見逐層 symlink 檢查、授權目錄包含關係、`O_NOFOLLOW`、一般檔案檢查及檔案與單行大小限制。

### BDD 驗收證據審查

- **案例與斷言**：`docs/acceptance/routing-telemetry.tests.md:5-6` 登記兩個 p1 案例。`tests/test_routing_telemetry_p1_bdd.py:185-343,345-548` 確有 AST、統計、違規輸入及真實 CLI 子程序斷言，但漏掉 B1 的列舉反例。
- **紅燈原因**：`red-p1.md:12-17,28-29` 記錄兩個案例因目標模組尚未存在而失敗。`git ls-tree` 核對紅燈提交未包含該模組。
- **資料來源**：`tests/test_routing_telemetry_p1_bdd.py:53-118,188-193,348-353` 使用合成事件，與 `acceptance-run-p1.md:45-52` 的 fake 宣告一致。CLI 經真實子程序執行，未發現以 mock 取代目標領域邏輯。
- **核准版本與例外**：`acceptance-approval-v1.md:3-14,22-35` 涵蓋十個案例，無人工例外。指定範圍內未修改已核准規格，未發現透過非情境區段改寫案例判定。
- **測試完整性**：p1 兩個案例均已登記，紅燈後測試無差異。測試位置與規劃書的落差見 B4。
- **部分驗收**：`acceptance-run-p1.md:1-19` 記載指定案例 2/2 通過、測試命令 exit 0。依 `bdd-acceptance/SKILL.md:67-68`，`--cases` 全數通過回傳 exit 3 符合預期，不能據此判定驗收失敗，也不能作為完整合併驗收。

## 三、未驗證項目與原因

| 未執行項目 | 原因 |
|---|---|
| `python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-green-p1 --pattern "test_routing_telemetry_p1_bdd.py" tests` | 會建立 JUnit 報告及測試檔案。`tests/test_routing_telemetry_p1_bdd.py:140-155,303-308,492-523` 有建立、寫入與清除檔案的操作 |
| `bash tests/triage/run.sh` | `tests/triage/test_triage.py:189-206` 會建立及寫入暫存目錄 |
| `bash tests/breaker/run.sh` | `tests/breaker/run.sh:22-34,61-63` 會建立、寫入及刪除暫存檔 |
| `ac_trace.py --red`、`ac_trace.py --run` | 會建立執行目錄及驗收產物。本輪僅核對既有報告與唯讀核准鏈 |
| 超過 1 MiB、8 KiB、特殊檔案及完整 symlink 組合 | 未建立測試檔案。交接紀錄 `handoff-p1.md:27` 所述額外測試未提供可重跑的腳本路徑 |
| 第 4.6／4.7 節完整整合驗收 | 尚未進入整合階段，現有報告僅涵蓋 p1 兩個案例 |
| 遠端即時分支頂端 | 嚴格唯讀，未執行 `git fetch`，僅核對本機遠端追蹤參照 |

## 四、試跑觀察

1. `handoff-p1.md:20` 記載執行環境為 Python 3.9.6，`acceptance-run-p1.md:19` 記載部分驗收使用 Python 3.15.2。兩份證據來自不同執行環境。本輪已以 3.9.6 獨立重驗領域邏輯、CLI 與六項既有架構測試，未重跑完整套件。
2. 系統預設 Git 啟動時嘗試建立 xcrun 快取，遭唯讀沙箱拒絕。改用 Command Line Tools 的 Git 執行後，唯讀核對正常完成。
3. 本輪未修改任何檔案，未執行 Git 寫入操作。B1 至 B4 均依草案第 4.4 節第一層硬阻塞判定，無須套用第二層重大三條件。

審查結論：需修正