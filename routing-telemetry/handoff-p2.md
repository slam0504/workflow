# Handoff: routing-telemetry-p2（M3 遙測寫入 CLI 與路徑隔離）

- Worktree：`/Users/eason/playground/workflow-rt-p2`
- Branch：`feat/routing-telemetry-p2-write-cli`
- Stage：`routing-telemetry-p2`（M3 高風險切片，紅燈基線 `589e143`）
- 執行者 Git 寫入：無（staging、commit 與 push 由整合者執行）

## 完整送審差異範圍（`254048f..HEAD`，已完成提交推送）

本階段完整送審範圍涵蓋 7 檔（紅燈提交 `589e143` 之 2 檔，加本輪 M3 實作與測試 5 檔）：

1. `docs/acceptance/routing-telemetry.tests.md`（紅燈提交 `589e143` 更新；本輪未動）
   - 追加 `WFRT_S02_1` 與 `WFRT_S02_2` 對應至 `tests/test_routing_telemetry_p2_bdd.py`。
2. `tests/test_routing_telemetry_p2_bdd.py`（紅燈提交 `589e143` 新增；本輪未動）
   - `WFRT_S02_1`（三類寫入、`force_route` 原始建議還原、熔斷無 trace 副作用、統計一致性）與 `WFRT_S02_2`（路徑穿越／`/tmp`／symlink／超限／降級／非白名單鍵拒絕）BDD 驗收測試。
3. `teamwork-workflow/skill/scripts/l0-routing-telemetry.py`（本輪修改）
   - 新增純領域輔助函式、`record-triage`／`record-breaker`／`record-outcome` 三個寫入子命令、`dir_fd` + `O_NOFOLLOW` 目錄鏈防護與原子 `O_APPEND` 寫入。
4. `tests/telemetry/test_record.py`（本輪新增，R2 擴充至 10 項）
   - 驗證三類寫入、預先評估單筆輸出、`risk_tags` 過濾、熔斷原因去後綴與零 trace 副作用、近 1 MiB／8 KiB 寫前攔截、Python 3.9 `RecursionError` 處理，以及缺尾換行安全補齊與 1 MiB 邊界零變動回歸測試。
5. `tests/telemetry/test_path_isolation.py`（本輪新增）
   - 驗證 `/tmp`、`/private/tmp`、`..`、NUL／控制字元、檔案／父目錄／`allowed_root` 本身與祖先 symlink、授權邊界外路徑之讀寫拒絕、零寫入殘留與零路徑洩漏。
6. `tests/telemetry/test_downgrade.py`（本輪新增）
   - 驗證完整 9 組路由矩陣（6 合法、3 降級）在 CLI `--adopted-route`、`force_route`、`requested_route` 與預先評估輸出路徑的攔截與原檔 SHA-256 零變動。
7. `tests/telemetry/run.sh`（本輪更新，維持 `0755`，相容 Bash 3.2）
   - 依序執行 `test_domain.py`、`test_summarize.py`、`test_record.py`、`test_path_isolation.py`、`test_downgrade.py` 與 13 項寫入／查詢 CLI 冒煙檢查。

## M3 實作變更範圍（`589e143..HEAD`）

- **純領域層隔離（`# CLI & I/O Outer Layer` 之前）**：
  - 匯入維持 `__future__`、`datetime`（補 `timezone`）、`math`、`re`、`typing`，零 I/O／OS 匯入且無 `open()` 呼叫。
  - 新增 `normalize_breaker_reason_codes`（去冒號後綴、核對 `VALID_BREAKER_REASON_CODES` 13 項封閉白名單、保序去重）、輸入鍵白名單檢查（`validate_triage_raw_input_keys`、`validate_triage_preeval_input_keys`、`validate_breaker_input_keys`），以及經 `validate_event` 驗證的 `build_triage_event`、`build_breaker_event`（`executed_abort` 恆為字面 `False`）與 `build_outcome_event`。
