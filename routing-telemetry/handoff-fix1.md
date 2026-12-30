# Handoff: routing-telemetry-fix1（修復 Final Audit B1：`pre-audit.sh` 審查包與 verify log 覆寫遙測來源防護）

- Worktree：`/Users/eason/playground/workflow-rt-fix1`
- Branch：`fix/routing-telemetry-integ-1`
- Base SHA：`33e287329bdb4ae34b1e5a31fe51da37c363360f`
- Review SHA：`690c2043e2517b9724301ed82d7609add963fd9b`（R1 原受審 SHA：`105861646c2ecb0325ae8dd74be7f6e49ea86371`）
- Stage：`routing-telemetry-fix1`（R2）
- 執行者 Git 寫入：無（staging、commit 與 push 由整合者執行）

## 修復動機（Final Success Audit B1）

Final Audit 指出：`pre-audit.sh` 原先僅檢查 `--output` 與 `--log-dir` 不得落於 `--workdir` 內，未檢查 `--output` 或 `--verify-cmd` 產生的 `VERIFY_LOG` 是否與 `--telemetry-file` 解析至同一目標。當 `--telemetry-file` 位於 `--workdir` 外的合法 `<run-dir>` 且 `--output`（或別名／符號連結／硬連結／非正規路徑）指向同一檔案時，`pre-audit.sh` 會先查詢或寫入遙測，再於結尾以 `mv "$OUT_TMP" "$OUTPUT"` 覆寫原本的 append-only JSONL 並回傳 exit `0`。

## 改動摘要（僅限 2 檔）

1. `teamwork-workflow/skill/scripts/pre-audit.sh`
   - 新增 `telemetry_paths_overlap <candidate_path> <telemetry_path> [mode]`（相容 macOS Bash 3.2 與 `shellcheck -S warning`）：
     - 當 `resolve_fixture_python_bin` 取得 Python 3.9+ 時，以 `PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B -c ...`（純標準函式庫）比對：(1) `normpath`／`abspath`／`realpath`（含目標尚未存在時對既有父目錄做 `realpath` 再接上剩餘路徑段）正規化變體交集；(2) 既有路徑變體間 `os.path.samefile`（攔截硬連結與 macOS APFS 不分大小寫別名）；(3) `os.stat`／`os.lstat` 之 `(st_dev, st_ino)` 交集；(4) 預設模式下的祖先／目錄重疊（`mode=direct` 僅執行前三項，供檢核 `--log-dir` 本體）。解析異常或未預期失敗採 fail-closed 回傳重疊（exit `0`）。
     - 若系統無 Python 可用，退回純 Bash 比對（字面相符、`abspath` 與 `is_same_or_inside`）。
   - 於 `OUTPUT`／`LOG_DIR` 正規化並通過 `--workdir` 檢查之後、任何 `mktemp`、`--verify-cmd`、`run_routing_telemetry` 寫入及 `OUT_DIR` 建立之前（保留未展開之 `OUTPUT_RAW` 與 `LOG_DIR_RAW`）：
     - 當 `TELEMETRY_FILE_SET -eq 1` 且 `OUTPUT`（或 `OUTPUT_RAW`）與 `TELEMETRY_FILE` 重疊時，輸出 `Error: --output must not overlap --telemetry-file` 至 stderr 並直接 `exit 2`。
     - 當 `[ -n "$VERIFY_CMD" ]` 時，計算預期日誌路徑 `expected_verify_log="${LOG_DIR}/${MS_LOWER}-r${ROUND}-verify.log"`，檢查 `telemetry_paths_overlap "$expected_verify_log" "$TELEMETRY_FILE"` 與 `telemetry_paths_overlap "$LOG_DIR" "$TELEMETRY_FILE" "direct"`（含 `LOG_DIR_RAW`）；重疊則輸出錯誤至 stderr 並 `exit 2`，同時允許合法的 `--log-dir <run-dir>` 搭配 `--telemetry-file <run-dir>/routing-telemetry.jsonl`。
2. `tests/telemetry/test_pre_audit.sh`
   - 保留既有 `1..9` 組核心斷言，僅將標頭 `1/9..9/9` 更新為 `1/10..10/10`。
   - 新增 `=== 10/10 Reject --output / verify log overlapping --telemetry-file (B1 fail-closed) ===`（含 `10a` 直接同路徑、`10b` 搭配 `--breaker-input`＋`--record-outcome` 寫前阻斷、`10c` 非正規 `.`/`..` 與 symlink／hardlink 別名、`10d` 目標遙測檔尚不存在＋`--breaker-input` 不建立檔案、`10e` `VERIFY_LOG` 碰撞拒絕與合法 `--log-dir "$RUN10"` 放行通過）。全檔維持不含 `WFRT_S\d{2}_\d+`、不寫 `/tmp`、測後零 `__pycache__`。

