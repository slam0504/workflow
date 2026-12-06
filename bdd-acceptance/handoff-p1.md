# 交接紀錄：bdd-acceptance-p1-ac-trace

- **目前狀態**：Task 7 第 2 輪修正完成（`ac_trace.py` 紅燈證據逐測試差異判定、`diff --name-only` 失敗回報為致命發現），待第 3 輪審查，Task 8 未放行（分支：`feat/bdd-acceptance-p1-ac-trace`，最新 SHA：`a2ff77411e66493fc4c064c503830ca9875f677a`，已推送；第 2 輪修正前受審 SHA `3fe8eb8a65caf8e932fcf3eb516b17e13e41de07`；測試凍結點 `T` = `0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`）
- **基準起點**：`bdd-acceptance-base-v1`（`99fec75`）
- **相關連結**：規劃書 tag `bdd-acceptance-plan-v1`（`78035e3`）｜核准紀錄 `/Users/eason/playground/workflow-records/bdd-acceptance/acceptance-approval-v1.md`｜審查紀錄：尚無
- worktree：`/Users/eason/playground/workflow-bdd-p1`

## 1. 已做的決定
- 已完成 Task 1 Step 1–7：`helpers.py`、`fixtures/fake_runner.py`、`fixtures/sample_suite/sample_{mixed,pass,skip}.py`、`fixtures/junit/{pytest,phpunit,jest,go}.xml` 與 `SOURCES.md`、`test_junit_runner.py`（S01）、`test_coverage.py`（S02）、`test_run_source.py`（S03、S04）、`test_formats.py`（S11）。一個 commit：`test: ac-trace S01–S04、S11 驗收測試`。沒有任何實作檔。
- **`FixtureProject.cmd` 用 `sys.executable`**（加引號）取代規劃書寫的 `python3`，跨平台較穩。其他介面名稱與簽名照規劃書。
- `GIT_ENV`（身分、`GIT_CONFIG_GLOBAL=<devnull>`、`GIT_CONFIG_NOSYSTEM=1`、`PYTHONDONTWRITEBYTECODE=1`）由 `run_cli` 與 `helpers.git` 一律帶入，所以不讀使用者的 git 設定（含全域 ignore），也不會在 fixture 與受測目錄寫 `__pycache__`。
- fixture repo 內也設了本機 `user.name/email`（讓 `fake_runner` 的 `side_effect: commit` 可用）。
- `FixtureProject.squash_into_integration`：從 fixture 初始 commit（`self.init_sha`）建 `integration` 分支，`merge --squash <stage_head>`，訊息 trailer 依序為 `Refs: demo-plan`、`Phase`（`phase=None` 時省略）、（`trailer_gap=True` 時一個空行）、`Reviewed-SHA`。Task 2 寫 S08 時若需要別的分支基準可自行調整（只改 helper，不改介面名稱）。
- 額外加的輔助（規劃書未列，後續可用）：`scratch_dir(tc)`、`git(cwd, *args)`、`hash_object(path)`、`lines_with(text, *needles)`、`scenario_tests(manifest, result, message)`、`output_of(proc)`、`APPROVAL_FIELDS`、`SAMPLE_SUITE`、`JUNIT_SAMPLES`。`fake_runner` 的 `tests` 項目另支援選填 `type`（failure／error 元素的 `type` 屬性，預設 `AssertionError`／`RuntimeError`）；`echo_env` 以附加方式寫 JSON 行 `{"AC_RUN_DIR":…,"out":…}`。
- `FixtureProject.approve(record_version, exceptions, **overrides)` 寫到 repo 外的 `approval-<record_version>.md`；`fx.approval_path` 是 v1 的路徑，`fx.ac` 預設使用它。
- **測試對報告文字的約定**（Task 4–6 的實作必須滿足，這些是測試寫死的字串）：
  - 缺少測試：同一行含案例 ID 與 `缺少測試`；孤兒：同一行含 ID 與 `孤兒 ID`；`--coverage-only` 的失敗列要含案例 ID 加原始檔路徑或測試名稱（S02_3）。
  - 核准紀錄欄位缺少或空白：結束碼 2，輸出中有一行同時含欄位中文名稱（`版本`、`規格路徑`、`規格 commit`、`規格雜湊`、`核准日期`、`使用者原話`、`核准範圍`）與 `缺少`、`空白`、`空` 其中之一。
  - 規格雜湊不符：stdout 同時含核准紀錄的雜湊與目前檔案的雜湊。
  - S04_3 執行資訊：stdout 含 `FAKE_RUNNER` 的絕對路徑（指令）、`開始`、`結束`、HEAD SHA、規格雜湊、`v1`、`platform.python_version()`、`platform.system()`、`ac_trace.py` 的絕對路徑、其 `git hash-object`、`受測工作目錄之外`。
  - 非正式證據：stdout 含 `非正式證據`。
  - 重複測試識別（S03_4）：stdout 含完整 `classname::name`。
  - S11：逐案例結果要在含案例 ID 的行出現 `通過`（且該行沒有 `未通過`、`失敗`、`skip`）、`失敗`、`skip`（不分大小寫）；全部三個 ID 都不得有「未執行」「未登記」的行。
- **JUnit 讀取要點**（Task 5）：jest-junit 樣本的 `classname` 與 `name` 相同且含空白；jest 與 PHPUnit 的失敗元素沒有 `message` 屬性；PHPUnit 的 `testsuite` 巢狀；Go 的 testcase 順序與原始碼不同、skip 資訊在 `message`。

## 2. 已驗證／未驗證
- **已驗證**（受測 SHA：`cdc90f0`，內容與 commit 前相同）：
  - 在 p1 worktree 根目錄 `python3 -m unittest discover -v bdd-acceptance/tools/tests`：`Ran 37 tests`、`FAILED (failures=37)`；`... FAIL` 37 行、`... ERROR` 0 行、`... ok` 0 行；`_FailedTest`／`ImportError` 0 次；所有失敗訊息都是「被測腳本不存在：<路徑>」（33 筆是 `ac_trace.py`，4 筆是 `junit_runner.py`，即 S01 全部）。
  - `git diff bdd-acceptance-base-v1..HEAD --stat`：只有 `bdd-acceptance/tools/tests/` 下 14 個檔案。
  - commit trailer：`git interpret-trailers --parse` 讀到 `Refs`、`Phase`、`Co-Authored-By` 三行。
  - 輔助驗證（臨時，未 commit，已刪除）：用一支約 20 行的暫時 `junit_runner.py` 跑 S01，4 個測試中 3 個通過；失敗的 `exit_code_nonzero_on_failure` 是暫時腳本沒有把 failure 計入 `wasSuccessful()`，不是測試本身的問題（真正的 `junit_runner.py` 在 Task 3 實作）。另直接執行 `fake_runner.py` 確認 `failure`／`skipped` 輸出與 `mtime_offset` 生效。
- **未驗證**：
  - S02–S04、S11 的斷言邏輯只經過紅燈（都在第一次 `run_cli` 就失敗），尚未對真正的 `ac_trace.py` 執行；`FixtureProject` 的建立流程（init、commit、approve）每個測試都實際跑過，沒有出錯。`approve` 的覆寫、CRLF、`squash_into_integration`、`echo_env`、`files`、`side_effect` 等路徑，到 Task 4、5 才會首次實際使用。
  - Windows 未測（`quote_path` 的 Windows 分支未執行）。

### S11 樣本來源（詳見 `fixtures/junit/SOURCES.md`）
| 樣本 | 狀態 |
|---|---|
| `pytest.xml` | 實際產生：pytest 9.2.0（Python 3.15.2）；只把本機絕對路徑換成 `/work/py`、`hostname` 換成 `host` |
| `jest.xml` | 實際產生：jest 30.5.2 + jest-junit 17.0.0；只把本機絕對路徑換成 `/work/js` |
| `go.xml` | 實際產生：gotestsum（`@latest`，Go 1.27.4），未改動 |
| `phpunit.xml` | **手寫**（本機沒有 `php`），依 PHPUnit JUnit 日誌格式自行編寫，含巢狀 `testsuite`；**未驗證**，與真實輸出的差異未知。我沒有實際擷取官方文件對照 |

產生用專案在 `.scratch/junit-samples/`（venv、`node_modules`、gotestsum 都在裡面，不 commit）。

## 3. 下一步
1. Task 2（新的 subagent）：從 `feat/bdd-acceptance-p1-ac-trace`（頂端 `cdc90f0`）寫 S05–S10 測試、`bdd-acceptance/tools/test-manifest.md`（要包含 Task 1 的 37 個測試，測試識別格式 `<模組>.<類別>::<方法>`）、`$R/assert-map-p1.md`。S02_4 的補充格式檢查分區記得把 Task 1 的七個 `approval_missing_*` 測試各列一列。
2. 驗證點：Task 2 Step 6 同 Task 1 Step 6（全部 FAIL、訊息是「被測腳本不存在」）；之後整合者閘門。
3. **提醒後續 Task（Task 3、5、8）的 `__pycache__` 風險**：repo 沒有 `.gitignore`，本機 `.git/info/exclude` 只有 `.scratch/`。`junit_runner.py` 在受測 worktree 內探索並匯入 `tests/` 會寫出 `bdd-acceptance/tools/tests/__pycache__/`（未追蹤檔），下一次 `ac_trace.py --run` 的執行前檢查（`git status --porcelain --untracked-files=all`）就會因此判定「非正式證據」。建議 Task 3 在 `junit_runner.py` 開頭設 `sys.dont_write_bytecode = True`（只動被測腳本本身）；另外直接用 `python3 -m unittest discover` 跑測試（不帶 `PYTHONDONTWRITEBYTECODE=1`）也會留下 `tests/__pycache__`，Task 2 Step 9 的紅燈紀錄在執行前才檢查 `git status`，不受影響，但之後再跑要先刪掉。是否把 `__pycache__/` 加進 `.git/info/exclude` 由整合者決定（我沒有動它）。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 只需要 `python3`（本機 3.15.2）與 git（2.54.0）。測試不需要任何外部服務或環境變數；暫存目錄在 `<worktree>/.scratch/ac-tests/`（`.scratch/` 已由 `.git/info/exclude` 排除，各 worktree 共用）。
- 重新產生 S11 樣本才需要網路與 `npm`、`go`；不重新產生就不需要。

## 5. 試跑觀察（草案 8.1 與流程）
- **worktree 環境準備時間**：`git worktree add` 約 0.04 秒（這個 repo 沒有相依套件需要安裝）；測試本身只用標準函式庫，不需準備。S11 樣本工具另外裝在 `.scratch/junit-samples/`：venv + pytest 約 21 秒、`npm install jest jest-junit` 約 73 秒、`go install gotestsum` 約 11 秒（只做一次，不是每個 worktree 都要）。
- 完整測試目前 37 個測試約 27–31 秒（每個測試建一個 fixture git repo）；後續 Task 加到約 100 個測試後預期超過 1.5 分鐘，Task 8 的 `--run` 還會再跑一輪，要留意時間。
- 草案 4.3 的 `git worktree add -b … <base tag>` 指令照抄可用；`git push -u` 照常；commit 訊息用 `git commit -F <git 目錄內的檔案>` 並確認 trailer，流程無卡點。
- 規劃書沒寫到、我自行補的決定：上列「已做的決定」中的輔助函式與報告文字約定；未更動規格或規劃書。

---

# Task 2（Step 1–8）追加紀錄

## T2-1. 已做的決定與完成項目
- 頂端 SHA：`f9a3dd38d8c0a4bfde15357006a5c29b78d403aa`（commit `test: ac-trace S05–S10 驗收測試與測試清單`，trailer `Refs`／`Phase`／`Co-Authored-By` 連續，已用 `git interpret-trailers --parse` 確認），已推送。
- 新增：`test_run_matching.py`（`MatchingTests` S05、`DataSourceTests` S06）、`test_red.py`（`RedModeTests` S07）、`test_red_binding.py`（`RedBindingTests` S08）、`test_exceptions.py`（`ExceptionTests` S09）、`test_report.py`（`ReportTests` S10）、`bdd-acceptance/tools/test-manifest.md`（86 列：Task 1 的 37 個加 Task 2 的 49 個；由一次性指令用 `ast` 掃描產生，未 commit 產生腳本）。
- 紀錄分支檔（未 commit）：`assert-map-p1.md`（53 個案例全部列出，唯一的「缺」是 `ACT_S04_3` 的「規格路徑」）。
- 不使用 `subTest`；沒有寫任何實作。
- **helper 只擴充、沒有改既有介面**（`helpers.py`）：
  - `FixtureProject.squash_into_integration(..., with_trailers=True)` 新增關鍵字；`False` 時訊息完全沒有 trailer（S08_6 無 trailer）。
  - `FixtureProject.install_tool(rel="tools/ac_trace.py")`：把被測腳本複製進 fixture repo 並 commit（模擬腳本在受測工作目錄之內）。**必須在第一次 `run_cli` 之後才能呼叫**。
  - 模組函式：`REPORT_FOOTER`（固定結尾句）、`section(text, title)`（取 `## <title>` 段落）、`evidence_block(text)`（取唯一的 `json ac-trace-evidence` 區塊並解析）、`mark_red_commit(fx)`（在初始 commit 之後加「紅燈基準」commit）、`implement(fx)`（模擬實作 commit，不碰測試檔）、`red_evidence(fx, case_ids=None)`（以 `--red` 產生紅燈報告，寫在 repo 外，回傳路徑）、`stage_with_red(fx, case_ids=None)`（紅燈基準 commit → 紅燈報告 → 實作 commit，回傳 `(報告路徑, 紅燈 SHA, 實作 SHA)`）、`run_full(fx, red=None, regression=False, extra=(), **scenario)`、`add_test(fx, case_id, classname, name)`（事後新增已登記的測試，不 commit）。
- **整合分支流程的設計**：`squash_into_integration` 從 fixture 初始 commit 起算，所以 S08 的紅燈 commit 一律是初始 commit 之後的 `mark_red_commit`（否則紅燈 commit 會是整合分支 `HEAD` 的祖先，測不到 squash 追溯）。
- **S07 執行型態的決定**：腳本位於 fixture repo 之外就是「事後回放」，之內是「當時執行」。所以 S07_1 的主測試與 `test_ACT_S07_1_in_repo_run_type` 先以預定路徑呼叫一次 `--coverage-only`（讓腳本缺少時在這裡紅燈），再用 `install_tool()` 把腳本放進 repo 後從 repo 內執行；其他測試（含 S08 用的紅燈報告）從預定路徑執行，紅燈報告是「事後回放」型態，`--run` 必須接受。
- **`--red-evidence` 的呼叫方式**：`--red-evidence <路徑> [<路徑>…]`（一個旗標接多個值，測試只傳一個）。
- **`--run` 的需要紅燈證據的測試**都先用 `--red` 在 fixture 內產生紅燈報告（Task 5 完成前這一步就會紅燈）。

