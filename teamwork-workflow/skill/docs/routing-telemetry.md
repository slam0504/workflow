# L0 路由遙測操作手冊（`routing-telemetry/1`）

本文件規範 `teamwork-workflow` 動態分流（`l0-triage.py`）與連敗熔斷（`l0-circuit-breaker.py`）整合至日常任務流程的資料契約、責任分工、路徑隔離與退出碼語意。所有腳本採宿主中立設計，不綁定特定宿主或模型品牌，執行碼以 Python 3.9+ 標準函式庫與 Bash 3.2 實作。

---

## 1. 架構與 Schema 契約（`routing-telemetry/1`）

### 1.1 分層與模組邊界

- **純領域層（`teamwork-workflow/skill/scripts/l0-routing-telemetry.py`）**：零 I/O 匯入，包含 `validate_event`、`check_no_downgrade`、`summarize_events`、`build_triage_event`、`build_breaker_event`、`build_outcome_event`。
- **CLI 與 I/O 外層**：經 `teamwork-workflow/skill/scripts/l0-state-gate.py telemetry <subcommand>` 轉發，實作路徑隔離、`dir_fd` + `O_NOFOLLOW` 防護與 `flock` 持鎖 `O_APPEND` 落盤（先驗後寫，失敗時原檔位元組零變動）。

### 1.2 JSONL 格式與大小上限

- 檔案為 UTF-8 append-only JSONL，一行一筆 JSON 物件，拒絕重複鍵、`NaN` 與 `Infinity`。
- **單檔上限**：`1 MiB`（`1,048,576` bytes）。
- **單行上限**：`8 KiB`（`8,192` bytes）。
- 寫入超限一律 fail-closed 回傳 exit `2` 且不寫入；讀取超限時 `validate` 回 exit `2`，`summarize` 回傳 `state: "unknown"`（`reason: "file_too_large"` 或 `"line_too_large"`）與 exit `2`。

### 1.3 白名單去識別化與封閉列舉

| 欄位分類 | 允許鍵名與值域 |
|---|---|
| 共通欄位（必填） | `schema`（固定 `"routing-telemetry/1"`）、`event_type`（`triage\|breaker\|outcome`）、`task_id`、`ts`（UTC ISO-8601，`Z` 或 `+00:00`） |
| `triage` 專屬 | `features`（`changed_files_count`、`cross_module_edges`、`similar_failure_count`、`spec_ambiguity`、`coverage_gap`、`matched_risk_tags`）、`score`、`risk_level`（`low\|medium\|high`）、`l0_route`、`adopted_route`（皆 `fast\|standard\|mcts`） |
| `breaker` 專屬 | `state`（`closed\|open\|half-open`）、`should_trip`（bool）、`recommended_action`（`continue\|abort_replan\|escalate_mcts`）、`executed_abort`（必為 `false`）、`consecutive_failures`（int >= 0）、`reason_codes`（陣列） |
| `outcome` 專屬 | `result`（`passed\|failed\|reworked\|escalated`） |

- **白名單去識別化**：禁止任何白名單以外的鍵（如 `prompt`、`code`、`diff`、`path`、`text`、`token`、`secret`），且全事件字串值禁止控制字元、Windows 磁碟機前綴、`..`（`task_id` 內部 `..` 除外）以及本機個人家目錄與 `/etc/`、`/tmp/`、`/private/tmp/` 等絕對路徑樣式。
- **35 項風險標籤封閉列舉（`matched_risk_tags`）**：與 `l0-triage.py` `HARD_RISK_TAGS` 同步：
  - 金流（6）：`payment`、`billing`、`finance`、`financial`、`transaction`、`金流`
  - 權限（9）：`auth`、`authz`、`authn`、`permission`、`rbac`、`acl`、`privilege`、`security_boundary`、`權限`
  - 批次刪除（6）：`batch_delete`、`bulk_delete`、`mass_delete`、`truncate`、`drop_table`、`批次刪除`
  - 不可逆資料異動（7）：`irreversible_data_change`、`irreversible_data_mutation`、`irreversible_migration`、`destructive_migration`、`schema_drop`、`data_wipe`、`不可逆資料異動`
  - L0 閘門（7）：`l0_gate`、`l0_gates`、`l0_redline`、`l0_state_gate`、`l0_audit_gate`、`l0_閘門`、`l0閘門`
