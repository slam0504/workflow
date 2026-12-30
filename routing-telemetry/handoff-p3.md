# Handoff: routing-telemetry-p3（M4：`init-run.sh` 串接 triage 事件）

- Worktree：`/Users/eason/playground/workflow-rt-p3`
- Branch：`feat/routing-telemetry-p3-init-run`
- Stage：`routing-telemetry-p3`（M4，`init-run.sh` 串接 triage 事件，紅燈基線 `e4b2e32`）
- 執行者 Git 寫入：無（staging、commit 與 push 由整合者執行）

## 完整送審範圍（`42aa188..HEAD`，已完成提交推送）

本階段完整送審範圍涵蓋 4 檔（紅燈基線 `e4b2e32` 之 2 檔，加本輪 M4 實作與測試 2 檔）：

1. `docs/acceptance/routing-telemetry.tests.md`（紅燈提交 `e4b2e32` 更新；本輪未動）
   - 追加 `WFRT_S03_1` 與 `WFRT_S03_2` 測試清單對應至 `tests/test_routing_telemetry_p3_bdd.py`。
2. `tests/test_routing_telemetry_p3_bdd.py`（紅燈提交 `e4b2e32` 新增；本輪未動）
   - 驗證 `WFRT_S03_1`（合規 `record-triage` 落盤、降級／毀損 JSON／非白名單鍵／非法 `topic` 拒絕且無半成品）與 `WFRT_S03_2`（無新旗標與 `--with-domain-review` 向後相容且不建立 `routing-telemetry.jsonl`）。
3. `teamwork-workflow/skill/scripts/init-run.sh`（本輪修改）
   - 新增選填 `--triage-input <json>` 與 `--adopted-route <fast|standard|mcts>` 串接與先驗後寫防呆。
4. `tests/telemetry/test_init_run.sh`（本輪新增，權限 `0755`，相容 Bash 3.2）
   - 涵蓋合規寫入（預設與升級、空間分隔與 `=` 形式、symlink 呼叫）、參數邊界（單獨 `--adopted-route`、缺值／空值）、違規拒絕（降級、毀損 JSON、`prompt` 非白名單鍵、`../bad-topic`、`/tmp` run-dir）與向後相容回歸（共 39 項斷言，絕不含 `WFRT_S\d{2}_\d+`）。

## M4 實作變更（`e4b2e32..HEAD`）

1. **`teamwork-workflow/skill/scripts/init-run.sh`**：
   - 更新 `usage()` 標明選填旗標 `[--triage-input <json> [--adopted-route <fast|standard|mcts>]]`。
   - 參數解析同時支援 `--triage-input <val>`／`--triage-input=<val>` 與 `--adopted-route <val>`／`--adopted-route=<val>`；缺值或空值明確報錯並回傳 exit `2`。
   - 邊界防呆：僅傳 `--adopted-route` 而未傳 `--triage-input` 時報錯並回傳 exit `2`，不建立 `<run-dir>`。
   - 完全向後相容：未傳 `--triage-input`（且未傳 `--adopted-route`）時完全維持原有邏輯與輸出，不建立 `<run-dir>/routing-telemetry.jsonl`。
   - 先驗再建與原子策略：傳入 `--triage-input` 時，先檢查 `<run-dir>` 與 `<topic-slug>` 非空且 `<run-dir>` 非 `/tmp`、`/private/tmp` 或含 `..` 路徑段；經 symlink 相容 `_init_resolve_script_dir` 解析 `l0-state-gate.py` 與 `../../../lib/workflow-common.sh`（呼叫 `wf_python_bin`，未找到時回退 `python3`）；`mkdir -p "$RUN_DIR"` 後先呼叫 `PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B "$STATE_GATE" telemetry record-triage --input "$TRIAGE_INPUT" [--adopted-route "$ADOPTED_ROUTE"] --task-id "$TOPIC" --allowed-root "$RUN_DIR" --file "$TELEMETRY_FILE"`，成功後才寫入 `request.md` 與 `progress.md`。若 `record-triage` 回傳非 `0`，立即保留該 exit code 退出（若原本 `<run-dir>` 不存在則以 `rmdir` 清除空目錄），確保不留半成品遙測檔。
2. **`tests/telemetry/test_init_run.sh`**：
   - 於 `./.scratch/` 隔離目錄執行並在 `EXIT` 時自動清理（未預先存在 `.scratch` 時於清空後移除）。
   - 驗證合規呼叫之 `request.md`、`progress.md`（含 `check-artifacts.sh request`）、`routing-telemetry.jsonl`（經 `l0-state-gate.py telemetry validate` 與 `summarize --json` 核對）、symlink 呼叫、`--opt=val` 語法、各類邊界／違規拒絕與向後相容行為。