## T2-2. 新增的報告文字約定（Task 4–7 的實作必須滿足；測試寫死的字串）
- 標題行（整行）：`# 完整驗收（--run）`、`# 紅燈證據（--red）`、`# 回歸執行（未核對紅燈證據）`（用 `splitlines()` 比對整行）。
- `--run` 報告的四個段落標題行（以 `## ` 開頭，後綴可自由）：`## 結論與執行資訊`、`## 未通過案例`、`## 核准例外`、`## 逐案例證據表`，依此順序出現；固定結尾句（`REPORT_FOOTER`）在最後一行，位於證據表之後。`section()` 以 `## ` 標題切段，所以逐案例證據表內的「以 fake 通過」「以 sandbox／real 通過」**不能**用 `## ` 開頭（用 `###` 或粗體），且 fake 區在前。
- 測試層級的標記放在**含測試識別（`classname::name`）的同一行**：`未執行`、`未登記`；`原因未說明` 與 AC-MISSING 的缺少內容也在含測試識別的行。案例層級（`孤兒 ID`、`缺少測試`）在含案例 ID 的行。
- 資料來源：`來源未確認` 與資料模式不符分別在含案例 ID 的行（不符的行同時含 `資料模式` 與 `不符`）。
- 紅燈證據缺漏：含案例 ID 的行出現 `紅燈證據`（S08_2、S08_6 無 trailer、S09_3）；紅燈之後才新增的測試：含該測試識別的行出現 `紅燈`（S08_3）。
- `Reviewed-SHA` 的 commit 已不存在：含該 SHA（完整 40 碼）的行出現 `找不到`；結束碼 1、stderr 不得有 `Traceback`。
- 核准例外區（`## 核准例外`）：例外案例 ID、例外種類與剩餘風險文字在同一行；被 skip 的例外案例也要在此區出現。
- 階段內紅燈到 `HEAD` 之間的測試檔差異：報告含 `git diff --stat` 輸出（含 `<測試檔路徑> |` 一行與 `1 file changed`）。
- 證據表每個案例的**同一行**含：`<原始檔>:<AC-ASSERT 註解所在行號>`、該註解行的內容（例如 `AC-ASSERT: INV_S01_1 範例斷言`）、紅燈報告路徑（與 `--red-evidence` 傳入的字串相同）、紅燈 commit 的完整 SHA；沒有標記的案例該行含 `缺少關鍵斷言標記`。
- `--report` 的檔案內容與 stdout 相同（容許結尾空白與 CRLF 差異），最後一行為 `REPORT_FOOTER`。
- 紅燈報告的證據區塊欄位依規劃書「檔案格式契約」；`type`、`message` 取自 JUnit 的 `type`、`message` 屬性；`tool.outside_worktree` 為 JSON 布林值。

## T2-3. 已驗證／未驗證
- **已驗證**（受測 SHA `f9a3dd3`，內容與 commit 前相同）：
  - Step 6：p1 worktree 根目錄 `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`：`Ran 86 tests`、`FAILED (failures=86)`；`... FAIL` 86 行、`... ERROR` 0、`... ok` 0；`_FailedTest`／`ImportError` 0 次；訊息「被測腳本不存在：<路徑>」82 筆 `ac_trace.py`、4 筆 `junit_runner.py`；跑完 `git status --porcelain --untracked-files=all` 只有待 commit 的檔案，沒有 `__pycache__`。測試輸出存在 worktree 的 `.scratch/step6-task2.txt`（被排除）。
  - 測試清單：86 個測試方法、86 列、識別逐列對得到實際方法（`ast` 比對）、原始檔都存在、沒有重複、規格 53 個案例全部有至少一列、沒有孤兒 ID。
  - `git diff bdd-acceptance-base-v1..HEAD --stat`：20 個檔案全在 `bdd-acceptance/tools/` 下，不含 `acceptance-spec.md`。
  - 輔助驗證（臨時，已刪除）：用一支「印出 stub、結束碼 0」的暫時腳本複製整個 `tests/` 到 `.scratch/stubcheck/` 執行：86 個測試中 84 個在斷言失敗（FAIL），2 個 ERROR 都是 stub 沒有寫報告檔或 echo 檔造成的預期錯誤（S10_3_report_file_equals_stdout、S03_1_run_dir_created_and_exposed）；沒有 `NameError` 或 helper 內部錯誤。這只能證明 helper 的紅燈前置流程（`--red` 產生報告、`fx.cmd`、squash 等）本身能跑到呼叫 CLI。
- **未驗證**：
  - S05–S10 的斷言邏輯對真正的 `ac_trace.py` 完全未跑過：報告段落順序、`section()` 切段、`evidence_block()` 解析、整合分支追溯（`squash_into_integration` 的實際 git 狀態、`git gc` 後 commit 確實消失的檢查 `cat-file -e`）、`install_tool` 之後的 `--red`、`PYTHONIOENCODING=ascii`，都只經過「第一次 `run_cli` 就失敗」的紅燈。
  - `test_ACT_S08_6_trailer_after_blank_line`：`trailer_gap=True` 時 `Reviewed-SHA` 仍在最後一段、被空行隔開的是 `Refs`／`Phase`，所以 git 實際讀得到的是 `Reviewed-SHA` 而沒有 `Phase`；預期結果同為失敗，但測試描述的情境與 git 的實際解析不完全一致（Task 1 的 helper 即如此，未改）。
  - `ACT_S04_3` 的「規格路徑」沒有斷言（`assert-map-p1.md` 標「缺」；Task 1 測試的缺口）；開始與結束時間只檢查「開始」「結束」字樣，沒有檢查時間值。
  - Windows 未測。

## T2-4. 給 Task 3 以後的注意事項
- `junit_runner.py` 探索 `tests/` 時 classname 為 `<模組>.<類別>`（模組不含目錄），測試清單的識別格式與此一致。
- 閘門通過前不要改測試名稱與測試清單；閘門之後補測試需整合者決定（p1 完成條件）。
- 完整測試 86 個約 20 秒（腳本不存在時每個測試只建 fixture 就失敗）；有實作後每個測試多跑 1–3 次 CLI，預期 1–2 分鐘。
- `PYTHONDONTWRITEBYTECODE=1` 要讓子程序繼承（`helpers.GIT_ENV` 已帶入）；`.scratch/` 內既有的 `__pycache__`（junit 樣本的 venv 與 pytest）不影響乾淨檢查，不要刪。
- `test_ACT_S07_1_*` 與 `S07_5` 會把腳本複製到 fixture repo 或 `ext-tool/`；腳本必須是單一檔案、不得 `import` 同目錄的其他模組。

## T2-5. 試跑觀察
- Task 2 測試執行時間：Step 6 最終一次 `Ran 86 tests in 20.349s`（`time` 顯示約 20.5 秒）。
- 草案指令照抄可用；`git commit -F` 訊息檔放 `git rev-parse --git-dir`（此 worktree 為共用 `.git/worktrees/...` 目錄）內並刪除；無卡點。
- 派工條件「發現既有 `__pycache__` 就停止」寫得過寬（`.scratch/` 內本來就有 venv 的快取），已由整合者澄清為只看 `.scratch/` 以外與 `git status`；記入試跑紀錄請整合者轉記。
- 規劃書沒寫到、我自行補的決定：見 T2-1、T2-2；未更動規格或規劃書。

---

# 閘門第 1 輪修正（`gate-p1-r1.md`，缺口 1–13）

## G1-1. 做了什麼
- 頂端 SHA：`5cdace9bcee0f1f30d7d24b5cbe484867c69030d`（commit `test: ac-trace 閘門第 1 輪修正（S01–S11 斷言補強）`，base 為 `f9a3dd38d8c0a4bfde15357006a5c29b78d403aa`；trailer `Refs`／`Phase`／`Co-Authored-By` 連續，已用 `git interpret-trailers --parse` 確認），已推送，本機與 `origin/feat/bdd-acceptance-p1-ac-trace` 一致。
- 只改測試、helper 與清單：`helpers.py`、`test_run_source.py`、`test_red_binding.py`、`test_run_matching.py`、`test_coverage.py`、`test_junit_runner.py`、`test_formats.py`、新增 `fixtures/sample_suite/sample_fail_only.py`、`sample_error_only.py`、`test-manifest.md`（86 → 89 列）。沒有寫 `ac_trace.py`、`junit_runner.py`；沒有改規格與規劃書。
- 缺口 1–13 的修法見整合者收到的逐項回報；對照表 `assert-map-p1.md` 已更新到新 SHA（檔頭對照的 commit、各子項行號、ACT_S04_3「規格路徑」不再是「缺」、S09 段落順序註明採 ACT_S05_1）。
- helper 只擴充：`squash_into_integration(..., reviewed_gap=False)`；`True` 時 `Reviewed-SHA` 單獨成段、被空行隔在最後一段 `Refs`／`Phase` 之前。

## G1-2. 已驗證／未驗證
- **已驗證**（受測 SHA `5cdace9`）：p1 worktree 根目錄 `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`：`Ran 89 tests`、`FAILED (failures=89)`；`... FAIL` 89、`... ERROR` 0、`... ok` 0、`_FailedTest`／`ImportError` 0；失敗訊息皆為「被測腳本不存在」（83 筆 `ac_trace.py`、6 筆 `junit_runner.py`）。commit 前後各跑一次結果相同；commit 後 `git status --porcelain --untracked-files=all` 為空。這是開發中檢查，不是正式紅燈證據。
- 測試清單 89 列與實際 `test_` 方法集合相同（`ast` 比對）。對照表所有 `行 N` 都落在對應方法內（S11 經 `check_sample` 的一列指向輔助函式，已註明）。
- 臨時驗證（不 commit）：`reviewed_gap=True` 時 `git interpret-trailers --parse` 結果只有 `Refs`、`Phase`、沒有 `Reviewed-SHA`；ISO 時間解析輔助能處理 `Z`、`+0800`、無時區、小數秒；兩個新樣本單獨以 unittest 執行，各自只有 failure、只有 error。
- **未驗證**：所有新斷言對真正的 `ac_trace.py` 都沒跑過（S04_3 的時間／時區假設、`是／否` 判斷方式、S05_6 的未登記判定、S08_6 新情境的實際結果，都要等實作）；S08_6 新測試的前提檢查在腳本缺少時不會執行到（`red_evidence` 先在第一次 `run_cli` 失敗）；S01_2 新測試對真正 `junit_runner.py` 未跑；Windows 未測。

## G1-3. 給下一步的提醒
- S04_3 的 `開始`／`結束` 解析：行中要有 `YYYY-MM-DD[T 空白]hh:mm:ss[.小數][Z|±hh[:]mm]`；沒有時區時視為本機時間。`受測工作目錄之外` 之後的文字要含「是」且不含「否」（標籤若寫成「是否位於受測工作目錄之外」沒問題，因為只看標籤之後）。
- S05_6：`INV_S03_12` 開頭的未登記測試不得標未登記，`INV_S03_1` 的測試標未執行；實作的 ID 邊界比對要擋下前綴配對。
- 規劃書沒寫到、我自行決定的事見回報（交整合者送使用者核准）。

# 閘門第 2 輪修正（`gate-p1-r2.md` 第 2、3 項）

- 新頂端完整 SHA：`0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`（分支 `feat/bdd-acceptance-p1-ac-trace`，已推送，本機與 origin 一致；上一個頂端 `5cdace9bcee0f1f30d7d24b5cbe484867c69030d`）
- 改了什麼（只改 `bdd-acceptance/tools/tests/test_run_source.py` 的 `test_ACT_S04_3_execution_info_in_report`）：
  - 第 3 項（版本）：測試內呼叫 `fx.approval_path = fx.approve("v1", [], version="r-ac7")`（檔名仍為 `approval-v1.md`），從該檔讀出版本欄位並斷言等於 `r-ac7`、檔名等於 `approval-v1.md`；報告斷言為同一行含 `核准紀錄版本` 與 `r-ac7`。
  - 第 2 項（受測工作目錄之外）：對每一行含 `受測工作目錄之外` 的行取標籤後文字，去除空白、`：` `:` `|` `*` 反引號後，要求至少一行且每一行的值精確等於 `是`；失敗訊息印出值清單。
  - 時間格式、容差 2 秒、開始 ≤ 結束、呼叫範圍檢查未動。
- 已驗證：
  - `python3 -m unittest discover -v bdd-acceptance/tools/tests`：commit 前後各跑一次，皆 Ran 89、`... FAIL` 89、`... ERROR` 0、`... ok` 0；失敗訊息皆為「被測腳本不存在」（ac_trace.py 83、junit_runner.py 6）。
  - 臨時驗證值擷取邏輯：`是`、`| ... | **是** |` 通過；`否`、`不是`、`是（否）`、空值、兩行分別為是與否、無此行都不通過。
  - commit 後 `git status --porcelain --untracked-files=all` 為空；`git diff 5cdace9..HEAD --stat` 只有 test_run_source.py（10 增 7 減）；`git interpret-trailers --parse` 讀到 Refs、Phase、Co-Authored-By。
- 未驗證：新斷言未對真正的 ac_trace.py 跑過（腳本尚不存在）；Windows 未測。
- 整合者核對（閘門第 3 輪，見 `gate-p1-r3.md`）：差異只在核定範圍；整合者重跑結果相同，`T` = `0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`，測試名稱與測試清單自此凍結。更正：本節第 2、3 項的編號原本寫反，已依 `gate-p1-r2.md` 更正。

# Task 2 Step 9：當時執行紅燈紀錄

- 紀錄檔：`/Users/eason/playground/workflow-records/bdd-acceptance/ac-trace-red-bootstrap.txt`（只執行一次，不得覆寫）
- `T`：`0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`
- 記錄時間：`2026-12-05T16:54:31Z`（UTC）；開始 `16:54:31Z`、結束 `16:54:51Z`，開始 ≤ 結束
- 執行方式：p1 worktree 根目錄，Step 9 bash 區塊一字不改、同一次 Bash 呼叫；未加 `set -e`
- 執行前檢查：`HEAD` 與 `origin/feat/bdd-acceptance-p1-ac-trace` 皆等於 `T`；`git status --porcelain --untracked-files=all` 為空；紀錄檔原本不存在
- 核對結果：
  - 第一行為 `PYTHONDONTWRITEBYTECODE=1`：符合
  - `HEAD：` 等於 `T`：符合；`git status` 段為空：符合
  - `python3：Python 3.15.2`
  - `Ran 89 tests`、`FAILED (failures=89)`：符合
  - `... FAIL` 89、`... ERROR` 0、`... ok` 0：符合
  - `AssertionError: 被測腳本不存在` 89 筆（`ac_trace.py` 83、`junit_runner.py` 6）；其他 `AssertionError` 0 筆
  - `unittest 結束碼：1`（非 0）
  - 執行後 p1 worktree `git status --porcelain --untracked-files=all` 為空
- 紀錄檔 `git hash-object`：`94b9739c37d0c113c42523ae3293840f94fffdac`
- 未驗證：Windows 未測；新斷言對真正的 `ac_trace.py` 未跑（腳本尚不存在）
- 未在紀錄 worktree commit

# Task 3（Step 1–4）：junit_runner.py

- 新頂端完整 SHA：`2b81d1375608e2c7eeb71db795156530216a04b4`（commit `feat: junit_runner 以標準函式庫輸出 JUnit`，base `0b6ec79`；trailer `Refs`／`Phase`／`Co-Authored-By` 連續，`git interpret-trailers --parse` 三行都讀得到）；已推送，本機與 origin 一致。

## T3-1. 做了什麼
- 只新增 `bdd-acceptance/tools/junit_runner.py`（125 行）；沒有改測試、helper、fixture、清單、規格、規劃書。`git diff 0b6ec79..HEAD --stat` 只有這一個檔。
- 介面：`junit_runner.py --out DIR [--pattern GLOB] START_DIR`，在 DIR 寫 `junit.xml`；以 `TestLoader().discover(start_dir, pattern, top_level_dir=start_dir)` 加自訂 `TestResult`，XML 用 `xml.etree.ElementTree`、`encoding="utf-8"`。

## T3-2. 已做的決定（含規劃書沒寫到的細節）
- 不在腳本內設 `sys.dont_write_bytecode`（依規劃書 v4.3 Global Constraints），由呼叫端帶 `PYTHONDONTWRITEBYTECODE=1`；本次所有執行都帶了。
- `--pattern` 預設 `test*.py`（unittest 預設）；`start_dir` 先 `resolve()`；`--out` 目錄不存在時建立。
- XML 結構：`<testsuites><testsuite name="unittest" tests failures errors skipped time>`，每個 testcase 有 `classname`、`name`、`time`。`classname` = test id 去掉最後一段，`name` = 最後一段（`rsplit(".", 1)`）。
- failure／error：`type` = 例外類別 `__name__`，`message` = 例外訊息第一行（空訊息為空字串），內文為完整 traceback。skipped：`message` = skip 原因。
- 規劃書沒寫到、自行補的：
  - expectedFailure 視為 pass；unexpectedSuccess 記為 failure（type `UnexpectedSuccess`），並計入非 0 結束碼。
  - 實作了 `addSubTest`（出錯時各記一筆）；本專案測試不使用 subTest，這只是防護，未實測。
  - 探索階段匯入失敗的模組會是 `unittest.loader._FailedTest`，記為 error，結束碼 1。
  - stdout 印一行摘要 `Ran N tests: X failure(s), Y error(s), Z skipped`；不印 traceback（都在 XML）。
  - 結束碼：有任一 failure 或 error（或 unexpected success）為 1，否則 0。
  - 用 `ET.indent`（需要 Python 3.9 以上）；本機為 3.15.2。

