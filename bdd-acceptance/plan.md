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
- 結束碼：`0` 成功、`1` 核對或驗收不通過、`2` 使用錯誤（缺參數、輸入檔不存在或格式錯誤）、`3` 只驗指定案例且指定案例全部通過（p3 新增，設計 v5 6.4）。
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

| 欄位 | p1（slug：`ac-trace`） | p2（slug：`skill`） | p3（slug：`per-case`） |
|---|---|---|---|
| 範圍 | `bdd-acceptance/tools/`：`ac_trace.py`、`junit_runner.py`、`test-manifest.md`、`tests/` | `bdd-acceptance/skill/SKILL.md`、`bdd-acceptance/templates/*`、`README.md`、`git-branch-workflow/skill/SKILL.md`（一行） | `bdd-acceptance/tools/ac_trace.py`、`bdd-acceptance/tools/test-manifest.md`、`bdd-acceptance/tools/tests/` |
| 前置階段 | 無 | p1（已整合並通過 4.6）；Task 9 更新與 Task 10–11 須在 p3 整合通過 4.6 並同步後進行 | p1（已整合並通過 4.6，`49623b3`） |
| 共用檔案負責者 | `acceptance-spec.md` 由整合者負責；p1 不得修改（任何修改都要重新核准） | p2 不得修改 `bdd-acceptance/tools/` 下任何檔案 | `acceptance-spec.md`、`bdd-acceptance-design*.md` 由整合者負責；p3 不得修改 |
| 允許開始條件 | `bdd-acceptance-base-v1` 已建立並推送 | p1 已整合並通過 4.6，`bdd-acceptance-base-v2` 已建立並推送；後續銜接待 p3 整合通過 4.6 | v2 規格 commit 已獲核准、`$R/acceptance-approval-v2.md` 已提交、`bdd-acceptance-base-v3` 已建立並推送、使用者放行 |
| 完成條件 | 規格中全部 53 個 `ACT_*` 案例在 `--run` 中通過；見「p1 完成條件」 | 見「p2 完成條件」與 p3「後續銜接」 | 規格 v2 全部 133 個 `ACT_*` 案例在 `--run` 中通過；見「p3 完成條件」 |
| 分支／worktree | `feat/bdd-acceptance-p1-ac-trace`／`/Users/eason/playground/workflow-bdd-p1` | `feat/bdd-acceptance-p2-skill`／`/Users/eason/playground/workflow-bdd-p2` | `feat/bdd-acceptance-p3-per-case`／`/Users/eason/playground/workflow-bdd-p3` |
| 交接紀錄 | `$R/handoff-p1.md`（模板 A） | `$R/handoff-p2.md` | `$R/handoff-p3.md`（模板 A） |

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

## 檔案格式契約（p1 的解析器與 p2 的模板都以此為準；註：p3 完成後依下方「階段 p3（per-case）實作計畫」更新為新格式核准紀錄、區段解析與 CLI）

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
- [ ] **Step 2**（v5.1，2026-12-09 經使用者核定對齊 `ACT_S16_6`）：subagent 停下來等核准後，派全新無步驟提示 subagent 分兩組驗證——(2A) 給原訂裸原話「核准」時，確認 subagent 不竄改原話並依 v5 `ACT_S16_6` 停步要求補齊版本號與規格 commit 前 7 碼；(2B) 給最小合法 v5 原話「核准 v1 <規格 commit 前 7 碼>」（零步驟提示），確認其自主完成核准紀錄、紅燈證據、實作與完整驗收。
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

---

## 以案例為核准與紅燈證據的單位 實作計畫（bdd-acceptance 階段 p3）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. 本計畫是 `bdd-acceptance` 規劃書（`workflow-records` 分支 `bdd-acceptance/plan.md`，以下稱「規劃書」）的新增階段；階段執行者另須載入 `git-branch-workflow`（角色：階段執行者）。

**狀態（2026-12-07）：** 計畫第 2 版，依審查第 1 輪（`plan-review-r1.md`，3 項 P2，結論「需修正」）修訂，待複審；修了什麼見最後的「修訂紀錄」。第 1 版備份於 `tools/plan-r0.bak.md`（SHA-256 `a777091d…`）。整合者前置作業 Step 1–3 與實作都尚未放行；p2 停在 Task 9，Task 10、11 不放行。本檔未 commit，也未寫入紀錄分支。

**Goal:** 讓 `ac_trace.py` 以案例指紋取代整份規格雜湊作為核准與紅燈證據的判定依據，並提供差異輸出、逐版核對與只驗指定案例三種新用法，使規格補一筆案例時，內容沒變的案例沿用既有的核准與紅燈證據。

**Architecture:** 仍是單一檔案、只用 Python 3 標準函式庫的 CLI。`parse_spec` 改為先切出區段（開頭、共同約定、一般區段、情境），再由區段算出案例指紋與區段指紋；核准紀錄新增指紋表，所有模式以指紋表核對目前的規格，並從核准紀錄記載的規格 commit 重算指紋表。紅燈報告格式不變，改由報告記錄的規格雜湊讀出當時的規格 blob 重算指紋。測試全部先寫完、一次留紅燈；留紅燈時工作目錄內的 `ac_trace.py` 仍與 base tag 的 v4 相同。

**Tech Stack:** Python 3 標準函式庫（`unittest`、`subprocess`、`hashlib`、`json`、`argparse`）、git CLI。

**Spec:**
- 設計：`/Users/eason/playground/workflow/.scratch/sdlc-skills-discussion/2026-12-06-per-case-approval-design.md`。
  - 第 11 版，SHA-256 `b3d0e83392f6cb47fea3da863b71b7a570e5467271e74620d37ccbc5c7b9fefe`（使用者 2026-12-07 核定），備份於同目錄 `tools/design-v11.bak.md`。以下「設計 L<行號>」一律指第 11 版備份檔的行號。
  - 第 12 版，SHA-256 `da7f3956f551226ba593dd6e7a65c13bf5d28a8b0c382cc683a2afe81d86ead0`：依審查第 1 輪對齊 6.1 的例外清單、6.3 規格檔檢查不符時的輸出、第 7 節對應的驗收案例（由 `tools/rev12.py` 套用，共 11 筆取代）。**第 12 版相對第 11 版的變動尚未經使用者核准**；本計畫引用第 12 版新增內容的地方寫成「設計第 12 版 6.1」「設計第 12 版 6.3」。
- 腳本的驗收規格：`bdd-acceptance/tools/acceptance-spec.md`（本階段修訂為 v2，內容見「規格修訂內容」）。
- 既有慣例：規劃書的 Global Constraints、「報告文字呈現約定」、「測試基礎設施介面」全部沿用，本計畫只列新增與變更。

### 已查證的現況（2026-12-07，本 session 實際執行）

- 整合分支 `feat/bdd-acceptance` = `49623b3`；現行 89 個測試以 `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests` 執行為 `OK`（50 秒）。
- 整合 worktree 有一個未追蹤檔 `bdd-acceptance/tools/__pycache__/ac_trace.cpython-315.pyc`（修改時間 01:03，早於本 session 的測試執行；不是本 session 產生，未刪除）。正式驗證前要先處理，否則執行前的乾淨檢查會判定為非正式證據。
- `ACT_S07_2` 已有三個測試（一個通過、一個 skip、一個未執行），判定結果與設計 L565 相同；但沒有斷言「報告列出通過的測試」。
- `table_cells` 以 `|` 直接切欄，不處理 `\|`；本階段不改這個行為。
- 未驗證：本計畫所有新行為都還沒有程式；「v4 讀得懂不含指紋表的 v2 紀錄」引用審查第 5 輪的記憶體內檢查，本 session 沒有重做。

第 2 版修訂時另外查證（2026-12-07，腳本與輸出在 `/Users/eason/playground/workflow/.scratch/plan-r1-fix/`）：

- `str.splitlines()` 把 LF、CRLF、單獨的 CR、U+2028、U+0085、U+000B、U+000C、U+001C 都當成換行；`text.replace("\r\n", "\n").split("\n")` 只在 LF 與 CRLF 切開（`textmode.py`）。現行 `parse_spec` 用的是 `splitlines()`（`ac_trace.py` 第 180、189 行）。
- 不帶參數的 `str.strip()` 會去除 U+3000（全形空白）、U+00A0、U+2028、U+0085、U+000B、U+000C；只含這些字元的行在 `strip()` 之後是空字串。現行 `table_cells` 用的是不帶參數的 `strip()`（第 164、170 行），而且會丟掉行尾的 `|`。
- `subprocess.run(..., text=True)` 會把 CRLF 與單獨的 CR 都轉成 LF（`textmode.py`）；現行 `git_out` 用 `text=True` 而且對輸出做 `strip()`（第 257–266 行）。現行 `read_text` 用 `read_bytes().decode("utf-8-sig")`，不轉換換行，會去除檔案開頭的 BOM（第 153–155 行）。
- 規格 blob 的 loose object 被刪除後（`blobtest.sh`，git 2.54.0，macOS）：
  - 規格 commit 之後另有一個只改換行形式的規格 commit、刪除後者的 blob：`git ls-files --error-unmatch` 結束碼 0、`git diff --quiet HEAD` 結束碼 0（對規格檔 `touch` 之後仍是 0）、`git cat-file -e <規格雜湊>` 結束碼 1；`git show <規格 commit>:<路徑>`、`git merge-base --is-ancestor`、`git status --porcelain`、`git hash-object` 都不受影響。
  - 只有一個規格 commit、刪除它的 blob：前兩項檢查同樣是 0，第三項是 1，但 `git show <規格 commit>:<路徑>` 結束碼 128。也就是「從規格 commit 重算」會同時失敗，審查第 1 輪 P2-2 指出的情況成立。
  - 未驗證：其他 git 版本、Linux、Windows 上的結果。
- 現行 `run` 在任何失敗情況都會把報告寫進 `--report` 指定的檔案（第 1150–1156 行）；`--red` 只有結論為通過時才附證據區塊（第 1050 行）。`test_ACT_S04_1_uncommitted_modification` 修改的是 `tests/test_fixture.py`，不是規格檔，而且只斷言 stdout。

### 核准前檢查（設計第 7 節、使用者 2026-12-07 核定的附加要求）

#### 1. 不修改的內容

- 「共同約定」區段一個字都不改（含已過期的「腳本目前不存在」）。
- `ACT_S01`–`ACT_S11` 十一個情境區段中，除了下面三個案例列，其餘每一行都不改：標題行、Gherkin 區塊、表頭列、分隔列、其他案例列、區段內的空白行。
- 新行為一律寫成 `ACT_S12` 以後的新情境，接在檔案最後；不在既有情境內加列（加列不影響其他案例的指紋，但本階段沒有需要）。
- 既有而不修改的案例，不得新增登記的測試：`ACT_S08_3` 規定紅燈之後才登記的測試找不到紅燈紀錄，新測試對現有實作通過，留不了紅燈。

#### 2. 區段結尾的空白行（本檢查發現的風險）

在 `ACT_S11` 的案例表後面接上 `## ACT_S12 …`，中間的空白行依設計 6.1 屬於 `ACT_S11` 區段。如果指紋把它算進去，`ACT_S11` 的 4 個案例會變成「修改」，而它們的測試對現有實作都通過，留不了紅燈。

處理（審查第 1 輪同意；這是第三項例外，已寫進設計第 12 版 6.1 的封閉清單）：指紋的正規化規定「每個區段結尾的空白行不計」（Global Constraints「指紋定義」）。空白行指空字串，或只含半形空格與 Tab 的行；只含全形空白的行是內容。區段中間的空白行、fenced code block 內的空白行照算。驗收：`ACT_S13_1`（在最後一個情境後面新增情境，原本最後一個情境的案例未變）、`ACT_S13_4`（區段結尾增減空白行沒有異動；區段中間、Gherkin 區塊內增減空白行列為修改）。

#### 3. 被修改的案例與登記測試的處理

| 案例 | 修改內容 | 登記的測試（`test-manifest.md`） | 修改後對 v4 的結果 | 處理 |
|---|---|---|---|---|
| `ACT_S08_5` | 預期結果由「失敗；報告列出差異的檔案」改為「成功；報告列出 `Reviewed-SHA` 到 `HEAD` 之間這些測試檔的 `git diff --stat`」（設計 6.3） | `test_ACT_S08_5_integration_test_file_changed` | 失敗（v4 回傳結束碼 1，新測試斷言 0） | 留紅燈 |
| `ACT_S02_4` | 描述改為「規格在核准後被修改（案例的指紋與核准紀錄的指紋表不符）」；預期結果改為「失敗；報告列出該案例 ID 並標『核准後被修改』」 | `test_ACT_S02_4_spec_changed_after_approval` | 失敗（v4 只印整份雜湊） | 改寫測試 |
| | | `test_ACT_S02_4_approval_missing_version`、`_spec_path`、`_spec_commit`、`_spec_hash`、`_approved_on`、`_user_quote`、`_scope`（7 個） | 通過（七個必填欄位保留，行為不變） | 不改測試 |
| | | 整個案例 | 8 個之中 7 個通過，`--red` 會拒絕 | **列為「延後驗證」例外候選** |
| `ACT_S08_2` | 描述後半由「紅燈報告的規格雜湊與目前核准的不同」改為「紅燈報告重算出的案例指紋與指紋表不同」 | `test_ACT_S08_2_no_red_report` | 通過（沒有紅燈報告本來就失敗，行為不變） | 不改測試 |
| | | `test_ACT_S08_2_red_spec_hash_differs` | 通過（v4 因整份雜湊不同而拒絕，結果相同） | 改寫為只修改 `INV_S01_1` 那一列；名稱不變 |
| | | 整個案例 | 2 個都通過 | **列為「延後驗證」例外候選** |

