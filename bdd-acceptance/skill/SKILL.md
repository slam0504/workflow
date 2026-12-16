---
name: bdd-acceptance
description: >
  以行為影響判定是否套用 BDD 驗收流程：新增或修改功能、修 bug，或任何改變使用者可見行為、權限、路由、資料正確性或對外介面（含設定檔）的變更時使用；
  判斷不了是否影響行為時視為有影響。純文件、註解、格式調整、行為不變重構、拋棄式 spike 或使用者明確要求省略時可跳過。
  涵蓋規格撰寫與核准、案例指紋與 --diff／--verify-chain、測試清單與紅燈證據、ac_trace.py 完整驗收與報告解讀，以及與 git-branch-workflow 的銜接。
  透過根目錄 `install.sh` 安裝後，依目前 AI Agent 的 skill 呼叫方式觸發。
---

# bdd-acceptance

建立從 BDD 規格到自動化驗收的單一可追溯鏈：

> 驗收規格（commit）→ `--diff` 產待核准差異與指紋表 → 呈交核准與核准紀錄（`--verify-chain`）→ 測試清單與紅燈證據（`--red`）→ TDD 實作 → 完整驗收報告（`--run`）

模板與工具路徑（相對於本檔所在目錄 `bdd-acceptance/skill/`）：
- 驗收規格模板：`../templates/acceptance-spec.md`
- 核准紀錄模板：`../templates/approval.md`
- 測試清單模板：`../templates/test-manifest.md`
- 核對腳本：`../tools/ac_trace.py`（及 Python 標準函式庫 `unittest` runner：`../tools/junit_runner.py`）

---

## 1. 適用與省略（觸發條件）

依**行為影響**判定，不依檔案類型：

- **適用**：
  - 新增或修改功能、修正 bug。
  - 任何會改變使用者可見行為、權限、路由、資料正確性或對外介面的修改，**包含設定檔**（例如權限設定、路由表、feature flag）。
  - 使用者明確提到 BDD、驗收情境、Gherkin 或驗收測試。
  - **判斷不了是否影響行為時，一律視為有影響**。
- **可省略**：
  - 不影響行為的修改：純文件、註解、格式調整、改名但行為不變的重構（重構仍須讓既有測試全數通過）。
  - 使用者同意的拋棄式 spike。
  - 使用者明確要求不走此流程。

---

## 2. 操作前提（Python 執行環境）

所有執行 `ac_trace.py`、`junit_runner.py` 與受測測試的入口，**必須以環境變數設定 `PYTHONDONTWRITEBYTECODE=1`**，讓子程序（`ac_trace.py` → `--cmd` shell → test runner → 受測測試）全程繼承：

- **禁止用 `python3 -B` 代替**：`-B` 只作用在該行程本身，不會傳給子程序，仍會寫出 `__pycache__` 導致工作目錄不乾淨。
- 各 Shell 寫法：
  - **POSIX（bash／zsh）**：在指令前加前綴 `PYTHONDONTWRITEBYTECODE=1 python3 ...`，或在同一個 shell 先執行 `export PYTHONDONTWRITEBYTECODE=1`。
  - **Windows PowerShell**：`$env:PYTHONDONTWRITEBYTECODE = "1"`（設定後在同一個主控台執行指令）。
  - **Windows cmd.exe**：`set PYTHONDONTWRITEBYTECODE=1`（設定後在同一個主控台執行指令）。
- **既有快取與乾淨檢查**：
  - `PYTHONDONTWRITEBYTECODE=1` 只防止產生新的 `.pyc`／`__pycache__`，**不會清除既有快取**。
  - 執行正式證據（`--red`、`--run`、`--regression`、`--cases`）前，`git status --porcelain --untracked-files=all` **必須為空**；不為空就停止並回報，不得當成正式證據。
  - **禁止**新增 `.gitignore`、**禁止**把 `__pycache__/` 加進 `.git/info/exclude`、**禁止**在腳本內自動清理未追蹤檔。（註：`.scratch/` 若未被 `.gitignore` 涵蓋，`ac_trace.py` 執行測試時僅會將 `.scratch/` 寫入本機 `.git/info/exclude`，不修改追蹤中檔案。）

---

