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
- 受審 SHA：`e8c5c1defa43184ae87a4dd3da0012667c6cf09b`
- 本階段驗收報告：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p3.md（--run --cases WFRT_S03_1 WFRT_S03_2 2/2 通過，Python 3.9.6，exit 3）`