## 實測指令與結果（工作目錄 `/Users/eason/playground/workflow-rt-fix1`）

1. `/bin/bash -n teamwork-workflow/skill/scripts/pre-audit.sh tests/telemetry/test_pre_audit.sh`：exit `0`。
2. `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh tests/telemetry/test_pre_audit.sh`：exit `0`。
3. `PYTHONDONTWRITEBYTECODE=1 PATH="/usr/bin:/bin:/usr/sbin:/sbin" /bin/bash tests/telemetry/test_pre_audit.sh`（Python 3.9.6）：exit `0`，`10` 組全過。
4. `PYTHONDONTWRITEBYTECODE=1 PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin" /bin/bash tests/telemetry/test_pre_audit.sh`（Python 3.15.2）：exit `0`，`10` 組全過。
5. `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/telemetry/run.sh`：exit `0`（`8/8` 階段全過）。
6. `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/integration/routing_telemetry/run.sh`：exit `0`（`6/6` 步驟全過）。
7. `tests/test-pre-audit.sh`：該路徑於本倉庫不存在（`No such file or directory`）；改以既有關聯 `pre-audit.sh` 回歸套件實測：
   - `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/pending/run.sh`：exit `0`（`5/5` 階段全過）。
   - `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/integration/triage_breaker/run.sh`：exit `0`（`4/4` 階段全過）。
   - `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest tests/test_tw_ctx_opt_s1_bdd.py tests/test_tw_ctx_opt_s2_bdd.py`：exit `0`（`Ran 25 tests ... OK`）。
8. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-fix1 --pattern 'test_routing_telemetry_p*.py' tests && rm -rf .scratch/test-fix1`：exit `0`，`Ran 10 tests: 0 failure(s), 0 error(s), 0 skipped`。
9. `git status --porcelain --untracked-files=all` 僅見 `M teamwork-workflow/skill/scripts/pre-audit.sh` 與 `M tests/telemetry/test_pre_audit.sh`；`git diff --check` exit `0`；`find teamwork-workflow tests -name '__pycache__'` 無輸出；`test_pre_audit.sh` 檢查 `WFRT_S\d{2}_\d+` 命中數為 `0`。

## 整合者提交後實測證據（受審 SHA `105861646c2ecb0325ae8dd74be7f6e49ea86371`）
- 提交後全套驗證日誌（雙 Python 3.9.6/3.15.2 `test_pre_audit.sh` 10/10、`tests/telemetry/run.sh` 8/8、`tests/integration/routing_telemetry/run.sh`、`pending`、`triage_breaker`、`test_tw_ctx_opt_s1/s2` 25/25、`doc-size-gate`、`check-agent-neutrality`）：`/Users/eason/playground/workflow-records/routing-telemetry/verify-fix1.log`
- 完整 10/10 `ac_trace.py --run` 驗收報告（無 `--cases`/`--regression`，0 skipped）：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-fix1.md`

## R2 修正說明（回應 `review-fix1-r1.md` B1）

1. `teamwork-workflow/skill/scripts/pre-audit.sh`（`telemetry_paths_overlap`）：
   - 新增全程唯讀、零暫存檔寫入之 `nearest_existing_dir(path_str)` 與 `is_case_insensitive_fs(dir_path)`：
     - `nearest_existing_dir`：從 `os.path.abspath(path_str)` 向上尋找第一個存在路徑，目錄或指向目錄之符號連結取 `os.path.realpath(cur)`，檔案或斷裂符號連結取父目錄 `os.path.realpath(os.path.dirname(cur))`。
     - `is_case_insensitive_fs`：方法 A 沿同 `st_dev` 掛載點向上找含 ASCII 字母之區段，以 `swapcase()` 測試 `os.path.samefile`；方法 B 若祖先區段皆無 ASCII 字母，抽樣 `os.scandir(dir_path)` 最多 32 筆同 `st_dev` 項目測試大小寫別名（符號連結以 `os.lstat` 比對 `(st_dev, st_ino)`）；皆無法判定時 fail-closed 回退平台判斷。
   - 若任一目標所在掛載點為不分大小寫檔案系統，將 `cand_all`/`tel_all`（及 `check_ancestors=True` 時之 `cand_abs`/`tel_abs`）以 `.casefold()` 比對交集與祖先包含關係；`mode=direct`（`check_ancestors=False`）僅比對直接集合交集，不誤殺 `--log-dir "$RUN10"` 搭配 `--telemetry-file "$RUN10/routing-telemetry.jsonl"`。
   - 同步強化純 Bash fallback：當 `uname -s` 為 `Darwin|MINGW*|MSYS*|CYGWIN*` 時，以 `LC_ALL=C tr '[:upper:]' '[:lower:]'` 小寫化 `cand_abs`/`tel_abs` 並依 `check_ancestors` 規則比對。