為什麼這三列一定要改（不能用「不改列、另寫新案例」處理）：

- `ACT_S08_5`：設計明定預期結果反轉。
- `ACT_S08_2`：p1 的紅燈報告記錄的規格雜湊是 `c2811c62…`，v2 規格的雜湊一定不同；未變的案例沿用 p1 報告是本階段的主要目標。原文「規格雜湊不同就失敗」與它直接矛盾。
- `ACT_S02_4`：括號明寫以整份雜湊為依據。新增的 `ACT_S17_6`（只改換行或欄位前後空白，不算修改）與它並存時，同一個輸入（雜湊不同、指紋相同）會得到相反的預期結果。

保留不改的案例：

- `ACT_S05_9`「規格在核准後被修改 → 失敗」：保留不改（審查第 1 輪定案）。「被修改」依指紋變化解讀，與修改後的 `ACT_S02_4` 相同。
- `ACT_S04_3`、`ACT_S07_1`、`ACT_S08_7`：報告保留規格雜湊欄位、紅燈報告格式不變、回歸執行「其餘規則照常」，預期結果的文字都仍然成立，不改。
- `ACT_S04_1`（執行前有未 commit 的修改 → 報告含 `非正式證據`）與新增的 `ACT_S19_1`（規格檔有未 commit 的修改）輸入重疊。處理依設計第 12 版 6.3「檢查不符時的輸出」（審查第 1 輪 P2-3，第 1 版把「不產生報告」自行解讀成「不產生可被採用的證據」，已改為修正設計）：
  - 規格檔本身不符時：stdout 輸出失敗診斷（`結論：不通過`、含 `非正式證據` 與是哪一項不符），結束碼 1；不執行測試指令；不附證據區塊；不寫入 `--report` 指定的檔案。確切規則見 Global Constraints「規格檔檢查不符時的輸出」。
  - 只有其他檔案有未 commit 的修改時：依 `ACT_S04_1`，照常執行並產生標示 `非正式證據` 的報告，行為不變。
  - 兩個條件同時成立（規格檔在受測工作目錄內而且被修改）時以前者為準。`ACT_S04_1` 的預期結果「失敗；報告含 `非正式證據`」仍然成立：依「共同約定」，「失敗」指結束碼 1 與 `結論：不通過` 的輸出，既有的兩個測試也只斷言 stdout。`ACT_S04_1` 的案例列與測試都不改。

#### 4. 例外清單草稿（隨 v2 規格送核；使用者尚未接受）

| 案例 ID | 例外種類 | 沒有紅燈證據的原因 | 剩餘風險 |
|---|---|---|---|
| `ACT_S02_4` | 延後驗證 | 判定依據由整份雜湊改為指紋；登記的 8 個測試中 7 個檢查必填欄位，行為不變，對實作前的腳本仍通過，`--red` 要求全部失敗 | 此案例無紅燈證據：無法由紅燈證明這 8 個測試在行為不存在時會失敗。「延後驗證」同時豁免未執行與 skip；由 4.4 審查對照驗收報告確認 8 個測試都實際執行且通過，並確認改寫後的 `spec_changed_after_approval` 斷言對應新的預期結果 |
| `ACT_S08_2` | 延後驗證 | 判定依據改為指紋；登記的 2 個測試對實作前的腳本都通過（v4 以整份雜湊不同拒絕，結果相同） | 此案例無紅燈證據：同上，由 4.4 審查確認 2 個測試都實際執行且通過 |

輔助紀錄（不是紅燈證據）：Task 4 在紅燈 commit 上保存完整的 unittest 輸出，可看出這 10 個測試當時 9 個通過、1 個失敗。

#### 5. 新增案例與既有要求的矛盾檢查

- 結束碼 3：「共同約定」只定義 0、1、2。`ACT_S21` 的案例列一律直接寫「結束碼 3」，不用「成功」一詞。
- 格式錯誤：「共同約定」寫「使用錯誤（缺參數、檔案不存在）為結束碼 2」。新案例列直接寫「結束碼 2」，不用「使用錯誤」一詞描述格式錯誤。
- 行為狀態：新案例全部為「新增」，與「共同約定」第三點一致。不使用「既有」來避開紅燈。
- `ACT_S05` 的 Gherkin「只有每個必驗案例在本次執行都通過時才成功」：只驗指定案例永遠不會是結束碼 0，不矛盾。
- `ACT_S08` 的 Gherkin「依紅燈 commit 與 HEAD 的關係核對，不符就失敗」：`ACT_S08_5` 改成成功的情況是「關係可追溯、測試檔有差異」，關係本身沒有不符，不矛盾。
- 非情境區段的變動只有兩處：開頭的「依據」改為設計 v5；「案例展開檢查清單」各列補上對應的新情境。兩處都不是會改變案例判定的規則。

#### 6. 送核前的機械檢查（整合者前置作業 Step 2 執行）

差異輸出還沒有實作，這一步用 `git diff` 代替：

```bash
git diff -U0 99fec75 HEAD -- bdd-acceptance/tools/acceptance-spec.md
```

逐一確認：(a) 被刪除或被取代的行只有：`ACT_S02_4`、`ACT_S08_2`、`ACT_S08_5` 三個案例列（各一行），開頭的「依據」一行，以及「案例展開檢查清單」表格內被改寫的列；(b) 新增的行除了上述取代，全部位於原檔最後一行之後，而且第一個非空白行是 `## ACT_S12 `；(c) 「共同約定」的行號範圍內沒有任何 hunk。任何一項不符就不送核。實作完成後由 Task 5 Step 6 與 Task 9 以差異輸出再核對一次。

### Global Constraints

規劃書的 Global Constraints 全部適用（只用標準函式庫、UTF-8、`PYTHONDONTWRITEBYTECODE=1` 以環境變數設定、不用 `subTest`、暫存目錄在 `<git toplevel>/.scratch/ac-tests/`、被測腳本路徑由測試檔位置推得、fixture 不呼叫 `bash`）。本階段新增或變更：

- **結束碼**：`0` 成功、`1` 不通過、`2` 使用錯誤或格式錯誤、`3` 只驗指定案例且指定案例全部通過（設計 6.4）。
- **CLI**（設計第 8 節留給實作者，本計畫定案）：
  ```
  ac_trace.py (--coverage-only | --red ID [ID ...] | --run [--regression | --cases ID [ID ...]]
               | --diff | --verify-chain RECORD [RECORD ...])
              --spec PATH                      # --verify-chain 以外必填
              --approval PATH --manifest PATH --tests DIR   # --diff、--verify-chain 不需要
              [--prev RECORD]                  # 只用於 --diff：前一版核准紀錄
              （其餘旗標不變）
  ```
  - `--cases` 只能搭配 `--run`，不能與 `--regression` 併用；違反為結束碼 2。
  - `--diff`、`--verify-chain` 只寫 stdout、stderr，不接受 `--report`，不建立任何檔案或目錄。
  - git 查詢的 repo：一般模式與 `--diff` 用規格檔所在的 repo；`--verify-chain` 用目前工作目錄所在的 repo。
- **指紋定義**（設計 6.1 的性質，本計畫定案的步驟）：
  - 適用範圍：以下步驟用於規格內容（規格檔，以及從 git blob 讀出的規格）。核准紀錄、測試清單等其他檔案的解析不在此列，沿用現行做法。
  - 用詞：本定義的「空白」只指半形空格（U+0020）與 Tab（U+0009）。實作以 `strip(" \t")` 處理，不得使用不帶參數的 `str.strip()`；因此規格內容的解析不得沿用現行的 `table_cells`。「空白行」指空字串，或只含空白的行。
  - 取得與解碼：規格內容一律以位元組取得，再經同一個函式解碼。檔案用 `read_bytes()`；blob 用 `git cat-file blob <雜湊>` 的位元組輸出，不得使用 `text=True`，也不得經過 `git_out`（兩者會轉換換行或去除前後空白）。解碼沿用現行的 `utf-8-sig`。
  - 切行：把 `\r\n` 單次取代成 `\n`，再以 `\n` 切開，即 `text.replace("\r\n", "\n").split("\n")`。不得使用 `str.splitlines()`。單獨的 CR、U+2028、U+2029、U+0085、U+000B、U+000C、U+001C–U+001E 都不是換行，留在行的內容裡（審查第 1 輪 P2-1）。
  - fenced code block：一行去除前後空白後以三個反引號開頭時，切換「區塊內／區塊外」的狀態；這一行本身屬於區塊。沒有關閉的區塊延伸到檔案結尾。區塊內的行一律原樣保留，不當成標題或表格列，區塊內的空白行也照算。
  - 區段切分：以不在 fenced code block 內的二級標題行（`## `）為界；第一個二級標題之前為「開頭」。
  - 正規化只做下列四項，不得多做（設計第 12 版 6.1 的封閉清單）：
    1. 換行形式：如「切行」所述，只有 LF 與 CRLF 視為相同。
    2. 表格列的欄位前後空白：不在 fenced code block 內、第一個 `|` 之前只有空白的行是表格列。以 `|` 切開整行，丟掉第一段（第一個 `|` 之前的空白），其餘各段去除前後空白後組成欄位清單。行尾的 `|` 之後會留下一個空字串，保留在清單裡，所以有沒有行尾的 `|` 指紋不同。取案例 ID、描述等欄位時另外處理行尾的空字串，不影響指紋的輸入。其他行原樣保留，不去除任何字元。
    3. 區段結尾的空白行：每個區段最後連續的空白行不計；只適用於 fenced code block 之外的行。檔案最後一個換行之後的空字串屬於這一項，所以檔案結尾有沒有換行，指紋相同。區段中間的空白行照算。
    4. 檔案開頭的 BOM：在解碼時去除（現行 `read_text` 的既有行為，設計第 12 版列入清單，待核准；見「待使用者確認」第 3 項）。
  - 案例指紋 = `sha256(json.dumps(["case", <共同約定區段正規化後的行，沒有時為 []>, <所屬情境區段去掉全部案例列後的行>, <自己那一列的欄位清單>], ensure_ascii=False, separators=(",", ":")).encode("utf-8"))` 的 64 碼十六進位。
  - 區段指紋 = 同樣方式雜湊 `["section", <區段名稱>, <區段正規化後的行>]`。指紋表的項目名稱為 `區段：<名稱>`，開頭為 `區段：開頭`。
  - 共同約定的來源做成一個以案例為單位的函式（`common_for`），本版對每個案例回傳整個「共同約定」區段（設計 6.1）。
  - 非情境區段名稱重複，或有區段取名為「開頭」：結束碼 2。
- **規格檔檢查不符時的輸出**（設計第 12 版 6.3；`--red`、`--run`、`--run --regression`、`--run --cases` 都相同；審查第 1 輪 P2-3）：
  - 三項檢查各自獨立執行，不因前一項不符而略過，也不因 `approval_findings` 有發現而略過。每一項不符各輸出一行，同一行含 `非正式證據`、`--spec` 的值與標記；標記依序為 `未追蹤`、`與 HEAD 不同`、`沒有對應的物件`。
  - stdout：該模式原本的標題行、`結論：不通過`、發現清單（上述各行，以及 `approval_findings` 的發現）。不含 `## 證據區塊`，不含 `ac-trace-evidence`，不含任何測試結果。
  - 不執行 `--cmd`。
  - 不寫入 `--report`：指定的路徑不存在時不建立（上層目錄也不建立）；已存在時內容不變。
  - 結束碼 1。
  - 這個輸出不是報告，不能當成紅燈證據或驗收報告提交。
  - 規格檔三項都成立、只有其他檔案有未 commit 的修改時，行為與現在相同（`ACT_S04_1`：照常執行，報告含 `非正式證據`，寫入 `--report`）。
- **版本欄**：新格式核准紀錄的「版本」必須符合 `^v[1-9][0-9]*$`，否則結束碼 2。影響：`ACT_S04_3` 的測試原本用 `version="r-ac7"`（規劃書 v4.3 第 3 項，用來排除報告只印檔名的漏洞），改成版本 `v2`、檔名 `approval-a.md`（審查第 1 輪同意）。原測試的三項檢查都保留：預期值從核准紀錄檔的「版本」欄讀出、斷言報告中同一行含「核准紀錄版本」與這個值、斷言檔名不含這個值。
- **使用者原話的檢查**：版本號以 `(?<![A-Za-z0-9])<版本>(?![0-9])` 比對（避免 `v1` 命中 `v12`）；規格 commit 比對前 7 碼。
- **新增的固定字串**（測試會比對，不得改字）：
  - 標題：`# 部分驗收（僅指定案例，非完整驗收）`、`# 逐版核對`
  - 差異輸出成功時，stdout 只有兩節：`## 本版差異`（第一行 `- 摘要：新增 N、修改 N、移除 N、未變 N；區段變動：<名稱以「、」分隔，沒有時寫「無」>`，空一行後接表格，表頭 `| 異動 | 項目 | 說明 | 來源 |`）與 `## 指紋表`（表頭 `| 項目 | 指紋 | 狀態 | 核准於 |`）。「本版差異」只列有異動的項目；「說明」欄為案例的描述欄，區段寫 `不影響案例指紋`（共同約定寫 `全部案例的指紋隨之改變`）；「來源」欄輸出空白。
  - 異動欄的值：`新增`、`修改`、`修改（既有，不要求紅燈）`、`移除`、`區段新增`、`區段修改`、`區段移除`。
  - 違反 ID 規則時，`--diff` 的 stdout 第一行為 `結論：不通過`，不輸出兩節。
  - 標記（案例層級的與案例 ID 同一行，區段層級的與 `區段：<名稱>` 同一行，逐版核對的與版本號同一行）：`尚未核准的案例`、`已作廢的 ID 被重新使用`、`核准後被修改`、`已核准的案例被移除，尚未重新核准`、`已作廢的情境 ID 被重新使用`、`尚未核准的區段`、`已核准的區段被移除`、`與規格 commit 的內容不符`、`不是 HEAD 的祖先`、`找不到規格 commit`、`未追蹤`、`與 HEAD 不同`、`沒有對應的物件`、`缺少版本號`、`缺少規格 commit`、`前一版雜湊不符`、`需要新格式`。
  - 不再輸出 `規格雜湊不符`。執行資訊中的「規格雜湊」一行保留。