- **13 項熔斷原因代碼封閉列舉（`reason_codes`）**：與 `l0-circuit-breaker.py` 同步，未觸發時為 `[]`：
  - `consecutive_failures_threshold_reached`、`scope_out_of_bounds`、`half_open_probe_failed`、`circuit_already_open`、`absolute_path_forbidden`、`path_traversal_escape`、`invalid_path_type`、`invalid_empty_path`、`invalid_nul_byte`、`invalid_control_char`、`invalid_path`、`missing_observation`、`empty_sample`。

---

## 2. 三類事件之責任角色與呼叫時點

| 事件 | 責任角色／入口 | 呼叫時點 | 實務指令與關鍵行為 |
|---|---|---|---|
| `triage` | `init-run.sh` | 任務初始化階段 | `init-run.sh --triage-input <json> [--adopted-route <fast\|standard\|mcts>] <run-dir> <topic-slug> [repo]`；以 `task_id=<topic-slug>` 寫入 `<run-dir>/routing-telemetry.jsonl`。未傳 `--triage-input` 時維持原行為，不建空檔；驗證失敗回非 `0` 且不留半成品。 |
| `breaker` | `pre-audit.sh` | 審查包產出前 | `pre-audit.sh ... --telemetry-file <run-dir>/routing-telemetry.jsonl --telemetry-allowed-root <run-dir> --breaker-input <json> --task-id <id>`；遵守 **2A recommend-only**（`executed_abort: false`）。若 `should_trip=true`，`record-breaker` 落盤後回 exit `1`，`pre-audit.sh` 驗核 `should_trip=true` 且 `executed_abort=false` 後不中止審查包，整體仍可回 exit `0`（除非另有硬阻塞）。評估採純領域函式，不在 `.scratch/circuit-breaker/` 產生 trace 副作用。 |
| `outcome` | Orchestrator | 里程碑結案、重做或升級時 | 透過 `pre-audit.sh --record-outcome <passed\|failed\|reworked\|escalated>`（需同時傳 `--telemetry-file` 與 `--task-id`），或直接呼叫 `l0-state-gate.py telemetry record-outcome --task-id <id> --result <result> --allowed-root <run-dir> --file <run-dir>/routing-telemetry.jsonl`。 |

---

## 3. `task_id` 規則與每任務 `<run-dir>` 隔離

### 3.1 `task_id` 格式規則

- 須完全符合正規表示式：`^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$`（即任務 topic）。
- 允許內部連續雙點（如 `a..b`），但禁止以 `.` 開頭、空白、`/`、`\`、控制字元與路徑特徵；`task_id` 驗證與檔案系統路徑穿越檢查彼此分離。

### 3.2 每任務獨立 `<run-dir>` 隔離原則

- 每個任務獨立寫入 `<run-dir>/routing-telemetry.jsonl`，避免跨任務混寫。
- 寫入與讀取端必須受 `--allowed-root <run-dir>` 約束（CLI 省略 `--allowed-root` 時預設 `<repo>/.scratch`；`pre-audit.sh` 僅於呼叫端明確提供 `--telemetry-allowed-root` 時才傳遞 `--allowed-root`，絕不自動放寬）。
- 嚴格拒絕 `/tmp`、`/private/tmp`、`/`、`..` 路徑穿越、反斜線、NUL／控制字元，以及父目錄鏈與目標檔案上的 symlink 逃逸（底層全程使用 `dir_fd` + `O_NOFOLLOW`；僅允許 macOS 系統層 `/var` 至 `/private/var` 正規化）。

---

## 4. 全等級禁降級紅線與 `### 路由遙測` 四態語意