## T3-3. 已驗證
- 受測 SHA：未提交內容與 `2b81d13` 相同（commit 前已跑）。以下所有 Python 都帶 `PYTHONDONTWRITEBYTECODE=1`（環境變數）。
- Step 1（實作前）：`python3 -m unittest discover -v -s bdd-acceptance/tools/tests -p 'test_junit_runner.py'`：`Ran 6 tests`、`FAILED (failures=6)`；`... FAIL` 6、`... ERROR` 0；`AssertionError: 被測腳本不存在` 6 筆；`git status --porcelain --untracked-files=all` 為空。
- Step 3（實作後）：同一指令 `Ran 6 tests in 0.515s`、`OK`，6 個全部 `... ok`。
- 完整開發中檢查：`python3 -m unittest discover -v bdd-acceptance/tools/tests`：`Ran 89 tests in 20.104s`、`FAILED (failures=83)`；`... ok` 6、`... FAIL` 83、`... ERROR` 0；`AssertionError: 被測腳本不存在` 83 筆（皆 `ac_trace.py`）。這不是正式證據。
- 跑完 `git status --porcelain --untracked-files=all`：只有 `?? bdd-acceptance/tools/junit_runner.py`（commit 前）；commit 與推送後為空。
- 手動抽查：`python3 bdd-acceptance/tools/junit_runner.py --out .scratch/t3-manual --pattern 'sample_*.py' bdd-acceptance/tools/tests/fixtures/sample_suite`：結束碼 1；12 個 testcase（2 failure、2 error、3 skipped）；`sample_mixed.MixedTests` 的 `test_fail` 為 `failure`／`AssertionError`／`demo failure`、`test_error` 為 `error`／`ValueError`／`demo error`、`test_skip` 為 `skipped` message `AC-MISSING: demo token`；通過的測試無子元素；failure 內文是完整 traceback；XML 宣告為 `encoding='utf-8'`。輸出在 `.scratch/t3-manual/`（被排除）。

## T3-4. 未驗證
- Windows 未測（路徑處理用 `pathlib`，編碼用 ET 寫 UTF-8 位元組，但沒有實際在 Windows 執行）。
- S01 只對 fixture（`sample_suite`）驗證；沒有對真實專案的測試目錄、巢狀套件（有 `__init__.py`）或 `ac_trace.py` 的實際呼叫方式驗證。
- `addSubTest`、expectedFailure、unexpectedSuccess、探索時匯入失敗的路徑沒有專屬測試，沒有實際跑過。
- 這份腳本被複製到 fixture repo 或 `ext-tool/` 後的執行（S07_1、S07_5）要等 Task 5 的 `ac_trace.py` 才會跑到；腳本本身沒有 import 同目錄模組，應可複製，但未實測複製後執行。

## T3-5. 給 Task 4 以後的注意事項
- `ac_trace.py --run` 若以 `junit_runner.py` 當預設測試指令，輸出檔固定為 `<DIR>/junit.xml`；其他 JUnit 讀取（S11）仍要處理 jest／PHPUnit／Go 格式差異，與本腳本無關。
- 呼叫端（`--cmd` 的 shell 與其子程序）必須繼承 `PYTHONDONTWRITEBYTECODE=1`，否則探索 `tests/` 會在受測 worktree 產生 `bdd-acceptance/tools/tests/__pycache__/`，使 `git status` 乾淨檢查失敗（本腳本不會自己防止，依 v4.3 Global Constraints）。這取代本檔第 3 節「建議在腳本內設 `sys.dont_write_bytecode`」的較早建議。
- 腳本 stdout 有一行摘要，結束碼 1 代表有 failure／error；`ac_trace.py` 判定結果應以 XML 為準，不要解析 stdout。
- 測試名稱與清單仍凍結（自 `T` 起）；Task 3 沒有更動。

## T3-6. 試跑觀察
- 草案 4.3 之後的指令與 5.1 格式照抄可用；`git commit -F` 訊息檔放 `git rev-parse --git-dir` 內，commit 後刪除；無卡點。
- Step 1 約 0.3 秒、Step 3 的 S01 約 0.5 秒；完整 89 個測試約 20 秒（83 個仍在紅燈，ac_trace.py 實作後預期變長）。
- 規劃書 Task 3 Step 1 寫 `python3 -m unittest -v <檔案路徑>`，實際用 `discover -s … -p …` 才能讓 `helpers` 以同目錄匯入，已依派工指示使用 `discover`（等效）。

# Task 4（Step 1–4）：ac_trace.py 解析與 --coverage-only

- 新頂端完整 SHA：`ac314a51b97a1d26a5b0d8d3f37cc352c36b847b`（commit `feat: ac_trace 解析與 ID 對照檢查`，base `2b81d13`；trailer `Refs`／`Phase`／`Co-Authored-By` 連續，`git interpret-trailers --parse` 三行都讀得到）；已推送，本機與 origin 一致。

## T4-1. 做了什麼
- 只新增 `bdd-acceptance/tools/ac_trace.py`（350 行）；`git diff 2b81d13..HEAD --stat` 只有這一個檔。沒有改測試、helper、fixture、清單、規格、規劃書。
- 依「內部切分」表實作：`parse_spec`、`parse_approval`、`parse_manifest`、`id_in_name`、`coverage_findings`、`render_report`（只有 coverage 模式）、`main`、`Context`、`Finding`（`code, case_id, detail, fatal`）；另有 `Case`、`Spec`、`Approval`、`ManifestRow`、`UsageError`。
- 單一檔案、只用標準函式庫，不 import 同目錄模組；`main` 開頭 `reconfigure(encoding="utf-8")`；沒有設 `sys.dont_write_bytecode`。

## T4-2. 已做的決定（含規劃書沒寫到、自行決定的細節）
- **`--red`、`--run`（含 `--regression`）尚未實作**：回應結束碼 2，stderr 為「錯誤：--red 與 --run 尚未實作（目前只支援 --coverage-only）」。Task 5、6 要把這段換掉。
- 使用錯誤一律以 `UsageError` 丟出、`main` 印 `錯誤：…` 到 stderr 並回傳 2（含 argparse 的缺參數，覆寫 `error()` 避免 argparse 自己印 usage）。`--tests` 目錄不存在也是 2。
- 核准紀錄：以行首 `- <欄位中文名>：<值>` 讀七個欄位（只在「接受的例外」段之外，取第一次出現）；缺少時輸出「核准紀錄缺少欄位：<名稱>」、值空白時輸出「核准紀錄欄位空白：<名稱>」，每個問題一行，全部列出後結束碼 2。例外表只讀 `## 接受的例外` 段內第一欄符合案例 ID 格式的列，例外種類不是 `人工`／`延後驗證` 時為格式錯誤（2）。`Approval` 另有 `approved_on`、`user_quote`、`scope` 三個欄位（規劃書簽名只列四個）。
- 規格：`Case.data_plan` 取開頭的 `fake`／`sandbox`／`real`，不符時保留原字串；缺 ID 前綴行、案例 ID 重複皆為 2。
- 測試清單第一欄只要符合通用案例 ID 格式（`[A-Z0-9]{2,6}_S\d{2}_\d+`，不限規格前綴）就算一列，所以其他前綴的 ID 也會被判為孤兒；不符格式的列（表頭、分隔列）略過。
- 規格雜湊：`git hash-object <規格檔絕對路徑>`，cwd 為規格檔所在目錄（沿用規劃書「`git hash-object <spec>`」）。不比對核准紀錄的 `spec_commit`、`spec_path`（規劃書 Task 4 沒要求）。
- 原始碼核對：原始檔 = git toplevel（以目前工作目錄取得）加測試清單的原始檔欄位；`name`（`::` 之後）以前後不接 `[A-Za-z0-9_]` 的邊界比對，不要求是 `def`。人工案例（自動化手段 `人工`）不要求有測試清單列。
- 報告（coverage）：標題、`結論：通過／不通過`（第一個 `結論：` 行）、一段註明「原始碼層級對照」的說明、`## 對照範圍`（規格路徑、核准紀錄版本、測試清單、規格雜湊）、`## 發現`（每項一行，沒有則「- 無」）、固定結尾句。失敗列格式：`<ID>：缺少測試…`、`<ID>：找不到原始檔 <路徑>…`、`<ID>：找不到測試名稱 <name>（原始檔 <路徑>，測試 <識別>）`、`<ID>：孤兒 ID…`、`規格雜湊不符：核准紀錄 <hash>，目前檔案 <hash>`。
- `--report`：寫與 stdout 相同的內容（UTF-8、LF），自動建立上層目錄；沒給時不寫任何檔案。`--exclude`、`--external-tool`、`--cmd`、`--red-evidence` 已接受（argparse）但 Task 4 不使用。
- 所有 findings 目前 `fatal=True`（coverage 沒有警告層級）。

## T4-3. 已驗證
- 以下 Python 全部帶環境變數 `PYTHONDONTWRITEBYTECODE=1`；開發中檢查，不是正式證據。
- Step 1（實作前）：`python3 -m unittest discover -v -s bdd-acceptance/tools/tests -p 'test_coverage.py'`：`Ran 15 tests`、`FAILED (failures=15)`；`... FAIL` 15、`... ERROR` 0；`AssertionError: 被測腳本不存在` 15 筆。
- Step 3（實作後）：同一指令 `Ran 15 tests in 4.797s`、`OK`，15 個全部 `... ok`。
- 完整開發中檢查：`python3 -m unittest discover -v bdd-acceptance/tools/tests`：`Ran 89 tests in 23.689s`、`FAILED (failures=68)`；`... ok` 21（S01 的 6 個加 S02 的 15 個）、`... FAIL` 68、`... ERROR` 0；`被測腳本不存在` 0 筆。S01、S02 以外沒有任何測試通過，也沒有 ERROR。
- 68 個 FAIL 分類：
  - 66 個：stub 回應「--red 與 --run 尚未實作」造成結束碼 2（50 個斷言 `2 != 0`、16 個斷言 `2 != 1`）；涵蓋 S03、S04（除下列兩個）、S05–S11 的其餘測試。
  - 2 個：`test_ACT_S04_2_commit_created_during_run`（HEAD 前後相同）、`test_ACT_S04_2_file_left_in_worktree`（`False is not true`），原因同樣是 `--run` 根本沒執行測試指令，沒有其他類型的失敗。
- 對真實規格與核准紀錄執行 `--coverage-only --spec bdd-acceptance/tools/acceptance-spec.md --approval $R/acceptance-approval-v1.md --manifest bdd-acceptance/tools/test-manifest.md --tests bdd-acceptance/tools/tests`：結束碼 0、`結論：通過`、案例 53 個、清單 89 列、規格雜湊 `c2811c62924026e09c3cd41985d7fc84a034574c`、發現「無」。
- 跑完後 `git status --porcelain --untracked-files=all` 只有 `?? bdd-acceptance/tools/ac_trace.py`（commit 前）；commit 與推送後為空；`git ls-remote` 的遠端頂端等於本機 HEAD。

## T4-4. 未驗證
- Windows 未測；`--report` 寫入失敗、`--exclude` 等路徑沒有專屬測試。
- 在受測目錄不是 git repo、規格檔在 repo 之外、規格含 `|` 的儲存格等邊界沒有實際跑過。
- `--regression`、`--red`、`--run` 與 S03–S11 的斷言對真正實作均未驗證，需 Task 5 起。
- `--coverage-only` 不使用 `--tests` 目錄內容（只檢查存在）；是否應用它掃描未登記測試，規劃書沒有要求，未實作。

## T4-5. 給 Task 5 以後的注意事項
- `run()` 內的「尚未實作」stub 要由 Task 5 換成 `--red`、Task 6 換成 `--run`；`render_report` 目前遇到非 `coverage` 模式會丟 `UsageError`，要擴充。
- `Context` 有額外欄位 `spec_hash`（已算好的目前規格雜湊）與 `extra`；`Approval` 有 `approved_on`／`user_quote`／`scope`。
- `main()` 的 `UsageError` 路徑只印 stderr，不輸出報告；Task 5 以後若需要在結束碼 2 時仍寫報告要另行處理。
- 腳本必須維持單一檔案（S07_1、S07_5 會複製）。
- 測試清單中人工案例目前沒有（規格 53 個案例全為非人工）；人工案例的略過邏輯未實測。

## T4-6. 試跑觀察
- 草案 5.1 的 commit 與 `git commit -F <git 目錄內訊息檔>` 照抄可用；無卡點。
- 規劃書沒寫到、我自行決定的細節：見 T4-2；未更動規格或規劃書。
- 實作期間 `ac_trace.py` 在磁碟上被外部改動過一次（Read 提示「檔案已變更」，非我手動編輯的內容之外的差異；我未檢視差異）。commit 的內容就是最後測試時的內容（commit 前後沒有再編輯，S02 15 個與完整套件都是在該狀態下跑的）；整合者審查時請以 commit 為準。

## T4-7. 整合者核對（2026-12-06）
- 放行依據：使用者在新 session 回覆「請開始」，授權 Task 4 Step 1–4（本次討論結果）；Task 5 起未放行。
- 整合者重跑：`HEAD` 與 `origin` 皆為 `ac314a51b97a1d26a5b0d8d3f37cc352c36b847b`，執行前工作目錄乾淨；`git diff 2b81d13..HEAD --stat` 只有 `ac_trace.py`（+350），`0b6ec79..HEAD` 只有 `ac_trace.py`、`junit_runner.py`，測試仍凍結；trailer `Refs`／`Phase`／`Co-Authored-By` 三行可解析。
- `PYTHONDONTWRITEBYTECODE=1` 下 S02：Ran 15、OK。對真實規格跑 `--coverage-only`：結束碼 0、`結論：通過`、案例 53、清單 89 列、發現「無」；執行後工作目錄乾淨。`ac_trace.py` 未設定 `sys.dont_write_bytecode`。
- 本次 commit 的內容就是上述測試的對象，所以 T4-6 提到的「檔案曾被外部改動」不影響這些結果。整合者沒有重跑完整 89 個測試；subagent 回報 21 ok／68 FAIL／0 ERROR 屬於開發中檢查。

## T5-1. 做了什麼
- 只修改 `bdd-acceptance/tools/ac_trace.py`（單一檔案、標準函式庫），沒有改測試、helper、fixture、清單、規格、規劃書。
- 新增 `execute`、`read_junit`、`JunitError`、`judge_red`、`execution_findings`、`tool_info`、`red_evidence_block`、`ensure_scratch_excluded`、`make_run_dir`，與資料類別 `TestResult`、`RunResult`；`render_report` 增加 `red`、`regression` 兩種模式；`run()` 改為 `--coverage-only`、`--red`、`--run --regression` 三條路徑。
- Task 4 的「尚未實作」stub 只剩 `--run`（未加 `--regression`）一種，仍以結束碼 2 回應，訊息「--run（未加 --regression）尚未實作」。