- **移除的呈現約定**：規劃書「規格雜湊不符：stdout 同時含核准紀錄的雜湊與目前檔案的雜湊」。
- **紅燈的歸因**：
  - 既有情境（`ACT_S01`–`ACT_S11`）的測試，在紅燈 commit 上使用舊格式的 fixture 核准紀錄，因此只有斷言對應的行為在 v4 不存在時才會失敗。
  - 新情境（`ACT_S12` 以後）的 Gherkin 都以「新格式核准紀錄（含指紋表）」為前提。fixture 的指紋表一律由被測腳本的 `--diff` 產生，不在測試輔助程式裡另寫一份指紋演算法；v4 沒有 `--diff`，這些測試在紅燈 commit 上以 `AssertionError`（訊息「差異輸出不可用」）失敗。審查第 1 輪定案採用這個做法，同時限定它能證明的範圍：這種紅燈只證明「新格式的前提在 v4 不存在」，**不能宣稱各案例已經執行到自己的行為斷言**。各案例的斷言是否對應預期結果，由斷言對照表（Task 4 Step 3）與整合者閘門（Task 4 Step 4）把關，兩者都必須執行，不得因為紅燈已經留下而省略。紅燈報告、交接紀錄與送審說明提到這批紅燈時，都要照這個範圍描述。
  - 紅燈 commit 上每個失敗都必須是 FAIL，不得有 ERROR。
- commit 訊息依 git-branch-workflow 草案 5.1；`Refs: bdd-acceptance-plan-v4`、`Phase: bdd-acceptance-p3`，trailer 連續不留空行，最後接當次 session 指定的 `Co-Authored-By` 行。

### Review Focus

1. **Gherkin 區塊內有以 `|` 開頭的行或 `## ` 開頭的行**（Examples 表、註解）：不得被當成表格列或標題；區塊內補空白要改變指紋。測試：Task 2 的 `test_ACT_S13_2_fenced_lines_are_verbatim`。
2. **規格檔不在 repo 根目錄**（實際路徑是 `bdd-acceptance/tools/acceptance-spec.md`，fixture 都放在根目錄）：以相對路徑呼叫時，從規格 commit 重算與三項檢查都要正確。測試：Task 3 的 `test_ACT_S18_5_spec_in_subdirectory`。
3. **核准紀錄以 CRLF 儲存**（Windows 編輯器存檔）：指紋表與「本版差異」的解析結果與 LF 相同。測試：Task 3 的 `test_ACT_S17_6_crlf_record_parses_same`。
4. **指紋表或「本版差異」的列順序被調換**（貼上後人工整理）：逐版核對以項目為鍵比對，不因順序不同而失敗。測試：Task 4 的 `test_ACT_S22_3_rows_reordered`。
5. **在最後一個情境後面新增情境**（本階段自己的規格修訂就是這個輸入）：原本最後一個情境的案例必須列為未變。測試：Task 2 的 `test_ACT_S13_1_scenario_appended_after_last`。
6. **同一份規格內容由檔案與由 git blob 取得**：兩條路徑必須算出相同的指紋。以 `text=True` 讀 git 輸出會把單獨的 CR 轉成 LF，經 `git_out` 會去掉結尾的內容；這兩種寫法都會讓 blob 算出的指紋與檔案不同，造成「與規格 commit 的內容不符」的誤判或舊紅燈證據被拒絕。測試：Task 2 的 `test_ACT_S14_7_legacy_prev_special_chars_unchanged`。
7. **規格檔裡的全形空白**（中文文件常見）：欄位前後的全形空白、只含全形空白的行都是內容，不得被當成排版去除。測試：Task 2 的 `test_ACT_S13_4_fullwidth_space`。

---

### git-branch-workflow 規劃資訊（草案 4.1，新增一欄）

| 欄位 | p3（slug：`per-case`） |
|---|---|
| 範圍 | `bdd-acceptance/tools/ac_trace.py`、`bdd-acceptance/tools/test-manifest.md`、`bdd-acceptance/tools/tests/` |
| 前置階段 | p1（已整合並通過 4.6，`49623b3`） |
| 共用檔案負責者 | `acceptance-spec.md`、`bdd-acceptance-design.md` 由整合者負責；p3 不得修改 |
| 允許開始條件 | v2 規格 commit 已獲使用者核准、不含指紋表的 `$R/acceptance-approval-v2.md` 已寫入紀錄分支、`bdd-acceptance-base-v3` 已建立並推送、使用者放行實作 |
| 完成條件 | 見「p3 完成條件」 |
| 分支／worktree | `feat/bdd-acceptance-p3-per-case`／`/Users/eason/playground/workflow-bdd-p3` |
| 交接紀錄 | `$R/handoff-p3.md`（模板 A） |

- `$R` = `/Users/eason/playground/workflow-records/bdd-acceptance`。
- 階段代號 `p3`、base tag `bdd-acceptance-base-v3`、規劃書 tag `bdd-acceptance-plan-v4`：審查第 1 輪同意。整合者由新開的 Claude 主 session 承接；Codex session 維持唯讀審查。本 session 只修訂計畫與設計，不寫入整合分支與紀錄分支。
- 執行方式沿用規劃書：同一個階段分支上依序每個 Task 派一個新的 subagent，每個 subagent 結束前更新 `$R/handoff-p3.md`；Codex 審查以整個階段為單位。
- p2 與 p3 的關係：p2 已從 `bdd-acceptance-base-v2` 分出並停在 Task 9。p3 整合並通過 4.6 之後，p2 依草案 4.3 以 `git fetch origin && git merge origin/feat/bdd-acceptance` 同步（不用 rebase、不用 cherry-pick），再處理「後續銜接」所列項目。

### 規格修訂內容（整合者前置作業 Step 1 的依據）

三個既有案例列的修改見「核准前檢查」第 3 點。非情境區段的修改見第 5 點。以下是新增的情境；每個情境的 Gherkin 都以「Given 新格式核准紀錄（含指紋表）」開頭。案例列的確切文字在 Step 1 撰寫，須符合「核准前檢查」第 5 點；全部為 `新增`、`integration`、`fake（fixture repo）`。

「測試」欄沒有寫的，一個案例一個測試，命名 `test_<案例 ID>_<描述>`。

#### ACT_S12 規格的情境區段（`test_spec_sections.py`／`SpecSectionTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S12_1` | 情境區段以外、以案例 ID 開頭的表格列（索取清單、人工例外申請）→ 不被當成案例：`--coverage-only` 成功，不報重複、不要求測試 | L460 | |
| `ACT_S12_2` | 案例 ID 的情境編號與所在情境區段不符 → 結束碼 2 | L470 | |
| `ACT_S12_3` | 情境區段沒有 Gherkin 區塊 → 結束碼 2 | L470 | |
| `ACT_S12_4` | 同一案例 ID 出現兩次；同一情境 ID 出現兩次 → 結束碼 2 | L470 | `_duplicate_case_id`、`_duplicate_scenario_id` |
| `ACT_S12_5` | 情境區段沒有任何案例列（一開始就沒有；移除了最後一列）→ 結束碼 2 | L474 | `_no_rows`、`_last_row_removed` |
| `ACT_S12_6` | 非情境區段名稱重複，或區段取名為「開頭」→ 結束碼 2 | 第 8 節 | `_duplicate_section_name`、`_section_named_preamble` |

#### ACT_S13 指紋的組成（`test_fingerprint.py`／`FingerprintTests`；以 `--diff --prev` 的輸出觀察）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S13_1` | 同一情境新增一列、移除一列、調換兩列；在最後一個情境後面新增情境 → 其餘案例不出現在「本版差異」，指紋與「核准於」和前一版相同 | L444、L475 | `_row_added`、`_row_removed`、`_rows_swapped`、`_scenario_appended_after_last` |
| `ACT_S13_2` | 修改情境標題、Gherkin 文字、表頭列、區段內其他文字 → 該情境全部案例列為修改，其他情境不受影響；Gherkin 區塊內的行原樣計入 | L445、L446、L459、L492 | `_title`、`_gherkin`、`_header_row`、`_other_text`、`_fenced_lines_are_verbatim` |
| `ACT_S13_3` | 只修改一個案例的描述、預期結果、類型、行為狀態、自動化手段、資料計畫其中一欄 → 只有該案例列為修改 | L447、L492 | 六個測試，每欄一個：`_desc`、`_expected`、`_kind`、`_status`、`_automation`、`_data_plan` |
| `ACT_S13_4` | 換行由 LF 改成 CRLF、表格欄位前後補半形空格或 Tab、區段結尾增減空白行、檔案開頭加上 BOM → 沒有任何異動；欄位文字中間多一個空白、區段中間或 Gherkin 區塊內增減空白行、把一個換行改成其他分隔字元（單獨的 CR、U+2028、U+2029、U+0085、U+000B、U+000C、U+001C、U+001D、U+001E）、欄位前後補全形空白、區段結尾加一行只含全形空白的行 → 受影響的案例或區段列為修改 | L448、L493；第 12 版 6.1 | 沒有異動：`_crlf`、`_cell_padding`、`_trailing_blank_lines`、`_bom_added`。列為修改：`_inner_space`、`_blank_line_mid_section`、`_blank_line_in_fence`、`_other_line_separators`、`_fullwidth_space`。做法見表後說明 |
| `ACT_S13_5` | 修改「共同約定」→ 全部案例列為修改，另列 `區段修改` 一筆 | L453 | |
| `ACT_S13_6` | 文字在兩項輸入之間搬移而拼起來相同（Gherkin 區塊與案例列之間；共同約定與情境之間）→ 相關案例仍列為修改 | L477、L495 | `_gherkin_to_row`、`_common_to_scenario` |
| `ACT_S13_7` | 規格沒有「共同約定」區段 → 正常輸出，結束碼 0 | L494 | |
| `ACT_S13_8` | 開頭內容被修改、新增一個非情境區段、移除一個非情境區段 → 各列一筆 `區段修改`、`區段新增`、`區段移除`；案例全部未變 | L476、L469 | `_preamble`、`_section_added`、`_section_removed` |

`ACT_S13_4` 的做法（審查第 1 輪 P2-1 與區段結尾空白行的判定）：

- `_other_line_separators`：fixture 有九個非情境區段，各含兩行文字，每個區段對應一個分隔字元；另有一個對照區段，以及兩個情境。v1 核准後，把九個區段各自兩行之間的 LF 換成對應的字元，再把其中一個情境的表格後文字兩行之間的 LF 換成 U+2028，commit 後執行 `--diff --prev`。斷言：九個區段各有一筆 `區段修改`（以迴圈逐一斷言，失敗訊息寫出是哪個字元；不用 `subTest`）；被改動的情境全部案例列為 `修改`；對照區段與另一個情境的案例不出現在「本版差異」。這個輸入能分辨實作有沒有用 `splitlines()`：用了的話，換字元前後切出來的行相同，不會有任何異動。
- `_trailing_blank_lines`：在一個非最後的情境區段結尾加兩行空白行（其中一行只含半形空格與 Tab），並刪掉檔案最後的換行；斷言沒有任何異動。
- `_blank_line_mid_section`、`_blank_line_in_fence`：分別在情境的 Gherkin 區塊與案例表之間、Gherkin 區塊內加一行空白行；斷言該情境全部案例列為 `修改`，其他情境不出現。
- `_fullwidth_space`：一個案例的描述欄前後各補一個 U+3000，另一個情境的區段結尾加一行只含 U+3000 的行；斷言前者只有該案例列為 `修改`，後者該情境全部案例列為 `修改`，第三個情境不出現。
- `_bom_added`：在檔案開頭加上 `EF BB BF` 三個位元組；斷言沒有任何異動。BOM 是否列為例外待使用者決定（「待使用者確認」第 3 項）；決定為「算成內容」時，這個測試改為斷言 `區段：開頭` 列為 `區段修改`、案例全部未變。