## 實測驗證結果

於 `/Users/eason/playground/workflow-rt-p3` 實測（環境：`/usr/bin/python3` `Python 3.9.6`、`/bin/bash` `GNU bash, version 3.2.57(1)-release`；本機未安裝 `shellcheck`）：

1. `/bin/bash -n teamwork-workflow/skill/scripts/init-run.sh`：exit `0`。
2. `/bin/bash -n tests/telemetry/test_init_run.sh`：exit `0`。
3. `shellcheck -S warning teamwork-workflow/skill/scripts/init-run.sh tests/telemetry/test_init_run.sh`：未執行（本機未安裝 `shellcheck`，已依 `-S warning` 規範檢查引號、變數宣告與相容性）。
4. `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/telemetry/test_init_run.sh`：exit `0`，`Summary: 39 passed, 0 failed`。
5. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-green-p3 --pattern 'test_routing_telemetry_p3_bdd.py' tests`：exit `0`，`Ran 2 tests: 0 failure(s), 0 error(s), 0 skipped`（測畢已刪除 `.scratch/test-green-p3`）。
6. `PYTHONDONTWRITEBYTECODE=1 bash tests/telemetry/run.sh`：exit `0`，35 個單元／CLI 測試（9 + 10 + 10 + 3 + 3）與 13 項冒煙檢查全數通過。
7. `PYTHONDONTWRITEBYTECODE=1 bash teamwork-workflow/tests/selftest.sh`：exit `0`，`Selftest summary: PASS=235 FAIL=0`。
8. 工作區衛生檢查：`git status --porcelain --untracked-files=all` 僅含 `M teamwork-workflow/skill/scripts/init-run.sh` 與 `?? tests/telemetry/test_init_run.sh`；`git diff --check` exit `0`；無 `__pycache__`／`.pyc`／`.scratch` 殘留；`grep -rnE 'WFRT_S[0-9]{2}_[0-9]+' tests/telemetry/test_init_run.sh` 無匹配。

## 整合者補充（送審前固定資訊）

- 基準 SHA（`origin/feat/routing-telemetry`）：`42aa188c90d61441b3baf31a79871eeb1140cc3b`
- 紅燈 SHA（`origin/feat/routing-telemetry-p3-init-run`）：`e4b2e32990fdc626e7d07b1ba8b11fd542f4291f`
- 紅燈證據：`/Users/eason/playground/workflow-records/routing-telemetry/red-p3.md`
- 核准紀錄：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-approval-v1.md`（v1）
- 受審 SHA（R1）：`e8c5c1defa43184ae87a4dd3da0012667c6cf09b`
- 本階段驗收報告：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p3.md（--run --cases WFRT_S03_1 WFRT_S03_2 2/2 通過，Python 3.9.6，exit 3）`

## R2 修正紀錄（回應 `review-p3-r1.md` 阻塞問題與建議 S3）

### 變更檔案（嚴格限於 3 檔實作／測試檔）

1. **`teamwork-workflow/skill/scripts/init-run.sh`**：
   - 消除 `--triage-input` 路徑下在呼叫 `l0-state-gate.py telemetry record-triage` 之前執行 `mkdir -p "$RUN_DIR"` 的寫入副作用。
   - 新增 `_has_ctrl_or_backslash()` 與 `_init_prepare_safe_run_dir()` 執行零副作用路徑預檢：
     - 拒絕空白路徑、控制字元（`\001-\037`、`\177`）、反斜線 `\`、`/tmp`／`/private/tmp`、含 `..` 路徑段與 `/` 根目錄（exit `2`）。
     - 在不跟隨 symlink 的前提下將 `<run-dir>` 轉為正規化絕對路徑 `ABS_RUN_DIR`（相對路徑接在 `$(pwd -L)` 後並逐段移除空段與 `.`）；僅在 macOS（`Darwin`）且前段為 `/var` 且 `readlink /var` 為 `private/var` 時改由 `/private/var` 起算，不豁免使用者目錄或 `.scratch` 內任何 symlink。
     - 自 `/` 逐層檢查 `ABS_RUN_DIR` 的所有已存在元件：任一元件為 symlink（`-L`）或非目錄檔案（`-e && ! -d`）即刻回傳 exit `2`，不建立任何目錄；記錄最深已存在目錄為 `EXISTING_ANCHOR`（若為 `/`、`/tmp` 或 `/private/tmp` 則回傳 exit `2`）。
   - 直接呼叫 `l0-state-gate.py telemetry record-triage --allowed-root "$EXISTING_ANCHOR" --file "${ABS_RUN_DIR}/routing-telemetry.jsonl"`（並視需要帶 `--adopted-route`），由 `l0-routing-telemetry.py` 在完成輸入、白名單、`task_id` 與禁降級驗證後才透過 `dir_fd` + `O_NOFOLLOW` + `os.mkdir(..., dir_fd=...)` 建立缺少的子目錄並落盤；僅在 `record-triage` 回傳 `0` 後才寫入 `request.md` 與 `progress.md`。
   - 未傳 `--triage-input`（且未傳 `--adopted-route`）時維持原有 `mkdir -p` 與產物邏輯，100% 向後相容。

2. **`tests/telemetry/test_init_run.sh`**：
   - 補齊 4 組入口路徑隔離與零副作用回歸測試（新增 19 項斷言，總計 58 passed, 0 failed；未含 `WFRT_S\d{2}_\d+`）：
     - 父目錄為 symlink（`link_parent -> outside_target`，傳入 `link_parent/nested/subrun`）：回傳 exit `2`，`outside_target/nested` 完全未被建立。
     - `<run-dir>` 本身為 symlink（含無尾斜線與帶尾斜線 `link_parent/`）：回傳 exit `2`，`outside_target/routing-telemetry.jsonl`、`request.md`、`progress.md` 皆不存在。
     - 多層不存在目錄遇降級（`--adopted-route standard`）與毀損 JSON（`no_side_effect_*/mid/leaf`）：回傳 exit `2`，最上層 `no_side_effect_*` 目錄完全不存在。
     - 多層不存在目錄遇合法 `--triage-input`（`nested_ok/mid/leaf`）：回傳 exit `0`，`request.md`、`progress.md`、`routing-telemetry.jsonl` 均通過 `check-artifacts.sh request`、`telemetry validate` 與 `telemetry summarize --json`。

3. **`tests/telemetry/run.sh`**（回應建議 S3）：
   - 將原 `1/6`..`6/6` 調整為 `1/7`..`7/7`，新增第 `7/7` 步執行 `/bin/bash tests/telemetry/test_init_run.sh`，並保持 Bash 3.2 與 `shellcheck -S warning` 通過。

### R2 實測驗證結果（`PYTHONDONTWRITEBYTECODE=1`，Python 3.9.6）

1. `/bin/bash -n teamwork-workflow/skill/scripts/init-run.sh tests/telemetry/test_init_run.sh tests/telemetry/run.sh`：exit `0`。
2. `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning teamwork-workflow/skill/scripts/init-run.sh tests/telemetry/test_init_run.sh tests/telemetry/run.sh`：exit `0`（無任何警告或診斷）。
3. `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/telemetry/test_init_run.sh`：exit `0`，`Summary: 58 passed, 0 failed`。
4. `PYTHONDONTWRITEBYTECODE=1 bash tests/telemetry/run.sh`：exit `0`，7/7 階段全過（35 個 unittest：9 + 10 + 10 + 3 + 3、13 項 `l0-state-gate.py` 冒煙檢查、58 項 `test_init_run.sh` 斷言），結尾 `[PASS] tests/telemetry/run.sh completed successfully`。
5. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-r2-p3 --pattern 'test_routing_telemetry_p3_bdd.py' tests && rm -rf .scratch/test-r2-p3`：exit `0`，`Ran 2 tests: 0 failure(s), 0 error(s), 0 skipped`。
6. `PYTHONDONTWRITEBYTECODE=1 bash teamwork-workflow/tests/selftest.sh`：exit `0`，`Selftest summary: PASS=235 FAIL=0`。
7. 工作區衛生檢查：`git status --porcelain --untracked-files=all` 僅含 `M teamwork-workflow/skill/scripts/init-run.sh`、`M tests/telemetry/run.sh`、`M tests/telemetry/test_init_run.sh`；`git diff --check` exit `0`；無 `__pycache__`／`.pyc` 或本次測試 `.scratch` 殘留（既有 `.scratch/ac-runs` 未更動）；`grep -rnE 'WFRT_S[0-9]{2}_[0-9]+' tests/telemetry/test_init_run.sh tests/telemetry/run.sh` 無匹配。

- R1 受審 SHA：`e8c5c1defa43184ae87a4dd3da0012667c6cf09b`
- R2 受審 SHA：`6bb01c738259ef88641ff6d853f502bfeffeb558`