## 3. 流程六步

1. **撰寫驗收規格**：依 `../templates/acceptance-spec.md` 寫定 `docs/acceptance/<topic>.md`（專案已有慣例時沿用），含情境（Gherkin）、案例與預期結果、八項案例展開檢查清單、資料計畫、索取清單、人工例外申請。
2. **commit 規格 → 產待核准差異 → 呈交並【停下來等使用者核准】→ 完成核准紀錄 → 逐版核對**：
   - 先 commit 規格（走 `git-branch-workflow` 時必須 commit 在整合分支 `feat/<topic>`）。
   - 核准前執行 `ac_trace.py --diff`（`v2` 起帶 `--prev <上一版核准紀錄>`）產出待核准的「本版差異」與「指紋表」（v5 規範：行為狀態為「既有」且被修改的案例會標為 `修改（既有，不要求紅燈）`）。
   - 連同差異清單（含每筆區段變動、「修改（既有，不要求紅燈）」標記）、各變動「來源」說明與「核准範圍」摘要呈交使用者，並**停下來等使用者核准**，不得自行代為核准或先展開測試與實作。
   - 依 `../templates/approval.md` 與使用者原話完成核准紀錄（貼入 `--diff` 產出的「本版差異」與「指紋表」，填入「核准日期」、逐字記錄含版本號與規格 commit 至少前 7 碼的「使用者原話」、補齊「來源」欄與同步「核准範圍」）。走 `git-branch-workflow` 時放紀錄分支 `<topic>/acceptance-approval-v<N>.md`，否則放 `docs/acceptance/approvals/<topic>-v<N>.md`。
   - 執行 `ac_trace.py --verify-chain` 從 `v1` 核對歷史鏈到最新版。
3. **規劃（`writing-plans`）**：每個 task 標明要讓哪些案例 ID 由紅轉綠；**文件之間引用案例一律用案例 ID，不用行號**。
4. **逐案例／逐批案例建立紅燈證據**：撰寫測試並登記至測試清單（`docs/acceptance/<topic>.tests.md`，依 `../templates/test-manifest.md`）→ commit（若走多階段 `git-branch-workflow`，此紅燈前測試 commit 必須於最後連續 trailer 段附上 `Phase: <topic>-p<N>`）→ 執行 `ac_trace.py --red <案例 ID...>`（多階段應搭配 `--phase <topic>-p<N>` 強制檢核）留下紅燈證據。
5. **TDD 實作**：實作並 commit → 開發中可用 `ac_trace.py --run --cases <ID...>` 部分驗收（指定案例全過時結束碼為 `3`，非 `0`）。重複步驟 4–5 至全部案例完成。
6. **完整驗收**：執行 `ac_trace.py --run`（**不帶 `--cases`、`--regression`**），加上 `ac_trace.py --verify-chain` 核對歷史鏈，留下綠燈報告。

---

## 4. 規格寫法與 ID 規則

依 `../templates/acceptance-spec.md` 撰寫，並遵守 `ac_trace.py` 實際解析規則：

