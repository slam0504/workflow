# 交接紀錄：bdd-acceptance-p1-ac-trace

- **目前狀態**：Task 1 完成，進行中（分支：`feat/bdd-acceptance-p1-ac-trace`，最新 SHA：`cdc90f0f26b268b40be6566fda67e8649063ce67`，已推送，本機與遠端一致）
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