## T5-2. 已做的決定（含規劃書沒寫到、自行決定的細節）
- `RunResult` 比規劃書多了兩個欄位：`errors`（JUnit 讀取、重複識別、資料來源宣告格式的問題）與 `head`、`cmd`（報告用）。`integrity` 專放執行前後的 HEAD 與工作目錄問題，非空時報告每項以「非正式證據：」開頭。兩者分開是為了讓「非正式證據」只在完整性出問題時出現。
- 完整性有問題時仍照常執行測試、讀 JUnit，只是結論為不通過並標示非正式證據（規劃書沒寫「是否仍執行」）。
- 測試指令以 `cwd=<git toplevel>`、`shell=True` 執行，stdout 與 stderr 一律擷取、不轉印（避免子程序的輸出混進報告、搶走第一個「結論：」行）；沒有 JUnit 時才把輸出末 10 行附在該項發現後面。
- 測試指令的結束碼只記在報告（「測試指令結束碼」），不單獨判定失敗；結束碼非 0 但 JUnit 全部通過的情況目前不會被擋下。
- `read_junit` 讀 `run_dir` 下所有 `*.xml`（遞迴）；`classname` 缺少時以空字串組成 `::name`；同一個 `testcase` 同時有多個子元素時，`failure`／`error` 優先於 `skipped`；`type`、`message` 缺少時為空字串。測試識別重複不丟 `JunitError`，而是保留第一筆並把次數記在 `TestResult.count`，由 `execute` 轉成「<識別>：重複的測試識別」的發現。
- `data-sources.jsonl` 已在 `execute` 讀入 `RunResult.data_sources`；某行不是 JSON 物件時記入 `errors`（Task 6 若要改成別的處理方式可直接調整）。
- `--red` 指定的案例 ID 不在規格中：結束碼 2（使用錯誤），在執行測試之前就停止。`--red`、`--run` 缺 `--cmd`：結束碼 2。不強制 `--cmd` 含 `{junit_dir}`。
- `--red` 與 `--regression` 也會比對規格雜湊與核准紀錄（不符為失敗發現）。
- 紅燈報告只有結論為通過時才附 `json ac-trace-evidence` 區塊，避免不通過的報告被當成證據。證據區塊 `cases` 只列失敗或錯誤的測試；`head` 取執行前的 HEAD；`spec_path` 是 `--spec` 傳入的字串；`tool.path` 是解析後的絕對路徑。
- 執行型態：`ac_trace.py` 的解析後路徑在受測 git toplevel 之內為「當時執行」，否則「事後回放」；`outside_worktree` 同一判定。工具與 `--external-tool` 的 commit 取 `git -C <檔案所在目錄> rev-parse HEAD`，失敗為 `null`；雜湊用 `git hash-object`。`--external-tool` 檔案不存在為使用錯誤（2）。
- 報告段落：紅燈與回歸模式用 `## 執行資訊`、`## 紅燈結果`（僅紅燈）、`## 執行結果`（僅回歸，只有筆數）、`## 發現`、`## 證據區塊`（僅紅燈且通過）。`## 執行資訊` 每行一項；「受測工作目錄之外」標籤只出現一次、放在行尾，值為「是」或「否」。`## 結論與執行資訊` 等 `--run` 的段落名稱留給 Task 6、7，目前沒有預先套用。
- `--red`、`--run` 的 `--tests`、`--exclude` 仍只檢查或接受，不使用；`--regression` 目前不做逐筆核對（見 T5-5）。
- `.scratch/` 的 ignore 檢查用 `git check-ignore -q .scratch/`；未被 ignore 時寫入 `git rev-parse --git-path info/exclude` 指出的檔案（已存在則不重複加）。執行目錄用 `secrets.token_hex(4)`，以 `mkdir` 不允許已存在的方式建立並確認為空。

## T5-3. 已驗證
- 以下 Python 全部帶環境變數 `PYTHONDONTWRITEBYTECODE=1`；開發中檢查，不是正式證據。
- Step 1（實作前）：S03、S04（`test_run_source.py`）`Ran 14`、`FAILED (failures=14)`；S07（`test_red.py`）`Ran 9`、`FAILED (failures=9)`；S11（`test_formats.py`）`Ran 4`、`FAILED (failures=4)`；三者 ERROR 都是 0；工作目錄乾淨。
- Step 4（實作後）：`test_run_source.py` `Ran 14`、`OK`；`test_red.py` `Ran 9`、`OK`；`test_formats.py` `Ran 4`、`FAILED (failures=4)`（S11，規劃書說明 Task 6 後才確認）。
- 完整套件 `python3 -m unittest discover -v bdd-acceptance/tools/tests`：`Ran 89`、`FAILED (failures=43)`；`... ok` 46、`... FAIL` 43、`... ERROR` 0。Task 4 時為 21 ok／68 FAIL，Task 5 新增 25 個通過：S03、S04、S07 共 23 個，另加 `test_ACT_S08_7_regression_skips_red_evidence` 與 `test_ACT_S10_3_non_utf8_console` 兩個（前者只要求 `--regression` 執行成功，後者只看編碼）；S01、S02 共 21 個仍全部 ok，沒有退步。
- 43 個 FAIL 的分類：
  - 38 個：`--run`（未加 `--regression`）stub 回應結束碼 2（27 個 `2 != 1`、11 個 `2 != 0`）；涵蓋 S05（14）、S06（5）、S08（12，另 1 個見下）、S09（4）、S10（3）的全部。屬 Task 6、7。
  - 5 個：`--regression` 已能執行，但沒有逐案例核對，所以是 `0 != 1`：S11 4 個，加 `test_ACT_S08_7_regression_other_rules_apply` 1 個。屬 Task 6（S11）與 Task 7（S08_7）。
  - 沒有 ERROR，沒有「被測腳本不存在」。
- 另用 `read_junit` 直接讀四份真實樣本（pytest、phpunit、jest、go）：每份都正確辨識出通過、失敗、skip 各 1 筆，測試識別與 `test_formats.py` 的 `SAMPLE_IDS` 一致（含 jest 的 classname 與 name 相同、go 順序與原始碼不同）；暫時檔放在 `.scratch/` 內，已刪除。
- `--coverage-only` 對真實規格（指令見 T4-3 最後一項）：結束碼 0、`結論：通過`。
- 執行完上述全部測試後，`git status --porcelain --untracked-files=all` 只有 `ac_trace.py` 的修改（commit 前）；commit 與推送後為空，`git ls-remote` 頂端等於本機 HEAD `f6f10a84d067306d0bd953b3cbb944efd3f2012b`；`git interpret-trailers --parse` 讀到 `Refs`、`Phase`、`Co-Authored-By` 三行。
- 本次沒有發現 `ac_trace.py` 在磁碟上被外部改動（沒有 Edit 提示變更，commit 前的 `git diff --stat` 與我寫入的內容一致）。

## T5-4. 未驗證
- Windows 未測（`quote_path` 的 Windows 分支、`shell=True` 在 cmd.exe 的行為）。
- 測試指令結束碼非 0 但 JUnit 全部通過、`data-sources.jsonl` 格式錯誤、`--external-tool` 檔案不存在、`--red` 指定規格外 ID 的路徑沒有專屬測試，只憑程式讀過。
- `.scratch/` 已被 `.gitignore` 涵蓋的路徑（`check-ignore` 回 0）沒有專屬測試。
- 同一個 `testcase` 同時帶 `failure` 與 `skipped` 的優先順序未用樣本驗證。
- S11 逐案例結果、S08_7 的 `--regression` 規則都尚未驗證（Task 6、7）。

## T5-5. 給 Task 6 以後的注意事項
- `run()` 內 `--run`（未加 `--regression`）的 stub 要由 Task 6 換掉；`--regression` 目前只輸出「JUnit 共 N 筆」的筆數，Task 6 的 `judge_run` 要加上逐案例核對（S11 需要含案例 ID 的行出現 `通過`／`失敗`／`skip`）。
- 報告用的 `execution_info_lines`、`RunResult.data_sources`、`RunResult.errors` 已備好；`execution_findings(run)` 會把完整性與 JUnit 問題轉成 `Finding`（`informal-evidence`、`junit`），`--run` 可直接重用。
- `render_report` 的 `red`、`regression` 兩個分支可以抽出共用部分給 `--run`；`--run` 的段落名稱（`## 結論與執行資訊` 等）依 Global Constraints 另行建立。
- S04_3 的測試要求「受測工作目錄之外」標籤的每一行都精確為「是」，擴充執行資訊時不要在其他行再出現這個標籤。
- 執行中子程序輸出被擷取、不轉印；若 Task 6 要在失敗時顯示輸出，記得縮排，不要讓行首出現「結論：」。
- 規格雜湊比對目前在 `run()` 內為 `--red`、`--regression` 各自加一次（同一段程式），Task 6 擴充 `--run` 時請沿用。

## T5-6. 試跑觀察
- 草案 5.1 的 commit 與 `git commit -F <git 目錄內訊息檔>` 照抄可用；無卡點。
- 規劃書沒寫到、我自行決定的細節：見 T5-2；未更動規格或規劃書。
- worktree 環境準備：沿用 Task 4 的 worktree，不需要額外準備；一次完整套件約 45 秒。

## T5-7. 整合者核對（2026-12-06）
- 放行依據：使用者在新 session 回覆「請開始」，授權 Task 5 Step 1–5（本次討論結果）；Task 6 起未放行。
- 整合者重跑：`HEAD` 與 `origin` 皆為 `f6f10a84d067306d0bd953b3cbb944efd3f2012b`，工作目錄乾淨；`git diff ac314a5..HEAD --stat` 只有 `ac_trace.py`（+348／−25），`0b6ec79..HEAD` 只有 `ac_trace.py`、`junit_runner.py`，測試仍凍結；trailer `Refs`／`Phase`／`Co-Authored-By` 三行可解析；`ac_trace.py` 未設定 `sys.dont_write_bytecode`。
- `PYTHONDONTWRITEBYTECODE=1` 下：S03／S04（`test_run_source.py`）Ran 14 OK、S07（`test_red.py`）Ran 9 OK、S02 Ran 15 OK、S01 Ran 6 OK。對真實規格跑 `--coverage-only`：結束碼 0、`結論：通過`；執行後工作目錄乾淨。
- 整合者沒有重跑完整 89 個測試；subagent 回報 46 ok／43 FAIL／0 ERROR 屬於開發中檢查。
- 給 Task 6 的必做提醒：T5-2 提到「測試指令結束碼非 0 但 JUnit 全過」目前不擋。這在 `--red` 符合 ACT_S07_1（結束碼不影響），但 `--run` 必須依 ACT_S05_7 與設計 6.5（第 233–234 行，例外也不豁免）判定失敗。

## T6-1. 做了什麼
- 只修改 `bdd-acceptance/tools/ac_trace.py`（+314／−28），沒有改測試、helper、fixture、清單、規格、規劃書、`junit_runner.py`。
- 新增 `load_red_evidence`、`case_views`（逐案例整理本次結果，判定與報告共用）、`judge_run(ctx, run, views=None)`、`render_run_report`、`_evidence_row`，與資料類別 `TestView`、`CaseView`。
- `render_report` 新增 `run` 模式；`regression` 改為與 `run` 共用同一個版面（標題為 `# 回歸執行（未核對紅燈證據）`，證據表紅燈欄寫「未核對（回歸執行）」）。原本 Task 5 的 `## 執行資訊`／`## 執行結果` 段落已移除（沒有測試依賴它們）。`--red` 報告版面不變。
- `run()`：`--run` 未加 `--regression` 的 stub 已換掉。

## T6-2. 已做的決定（含規劃書沒寫到、自行決定的細節）
- **測試指令結束碼非 0（T5-7 必做）**：`judge_run` 在 `run.exit_code != 0` 時加一筆失敗發現，`--run` 與 `--run --regression` 都適用，核准例外也不豁免。`--red` 沒有呼叫 `judge_run`，結束碼仍不影響判定（ACT_S07_1）。
- 案例判定：任一測試 failure／error → 失敗；否則任一 skip 或未執行 → 未通過；清單中全部通過才通過。無測試列 = 缺少測試。
- **人工案例**（規劃書沒寫）：自動化手段為「人工」且不在核准例外時，當作缺少測試並失敗，訊息加註「人工案例須列入核准例外」。真實規格沒有人工案例，此路徑無測試。
- **核准例外**：例外案例的缺少測試、未執行、skip 不算失敗；實際失敗仍失敗（訊息註明例外不豁免）；資料來源規則仍適用於實際執行的測試。例外案例一律列在 `## 核准例外`，附「本次結果」；核准紀錄列了規格沒有的案例 ID 時，該行標「規格沒有這個案例」，不判定失敗（規劃書沒寫）。
- **未登記**：JUnit 結果中，測試識別不在清單，且測試 `name` 部分（`id_in_name`）命中任一規格案例 ID。比對只看 `::` 之後的 name，不看 classname。
- **孤兒 ID**：清單中案例 ID 不在規格，同一（案例, 測試）只報一次。
- **skip 原因**：訊息去掉前後空白後，若是空字串或只有 `AC-MISSING:` 沒有內容，標「原因未說明」；有 `AC-MISSING: 內容` 則整段訊息顯示；訊息非空但沒有 `AC-MISSING:` 前綴時，顯示該訊息、不標「原因未說明」（規劃書沒寫，因為它確實有寫原因）。
- **資料來源**：用測試識別（`test` 欄位）對應宣告；`case` 欄位不使用。只檢查本次有結果且不是 skip 的測試。規格資料計畫為 fake／sandbox／real 以外的值時不檢查。無宣告：sandbox／real 計畫為失敗（`來源未確認`），fake 計畫只在證據表標「來源未確認」，不失敗。宣告模式與計畫不相等為失敗（`資料模式不符`；規劃書表示不符即失敗，所以 sandbox 計畫宣告 real 也算不符）。
- 證據表分區：通過且本次實際宣告含 sandbox／real 者放「以 sandbox／real 通過」，其餘通過者放「以 fake 通過」（含 fake 計畫未宣告），未通過與核准例外放第三區 `### 未通過或核准例外（不計入通過）`。三區標題以 `###` 開頭。
- 證據表每案例一列（案例 ID、狀態、預期、`<原始檔>:<AC-ASSERT 行號> <該行內容>` 或 `缺少關鍵斷言標記`、紅燈證據欄、規格資料計畫、實際資料模式），之後每個測試一個縮排子行（測試識別、`原始檔:定義行號`、結果、資料模式；找不到定義行時行號顯示「？」）。測試層級標記因此各自在含測試識別的獨立行，不與其他測試混在同一行（S05_3、S05_4 的反向斷言需要）。AC-ASSERT 取案例的測試原始檔中第一個符合 `AC-ASSERT:\s*<ID>(?![0-9])` 的行，顯示整行去前後空白。
- 紅燈證據欄：`--run` 非回歸時，取第一份在 `cases[<ID>]` 有非空陣列的紅燈報告，列出報告路徑（與 `--red-evidence` 傳入字串相同）、紅燈 commit（取證據區塊的 `head`）與規格雜湊，另有子行列失敗訊息摘要；找不到寫「紅燈證據：無」；核准例外寫「核准例外，免填」；行為狀態不是「新增」寫「既有案例，免填」。失敗與 skip 訊息在報告中截成單行、最多 160 字（紅燈報告證據區塊仍存完整訊息）。
- `## 未通過案例`：列出所有致命發現（每個失敗／skip／未執行的測試各一行並含案例 ID，加上未登記、孤兒、資料來源、規格雜湊、非正式證據、JUnit 問題、結束碼），沒有時寫「- 無」。
- `## 結論與執行資訊` 內含結論行、必驗案例統計與 Task 5 的 `execution_info_lines`（「受測工作目錄之外」標籤仍只出現一次）。
- **`--red-evidence` 的處理（偏離規劃書字面）**：規劃書寫「`--run` 必填」，但 ACT_S08_2_no_red_report 要求不給 `--red-evidence` 時結束碼 1、有報告，所以**不丟使用錯誤（2）**。目前行為：`--run` 非回歸時，檔案不存在是使用錯誤（2，`load_red_evidence` 內的 `read_text`）；檔案沒有唯一的證據區塊或格式不對，記為致命發現（`red-evidence-invalid`，訊息含路徑）。
- **暫行規則（Task 7 要取代）**：`--run` 非回歸、完全沒傳 `--red-evidence` 時，每個「行為狀態為新增且不在核准例外」的案例各加一筆致命發現「缺少紅燈證據（沒有提供 --red-evidence）」（含案例 ID 與 `紅燈證據`）。目的是在逐案例綁定完成前，不讓「完全沒有紅燈報告」的驗收通過。有傳 `--red-evidence` 時，目前**完全不核對**證據內容（規格雜湊、案例是否涵蓋、commit 關係都沒檢查），這是 Task 7 的範圍。
- 暫時缺口已在規劃書範圍內：`--run` 沒有逐案例核對紅燈證據，所以目前**不能**當成完整驗收使用。