### 4.1 區段與案例解析規則
- 開頭必含 `- ID 前綴：<PREFIX>`（2 至 6 個大寫英數字，專案內唯一；取第一個不在 fenced code block 內的符合行）。核准狀態不寫在規格內。
- 區段以不在 fenced code block 內的二級標題（`## ...`）切分；第一個二級標題之前為「開頭」區段。
- **情境區段**（`## <PREFIX>_S<兩位數>` 或 `## <PREFIX>_S<兩位數> <標題>`）：
  - 每個情境區段**必含至少一個 Gherkin 區塊（````gherkin`）與至少一列案例**（缺任一項為格式錯誤，結束碼 `2`；移除情境最後一個案例時連同情境區段一起移除）。
  - 同一情境 ID 不可重複；案例 ID 的情境編號須與所在情境區段一致；同一案例 ID 不可重複。
- **只有情境區段內的表格列才算案例**：
  - 案例列為情境區段內第一欄（去半形空格、Tab 與成對反引號）符合 `<PREFIX>_S<兩位數>_<流水號>` 的 Markdown 表格列。
  - 欄位依序為：`案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫`。
  - 類型：`正常`／`邊界`／`錯誤`／`權限`／`入口`；行為狀態：`新增`（須紅燈證據）或 `既有`（補測已存在行為，不得事後把新增行為改標「既有」）；自動化手段：`unit`／`integration`／`API`／`瀏覽器自動化`／`人工`；資料計畫：`fake`／`sandbox`／`real` 開頭並說明模擬方式或無法模擬原因。
- **非情境區段**：
  - 名稱不可重複，且非開頭區段不可取名為「開頭」。
  - 情境區段以外以案例 ID 開頭的表格列**不被當成案例**，屬於該區段內容，因此「人工例外申請」與「索取清單」可用表格。
  - **非情境區段不可放會改變案例判定的規則**（說明資料、檢查清單、索取清單、人工例外申請除外）；改變「怎樣算通過」的規則只能寫在情境、案例列或「共同約定」。

### 4.2 檢查清單、索取清單、人工例外申請
- **八項案例展開檢查清單**（逐項判斷適用與否，不適用須寫原因）：
  1. 正常流程
  2. 輸入邊界值
  3. 無效輸入
  4. 權限不足
  5. 外部相依失敗
  6. 重複或併發操作
  7. 狀態轉換
  8. 真實入口路徑（CLI、HTTP 或 UI 入口至少一條端到端測試）
- **索取清單**：彙整資料計畫為 `sandbox` 或 `real` 的案例，列出要什麼、格式、為什麼無法模擬、用在哪些案例、提供方式（環境變數名稱或機密設定位置）。**索取清單在測試展開前一次問完；機密不寫入 repo；測試執行中不要求使用者介入**。
- **人工例外申請**：自動化手段為「人工」的案例可用表格（或條列）申請，須寫明三件事：**無法自動化的原因、已試過的手段、剩餘風險**，並經使用者於核准紀錄逐項接受才成立。

### 4.3 指紋與四項正規化封閉清單
- **案例指紋**由三項輸入組成：(1) `## 共同約定` 區段內容（無此區段時為空）、(2) 所在情境區段中除其他案例列以外的全部內容（標題、Gherkin 區塊、表頭列、其他文字）、(3) 案例自己那一列。
- **`## 共同約定` 變動會改變全部案例指紋**：實作後修改共同約定會讓全部案例需重新核准且多數留不了新紅燈，能寫成新情境、新案例的約定勿放進「共同約定」。
- 其餘非情境區段各自計算區段指紋：變動須重新核准，但不影響案例指紋與既有紅燈證據；同情境增減或調換其他案例列不影響其餘案例指紋。
- **四項正規化封閉清單**（不得多做任何一項；其餘任何看得到的字元變動皆改變指紋）：
  1. **換行形式僅限 LF 與 CRLF**（單獨的 CR、`U+2028`、`U+2029`、`U+0085`、垂直定位 `U+000B`、換頁 `U+000C` 等屬內容）。
  2. **表格欄位前後的半形空格（`U+0020`）與 Tab（`U+0009`）**（全形空白 `U+3000`、不換行空白 `U+00A0` 等屬內容）。
  3. **區段結尾的空白行**（空字串或只含半形空格與 Tab 的行；區段中間與 fenced code block 內的空白行照算）。
  4. **檔案開頭的 BOM**（UTF-8 `utf-8-sig` 解碼）。

### 4.4 ID 規則
- **ID 發出後不重編**；修改案例內容時保留原 ID。
- **已作廢的案例 ID 與案例全作廢的情境 ID 不可重用**（以前一版指紋表為基準）。
- **新增案例流水號必大於前一版同情境出現過的最大流水號**（含已作廢號碼；新情境下的案例無下限，彼此不重複即可）。
- **新增情境編號必大於前一版出現過的最大情境編號**。
- **文件之間引用案例一律用案例 ID，不用行號**。

---

## 5. 核准紀錄與逐版核對

依 `../templates/approval.md` 填寫：

- **九個欄位**：
  - 基本七個（`v1` 起皆必填）：`版本`（`v<正整數>`）、`規格路徑`、`規格 commit`（40 碼十六進位 SHA，且須為 `HEAD` 的祖先）、`規格雜湊`（`git hash-object <規格檔>` 輸出）、`核准日期`、`使用者原話`、`核准範圍`。
  - `v2` 起另必填兩個：`前一版`（`v<N-1>`）、`前一版雜湊`（前一版核准紀錄檔的 `git hash-object` 40 碼 SHA）。