### 4.1 全等級禁降級紅線（`fast < standard < mcts`）

- 路由等級嚴格單調遞增：`fast (0) < standard (1) < mcts (2)`。
- 任何 `adopted_route < l0_route`（`mcts -> standard`、`mcts -> fast`、`standard -> fast`）於寫入或驗證階段一律 **fail-closed exit `2`**，且目標檔案零異動。
- `record-triage` 會以 `l0-triage.py` `evaluate_triage` 重新求值，並對預先評估結果還原 `factors.upgraded_from_route or route` 作為真實未升級之 `l0_route`，禁止以 `force_route` 覆寫低報原始建議路由。

### 4.2 審查包 `### 路由遙測` 四態語意（位於 `<<<審查包結束>>>` 前）

| 狀態 | 觸發條件 | `pre-audit.sh` 行為 | exit |
|---|---|---|---|
| `available` | 遙測檔有效且含 `>= 1` 筆事件 | 嵌入 11 項統計與分佈快照，通過 `check-artifacts.sh review-pack` | `0`（無其他硬阻塞時） |
| `zero` | 遙測檔有效且為空（0 筆事件） | 嵌入 `state: zero` 與全 `0` 計數（`executed_abort_all_false: true`） | `0`（無其他硬阻塞時） |
| `unavailable` | 未傳 `--telemetry-file`，或指定檔案不存在 | 嵌入 `- state: unavailable`，不建空檔 | `0`（無其他硬阻塞時） |
| `unknown (<reason>)` | 內部探測失敗（如 `missing_state_gate`、`python_unavailable`） | 降級標示 `unknown (<reason>)`，不覆寫既有硬阻塞 | `0`（除非另有硬阻塞） |
| 明確指定但違規 | 檔案毀損、越界、symlink、超限、含降級或 `executed_abort=true`，或寫入失敗 | 寫入 `[硬阻塞:路由遙測違規]`（或熔斷／結果寫入失敗硬阻塞）並標 `unknown (<reason>)` | `2`（fail-closed） |

---

## 5. 退出碼矩陣（`0` / `1` / `2`）

| 指令／入口 | `0` | `1` | `2` |
|---|---|---|---|
| `l0-state-gate.py telemetry validate` | 檔案存在且全數事件通過驗證 | — | 缺檔、JSON／schema 違規、降級、`executed_abort!=false`、路徑／symlink 越界、超限、參數錯 |
| `l0-state-gate.py telemetry summarize --json` | `available`、`zero` 或檔案不存在（`unavailable`） | — | 檔案毀損、越界、symlink、超限、參數錯（輸出 `state: "unknown"`） |
| `l0-state-gate.py telemetry record-triage` | 評估並成功寫入 `triage` 事件 | — | 輸入違規、降級請求、路徑／symlink 越界、超限、參數錯（零異動） |
| `l0-state-gate.py telemetry record-breaker` | 成功寫入且 `should_trip=false`（`executed_abort=false`） | 成功落盤且 `should_trip=true`（`2A recommend-only`，`executed_abort=false`） | 輸入違規、路徑／symlink 越界、超限、參數錯（零異動） |
| `l0-state-gate.py telemetry record-outcome` | 成功寫入 `outcome` 事件 | — | 非法 `task_id`／`result`、路徑／symlink 越界、超限、參數錯（零異動） |
| `init-run.sh` | 初始化完成（含選填 `triage` 寫入成功） | 缺必要位置參數或未知旗標 | `--triage-input`／`--adopted-route` 參數缺漏、降級、路徑越界或寫入失敗 |
| `pre-audit.sh` | 前置檢查與遙測通過（含 `should_trip=true` 非中止） | 參數或里程碑解析錯誤 | 既有硬阻塞，或明確指定之遙測毀損／越界／違規／寫入失敗 |