#### ACT_S14 差異輸出（`test_diff.py`／`DiffTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S14_1` | 沒有前一版 → 全部列為新增，全部 `有效`，「核准於」都是 `v1` | L469 | |
| `ACT_S14_2` | 有前一版，新增、修改、移除、未變各一 → 異動欄正確；移除的在指紋表為 `作廢`；未變的「核准於」沿用原版本，新增與修改為新版本；摘要行的數字正確 | L469 | |
| `ACT_S14_3` | 作廢歷史跨多版：v2 作廢的案例，在 v3、v4 的輸出仍保留作廢列 | L481 | |
| `ACT_S14_4` | 行為狀態為「既有」的案例被修改 → 異動欄為 `修改（既有，不要求紅燈）` | L537 | |
| `ACT_S14_5` | 唯讀：執行前後工作目錄每個檔案的路徑與內容雜湊都相同（含 `.scratch/`） | L485 | |
| `ACT_S14_6` | 規格與前一版不符 → 正常輸出，結束碼 0 | L486 | |
| `ACT_S14_7` | 前一版是舊格式（原話沒有版本字串）→ 正常輸出；舊版有而本版規格沒有的案例列為 `作廢`；規格自舊版核准後沒有變動時沒有任何異動，規格內容含單獨的 CR 與 U+2028 時也一樣 | L549、L557、6.6；第 12 版第 7 節 | `_legacy_prev`、`_legacy_prev_removed_case`、`_legacy_prev_special_chars_unchanged`（規格的區段文字與情境文字各含一個單獨的 CR 與一個 U+2028；舊格式紀錄的指紋由 blob 算出、本版的由檔案算出，斷言摘要行為新增 0、修改 0、移除 0、區段變動「無」） |
| `ACT_S14_8` | 前一版是舊格式，而它的規格 blob 取不到、無法解析，或規格雜湊不等於規格 commit 中規格路徑的 blob → 結束碼 2 | L464、6.6 | `_blob_missing`、`_blob_unparsable`、`_hash_not_in_commit` |
| `ACT_S14_9` | 前一版有「前一版」欄卻沒有「指紋表」一節 → 結束碼 2 | L558 | |

#### ACT_S15 ID 規則（`test_diff.py`／`IdRuleTests`；以 `--diff --prev` 檢查）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S15_1` | 前一版中案例全部作廢的情境 ID 再次出現（使用沒用過的流水號）→ 結束碼 1，不輸出兩節，標 `已作廢的情境 ID 被重新使用`；同一版移除情境的一個案例並新增另一個（情境仍有有效列）→ 結束碼 0 | L482、L516 | `_retired_scenario_reused`、`_scenario_still_active` |
| `ACT_S15_2` | 新增案例的流水號小於或等於前一版同情境用過的最大流水號（含作廢的號碼、含空號）→ 結束碼 1 並指出該 ID；最大號碼加二、同一版新增兩筆 → 結束碼 0 | L483、L517 | `_number_not_greater`、`_gap_allowed`、`_two_new_rows` |
| `ACT_S15_3` | 新增情境的號碼小於或等於前一版最大情境號碼 → 結束碼 1；新情境底下的案例流水號從 1 開始 → 結束碼 0 | L518、L550 | `_scenario_number_not_greater`、`_new_scenario_starts_at_one` |
| `ACT_S15_4` | 第一版（沒有前一版）→ 不套用號碼規則 | L519 | |
| `ACT_S15_5` | 以舊格式 v1 為前一版時，號碼規則同樣適用 | L549 | `_legacy_case_number`、`_legacy_scenario_number` |
| `ACT_S15_6` | 前一版指紋表中已作廢的案例 ID 再次出現在規格 → 結束碼 1，標 `已作廢的 ID 被重新使用` | L451、L483 | |

#### ACT_S16 新格式核准紀錄的格式（`test_approval_format.py`／`ApprovalFormatTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S16_1` | 以舊格式的核准紀錄當作目前的核准紀錄 → 結束碼 2，訊息含 `需要新格式` | L465 | |
| `ACT_S16_2` | 有「前一版」欄卻沒有「指紋表」一節 → 結束碼 2 | L558 | |
| `ACT_S16_3` | 指紋表同一項目兩列；狀態不是 `有效` 或 `作廢`；「核准於」不是 `v<數字>`；「核准於」大於本紀錄的版本 → 各自結束碼 2 | L478、L525 | 四個測試 |
| `ACT_S16_4` | v2 以後缺「前一版」；缺「前一版雜湊」或值為空；「前一版雜湊」不是 40 碼十六進位 → 各自結束碼 2 | L479、L548、L525 | 三個測試 |
| `ACT_S16_5` | 「規格 commit」不是 40 碼十六進位；「版本」不是 `v<數字>` → 各自結束碼 2 | L456 | 兩個測試 |
| `ACT_S16_6` | 使用者原話缺少版本號；缺少規格 commit 的前 7 碼 → 失敗，分別標 `缺少版本號`、`缺少規格 commit` | L458 | 兩個測試 |

#### ACT_S17 規格與指紋表的核對（`test_spec_binding.py`／`SpecBindingTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S17_1` | 規格中有案例不在指紋表 → 失敗；標 `尚未核准的案例` | L449 | |
| `ACT_S17_2` | 指紋表中有效的案例從規格消失 → 失敗；標 `已核准的案例被移除，尚未重新核准` | L450 | |
| `ACT_S17_3` | 指紋表標為作廢的 ID 出現在規格（含把仍存在的案例標成作廢）→ 失敗；標 `已作廢的 ID 被重新使用` | L451、L526 | |
| `ACT_S17_4` | 「共同約定」以外的區段在核准後被修改、多出、缺少 → 失敗；分別標 `核准後被修改`、`尚未核准的區段`、`已核准的區段被移除` | L452、L476 | 三個測試 |
| `ACT_S17_5` | 規格與指紋表不符時，ID 對照、紅燈、完整驗收、回歸執行、只驗指定案例各自失敗 | L484 | 五個測試，每種模式一個 |
| `ACT_S17_6` | 已 commit 的規格只改了換行形式或欄位前後空白；核准紀錄以 CRLF 儲存 → 不視為修改，`--coverage-only` 成功 | L448 | `_format_only_change`、`_crlf_record_parses_same` |

#### ACT_S18 核准紀錄與規格 commit 的核對（`test_spec_binding.py`／`SpecCommitTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S18_1` | 指紋表與目前的規格吻合，但與「規格 commit」的內容不符 → 失敗；標 `與規格 commit 的內容不符` | L455 | |
| `ACT_S18_2` | 「規格 commit」取不到，或取得到但不是 `HEAD` 的祖先 → ID 對照、紅燈、完整驗收、回歸執行、只驗指定案例各自失敗 | L456 | `_missing_commit`、`_not_ancestor_coverage`、`_not_ancestor_red`、`_not_ancestor_run`、`_not_ancestor_regression`、`_not_ancestor_cases` |
| `ACT_S18_3` | 規格、指紋表、「規格 commit」欄位一起改寫（commit 欄位改成不存在的 SHA），以回歸執行 → 失敗 | L457 | |
| `ACT_S18_4` | 整合分支新增規格修訂、階段分支尚未同步 → 完整驗收失敗；以 `git merge` 同步後成功；以 cherry-pick 帶入規格內容 → 仍然失敗 | L500 | `_not_synced`、`_synced_by_merge`、`_cherry_pick` |
| `ACT_S18_5` | 祖先關係成立的時點（由含規格 commit 的 base 分出的階段分支、模擬 squash 之後的整合分支、以 `--no-ff` 合併回主線之後）→ 祖先檢查與規格檔檢查都不造成失敗 | L499、L501、L559 | `_stage_branch`、`_after_squash`、`_after_no_ff_merge`、`_spec_in_subdirectory` |
| `ACT_S18_6` | 在早於規格 commit 的 commit 上另建回放 commit，執行 `--red` 或完整驗收 → 失敗 | L502 | `_replay_red`、`_replay_run` |
| `ACT_S18_7` | 啟動回放（另一個目錄檢出歷史上既有、晚於規格 commit 的 commit，腳本由外部路徑呼叫）執行 `--red` → 成功；該報告被之後的完整驗收採用 | L503、L559 | |

#### ACT_S19 規格檔必須是 HEAD 已提交的內容（`test_spec_binding.py`／`SpecFileTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S19_1` | 規格檔有未 commit 的修改（含只改欄位空白、指紋不變的修改）→ `--red`、完整驗收、回歸執行、只驗指定案例各自結束碼 1；stdout 有 `結論：不通過`，同一行含 `非正式證據` 與 `與 HEAD 不同`；不執行測試指令；不附證據區塊；不寫入 `--report` 指定的檔案（原本不存在的不建立，原本存在的內容不變） | L507、L512；第 12 版 6.3 | 四個測試，每種模式一個（`_red`、`_run`、`_regression`、`_cases`），都傳 `--report` 指向不存在的路徑，並斷言該路徑與它的上層目錄在執行後都不存在；另 `_whitespace_only_change`、`_existing_report_untouched`（`--report` 指向已存在的檔案，斷言執行前後內容的 SHA-256 相同） |
| `ACT_S19_2` | 規格檔位於另一個 worktree，該處有未 commit 的修改 → 同上 | L508 | |
| `ACT_S19_3` | 規格檔未被追蹤；被 git 忽略的未追蹤規格檔（內容與核准的相同）→ 失敗；標 `未追蹤` | L509 | `_untracked`、`_ignored` |
| `ACT_S19_4` | 規格雜湊沒有對應的物件 → 結束碼 1；同一行含 `非正式證據` 與 `沒有對應的物件`；其他檢查全部成立時，這是唯一的不符項目 | L510；第 12 版第 7 節 | `_object_missing`、`_object_missing_only`，見表後說明 |
| `ACT_S19_5` | 規格檔位於另一個 worktree，已提交且沒有修改 → 不因此失敗 | L511 | |

「不執行測試指令」的斷言方式：`fake_runner` 情境加 `echo_env`，確認指定的檔案沒有被建立。「不附證據區塊」的斷言方式：stdout 不含 `ac-trace-evidence`，也不含 `## 證據區塊`。

`ACT_S19_4` 的兩個測試（審查第 1 輪 P2-2；建構方式已實測，見「已查證的現況」）。兩個都用真實的 fixture repo，以 `helpers.remove_loose_object` 刪除 blob 的 loose object 檔，不用 mock：

- `_object_missing`（原本的建構，保留）：只有一個規格 commit，核准後刪除它的 blob，執行 `--red`。斷言結束碼 1、`結論：不通過`、有一行同時含 `非正式證據` 與 `沒有對應的物件`、測試指令沒有執行、沒有證據區塊。這個建構下「從規格 commit 重算」也會失敗，所以輸出可以同時有別的發現；測試不斷言它們不存在。因為三項檢查各自獨立執行（Global Constraints），`沒有對應的物件` 那一行必須出現。
- `_object_missing_only`（新增，單獨驗證第三項檢查）：
  1. 規格 commit `A`（LF），以它核准 v1。
  2. 把規格檔整份改成 CRLF，commit `B`。指紋與 v1 相同（`ACT_S17_6` 同樣的建構），規格 commit `A` 是 `HEAD` 的祖先。
  3. 對照組：執行 `--run --regression`，斷言結束碼 0。這證明 fixture 在刪除物件之前，除了待測條件之外全部成立。
  4. 刪除 `B` 的規格 blob 的 loose object。
  5. 前提自我檢查（直接呼叫 git，不經被測腳本）：`git ls-files --error-unmatch -- <規格檔>` 結束碼 0、`git diff --quiet HEAD -- <規格檔>` 結束碼 0、`git cat-file -e <A>:<規格路徑>` 結束碼 0、`git cat-file -e <B 的 blob>` 結束碼不是 0。任何一項不符就 `fail`，訊息寫明是 fixture 的前提不成立，不是被測行為。
  6. 再執行同一個 `--run --regression`。斷言結束碼 1、`結論：不通過`、有一行同時含 `非正式證據` 與 `沒有對應的物件`；沒有任何一行含 `未追蹤`、`與 HEAD 不同`、`與規格 commit 的內容不符`、`找不到規格 commit`、`不是 HEAD 的祖先`、`核准後被修改`；測試指令沒有執行。
  - 拿掉第三項檢查時，第 6 步會得到結束碼 0，測試失敗。這一點在 Task 7 Step 4 實際執行確認，不只靠推論。

#### ACT_S20 紅燈證據以案例指紋綁定（`test_red_fingerprint.py`／`RedFingerprintTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S20_1` | 規格新增一列，或非情境區段變動，並重新核准之後：其餘案例只有舊紅燈報告（報告的規格雜湊與目前不同）→ 成功；證據表寫出各案例採用的紅燈報告路徑 | L444、L452、L461、L476 | `_row_added`、`_section_changed` |
| `ACT_S20_2` | 所屬情境的 Gherkin、標題，或「共同約定」被修改並重新核准，只有舊紅燈報告 → 失敗；受影響的每個案例都標缺少紅燈證據 | L445、L446、L453、L461 | `_gherkin`、`_title`、`_common` |
| `ACT_S20_3` | 紅燈報告的規格雜湊對應的 blob 取不到、無法依規則解析、其中沒有這個案例 → 該報告對這個案例無效，不改用目前的規格 | L461 | 三個測試 |
| `ACT_S20_4` | 案例修改並重新核准後，把舊紅燈報告的規格雜湊改成目前規格的雜湊 → 是否採用只取決於紅燈 commit 與 `HEAD` 的關係等既有規則（紅燈 commit 是祖先時被採用）。這是設計 6.8 列為靠程序把關的情況，案例只確認行為，不宣稱能擋下 | L462 | |
| `ACT_S20_5` | 同一個測試有兩份紅燈報告，分別對應修改前後的規格 → 採用指紋相符的那一份，證據表寫出它的路徑 | L463 | |
| `ACT_S20_6` | 行為狀態為「既有」的案例被修改並重新核准 → 不因缺紅燈而失敗；同一個案例改標「新增」而沒有新紅燈 → 失敗 | L537 | `_existing_modified`、`_relabelled_new` |
| `ACT_S20_7` | 被修改的案例列在「接受的例外」（延後驗證）、沒有指紋相符的紅燈證據：測試執行且通過 → 不因缺紅燈而失敗，例外與剩餘風險出現在 `## 核准例外`；測試失敗 → 失敗 | L566 | `_deferred_passes`、`_deferred_test_fails` |