- **規格雜湊僅供追溯，不用於判定**：判定依據為指紋表與從 `規格 commit` 重算的指紋。規格內容有任何變動（含錯字），都必須建立 `v<N+1>` 重新核准並保留舊紀錄。
- **使用者原話**：逐字記錄，須包含**版本號**（如 `v2`）與**規格 commit 至少前 7 碼**（僅舊格式 `v1` 豁免版本號檢查）。
- **核准前先執行 `--diff` 並呈交（嚴禁手填「本版差異」與「指紋表」）**：必須在送請使用者核准前對已 commit 的規格執行 `ac_trace.py --diff`（`v2` 起帶 `--prev`），連同差異清單（含每筆區段變動、「修改（既有，不要求紅燈）」標記）、來源說明與核准範圍摘要呈交使用者；待使用者核准後再將 `--diff` 產出的兩節原樣貼入紀錄檔，填入「核准日期」、逐字「使用者原話」、補填「來源」欄與同步「核准範圍」，最後執行 `--verify-chain` 核對歷史鏈。
- **接受的例外**：例外種類只接受 `人工` 與 `延後驗證`。**例外只豁免缺測試、未執行、skip 與該案例的紅燈證據要求，不豁免實際失敗**（實際執行失敗或測試指令結束碼非 0 一律失敗）。撤銷例外＝在新版紀錄移除該列，立即恢復全部規則含紅燈證據。
- **逐版核對時機與前提**：
  - 時機：(1) 每次依使用者核准完成並 commit 新核准紀錄後、送 4.4 審查前；(2) 4.6／4.7 合併驗證前。
  - 先於**紀錄 worktree**確認從 `v1` 到最新版的每一份輸入紀錄檔皆位於該紀錄目錄內，且通過：
    ```bash
    git ls-files --error-unmatch -- <核准紀錄檔...>
    git diff --quiet HEAD -- <核准紀錄檔...>
    ```
  - 再執行 `ac_trace.py --verify-chain <v1> <v2> ... <vN>`。

---

## 6. 測試寫法規則

### 6.1 命名、登記與註解
- **測試名稱必須包含案例 ID**（比對規則：ID 前不可緊接大寫英數字 `A-Z0-9`，後不可緊接數字 `0-9`，允許 `testINV_...`、避免 `XINV_` 或 `INV_S03_1` 誤配 `INV_S03_12`）：
  - **pytest**：`test_INV_S03_2_rejects_overdue`
  - **PHPUnit**：`testINV_S03_2RejectsOverdue`
  - **Jest**：`it('INV_S03_2 rejects overdue', ...)`
  - **Go**：`TestINV_S03_2_RejectsOverdue`
- **登記測試清單**（`docs/acceptance/<topic>.tests.md`）：每列為 `案例 ID | 測試識別 | 原始檔`（`<classname>::<name>`，以第一個 `::` 切開；原始檔為相對於 git toplevel 路徑）。
  - 一個測試涵蓋多個案例時每個案例各列一行；一個案例有多個測試時每個測試各列一行；`人工` 案例不列。
  - 測試名稱含案例 ID 卻未登記（`未登記`）、同一 `classname::name` 重複出現（參數化測試須產生不同名稱）、清單有規格不存在的 ID（`孤兒 ID`），皆判定失敗。
- **關鍵斷言標記**：在測試程式碼以註解 `AC-ASSERT: <案例 ID> <一句話>` 標出關鍵斷言（腳本擷取行號與該行內容，未標時報告顯示 `缺少關鍵斷言標記`）。
- **skip 規則**：缺少外部資料或權限時使用框架 skip，訊息寫 `AC-MISSING: <缺什麼>`（未寫原因時報告標 `原因未說明`）。
- **環境與資料隔離**：測試資料由測試自建自清，不依賴本機既有狀態；執行中不要求使用者介入；驗收報告的執行資訊載明支援環境與前置條件。

