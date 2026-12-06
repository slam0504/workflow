# bdd-acceptance 實作計畫（規劃書）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. 本計畫同時是 git-branch-workflow 4.1 的規劃書；階段執行者另須載入 `git-branch-workflow`（角色：階段執行者）。

**Goal:** 交付 `bdd-acceptance` skill：核對腳本 `ac_trace.py`、`junit_runner.py`、三份模板與 `SKILL.md`，並讓腳本以自己的驗收規格完成先紅後綠的完整驗收。

**Architecture:** `ac_trace.py` 是單一檔案、只用 Python 3 標準函式庫的 CLI，三種模式（`--coverage-only`／`--red`／`--run`）共用「解析規格、核准紀錄、測試清單」與「執行測試並讀取 JUnit」兩段核心。所有測試都從命令列呼叫被測腳本，在 `.scratch/ac-tests/` 下自建 fixture git repo，以 `fake_runner.py` 依情境檔產生 JUnit。p1 交付腳本，p2 交付 skill 文件與模板。

**Tech Stack:** Python 3 標準函式庫（`unittest`、`subprocess`、`xml.etree`、`json`、`argparse`）、git CLI、bash（只用於驗證指令）。

**Spec:**
- 設計：`bdd-acceptance/bdd-acceptance-design.md` v4（`feat/bdd-acceptance` `d20cb4e`）
- 腳本的驗收規格：`bdd-acceptance/tools/acceptance-spec.md`（ID 前綴 `ACT`，案例 ID 以此檔為準）
- 核准紀錄：`/Users/eason/playground/workflow-records/bdd-acceptance/acceptance-approval-v1.md`（使用者核准後由整合者寫入）

## Global Constraints

- 只用 Python 3 標準函式庫；macOS、Linux、Windows 都要能跑。不呼叫 `bash`、`sed` 等只有 POSIX 才有的工具（測試的 fixture 也一樣），git 一律用 `git` CLI。
- 所有檔案以 UTF-8 讀寫；讀取文字檔時接受 CRLF。`ac_trace.py` 啟動時把 `sys.stdout`、`sys.stderr` 重設為 UTF-8（`reconfigure(encoding="utf-8")`）。
- 結束碼：`0` 成功、`1` 核對或驗收不通過、`2` 使用錯誤（缺參數、輸入檔不存在或格式錯誤）。
- 被測腳本的路徑一律由測試檔自己的位置推得：`Path(__file__).resolve().parent.parent / "ac_trace.py"`（`junit_runner.py` 同理）。不得用環境變數或 `PATH` 覆寫，否則事後回放會測到外部的新版腳本。
- 測試自建的暫存目錄一律放在 `<git toplevel>/.scratch/ac-tests/`，用完刪除；不得用 `/tmp`、`$TMPDIR`、`tempfile` 的預設位置。repo 沒有 `.gitignore`；本機的 `.scratch/` 是由 `.git/info/exclude` 排除（各 worktree 共用）。測試與腳本都不得假設 `.gitignore` 存在；`ac_trace.py` 在 `.scratch/` 未被 ignore 時自行加進 `info/exclude`（ACT_S03_1）。
- **Python 執行環境（2026-12-06 使用者核定，採方案 A）**：本計畫中每一次執行 Python 的入口都要帶環境變數 `PYTHONDONTWRITEBYTECODE=1`，包括各 Task「跑…測試」步驟（沒有寫出指令的也一樣）、Task 2 Step 9 的紅燈紀錄、Task 8 的事後回放、「驗證指令」1–4、送審時的 `--coverage-only`，以及合併後的回歸執行。原因：repo 沒有 `.gitignore`，unittest 匯入 `tests/` 時寫出的 `__pycache__` 是未追蹤檔，會讓 `ac_trace.py` 執行前後的乾淨檢查判定為非正式證據。
  - 必須用**環境變數**，讓子程序繼承（`ac_trace.py` → `--cmd` 的 shell → `junit_runner.py` → 受測測試）。不得用 `python3 -B` 代替，因為 `-B` 只作用在該行程本身，不會傳給子程序。
  - POSIX：在指令前加前綴 `PYTHONDONTWRITEBYTECODE=1 python3 …`，或在同一個 shell 先 `export PYTHONDONTWRITEBYTECODE=1`。Windows PowerShell：`$env:PYTHONDONTWRITEBYTECODE = "1"`；cmd.exe：`set PYTHONDONTWRITEBYTECODE=1`，設定後在同一個主控台執行指令。
  - 這個設定只防止產生新的快取，**不會清除既有快取**。乾淨要求依用途區分：
    - **正式證據與驗證**（Task 2 Step 9 的「當時執行」紅燈紀錄、Task 8 的事後回放與自我完整驗收、「驗證指令」1–4 的階段／整合驗證、合併後的回歸執行）：執行前 `git status --porcelain --untracked-files=all` 必須為空；不為空就停止並回報，不得當成正式證據。
    - **開發中的測試**（各 Task「跑…測試確認失敗／通過」、Task 1／2 的「確認全部失敗」等 commit 之前的步驟）：允許本 Task 預期的未提交變更（本 Task 正在撰寫的測試、清單或實作）；出現本 Task 範圍以外的未追蹤檔或修改（例如 `__pycache__`）時停止並回報。這些執行結果只用來推進開發，不得當成綁定 commit 的正式證據。
  - 不新增 `__pycache__/` 排除規則（不改 `.gitignore`，也不改 `.git/info/exclude`），也不自動清理未追蹤檔。`.scratch/` 內被既有排除規則涵蓋的快取不影響乾淨檢查。
  - 失敗判定與證據保存規則不變，不以放寬乾淨檢查處理快取問題。`ac_trace.py` 與 `junit_runner.py` 的行為也不因此改變（不在腳本內設定 `sys.dont_write_bytecode`）。限制：呼叫端必須遵守這項設定，使用者已接受。
- **被測腳本缺少時的紅燈**：所有對被測腳本的呼叫都經過 `helpers.run_cli`。它先以 `subprocess` 呼叫預定的 CLI，呼叫結束後若被測腳本不存在，就以 `tc.fail(f"被測腳本不存在：{script}")` 結束測試，之後才進行其他斷言。測試在第一次 `run_cli` 之前不得讀取、複製或計算被測腳本的雜湊。因此在只有測試的 commit 上，每個測試都應該是 FAIL（`AssertionError`），訊息為「被測腳本不存在：<路徑>」；出現 ERROR 或其他訊息，代表測試準備本身有錯，要先修正才能 commit。這也避免把 Python「找不到腳本」的結束碼 2 誤當成預期的使用錯誤或「結束碼非 0」。
- 不使用 `unittest` 的 `subTest`：一個測試方法只能在 JUnit、測試清單與回放比對中對應一筆結果；需要多組輸入時拆成獨立的測試方法。
- fixture repo 的 git 身分以環境變數提供（`GIT_AUTHOR_NAME/EMAIL`、`GIT_COMMITTER_NAME/EMAIL` 設為 `ac-test`／`ac-test@example.invalid`），不讀使用者的 git 設定。
- 報告與標記的固定字串（測試會比對，不得改字）：
  - 標題：`# ID 對照檢查（非驗收）`、`# 紅燈證據（--red）`、`# 完整驗收（--run）`、`# 回歸執行（未核對紅燈證據）`
  - 結論行：`結論：通過`／`結論：不通過`（報告中第一個以 `結論：` 開頭的行）
  - 標記：`非正式證據`、`未執行`、`未登記`、`孤兒 ID`、`來源未確認`、`原因未說明`、`缺少關鍵斷言標記`、`當時執行`、`事後回放`
  - 報告結尾固定一行：`本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。`