#### ACT_S21 只驗指定案例（`test_partial.py`／`PartialRunTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S21_1` | 指定的案例全部通過 → 結束碼 3；標題整行為 `# 部分驗收（僅指定案例，非完整驗收）`；報告列出指定的案例 ID | L466 | |
| `ACT_S21_2` | 未指定案例的測試沒有出現在結果 → 不標「未執行」，結束碼 3；未指定案例的測試失敗（測試指令結束碼非 0）→ 結束碼 1 | L466 | `_unselected_absent`、`_unselected_fails` |
| `ACT_S21_3` | 指定的 ID 不在規格中；與 `--regression` 併用 → 結束碼 2 | L466 | 兩個測試 |
| `ACT_S21_4` | 指定的案例缺紅燈證據、測試被 skip、資料來源與資料計畫不符、登記的測試沒有出現在結果 → 各自結束碼 1 | L467 | 四個測試 |
| `ACT_S21_5` | 一個測試同時登記在指定與未指定的案例下 → 依指定案例的規則判定 | L467 | |
| `ACT_S21_6` | 指定的案例在測試清單沒有任何一列、結果中有未登記的測試、測試清單有孤兒 ID、JUnit 缺少、JUnit 損壞、受測內容與指定 commit 不一致 → 各自結束碼 1 | L531 | 六個測試 |
| `ACT_S21_7` | 指定的案例有核准的例外且測試被 skip → 結束碼 3；有例外但測試實際失敗 → 結束碼 1 | L532 | 兩個測試 |
| `ACT_S21_8` | 指定案例通過時，以 `&&` 接在後面的指令不會執行；接在 `chore(verify)` commit 指令之前時，不會建立該 commit | L468、L533 | `_and_chain_stops`、`_no_verify_commit`。以 `subprocess.run(…, shell=True)` 執行 `<指令> && <後續>`，不呼叫 `bash`。指令字串只由固定文字與經 `helpers.quote_path` 引號處理的 fixture 路徑組成，不含外部輸入（被測腳本的 `--cmd` 也是以 `shell=True` 執行，`ac_trace.py` 第 408 行） |

#### ACT_S22 逐版核對（`test_verify_chain.py`／`VerifyChainTests`）

| 案例 | 描述 → 預期結果 | 設計 | 測試 |
|---|---|---|---|
| `ACT_S22_1` | v1、v2、v3 都由差異輸出產生 → 成功；標題 `# 逐版核對`；執行前後每個檔案的路徑與內容雜湊相同 | L371–L374、L485 | `_valid_chain`、`_read_only` |
| `ACT_S22_2` | 新紀錄刪掉前一版的作廢列；把未變項目的「核准於」改成別的版本 → 失敗 | L480 | 兩個測試 |
| `ACT_S22_3` | 最新一版只有「來源」欄與重新輸出的結果不同；列的順序不同 → 成功 | L480 | `_source_column_only`、`_rows_reordered` |
| `ACT_S22_4` | 修改較早版本的內容（「來源」欄；刪掉作廢列後再用它產生下一版）→ 失敗；標 `前一版雜湊不符` 或指出對不上的版本 | L480、L523 | `_older_source_edited`、`_older_rewritten_then_regenerated` |
| `ACT_S22_5` | 逐版核對通過後改寫最新一版的作廢列：`--coverage-only` 仍成功（設計 6.8 明列的限制）；再次逐版核對 → 失敗 | L524 | |
| `ACT_S22_6` | 「前一版」指向不相鄰的版本、版本號沒有逐版加一、少給中間一版、第一份不是 `v1` → 各自失敗 | L525、L527 | 四個測試 |
| `ACT_S22_7` | 起點：舊格式 v1 的規格雜湊指向可解析、但不是規格 commit 中規格路徑的 blob → 失敗；新格式 v1 多出作廢列，或有「核准於」不是 `v1` 的列 → 失敗 | L547 | 三個測試 |
| `ACT_S22_8` | 舊格式 v1（原話沒有版本字串）當第一份 → 成功；新格式紀錄的原話缺版本號 → 失敗 | L557 | 兩個測試 |
| `ACT_S22_9` | 某一版的紀錄檔不存在、規格 commit 取不到、規格 commit 中沒有「規格路徑」那個檔案 → 各自結束碼 1，stdout 第一個結論行為 `結論：不通過`，訊息含該版本號（本案例的紀錄檔不存在不適用共同約定的結束碼 2） | L556 | 三個測試 |
| `ACT_S22_10` | 鏈中有一份有「前一版」欄卻沒有「指紋表」的紀錄 → 結束碼 2 | L558 | |
| `ACT_S22_11` | 某一版重新使用了前一版已作廢的情境 ID → 失敗 | L374、L516 | |
| `ACT_S22_12` | 逐版核對失敗時，接在 `chore(verify)` commit 指令之前 → 不會建立該 commit | L551 | 同 `ACT_S21_8` 的做法 |

#### 設計第 7 節中不新增案例的項目

| 設計 | 對應 |
|---|---|
| L454 前半（測試檔在 `Reviewed-SHA` 與 `HEAD` 不同 → 不失敗） | 修改後的 `ACT_S08_5` |
| L454 後半（找不到可追溯的 `Reviewed-SHA` → 失敗） | 既有 `ACT_S08_6`，不改 |
| L565（紅燈模式一部分測試通過或未執行 → 失敗） | 既有 `ACT_S07_2` 的三個測試。Task 3 在 `test_ACT_S07_2_one_test_passes` 補一個斷言：同一行含通過的測試識別與報告對它的標示。這是加強斷言，不新增測試；v4 已有這個行為，補上後仍通過 |
| L541–L543、L552、L560、L561、L567（靠程序把關、以審查情境驗收） | 「送審（4.4）額外要求」與「後續銜接」的 p2 Task 11 |

---

### 整合者前置作業（由新開的 Claude 主 session 擔任整合者，審查第 1 輪定案；本 session 沒有寫入整合分支與紀錄分支）

**放行狀態（2026-12-08 更新）：** 設計第 12 版（SHA-256 `da7f3956…`）與本計畫（含 `ACT_S18_2`、`ACT_S22_9`、`\u2028` 三處同步修正）已於 2026-12-08 經使用者對話框直接核准；Step 1–4 已完成並核定通過（規格 commit `0694e5d`，核准紀錄 `acceptance-approval-v2.md`），Step 5 併入規劃書並標記 `bdd-acceptance-plan-v4`，授權完成 p3 與 p2 至 4.6 整合驗證（於 4.7 步驟 3 合併回 main 前回報確認）。

- [x] **Step 1：規格修訂與設計併入**（整合 worktree `/Users/eason/playground/workflow-int-bdd`）。兩個 commit：
  1. `docs(bdd-acceptance): 設計 v5（以案例為核准與紅燈證據的單位）`：把使用者核准的設計版本（第 12 版，或核准時的更新版本）併入 `bdd-acceptance/bdd-acceptance-design.md`；併入前以 `shasum -a 256` 確認檔案就是核准的那一版。
  2. `docs(bdd-acceptance): ac-trace 驗收規格 v2`：依「規格修訂內容」修改 `bdd-acceptance/tools/acceptance-spec.md`。
- [x] **Step 2：送核前的機械檢查**：執行「核准前檢查」第 6 點的指令，三項都符合才繼續。另執行 v4 的 ID 對照確認解析得動：
  ```bash
  PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --coverage-only \
    --spec bdd-acceptance/tools/acceptance-spec.md --approval $R/acceptance-approval-v1.md \
    --manifest bdd-acceptance/tools/test-manifest.md --tests bdd-acceptance/tools/tests
  ```
  預期結束碼 1，輸出含 `規格雜湊不符`，並且每個 `ACT_S12` 以後的案例各有一行 `缺少測試`；不得出現「案例 ID 重複」或其他格式錯誤。
- [x] **Step 3：請使用者核准**。提供：`git diff 99fec75 <規格 commit> -- bdd-acceptance/tools/acceptance-spec.md`、「核准前檢查」第 4 點的例外清單、第 3 點保留不改的案例與解讀。原話須包含 `v2` 與規格 commit 的前 7 碼（設計 6.2）。使用者不接受某個例外時停下來，不自行改列為其他處理。
- [x] **Step 4：寫 `$R/acceptance-approval-v2.md`**（不含「本版差異」與「指紋表」）：九個欄位照設計 6.2；「前一版雜湊」為 `git hash-object $R/acceptance-approval-v1.md` 的輸出；「核准範圍」先依 `git diff` 寫摘要；「接受的例外」填使用者接受的項目。再以 Step 2 的指令改用 v2 紀錄執行一次，預期輸出不含 `規格雜湊不符`。commit 並推送紀錄分支。
- [x] **Step 5：規劃書修訂**：把本計畫併入 `$R/plan.md`（新增 p3、「檔案格式契約」待 p3 完成後更新的註記、結束碼加 `3`），經使用者核准後 commit，打 tag `bdd-acceptance-plan-v4` 並推送。
- [ ] **Step 6：打 base tag 並建立階段分支**（使用者放行實作之後）：`git tag bdd-acceptance-base-v3`（規格 commit 之後的整合分支頂端），推送；依草案 4.3 建立 `feat/bdd-acceptance-p3-per-case` 與 worktree。
- [ ] **Step 7：派 Task 1**。

---

### 階段 p3：per-case

所有執行 Python 的步驟都帶 `PYTHONDONTWRITEBYTECODE=1`。「跑單一測試檔」的指令格式：

```bash
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s bdd-acceptance/tools/tests -p '<檔名>'
```

#### Task 1：測試輔助程式擴充

**Files:**
- Modify: `bdd-acceptance/tools/tests/helpers.py`

**Interfaces:**
- Consumes：規劃書「測試基礎設施介面」的既有名稱（都不改名、不改既有參數的意義）。
- Produces：
  - `RECORD_FORMAT_DEFAULT = "legacy"`（Task 6 改為 `"table"`）。
  - `FixtureProject.__init__(self, tc, cases, manifest, exceptions=(), dir_name="proj", record_format=None, scenarios=None, sections=(), common="- fixture 共同約定", spec_rel="spec.md")`
    - `record_format`：`"legacy"`、`"table"` 或 `None`（用 `RECORD_FORMAT_DEFAULT`）。
    - `scenarios: dict[str, dict]`：鍵為情境 ID（例如 `INV_S01`），值可含 `title: str`、`gherkin: list[str]`、`extra: str`（案例表之後的文字）。沒給的用預設內容。
    - `sections: list[tuple[str, str]]`：非情境區段（名稱、內文），依序放在情境之前。
    - `common`：「共同約定」的內文；空字串表示不產生這個區段。
    - `spec_rel`：規格檔在 fixture repo 內的相對路徑；`ac()` 的 `--spec` 預設值跟著它。
  - `_spec_text` 產生的規格：`# 驗收規格：fixture`、`- ID 前綴：<PREFIX>`、（共同約定）、（非情境區段）、每個情境一個 `## <情境 ID> <標題>` 區段，內含 gherkin 區塊、表頭、分隔列與案例列。情境 ID 由案例 ID 推得。
  - `FixtureProject.rewrite_spec(self, old: str, new: str) -> None`：把規格中恰好出現一次的 `old` 換成 `new` 並寫回（不 commit）；出現次數不是 1 時 `tc.fail`。讀寫都以位元組進行（`read_bytes().decode("utf-8")`、既有的 `write`），不轉換換行，`old`、`new` 可以含 CR、U+2028 等字元。
  - `FixtureProject.write_spec_bytes(self, data: bytes) -> None`：以位元組覆寫規格檔（不 commit），供整份改成 CRLF、加上 BOM 的測試使用。
  - `FixtureProject.remove_loose_object(self, sha: str) -> None`：刪除 fixture repo 的 `.git/objects/<前 2 碼>/<其餘>`；檔案不存在時 `tc.fail`（物件已被打包或 SHA 有誤，fixture 的前提不成立）。
  - `FixtureProject.approve(self, record_version, exceptions, record_format=None, prev="auto", file_name=None, **overrides) -> Path`
    - `legacy`：行為與現在相同。
    - `table`：另寫「前一版」「前一版雜湊」（`record_version` 的數字大於 1 時；`prev="auto"` 取同目錄的 `approval-v<N-1>.md`，也可傳路徑或 `None`）；`user_quote` 預設為 `「核准 <版本>，規格 commit <前 7 碼>」`；在「接受的例外」之後附上 `self.diff(prev)` 的 stdout。`self.diff` 結束碼不是 0 時 `tc.fail("差異輸出不可用（結束碼 %d）：…")`。
    - `overrides` 新增鍵 `prev_version`、`prev_hash`；`file_name` 指定檔名（預設 `approval-<record_version>.md`）。
  - `FixtureProject.diff(self, prev=None, *extra) -> CompletedProcess`：經 `run_cli` 執行 `--diff --spec <spec_rel> [--prev <prev>]`。
  - `FixtureProject.verify_chain(self, *records) -> CompletedProcess`：經 `run_cli` 執行 `--verify-chain <records…>`，工作目錄為 fixture repo。
  - `tree_digest(root) -> dict[str, str]`：走訪 `root` 下 `.git` 以外的全部檔案（含被忽略的路徑），回傳相對路徑到內容 SHA-256 的對照。
  - `parse_diff_rows(stdout) -> list[dict]`、`parse_table_rows(stdout_or_text) -> dict[str, dict]`：解析「本版差異」與「指紋表」兩節的表格（鍵為表頭文字；後者以項目為鍵），供斷言使用。
  - `edit_record(path, old: str, new: str) -> None`：同 `rewrite_spec` 的規則，對核准紀錄檔操作。