### 6.2 `data-sources.jsonl` helper 範例
測試執行時由測試將實際使用的資料模式寫入 `$AC_RUN_DIR/data-sources.jsonl`（每行一個 JSON 物件，含 `case`、`test`、`mode`、`detail`；未設定 `AC_RUN_DIR` 時略過）。模式為 `fake`、`sandbox` 或 `real`，須與規格「資料計畫」一致。多個案例共用同一支測試時，請為每組 `case` 與 `test` 分別記錄實際模式。

**Python（標準函式庫）**：
```python
import json, os
from pathlib import Path

def record_data_source(case_id: str, test_id: str, mode: str, detail: str) -> None:
    run_dir = os.environ.get("AC_RUN_DIR")
    if not run_dir:
        return
    row = {"case": case_id, "test": test_id, "mode": mode, "detail": detail}
    with (Path(run_dir) / "data-sources.jsonl").open("a", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(row, ensure_ascii=False) + "\n")
```

**PHP（標準函式庫）**：
```php
function recordDataSource(string $caseId, string $testId, string $mode, string $detail): void {
    $runDir = getenv('AC_RUN_DIR');
    if ($runDir === false || $runDir === '') {
        return;
    }
    $row = json_encode(['case' => $caseId, 'test' => $testId, 'mode' => $mode, 'detail' => $detail], JSON_UNESCAPED_UNICODE);
    file_put_contents($runDir . DIRECTORY_SEPARATOR . 'data-sources.jsonl', $row . "\n", FILE_APPEND | LOCK_EX);
}
```

**JavaScript / Node（內建模組）**：
```js
const fs = require('node:fs');
const path = require('node:path');

function recordDataSource(caseId, testId, mode, detail) {
  const runDir = process.env.AC_RUN_DIR;
  if (!runDir) return;
  const line = JSON.stringify({ case: caseId, test: testId, mode, detail }) + '\n';
  fs.appendFileSync(path.join(runDir, 'data-sources.jsonl'), line, 'utf8');
}
```

**Go（標準函式庫）**：
```go
package testutil

import (
	"encoding/json"
	"os"
	"path/filepath"
)

func RecordDataSource(caseID, testID, mode, detail string) error {
	runDir := os.Getenv("AC_RUN_DIR")
	if runDir == "" {
		return nil
	}
	b, err := json.Marshal(map[string]string{
		"case": caseID, "test": testID, "mode": mode, "detail": detail,
	})
	if err != nil {
		return err
	}
	f, err := os.OpenFile(filepath.Join(runDir, "data-sources.jsonl"), os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o644)
	if err != nil {
		return err
	}
	defer f.Close()
	_, err = f.Write(append(b, '\n'))
	return err
}
```

---

## 7. `ac_trace.py` 模式、結束碼與指令範例

### 7.1 五種互斥模式與常用旗標
共同選填：`--exclude <GLOB...>`、`--report <路徑>`（僅 `--coverage-only`、`--red`、`--run` 接受；不提供時只輸出至 stdout）。執行測試模式（`--red`、`--run`）中，`--cmd` 內的 `{junit_dir}` 會被替換成腳本新建的空執行目錄，同時注入 `AC_RUN_DIR`；早於開始時間超過 2 秒或已存在的 JUnit 檔不採用。

| 模式／旗標組合 | 必要參數 | 報告標題 | 說明與禁用限制 |
|---|---|---|---|
| `--coverage-only` | `--spec` `--approval` `--manifest` `--tests` | `# ID 對照檢查（非驗收）` | 不執行測試，僅對照 ID、清單與核准指紋；非驗收 |
| `--diff` | `--spec`（選填 `--prev <舊紀錄>`） | `## 本版差異`＋`## 指紋表` | 核准前唯讀輸出待核准差異至 stdout，**不接受 `--report`**；依前一版檢查 ID 規則 |
| `--verify-chain <v1> <v2> ...` | 無（不接受 `--spec`、`--approval`、`--manifest`、`--tests`、`--prev`、`--cmd`、`--report`） | `# 逐版核對` | 唯讀核對 `v1` 至最新版歷史鏈與 ID 規則 |
| `--red <ID...>` | `--spec` `--approval` `--manifest` `--tests` `--cmd`（選填 `--phase <phase>`、`--external-tool`） | `# 紅燈證據（--red）` | 只檢查指定案例，登記測試皆須執行且為 `failure` 或 `error`；帶 `--phase` 時強制核對 `HEAD` 具唯一相符 `Phase:` trailer |
| `--run` | `--spec` `--approval` `--manifest` `--tests` `--cmd`（選填 `--red-evidence`、`--external-tool`） | `# 完整驗收（--run）` | 完整驗收全部必驗案例，並以指紋核對「新增」案例紅燈證據 |
| `--run --cases <ID...>` | 同 `--run` | `# 部分驗收（僅指定案例，非完整驗收）` | 只判定指定案例；全過結束碼為 `3`；不可與 `--regression` 併用；**不得用於 4.6／4.7** |
| `--run --regression` | 同 `--run` | `# 回歸執行（未核對紅燈證據）` | 不核對紅燈證據；不可與 `--cases` 併用；**只能在 4.8 清理後使用，不得用於 4.6／4.7** |