## T6-3. 已驗證
- 以下 Python 全部帶 `PYTHONDONTWRITEBYTECODE=1`；開發中檢查，不是正式證據。
- Step 1（實作前）：`test_run_matching.py` Ran 19、FAILED (failures=19)；`test_exceptions.py` Ran 4、failures=4；`test_report.py` Ran 4、failures=3（`test_ACT_S10_3_non_utf8_console` 已會過）；`test_formats.py` Ran 4、failures=4；ERROR 皆為 0。
- Step 4（實作後）：`test_run_matching.py` Ran 19 OK；`test_report.py` Ran 4 OK；`test_formats.py` Ran 4 OK；`test_exceptions.py` Ran 4、failures=1（`test_ACT_S09_3_exception_revoked_in_new_version`，需要紅燈綁定，Task 7）。
- 完整套件 `python3 -m unittest discover -v bdd-acceptance/tools/tests`：Ran 89，FAILED (failures=11)；`... ok` 78、`... FAIL` 11、`... ERROR` 0。Task 5 結束時 46 ok／43 FAIL，本 Task 新增 32 個通過。S01、S02、S03、S04、S07 全部 ok，沒有退步。
- 11 個 FAIL 全部屬 Task 7（紅燈證據綁定）：`test_ACT_S09_3_exception_revoked_in_new_version`（回 0，撤銷例外後該案例沒有紅燈證據卻通過）；S08：`_1_stage_ancestor_with_test_diff`（報告沒有 `git diff --stat`）、`_2_red_spec_hash_differs`、`_3_test_added_after_red`、`_5_integration_test_file_changed`、`_6_no_trailer`、`_6_phase_mismatch`、`_6_phase_missing`、`_6_reviewed_sha_after_blank_line`、`_6_reviewed_sha_object_missing`、`_6_trailer_after_blank_line`（皆為預期失敗卻回 0）。沒有其他原因的失敗。S08_2_no_red_report 與 S08_7 兩個測試已通過。
- 測試指令結束碼非 0 的覆蓋：`test_ACT_S05_7_command_exit_code_nonzero` 覆蓋「全部通過、無例外、結束碼 1」。**核准例外加結束碼非 0** 沒有專屬測試，我用 `.scratch/` 的一次性腳本（已刪除）以 `test_exceptions.ready` 建 fixture、`run_full(..., exit_code=1)` 驗證：回傳 1、`結論：不通過`。這是未納入測試套件的臨時驗證。
- 對真實規格跑 `--coverage-only`（指令見 T4-3）：結束碼 0。
- commit 前後 `git status --porcelain --untracked-files=all` 只有 `ac_trace.py`，沒有 `__pycache__`；commit 後為空；`git ls-remote` 頂端 = 本機 HEAD `d418e2a0dc6deb47e6aedf0b5f895b194e78e45d`；`git interpret-trailers --parse` 讀到 `Refs`、`Phase`、`Co-Authored-By` 三行。

## T6-4. 未驗證
- Windows 未測。
- 核准例外加測試指令結束碼非 0 沒有納入測試套件（僅一次性驗證，見 T6-3）；建議整合者決定是否補測試（需解除測試凍結）。
- 人工案例未列例外、核准紀錄列了規格沒有的案例 ID、skip 訊息非空但沒有 `AC-MISSING:` 前綴、資料來源 `case` 欄位與清單不一致、紅燈報告格式錯誤的發現訊息，皆無專屬測試。
- 紅燈證據欄只是顯示，內容正確性未核對（Task 7）。
- 真實規格的完整 `--run`（53 案例）沒有跑，只跑了 `--coverage-only`。

## T6-5. 給 Task 7 的注意事項
- `bind_red_evidence(ctx, evidence)` 的輸入可直接用 `run()` 內已讀好的 `evidence`（`[(傳入路徑字串, dict)]`）；`load_red_evidence` 已存在，會在檔案不存在時丟 `UsageError`、區塊格式不對時丟 `ValueError`，Task 7 可擴充。
- 要取代 `run()` 裡標「暫行」的那段（`red-evidence-missing`）。
- 報告要顯示 `git diff --stat`：`render_run_report` 目前沒有地方放，請在 `## 逐案例證據表` 之前或之內新增（S08_1 要求報告含 `<測試檔路徑> |` 與 `1 file changed`），可透過 `extra` 傳入。
- 「紅燈證據」關鍵字需出現在含案例 ID 的行；致命發現會自動列在 `## 未通過案例`。`--regression` 路徑不呼叫綁定。
- 紅燈報告若缺案例，`_evidence_row` 顯示「紅燈證據：無」；綁定改成逐測試核對後，請一併調整這欄的語意。

## T6-6. 試跑觀察
- 草案 5.1 的 commit 與 `git commit -F <git 目錄內訊息檔>` 照抄可用，無卡點。
- 規劃書與測試不一致一處：規劃書的 CLI 說明寫 `--red-evidence` 在 `--run` 必填，ACT_S08_2_no_red_report 卻要求缺少時回報失敗（1）而不是使用錯誤（2）。我依測試處理（見 T6-2），請整合者確認，必要時修訂規劃書文字。
- worktree 沿用，無環境準備；完整套件約 52 秒。

## T6-7. 整合者核對（2026-12-06）
- 放行依據：使用者在新 session 回覆「請開始」，授權 Task 6 Step 1–5（本次討論結果）；Task 7 起未放行。
- 整合者重跑：`HEAD` 與 `origin` 皆為 `d418e2a0dc6deb47e6aedf0b5f895b194e78e45d`，工作目錄乾淨；`git diff f6f10a8..HEAD --stat` 只有 `ac_trace.py`（+314／−28），`0b6ec79..HEAD` 只有 `ac_trace.py`、`junit_runner.py`，測試仍凍結；trailer `Refs`／`Phase`／`Co-Authored-By` 三行可解析；兩支腳本都沒有設定 `sys.dont_write_bytecode`。
- `PYTHONDONTWRITEBYTECODE=1` 下：`test_run_matching` Ran 19 OK、`test_report` Ran 4 OK、`test_formats` Ran 4 OK、`test_exceptions` Ran 4 failures=1（`ACT_S09_3`，依規劃書屬 Task 7）。完整套件 Ran 89、failures=11、0 ERROR；11 個 FAIL 為 `ACT_S09_3` 與 S08 的 10 個，與 subagent 回報一致，全屬 Task 7。對真實規格跑 `--coverage-only`：結束碼 0；執行後工作目錄乾淨。
- 規劃書與規格不一致：規劃書「CLI」段（plan.md 第 151 行）寫 `--red-evidence` 為 `--run` 必填，但規格 ACT_S08_2 與 `test_ACT_S08_2_no_red_report` 要求沒給時結束碼 1、產出報告。整合者採規格與測試（較具體且有測試），規劃書第 151 行列為待修訂文字，下次規劃書修訂時處理。
- 給 Task 7 的提醒：T6-2 的暫行規則（沒傳 `--red-evidence` 時每個非例外「新增」案例各記一筆致命發現；有傳時內容完全不核對）必須由 `bind_red_evidence` 取代，不得兩套並存。
- 待使用者決定：「核准例外 + 測試指令結束碼非 0」沒有專屬測試（subagent 以一次性腳本驗過回 1），補測試需要解除測試凍結。

## T7-1. 做了什麼
- 只修改 `bdd-acceptance/tools/ac_trace.py`（+152／−11），沒有改測試、helper、fixture、清單、規格、規劃書、`junit_runner.py`。
- 新增 `bind_red_evidence(ctx, evidence)`（回傳 `(發現清單, 綁定說明行)`）與輔助 `_git`、`_single`、`_covers`、`SHA_RE`、`TRAILER_LOG_FORMAT`。`load_red_evidence` 沿用 Task 6 版本，未更動。
- `run()`：`--run`（非回歸）讀完紅燈報告後呼叫 `bind_red_evidence`，說明行放進 `extra["bind_notes"]`，由 `render_run_report` 在 `## 逐案例證據表` 內以 `### 紅燈證據綁定` 呈現（位於 fake／sandbox／real 分區之前）。`--regression` 不呼叫綁定。
- **Task 6 暫行規則已移除**：`run()` 中原「沒傳 `--red-evidence` 時每個非例外新增案例各記一筆致命發現」的區塊（`red-evidence-missing` 暫行段）已刪除；現在沒傳 `--red-evidence` 時由 `bind_red_evidence` 對每個需要證據的測試記「找不到紅燈紀錄（紅燈證據缺漏：沒有提供 --red-evidence）」。兩套並存的情況不存在。

## T7-2. 已做的決定（含規劃書沒寫到、自行決定的細節）
- 需要證據的測試 = 行為狀態「新增」且不在核准例外的案例，在測試清單中的每個不重複測試識別。比對以「報告 `cases[案例 ID]` 內有 `test` 等於該識別」判定。
- 發現訊息分三類（都含案例 ID 與「紅燈證據」或「找不到紅燈紀錄」）：沒有任何紅燈報告含此測試（`找不到紅燈紀錄`）；有報告含此測試但規格雜湊都與核准紀錄不符（`找不到有效的紅燈紀錄`，列出雜湊）；證據區塊 `head` 不是 40／64 碼十六進位（`red-evidence-invalid`）。同一測試被多份報告涵蓋時取第一份規格雜湊相符者。
- 以紅燈 commit `R`（證據 `head`）分組核對，一組內所有案例共用結果；失敗時**每個案例各一筆**發現，行內含案例 ID、「紅燈證據」與原因。
- `R` 是 `HEAD` 祖先：列 `git diff --stat R HEAD -- <這組測試的原始檔>`，放進綁定說明（沒有差異寫「無差異」），不判定失敗。
- `R` 不是祖先（或 `R` 在本機找不到）：掃 `git log --format=<規劃書格式> HEAD`。只有「有 Reviewed-SHA trailer 值」的 commit 才視為候選的 squash commit；沒有 Reviewed-SHA 的 commit 靜默略過。每個候選依序檢查：`Phase` 剛好一個非空值（否則記原因）；`Reviewed-SHA` 剛好一個且為有效 SHA；`Reviewed-SHA` 的 commit 存在（`cat-file -e <SHA>^{commit}`，否則記「<完整 SHA> 找不到（該 commit 已不存在）」）；`R` 存在；`R` 是它的祖先（不是就略過該候選，不記原因）；`R` 自己有唯一 `Phase` 且等於 squash commit 的 `Phase`。第一個全部成立的候選即採用，再 `git diff --quiet <Reviewed-SHA> HEAD -- <原始檔>`：相同則在說明列出 squash commit、`Phase`、`Reviewed-SHA`；不同則失敗並以 `git diff --name-only` 列出差異檔（行內含「差異」）。沒有候選成立則失敗，原因彙總成一行。採用第一個成立的候選後不再往後找（即使該候選的差異檢查失敗）。
- git 呼叫一律走新的 `_git`（回傳結束碼、stdout、stderr，`OSError` 轉成結束碼 127），並加全域 `--literal-pathspecs`；SHA 傳給 git 前先以正則驗證，避免 trailer 值被當成 git 選項。stderr 不會出現 Traceback。
- 證據表的「紅燈證據」欄改為只採用規格雜湊相符、且涵蓋該案例**每個**測試的第一份紅燈報告，否則寫「紅燈證據：無（沒有規格雜湊相符、且涵蓋此案例每個測試的紅燈報告）」（T6-5 要求一併調整語意）。
- 沒給 `--red-evidence` 仍是結束碼 1 並產出報告（規格 ACT_S08_2；規劃書第 151 行「必填」文字待修訂，未動規劃書）。`--red-evidence` 檔案不存在仍是使用錯誤（2）；區塊格式錯誤仍是 `red-evidence-invalid` 致命發現。
- 檔頭 docstring 的「尚未實作」說明已更新。

## T7-3. 已驗證
- 以下 Python 全部帶 `PYTHONDONTWRITEBYTECODE=1`；開發中檢查，不是正式證據。
- Step 1（實作前）：`test_red_binding.py` Ran 14、`FAILED (failures=10)`；`test_exceptions.py` Ran 4、`FAILED (failures=1)`；與預期（S08 10 個、S09_3 1 個）相同；工作目錄乾淨。
- 實作後：`test_red_binding.py` Ran 14 OK；`test_exceptions.py` Ran 4 OK；`test_report.py` Ran 4 OK。
- 完整套件 `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`：`Ran 89 tests`、`OK`；`... ok` 89 行、FAIL／ERROR 0。
- 對真實規格 `--coverage-only`（指令見 T4-3）：結束碼 0。
- commit 前 `git status --porcelain --untracked-files=all` 只有 `ac_trace.py`；commit 與推送後為空；`git ls-remote` 頂端 = 本機 HEAD `838d74622974815e942fd71ddd246269412bcfe0`；`git interpret-trailers --parse` 讀到 `Refs`、`Phase`、`Co-Authored-By` 三行；`git diff d418e2a..HEAD --stat` 只有 `ac_trace.py`（152 insertions、11 deletions）。

## T7-4. 未驗證
- Windows 未測（`--literal-pathspecs`、路徑分隔符、`%x1e` 格式化在 Windows git 的行為）。
- 沒有專屬測試的路徑：證據區塊 `head` 格式不正確、`R` 自己沒有 `Phase`、`git log`／`merge-base` 本身失敗、多份紅燈報告分屬不同 `R`、同一 squash 歷史有多個候選 commit、`R` 在本機不存在但 `Reviewed-SHA` 存在。僅憑程式閱讀。
- 真實規格的完整 `--run`（53 案例，含真實紅燈報告綁定）沒有跑，留給 Task 8。
- 綁定的核對只針對「新增且非例外」案例；「既有」案例即使有證據也不核對。

## T7-5. 給 Task 8 的注意事項
- 事後回放的紅燈報告（`run_type` 為事後回放）與當時執行報告都走同一個綁定；綁定只看 `head`、`spec_hash`、`cases`，不看 `run_type`。
- 回放時 `head` 是回放當下的 HEAD；若回放在紅燈 commit `T` 上執行，之後 p1 分支頂端的 `T` 是祖先，會走「祖先」路徑並列 `git diff --stat T HEAD -- <測試檔>`（測試凍結後預期無差異）。
- `--run` 的完整驗收必須先讓 `git status --porcelain --untracked-files=all` 為空；Task 8 不得在工作目錄留下 `__pycache__`（所有 Python 都要帶 `PYTHONDONTWRITEBYTECODE=1`）。
- 綁定說明（`### 紅燈證據綁定`）是 `## 逐案例證據表` 的子段，審查時請核對其中的 `git diff --stat` 是否空白或只含預期檔案。

## T7-6. 試跑觀察
- 草案 5.1 的 commit 與 `git commit -F <git 目錄內訊息檔>` 照抄可用；無卡點。
- 工具提醒：Bash 工具的 shell 是 zsh，`PIPESTATUS` 要寫 `pipestatus`；一次 `$?` 沒取到，已改為獨立重跑取得結束碼 0。
- 規劃書與測試不一致仍是第 151 行「必填」（見 T6-6、T6-7），未處理。
- worktree 沿用，無環境準備；完整套件約 54 秒。


## T7-0. Task 6 審查結果（使用者，2026-12-06）
- 審查結論：通過（僅適用 Task 6，不代表 p1 驗收完成）。基準 SHA `99fec75a4778960cb783265ef6704702a56b56a7`，受審 SHA `d418e2a0dc6deb47e6aedf0b5f895b194e78e45d`。
- 審查者隔離副本重跑 89 測：78 通過、11 失敗（S08 10 個與 ACT_S09_3，屬 Task 7）、0 錯誤；補驗「核准例外＋指令結束碼 1」完整與回歸執行都回 1、不通過；真實規格 `--coverage-only` 回 0。
- 同意缺少 `--red-evidence` 時回 1 並產出報告；規劃書第 151 行仍須修正文義。
- 放行 Task 7 Step 1–4：以正式綁定取代暫行規則，逐測試核對證據、規格雜湊與 commit 關係，全部測試通過後送審，停在 Task 8 前。維持測試凍結，本輪不新增永久測試。
- 仍未驗證：Windows、T6-4 其餘未覆蓋情況、真實規格完整 `--run`。