2. `tests/telemetry/test_pre_audit.sh`（第 `10/10` 組新增 `10f`）：
   - 動態以 `os.path.samefile` 偵測 `$RUN10` 是否位於不分大小寫檔案系統，並完整實測：(1) 雙路徑皆不存在之大小寫別名＋`--breaker-input`＋`--task-id` 回傳 exit `2` 且零檔案建立（含 `.casefold()` 目錄掃描）；(2) 既有遙測檔大小寫別名＋`--breaker-input`＋`--record-outcome` 回傳 exit `2`、SHA-256 零變動且 `summarize --json` 正常；(3) 預期 `VERIFY_LOG` 不存在目標之 `LOGS/M1-R1-VERIFY.LOG` 回傳 exit `2` 且不建立 log 與審查包；(4) 合法不同檔名大寫 `REVIEW-PACK-UPPER.MD` 放行 exit `0` 並通過 `check-artifacts` 與 `confirm-gate`。

## R2 實測指令與結果（工作目錄 `/Users/eason/playground/workflow-rt-fix1`）

1. `/bin/bash -n teamwork-workflow/skill/scripts/pre-audit.sh tests/telemetry/test_pre_audit.sh`：exit `0`。
2. `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh tests/telemetry/test_pre_audit.sh`：exit `0`。
3. R1 反例直測（`.scratch` 合成 repo 內執行 `pre-audit.sh --output .../REVIEW-FIX1-NEVER-CREATED.JSONL --telemetry-file .../review-fix1-never-created.jsonl --breaker-input ... --task-id T-r1-b1`）：exit `2`（`Error: --output must not overlap --telemetry-file`），目標目錄零檔案建立。
4. `PYTHONDONTWRITEBYTECODE=1 PATH="/usr/bin:/bin:/usr/sbin:/sbin" /bin/bash tests/telemetry/test_pre_audit.sh`（Python 3.9.6）：exit `0`，`10` 組全過。
5. `PYTHONDONTWRITEBYTECODE=1 PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin" /bin/bash tests/telemetry/test_pre_audit.sh`（Python 3.15.2）：exit `0`，`10` 組全過。
6. `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/telemetry/run.sh`：exit `0`（`8/8` 階段全過）。
7. `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/integration/routing_telemetry/run.sh`：exit `0`（`6/6` 步驟全過）。
8. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-fix1-r2 --pattern 'test_routing_telemetry_p*.py' tests && rm -rf .scratch/test-fix1-r2`：exit `0`，`Ran 10 tests: 0 failure(s), 0 error(s), 0 skipped`。
9. `git status --porcelain --untracked-files=all` 僅見 `M teamwork-workflow/skill/scripts/pre-audit.sh` 與 `M tests/telemetry/test_pre_audit.sh`；`git diff --check` exit `0`；`find teamwork-workflow tests -name '__pycache__'` 無輸出。

## 整合者 R2 提交後實測證據（受審 SHA `690c2043e2517b9724301ed82d7609add963fd9b`）
- 提交後全套驗證日誌（雙 Python 3.9.6/3.15.2 `test_pre_audit.sh` 10/10 含 `10f`、`tests/telemetry/run.sh` 8/8、`tests/integration/routing_telemetry/run.sh`、`pending`、`triage_breaker`、`test_tw_ctx_opt_s1/s2` 25/25、`doc-size-gate`、`check-agent-neutrality`）：`/Users/eason/playground/workflow-records/routing-telemetry/verify-fix1-r2.log`
- 完整 10/10 `ac_trace.py --run` 驗收報告（無 `--cases`/`--regression`，0 skipped）：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-fix1-r2.md`