### 7.2 結束碼
- `0`：成功（完整驗收、紅燈證據、`--coverage-only`、`--diff`、`--verify-chain` 通過）。
- `1`：核對或驗收不通過（含 `--diff` 違反 ID 規則、`--verify-chain` 不通過、規格檔三項檢查不符）。
- `2`：使用錯誤（缺參數、參數組合錯誤如 `--cases` 併用 `--regression`、指定不存在的案例 ID、輸入檔不存在或格式錯誤）。
- `3`：僅限 `--run --cases <ID...>` 且指定案例全部通過時回傳（**非 `0`**，防止誤用於 4.6／4.7 `&&` 串接驗證）。

### 7.3 規格檔三項檢查不符時的行為
執行 `--red` 與 `--run`（含 `--cases`、`--regression`）產生報告前，腳本會在規格檔所在 git repo 獨立檢查：
1. `git ls-files --error-unmatch`（未追蹤）
2. `git diff --quiet HEAD`（與 HEAD 不同）
3. `git cat-file -e <規格雜湊>`（沒有對應的物件）

任一項不符時：
- **結束碼 `1`**。
- stdout 輸出精簡失敗診斷（模式標題、`結論：不通過`、`## 發現` 中逐項列出含 `非正式證據` 的原因，以及固定結尾註記）。
- **不執行 `--cmd`、不附證據區塊、不寫入 `--report` 指定的檔案**（不存在的不建立，已存在的不改動）。
- （若規格檔三項皆成立而工作目錄其他檔案不乾淨，則照常執行並標 `非正式證據`。）

### 7.4 指令範例（POSIX，帶 `PYTHONDONTWRITEBYTECODE=1`）
```bash
# 1. 核准前產出待核准差異與指紋表（v1 不帶 --prev；v2 起帶 --prev）
PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py \
  --diff --spec docs/acceptance/inv.md --prev ../repo-records/inv/acceptance-approval-v1.md

# 2. 逐版核對（先確認紀錄 worktree 輸入檔已追蹤且與 HEAD 一致）
PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py \
  --verify-chain ../repo-records/inv/acceptance-approval-v1.md ../repo-records/inv/acceptance-approval-v2.md

# 3. 留紅燈證據（多階段流程加 --phase <topic>-p<N> 強制檢核 HEAD 的 Phase trailer）
PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py \
  --red INV_S01_1 INV_S01_2 \
  --phase inv-p1 \
  --spec docs/acceptance/inv.md \
  --approval ../repo-records/inv/acceptance-approval-v1.md \
  --manifest docs/acceptance/inv.tests.md \
  --tests tests \
  --cmd "pytest --junitxml={junit_dir}/junit.xml" \
  --report ../repo-records/inv/red-p1.md

# 4. 開發中部分驗收（全過時結束碼為 3）
PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py \
  --run --cases INV_S01_1 INV_S01_2 \
  --spec docs/acceptance/inv.md \
  --approval ../repo-records/inv/acceptance-approval-v1.md \
  --manifest docs/acceptance/inv.tests.md \
  --tests tests \
  --red-evidence ../repo-records/inv/red-p1.md \
  --cmd "pytest --junitxml={junit_dir}/junit.xml"

# 5. 完整驗收（4.6 / 4.7 使用）
PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py \
  --run \
  --spec docs/acceptance/inv.md \
  --approval ../repo-records/inv/acceptance-approval-v1.md \
  --manifest docs/acceptance/inv.tests.md \
  --tests tests \
  --red-evidence ../repo-records/inv/red-p1.md \
  --cmd "pytest --junitxml={junit_dir}/junit.xml" \
  --report ../repo-records/inv/acceptance-run-p1.md
```