## T7-7. 整合者核對（2026-12-06）
- 整合者重跑：`HEAD` 與 `origin` 皆為 `838d74622974815e942fd71ddd246269412bcfe0`，工作目錄乾淨；`git diff d418e2a..HEAD --stat` 只有 `ac_trace.py`（+152／−11）；`0b6ec79..HEAD` 對測試目錄、清單、規格無差異，測試仍凍結；trailer `Refs`／`Phase`／`Co-Authored-By` 三行可解析；腳本沒有設定 `sys.dont_write_bytecode`。
- `PYTHONDONTWRITEBYTECODE=1` 下完整套件 Ran 89、OK（0 FAIL、0 ERROR）；真實規格 `--coverage-only` 結束碼 0；執行後工作目錄乾淨。這些仍是開發中檢查，正式證據待 Task 8。
- 暫行規則已移除：`run()` 改呼叫 `bind_red_evidence`（第 1068 行）；剩下的 `red-evidence-missing` 發現位於 `bind_red_evidence` 內（第 558、562 行），屬正式判定，不是 Task 6 的暫行區塊。
- 整合者閱讀程式時注意到、未有測試覆蓋的行為：同一測試有多份規格雜湊相符的紅燈報告時，只取第一份（`valid[0]`）的 `head`；紅燈 commit 在本機不存在時不直接判定失敗，而是繼續嘗試 trailer 追溯（追溯要求它是 `Reviewed-SHA` 的祖先，所以實際上仍會失敗）。送審時請一併檢視。

## T7-R1-1. 修正方式與位置（只改 `bdd-acceptance/tools/ac_trace.py`）
- 問題 1（逐份核對）：`bind_red_evidence` 不再固定採用 `valid[0]`。每個測試取所有「規格雜湊相符且 head 為有效 SHA」的報告，對每個不同的紅燈 commit 呼叫新的 `_trace_red`（含祖先／squash 追溯與差異檢查，每個 commit 只算一次），採用符合完整綁定條件者；多份都成立時取 `(head, 傳入路徑)` 排序最前者，所以結果與 `--red-evidence` 順序無關。head 無效的報告在還有可用報告時略過，全部無效才記 `red-evidence-invalid`。
- 問題 2（證據表）：`bind_red_evidence` 回傳第三項 `adopted = {(案例 ID, 測試識別): (傳入路徑, 證據區塊)}`；`run()` 放進 `extra["adopted"]`，`_evidence_row` 改以逐測試採用的報告呈現：同一行 `紅燈證據：<路徑>｜紅燈 commit <完整 SHA>`（多份報告以「、」串接各自的路徑與 SHA），後接 `規格雜湊`；`紅燈失敗訊息` 逐測試取各自報告。任一測試沒有採用的報告則寫 `紅燈證據：無（此案例有測試沒有通過綁定的紅燈報告）`。
- 問題 3（git 錯誤）：新增 `_commit_exists`（改用 `git rev-parse --verify --quiet <SHA>^{commit}`：1 = 不存在，其他非 0 = 操作失敗；原 `cat-file -e` 找不到時也回 128，無法區分）。`_trace_red` 中 `merge-base --is-ancestor` 僅結束碼 1 視為「不是祖先」，其他非 0、`rev-parse`、`log`、`log -1`、`diff --stat`、`diff --quiet` 失敗都記入 `errors`；有 `errors` 的紅燈 commit 一律不採用，並對每個相關案例產生致命發現（code `red-evidence-git-error`），即使同一測試另有其他報告成功採用也照報，不被後續追溯掩蓋。

## T7-R1-2. 補驗結果（開發中檢查，非正式證據；全部在 `/Users/eason/playground/workflow-bdd-p1/.scratch/task7-fix/`）
- 重現程式 `probe.py`（由審查者的 probe 改寫，參數 `before`／`after`）；輸出 `before-probe.txt`、`after-probe.txt`、`before-console.txt`、`after-console.txt`，報告 `before-p1-*.txt`、`after-p1-*.txt`、`before-p2-split.txt`、`after-p2-split.txt`。
- 問題 1：修正前 bad-first 結束碼 1、good-first 結束碼 0；修正後兩種順序都是結束碼 0、通過，證據表採用同一份報告（`red-2.md`）。
- 問題 2：修正前兩份報告各涵蓋一個測試，結束碼 0 但證據表寫「紅燈證據：無」；修正後同一行列出兩份報告路徑與各自紅燈 commit 完整 SHA，綁定說明列出兩個 commit。
- 問題 3：修正前注入 `merge-base`（結束碼 128）得 0 筆發現且輸出成功追溯說明；修正後 `merge-base`、`log`、`diff --quiet`、Reviewed-SHA 的 `rev-parse` 各注入 128 都得 1 筆致命發現（`red-evidence-git-error`）、說明為空。無注入基準仍 0 筆發現。
- 完整套件 `full-suite.txt`：Ran 89、OK、`... ok` 89 行、FAIL／ERROR 0；真實規格 `--coverage-only` 結束碼 0、結論通過（`coverage-only.txt`）；`test_red_binding.py` 14、`test_exceptions.py` 4、`test_report.py` 4 單檔皆 OK。

## T7-R1-3. 自行決定的細節
- 同一紅燈 commit 的 `sources` 取所有以該 commit 為候選的測試原始檔聯集，一次核對；某原始檔有差異時，使用該 commit 的所有測試都不採用（與原本分組行為一致）。
- 多份成立時以 `(head, 路徑字串)` 排序取最前者，讓報告內容也不受順序影響。
- 證據表不再沿用「單份報告須涵蓋整個案例」；失敗訊息改為每個測試各取採用報告中對應 `test` 的項目。
- git 操作失敗的發現訊息為「紅燈 commit <SHA> 的核對遇到 git 操作失敗，不能判定：…」，含案例 ID 與 `紅燈證據`。
- `_git` 的錯誤文字增加結束碼。

## T7-R1-4. 未驗證項目
- 以上 git 注入與雙報告情境只在 `.scratch/task7-fix/probe.py` 驗證，沒有永久測試（測試維持凍結）。
- Windows 未測；真實規格完整 `--run`（53 案例）未跑，留給 Task 8。
- `rev-parse --verify --quiet` 在極舊 git 版本的行為未查。

## T7-R1-5. 試跑觀察
- 草案 4.4 修正流程與 `git commit -F <git 目錄內訊息檔>` 照抄可用；無卡點。
- 審查者的 probe 以 `Finding.kind` 取欄位名，實際欄位是 `code`；`red` 變數在 probe 中是報告路徑而非 SHA，改寫時需注意。

## T7-R0. Task 7 第 1 輪審查結果（使用者，2026-12-06）
- 審查結論：需修正；Task 8 暫停。基準 SHA `99fec75a4778960cb783265ef6704702a56b56a7`，受審 SHA `838d74622974815e942fd71ddd246269412bcfe0`。
- [P2] 第一份報告無法追溯時忽略後續有效證據（固定採用 `valid[0]`，結果依 `--red-evidence` 順序而不同）。
- [P2] 證據表要求單份報告涵蓋整個案例，與逐測試綁定不一致（驗收通過但證據表寫「紅燈證據：無」）。
- [P2] git 操作失敗暫存在 `reasons`，被後續成功追溯掩蓋（注入 `merge-base` 結束碼 128 得 0 筆 Finding）。
- 接受：說明置於 `### 紅燈證據綁定`、略過沒有 `Reviewed-SHA` 的 commit、採用第一個符合追溯條件的 squash commit 後做差異檢查。
- 放行範圍：只修正上述三項、以 `.scratch` 補驗並重跑 89 測後送審；永久測試維持凍結，Task 8 暫停。審查者補驗檔在 `/Users/eason/playground/workflow/.scratch/task7-review/`。
- 使用者另決定：規格格式是否對齊參考 SDLC 附錄 A，等整個 p1 完成後再討論。

## T7-R1-6. 整合者核對（2026-12-06）
- 整合者重跑：`HEAD` 與 `origin` 皆為 `3fe8eb8a65caf8e932fcf3eb516b17e13e41de07`，工作目錄乾淨；`git diff 838d746..HEAD --stat` 只有 `ac_trace.py`（+156／−98）；`0b6ec79..HEAD` 對測試目錄、清單、規格無差異；trailer 三行可解析。
- `PYTHONDONTWRITEBYTECODE=1` 下完整套件 Ran 89、OK；真實規格 `--coverage-only` 結束碼 0；執行後工作目錄乾淨。
- 以 subagent 的 `probe.py` 複製到 `/Users/eason/playground/workflow-bdd-p1/.scratch/task7-fix-integrator/` 重跑（輸出 `check-*.txt`）：
  - 問題 1：壞報告在前、好報告在前都是結束碼 0、`結論：通過`，兩者證據表都採用 `red-2.md` 與同一個紅燈 commit；兩份報告除了指令中的 scenario 檔名、時間與執行目錄外無差異。
  - 問題 2：兩個測試各一份報告時結束碼 0，證據表同一行列出 `red-1.md`、`red-2.md` 與各自紅燈 commit 完整 SHA。
  - 問題 3：無注入 0 筆 Finding 並輸出追溯說明；分別對 `merge-base`、`log`、`diff --quiet`、`Reviewed-SHA` 的 `rev-parse` 注入結束碼 128，各得 1 筆 `red-evidence-git-error` 致命 Finding，綁定說明為空。
- 補驗以 monkeypatch `_git` 注入失敗，不是真實 git 故障；問題 1、2 用 helpers 建 fixture，屬開發中檢查，不是正式證據。Windows、Task 8 正式回放、真實規格完整 `--run` 仍未驗證。

## T7-R2-1. 修正方式與位置（只改 `bdd-acceptance/tools/ac_trace.py`，commit `a2ff774`）
- 問題 1（逐測試差異判定，取代 T7-R1-3 的聯集做法）：`bind_red_evidence` 不再把同一紅燈 commit 的候選原始檔合併。`traces` 的鍵改為 `(紅燈 commit, 該測試自己的原始檔)`，`_trace_red(ctx, head, [src])` 只以該測試的原始檔做 `diff --stat`／`diff --quiet`／`diff --name-only`。每個測試對自己每份候選報告各查自己的鍵，未採用的候選與其他測試的檔案不影響它。`used_heads` 改為 `used_keys`（綁定說明依採用的 `(commit, 原始檔)` 產生，會逐原始檔一段）；發現去重鍵由 `(案例, head)` 改為 `(案例, head, 原始檔)`。
- 問題 2（`diff --name-only` 失敗）：`_trace_red` 在 `diff --quiet` 回 1 之後，`diff --name-only` 結束碼非 0 時不再沿用來源清單，改為 `errors.append("無法列出 Reviewed-SHA … 之間有差異的測試檔 git diff --name-only（結束碼 N）：<stderr>")` 並回傳 `_errors_text`，由 `bind_red_evidence` 轉成 `red-evidence-git-error` 致命發現（即使同一測試另有有效報告也照報，沿用 T7-R1 規則）。

## T7-R2-2. `bind_red_evidence` 與輔助函式的 `_git` 呼叫逐一檢查（行號為 commit `a2ff774`）
- 541 `_commit_exists`：`rev-parse --verify --quiet`；0 存在、1 不存在、其他非 0 回錯誤文字，呼叫端記入 `errors`。
- 558 `_trace_red`：`merge-base --is-ancestor red HEAD`；0 是祖先、1 不是祖先（正常分支）、其他非 0 記入 `errors`（`rc != 1` 檢查）。
- 560 `_trace_red`：`diff --stat red HEAD`；非 0 記入 `errors`（不採用）。
- 574 `_trace_red`：`log --format=<trailer> HEAD`；非 0 記入 `errors`。
- 598 `_trace_red`：`merge-base --is-ancestor red rs`；1 略過該 squash commit、其他非 0 記入 `errors`。
- 604 `_trace_red`：`log -1 --format=%(trailers…) red`；非 0 記入 `errors`。
- 623 `_trace_red`：`diff --quiet rs HEAD`；0 相同、1 有差異、其他非 0 記入 `errors`。
- 629 `_trace_red`：`diff --name-only rs HEAD`；**本輪修正**，非 0 記入 `errors`（原本忽略結束碼）。
- `bind_red_evidence` 本身沒有直接呼叫 `_git`。`_git` 共 9 處呼叫（含定義行 518 不算），全部已確認；除 541、558、598、623 的結束碼 1 外沒有其他非 0 被視為「否」。

## T7-R2-3. 補驗結果（開發中檢查，非正式證據；全部在 `/Users/eason/playground/workflow-bdd-p1/.scratch/task7-fix-r2/`，皆保留）
- `edge-probe.py`（由審查者的 `task7-r2/edge-probe.py` 改寫，參數 `before`／`after`，修正前以 `git stash` 跑 3fe8eb8 版本）：輸出 `before-edge-console.txt`、`after-edge-console.txt`、`*-mixed-case-reports.txt`、`*-edge-results.txt`。
  - 問題 1：修正前混合原始檔情境結束碼 1、`結論：不通過`，INV_S01_2 被判「測試檔在 Reviewed-SHA 與 HEAD 之間有差異：tests/test_a.py」；修正後結束碼 0、`結論：通過`。`old B alone` 單獨核對修正前後都成功。
  - 問題 2：修正前注入 `diff --name-only` 結束碼 128 得 0 筆發現且輸出成功綁定說明；修正後 1 筆致命 `red-evidence-git-error`，訊息含 `git diff --name-only（結束碼 128）：injected name-only failure`。綁定說明仍列出該測試實際採用的新報告（紅燈 commit 是 HEAD 的祖先、無差異），沒有被當成成功掩蓋，因為致命發現存在。
- `probe.py`（複製自 `.scratch/task7-fix/probe.py`，輸出路徑改到新目錄，`before`／`after`）三項情境無退步：問題 1 兩種順序結束碼 0、通過；問題 2 split-reports 結束碼 0、證據表同一行列兩份報告；問題 3 無注入 0 筆發現，對 `merge-base`、`log`、`diff --quiet`、Reviewed-SHA `rev-parse` 注入 128 各得 1 筆 `red-evidence-git-error` 致命發現、說明為空。輸出 `before-probe.txt`、`after-probe.txt` 等。
- 完整套件 `full-suite.txt`：`Ran 89 tests`、`OK`，`... ok` 89 行、FAIL／ERROR 0；真實規格 `--coverage-only` 結束碼 0、結論通過、案例 53、清單 89 列（`coverage-only.txt`）。commit 後 `git status --porcelain` 為空，`git ls-remote` 頂端等於 HEAD `a2ff77411e66493fc4c064c503830ca9875f677a`。

## T7-R2-4. 自行決定的細節
- 同一測試對同一 `(commit, 原始檔)` 只算一次（快取），多個測試共用同一原始檔時共用結果；這是「各測試自己的原始檔」的自然結果，不是聯集。
- 綁定說明現在每個採用的 `(commit, 原始檔)` 一段，所以同一紅燈 commit 對應多個原始檔時會出現多段說明；未改任何說明文字格式，現有測試未受影響。
- `diff --name-only` 成功但輸出空白時，沿用原本退回列出該測試原始檔的做法。

## T7-R2-5. 未驗證項目
- 兩項問題只在 `.scratch/task7-fix-r2/` 的腳本驗證，沒有永久測試（測試維持凍結）；git 失敗為 monkeypatch 注入，不是真實 git 故障。
- Windows 未測；真實規格完整 `--run`（53 案例）未跑，留給 Task 8。
- 多原始檔綁定說明多段的呈現沒有專門測試涵蓋（只有現有 89 測與補驗）。

## T7-R2-0. Task 7 第 2 輪審查結果（使用者，2026-12-06）
- 審查結論：需修正；Task 8 暫停。基準 SHA `99fec75a4778960cb783265ef6704702a56b56a7`，受審 SHA `3fe8eb8a65caf8e932fcf3eb516b17e13e41de07`，本輪範圍 `838d746..3fe8eb8`。
- [P2] 同一紅燈 commit 的候選測試取原始檔聯集共用一次差異判定，讓無關案例失去有效證據；T7-R1-3 的聯集做法不予核定，應依各測試對應的原始檔判定。
- [P2] `diff --name-only` 操作失敗被忽略，同一測試另有有效新報告時 0 筆 Finding。
- 接受：`(head, 傳入路徑)` 排序選擇有效證據；git 操作失敗不因其他證據成功而豁免；`rev-parse --verify --quiet` 取代 `cat-file -e`。
- 放行範圍：只修正上述兩項、`.scratch` 補驗並重跑 89 測後送審；永久測試凍結。審查者補驗在 `/Users/eason/playground/workflow/.scratch/task7-r2/`。