- **三個寫入子命令與安全不變量**：
  - `_KNOWN_COMMANDS` 擴充為 `{"validate", "summarize", "record-triage", "record-breaker", "record-outcome"}`，未辨識子命令維持 `"command": None`，錯誤訊息不洩漏本機路徑或原始參數值。
  - `record-triage`：以 `O_RDONLY | O_NOFOLLOW | O_NONBLOCK` 嚴格讀取 `--input`（一般檔、1 MiB 上限、UTF-8、拒 `NaN`/`Infinity`/重複鍵/`RecursionError`），白名單檢查頂層與預先評估 `factors` 鍵後，於外層經 `importlib.util` 載入同目錄 `l0-triage.py` 呼叫 `parse_triage_input` 與 `evaluate_triage`；以 `decision.factors.get("upgraded_from_route") or decision.route` 還原未升級之真實 `l0_route`，經 `check_no_downgrade` 攔截任何降級（exit `2`），僅寫入 6 個白名單特徵欄位。
  - `record-breaker`：嚴格核對頂層與 `events[]` 鍵白名單後，經 `importlib.util` 載入同目錄 `l0-circuit-breaker.py` 並讀取 `config/thresholds.json`，僅呼叫純領域 `parse_breaker_thresholds` 與 `evaluate_input_payload`（不呼叫 `main()` 與 `_write_negative_trace()`），對 `.scratch/circuit-breaker/` 零副作用；`BreakerFormatError` 與 `BreakerEmptySampleError` 一律 fail-closed exit `2` 不寫入；合法事件落盤後依 `should_trip` 回傳 exit `1`（觸發）或 exit `0`（未觸發）。
  - `record-outcome`：驗證 `task_id`（允許內部 `..` 如 `a..b`，拒 `..`、`.a`、`../escape`）與 `result`（`passed|failed|reworked|escalated`），安全落盤後回傳 exit `0`。
- **TOCTOU 強化 `dir_fd` + `O_NOFOLLOW` 與原子 `O_APPEND`**：
  - `read_telemetry_file` 同步捕獲 `RecursionError` 轉 `_TelemetryFormatError("invalid_json")`（Python 3.9 安全降級）。
  - 實作統一 `_open_dir_chain_nofollow`（自 `/` 逐層 `O_RDONLY | O_DIRECTORY | O_NOFOLLOW` 搭配 `dir_fd` 開啟，僅於 macOS 對系統受管 `/var` → `/private/var` 放行，macOS `ENOTDIR` 時再以 `os.lstat(..., dir_fd=cur_fd)` 區分 symlink 與非目錄，絕不豁免使用者目錄或 `.scratch` 內任何 symlink）。
  - `append_telemetry_event` 採先驗後寫：先完成事件驗證、compact UTF-8 JSON 序列化與 8 KiB／1 MiB 檢查，再安全開啟 `parent_fd`，對既有葉節點先 `os.lstat(leaf, dir_fd=parent_fd)` 確認非 symlink、一般檔且追加後不超過 1 MiB，最後以 `O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW`（`0o644`）開啟並持 `fcntl.flock(LOCK_EX)` 後再 `os.fstat` 複核才寫入完整位元組。
- **既有檔零越界與 `ac_trace.py` 規則**：
  - 未修改 `l0-triage.py`、`l0-circuit-breaker.py`、`l0-state-gate.py`、`tests/test_routing_telemetry_p*.py` 與 `docs/acceptance/*`。
  - `tests/telemetry/` 新增測試均不含 `WFRT_S\d{2}_\d+` 識別碼。

## R2 阻塞修正（對應 `review-p2-r1.md`）

1. **`l0-routing-telemetry.py`（`append_telemetry_event` 持鎖缺尾換行安全處理）**：
   - 開檔旗標改為 `os.O_RDWR | os.O_CREAT | os.O_APPEND | O_NOFOLLOW`（權限 `0o644`，維持 `dir_fd=parent_fd`）。
   - 於持有 `fcntl.flock(fd, fcntl.LOCK_EX)` 且 `os.fstat(fd)` 確認 `stat.S_ISREG(st.st_mode)` 後，若 `st.st_size > 0` 則以 `os.pread(fd, 1, st.st_size - 1)` 檢查最後 1 位元組；非 `b"\n"` 時設 `payload_bytes = b"\n" + line_bytes`，否則維持 `line_bytes`。
   - 再次檢查 `st.st_size + len(payload_bytes) > MAX_FILE_BYTES`，超限即拋出 `_TelemetryOversizeError("file_too_large")` 且零位元組寫入（原檔位元組不變）；保留開檔前 `os.lstat` 快速拒絕，純領域層零 I/O 隔離不變。