---

## 8. 報告怎麼讀

`--run` 報告依固定順序呈現五段：
1. `## 結論與執行資訊`：`結論：通過` 或 `結論：不通過`、必驗案例統計、指令、開始／結束時間、`HEAD`、規格與雜湊、核准版本、Python／OS、`ac_trace.py` 路徑／雜湊／是否位於受測工作目錄之外、執行型態（`當時執行` 或 `事後回放`）、執行目錄。
2. `## 未通過案例`：未通過必驗案例與失敗原因（如 `缺少測試`、`未執行`、`未登記`、`孤兒 ID`、`來源未確認`、`資料模式` 不符、`原因未說明`）。
3. `## 核准例外`：核准接受的例外（`人工`／`延後驗證`）、剩餘風險與本次結果；例外測試實際失敗時仍判不通過。
4. `## 逐案例證據表`：紅燈證據綁定說明（含 `git diff --stat` 範圍），以及逐案例列依實際資料模式分區呈現：
   - `### 以 fake 通過`
   - `### 以 sandbox／real 通過`
   - `### 未通過或核准例外（不計入通過）`
   每列含預期結果、`AC-ASSERT` 關鍵斷言行號與內容（未標時為 `缺少關鍵斷言標記`）、紅燈證據路徑與 SHA、規格計畫與實際資料模式、各測試結果與位置。
5. 固定結尾註記：`本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。`

---

## 9. 與 `git-branch-workflow` 的銜接

- **4.1／4.2（整合者）**：規劃書引用規格與核准紀錄路徑，每個階段完成條件寫成該階段負責的案例 ID 清單。須於 4.2 打 base tag 前依序完成：規格撰寫與 commit（在整合分支 `feat/<topic>`）→ 執行 `ac_trace.py --diff` 並連同差異清單（含區段變動、「修改（既有，不要求紅燈）」標記）、來源說明與核准範圍呈交使用者 → 待使用者核准後依原話完成核准紀錄（寫進紀錄分支）→ 執行 `ac_trace.py --verify-chain` 核對歷史鏈。
- **4.3（階段執行者）**：依第 3 節步驟 4–6 進行；紅燈與綠燈報告寫進紀錄 worktree，由整合者 commit。走多階段 `git-branch-workflow` 時，階段紅燈前測試 commit 必須於 commit 訊息最後連續 trailer 段附上 `Phase: <topic>-p<N>`，並以 `ac_trace.py --red <案例 ID...> --phase <topic>-p<N>` 強制檢核，使後續 4.5 squash 合併後可免例外跨 squash 追溯。階段進行中規格修訂時，由整合者在整合分支修改並 commit 後，先執行 `--diff` 呈交待核准差異、待使用者核准後完成核准紀錄並執行 `--verify-chain`，階段 worktree 再**改以 `git merge origin/feat/<topic>` 同步，不可 `cherry-pick` 或 `rebase`**（否則規格 commit 不是祖先或改寫紅燈 commit SHA）。
- **4.6／4.7（整合者）**：驗證指令必須包含完整 `ac_trace.py --run`（**禁用 `--cases` 與 `--regression`**）**加上**逐版核對（先於紀錄 worktree 確認各版核准紀錄通過 `git ls-files --error-unmatch` 與 `git diff --quiet HEAD`，再執行 `ac_trace.py --verify-chain`）。
- **4.4 獨立審查（reviewer）**：整合者透過 `git-branch-workflow` 的 `invoke-reviewer.sh` 或同等獨立唯讀審查 session，在審查 prompt 要求載入 `bdd-acceptance` skill，並完整審查以下兩組項目（可用 `--coverage-only` 唯讀對照，但該輸出不代表驗收）：
  - **既有七項（v4 6.2）**：
    1. 案例是否對應實際使用情境。
    2. 每個案例的關鍵斷言（`AC-ASSERT`）是否真的檢查了預期結果。
    3. 紅燈失敗的原因是否確實是目標行為尚未實作。
    4. 規格與核准版本是否一致。
    5. 資料來源宣告（`data-sources.jsonl`）是否與測試程式碼相符。
    6. 測試清單是否完整，有沒有漏登記或登記了不相干的測試。
    7. 紅燈之後被修改過的測試（綠燈報告會列出 `git diff --stat` 範圍），修改是否削弱了斷言。
  - **新增六項（v5 6.8）**：
    1. 新的核准紀錄已執行逐版核對（`--verify-chain`）並通過；呼叫時給的是紀錄目錄中從 `v1` 起的全部版本，沒有缺漏，最新版的版本號是目錄中最大的。
    2. 非情境區段變動沒有帶入會改變案例判定的規則。
    3. 4.6、4.7 的驗證指令沒有使用只驗指定案例（`--cases`）或回歸（`--regression`）的用法，也沒有改寫結束碼的包裝；其中包含逐版核對。
    4. 紅燈之後被修改過的測試（含跨階段的修改，依 `Reviewed-SHA` 到 `HEAD` 的 `git diff --stat`），修改沒有削弱斷言。
    5. 被修改而仍標為「既有」的案例，行為確實沒有改變；行為有變的應改標「新增」並留紅燈。
    6. 餵給逐版核對的各版核准紀錄檔，就是紀錄分支上已審查的版本：(a) 在紀錄 worktree 對每一份輸入檔執行 `git ls-files --error-unmatch -- <檔>` 與 `git diff --quiet HEAD -- <檔>` 確認已被追蹤、與 `HEAD` 相同且路徑在該紀錄目錄內；(b) 較早各版自各自通過審查之後沒有新的 commit（`git log -- <該版紀錄檔>`）。另對列為「延後驗證」例外且實際上有測試的案例，確認在驗收報告中該測試實際執行且通過。