## T7-R2-6. 整合者核對（2026-12-06）
- `HEAD` 與 `origin` 皆為 `a2ff77411e66493fc4c064c503830ca9875f677a`，工作目錄乾淨，`git stash list` 為空（subagent 曾用 `git stash` 取得修正前結果，已還原）；`git diff 3fe8eb8..HEAD --stat` 只有 `ac_trace.py`（+18／−19）；`0b6ec79..HEAD` 對測試、清單、規格無差異；trailer 三行可解析。
- `PYTHONDONTWRITEBYTECODE=1` 下完整套件 Ran 89、OK；真實規格 `--coverage-only` 結束碼 0；執行後工作目錄乾淨。
- 把 subagent 的 `edge-probe.py`、`probe.py` 複製到 `/Users/eason/playground/workflow-bdd-p1/.scratch/task7-r2-integrator/` 重跑（輸出 `check-*.txt`）：
  - 混合原始檔：結束碼 0、`結論：通過`；單獨核對 B 仍追溯成功。
  - 注入 `diff --name-only` 結束碼 128：1 筆 `red-evidence-git-error`（fatal），訊息含結束碼與錯誤文字。
  - 第 1 輪三項情境：兩種報告順序都結束碼 0；分開提供兩份報告結束碼 0；四處 git 注入各 1 筆致命發現、無注入 0 筆。
- `_git` 呼叫共 8 處（第 541、558、560、574、598、604、623、629 行；subagent 回報的「9 處」含第 518 行的函式定義）。
- 仍未驗證：Windows、真實規格完整 `--run`、Task 8 正式回放；git 失敗以 monkeypatch `_git` 模擬。

## T7-R3-0. Task 7 第 3 輪審查結果（使用者，2026-12-06）
- 審查結論：通過。基準 SHA `99fec75a4778960cb783265ef6704702a56b56a7`，受審 SHA `a2ff77411e66493fc4c064c503830ca9875f677a`，本輪範圍 `3fe8eb8..a2ff774`（只有 `ac_trace.py`，+18／−19）。本次不代表 p1 正式驗收完成。
- 前輪兩項已修正：A 的檔案差異不再影響 B；`diff --name-only` 回 128 時產生致命發現。前兩輪補驗全部符合預期，沒有新增的阻擋問題。
- 審查者重跑 89 測全部通過（0 FAIL、0 ERROR）；真實規格 `--coverage-only` 回 0。遠端 SHA 相符，p1 工作目錄乾淨、stash 清單為空；測試、清單與規格自 T 起沒有差異，trailer 三行可解析。
- 接受：以 `(紅燈 commit, 原始檔)` 共用核對結果、逐原始檔產生說明；`diff --name-only` 成功但無輸出時列出該測試原始檔。另補驗多原始檔的分段呈現，報告正常產出。補驗資料在 `/Users/eason/playground/workflow/.scratch/task7-r3/`。
- 仍未驗證：Windows、真實規格完整 `--run`、正式回放；git 錯誤以函式替換模擬。審查者本輪未修改追蹤檔、未執行 git 寫入。
- 放行範圍：Task 8 Step 1–4（正式回放、逐筆比對、自我完整驗收及交接），在新 session 從本檔與 `plan.md` 接續。比對不一致或完整性檢查失敗時停止並保留原始紀錄；完成後送 p1 完整審查，不直接合併、不進入 Task 9。

## T8-1. Task 8 事後回放、逐筆比對、自我完整驗收（階段執行者，2026-12-06）
- 分支 `feat/bdd-acceptance-p1-ac-trace`，頂端 SHA `a2ff77411e66493fc4c064c503830ca9875f677a`（等於 origin）；紅燈 commit `T` = `0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`。Task 8 沒有產生 p1 commit，p1 追蹤檔未修改。
- 紀錄檔（`$R` = `/Users/eason/playground/workflow-records/bdd-acceptance`，尚未 commit，由整合者處理）：`red-p1-replay.md`、`red-compare-p1.md`、`acceptance-run-p1.md`、`compare-red.py`；本節追加在 `handoff-p1.md`。`ac-trace-red-bootstrap.txt` 未修改（前後 sha1 相同）。

### Step 1 事後回放
- 指令：`git -C $P worktree add --detach /Users/eason/playground/workflow-bdd-replay <T>`；在該目錄以 `PYTHONDONTWRITEBYTECODE=1 python3 $P/bdd-acceptance/tools/ac_trace.py --red <53 個 ACT ID> --spec … --approval $R/acceptance-approval-v1.md --manifest … --tests … --cmd "python3 $P/bdd-acceptance/tools/junit_runner.py --out {junit_dir} bdd-acceptance/tools/tests" --external-tool "$P/bdd-acceptance/tools/junit_runner.py" --report $R/red-p1-replay.md`。ID 由 `grep -oE '\bACT_S[0-9]+_[0-9]+\b' acceptance-spec.md | sort -u` 取出，共 53 個。
- 第一次呼叫結束碼 2（我的錯誤：zsh 沒有把 ID 字串拆成多個參數，輸出「--red 指定的案例 ID 不在規格中」）；沒有寫出任何報告，回放 worktree 乾淨，隨後改用陣列重跑，沒有覆寫任何紀錄。
- 執行前後 `git status --porcelain --untracked-files=all` 皆為空。結束碼 0。
- 核對：報告含 `事後回放`（執行型態）；證據區塊 `run_type`=事後回放、`head`=`0b6ec79b…`（等於 T）、`tool.commit` 與 `external_tools[0].commit` 皆 `a2ff77411e66493fc4c064c503830ca9875f677a`；共 89 筆測試結果、1 個證據區塊。
- 完成後 `git worktree remove /Users/eason/playground/workflow-bdd-replay` 成功，`worktree list` 已無該項。

### Step 2 逐筆比對
- 指令：`PYTHONDONTWRITEBYTECODE=1 python3 compare-red.py ac-trace-red-bootstrap.txt red-p1-replay.md $P/bdd-acceptance/tools/test-manifest.md red-compare-p1.md`，結束碼 0。
- 測試數：原始紀錄 89、回放 89、測試清單 89，三方集合完全相同；89 筆四項（結果類型、例外類型、缺少的腳本路徑、正規化後訊息全文）全部相符，皆為 failure／AssertionError／`被測腳本不存在：<WT>/bdd-acceptance/tools/(ac_trace|junit_runner).py`。
- 最後一行：`比對結論：一致`。正規化只把兩個 worktree 絕對路徑換成 `<WT>`。

### Step 3 自我完整驗收（皆在 `$P` 根目錄，每步前後 `git status --porcelain --untracked-files=all` 為空）
1. `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`：結束碼 0，`Ran 89 tests`、`OK`。
2. `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec … --approval $R/acceptance-approval-v1.md --manifest … --tests … --cmd "python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} bdd-acceptance/tools/tests" --red-evidence $R/red-p1-replay.md --report $R/acceptance-run-p1.md`：結束碼 0；`結論：通過`，必驗案例 53 個通過 53、未通過 0、核准例外 0；測試指令結束碼 0；stdout 與報告檔相同。紅燈綁定走階段內路徑（T 是 HEAD 的祖先），`T` 之後被修改的測試檔：無（git diff --stat 皆「無差異」）。
3. `bash git-branch-workflow/sim-v0.6.sh`：結束碼 0，`結果：68 過 0 敗，共 68 項（預期 68 項）`。

### 未驗證項目
- Windows（含 cp950 主控台、`PYTHONDONTWRITEBYTECODE` 的 PowerShell／cmd 寫法）。
- 真實專案試跑、PHPUnit／pytest／Jest／Go 的真實框架輸出樣本（目前只有手寫樣本）。
- 整合分支上經 `Phase`／`Reviewed-SHA` 追溯紅燈證據（squash 後）的實地驗證；本次走階段內路徑。
- 驗證指令 4（template-check.py）屬 p2，未執行。
- 本次 `acceptance-run-p1.md` 的 `ac_trace.py 位於受測工作目錄之外` 為「否」（在 p1 worktree 自測）；回放報告為「是」。

### 試跑觀察
- plan Step 1 的 `<全部 53 個 ACT 案例 ID>` 在 zsh 需用陣列展開，否則整串成單一參數而結束碼 2；plan 可補一句。
- 新 session 內建議把 `$R` 紀錄分支 commit 後再送 p1 完整審查（不進 Task 9）。

## T8-R1. p1 完整審查第 1 輪結果（整合者，2026-12-06）
- Codex 唯讀審查，基準 SHA `99fec75a4778960cb783265ef6704702a56b56a7`，受審 SHA `a2ff77411e66493fc4c064c503830ca9875f677a`，紀錄 `review-p1-r1.md`。審查結論：需修正。
- [P1] 紅燈綁定採用證據時沒有檢查該項目的 `result`，`pass` 也會被當成紅燈證據（`_covers()`，`ac_trace.py:534`）。整合者已靜態核對，屬實。修正需要新增反例測試；但 `T` 之後測試已凍結，依「p1 完成條件」停止，由使用者決定如何補紅燈證據。
- [P2] `tests/fixtures/junit/SOURCES.md` 的 PHPUnit 依據只有文件首頁，缺具體頁面或 schema、版本與逐項對照（Task 1 Step 5 要求送審前補齊）。整合者核對屬實。
- 更正 T8-1：「目前只有手寫樣本」不正確。依 `SOURCES.md`，pytest、Jest、Go 樣本是實際產生的輸出，只有 PHPUnit 是手寫並列為未驗證。
- 審查確認符合的部分：89 筆紅燈逐筆比對、正規化範圍、assert-map 涵蓋、測試凍結、完成條件第 1、2 項。仍未驗證：Windows、PHPUnit 真實輸出、真實專案試跑、整合分支 squash 追溯；S09「最前面」與 ACT_S05_1 的衝突仍是未決事項。
- 狀態：停在審查需修正，未派修正、未合併、未進 Task 9；等使用者決定 P1 的補測方式與是否授權修正。

## T8-R1-A. 修正輪授權（使用者，2026-12-06）
- 使用者原話（節錄）：「核准採用方案二：修改既有 ACT_S08_2 測試內容，並授權由整合者派新的 subagent 修正 P1、P2，完成後送 p1 完整審查第 2 輪。先不新增或改名測試方法，也不修改測試清單。」「本輪沒有重跑 Task 8，以下是修正授權，不是 p1 驗收通過。」
- 理由（使用者）：反例屬「新增案例缺少有效紅燈證據」的 ACT_S08_2 範圍，可維持既有測試識別與證據鏈。
- 修正要求：
  1. 先補斷言、再修程式；保存修正前因接受 pass 證據而失敗的輸出，標為「本次新增斷言的開發中證據」，不得宣稱原始 `T` 已涵蓋此反例。
  2. 採用證據前確認 `mode` 為 `red`、對應測試的 `result` 為 `failure` 或 `error`；補驗拒絕 pass、skip、缺值、未知結果，並確認合法的 failure／error 仍可採用。保留既有斷言，更新斷言對照表。
  3. P2 可上網查官方資料：`SOURCES.md` 補具體頁面或 schema、版本，以及元素、屬性、巢狀、failure、skip 的逐項對照；PHPUnit 仍標示為手寫、真實輸出未驗證；資料顯示樣本需修正時只修必要部分。
  4. 規劃書補 zsh 陣列展開說明（已補，v4.4）。
  5. 修正後重跑完整 89 測、前輪補驗、真實規格完整 `--run`、驗證指令 3；另存新版驗收報告（對應修正後 SHA，列出 `T` 之後的測試檔差異），保留原始紅燈紀錄、回放、比對與舊驗收報告。
- 完成後送審第 2 輪；不合併、不進 Task 9；S09 衝突維持未決。

## T8-R1-1. p1 完整審查第 1 輪修正（階段執行者，2026-12-06）
- **目前狀態**：待審查（第 2 輪）。分支 `feat/bdd-acceptance-p1-ac-trace`，頂端 SHA `f2a75a920da531e31cd811755c0d3b3ea0ff1162`（已推送，等於 origin）；基準起點 `T` = `0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`；審查紀錄 `review-p1-r1.md`；授權依據 T8-R1-A。未 rebase、未 force push；紀錄檔只寫檔未 commit（整合者處理）。

### 1. 已做的決定（commit，依序）
1. `05ea5606399cb55c633168d6109aa920a0867927` `test: ACT_S08_2 補拒絕非失敗結果的紅燈證據反例`：只改 `tests/test_red_binding.py` 既有方法 `test_ACT_S08_2_no_red_report`（補斷言，其餘斷言原樣保留），並在 `tests/helpers.py` 新增輔助函式 `rewrite_evidence`（複製紅燈報告並修改證據區塊；不改其他測試行為）。沒有新增或改名測試方法、沒有改測試清單與規格、不用 subTest。方法內依序以單一迴圈嘗試五種變體：`result`=`pass`、`skipped`、缺 `result`、`bogus`、`mode`=`green`，都要求結束碼 1、`結論：不通過`、含 `INV_S01_1` 的行出現 `紅燈證據`；最後 `result`=`error` 要求結束碼 0、`結論：通過`。`failure` 的採用已由既有 S08 測試（例如 S08_1、S08_4）涵蓋，`error` 的 `--run` 採用先前沒有測試涵蓋（只有 `test_red.py` 涵蓋 `--red` 產生 error），所以補在此方法。AC-ASSERT 標記新增兩個（行 72、78，以 f2a75a9 為準）。
2. `9d35ed36f98633d9f95e1cdcbd4c6bb43a67d58b` `fix: 紅燈證據只採用 mode=red 且結果為 failure／error 的項目`：`ac_trace.py` 新增 `_red_result()`；`bind_red_evidence()` 在規格雜湊核對後、head 檢查前，要求證據區塊 `mode == "red"` 且該測試在證據區塊內的所有項目 `result` 都是 `failure` 或 `error`，否則不採用並產生新的致命發現 `red-evidence-not-failure`（訊息含案例 ID、測試識別、`找不到有效的紅燈紀錄（紅燈證據不是失敗結果：…）`，沿用既有呈現約定，含 `紅燈證據`）。
3. `f2a75a920da531e31cd811755c0d3b3ea0ff1162` `docs: PHPUnit JUnit 樣本補官方依據與逐項對照`：只改 `tests/fixtures/junit/SOURCES.md`，`phpunit.xml` 未修改。
- 自行決定：同一測試有多個項目時，要求「全部」為 failure／error（任一為 pass 等就不採用），避免含糊的證據被放行；規格雜湊不符仍先報 `red-evidence-spec-hash`。
- trailer 三行（Refs／Phase／Co-Authored-By）已用 `git interpret-trailers --parse` 確認連續可解析（三個 commit）。