2. **`tests/telemetry/test_record.py`（新增 3 組真實 CLI 回歸測試，皆不含 `WFRT_S\d{2}_\d+`）**：
   - `test_record_outcome_appends_safely_when_existing_file_lacks_trailing_newline`：既有一筆合法 `outcome` JSONL 不帶尾 `\n`，執行 `record-outcome` 追加第二筆後回 exit `0`、兩筆紀錄完整保留，且 `validate` 與 `summarize --json` 皆 exit `0`、`event_count == 2`、`outcome_count == 2`。
   - `test_record_outcome_missing_trailing_newline_at_1mib_boundary_rejected_unchanged`：建立不帶尾 `\n` 且「既有大小 + 1 byte `\n` + 新行位元組 = `MAX_FILE_BYTES + 1`（1,048,577 bytes）」之合法檔，呼叫 `record-outcome` 回 exit `2`（`reason == "file_too_large"`）且原檔 SHA-256 逐位元組不變。
   - `test_record_outcome_existing_trailing_newline_appends_without_blank_line`：既有檔帶尾 `\n` 時追加不產生多餘空白行，檔案精確 2 行且 `validate`／`summarize` 通過。

## 實測驗證結果（R2 修正後）

於 `/Users/eason/playground/workflow-rt-p2` 搭配 `PYTHONDONTWRITEBYTECODE=1` 實測：

- **Python 3.9.6（`/usr/bin/python3 -B`）**：
  1. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest discover -s tests/telemetry -p "test_domain.py" -v`：exit `0`，`Ran 9 tests`（`OK`）。
  2. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest discover -s tests/telemetry -p "test_record.py" -v`：exit `0`，`Ran 10 tests`（`OK`，含 3 組新增 R2 回歸測試）。
  3. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest discover -s tests/telemetry -p "test_path_isolation.py" -v`：exit `0`，`Ran 3 tests`（`OK`）。
  4. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest discover -s tests/telemetry -p "test_downgrade.py" -v`：exit `0`，`Ran 3 tests`（`OK`）。
  5. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-r2-p2 --pattern 'test_routing_telemetry_p*.py' tests`（通過後已刪除 `.scratch/test-r2-p2`）：exit `0`，`Ran 4 tests: 0 failure(s), 0 error(s), 0 skipped`。
- **Python 3.15.2（`PATH="/opt/homebrew/bin:$PATH"`，`/opt/homebrew/bin/python3`）＋ Bash 3.2**：
  6. `PATH="/opt/homebrew/bin:$PATH" PYTHONDONTWRITEBYTECODE=1 bash tests/telemetry/run.sh`：exit `0`，35 個單元／CLI 測試（9 + 10 + 10 + 3 + 3）與 13 項冒煙檢查全過。

## 整合者補充（送審前固定資訊）

- 基準 SHA（`origin/feat/routing-telemetry`）：`254048f6a010839c19086345921afceb94702c52`
- R1 受審 SHA（`origin/feat/routing-telemetry-p2-write-cli`）：`9370ecaeb0d037aebb29fcb2c5e1fa1680102c8c`
- R2 受審 SHA（`origin/feat/routing-telemetry-p2-write-cli`）：`19a9565d7d846bf0e880112e43be9b077657fac0`
- 紅燈證據：`/Users/eason/playground/workflow-records/routing-telemetry/red-p2.md`（紅燈 commit `589e143767c46518dd9371a0c9b69f9a7cbe8c09`）
- 核准紀錄：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-approval-v1.md`（v1）
- 本階段驗收報告：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p2.md`（`--run --cases WFRT_S02_1 WFRT_S02_2` 2/2 通過，Python 3.9.6，exit 3）