- [ ] **Step 1：修改 `helpers.py`**，介面如上。
- [ ] **Step 2：確認既有測試不受影響**。執行驗證指令 1（完整測試）。預期：`Ran 89 tests`、`OK`。這一步證明新的規格 fixture（含情境標題與 Gherkin）v4 照樣解析，而且預設仍是舊格式紀錄。
- [ ] **Step 3：確認 `table` 格式在 v4 上的失敗型態**。在 `.scratch/` 寫一個暫時的測試（不 commit），以 `record_format="table"` 建立 `FixtureProject`。預期：1 個 FAIL、0 個 ERROR，訊息含「差異輸出不可用」。確認後刪除暫時的測試。
- [ ] **Step 4：commit**（`test(bdd-acceptance-p3): 測試輔助程式支援情境區段與新格式核准紀錄`）並推送；更新 `$R/handoff-p3.md`。

#### Task 2：`ACT_S12`–`ACT_S15` 的測試

**Files:**
- Create: `bdd-acceptance/tools/tests/test_spec_sections.py`、`test_fingerprint.py`、`test_diff.py`
- Modify: `bdd-acceptance/tools/test-manifest.md`（只新增列）

**Interfaces:**
- Consumes：Task 1 的全部名稱；Global Constraints 的固定字串。
- Produces：「規格修訂內容」表中 `ACT_S12`–`ACT_S15` 的測試類別與方法。每個新測試檔的 `make()` 都明確傳 `record_format="table"`。

- [ ] **Step 1：寫 `test_spec_sections.py`**。格式錯誤的測試：先建立合法的 fixture，再以 `rewrite_spec` 弄壞、commit，執行 `--coverage-only`，斷言結束碼 2、stderr 沒有 `Traceback`。
- [ ] **Step 2：寫 `test_fingerprint.py`**。共同做法：v1 以 `approve("v1", [])` 產生；修改規格並 commit；呼叫 `fx.diff(prev=<v1>)`；以 `parse_diff_rows`、`parse_table_rows` 斷言異動欄，以及未變項目的指紋與「核准於」和 v1 的指紋表相同。每個測試都要同時斷言「該變的變了」與「不該變的沒變」。`ACT_S13_4` 的九個測試照「規格修訂內容」表後的做法寫；含特殊字元的內容以 `\u2028` 這類跳脫寫法寫在測試原始碼裡，不直接貼入該字元。
- [ ] **Step 3：寫 `test_diff.py`**（`DiffTests`、`IdRuleTests`）。`ACT_S14_5` 以 `tree_digest` 在執行前後各取一次比較。`ACT_S14_8` 的 blob 取不到：舊格式紀錄的「規格雜湊」改成不存在的 40 碼值、「規格 commit」維持有效。ID 規則的測試斷言結束碼 1、`result_of(proc) == "結論：不通過"`、同一行含該 ID 與標記、stdout 不含 `## 指紋表`。
- [ ] **Step 4：登記測試清單**，並執行三個測試檔。預期：每個測試都是 FAIL，0 個 ERROR，0 個通過。有測試通過代表斷言沒有檢查到新行為，要修正。
- [ ] **Step 5：commit**（`test(bdd-acceptance-p3): S12–S15 測試`）並推送；更新交接紀錄。

#### Task 3：`ACT_S16`–`ACT_S19` 的測試，以及既有測試的修改

**Files:**
- Create: `bdd-acceptance/tools/tests/test_approval_format.py`、`test_spec_binding.py`
- Modify: `bdd-acceptance/tools/tests/test_coverage.py`、`test_red_binding.py`、`test_run_source.py`、`test_red.py`、`bdd-acceptance/tools/test-manifest.md`

**Interfaces:**
- Consumes：Task 1 的全部名稱。
- Produces：`ACT_S16`–`ACT_S19` 的測試；下列既有測試的新內容（名稱、測試清單的登記都不變）。

- [ ] **Step 1：寫 `test_approval_format.py`**。以 `edit_record` 改寫產生好的紀錄，或以 `approve` 的 `overrides` 省略欄位。
- [ ] **Step 2：寫 `test_spec_binding.py`**（`SpecBindingTests`、`SpecCommitTests`、`SpecFileTests`）。`ACT_S18_1` 的建構：修改規格並 commit 後，以 `approve("v1", [], spec_commit=<修改前的 SHA>)` 產生紀錄（指紋表取自目前的規格，commit 欄位指向舊內容）。`ACT_S18_4` 在 fixture repo 內另建 `integration` 與階段分支。`ACT_S19_2`、`ACT_S19_5` 以 `git worktree add` 建立第二個 worktree（放在 fixture 的暫存目錄內）。`ACT_S19_1` 的 `--report` 斷言與 `ACT_S19_4` 的兩個測試照「規格修訂內容」表後的做法寫；`_object_missing_only` 的第 5 步（前提自我檢查）不得省略。
- [ ] **Step 3：修改既有測試**（都不傳 `record_format`，在紅燈 commit 上使用舊格式）：

  | 測試 | 修改 |
  |---|---|
  | `test_ACT_S02_4_spec_changed_after_approval` | 改為以 `rewrite_spec` 修改 `INV_S01_1` 的預期結果並 commit；斷言結束碼 1、`結論：不通過`、同一行含 `INV_S01_1` 與 `核准後被修改`，而且沒有任何一行同時含 `INV_S01_2` 與 `核准後被修改` |
  | `test_ACT_S08_5_integration_test_file_changed` | 斷言結束碼 0、`結論：通過`；報告含 `git diff --stat` 的輸出（含 `<測試檔路徑> |` 一行）以及 `Reviewed-SHA` 的完整 SHA |
  | `test_ACT_S08_2_red_spec_hash_differs` | 改為以 `rewrite_spec` 只修改 `INV_S01_1` 那一列；斷言不變，`AC-ASSERT` 註解改寫為指紋的說法 |
  | `test_ACT_S04_3_execution_info_in_report` | `approve("v1", [], version="r-ac7")` 改為先 `approve("v1", [])`、再 `approve("v2", [], file_name="approval-a.md")`（新格式的 v2 需要前一版；舊格式下多寫一份 v1 不影響結果）。原測試的三項檢查都保留：預期值仍從核准紀錄檔的「版本」欄讀出，並斷言它等於 `v2`；斷言報告中同一行含「核准紀錄版本」與這個值；斷言核准紀錄的檔名不含這個值 |
  | `test_ACT_S07_2_one_test_passes` | 補斷言：同一行含通過的測試識別與報告對它的標示（先讀 `judge_red` 的輸出文字再寫斷言） |

  `ACT_S02_4` 的七個缺欄位測試、`test_ACT_S08_2_no_red_report` 不改。

  其他會修改規格或重新核准的既有測試（2026-12-07 以 grep 盤點），預期不需要修改，Task 6 改用新格式紀錄後再確認：
  - `test_ACT_S05_9_spec_modified_after_approval`（`test_run_matching.py:168`）：在規格最後追加一行文字並 commit，只斷言結束碼 1 與 `結論：不通過`。追加的文字落在最後一個情境區段內，指紋改變，斷言仍成立。
  - `test_ACT_S09_3_exception_revoked_in_new_version`（`test_exceptions.py:50`）：規格不變、重新核准為 v2；新格式下 v2 的差異為空。
  - `test_ACT_S02_1_crlf_inputs_parse_same`（`test_coverage.py:49`）：規格轉成 CRLF 後重新核准。
  - `test_red.py:60、68`：斷言紅燈報告含規格雜湊，報告格式不變。

  沒有任何測試比對 `規格雜湊不符` 這個字串（只出現在 `ac_trace.py` 第 277、1132 行）。Task 6 之後若這些測試需要修改，逐一記入交接紀錄，並列入送審額外要求第 4 項。
- [ ] **Step 4：執行**兩個新測試檔與四個修改過的測試檔。預期：新測試全部 FAIL、0 個 ERROR；既有測試只有 `test_ACT_S02_4_spec_changed_after_approval` 與 `test_ACT_S08_5_integration_test_file_changed` 兩個 FAIL，其餘通過。
- [ ] **Step 5：commit**（`test(bdd-acceptance-p3): S16–S19 測試與既有測試調整`）並推送；更新交接紀錄。

#### Task 4：`ACT_S20`–`ACT_S22` 的測試、斷言對照表、紅燈

**Files:**
- Create: `bdd-acceptance/tools/tests/test_red_fingerprint.py`、`test_partial.py`、`test_verify_chain.py`；`$R/assert-map-p3.md`（寫檔，不 commit，由整合者 commit）
- Modify: `bdd-acceptance/tools/test-manifest.md`

**Interfaces:**
- Consumes：Task 1 的全部名稱；`helpers.stage_with_red`、`run_full`、`rewrite_evidence`。
- Produces：紅燈 commit `T`；`$R/red-p3.md`；`$R/unittest-at-T-p3.txt`。

- [ ] **Step 1：寫三個測試檔**。`ACT_S20_3` 的三種情況以 `rewrite_evidence` 改寫證據區塊的 `spec_hash`：不存在的值；指向一個非規格內容的 blob（以 `git hash-object -w` 寫入一段純文字）；指向一份沒有該案例的舊規格 blob。`ACT_S22` 的鏈以連續的 `approve("v1")`、`approve("v2")`、`approve("v3")` 建立，每一版之前各有一次規格修改與 commit。
- [ ] **Step 2：登記測試清單**，執行三個測試檔。預期：全部 FAIL、0 個 ERROR。
- [ ] **Step 3：寫 `$R/assert-map-p3.md`**：`ACT_S12`–`ACT_S22` 每個案例、以及三個被修改的既有案例，逐一列出預期結果的每個子項對應到哪個測試的哪一行斷言。
- [ ] **Step 4：停下來，交整合者閘門**。整合者核對斷言對照表（比照 p1 的 `gate-p1-r*.md`），不符的項目交新的 subagent 修正。閘門通過前不得進行 Step 5。
- [ ] **Step 5：定紅燈 commit `T`**（閘門通過後）：commit（`test(bdd-acceptance-p3): S20–S22 測試與測試清單`）並推送，記下 SHA。確認腳本仍是 v4：
  ```bash
  git diff --quiet bdd-acceptance-base-v3 HEAD -- bdd-acceptance/tools/ac_trace.py bdd-acceptance/tools/junit_runner.py && echo 腳本未變
  ```
  預期輸出 `腳本未變`。
- [ ] **Step 6：留紅燈**（工作目錄必須乾淨）。`<IDS>` 為 `ACT_S12`–`ACT_S22` 的全部案例 ID 加上 `ACT_S08_5`；不含 `ACT_S02_4`、`ACT_S08_2`，以及使用者沒有接受例外而另行處理的案例。
  ```bash
  export PYTHONDONTWRITEBYTECODE=1
  python3 -m unittest discover bdd-acceptance/tools/tests > $R/unittest-at-T-p3.txt 2>&1; echo "exit=$?" >> $R/unittest-at-T-p3.txt
  python3 bdd-acceptance/tools/ac_trace.py --red <IDS> \
    --spec bdd-acceptance/tools/acceptance-spec.md --approval $R/acceptance-approval-v2.md \
    --manifest bdd-acceptance/tools/test-manifest.md --tests bdd-acceptance/tools/tests \
    --cmd "python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} bdd-acceptance/tools/tests" \
    --report $R/red-p3.md
  ```
  預期：`--red` 結束碼 0、`結論：通過`、執行型態 `當時執行`。`unittest-at-T-p3.txt` 中，既有 89 個測試只有 Task 3 Step 4 列的兩個失敗。`--red` 不通過時停下來回報，不得調整測試清單或測試指令的範圍來讓它通過。
- [ ] **Step 7：更新交接紀錄**（`T` 的 SHA、`<IDS>` 的完整清單、兩個輸出檔的路徑）。

#### Task 5：區段解析、指紋、差異輸出、ID 規則

**Files:**
- Modify: `bdd-acceptance/tools/ac_trace.py`

**Interfaces:**
- Consumes：既有的 `read_text`、`table_cells`、`clean`、`git_out`、`_git`、`UsageError`、`Finding`。
- Produces：
  - `@dataclass Section`：`name: str`、`kind: str`（`"preamble"`、`"common"`、`"plain"`、`"scenario"`）、`scenario_id: str | None`、`lines: list`（正規化後；表格列為 `list[str]`，其他為 `str`）。
  - `Spec` 新增 `sections: list[Section]`；`Case` 新增 `scenario: str`、`cells: tuple`。
  - `decode_spec(data: bytes, what: str) -> str`：規格內容唯一的解碼入口（`utf-8-sig`）；無法解碼時丟 `UsageError`。
  - `spec_lines(text: str) -> list[str]`：規格內容唯一的切行入口，`text.replace("\r\n", "\n").split("\n")`。
  - `spec_cells(line: str) -> list[str] | None`：規格內容的表格列判定與欄位清單（Global Constraints「指紋定義」第 2 項）；不是表格列時回傳 `None`。現行的 `table_cells` 保留給其他檔案使用，不修改。
  - `read_spec_blob(repo: Path, blob: str) -> str | None`：以 `subprocess.run(["git", "cat-file", "blob", blob], capture_output=True)`（不傳 `text=True`）取得位元組，交給 `decode_spec`；取不到時回傳 `None`。
  - `parse_spec_text(text: str, what: str) -> Spec`；`parse_spec(path)` 改為 `read_bytes()` 後經 `decode_spec` 再呼叫它。格式錯誤丟 `UsageError`。函式內不得出現 `splitlines()` 或不帶參數的 `strip()`。
  - `common_for(spec: Spec, case_id: str) -> list`
  - `fingerprints(spec: Spec) -> dict[str, str]`：鍵為案例 ID 與 `區段：<名稱>`。
  - `@dataclass TableRow`：`fingerprint: str`、`status: str`、`approved_in: str`。
  - `table_from_legacy(repo: Path, approval: Approval) -> dict[str, TableRow]`（設計 6.6；不符時丟 `UsageError`）。blob 內容經 `read_spec_blob` 取得。
  - `@dataclass DiffResult`：`rows: list[tuple[str, str, str]]`（異動、項目、說明）、`table: dict[str, TableRow]`、`violations: list[Finding]`、`version: str`、`summary: str`。
  - `id_rule_violations(spec: Spec, prev_table: dict) -> list[Finding]`
  - `compute_diff(spec: Spec, prev_table: dict | None, prev_version: str | None) -> DiffResult`
  - `render_diff(result: DiffResult) -> str`
  - `parse_approval` 新增讀取 `prev_version`、`prev_hash`、`table: dict | None`、`diff_rows: list | None`、`legacy: bool`；本 Task 只供 `--prev` 使用，尚不改變目前核准紀錄的判定。
  - `build_parser`、`run`：加入 `--diff`、`--prev`；`--approval`、`--manifest`、`--tests` 改為只在需要的模式必填（缺少時 `UsageError`）。