### 2. 已驗證
- **步驟 1 修正前失敗**：在 `05ea560`（尚未改實作）執行 `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest -v test_red_binding.RedBindingTests.test_ACT_S08_2_no_red_report`（在 `bdd-acceptance/tools/tests`），結束碼 1，`FAIL … AssertionError: 0 != 1 : pass：# 完整驗收（--run）`，即實作接受 `result: pass` 的證據、整份 `--run` 結論通過；不是測試準備錯誤（既有斷言在同一方法前段通過，失敗發生在新增斷言）。輸出存 `$R/s08-2-prefix-p1-r1.txt`，檔頭寫明 commit SHA、指令、時間與「本次新增斷言的開發中證據，非原始 T 的紅燈證據；原始 T 未涵蓋此反例」。注意：此次只看到第一個變體（pass）失敗，其餘四種變體在修正前的失敗行為沒有逐一取得（迴圈在第一個失敗就停）。修正後五種都通過斷言。
- **a. 完整套件**（頂端 f2a75a9，執行前後 `git status --porcelain --untracked-files=all` 為空）：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`，結束碼 0，`Ran 89 tests`、`OK`、`... ok` 89 行；輸出 `$P/.scratch/p1-r1-fix/suite.log`。
- **b. 前輪補驗**（複製到 `$P/.scratch/p1-r1-fix/probes/`，只改輸出路徑，原目錄未動；對照腳本 `cmp.sh`、結果 `cmp-result.txt`）：重跑 `task7-fix-r2/probe.py after`、`task7-fix-r2/edge-probe.py after`、`task7-r3/multi-source.py`、`task7-r3/edge-probe.py`、`task7-r3/original-probe.py after`，皆結束碼 0。與當時結果比較（正規化隨機 fixture SHA、時間戳、執行目錄隨機 ID 後）：全部相同，無差異（T7-R2-3 的 probe／edge 控制台與結果、T7-R3-0 的 mixed-case、multi-source、兩種報告順序、split-reports、git 注入、`diff --name-only` 注入）。不可重跑：`task7-review/probe.py`（T7-R1 前的審查者腳本，呼叫 `bind_red_evidence` 時假設回傳 2 項，現為 3 項，`ValueError: too many values to unpack`；其情境已被 T7-R1-2、T7-R2-3 的腳本涵蓋），以及 `task7-fix/probe.py`（被 `task7-fix-r2/probe.py` 的複本取代）。
- **c. 真實規格完整 --run**（頂端 f2a75a9，執行前後乾淨）：驗證指令 2，`--red-evidence $R/red-p1-replay.md`，`--report $R/acceptance-run-p1-r2.md`（新檔，未覆寫 `acceptance-run-p1.md`），結束碼 0；`結論：通過`，必驗案例 53 個通過 53、未通過 0；報告 HEAD = `f2a75a920da531e31cd811755c0d3b3ea0ff1162`；stdout 與報告檔相同；stderr 空。紅燈綁定段落：T 之後被修改的測試檔差異只有 `bdd-acceptance/tools/tests/test_red_binding.py | 36 +++++++++++++++++++++++--（34 insertions, 2 deletions）`，其餘為「無差異」。限制：該段只比對測試清單登記的原始檔，所以 `tests/helpers.py`（新增 `rewrite_evidence`）與 `SOURCES.md` 的變更不會出現在報告裡，審查需用 `git diff 0b6ec79..f2a75a9` 核對。
- **d. 驗證指令 3**：`bash git-branch-workflow/sim-v0.6.sh`，結束碼 0，`結果：68 過 0 敗，共 68 項（預期 68 項）`；輸出 `$P/.scratch/p1-r1-fix/sim.log`。執行前後乾淨。

### 3. P2 資料來源與對照結論
- 依據：PHPUnit 原始碼 tag `13.5.1`（GitHub API 取得的 tag object `de2852b043076f37458357310f943578f74f68d0`）`src/Logging/JUnit/JunitXmlLogger.php`：https://github.com/sebastianbergmann/phpunit/blob/13.5.1/src/Logging/JUnit/JunitXmlLogger.php（已以 raw 內容讀取，副本在 `$P/.scratch/p1-r1-fix/phpunit/JunitXmlLogger.php`）。
- `https://docs.phpunit.de/en/13.0/logging.html`、`.../en/12.0/logging.html` 都回 404，沒有取得官方文件頁面，也沒有找到 JUnit XSD；`SOURCES.md` 如實寫明，不引用沒讀到的文件。只對照 13.5.1 一個版本。
- 逐項對照（根元素、testsuite 屬性、巢狀、testcase 屬性、failure、skipped、統計）樣本全部與 13.5.1 原始碼相符，`phpunit.xml` 未修改；`error` 元素樣本未涵蓋（ACT_S11 不要求）。仍標示「手寫」「未驗證」。
- 更正 T8-1：「目前只有手寫樣本」不正確；依 `SOURCES.md`，pytest、Jest、Go 為實際產生，只有 PHPUnit 為手寫（已在 T8-R1 記載，此處再確認）。
- S11 測試（`test_formats`）在完整套件中通過。

### 4. 斷言對照表
- `$R/assert-map-p1.md` 的 ACT_S08_2 段新增兩列，指向 `test_ACT_S08_2_no_red_report` 行 72、78（以 f2a75a9 為準），並標明此反例是 T 之後新增的開發中證據。表頭其餘行號仍以 T 為準。

### 5. 未驗證項目
- Windows（含 cp950 主控台）；真實 PHPUnit 輸出（含資料提供者、`system-out`、PHPT、incomplete、risky、error 元素）；PHPUnit 其他版本；真實專案試跑；整合分支 squash 後經 `Phase`／`Reviewed-SHA` 追溯（本次走階段內路徑）；S09「例外列在報告最前面」與 ACT_S05_1 的衝突仍未決。
- 新增的拒絕變體修正前只確認了 `pass` 變體失敗（見上）。
- 驗證指令 4（template-check.py）屬 p2，未執行。

### 6. 下一步
1. 整合者 commit 並推送紀錄分支（`handoff-p1.md`、`assert-map-p1.md`、`s08-2-prefix-p1-r1.txt`、`acceptance-run-p1-r2.md`）。
2. 送 p1 完整審查第 2 輪（受審 SHA `f2a75a920da531e31cd811755c0d3b3ea0ff1162`，基準 `99fec75a4778960cb783265ef6704702a56b56a7`）；不合併、不進 Task 9。

### 7. 試跑觀察
- zsh 中把「指令＋參數」放進迴圈字串變數會被當成單一字，補驗腳本比對需寫成 bash 腳本檔（`cmp.sh`）。
- 驗證 --run 報告的測試檔差異段只涵蓋測試清單登記的原始檔，輔助檔（`helpers.py`）與樣本文件的變更不在報告內；本輪規則「測試檔差異交給審查」對輔助檔有缺口，建議審查時另用 git diff 核對。
- 環境：無新增 worktree；暫存全放 `$P/.scratch/p1-r1-fix/`。

## T8-R2. p1 完整審查第 2 輪結果（整合者，2026-12-06）
- Codex 唯讀審查，基準 SHA `99fec75a4778960cb783265ef6704702a56b56a7`，受審 SHA `f2a75a920da531e31cd811755c0d3b3ea0ff1162`，紀錄 `review-p1-r2.md`。審查結論：需修正。
- 前輪 P1 已修正：審查者以記憶體補驗 8 組，failure／error 可採用；pass、skipped、缺 result、bogus、mode=green、缺 mode 都不採用。授權範圍遵守情形（只改既有 ACT_S08_2、方法集合 89 個與 T 相同、清單與規格未改）確認符合。
- [P2 未結] `phpunit.xml` 兩層 testsuite 的 `time` 都是 `0.012345`，三筆 testcase 合計 `0.008500`；PHPUnit 13.5.1 `JunitXmlLogger` 會把 testcase 時間累加到 suite，所以 `SOURCES.md` 的「樣本不需修改」不正確。整合者已核對數值，屬實。最小修正：兩層 suite 的 `time` 改成與 testcase 合計一致，並在 `SOURCES.md` 補記這項對照與修正。
- 非阻擋觀察：`--run` 報告的 `T` 之後測試檔差異只列測試清單登記的原始檔，`helpers.py`、`SOURCES.md` 的變更要另以 `git diff 0b6ec79..HEAD -- bdd-acceptance/tools/tests` 核對（審查者已核對，未發現削弱斷言）；證據表每個案例只顯示第一個 `AC-ASSERT`；T8-R1-1 的補驗「全部相同」需附帶隨機 `ac-runs` 路徑的正規化條件。
- 狀態：停在第 2 輪需修正，等使用者決定是否授權修正並送第 3 輪；未合併、未進 Task 9；S09 衝突維持未決。

## T8-R2-A. 第 2 輪修正授權（使用者，2026-12-06）
- 使用者原話（節錄）：「核准這項最小修正，並授權由整合者派新的 subagent 修正後送 p1 完整審查第 3 輪；仍不合併、不進 Task 9。」「本次僅核定修正範圍，沒有修改檔案或重跑測試。」
- 範圍：`phpunit.xml` 兩層 testsuite 的 `time` 改為 `0.008500`；`SOURCES.md` 補時間累計對照、修正「樣本不需修改」的結論，保留手寫、真實輸出未驗證的標示。
- 驗證：先用 XML parser 與精確小數核對各層時間，再重跑格式測試、完整 89 測、真實規格 `--run`（另存 `acceptance-run-p1-r3.md`，保留所有舊報告）、既有 68 項模擬檢查。
- 不要求重做原始紅燈與回放，不擴充工具的差異呈現功能。p1 完成核定待第 3 輪審查通過。

## T8-R2-1. p1 完整審查第 2 輪修正（階段執行者，2026-12-06）
- **目前狀態**：待審查（第 3 輪）。分支 `feat/bdd-acceptance-p1-ac-trace`，頂端 SHA `ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a`（已推送，等於 origin）；基準起點 `T` = `0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`；審查紀錄 `review-p1-r2.md`（問題 1）；授權依據 T8-R2-A。未 rebase、未 force push；紀錄檔只寫檔未 commit。

### 1. 已做的決定
- 新 commit `ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a` `fix: PHPUnit 樣本 suite 時間改為 testcase 合計`。trailer（Refs: bdd-acceptance-plan-v1／Phase: bdd-acceptance-p1／Co-Authored-By）連續，已用 `git interpret-trailers --parse` 確認。
- diff 只有兩檔（`2 files changed, 4 insertions(+), 3 deletions(-)`）：
  - `bdd-acceptance/tools/tests/fixtures/junit/phpunit.xml`：外層 `Invoice Suite` 與內層 `Tests\InvoiceTest` 的 `time` 由 `0.012345` 改為 `0.008500`，其他不動。
  - `bdd-acceptance/tools/tests/fixtures/junit/SOURCES.md`：對照表新增「時間累計」一列；結論改為如實說明第 2 輪審查發現時間不符、已修正為 0.008500、其餘相符；保留手寫與真實輸出未驗證標示。

### 2. 已驗證
- **精確小數核對**（`xml.etree` + `decimal.Decimal`，腳本 `$P/.scratch/p1-r2-fix/check.py`，輸出 `check.out`）：外層 `Invoice Suite` time 0.008500 = 其子 suite 0.008500；內層 time 0.008500 = 0.004100 + 0.003900 + 0.000500；兩層 tests=3、failures=1、errors=0、skipped=1、assertions=2 皆與 testcase 實際計數一致。結果 PASS，計數無需修改。
- 每一步前後 `git status --porcelain --untracked-files=all` 皆為空（`.scratch/` 被既有排除規則涵蓋）。
- **a. 格式測試**：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest -v test_formats`（在 tests 目錄），結束碼 0，Ran 4、OK，ACT_S11_1～S11_4 全 ok；輸出 `formats.log`。
- **b. 完整套件**：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`，結束碼 0，Ran 89、OK、89 行 ok；輸出 `$P/.scratch/p1-r2-fix/suite.log`。
- **c. 驗證指令 2**：真實規格完整 `--run`，`--red-evidence $R/red-p1-replay.md`，`--report $R/acceptance-run-p1-r3.md`（新檔，事前確認不存在；未覆寫任何舊報告），結束碼 0；`結論：通過`，必驗案例 53 個通過 53、未通過 0；報告 HEAD = `ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a`；stderr 空（`run.err` 0 bytes）。
- **d. 驗證指令 3**：`bash git-branch-workflow/sim-v0.6.sh`，結束碼 0，`結果：68 過 0 敗，共 68 項（預期 68 項）`；輸出 `sim.log`。
- 輸出皆在 `$P/.scratch/p1-r2-fix/`。

### 3. 審查時核對測試檔差異的方式
- `--run` 報告的測試檔差異只列測試清單登記的原始檔，不含 `helpers.py` 與 `SOURCES.md`。請另用 `git diff 0b6ec79..HEAD -- bdd-acceptance/tools/tests` 核對；目前結果為 4 檔、76 insertions、5 deletions：`fixtures/junit/SOURCES.md`、`fixtures/junit/phpunit.xml`、`helpers.py`（新增 `rewrite_evidence`）、`test_red_binding.py`（既有 ACT_S08_2 補斷言）。

### 4. 未驗證項目
- Windows（含 cp950 主控台）；真實 PHPUnit 輸出（含資料提供者、`system-out`、PHPT、incomplete、risky、error 元素）；真實專案試跑；整合分支 squash 後經 `Phase`／`Reviewed-SHA` 追溯；S09「例外列在報告最前面」與 ACT_S05_1 的衝突仍未決。
- 未重做原始紅燈與回放；未擴充工具。

### 5. 下一步
1. 整合者 commit 並推送紀錄分支（`handoff-p1.md`、`acceptance-run-p1-r3.md`）。
2. 送 p1 完整審查第 3 輪（受審 SHA `ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a`，基準 `99fec75a4778960cb783265ef6704702a56b56a7`）；不合併、不進 Task 9。

## T8-R3. p1 完整審查第 3 輪結果（整合者，2026-12-06）
- Codex 唯讀審查，基準 SHA `99fec75a4778960cb783265ef6704702a56b56a7`，受審 SHA `ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a`，紀錄 `review-p1-r3.md`。審查結論：通過，無待修正問題。
- 4.5 的 `Reviewed-SHA` 取自本紀錄：`ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a`。
- 審查者本輪實際執行：`--coverage-only`（53 案例、89 列、無發現）、XML 時間與統計精確核對、八組紅燈採用條件補驗、語法解析與 `git diff --check`、紀錄保存比對。格式測試、89 測、真實規格 `--run`（`acceptance-run-p1-r3.md`，53/53）、68 項模擬檢查讀取保存結果，未在審查中重跑。
- 仍未驗證：Windows 實機、真實 PHPUnit 輸出、真實專案試跑、整合分支 squash 後追溯（4.6 驗證指令 2 會實地驗證）、p2 模板檢查。S09「例外列在報告最前面」與 ACT_S05_1 的衝突維持未決。
- 已知限制（使用者決定本輪不擴充工具）：`--run` 報告只列測試清單登記原始檔的差異，每個案例只顯示第一個 `AC-ASSERT`；`execute()` 的完整性檢查只涵蓋 git status 可見的變動。
- 狀態：p1 審查通過；未合併（4.5 未執行）、未進 Task 9，等使用者指示。

## T8-R4. p1 squash 合併與整合驗證（整合者，2026-12-06）
- 授權：使用者核定 p1 審查完成，授權 4.5 squash 與 4.6 整合驗證、驗證 commit 與推送；不授權修正、Task 9、合併 main、清理分支。
- 4.5 與 4.6 在同一次 shell 執行（腳本 `/Users/eason/playground/workflow/.scratch/bdd-int-p1/merge-verify.sh`，本機未 commit）。`REVIEWED` 取自 `review-p1-r3.md`：`ba1f9b4767e5346dabd0bf23442aa054b0c7ea1a`；squash 前訊息檔 trailer 核對（Phase／Reviewed-SHA／Refs）通過；遠端階段分支頂端等於受審 SHA、整合 worktree 乾淨。
- squash commit：`5564bb0fff385ff071f91a55679ed35e341364f1`（`Refs: bdd-acceptance-plan-v1`、`Phase: bdd-acceptance-p1`、`Reviewed-SHA: ba1f9b4…` 均可由 git 解析）；內容與 `ba1f9b4` 無差異。
- 4.6 驗證（受測 `5564bb0`）：指令 1 `Ran 89 tests` `OK`，執行後工作目錄仍乾淨；指令 2 完整 `--run`（未用 `--regression`）結束碼 0、53／53 通過，報告 `acceptance-run-int-p1.md`，紅燈綁定 9 筆全部走「紅燈 commit `0b6ec79` 不是 HEAD 的祖先；經 squash commit `5564bb0`（Phase bdd-acceptance-p1、Reviewed-SHA ba1f9b4…）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同」；指令 3 `sim-v0.6.sh` 68 過 0 敗。上述數量與追溯字串都以 grep 串在 commit 之前核對。
- 驗證 commit：`49623b3748f0d699db226cd2e0e9003a5df351ec`（`Validated-SHA: 5564bb0…`），tree 與受測版本相同，已推 `origin/feat/bdd-acceptance`。
- 「squash 後經 Phase／Reviewed-SHA 追溯紅燈證據」本次已實地驗證。
- 仍未驗證：Windows 實機、真實 PHPUnit 輸出、真實專案試跑、p2 模板檢查。S09 與 ACT_S05_1 的衝突、`--run` 報告與完整性檢查的已知限制維持原紀錄。
- 狀態：p1 已整合並驗證；停下送核。未進 Task 9、未合併 main、未清理分支（p1 分支與 worktree 保留）。