- **報告文字呈現約定**（Task 1 測試定案，使用者 2026-12-06 接受；Task 4–6 的實作必須滿足。這些是呈現約定，不是規格新增的要求，完整 p1 審查仍要核對斷言是否足以證明規格要求）：
  - 缺少測試：同一行含案例 ID 與 `缺少測試`；孤兒：同一行含 ID 與 `孤兒 ID`；`--coverage-only` 的失敗列要在同一行含案例 ID、原始檔路徑或測試名稱，以及 `找不到`（S02_3，v4.2）。
  - `--coverage-only` 報告含 `原始碼層級對照`（S02_1，v4.2）。
  - 核准紀錄欄位缺少或空白：結束碼 2，輸出中有一行同時含欄位中文名稱（`版本`、`規格路徑`、`規格 commit`、`規格雜湊`、`核准日期`、`使用者原話`、`核准範圍`）與 `缺少`、`空白`、`空` 其中之一。
  - 規格雜湊不符：stdout 同時含核准紀錄的雜湊與目前檔案的雜湊。
  - S04_3 執行資訊：stdout 含 `FAKE_RUNNER` 的絕對路徑（指令）、HEAD SHA、規格雜湊、`platform.python_version()`、`platform.system()`、`ac_trace.py` 的絕對路徑、其 `git hash-object`。v4.2 起另有下列同一行約定，測試必須核對**預期值**，不能只接受任意值：
    - 同一行含 `規格` 與本次實際輸入的規格路徑。
    - 同一行含 `核准紀錄版本` 與本次核准紀錄的版本欄位值（正式輸出取自核准紀錄的版本欄位，不得固定為某個值，也不得以核准紀錄檔名代替）。v4.3：S04_3 測試以 `approve("v1", [], version="r-ac7")` 寫核准紀錄，檔名維持 `approval-v1.md`、版本欄位為 `r-ac7`；測試從實際寫入的核准紀錄讀出並確認版本欄位為 `r-ac7`，報告斷言核對 `r-ac7`，因此報告只印檔名時會失敗。
    - 同一行含 `受測工作目錄之外` 與 `是` 或 `否`，值須符合 `ac_trace.py` 的實際位置（在受測 git toplevel 之外為 `是`）。v4.3：測試擷取每一行標籤之後的文字，只移除排版符號（前後空白、`：`、`:`、`|`、`*`、`` ` ``）後得到值，至少要有一行，且每一行的值都精確等於 `是`；不以「含有某字元」判定，同一報告出現矛盾值也失敗。
    - `開始`、`結束` 各自在同一行含 ISO 8601 時間；測試須解析兩者，確認開始不晚於結束，且都落在本次呼叫前後的時間範圍內。v4.3 定案的接受格式：`YYYY-MM-DD` 與時間之間可用 `T` 或空白分隔，可帶小數秒；時區可為 `Z`、`±hh:mm`、`±hhmm` 或省略，省略時視為執行測試的本機時間；開始、結束各容許前後 2 秒誤差。時間解析失敗、開始晚於結束、超出本次呼叫範圍都讓測試失敗。
  - 非正式證據：stdout 含 `非正式證據`。
  - 重複測試識別（S03_4）：同一行含完整 `classname::name` 與 `重複`（v4.2）。
  - 測試檔差異（S08_5）：同一行含差異檔路徑與 `差異`（v4.2），避免證據表中的一般路徑讓斷言誤通過。
  - 紅燈之後才登記的測試（S08_3）：同一行含完整測試識別與 `找不到紅燈紀錄`（v4.2；v4.3 明定以此取代 Task 2 交接紀錄 T2-2 舊版只要求含 `紅燈` 的寫法）。
  - skip 讓必驗案例未通過（S05_8）：兩個案例都出現在 `## 未通過案例` 段落內，測試以 `section()` 限定在該段落核對；兩種 skip 各自的原因斷言（`AC-MISSING:` 的缺少內容、`原因未說明`）保留（v4.2）。
  - S11：逐案例結果要在含案例 ID 的行出現 `通過`（且該行沒有 `未通過`、`失敗`、`skip`）、`失敗`、`skip`（不分大小寫）；三個 ID 都不得出現在「未執行」「未登記」的行。
  - 以下為 Task 2 交接紀錄 T2-2 的約定，v4.3 經使用者核准併入（S08_3 以上一項為準）：
    - 標題行整行比對：`# 完整驗收（--run）`、`# 紅燈證據（--red）`、`# 回歸執行（未核對紅燈證據）`（以 `splitlines()` 比對整行）。
    - `--run` 報告段落標題行以 `## ` 開頭、後綴可自由：`## 結論與執行資訊`、`## 未通過案例`、`## 核准例外`、`## 逐案例證據表`，依此順序出現；固定結尾句在最後一行，位於證據表之後。`section()` 以 `## ` 標題切段，證據表內的「以 fake 通過」「以 sandbox／real 通過」不得以 `## ` 開頭（用 `###` 或粗體），fake 區在前。
    - 測試層級標記（`未執行`、`未登記`、`原因未說明`、AC-MISSING 的缺少內容）放在含測試識別（`classname::name`）的同一行；案例層級（`孤兒 ID`、`缺少測試`）放在含案例 ID 的同一行。
    - 資料來源：`來源未確認` 與資料模式不符各自在含案例 ID 的行；不符的行同時含 `資料模式` 與 `不符`。
    - 紅燈證據缺漏（S08_2、S08_6 無 trailer、S09_3）：含案例 ID 的行出現 `紅燈證據`。
    - `Reviewed-SHA` 的 commit 已不存在：含該完整 40 碼 SHA 的行出現 `找不到`；結束碼 1、stderr 不得有 `Traceback`。
    - 核准例外區（`## 核准例外`）：例外案例 ID、例外種類與剩餘風險文字在同一行；被 skip 的例外案例也要出現在此區。
    - 階段內紅燈到 `HEAD` 之間的測試檔差異：報告含實際的 `git diff --stat` 輸出（含 `<測試檔路徑> |` 一行與摘要行）。測試的單一檔案 fixture 預期摘要為 `1 file changed`；正式報告呈現實際的 `git diff --stat`，不得固定寫一個檔案。
    - 證據表每個案例的同一行含：`<原始檔>:<AC-ASSERT 註解所在行號>`、該註解行內容、紅燈報告路徑（與 `--red-evidence` 傳入字串相同）、紅燈 commit 完整 SHA；沒有標記的案例該行含 `缺少關鍵斷言標記`。
    - `--report` 檔案內容與 stdout 相同，最後一行為固定結尾句。比較時只正規化 CRLF／LF 與檔尾空白，其餘內容差異都視為不同。
    - 紅燈報告證據區塊欄位依「檔案格式契約」；`type`、`message` 取自 JUnit 的 `type`、`message` 屬性；`tool.outside_worktree` 為 JSON 布林值。