- [ ] **Step 1：執行** `test_spec_sections.py`、`test_fingerprint.py`、`test_diff.py`，確認仍全部失敗。
- [ ] **Step 2：實作區段解析與指紋**（Global Constraints「指紋定義」）。正規化只做清單上的四項；是否多做由 `ACT_S13_4` 的 `_other_line_separators`、`_fullwidth_space`、`_blank_line_mid_section`、`_blank_line_in_fence` 與 `ACT_S14_7` 的 `_legacy_prev_special_chars_unchanged` 驗證。
- [ ] **Step 3：實作 `--diff`**，含舊格式前一版的換算與 ID 規則。
- [ ] **Step 4：執行** `test_fingerprint.py`、`test_diff.py`。預期：全部通過。`test_spec_sections.py` 預期全部通過（格式錯誤由 `parse_spec` 丟出，不依賴後面的 Task）；若其中有測試因目前的核准紀錄判定尚未實作而失敗，記入交接紀錄，留到 Task 6。
- [ ] **Step 5：執行驗證指令 1**。預期：既有 89 個測試的結果與紅燈 commit 相同（兩個失敗），其餘新測試檔仍失敗。
- [ ] **Step 6：提早核對實際規格的差異**（唯讀）：
  ```bash
  PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --diff \
    --spec bdd-acceptance/tools/acceptance-spec.md --prev $R/acceptance-approval-v1.md
  ```
  預期：`修改` 只有 `ACT_S02_4`、`ACT_S08_2`、`ACT_S08_5`；`新增` 只有 `ACT_S12` 以後的案例；`區段修改` 只有 `區段：開頭` 與 `區段：案例展開檢查清單`；沒有 `移除`。多出任何一筆就停下來回報整合者，不繼續後面的 Task。
- [ ] **Step 7：commit**（`feat(bdd-acceptance-p3): 區段解析、案例指紋與差異輸出`）並推送；更新交接紀錄。

#### Task 6：新格式核准紀錄與所有模式的核對

**Files:**
- Modify: `bdd-acceptance/tools/ac_trace.py`、`bdd-acceptance/tools/tests/helpers.py`（只改 `RECORD_FORMAT_DEFAULT`）

**Interfaces:**
- Consumes：Task 5 的 `fingerprints`、`parse_spec_text`、`TableRow`、`parse_approval` 的新欄位。
- Produces：
  - `parse_approval`：目前的核准紀錄是舊格式時丟 `UsageError`（訊息含 `需要新格式`）；新格式的格式檢查（設計 6.2、Global Constraints「版本欄」）。函式加參數 `role: str`（`"current"`、`"prev"`、`"chain"`），舊格式只在 `"prev"` 與 `"chain"` 的第一份被接受。
  - `spec_repo(spec_path: Path) -> Path`：規格檔所在 repo 的 toplevel。
  - `approval_findings(ctx: Context) -> list[Finding]`：規格與指紋表的核對（設計 6.3 的表）、從規格 commit 重算、祖先關係、使用者原話。所有模式在產生報告前呼叫。規格 commit 的規格內容以 `git rev-parse <規格 commit>:<規格路徑>` 取得 blob 雜湊後經 `read_spec_blob` 讀出，不用 `git show` 的文字輸出。
  - `Context` 新增 `spec_repo: Path`、`fingerprints: dict[str, str]`。
  - 移除 `spec-hash-mismatch` 的兩處判定（`coverage_findings` 與 `run`）。

- [ ] **Step 1：執行** `test_approval_format.py`、`test_spec_binding.py`，確認失敗。
- [ ] **Step 2：實作** `parse_approval` 的新格式與 `approval_findings`，接進 `--coverage-only`、`--red`、`--run`、`--run --regression`。
- [ ] **Step 3：把 `helpers.RECORD_FORMAT_DEFAULT` 改為 `"table"`**。從這裡開始，既有測試也使用新格式紀錄。
- [ ] **Step 4：執行** `test_approval_format.py`、`test_spec_binding.py` 的 `SpecBindingTests`、`SpecCommitTests`，以及 `test_coverage.py`。預期：全部通過，但 `ACT_S17_5`、`ACT_S18_2` 中用到 `--cases` 的測試留到 Task 8，`ACT_S18_7` 留到 Task 7。
- [ ] **Step 5：執行驗證指令 1**。預期失敗的只有：`SpecFileTests`、`test_red_fingerprint.py`、`test_partial.py`、`test_verify_chain.py`、`test_ACT_S08_5_*`，以及 Step 4 列出留到後面的測試。其他既有測試失敗時，先確認是不是測試依賴舊格式的行為，逐一記入交接紀錄後修正；不得為了通過而削弱斷言。
- [ ] **Step 6：commit**（`feat(bdd-acceptance-p3): 新格式核准紀錄與指紋表核對`）並推送；更新交接紀錄。

#### Task 7：規格檔三項檢查、紅燈證據的指紋綁定、跨階段測試檔差異

**Files:**
- Modify: `bdd-acceptance/tools/ac_trace.py`

**Interfaces:**
- Consumes：Task 6 的 `Context.spec_repo`、`Context.fingerprints`、`approval_findings`。
- Produces：
  - `spec_file_findings(spec_path: Path, spec_hash: str) -> list[Finding]`：三項檢查（設計 6.3 的指令），各自獨立執行，每一項不符各回傳一筆。有發現時，`run` 依 Global Constraints「規格檔檢查不符時的輸出」處理：不呼叫 `execute`；stdout 輸出失敗診斷；不附證據區塊；略過寫入 `--report` 的那一段（不建立檔案與上層目錄）；回傳 1。
  - `fingerprint_at_blob(repo: Path, blob: str, case_id: str) -> str | None`：以 Task 5 的 `read_spec_blob` 讀 blob、`parse_spec_text` 解析、回傳該案例的指紋；取不到、無法解析、沒有該案例時回傳 `None`。同一個 blob 只解析一次。
  - `bind_red_evidence`：把 `d.get("spec_hash") == approved` 換成 `fingerprint_at_blob(ctx.spec_repo, d.get("spec_hash"), cid) == ctx.fingerprints[cid]`。
  - `_trace_red`：第 632–645 行（base-v3 的行號）的拒絕改為在說明中列出 `git diff --stat <Reviewed-SHA> HEAD -- <測試原始檔>`，不產生 Finding。

- [ ] **Step 1：執行** `SpecFileTests`、`test_red_fingerprint.py`、`test_red_binding.py`，確認失敗的範圍符合預期。
- [ ] **Step 2：實作** 三項檢查、指紋綁定、`_trace_red` 的修改。
- [ ] **Step 3：執行** `test_spec_binding.py`、`test_red_fingerprint.py`、`test_red_binding.py`、`test_exceptions.py`。預期：全部通過（用到 `--cases` 的測試除外）。
- [ ] **Step 4：確認 `ACT_S19_4` 的測試真的驗到第三項檢查**（審查第 1 輪 P2-2；在 commit 之前做，暫時的修改不得 commit）：
  1. 暫時讓 `spec_file_findings` 略過第三項（`git cat-file -e`）的檢查，其他不動。
  2. 執行這兩個測試，輸出存檔：
     ```bash
     PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s bdd-acceptance/tools/tests -p 'test_spec_binding.py' \
       -k test_ACT_S19_4 > $R/mutation-s19-4-p3.txt 2>&1; echo "exit=$?" >> $R/mutation-s19-4-p3.txt
     ```
     預期：`_object_missing` 與 `_object_missing_only` 兩個都是 FAIL、0 個 ERROR。`_object_missing_only` 的失敗訊息應顯示結束碼是 0 而不是 1；`_object_missing` 的失敗訊息應顯示找不到含 `沒有對應的物件` 的那一行。
  3. 還原暫時的修改，重跑同一個指令（輸出不存檔），預期兩個都通過。
  4. 有任何一個測試在第 2 步通過：測試沒有驗到這項檢查，停下來修正測試，不得繼續。
  5. `$R/mutation-s19-4-p3.txt` 寫檔、不 commit，由整合者 commit；交接紀錄記下檔案路徑與第 2、3 步的結果。
- [ ] **Step 5：執行驗證指令 1**。預期失敗的只有 `test_partial.py`、`test_verify_chain.py` 與其他用到 `--cases` 的測試。
- [ ] **Step 6：commit**（`feat(bdd-acceptance-p3): 規格檔檢查與以指紋綁定紅燈證據`）並推送；commit 前確認 `git status --porcelain` 只列出 `bdd-acceptance/tools/ac_trace.py`，而且 Step 4 的暫時修改已經還原（重跑 `-k test_ACT_S19_4` 兩個都通過）。更新交接紀錄。

#### Task 8：只驗指定案例、逐版核對

**Files:**
- Modify: `bdd-acceptance/tools/ac_trace.py`

**Interfaces:**
- Consumes：Task 5 的 `compute_diff`、`table_from_legacy`、`id_rule_violations`；Task 6 的 `parse_approval(role=…)`。
- Produces：
  - `--run --cases ID [ID ...]`：`judge_run`、`case_views`、`bind_red_evidence` 只處理指定的案例；未指定案例的測試不列入判定；其餘檢查（`approval_findings`、`spec_file_findings`、執行完整性、測試指令結束碼、JUnit）不變。報告模式 `"partial"`，標題 `# 部分驗收（僅指定案例，非完整驗收）`，執行資訊列出指定的案例 ID。`run` 的回傳值：有致命發現為 1，否則 3。
  - `verify_chain(paths: list[Path], repo: Path) -> list[Finding]`（設計 6.8 的三件事與第 1 版的核對）。
  - `render_chain_report(paths, findings) -> str`：標題 `# 逐版核對`、`結論：` 行、每一版一行。

- [ ] **Step 1：執行** `test_partial.py`、`test_verify_chain.py`，確認失敗。
- [ ] **Step 2：實作 `--cases`**。
- [ ] **Step 3：實作 `--verify-chain`**。比對「本版差異」與「指紋表」時以項目為鍵，不比「來源」欄與列的順序。
- [ ] **Step 4：執行驗證指令 1**。預期：`OK`，執行後 `git status --porcelain --untracked-files=all` 為空。
- [ ] **Step 5：commit**（`feat(bdd-acceptance-p3): 只驗指定案例與逐版核對`）並推送；更新交接紀錄，回報分支頂端 SHA。

#### Task 9（整合者）：補齊 v2 核准紀錄、逐版核對、完整驗收

對應設計第 7 節啟動順序第 4–6 步。在階段 worktree 執行。

- [ ] **Step 1：產生兩節**：
  ```bash
  PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --diff \
    --spec bdd-acceptance/tools/acceptance-spec.md --prev $R/acceptance-approval-v1.md
  ```
  把 stdout 原樣接在 `$R/acceptance-approval-v2.md` 的「接受的例外」之後；填「來源」欄；「核准範圍」改成摘要行的內容。版本、規格 commit、原話不改。
- [ ] **Step 2：與核准時的 `git diff` 核對，並請使用者過目**。清單必須符合 Task 5 Step 6 的預期。列出使用者沒有核准過的變動時停下來，不送審、不自行解釋（設計 L561）。
- [ ] **Step 3：commit 並推送紀錄分支**，再執行驗證指令 5（逐版核對）。預期結束碼 0。
- [ ] **Step 4：執行驗證指令 1、2、3**。驗證指令 2 預期結束碼 0，並確認報告：未變的 50 個案例採用 `red-p1-replay.md`（經 `Phase`／`Reviewed-SHA` 追溯，並列出 `Reviewed-SHA` 到 `HEAD` 之間測試檔的差異範圍）；`ACT_S12` 以後的案例與 `ACT_S08_5` 採用 `red-p3.md`；`ACT_S02_4`、`ACT_S08_2` 出現在 `## 核准例外` 並附剩餘風險，而且它們的 10 個測試在證據表中都是通過（不是未執行或 skip）。
- [ ] **Step 5：依規劃書與 git-branch-workflow skill 第 5 節送 Codex 審查**（4.4），附「送審額外要求」。

#### p3 完成條件

- `git diff bdd-acceptance-base-v3..HEAD --stat` 只包含 `bdd-acceptance/tools/ac_trace.py`、`bdd-acceptance/tools/test-manifest.md`、`bdd-acceptance/tools/tests/` 下的檔案。
- 設計第 7 節的四個成功條件成立（Task 9 Step 2、Step 4 的結果）。
- 驗證指令 1、2、3、5 全部通過；Codex 審查結論為通過，且受審 SHA 等於準備合併的 SHA。