---

## 10. 紅燈證據的特殊情況

- **啟動回放（腳本尚不存在時的第一批案例）**：先在乾淨工作目錄以原生指令執行失敗並保留 `當時執行` 紀錄（含 `HEAD`、空白 `git status`、時間、完整輸出）；工具就緒後於獨立 worktree 檢出該歷史 commit，從外部路徑呼叫 `ac_trace.py --red`（必要時加 `--external-tool <路徑>`），報告標為 `事後回放` 並記錄外部工具路徑與雜湊；4.4 審查須確認兩份紀錄失敗內容一致。
- **撤銷例外**：在新版核准紀錄移除該案例的例外列，立即恢復全部規則（含紅燈證據）。
- **跨階段修改測試檔**：於 squash 後的整合分支經 `Reviewed-SHA` 追溯時，若該案例測試檔在 `Reviewed-SHA` 與 `HEAD` 之間不同，腳本**不判定失敗**，而於報告列出 `git diff --stat <Reviewed-SHA> HEAD -- <測試原始檔>`，交由 4.4 審查是否削弱斷言（找不到對應的 `Reviewed-SHA` 仍失敗）。
- **規格升版不支援回舊 commit 補紅燈**：規格 commit 必須是 `HEAD` 的祖先，孤立回放 commit 不會被採用。
- **修改「新增」案例但既有測試對現有實作仍通過**（留不了新紅燈，如只改文字或一案例多測試僅部分受影響）：禁止刪減測試清單、skip 或削弱斷言偽造紅燈，僅可用兩種合法處理：
  1. 改寫規格修訂：不改既有案例列（沿用舊指紋與舊紅燈），把新行為寫成新增案例。
  2. 由使用者在核准紀錄「接受的例外」登記為 `延後驗證`，剩餘風險寫明「此案例無紅燈證據」與原因；且 4.4 審查須確認該案例在驗收報告中實際執行並通過。
- **`--regression` 使用限制**：只能在 4.8 清理階段分支（`Reviewed-SHA` commit 可能無法取得）後於 `main` 重跑回歸執行，報告標題為 `# 回歸執行（未核對紅燈證據）`，**嚴禁**用於 4.6／4.7。