- commit 訊息依 git-branch-workflow 草案 5.1；`Refs: bdd-acceptance-plan-v1`，`Phase: bdd-acceptance-p<N>`，trailer 連續不留空行，最後接 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`。

## Review Focus

1. **repo 路徑含空白**：`{junit_dir}` 替換後的路徑要加引號（POSIX 用 `shlex.quote`，Windows 用雙引號），測試指令才收得到完整路徑。測試：Task 1 的 `test_ACT_S03_1_junit_dir_with_space_in_path`。
2. **規格、測試清單、核准紀錄是 CRLF**（Windows 編輯器存檔）：解析結果與 LF 相同。測試：Task 1 的 `test_ACT_S02_1_crlf_inputs_parse_same`。
3. **主控台編碼不是 UTF-8**（Windows `cp950`）：中文報告輸出不得丟出 `UnicodeEncodeError`。測試：Task 2 的 `test_ACT_S10_3_non_utf8_console`（以 `PYTHONIOENCODING=ascii` 執行，結束碼仍是 0，stdout 以 UTF-8 解碼含標題）。
4. **一次執行產生多個 JUnit 檔**（部分框架每個 suite 一檔）：全部合併讀取；跨檔重複的測試識別仍判定失敗。測試：Task 1 的 `test_ACT_S03_4_multiple_files_merged`、`test_ACT_S03_4_duplicate_across_files`。
5. **`Reviewed-SHA` 指向的 commit 在本機已不存在**（4.8 清理後）：判定失敗並說明找不到該 commit，不得丟出 traceback。測試：Task 2 的 `test_ACT_S08_6_reviewed_sha_object_missing`。

---

## git-branch-workflow 規劃資訊（草案 4.1）

- topic：`bdd-acceptance`；整合分支 `feat/bdd-acceptance`（worktree `/Users/eason/playground/workflow-int-bdd`）
- 紀錄 worktree：`/Users/eason/playground/workflow-records`（以下簡稱 `$R` = `/Users/eason/playground/workflow-records/bdd-acceptance`）
- 規劃書存放：沿用 gbw-adopt、gbw-trailer-check 前例，放在紀錄分支，`bdd-acceptance-plan-v1` 標在紀錄分支的規劃書 commit。
- 共用契約：`bdd-acceptance/tools/acceptance-spec.md`（已 commit 於整合分支）與核准紀錄 `$R/acceptance-approval-v1.md`。兩者完成後才打 `bdd-acceptance-base-v1`。
- 不改：`git-branch-workflow-draft.md` 與其歷史版本、模擬腳本、`trial-templates.md`、設計文件本身。`git-branch-workflow/skill/SKILL.md` 只在 p2 加一行指向本 skill。

| 欄位 | p1（slug：`ac-trace`） | p2（slug：`skill`） |
|---|---|---|
| 範圍 | `bdd-acceptance/tools/`：`ac_trace.py`、`junit_runner.py`、`test-manifest.md`、`tests/` | `bdd-acceptance/skill/SKILL.md`、`bdd-acceptance/templates/*`、`README.md`、`git-branch-workflow/skill/SKILL.md`（一行） |
| 前置階段 | 無 | p1（已整合並通過 4.6） |
| 共用檔案負責者 | `acceptance-spec.md` 由整合者負責；p1 不得修改（任何修改都要重新核准） | p2 不得修改 `bdd-acceptance/tools/` 下任何檔案 |
| 允許開始條件 | `bdd-acceptance-base-v1` 已建立並推送 | p1 已整合並通過 4.6，`bdd-acceptance-base-v2` 已建立並推送 |
| 完成條件 | 規格中全部 53 個 `ACT_*` 案例在 `--run` 中通過；見「p1 完成條件」 | 見「p2 完成條件」 |
| 分支／worktree | `feat/bdd-acceptance-p1-ac-trace`／`/Users/eason/playground/workflow-bdd-p1` | `feat/bdd-acceptance-p2-skill`／`/Users/eason/playground/workflow-bdd-p2` |
| 交接紀錄 | `$R/handoff-p1.md`（模板 A） | `$R/handoff-p2.md` |

p2 的 `SKILL.md` 要描述 p1 定案的 CLI 與檔案格式，模板也要能被 p1 的解析器讀取，所以兩階段依序進行。

**執行方式（使用者已同意，待試跑觀察）**：p1 工作量大（53 個案例、兩支腳本），一個 subagent 做完整個階段的 context 風險高。改為在同一個 p1 分支與 worktree 上，**依序**每個 Task 派一個新的 subagent（同一時間只有一個），每個 subagent 結束前更新 `$R/handoff-p1.md`，寫明目前分支頂端 SHA、已完成的項目、待處理的問題；下一個 subagent 從這份交接開始。Codex 審查仍以整個階段為單位。這與 git-branch-workflow skill 第 4 節「每個階段派一個 subagent」不同，已經使用者同意（2026-12-05），記入 `trial-log.md`。

## 整合者前置作業（4.1–4.2，本 session 與下一步）

- [x] **Step 1：commit 規格並推送**（整合 worktree）：`99fec75`（`docs(bdd-acceptance): ac-trace 驗收規格`），已推送。
- [x] **Step 2：請使用者核准規格**：2026-12-05 核准，範圍為全部 11 個情境、53 個案例及預期結果、全部 fake 的資料計畫、無人工例外。
- [x] **Step 3：寫核准紀錄** `$R/acceptance-approval-v1.md`：規格 commit `99fec75a4778960cb783265ef6704702a56b56a7`，規格雜湊 `c2811c62924026e09c3cd41985d7fc84a034574c`。
- [x] **Step 4：規劃書經使用者核准後**，commit 到紀錄分支，打 tag `bdd-acceptance-plan-v1`，推送 `workflow-records` 與 tag。
- [x] **Step 5：打 base tag**：在整合 worktree `git tag bdd-acceptance-base-v1`（等於 Step 1 的 commit），`git push origin feat/bdd-acceptance bdd-acceptance-plan-v1 bdd-acceptance-base-v1`。
- [x] **Step 6：派 p1 Task 1**。
  - 完成紀錄（2026-12-06）：`bdd-acceptance-plan-v1` = `78035e3`（紀錄分支）、`bdd-acceptance-base-v1` = `99fec75`，皆已推送。

## 檔案格式契約（p1 的解析器與 p2 的模板都以此為準）

**驗收規格**（解析規則）
- `- ID 前綴：<PREFIX>`：第一個符合 `^- ID 前綴：([A-Z0-9]{2,6})\s*$` 的行。
- 案例列：Markdown 表格中，第一欄（去除前後空白與反引號）符合 `^<PREFIX>_S\d{2}_\d+$` 的列。欄位依序：案例 ID｜描述｜預期結果｜類型｜行為狀態｜自動化手段｜資料計畫。行為狀態為 `新增` 或 `既有`；資料計畫取開頭的 `fake`、`sandbox`、`real`；自動化手段為 `人工` 時是人工案例。
- 同一案例 ID 出現兩次是格式錯誤（結束碼 2）。

**核准紀錄**
```markdown
- 版本：v1
- 規格路徑：bdd-acceptance/tools/acceptance-spec.md
- 規格 commit：<40 碼 SHA>
- 規格雜湊：<git hash-object 輸出>
- 核准日期：<使用者實際核准的日期，YYYY-MM-DD>
- 使用者原話：「……」
- 核准範圍：情境、案例與預期結果、資料計畫、人工例外

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|
| INV_S03_2 | 延後驗證 | …… |
```
- 七個欄位（版本、規格路徑、規格 commit、規格雜湊、核准日期、使用者原話、核准範圍）都必填，任一缺少或值為空都是格式錯誤（結束碼 2），報告寫出缺少的欄位名稱。例外種類只接受 `人工`、`延後驗證`。沒有例外時表格保留表頭、不放資料列。撤銷例外 = 在新版本的紀錄中不再列出。

**測試清單**
- 表格欄位：案例 ID｜測試識別｜原始檔。測試識別為 `<classname>::<name>`，以第一個 `::` 切開；原始檔為相對於 git toplevel 的路徑。第一欄不符合案例 ID 格式的列（表頭、分隔列）略過。

**紅燈報告中的證據區塊**（`--red` 產生，`--run --red-evidence` 讀取）
- 報告中唯一一個資訊字串為 `json ac-trace-evidence` 的 fenced code block，內容：
  `{"mode":"red","run_type":"當時執行|事後回放","head":"<SHA>","spec_path":"…","spec_hash":"…","approval_version":"v1","cases":{"<案例 ID>":[{"test":"<classname>::<name>","result":"failure|error","type":"<JUnit type 屬性>","message":"<JUnit message 屬性>"}]},"tool":{"path":"…","commit":"<SHA 或 null>","hash":"…","outside_worktree":true},"external_tools":[{"path":"…","commit":"…","hash":"…"}]}`

**資料來源宣告**：`$AC_RUN_DIR/data-sources.jsonl`，每行 `{"case":"…","test":"<classname>::<name>","mode":"fake|sandbox|real","detail":"…"}`。

**CLI**
```
ac_trace.py (--coverage-only | --red ID [ID ...] | --run [--regression])
            --spec PATH --approval PATH --manifest PATH --tests DIR
            [--exclude GLOB ...] [--report PATH]
            [--cmd "CMD 含 {junit_dir}"]        # --red、--run 必填
            [--red-evidence PATH ...]           # --run 必填，--regression 時不需要
            [--external-tool PATH ...]          # 記錄在報告的外部工具（事後回放用）
junit_runner.py --out DIR [--pattern GLOB] START_DIR   # 預設 pattern test*.py
```
`--external-tool` 是本計畫在設計 6.5 之外補的旗標（設計者決定）：設計要求回放報告記錄「外部工具」版本，而 `ac_trace.py` 無法從任意 `--cmd` 可靠地找出其中的工具路徑，所以由呼叫者明確登記。

## 測試基礎設施介面（Task 1 產出，後續 Task 沿用）

- `bdd-acceptance/tools/tests/helpers.py`
  - 常數 `TOOLS_DIR`、`AC_TRACE`、`JUNIT_RUNNER`、`FAKE_RUNNER`（`tests/fixtures/fake_runner.py`）
  - `run_cli(tc, script: Path, args: list[str], cwd: Path, env: dict | None = None) -> subprocess.CompletedProcess`：以 `sys.executable script *args` 執行（`text=True, encoding="utf-8"`），結束後依 Global Constraints「被測腳本缺少時的紅燈」檢查 `script` 存在。所有呼叫 `AC_TRACE`、`JUNIT_RUNNER` 的地方都經過它。
  - `class FixtureProject`：`__init__(self, tc: unittest.TestCase, cases: list[dict], manifest: list[tuple[str, str, str]], exceptions: list[tuple[str, str, str]] = (), dir_name: str = "proj")`；在 `<toplevel>/.scratch/ac-tests/<隨機>/<dir_name>/` 建立 git repo，寫入 `spec.md`、`manifest.md`、測試原始檔（依 manifest 自動產生，含測試名稱與 `AC-ASSERT` 註解）並 commit；核准紀錄 `approval-v1.md` 寫在 repo 外的同層目錄；`tc.addCleanup` 刪除整個暫存目錄。
  - `FixtureProject.cmd(**scenario) -> str`：把情境寫成 repo 外的 JSON 檔，回傳 `<sys.executable> <FAKE_RUNNER> --scenario <檔> --out {junit_dir}`（直譯器與路徑都加引號；Task 1 以 `sys.executable` 取代寫死的 `python3`，使用者 2026-12-06 接受）。
  - `FixtureProject.ac(*args, env=None, script=AC_TRACE) -> subprocess.CompletedProcess`：在 repo 內經 `run_cli` 執行 `script`，自動補 `--spec/--approval/--manifest/--tests`（呼叫端已給的不重複補）。
  - `FixtureProject.commit(msg, paths=None, phase="demo-p1") -> str`：訊息最後一段加 `Phase: <phase>` trailer（`phase=None` 時不加），模擬 git-branch-workflow 5.1 的階段 commit。
  - `write(rel, text)`、`head() -> str`、`approve(record_version, exceptions, **overrides) -> Path`（寫新版核准紀錄並回傳路徑；第一個參數刻意不叫 `version`，避免與覆寫鍵 `version` 衝突而產生 `TypeError`；`overrides` 的鍵為 `version`、`spec_path`、`spec_commit`、`spec_hash`、`approved_on`、`user_quote`、`scope`，值為 `None` 表示省略該欄位、`""` 表示值空白，供缺欄位測試）。
  - `squash_into_integration(stage_head, reviewed_sha, phase: str | None = "demo-p1", trailer_gap=False) -> str`：建立整合分支、`merge --squash`、以帶 `Phase`／`Reviewed-SHA` trailer 的訊息 commit；`phase=None` 時不寫 `Phase`；`trailer_gap=True` 時在 `Phase` 與 `Reviewed-SHA` 之間插入空行。
  - `result_of(proc) -> str`：取報告中第一個 `結論：` 行。
- `bdd-acceptance/tools/tests/fixtures/fake_runner.py`：`--scenario FILE --out DIR`。情境 JSON 欄位：`tests`（`[{classname,name,result:"pass|failure|error|skipped",message}]`，依序寫入一個 JUnit 檔）、`files`（多檔時改用 `[[tests…], …]`）、`no_junit`、`corrupt`、`mtime_offset`（秒，寫完後把檔案時間設為現在減這個值）、`copy_samples`（樣本路徑清單，用 `shutil.copyfile` 複製，不保留原時間）、`data_sources`、`exit_code`（預設：有 failure／error 為 1，否則 0）、`side_effect`（`"commit"`：在 cwd 建立新 commit；`"untracked"`：在 cwd 留下檔案）、`echo_env`（把 `AC_RUN_DIR` 與 `--out` 的值寫到指定檔）。
- `bdd-acceptance/tools/tests/fixtures/sample_suite/`：S01 用的範例 unittest 模組，檔名 `sample_*.py`（預設 pattern 不會收到），目錄不放 `__init__.py`。
- `bdd-acceptance/tools/tests/fixtures/junit/`：S11 樣本 `pytest.xml`、`phpunit.xml`、`jest.xml`、`go.xml` 與 `SOURCES.md`。

## ac_trace.py 內部切分（後續 Task 共用的名稱）

| 函式 | 簽名 | Task |
|---|---|---|
| `parse_spec` | `(path: Path) -> Spec`（`Spec.prefix: str`、`Spec.cases: dict[str, Case]`；`Case` 欄位 `id, desc, expected, kind, status, automation, data_plan`） | 4 |
| `parse_approval` | `(path: Path) -> Approval`（`version, spec_path, spec_commit, spec_hash, exceptions: dict[str, tuple[str, str]]`） | 4 |
| `parse_manifest` | `(path: Path) -> list[ManifestRow]`（`case_id, test_id, source`） | 4 |
| `id_in_name` | `(case_id: str, text: str) -> bool`，regex `(?<![A-Z0-9])` + ID + `(?![0-9])` | 4 |
| `coverage_findings` | `(ctx: Context) -> list[Finding]` | 4 |
| `execute` | `(ctx: Context, cmd: str) -> RunResult`（`run_dir, started, ended, exit_code, results: dict[str, TestResult], data_sources: list[dict], integrity: list[str]`） | 5 |
| `read_junit` | `(run_dir: Path, started: float) -> dict[str, TestResult]`，錯誤時丟 `JunitError` | 5 |
| `judge_red` | `(ctx, run, case_ids: list[str]) -> list[Finding]` | 5 |
| `judge_run` | `(ctx, run) -> list[Finding]`（逐筆核對、資料來源、例外） | 6 |
| `load_red_evidence` | `(path: Path) -> dict` | 7 |
| `bind_red_evidence` | `(ctx, evidence: list[dict]) -> tuple[list[Finding], list[str]]`（第二項為報告用的 diff 說明） | 7 |
| `render_report` | `(ctx, mode: str, findings, run=None, extra=None) -> str` | 4 起逐步擴充 |
| `main` | `(argv: list[str] | None = None) -> int` | 4 |

`Context` 由 `main` 建立：`root`（git toplevel）、`spec`、`approval`、`manifest`、`args`。

---

## 階段 p1：ac-trace

本階段所有執行 Python 的步驟都依 Global Constraints「Python 執行環境」帶 `PYTHONDONTWRITEBYTECODE=1`。正式證據製作、回放與階段／整合驗證執行前 worktree 必須乾淨；開發中的測試允許本 Task 預期的未提交變更，但結果不得當成綁定 commit 的正式證據（同一節的乾淨要求）。

測試檔與案例的分配（Task 1、2 撰寫；每個案例至少一個測試，名稱含案例 ID，類別名稱如表）：

| 測試檔 | 類別 | 案例 |
|---|---|---|
| `test_junit_runner.py` | `JunitRunnerTests` | ACT_S01_* |
| `test_coverage.py` | `CoverageOnlyTests` | ACT_S02_* |
| `test_run_source.py` | `RunSourceTests`、`IntegrityTests` | ACT_S03_*、ACT_S04_* |
| `test_run_matching.py` | `MatchingTests`、`DataSourceTests` | ACT_S05_*、ACT_S06_* |
| `test_red.py` | `RedModeTests` | ACT_S07_* |
| `test_red_binding.py` | `RedBindingTests` | ACT_S08_* |
| `test_exceptions.py` | `ExceptionTests` | ACT_S09_* |
| `test_report.py` | `ReportTests` | ACT_S10_* |
| `test_formats.py` | `FormatTests` | ACT_S11_* |

每個測試的斷言 = 規格該案例「預期結果」欄的每一項，加上結束碼與 `result_of(proc)`。每個測試以 `# AC-ASSERT: <案例 ID> <一句話>` 標在關鍵斷言那一行的上一行。以下只列規格沒寫死、需要定案的部分。

### Task 1：測試基礎設施與 S01–S04、S11 的測試

> 狀態（2026-12-06）：Step 1–7 完成，commit `cdc90f0`，使用者已接受驗收結果（37 FAIL、0 ERROR、0 ok）。PHPUnit 手寫樣本的具體依據與對照尚待補齊（見 Step 5）。

**Files:**
- Create: `bdd-acceptance/tools/tests/helpers.py`、`tests/fixtures/fake_runner.py`、`tests/fixtures/sample_suite/sample_mixed.py`、`tests/fixtures/sample_suite/sample_pass.py`、`tests/fixtures/sample_suite/sample_skip.py`、`tests/fixtures/junit/{pytest,phpunit,jest,go}.xml`、`tests/fixtures/junit/SOURCES.md`
- Create: `tests/test_junit_runner.py`、`tests/test_coverage.py`、`tests/test_run_source.py`、`tests/test_formats.py`

**Interfaces:**
- Produces：「測試基礎設施介面」一節全部名稱。

- [ ] **Step 1：寫 `fake_runner.py` 與 `helpers.py`**，介面照上一節。`FixtureProject` 產生的測試原始檔放在 fixture repo 的 `tests/test_fixture.py`，每個 manifest 測試識別產生一個 `def <name>(self):` 與一行 `# AC-ASSERT: <案例 ID> 範例斷言`。
- [ ] **Step 2：寫 S01 測試**（`JunitRunnerTests`）。`test_ACT_S01_1_mixed_results_written_to_junit`：對 `sample_suite` 以 `--pattern 'sample_*.py'` 執行，解析輸出目錄唯一的 XML，斷言 `sample_mixed.MixedTests::test_pass` 無子元素、`::test_fail` 有 `failure`、`::test_error` 有 `error`、`::test_skip` 有 `skipped` 且 `message` 等於範例模組中的 skip 訊息（`AC-MISSING: demo token`）。`sample_mixed.py` 的 `test_error` 以 `raise ValueError("demo error")` 產生錯誤。另斷言 `failure`／`error` 元素的 `type` 屬性為例外類別名稱（`AssertionError`、`ValueError`）、`message` 屬性為例外訊息第一行。S01_2 三個測試：
  - `test_ACT_S01_2_exit_code_nonzero_on_failure`（`sample_mixed.py`）：先斷言輸出目錄有 XML 且其中有 `failure` 元素，證明非 0 來自測試失敗，再斷言結束碼非 0。
  - `test_ACT_S01_2_exit_code_zero_when_all_pass`（只跑 `sample_pass.py`）：結束碼 0。
  - `test_ACT_S01_2_exit_code_zero_when_all_skipped`（只跑 `sample_skip.py`，全部 `skipTest`）：結束碼 0，XML 中每個 testcase 都有 `skipped`。
- [ ] **Step 3：寫 S02 測試**（`CoverageOnlyTests`）：一個案例一個測試，命名 `test_ACT_S02_<n>_<描述>`；加 Review Focus 2 的 `test_ACT_S02_1_crlf_inputs_parse_same`（把 spec、manifest、approval 轉成 CRLF 後，結論與 LF 相同，且核准紀錄的雜湊以 CRLF 檔重算）。`ACT_S02_6`：執行前後以 `os.walk` 比對 fixture repo 的檔案清單完全相同。另在 `ACT_S02_4` 下加七個獨立的補充格式檢查測試，每個必填欄位一個方法，各自登記到測試清單：`test_ACT_S02_4_approval_missing_version`、`..._missing_spec_path`、`..._missing_spec_commit`、`..._missing_spec_hash`、`..._missing_approved_on`、`..._missing_user_quote`、`..._missing_scope`。每個方法依序執行兩次：`approve(..., <欄位>=None)`（省略該欄位）與 `approve(..., <欄位>="")`（值空白），兩次都斷言結束碼 2、輸出含該欄位的中文名稱。不使用 `subTest`。依據：使用者核定（2026-12-05）缺欄位測試掛在 ACT_S02_4 下，作為核准紀錄格式契約的補充測試，不新增案例 ID、不重新核准規格。
- [ ] **Step 4：寫 S03、S04 測試**（`RunSourceTests`、`IntegrityTests`）。`ACT_S03_1` 用 `echo_env` 取得兩次執行的目錄，斷言兩者不同、都在 `.scratch/ac-runs/` 下、`AC_RUN_DIR` 等於 `--out`、fixture 的 `.git/info/exclude` 含 `.scratch/`；加 Review Focus 1 的 `test_ACT_S03_1_junit_dir_with_space_in_path`（`dir_name="proj with space"`）。`ACT_S03_5` 拆成 `..._one_second_early_accepted`（`mtime_offset=1`，結論通過）與 `..._three_seconds_early_rejected`（`mtime_offset=3`）。`ACT_S03_4` 另加 Review Focus 4 的 `test_ACT_S03_4_multiple_files_merged`（兩檔不同測試 → 通過）與 `test_ACT_S03_4_duplicate_across_files`。S03、S04 一律用 `--run --regression`，避免紅燈證據干擾；`ACT_S04_3` 斷言報告含 `HEAD` SHA、`spec.md` 的雜湊、`v1`、`platform.system()` 的值與 `ac_trace.py` 的 `git hash-object` 值。
- [ ] **Step 5：準備 S11 樣本並寫測試**（`FormatTests`）。樣本內每種格式都要有通過、失敗、skip 各一筆，測試名稱含 `INV_S01_1`、`INV_S01_2`、`INV_S01_3`。能在本機產生就實際產生：pytest、Jest、`gotestsum` 可以裝在 `.scratch/junit-samples/`（不 commit）；PHPUnit 本機沒有 `php`，依官方格式手寫；`SOURCES.md` 要寫明具體依據（文件頁面或 schema 的網址與版本，不能只附文件首頁）與逐項對照結果（元素、屬性、巢狀、失敗與 skip 的表示方式）。這項依據與對照要在完整 p1 送審前補齊；即使補齊，PHPUnit 仍列為「未驗證」，不得宣稱真實 PHPUnit 整合已驗證。`SOURCES.md` 每個樣本寫明「實際產生（工具與版本）」或「手寫（依據的文件網址）」，手寫的列為未驗證。安裝套件需要網路，做不到時一律手寫並在交接紀錄說明。PHPUnit 樣本要有巢狀 `testsuite`。測試用 `copy_samples` 把樣本放進 `{junit_dir}`，`--run --regression`，斷言報告中三個 `INV_S01_*` 的結果分別為通過、失敗、skip。
- [ ] **Step 6：確認這批測試全部失敗**：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`（在 p1 worktree 根目錄）。預期：每個測試各自 FAIL，訊息為「被測腳本不存在：<路徑>」。出現任何 ERROR、其他失敗訊息、`ImportError` 造成的整檔 `_FailedTest` 或 OK，都代表測試準備有錯，修正後才能 commit。
- [ ] **Step 7：commit**（`test: ac-trace S01–S04、S11 驗收測試`）並推送。不 commit 任何實作。

### Task 2：S05–S10 的測試、測試清單、「當時執行」紅燈紀錄

**Files:**
- Create: `tests/test_run_matching.py`、`tests/test_red.py`、`tests/test_red_binding.py`、`tests/test_exceptions.py`、`tests/test_report.py`、`bdd-acceptance/tools/test-manifest.md`
- Create（紀錄 worktree，不 commit）：`$R/ac-trace-red-bootstrap.txt`

**Interfaces:**
- Consumes：Task 1 的 `helpers.py`、`fake_runner.py`。
- Produces：測試清單（53 個案例全部登記）；斷言對照表；紅燈 commit `T`（整合者閘門通過時的 p1 分支頂端）。

- [ ] **Step 1：寫 S05、S06 測試**。`ACT_S05_1` 斷言報告五個段落依設計 6.6 的順序出現（以各段標題在報告中的位置比較）。`ACT_S05_6` 用一個規格含 `INV_S03_1`、`INV_S03_12` 的 fixture，結果中放 `XINV_S03_1`、`testINV_S03_12` 等名稱，斷言 `INV_S03_1` 標「未執行」且 `XINV_S03_1` 不算未登記；再用 `testINV_S03_1`、`TestINV_S03_1`、`INV_S03_1RejectsOverdue` 三個名稱各跑一次，斷言都被視為 `INV_S03_1` 的測試（未登記時標「未登記」，證明有配對到）。需要紅燈證據的 `--run` 測試，在 fixture 中先以 `--red` 產生紅燈報告（Task 5 完成前這一步就會失敗，屬預期）。
- [ ] **Step 2：寫 S07 測試**。`test_ACT_S07_5_replay_records_external_tools` 的順序固定：
  1. 先以 `fx.ac("--red", …)` 從預定位置呼叫 CLI（經 `run_cli`）。腳本不存在時測試在這裡就以「被測腳本不存在」失敗，不會走到複製。
  2. 腳本存在後，才把 `AC_TRACE` 複製到 fixture repo 外的目錄（`<暫存>/ext-tool/`），在該處 `git init`、commit。
  3. 以 `fx.ac(…, script=<複製後的路徑>)`、加 `--external-tool <FAKE_RUNNER>` 執行。
  4. 斷言：報告含 `事後回放`；證據區塊 `run_type` 為 `事後回放`；`tool.path` 等於複製後的絕對路徑、`tool.commit` 等於 `ext-tool` repo 的 HEAD、`tool.hash` 等於複製檔的 `git hash-object`、`tool.outside_worktree` 為 `true`；`external_tools[0].path` 等於 `FAKE_RUNNER` 的絕對路徑、`.commit` 等於 `git -C <FAKE_RUNNER 所在目錄> rev-parse HEAD`、`.hash` 等於 `git hash-object <FAKE_RUNNER>`。
  
  另一個測試 `test_ACT_S07_1_in_repo_run_type` 斷言從 repo 內執行時為 `當時執行`、`tool.outside_worktree` 為 `false`。fixture 的紅燈 commit 一律用 `commit(..., phase="demo-p1")`。
- [ ] **Step 3：寫 S08 測試**。`ACT_S08_4/5` 用 `squash_into_integration` 模擬：階段分支上先 commit 測試 → `--red` → 實作 commit → 以階段頂端為 `Reviewed-SHA` squash 到整合分支 → 在整合分支 `--run`。`_5` 在 squash 後於整合分支修改測試原始檔並 commit。`ACT_S08_6` 四個測試：
  - `..._no_trailer`：整合分支的 commit 完全沒有 trailer。
  - `..._trailer_after_blank_line`（`trailer_gap=True`）：`Reviewed-SHA` 被空行隔開，不在有效 trailer 段。
  - `test_ACT_S08_6_phase_missing`（`phase=None`）：有效 trailer 段只有 `Reviewed-SHA`、沒有 `Phase`，即使 `Reviewed-SHA` 可追溯到紅燈 commit，也判定失敗。
  - `test_ACT_S08_6_phase_mismatch`：squash commit 的 `Phase` 為 `demo-p2`，紅燈 commit 的 `Phase` 為 `demo-p1`，判定失敗。加 Review Focus 5 的 `test_ACT_S08_6_reviewed_sha_object_missing`：squash 後刪除階段分支並 `git reflog expire --expire=now --all && git gc --prune=now`，斷言結束碼 1、stderr 沒有 `Traceback`。`ACT_S08_7` 斷言沒給 `--red-evidence` 也能通過。
- [ ] **Step 4：寫 S09、S10 測試**。`ACT_S09_3` 用 `approve("v2", [])` 撤銷 v1 的例外。加 Review Focus 3 的 `test_ACT_S10_3_non_utf8_console`。`ACT_S10_1` 斷言證據表中的行號等於 fixture 測試原始檔中 `AC-ASSERT` 的行號。
- [ ] **Step 5：寫測試清單** `bdd-acceptance/tools/test-manifest.md`：每個測試一列，測試識別為 `<模組>.<類別>::<方法>`（`junit_runner.py` 從 `tests/` 探索時的 classname，例如 `test_red.RedModeTests::test_ACT_S07_1_all_selected_fail`）。用一次性指令從原始碼產生後人工核對，不要 commit 產生它的腳本。
- [ ] **Step 6：確認全部失敗**：同 Task 1 Step 6。
- [ ] **Step 7：寫斷言對照表** `$R/assert-map-p1.md`：規格每個案例的「預期結果」拆成子項（以分號、頓號、「並」、「且」分隔的每一項；例如 ACT_S01_2 拆成「有 failure 或 error 時非 0」「全部通過時 0」「全部 skip 時 0」），每個子項對應到測試識別與斷言所在行號。沒有對應斷言的子項標「缺」。ACT_S02_4 分兩區列：「原案例要求：規格雜湊不符 → 結束碼 1」與「補充格式檢查：必填欄位缺少或空白 → 結束碼 2」（七個測試各一列）。一個測試方法可以只有一個 `AC-ASSERT` 標記涵蓋多個子項，標記放在輔助函式呼叫前（例如 S11 的 `check_sample`、S02_4 的 `_check_missing_field`）；這時對照表仍須逐子項指向輔助函式內實際的斷言行號，不能只列呼叫行（v4.3）。
- [ ] **Step 8：commit**（`test: ac-trace S05–S10 驗收測試與測試清單`）並推送，回報整合者後**結束**，不做紅燈紀錄。

**整合者閘門（凍結測試名稱前）**：整合者逐案例核對 `assert-map-p1.md` 與規格。有「缺」或對應不實時，派新的 subagent 補測試、更新測試清單與對照表，再 commit；重複到沒有缺口。通過後，p1 分支頂端就是紅燈 commit `T`，此後測試名稱與測試清單凍結。

- [ ] **Step 9（閘門通過後，由新的 subagent 執行）：「當時執行」紅燈紀錄**（設計第 7 節啟動方式第 1 步）。在 p1 worktree 根目錄、`HEAD` 等於 `T` 時執行下列指令，輸出整份寫入 `$R/ac-trace-red-bootstrap.txt`（之後不得覆寫）：
  ```bash
  { export PYTHONDONTWRITEBYTECODE=1
    echo "PYTHONDONTWRITEBYTECODE=$PYTHONDONTWRITEBYTECODE"
    echo "記錄時間：$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "HEAD：$(git rev-parse HEAD)"
    echo "git status --porcelain --untracked-files=all（應為空）："; git status --porcelain --untracked-files=all
    echo "python3：$(python3 --version 2>&1)"
    echo "開始：$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests 2>&1
    echo "unittest 結束碼：$?"
    echo "結束：$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  } > /Users/eason/playground/workflow-records/bdd-acceptance/ac-trace-red-bootstrap.txt
  ```
  shell 不會把指令文字寫進重新導向的紀錄，所以在紀錄區塊內先 `export` 並以 `echo` 輸出 `PYTHONDONTWRITEBYTECODE` 的值，紀錄第一行就能看出執行條件；unittest 指令保留前綴，結束碼在執行後立即以 `$?` 記錄。預期：`git status` 段為空；每個測試 FAIL，訊息為「被測腳本不存在：<路徑>」；結束碼非 0。若 `git status` 不為空或出現 ERROR，停止並回報，不得重寫紀錄。

### Task 3：`junit_runner.py`

**Files:** Create `bdd-acceptance/tools/junit_runner.py`

**Interfaces:**
- Produces：`junit_runner.py --out DIR [--pattern GLOB] START_DIR`；在 `DIR` 寫 `junit.xml`；`classname` 為 unittest test id 去掉最後一段，`name` 為最後一段；skip 訊息寫在 `<skipped message="…">`；`failure`／`error` 元素的 `type` 為例外類別名稱、`message` 為例外訊息第一行、元素內文為完整 traceback；結束碼依 ACT_S01_2。

- [ ] **Step 1：跑 S01 測試確認失敗**：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest -v bdd-acceptance/tools/tests/test_junit_runner.py`（從 `bdd-acceptance/tools/tests` 目錄執行，或以 `discover -p 'test_junit_runner.py'`）。
- [ ] **Step 2：實作**：用 `unittest.TestLoader().discover(start_dir, pattern, top_level_dir=start_dir)` 與自訂 `TestResult` 收集結果；XML 以 `xml.etree.ElementTree` 寫出，`encoding="utf-8"`。
- [ ] **Step 3：跑 S01 測試確認通過**。
- [ ] **Step 4：commit**（`feat: junit_runner 以標準函式庫輸出 JUnit`）。

### Task 4：解析與 `--coverage-only`（S02）

**Files:** Create `bdd-acceptance/tools/ac_trace.py`

**Interfaces:**
- Produces：`parse_spec`、`parse_approval`、`parse_manifest`、`id_in_name`、`coverage_findings`、`render_report`（coverage 部分）、`main`、`Context`、`Finding`（`code: str, case_id: str | None, detail: str, fatal: bool`）。

- [ ] **Step 1：跑 S02 測試確認失敗**。
- [ ] **Step 2：實作**格式契約的解析、規格雜湊比對（`git hash-object <spec>` 與 `approval.spec_hash`）、coverage 核對（每個非人工案例至少一列；原始檔存在且含測試名稱的 `name` 部分；孤兒 ID）、UTF-8 輸出、結束碼。沒給 `--report` 時不寫任何檔案、不建立 `.scratch/`。
- [ ] **Step 3：跑 S02 測試確認通過**。
- [ ] **Step 4：commit**（`feat: ac_trace 解析與 ID 對照檢查`）。

### Task 5：執行、JUnit 讀取、完整性、`--red`（S03、S04、S07、S11）

**Files:** Modify `bdd-acceptance/tools/ac_trace.py`

**Interfaces:**
- Consumes：Task 4 全部。
- Produces：`execute`、`read_junit`、`JunitError`、`judge_red`、證據區塊輸出、`--external-tool`。

- [ ] **Step 1：跑 S03、S04、S07、S11 測試確認失敗**（S03、S04、S11 用 `--regression`，Task 6 前結論仍可能失敗，只確認目前是 FAIL）。
- [ ] **Step 2：實作 `execute`**：執行前檢查 `HEAD` 與 `git status --porcelain --untracked-files=all`；`.scratch/` 未被 ignore（`git check-ignore -q .scratch/`）時加進 `.git/info/exclude`（worktree 用 `git rev-parse --git-path info/exclude`）；以 `secrets.token_hex(4)` 建執行目錄，確認原本不存在、建立後是空的；`{junit_dir}` 替換為加引號的絕對路徑；`subprocess.run(cmd, shell=True, env={**os.environ, "AC_RUN_DIR": …})`（以目前環境為基礎，呼叫端設定的 `PYTHONDONTWRITEBYTECODE` 等變數由子程序繼承）；執行後再檢查一次。時間檢查：檔案 `st_mtime < started - 2` 即拒絕。
- [ ] **Step 3：實作 `judge_red`、執行型態判定**（`ac_trace.py` 的實際路徑不在 git toplevel 之下 → `事後回放`）、工具與外部工具資訊（`git -C <工具目錄> rev-parse HEAD`，不在 git repo 時為 `null`；內容雜湊用 `git hash-object`）、證據區塊（每個測試的 `type`、`message` 直接取自 JUnit 的同名屬性）。
- [ ] **Step 4：跑 S03、S04、S07 測試確認通過**；S11 在 Task 6 完成後確認。
- [ ] **Step 5：commit**（`feat: ac_trace 執行測試與紅燈模式`）。

### Task 6：`--run` 逐筆核對、資料來源、例外、報告（S05、S06、S09、S10、S11）

**Files:** Modify `bdd-acceptance/tools/ac_trace.py`

**Interfaces:**
- Consumes：Task 5 全部。
- Produces：`judge_run`、完整的 `render_report`。紅燈綁定在 Task 7，本 Task 中 `--run` 沒有 `--regression` 時暫時只檢查 `--red-evidence` 檔案存在。

- [ ] **Step 1：跑 S05、S06、S09、S10、S11 測試確認失敗**。
- [ ] **Step 2：實作 `judge_run`**：案例判定依設計 6.5「完整驗收的判定」；未登記 = 結果中 `id_in_name` 命中任一規格案例、但測試識別不在清單；資料來源依設計 6.5「實際資料來源」。
- [ ] **Step 3：實作報告**：段落順序依設計 6.6；逐案例證據表的行號以掃描原始檔中含測試 `name` 的那一行取得，`AC-ASSERT` 取該檔中標了此案例 ID 的行；固定結尾句；`--report` 寫入內容與 stdout 相同。
- [ ] **Step 4：跑上述測試確認通過**；ACT_S09_3 依賴紅燈綁定，在 Task 7 確認。
- [ ] **Step 5：commit**（`feat: ac_trace 完整驗收核對與報告`）。

### Task 7：紅燈證據綁定與 `--regression`（S08）

**Files:** Modify `bdd-acceptance/tools/ac_trace.py`

**Interfaces:**
- Consumes：Task 5 的證據區塊、Task 6 的 `judge_run`。
- Produces：`load_red_evidence`、`bind_red_evidence`。

- [ ] **Step 1：跑 S08、S09 測試確認失敗**（S09 的 `_1`、`_3` 依賴綁定）。
- [ ] **Step 2：實作**，依設計 6.5「紅燈證據的綁定」：
  - 需要證據的案例 = 行為狀態「新增」且不在目前核准例外中；每個測試都要在某份紅燈報告的 `cases[案例]` 中，且該報告 `spec_hash` 等於目前核准紀錄的 `spec_hash`。
  - 紅燈 commit `R` 與 `HEAD`：`git merge-base --is-ancestor R HEAD` 成立 → 列出 `git diff --stat R HEAD -- <這些測試的原始檔>`，不判定失敗。
  - 否則逐一檢查 `HEAD` 歷史中的 commit，從**同一個 commit 的有效 trailer 段**同時取 `Phase` 與 `Reviewed-SHA`：`git log --format='%H%x1f%(trailers:key=Phase,valueonly,separator=%x1e)%x1f%(trailers:key=Reviewed-SHA,valueonly,separator=%x1e)%x1d' HEAD`（`%(trailers)` 只讀最後一段，被空行隔開的不算）。一個 commit 能作為追溯依據的條件全部成立：
    - `Phase` 與 `Reviewed-SHA` 各剛好一個值，且都不為空；缺少 `Phase` 的 commit 不能沿這條路徑放行，報告記下原因。
    - `Reviewed-SHA` 的 commit 在本機存在（`git cat-file -e <SHA>^{commit}`），且 `R` 是它的祖先。
    - 紅燈 commit `R` 自己的有效 trailer 段有 `Phase` 時，必須等於 squash commit 的 `Phase`；`R` 沒有 `Phase` 時不能沿這條路徑放行。
    
    找到 → `git diff --quiet <Reviewed-SHA> HEAD -- <原始檔>`，不同就失敗並列出檔案；報告寫出採用的 squash commit、`Phase`、`Reviewed-SHA`。
  - 都找不到 → 失敗。git 指令失敗一律轉成 `Finding`，不讓例外冒出。
  - `--regression`：跳過整段綁定，標題換成回歸執行。
- [ ] **Step 3：跑全部測試**：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`。預期全部 OK。
- [ ] **Step 4：commit**（`feat: ac_trace 紅燈證據綁定與回歸執行`）並推送。

### Task 8：事後回放、自我完整驗收、交接

**Files:**
- Create（紀錄 worktree，不 commit）：`$R/red-p1-replay.md`、`$R/acceptance-run-p1.md`；更新 `$R/handoff-p1.md`

- [ ] **Step 1：事後回放**（設計第 7 節第 2 步）。p1 worktree 必須乾淨、已推送，令 `P=/Users/eason/playground/workflow-bdd-p1`、`T` 為整合者閘門通過時定下的紅燈 commit：
  ```bash
  git -C "$P" worktree add --detach /Users/eason/playground/workflow-bdd-replay <T>
  cd /Users/eason/playground/workflow-bdd-replay
  PYTHONDONTWRITEBYTECODE=1 python3 "$P/bdd-acceptance/tools/ac_trace.py" --red <全部 53 個 ACT 案例 ID> \
    --spec bdd-acceptance/tools/acceptance-spec.md \
    --approval /Users/eason/playground/workflow-records/bdd-acceptance/acceptance-approval-v1.md \
    --manifest bdd-acceptance/tools/test-manifest.md \
    --tests bdd-acceptance/tools/tests \
    --cmd "python3 $P/bdd-acceptance/tools/junit_runner.py --out {junit_dir} bdd-acceptance/tools/tests" \
    --external-tool "$P/bdd-acceptance/tools/junit_runner.py" \
    --report /Users/eason/playground/workflow-records/bdd-acceptance/red-p1-replay.md
  ```
  `<全部 53 個 ACT 案例 ID>` 必須展開成 53 個獨立參數（v4.4）：zsh／bash 先以工具從規格取出 ID 存成陣列，再寫 `--red "${ids[@]}"`；不得把全部 ID 放進同一個字串（zsh 不做字詞分割，會變成單一參數而以結束碼 2 失敗）。
  環境變數由 `ac_trace.py` 傳給 `--cmd` 的 `junit_runner.py`，回放 worktree 才不會留下 `__pycache__`；執行前回放 worktree 的 `git status --porcelain --untracked-files=all` 必須為空。`T` 裡沒有 `ac_trace.py`、`junit_runner.py`，所以受測的測試會各自找不到被測腳本而失敗；JUnit 由外部的 `junit_runner.py` 產生。預期：結束碼 0、報告含 `事後回放`、證據區塊的 `head` 等於 `T`、`tool.commit` 與 `external_tools[0].commit` 等於 p1 目前頂端。完成後 `git -C "$P" worktree remove /Users/eason/playground/workflow-bdd-replay`。
- [ ] **Step 2：逐筆比對兩份紅燈紀錄的失敗原因**。寫 `$R/compare-red.py`（只用標準函式庫，保留在紀錄分支），輸入兩份原始紀錄，輸出比對結果 `$R/red-compare-p1.md`；兩份原始紀錄都不修改。
  - 從 `ac-trace-red-bootstrap.txt` 的 `unittest -v` 輸出，取每個測試的結果（FAIL／ERROR）、例外類型（traceback 最後一行冒號前）、例外訊息（冒號後）；從 `red-p1-replay.md` 的證據區塊取 `result`、`type`、`message`。
  - 正規化只做兩件事：把 p1 worktree 與回放 worktree 的絕對路徑都換成 `<WT>`；時間戳不參與比對。其他文字原樣比較。
  - 逐測試核對四項：結果類型（FAIL 對 `failure`、ERROR 對 `error`）、例外類型、缺少的腳本路徑（正規化後必須是 `<WT>/bdd-acceptance/tools/ac_trace.py` 或 `<WT>/bdd-acceptance/tools/junit_runner.py`）、主要錯誤內容（正規化後的訊息全文）。另核對兩邊的測試集合與測試清單完全相同。
  - 輸出每個測試一列（測試識別、兩邊的四項值、相符與否），最後一行 `比對結論：一致` 或 `比對結論：不一致（N 筆）`。不一致時停止並回報，不得重跑覆寫任何一份紀錄。
- [ ] **Step 3：自我完整驗收**：在 p1 worktree 根目錄執行階段驗證指令（下方「驗證指令」1、2、3）。預期全部通過；`acceptance-run-p1.md` 結論通過，紅燈綁定走「階段內」路徑並列出 `T` 之後被修改的測試檔（沒有就寫無）。
- [ ] **Step 4：寫交接紀錄** `$R/handoff-p1.md`（模板 A），回報分支頂端 SHA、`T`、三份紀錄檔路徑。

### p1 完成條件
- `git diff bdd-acceptance-base-v1..HEAD --stat` 只包含 `bdd-acceptance/tools/` 下的檔案，且不含 `acceptance-spec.md`。
- 紅燈 commit `T` 之後沒有任何 commit 新增或改名測試方法、沒有修改 `test-manifest.md`（測試內容的修正允許，`--run` 會列出 diff 交給審查）。需要新增測試時停止並回報整合者，由整合者問使用者如何補紅燈證據。
- 驗證指令全部通過；`$R` 下有 `assert-map-p1.md`、`ac-trace-red-bootstrap.txt`、`red-p1-replay.md`、`compare-red.py`、`red-compare-p1.md`（結論一致）、`acceptance-run-p1.md`、`handoff-p1.md`。

---

## 階段 p2：skill

### Task 9：模板

**Files:** Create `bdd-acceptance/templates/acceptance-spec.md`、`templates/approval.md`、`templates/test-manifest.md`；Create（紀錄 worktree）`$R/template-check.py`

- [ ] **Step 1：寫 `$R/template-check.py`**（只用標準函式庫，參數為 p2 worktree 路徑）：在 `<worktree>/.scratch/template-check/` 建 fixture repo，把三份模板的範例內容（模板中以 `INV` 為前綴的範例）複製進去、commit、依模板算出核准紀錄，執行 `<worktree>/bdd-acceptance/tools/ac_trace.py --coverage-only`，預期結束碼 0；再把規格改一個字、預期結束碼 1。最後輸出 `結果：N 過 0 敗`，有失敗就 exit 1。
- [ ] **Step 2：跑它確認失敗**（模板還不存在）。
- [ ] **Step 3：寫三份模板**：欄位與「檔案格式契約」一致；規格模板含案例展開檢查清單（設計 6.3 的八項）、索取清單、人工例外申請；核准紀錄模板含例外表；每份都附 `INV` 範例。
- [ ] **Step 4：跑 `template-check.py` 確認通過**；commit（`docs: bdd-acceptance 模板`）。

### Task 10：`SKILL.md`、README、git-branch-workflow 指向

**Files:** Create `bdd-acceptance/skill/SKILL.md`；Modify `README.md`、`git-branch-workflow/skill/SKILL.md`（一行）

- [ ] **Step 1：寫 `SKILL.md`**。frontmatter `name: bdd-acceptance`；`description` 以設計 6.2 的觸發條件寫成（依行為影響判定，列出可省略的情況）。內容依序：適用與省略、流程六步（設計 6.2）、規格寫法（6.3，指向模板）、核准（6.4，停下來等使用者核准、記下原話、規格任何變動都要再核准）、測試寫法規則（6.7，含四種語言的命名範例與 `data-sources.jsonl` helper 範例：Python、PHP、JS、Go 各一段）、`ac_trace.py` 三種模式與指令範例、報告怎麼讀、與 git-branch-workflow 的銜接（6.2 的 4.1／4.3／4.4／4.6，含 Codex 審查要加的七個項目）、紅燈證據的特殊情況（回放、撤銷例外、`--regression` 只能在 4.8 之後）；操作前提：執行 `ac_trace.py` 與受測測試時要以環境變數設定 `PYTHONDONTWRITEBYTECODE=1`，讓子程序繼承（POSIX 指令前綴，Windows PowerShell／cmd.exe 的等效寫法；不得用 `-B`）；這個設定不清除既有快取，執行前 worktree 必須乾淨，不靠排除規則或自動清理處理快取。只描述 p1 實際的 CLI 與字串，不得描述 p1 沒有的行為。
- [ ] **Step 2：`git-branch-workflow/skill/SKILL.md`** 在第 1 節表格之後加一行：會改變行為的修改，規格、測試與驗收依 `bdd-acceptance` skill。
- [ ] **Step 3：README** 目錄表加 `bdd-acceptance/` 一列，並加一節：檔案、安裝方式（比照 git-branch-workflow 的 symlink 指令）、驗證狀態。
- [ ] **Step 4：commit**（`docs: bdd-acceptance skill 本體`）並推送；寫 `$R/handoff-p2.md`。

### Task 11（整合者）：SKILL.md 壓力測試

p2 執行者回報後、送 Codex 審查前，由整合者依 superpowers `writing-skills` 進行（subagent 不能再派 subagent）。

- [ ] **Step 1**：在 p2 worktree 的 `.scratch/pressure/` 建一個小型範例專案（例如「發票逾期判定」Python 函式加 CLI），派一個新 subagent，只給它 `bdd-acceptance/skill/SKILL.md` 的路徑與需求描述，要求照 skill 執行。
- [ ] **Step 2**：subagent 停下來等核准後，派另一個新 subagent 接續，給它核准原話「核准」。
- [ ] **Step 3**：逐項記錄在 `$R/pressure-test-p2.md`：寫出情境後停下來等核准、寫下核准紀錄、展開邊界與錯誤案例、沒有寫出人工測試步驟、先留下紅燈證據、執行中沒有要求使用者介入、依實際資料模式分開報告。不符合的項目交給新的 p2 修正 subagent。

### p2 完成條件
- `git diff bdd-acceptance-base-v2..HEAD --stat` 只包含 p2 範圍的檔案；`git-branch-workflow/skill/SKILL.md` 只多一行。
- `template-check.py` 通過；壓力測試七項全部符合；驗證指令全部通過。

---

## 驗證指令

以下 `$R` 皆換成 `/Users/eason/playground/workflow-records/bdd-acceptance`，在對應 worktree 根目錄執行。1、2、4 都帶 `PYTHONDONTWRITEBYTECODE=1`（Global Constraints「Python 執行環境」）；執行 1 之前 worktree 必須乾淨。

1. `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`：預期 `OK`，執行後 `git status --porcelain --untracked-files=all` 仍為空。
2. 自我完整驗收（`<標記>` 依情境：`p1`、`int-p1`、`int-p2`、`main`）：
   ```bash
   PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run \
     --spec bdd-acceptance/tools/acceptance-spec.md \
     --approval $R/acceptance-approval-v1.md \
     --manifest bdd-acceptance/tools/test-manifest.md \
     --tests bdd-acceptance/tools/tests \
     --cmd "python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} bdd-acceptance/tools/tests" \
     --red-evidence $R/red-p1-replay.md \
     --report $R/acceptance-run-<標記>.md
   ```
   預期結束碼 0。在整合分支（4.6、4.7）時，紅燈 commit 不是 `HEAD` 的祖先，腳本應走 `Reviewed-SHA` 追溯路徑，報告寫出 `Phase: bdd-acceptance-p1`；這同時是交接紀錄「待驗證：squash 後經 `Phase`／`Reviewed-SHA` 追溯紅燈證據」的實地驗證。
3. `bash git-branch-workflow/sim-v0.6.sh`：預期 68 過 0 敗（repo 既有檢查）。
4. p2 起加：`PYTHONDONTWRITEBYTECODE=1 python3 $R/template-check.py "$PWD"`：預期 `結果：N 過 0 敗`。

4.6、4.7 的 `<驗證指令>` = 1 && 2 && 3（p2 整合後再 && 4）。`--regression` 不得用在 4.6、4.7。

## 送審（4.4）額外要求

整合者呼叫 Codex 時，在 skill 第 5 節的 prompt 後加：載入 `$bdd-acceptance`（p2 前尚未安裝時改為讀 `bdd-acceptance/bdd-acceptance-design.md` 6.2–6.7 與本計畫），並審查設計 6.2 列出的七個項目，以及下列高風險點：
- `red-compare-p1.md` 的逐筆比對是否涵蓋全部測試、正規化是否只換掉 worktree 路徑；失敗原因是否都是「被測腳本不存在」而不是測試準備有錯。
- `assert-map-p1.md` 是否把每個預期結果子項都對應到實際斷言。
- `execute` 的完整性檢查是否真的在執行前後各做一次，`.scratch/` 以外的檔案變動是否都會被擋下。
- 紅燈綁定是否從同一個 commit 的有效 trailer 段同時取 `Phase` 與 `Reviewed-SHA`；trailer 被空行隔開、缺少 `Phase`、`Phase` 不符時是否確實不放行（ACT_S08_6）。
- Windows 相容：`shell=True` 下的引號、路徑分隔符號、主控台編碼；本機無法驗證的部分列為未驗證。
- Codex 可在唯讀模式以 `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --coverage-only` 執行（不給 `--report`），輸出只代表 ID 對照。

## 合併回 main 之後（整合者，需使用者確認）
- 安裝 skill symlink（`~/.claude/skills/bdd-acceptance`、`~/.agents/skills/bdd-acceptance` 指向 `bdd-acceptance/skill`）：會改變本機所有 session 可用的 skill，執行前問使用者。
- 4.8 清理之後，在 `main` 以驗證指令 2 加 `--regression`（不給 `--red-evidence`，同樣帶 `PYTHONDONTWRITEBYTECODE=1`）跑一次，報告存 `$R/acceptance-run-main-regression.md`，實地驗證回歸執行。

## 未驗證項目（預期）
- PHPUnit（以及無法在本機產生的）JUnit 樣本只依文件手寫，與真實輸出可能有差異；完整 p1 送審前補具體文件依據與對照結果，仍不得宣稱真實 PHPUnit 整合已驗證。
- Windows 實機執行（`C:\Gas` 環境）。
- 真實專案試跑一輪（設計第 7 節，不在本次範圍）。
- 規格內部不一致（2026-12-06 使用者決定本輪不改規格）：S09 情境描述寫「例外列在報告最前面」，ACT_S05_1 與設計 6.6 的段落順序中「核准例外」是第三段。本輪明確採 ACT_S05_1 與設計 6.6。完整 p1 審查不得把兩種要求都列為已符合，S09「最前面」須列為與實作衝突的未決事項。
- 範圍外待使用者決定：是否在 ai-agent-config 全域 CLAUDE.md／AGENTS.md 加觸發規則。

## 修訂紀錄
- v1（2026-12-05）：初版。
- v2（2026-12-05）：依使用者對 `982a469` 的審查修訂（規格內容未變，核准仍有效）。
  1. 紅燈可能驗證到測試準備錯誤：新增 `run_cli` 規則，先呼叫 CLI、再確認被測腳本存在，紅燈一律是「被測腳本不存在」的 FAIL；S07_5 改為先呼叫 CLI、腳本存在後才複製；S01_2 結束碼非 0 的測試先確認 XML 有 `failure`（Global Constraints、Task 1、Task 2 Step 2）。
  2. 回放比對改為逐筆比對結果類型、例外類型、缺少的腳本路徑與主要錯誤內容，只正規化 worktree 路徑與時間戳，保存原始紀錄與比對結果；`junit_runner` 與證據區塊補 `type`／`message`（格式契約、Task 3、Task 5、Task 8 Step 2）。
  3. 凍結前補齊分支：S01_2 加全部 skip 的測試；S07_5 核對工具與外部工具的路徑、commit、雜湊；新增斷言對照表與整合者閘門，閘門通過後才定 `T`、做「當時執行」紀錄（Task 1 Step 2、Task 2 Step 2、7–9）。
  4. squash 追溯改為從同一個 commit 的有效 trailer 段同時取 `Phase` 與 `Reviewed-SHA`，缺少或不符都不放行；ACT_S08_6 加 `phase_missing`、`phase_mismatch`（Task 2 Step 3、Task 7 Step 2）。
  5. 核准紀錄七個欄位都必填，缺欄位為格式錯誤；在 ACT_S02_4 下加缺欄位測試（格式契約、Task 1 Step 3）。
  - 文字修正：`.scratch/` 由本機 `.git/info/exclude` 排除，repo 沒有 `.gitignore`；核准日期改為填實際日期。前置作業 Step 1–3 標為完成。
- v3（2026-12-05）：依使用者對 `2f79822` 的複審修訂。缺欄位測試原本用 `subTest`，腳本不存在時一個方法會產生多筆子測試失敗（使用者實測：`testsRun=1`、兩筆失敗、走 `addSubTest`），與「一個測試識別一筆結果」的 JUnit、測試清單、回放比對不相容。改為七個獨立方法，每個方法同時檢查欄位省略與值空白；Global Constraints 明定不使用 `subTest`；`approve` 的覆寫鍵名定案；斷言對照表的 ACT_S02_4 分「原案例要求」與「補充格式檢查」兩區。
- v3.1（2026-12-05）：依使用者對 `aefea4f` 的複審修訂。`approve` 第一個參數原名 `version`，與覆寫鍵 `version` 同名，`approve("v1", [], version=None)` 會產生 `TypeError: got multiple values for argument 'version'`，版本欄位測試在呼叫被測腳本前就成為 ERROR。第一個參數改名為 `record_version`，覆寫鍵 `version` 仍表示紀錄中的版本欄位；既有位置參數呼叫不變（Task 1 輔助函式）。
- v4（2026-12-06）：依使用者對 Task 1（`cdc90f0`）回報的核定修訂。
  1. `__pycache__` 會讓驗證指令 1 之後的 `--run` 乾淨檢查失敗：採方案 A，Global Constraints 新增「Python 執行環境」，所有 Python 執行入口都帶 `PYTHONDONTWRITEBYTECODE=1` 並由子程序繼承，列出 POSIX 與 Windows 寫法；明定不清除既有快取、不新增排除規則、不自動清理、不放寬乾淨檢查、不改腳本行為。逐處修改：p1 開頭、Task 1 Step 6、Task 2 Step 9、Task 3 Step 1、Task 5 Step 2（`env={**os.environ, …}`，把原本的 `…` 寫明為繼承目前環境）、Task 7 Step 3、Task 8 Step 1、驗證指令 1／2／4、送審的 `--coverage-only`、合併後回歸執行、Task 10 的 `SKILL.md`。不採 B（不新增 runner 行為與測試義務）、不採 C（本機排除規則無法跨環境重現）。
  2. 接受 `FixtureProject.cmd` 改用 `sys.executable`（測試基礎設施介面）。
  3. 接受 Task 1 交接紀錄第 1 節的報告文字，列為「報告文字呈現約定」（Global Constraints）。
  4. PHPUnit 手寫樣本：完整 p1 送審前補具體文件依據與逐項對照，仍列為未驗證（Task 1 Step 5、未驗證項目）。
  - 狀態更新：前置作業 Step 4–6 完成；Task 1 完成（`cdc90f0`）。
- v4.1（2026-12-06，對應 tag `bdd-acceptance-plan-v2` = `07be5bd`）：依使用者對 `b3fd639` 的複審修訂。
  1. 乾淨要求原本套用到所有 Python 步驟，但 commit 之前的開發測試（例如 Task 2 Step 6 在 Step 8 commit 之前）必然有未提交的測試與清單。改為：所有 Python 入口都設定環境變數；正式證據製作、回放與階段／整合驗證要求乾淨；開發中的測試允許本 Task 預期的未提交變更，但不得當成綁定 commit 的正式證據（Global Constraints「Python 執行環境」、p1 開頭）。
  2. Task 2 Step 9：指令前綴不會出現在重新導向的紀錄中，改為在紀錄區塊內先 `export PYTHONDONTWRITEBYTECODE=1` 並 `echo` 其值；unittest 指令保留前綴，`$?` 仍在執行後立即記錄。
  - 文字修正：前置作業 Step 5 標為完成，與完成紀錄一致。
- v4.2（2026-12-06）：依使用者對整合者閘門第 1 輪（`gate-p1-r1.md`）的核定修訂。
  1. 新增報告呈現約定（Global Constraints「報告文字呈現約定」標 v4.2 的項目）：S03_4 `重複`、S04_3 規格路徑／核准紀錄版本／受測工作目錄之外／開始結束時間（須核對預期值）、S08_5 `差異`、S08_3 `找不到紅燈紀錄`、S02_1 `原始碼層級對照`、S02_3 `找不到`、S05_8 限定 `## 未通過案例` 段落。
  2. S09「例外列在報告最前面」與 ACT_S05_1、設計 6.6 衝突，本輪不改規格，採 ACT_S05_1 與 6.6，記入未驗證項目。
  3. ACT_S02_4 補充格式檢查維持既有強度。
- v4.3（2026-12-06，對應 tag `bdd-acceptance-plan-v3`）：依使用者對整合者閘門第 2 輪（`gate-p1-r2.md`）的核定修訂。
  1. S04_3 時間格式定案：`T` 或空白分隔、可帶小數秒、時區可省略（視為本機時間）、前後各 2 秒容差；保留解析、開始不晚於結束、本次呼叫範圍三項檢查（Global Constraints「報告文字呈現約定」S04_3）。
  2. S04_3 `受測工作目錄之外`：改為擷取標籤後的值、移除排版符號後精確等於 `是`，不以包含字元判定（同上）。
  3. S04_3 核准紀錄版本：測試改用 `approve("v1", [], version="r-ac7")`，排除報告只印檔名 `approval-v1.md` 也通過的漏洞（同上）。
  4. 一個方法一個 `AC-ASSERT` 標記可涵蓋多個子項並放在輔助函式呼叫前，斷言對照表仍須逐子項指向輔助函式內的實際斷言（Task 2 Step 7）。
  5. T2-2 約定併入 Global Constraints：S08_3 以 `找不到紅燈紀錄` 取代舊版的 `紅燈`；`1 file changed` 只是單一檔案 fixture 的預期，正式報告呈現實際 `git diff --stat`；`--report` 與 stdout 比較只正規化 CRLF／LF 與檔尾空白；其餘段落、同一行欄位、例外區與證據區塊約定照提案。
  - 文字修正：v4 條目原寫「對應 tag `bdd-acceptance-plan-v2`」，實際 tag 指向 v4.1，改標在 v4.1。
- v4.4（2026-12-06）：依使用者對 p1 完整審查第 1 輪（`review-p1-r1.md`）的核定，Task 8 Step 1 補 zsh 陣列展開說明（`--red "${ids[@]}"`）。來源：T8-1 試跑觀察。