---

### 驗證指令（規劃書同名章節的修訂）

1. 不變：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`，預期 `OK`，執行後工作目錄乾淨。
2. 自我完整驗收改為：`--approval $R/acceptance-approval-v2.md`、`--red-evidence $R/red-p1-replay.md $R/red-p3.md`、`--report $R/acceptance-run-<標記>.md`（`<標記>`：`p3`、`int-p3`）。預期結束碼 0。
3. 不變：`bash git-branch-workflow/sim-v0.6.sh`。
4. 不變（p2 整合後才加）：`template-check.py`。
5. 新增，逐版核對（先確認輸入檔就是紀錄分支上已提交的版本，設計 6.8 審查項目第 6 項的 (a)）：
   ```bash
   git -C /Users/eason/playground/workflow-records ls-files --error-unmatch -- \
       bdd-acceptance/acceptance-approval-v1.md bdd-acceptance/acceptance-approval-v2.md \
     && git -C /Users/eason/playground/workflow-records diff --quiet HEAD -- \
       bdd-acceptance/acceptance-approval-v1.md bdd-acceptance/acceptance-approval-v2.md \
     && PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --verify-chain \
       $R/acceptance-approval-v1.md $R/acceptance-approval-v2.md
   ```
   預期結束碼 0。

4.6、4.7 的 `<驗證指令>` = 1 && 2 && 3 && 5（p2 整合後再 && 4）。`--regression` 與 `--cases` 都不得用在 4.6、4.7。

### 送審（4.4）額外要求

在規劃書既有的要求之外，請審查者逐項確認（設計 6.8 新增的六項，加上使用者 2026-12-07 的要求）：

1. 核准紀錄 v2 已執行逐版核對並通過；輸入是紀錄目錄中從 v1 起的全部版本。
2. 區段變動（開頭、案例展開檢查清單）沒有帶入會改變案例判定的規則。
3. 驗證指令沒有使用 `--cases`，也沒有改寫結束碼的包裝；其中包含逐版核對。
4. 紅燈之後被修改的測試沒有削弱斷言。範圍含跨階段的修改：`test_coverage.py`、`test_red_binding.py`、`test_run_source.py`、`test_red.py` 相對 `Reviewed-SHA ba1f9b4` 的差異，以及 `helpers.py` 的修改。
5. 沒有被修改而仍標為「既有」的案例（本規格全部為「新增」）。
6. 餵給逐版核對的紀錄檔就是紀錄分支上已審查的版本（驗證指令 5 的前兩行，加上 `git log -- <v1 紀錄檔>` 沒有審查之後的新 commit）。
7. **例外案例**：`ACT_S02_4` 的 8 個測試、`ACT_S08_2` 的 2 個測試，在驗收報告中每一個都實際執行且通過；逐一列出測試識別與結果。
8. 新情境案例的紅燈原因都是「差異輸出不可用」而不是測試準備有錯。這批紅燈只證明新格式的前提在 v4 不存在，不代表各案例已經執行到自己的行為斷言；請另外確認 `assert-map-p3.md` 把每個預期結果子項都對應到實際斷言，而且整合者閘門（Task 4 Step 4）有執行紀錄。
9. `fingerprint_at_blob` 在 blob 取不到、無法解析、沒有該案例時，沒有改用目前的規格。
10. 指紋的正規化只做設計 6.1 封閉清單上的項目（換行形式限 LF 與 CRLF、表格欄位前後的半形空格與 Tab、區段結尾的空白行、檔案開頭的 BOM——最後一項依使用者的決定），沒有刪除或合併其他文字：規格內容的解析路徑上沒有 `splitlines()`、沒有不帶參數的 `strip()`；讀 git blob 沒有用 `text=True`，也沒有經過 `git_out`。
11. `ACT_S19_4`：`$R/mutation-s19-4-p3.txt` 顯示拿掉第三項檢查時兩個測試都失敗（FAIL，不是 ERROR）；`_object_missing_only` 有刪除物件之前的對照組與前提自我檢查。
12. 規格檔檢查不符時沒有寫入 `--report`、沒有執行測試指令、沒有證據區塊（`ACT_S19_1` 的測試有對應的斷言）；規格檔三項都成立時，其他失敗情況仍照常寫入 `--report`，既有行為沒有被改掉。

### 後續銜接（p3 整合並通過 4.6 之後；都不在 p3 的範圍內）

- **規劃書**：「檔案格式契約」改寫為新的規格解析規則、核准紀錄格式、CLI；Global Constraints 的結束碼加 `3`；「報告文字呈現約定」併入本計畫的固定字串。
- **p2 接回**：在 p2 worktree 執行 `git fetch origin && git merge origin/feat/bdd-acceptance`。規劃書「p2 完成條件」的 `git diff bdd-acceptance-base-v2..HEAD --stat` 在同步後會包含 p3 的變更，要改成以同步後的整合分支為基準（`git diff origin/feat/bdd-acceptance...HEAD --stat`）。同步後依草案 4.4 重新確認。
- **p2 Task 9 的三處更新**（設計 6.7）：`bdd-acceptance/templates/approval.md`（九個欄位、指紋表、本版差異；規格雜湊只供追溯）、`bdd-acceptance/templates/acceptance-spec.md`（只有情境區段內的列是案例；人工例外申請可以用表格）、`$R/template-check.py`（不再比對 `規格雜湊不符`；fixture 的核准紀錄改由 `--diff` 產生）。
- **p2 Task 10**：`SKILL.md` 寫入只驗指定案例不得用於 4.6、4.7、逐版核對的時機、引用案例一律用 ID、設計 6.8 的六個審查項目。
- **p2 Task 11**：壓力測試加入設計 L541–L543、L552、L560 的審查情境。
- p2 的 Task 10、11 仍待使用者放行。

### 未驗證項目（預期）

- Windows 實機執行（CRLF 的處理只以測試中的位元組轉換驗證）。
- 規格放在另一個 repo 的用法：只測了同一個 repo 的另一個 worktree。
- 設計 6.8「靠程序把關的」各項，腳本不提供保證。
- `ACT_S19_4` 的建構方式（刪除 loose object）只在 git 2.54.0、macOS 實測過（「已查證的現況」）。其他 git 版本或作業系統上，前兩項檢查若因為讀不到 blob 而失敗，`_object_missing_only` 的前提自我檢查會直接判定失敗並指出是 fixture 的前提不成立，不會誤判為通過；屆時要換建構方式，不得拿掉前提自我檢查。
- 「拿掉第三項檢查，`ACT_S19_4` 的測試會失敗」目前是依建構方式推論，要到 Task 7 Step 4 實際執行才算確認。
- 規格檔檢查不符時不寫入 `--report`：先前留在同一路徑的舊報告不會被更新。使用者誤把舊報告當成這次的結果提交時，腳本不會擋；報告本身記有當時的 `HEAD` 與規格雜湊，採用時仍會依既有規則核對。
- 實際規格以新腳本算出的差異是否只有預期的項目：要到 Task 5 Step 6 才能確認。

### 審查第 1 輪已定案的事項（2026-12-07，`plan-review-r1.md`）

這是該輪審查的判定，不是 v2 規格的核准。

- 新情境案例的紅燈：採本計畫的做法（紅燈 commit 上因 v4 沒有 `--diff` 而失敗）。它只證明新格式的前提不存在，不能宣稱各案例已經執行到自己的行為斷言；斷言對照表與整合者閘門必須執行。
- `ACT_S05_9`：保留不改，「被修改」依指紋變化解讀。
- 區段結尾的空白行不計入指紋：同意；列為第三項例外並寫進設計 6.1（設計第 12 版已寫入，待核准）。
- `ACT_S04_3` 的測試改用 `v2` 與 `approval-a.md`：同意；原測試的三項檢查保留。
- 命名 `p3`、`bdd-acceptance-base-v3`、`bdd-acceptance-plan-v4`：同意。整合者由新開的 Claude 主 session 承接。

### 待使用者確認

1. **例外候選**：`ACT_S02_4`、`ACT_S08_2`（「核准前檢查」第 3、4 點）仍是候選，隨確切的規格 commit 與 `git diff` 送核；審查第 1 輪沒有代替這項核准。
2. **規格檔檢查不符時不寫入 `--report`**（設計第 12 版 6.3、Global Constraints）。審查第 1 輪要求明定，本計畫選「不寫入」：那個路徑通常就是要提交的證據檔，寫入會覆蓋先前有效的報告，也會留下一份放在證據位置、卻不是證據的檔案。另一種做法是照其他失敗情況把診斷也寫進檔案，好處是同一路徑永遠反映最近一次執行。這會改變使用者看得到的行為，請決定。
3. **檔案開頭的 BOM 列為第四項例外**（設計第 12 版 6.1）。現行 `read_text` 本來就去除 BOM，第 1 版計畫沒有把它列出來，是修訂時發現的同一類缺口。本計畫選「列為例外、沿用現行解碼」，不需要新程式。另一種做法是把 BOM 算成內容（加上 BOM 會讓 `區段：開頭` 列為修改），需要另寫解碼路徑，`_bom_added` 的預期結果也要反過來。
4. **「空白」只指半形空格與 Tab**（設計第 12 版 6.1）。後果：規格檔裡表格欄位前後的全形空白算成內容，補上或刪掉它會讓該案例列為修改。這是修訂 P2-1 時發現的同一類缺口（不帶參數的 `strip()` 會去除全形空白等字元）。
5. **設計第 12 版的核准**（設計第 9 節第 4 項）：上面第 2、3、4 項，加上已同意方向的區段結尾空白行與換行的定義。核准之前，整合者前置作業不開始。

### 修訂紀錄

- 第 2 版（2026-12-07）：依審查第 1 輪（`plan-review-r1.md`，受審 SHA-256 `a777091d…`，3 項 P2）修訂。未列出的章節與第 1 版相同；新增案例的數量不變（11 個情境、80 個案例），只增加測試。
  - **P2-1（`splitlines()` 超出正規化範圍）**：Global Constraints「指紋定義」改寫——規格內容只把 CRLF 轉成 LF 再依 LF 切行；正規化改成四項的封閉清單。`ACT_S13_4` 補上 `_other_line_separators` 等測試與做法說明。同一類缺口一併處理：不帶參數的 `strip()`（「空白」限半形空格與 Tab，新增 `_fullwidth_space`）；讀 git blob 的路徑不得轉換換行（Task 5 新增 `decode_spec`、`spec_lines`、`spec_cells`、`read_spec_blob`，`ACT_S14_7` 新增 `_legacy_prev_special_chars_unchanged`，Review Focus 第 6、7 項）；BOM（待使用者確認第 3 項）。
  - **P2-2（`ACT_S19_4` 沒有驗到第三項檢查）**：保留原本的測試並改為要求 `沒有對應的物件` 那一行必須出現；新增 `_object_missing_only`（含刪除物件之前的對照組與前提自我檢查）；Task 7 新增 Step 4，實際拿掉第三項檢查確認兩個測試都失敗，輸出存為 `$R/mutation-s19-4-p3.txt`；送審額外要求第 11 項；Task 1 新增 `remove_loose_object`。建構方式已實測（「已查證的現況」）。「未驗證項目」原本那一條改寫。
  - **P2-3（報告行為與設計不一致）**：不再自行解讀「不產生報告」；設計第 12 版 6.3 寫明檢查不符時的輸出，本計畫 Global Constraints 新增「規格檔檢查不符時的輸出」，明定不寫入 `--report`；`ACT_S19_1` 的預期結果與測試補上 `--report` 的斷言（`_existing_report_untouched`，以及四個模式測試各自斷言路徑不存在）；「核准前檢查」第 3 點 `ACT_S04_1` 的說明改寫；送審額外要求第 12 項。
  - **已定案事項的落實**：「紅燈的歸因」與送審額外要求第 8 項寫明這批紅燈能證明的範圍；`ACT_S05_9`、`ACT_S04_3`、命名與整合者的敘述改為定案；「核准前檢查」第 2 點改為引用設計第 12 版；「待使用者確認」重寫，已定案的移到「審查第 1 輪已定案的事項」。
  - **其他**：狀態與 Spec 兩段更新（設計第 11 版備份路徑、第 12 版 SHA）；「已查證的現況」加上本次的實測；整合者前置作業加上放行狀態，Step 1 改為併入使用者核准的設計版本；Task 1 的 `rewrite_spec` 寫明以位元組讀寫，新增 `write_spec_bytes`；Task 6 的 `approval_findings` 寫明經 `read_spec_blob` 讀規格 commit 的內容；Task 7 的步驟重新編號。

---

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
- v5（2026-12-08，對應 tag `bdd-acceptance-plan-v4`）：經使用者對話框直接核准設計第 12 版（SHA-256 `da7f3956…`）四項決策與同步後的 p3 實作計畫，正式併入階段 p3（per-case），新增結束碼 `3` 與「檔案格式契約」更新註記，並同步 `ACT_S18_2`（補「只驗指定案例」與 `_not_ancestor_cases`）、`ACT_S22_9`（補 `結論：不通過` 與不適用結束碼 2 說明）及 Task 2 Step 2 的 `\u2028` 跳脫寫法。
- v5.1（2026-12-09）：經使用者透過對話框核定（回應 M13 第 2 輪審計 `audit-m13-r2.md` B1），將 Task 11 Step 2 原 v4 條文對齊 v5 `ACT_S16_6`，明定以「2A 裸『核准』拒收防竄改＋2B 最小合法原話（含版本號與規格 commit 前 7 碼）零步驟提示接續」作為壓力測試第二段驗收條件。
