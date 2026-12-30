# Milestones: routing-telemetry（雙倉：workflow + ai-agent-loop）
Plan-Audit-Status: reviewed

## 規劃總覽

- **目標**：把 `l0-triage.py` 分流與 `l0-circuit-breaker.py` 熔斷接進日常任務流程，落盤為 per-run 的 `routing-telemetry.jsonl`。`pre-audit.sh`（審查包）與 `loop-ctl.sh`（status／dashboard）再唯讀呈現。
- **紅線**：
  - `adopted_route < l0_route` 一律 exit 2。
  - `executed_abort` 恆為 `false`（2A recommend-only）。
  - 路徑限 `<run-dir>`／`.scratch/`，欄位為白名單，不存原始 prompt。
- **架構決定**：
  1. 新增獨立模組 `l0-routing-telemetry.py`，不動 `l0-triage.py`／`l0-circuit-breaker.py` 既有純領域函式，避免破壞 AST 守門測試。
  2. `l0-state-gate.py` 只在 `_FORWARDED_SUBCOMMANDS` 加入 `telemetry`。
  3. 兩倉不互相 import。`ai-agent-loop` 自帶唯讀解析，並以跨倉 drift 測試保證與 `workflow summarize` 同口徑。
  4. 日常入口產生三類事件：
     - `init-run.sh` 產生 triage。
     - `pre-audit.sh` 產生 breaker，並可選產生 outcome。
     - Orchestrator 在結案、重做或升級時呼叫 `record-outcome`。
- **Clean Architecture 分層**（`l0-routing-telemetry.py`）：
  - Domain（純函式、零 I/O）：`validate_event`、`check_no_downgrade`、`summarize_events`。
  - Use Case：`record_triage`、`record_breaker`、`record_outcome`、`validate_file`、`summarize_file`。
  - Outer（CLI、檔案 I/O、路徑隔離）：放在 `# CLI & I/O Outer Layer` 標記之後。依賴只由外向內。
- **DDD 邊界**：
  - Context A「路由遙測（workflow）」是寫入與不變條件的唯一擁有者。
  - Context B「唯讀彙整（ai-agent-loop）」只讀、只彙整。
  - 兩者以 `routing-telemetry/1` 契約相接。
- **BDD 前綴**：workflow 用 `WFRT`，ai-agent-loop 用 `AALRT`。
- **驗證狀態**（本規劃階段未執行任何測試）：
  - 已確認存在：`workflow/bdd-acceptance/tools/ac_trace.py`，旗標含 `--run --red --spec --approval --manifest --tests --cmd --red-evidence`。
  - 已確認存在：`workflow/workflow-qa/check-agent-neutrality.sh`、`workflow/workflow-qa/doc-size-gate.sh`、`workflow/tests/run-all.sh`。
  - 新測試（`tests/telemetry/*`、`tests/test_routing_telemetry_*.sh`）待各里程碑建立，目前皆未驗證。
  - 其餘行號與介面細節取自 context-map，本次未重讀。
  - 待 Builder 先 Grep 確認：`parse_triage_input` 的 features 鍵集；`l0-circuit-breaker.py` 是否可不寫 trace 或可指定輸出路徑。

## 介面契約與共用規範

### 事件 schema `routing-telemetry/1`（JSONL，一行一事件，append-only）

| 共通欄位 | 規則 |
|---|---|
| `schema` | 固定 `"routing-telemetry/1"` |
| `event_type` | `triage` \| `breaker` \| `outcome` |
| `task_id` | `^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$`（即 topic） |
| `ts` | UTC ISO8601 |

| 事件 | 專屬欄位（其餘一律拒絕） |
|---|---|
| `triage` | `features`（僅數值／布林／列舉，鍵取自 triage 輸入解析的白名單）、`score`、`risk_level`（`low\|medium\|high`）、`l0_route`、`adopted_route`（皆 `fast\|standard\|mcts`） |
| `breaker` | `state`、`should_trip`、`recommended_action`（`continue\|abort_replan\|escalate_mcts`）、`executed_abort`（必為 `false`）、`consecutive_failures`、`reason_codes`（列舉白名單） |
| `outcome` | `result`（`passed\|failed\|reworked\|escalated`） |

- 白名單外的鍵（含 `prompt`、`code`、`path`、`text`）一律 exit 2。
- 字串值含 `/Users/`、`/home/` 或絕對路徑特徵者一律 exit 2。

### `l0-routing-telemetry.py` CLI（經 `l0-state-gate.py telemetry <sub>` 轉發）

- `record-triage --input <json> [--adopted-route R] --task-id ID --allowed-root DIR --file F`
  - 以純領域 `evaluate_triage` 對原始輸入計算 `l0_route`、`score`、`risk_level`。
  - `adopted_route` 預設等於 `l0_route`，低於 `l0_route` 則 exit 2。
  - 若支援讀 triage 單筆輸出，須還原 `factors.upgraded_from_route or route` 作為原始路由。
- `record-breaker --input <json> --task-id ID --allowed-root DIR --file F`
  - 評估熔斷並寫入 `executed_abort=false`。
- `record-outcome --task-id ID --result R --allowed-root DIR --file F`
- `validate --allowed-root DIR --file F`
- `summarize --json --allowed-root DIR --file F`

### 退出碼

| 碼 | 意義 |
|---|---|
| `0` | 成功 |
| `1` | 閘門不通過。`validate` 檢出違規；或 `record-breaker` 判定 `should_trip=true`（已成功落盤）。 |
| `2` | CLI 用法錯誤、非法 JSON、schema／白名單違規、降級、`executed_abort!=false`、路徑／symlink 越界、超過大小上限。一律不修改檔案。 |

### 路徑與大小

- `--allowed-root` 預設 `<workflow-repo>/.scratch`。`init-run.sh`／`pre-audit.sh` 傳入 `<run-dir>`。
- `--file` 解析後必須嚴格落在 allowed-root 內。拒絕 `/tmp`、`/private/tmp`、`..`、NUL，以及父目錄或檔案 symlink 逃逸。
- 單檔 1 MiB、單行 8 KiB。
  - 寫入超限：exit 2，不寫。
  - 讀取超限：回 `unknown (file_too_large)`。
- 每個任務一份獨立的 `<run-dir>/routing-telemetry.jsonl`。

### `summarize --json` 口徑

| 欄位 | 說明 |
|---|---|
| `event_count` | 所有事件數，重試如實累計 |
| `task_count` | 不重複 `task_id` 數 |
| `triage_count` | triage 事件數 |
| `breaker_event_count` | breaker 事件數 |
| `outcome_count` | outcome 事件數 |
| `l0_route_distribution` | L0 路由分佈 |
| `adopted_route_distribution` | 採用路由分佈 |
| `breaker_recommend_count` | `recommended_action != continue` 的事件數 |
| `downgrade_violations` | 降級違規數，必為 0 |
| `executed_abort_all_false` | 是否全部 `executed_abort=false` |

### 日常流程旗標（皆選填，未傳＝完全向後相容）

| 腳本 | 新旗標 |
|---|---|
| `init-run.sh` | `--triage-input <json>`、`--adopted-route <r>`（task_id＝topic，須通過格式驗證） |
| `pre-audit.sh` | `--telemetry-file`、`--telemetry-allowed-root`、`--breaker-input`、`--task-id`、`--record-outcome <result>` |

`pre-audit.sh` 既有旗標不得更動，且不新增 `--no-pending`。

### 審查包 `### 路由遙測`

位置在 `<<<審查包結束>>>` 之前，狀態為四態：

| 狀態 | 條件 | exit |
|---|---|---|
| `available` | 檔案有效 | 0 |
| `unavailable` | 未指定，或指定檔不存在 | 0 |
| `unknown (<reason>)` | 內部探測失敗（reason ≤48 字） | 0 |
| fail-closed | 明確指定但毀損、越界、含降級或 `executed_abort=true` | 2 |

### ai-agent-loop 唯讀彙整

- 新增旗標 `--routing-telemetry <file>`、`--routing-telemetry-root <dir>`，以及環境變數 `LOOP_CTL_ROUTING_TELEMETRY`、`LOOP_CTL_ROUTING_TELEMETRY_ROOT`。
- `status`／`dashboard` JSON 新增加性鍵 `routing_telemetry`：`{state, event_count, task_count, l0_route_distribution, adopted_route_distribution, breaker_recommend_count, downgrade_violations, executed_abort_all_false, reason}`。
- `state` ∈ `available|unavailable|unknown|standalone`。非 `available` 時所有數值欄為 `null`，不得顯示為 `0`。
- 讀取沿用 `_probe_calibration_telemetry` 模式：`O_RDONLY|O_NOFOLLOW`、1 MiB 上限。輸出經 `sanitize_payload` 遮蔽本機路徑。
- 既有 `loop-status/1`、`loop-dashboard/1` 的鍵不得移除或改義。

### 跨倉與流程規範

- 兩倉各自獨立 `git-branch-workflow` 分支與 worktree，各自審查與合併。
  - workflow 倉：`feat/routing-telemetry`，BDD 規格與核准紀錄放 `workflow-records` 分支。
  - ai-agent-loop 倉：`feat/routing-telemetry`，核准紀錄位置於 M1 定案並記錄。
- 跨倉整合測試以顯式 `--workflow-root` 或 `LOOP_CTL_WORKFLOW_ROOT`／`WORKFLOW_HOME` 取得另一倉路徑，不寫死絕對路徑。
- Python 3.9+ 純標準函式庫，一律用 `-B`／`PYTHONDONTWRITEBYTECODE=1`。Shell 相容 Bash 3.2。
- 暫存一律放 `./.scratch/`。
- `ac_trace.py` 呼叫範本（禁止無參數 `--run`）：
  `python3 -B bdd-acceptance/tools/ac_trace.py --run --spec <spec.md> --approval <approval-record> --manifest <x.tests.md> --tests <tests-dir> --cmd "<測試指令>"`
- 紅燈證據：`--red <IDs> --red-evidence <path>`。

## 里程碑清單

### M1: 雙倉 BDD 規格、測試清單與紅燈證據

- **目標**：核准行為規格（WFRT／AALRT），建立會失敗的測試骨架並留存紅燈證據。
- **前置依賴**：無。
- **子任務**：
  - [ ] 撰寫 `workflow/docs/acceptance/routing-telemetry.md`，涵蓋降級拒絕、`executed_abort`、路徑逃逸、白名單、1 MiB／8 KiB 上限、四態、端到端。
  - [ ] 撰寫 `routing-telemetry.tests.md` 與 `tests/telemetry/features/routing_telemetry.feature`（含 `@bdd-scenario`）。
  - [ ] 撰寫 `ai-agent-loop/docs/acceptance/routing-telemetry.md` 與 `.tests.md`（`AALRT-*`）。
  - [ ] 建立兩倉失敗中的測試骨架，只斷言契約，產品碼尚未存在。
  - [ ] 取得使用者核准並記錄核准紀錄路徑。
  - [ ] 以 `ac_trace.py --red` 留存紅燈證據。
- **允許修改檔案**：
  - workflow：`docs/acceptance/routing-telemetry.md`、`docs/acceptance/routing-telemetry.tests.md`、`tests/telemetry/features/*.feature`、`tests/telemetry/test_*.py`（骨架）、`tests/telemetry/run.sh`。
  - ai-agent-loop：`docs/acceptance/routing-telemetry.md`、`docs/acceptance/routing-telemetry.tests.md`、`tests/test_routing_telemetry_loopctl.sh`（骨架）。
- **禁止修改檔案**：所有產品執行碼（`scripts/*`、`teamwork-workflow/skill/scripts/*`）、`thresholds.json`、`SKILL.md`、`artifacts.md`、`roles.md`。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `cd workflow && python3 -B bdd-acceptance/tools/ac_trace.py --red <WFRT-IDs> --red-evidence <path> --spec docs/acceptance/routing-telemetry.md --approval <approval-record> --manifest docs/acceptance/routing-telemetry.tests.md --tests tests/telemetry`
  - `cd workflow && bash tests/telemetry/run.sh`（預期非 0，作為紅燈證據）
  - `bash ai-agent-loop/tests/test_routing_telemetry_loopctl.sh`（預期非 0）
- **對應驗收標準**：AC-1、AC-2、AC-3、AC-4（規格層）。

### M2: 遙測純領域與唯讀查詢（Domain、validate、summarize）

- **目標**：實作零 I/O 的領域邏輯與唯讀 CLI，並接上 gate 轉發。
- **前置依賴**：M1。
- **子任務**：
  - [ ] 新增 `l0-routing-telemetry.py` Domain 區：`validate_event`、`check_no_downgrade`（`fast<standard<mcts`）、`summarize_events`。
  - [ ] 實作 `validate`、`summarize --json` 的 CLI 與讀取：1 MiB 上限、`O_NOFOLLOW`、`unknown (file_too_large)`。
  - [ ] `l0-state-gate.py` 的 `_FORWARDED_SUBCOMMANDS` 加入 `telemetry`，並補 `--help` subparser。
  - [ ] 新增 AST 測試，確認 Domain 區無 I/O 匯入。
  - [ ] 退出碼 0／1／2 對照契約。
- **允許修改檔案**：
  - `workflow/teamwork-workflow/skill/scripts/l0-routing-telemetry.py`（新）
  - `workflow/teamwork-workflow/skill/scripts/l0-state-gate.py`（僅轉發表與 parser）
  - `workflow/tests/telemetry/test_domain.py`、`test_summarize.py`（新）
- **禁止修改檔案**：`l0-triage.py`、`l0-circuit-breaker.py`、`pre-audit*.sh`、`init-run.sh`、`workflow-common.sh`、`thresholds.json`、受大小限制的規範檔、`ai-agent-loop/**`。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  - `cd workflow && PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tests/telemetry -p "test_domain.py" -v`
  - `cd workflow && PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tests/telemetry -p "test_summarize.py" -v`
  - `cd workflow && PYTHONDONTWRITEBYTECODE=1 bash tests/triage/run.sh && bash tests/breaker/run.sh`（既有 AST 守門不得壞）
  - `cd workflow && python3 -B bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/routing-telemetry.md --approval <approval-record> --manifest docs/acceptance/routing-telemetry.tests.md --tests tests/telemetry --cmd "bash tests/telemetry/run.sh"`
- **對應驗收標準**：AC-1（驗證與統計）、AC-4。

### M3: 高風險切片——遙測寫入與路徑隔離（record-*）

- **目標**：實作會落盤的 `record-triage|breaker|outcome`，並做 fail-closed 路徑防護。因涉及落盤與降級攔截，獨立成專屬里程碑。
- **前置依賴**：M2。
- **子任務**：
  - [ ] `record-triage`：以純領域 `evaluate_triage` 求原始 `l0_route`，比對 `--adopted-route`，降級則 exit 2。
  - [ ] `record-breaker`：呼叫 `l0-circuit-breaker.py` 評估。先 Grep 確認 trace 寫入行為，避免寫到 allowed-root 之外；`executed_abort=false`；`should_trip=true` 時落盤後 exit 1。
  - [ ] `record-outcome`：`result` 列舉驗證。
  - [ ] 路徑隔離：拒絕 `/tmp`、`/private/tmp`、`..`、NUL、父目錄與檔案 symlink；寫入前檢查 1 MiB／8 KiB。
  - [ ] 非白名單欄位、原始 prompt、本機路徑一律 exit 2，且檔案內容不變（測試以雜湊比對）。
  - [ ] 先驗證後 `O_APPEND` 寫入。
- **允許修改檔案**：`l0-routing-telemetry.py`（Use Case 與 Outer 區）、`workflow/tests/telemetry/test_record.py`、`test_path_isolation.py`、`test_downgrade.py`（新）。
- **禁止修改檔案**：`l0-triage.py`、`l0-circuit-breaker.py`、`l0-state-gate.py`、`pre-audit*.sh`、`init-run.sh`、`ai-agent-loop/**`。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  - `cd workflow && PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tests/telemetry -p "test_record.py" -v`
  - `cd workflow && PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tests/telemetry -p "test_path_isolation.py" -v`
  - `cd workflow && PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tests/telemetry -p "test_downgrade.py" -v`
  - `cd workflow && bash tests/integration/triage_breaker/run.sh`
  - `cd workflow && python3 -B bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/routing-telemetry.md --approval <approval-record> --manifest docs/acceptance/routing-telemetry.tests.md --tests tests/telemetry --cmd "bash tests/telemetry/run.sh"`
- **對應驗收標準**：AC-1。

### M4: init-run.sh 串接 triage 事件

- **目標**：`init-run.sh` 以選填旗標產生 triage 事件，未傳旗標時行為完全不變。
- **前置依賴**：M3。
- **子任務**：
  - [ ] 新增 `--triage-input`、`--adopted-route`。
  - [ ] 傳入時以 `task_id=<topic>` 呼叫 `l0-state-gate.py telemetry record-triage --allowed-root <run-dir> --file <run-dir>/routing-telemetry.jsonl`。
  - [ ] 降級或格式錯誤時 `init-run.sh` 非 0，且不留半成品遙測。
  - [ ] 回歸：無新旗標時產物與既有測試一致。
- **允許修改檔案**：`workflow/teamwork-workflow/skill/scripts/init-run.sh`、`workflow/tests/telemetry/test_init_run.sh`（新）。
- **禁止修改檔案**：`l0-*.py`、`pre-audit*.sh`、`check-artifacts.sh`、`workflow-common.sh`、`SKILL.md`、`artifacts.md`、`roles.md`、`ai-agent-loop/**`。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `cd workflow && bash tests/telemetry/test_init_run.sh`
  - `cd workflow && bash tests/run-all.sh`
  - `cd workflow && python3 -B bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/routing-telemetry.md --approval <approval-record> --manifest docs/acceptance/routing-telemetry.tests.md --tests tests/telemetry --cmd "bash tests/telemetry/run.sh"`
- **對應驗收標準**：AC-1、AC-2（入口串接）、AC-4。

### M5: pre-audit.sh 串接 breaker／outcome 與審查包摘要

- **目標**：`pre-audit.sh` 寫入 breaker 與 outcome（選填），並在審查包呈現四態 `### 路由遙測`。
- **前置依賴**：M3。可與 M4 平行（檔案不重疊）。
- **子任務**：
  - [ ] 新增 `--telemetry-file`、`--telemetry-allowed-root`、`--breaker-input`、`--task-id`、`--record-outcome`。
  - [ ] 傳入 `--breaker-input` 且有 `--telemetry-file` 時，產生審查包前先 `record-breaker`。
  - [ ] 以 `summarize --json` 嵌入 `### 路由遙測`（位於 `<<<審查包結束>>>` 前）。
  - [ ] 毀損、越界、降級、`executed_abort=true` → exit 2；未指定或檔不存在 → `unavailable` 且 exit 0。
  - [ ] 內部探測失敗退為 `unknown (<reason>)`，不改變既有硬阻塞 exit 2。
  - [ ] 確認 `check-artifacts.sh` 對含新 `###` 子節的 review-pack 仍通過。
- **允許修改檔案**：`workflow/teamwork-workflow/skill/scripts/pre-audit.sh`、`workflow/tests/telemetry/test_pre_audit.sh`（新）、`workflow/tests/telemetry/fixtures/*`（新）。
- **禁止修改檔案**：`pre-audit-pending.sh`、`l0-*.py`、`init-run.sh`、`check-artifacts.sh`、`workflow-common.sh`、`ai-agent-loop/**`。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  - `cd workflow && bash tests/telemetry/test_pre_audit.sh`
  - `cd workflow && bash teamwork-workflow/skill/scripts/pre-audit.sh --fixture-only`
  - `cd workflow && bash tests/run-all.sh && PYTHONDONTWRITEBYTECODE=1 bash tests/pending/run.sh`
  - `cd workflow && python3 -B bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/routing-telemetry.md --approval <approval-record> --manifest docs/acceptance/routing-telemetry.tests.md --tests tests/telemetry --cmd "bash tests/telemetry/run.sh"`
- **對應驗收標準**：AC-2、AC-4。

### M6: ai-agent-loop 的 loop-ctl 唯讀遙測彙整（獨立倉）

- **目標**：`status`／`dashboard` 加性顯示 `routing_telemetry`，保留 `null` 語意與 `--no-link`。
- **前置依賴**：M1（契約）。可與 M2–M5 平行，以靜態 fixture jsonl 開發。
- **子任務**：
  - [ ] 新增旗標、環境變數與 `_probe_routing_telemetry`（`O_NOFOLLOW`、1 MiB 上限、自帶白名單、降級與 `executed_abort` 檢查）。
  - [ ] 狀態對照：
    - 有效檔 → `available` 並統計。
    - 未配置或檔不存在 → `unavailable`，數值為 `null`。
    - 毀損或越界 → `unknown (<reason>)`，不阻擋其他子系統。
    - `--no-link` → `standalone`。
  - [ ] `loop_dashboard_hud.py` 以加性方式顯示，維持無 `innerHTML`、無外部 URL。
  - [ ] 輸出經路徑遮蔽，不洩漏 `/Users/`。
  - [ ] fixture 涵蓋：有效、空、毀損、symlink、降級、`executed_abort=true`。
- **允許修改檔案**（ai-agent-loop 倉）：`scripts/loop-ctl.sh`、`scripts/loop_dashboard_hud.py`、`tests/test_routing_telemetry_loopctl.sh`、`tests/fixtures/routing-telemetry/*`，以及 `tests/test_loop_ctl.sh`、`tests/test_dashboard_hud_asset.sh`、`tests/test_redline_invariants.sh`（僅新增斷言）。
- **禁止修改檔案**：`workflow/**`、`docs/daily-loop.md`、`README.md`（留 M7）、門檻同步相關檔。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  - `bash ai-agent-loop/tests/test_routing_telemetry_loopctl.sh`
  - `bash ai-agent-loop/tests/test_loop_ctl.sh`
  - `bash ai-agent-loop/tests/test_dashboard_hud_asset.sh`
  - `bash ai-agent-loop/tests/test_redline_invariants.sh`
  - `cd ai-agent-loop && python3 -B <ac_trace.py 絕對路徑> --run --spec docs/acceptance/routing-telemetry.md --approval <approval-record> --manifest docs/acceptance/routing-telemetry.tests.md --tests tests --cmd "bash tests/test_routing_telemetry_loopctl.sh"`
- **對應驗收標準**：AC-3、AC-4。

### M7: 端到端三端一致整合、文件與全量回歸

- **目標**：從真實日常入口驗證「寫入 → 審查包 → loop-ctl」三端統計一致，補操作文件，跑全量回歸。
- **前置依賴**：M4、M5、M6。
- **子任務**：
  - [ ] 整合測試：`init-run.sh --triage-input` → `pre-audit.sh --telemetry-file --breaker-input` → `l0-state-gate.py telemetry record-outcome`。再比對四處數值是否一致：
    - `routing-telemetry.jsonl`
    - `review-pack.md` 的 `### 路由遙測`
    - `loop-ctl.sh status --json`
    - `dashboard --out ... --json`
  - [ ] drift 測試：同一 fixture 下，`workflow summarize` 與 `loop-ctl` 彙整口徑相同。
  - [ ] 文件：
    - workflow 新增 `teamwork-workflow/skill/docs/routing-telemetry.md`，內容含責任角色、呼叫時點、task_id 規則、每任務獨立 run-dir。
    - ai-agent-loop 更新 `docs/daily-loop.md` 與 `README.md`。
  - [ ] 不改 `SKILL.md`／`artifacts.md`／`roles.md`，剩餘位元組分別僅 236／114／94 B，不足。
  - [ ] 跑文件大小與中立性守門，再跑兩倉全回歸。
- **允許修改檔案**：
  - workflow：`teamwork-workflow/skill/docs/routing-telemetry.md`（新）、`tests/integration/routing_telemetry/*`（新）。
  - ai-agent-loop：`docs/daily-loop.md`、`README.md`、`tests/test_routing_telemetry_e2e.sh`（新）。
- **禁止修改檔案**：產品執行碼（`workflow/teamwork-workflow/skill/scripts/*.py`、`*.sh`、`ai-agent-loop/scripts/*`）、`SKILL.md`、`artifacts.md`、`roles.md`、`thresholds.json`。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `bash workflow/tests/integration/routing_telemetry/run.sh`
  - `bash ai-agent-loop/tests/test_routing_telemetry_e2e.sh`
  - `cd workflow && bash workflow-qa/doc-size-gate.sh --ci && bash workflow-qa/check-agent-neutrality.sh --ci`
  - `bash workflow/tests/run-all.sh`
  - `PYTHONDONTWRITEBYTECODE=1 bash workflow/tests/triage/run.sh && bash workflow/tests/breaker/run.sh && bash workflow/tests/pending/run.sh && bash workflow/tests/integration/triage_breaker/run.sh`
  - `bash ai-agent-loop/tests/test_docs_architecture_contract.sh && bash ai-agent-loop/tests/test_wave1_integration.sh`
  - 兩倉各跑完整 `ac_trace.py --run`（參數同前述範本）
- **對應驗收標準**：AC-1、AC-2、AC-3、AC-4。

## 平行工作軌與風險控管

### 工作軌

| 軌 | 倉／worktree | 里程碑 | 備註 |
|---|---|---|---|
| A | workflow（`feat/routing-telemetry`） | M1(w) → M2 → M3 → M4 ∥ M5 | M4、M5 檔案不重疊，可平行 |
| B | ai-agent-loop（`feat/routing-telemetry`） | M1(a) → M6 | 只依賴契約與 fixture，可與軌 A 平行 |
| C | 兩倉整合 | M7 | 匯合點，A、B 完成後才開始 |

- M1 兩倉各自核准。
- M3 涉及落盤與降級攔截，維持專屬里程碑，不與 M2、M4、M5 合併。
- 每個里程碑由獨立 subagent 在自己的 worktree 實作，審查交給 Codex 唯讀。

### 風險與對策

1. **文件位元組上限**：不動受限規範檔，新文件放 `teamwork-workflow/skill/docs/`，M7 跑 `doc-size-gate.sh --ci`。
2. **AST 純領域守門**：新邏輯全在新模組，不碰 `l0-triage.py`／`l0-circuit-breaker.py`。M2、M3 皆重跑 triage／breaker 測試。
3. **`pre-audit.sh` 向後相容**：未傳旗標＝零變化。M5、M7 皆跑 `run-all.sh`，M5 另跑 `--fixture-only`。
4. **跨倉口徑漂移**：以 M7 drift 測試鎖定，兩倉不互相 import。
5. **`null` 與 `0` 混淆**：M6 對 `unavailable|unknown|standalone` 斷言計數為 JSON `null`。
6. **本機路徑洩漏**：寫入端拒絕路徑特徵字串，`loop-ctl` 輸出端再經 sanitize。
7. **未驗證假設**：
   - features 白名單鍵集，待 Builder Grep 確認。
   - `l0-circuit-breaker.py` 的 trace 寫入行為，待確認。
   - 兩倉核准紀錄的實際路徑，待 M1 定案。
   - 以上在完成回報前一律標為未驗證。
8. **非目標**：
   - 不呼叫付費服務。
   - 不宣稱節省成本。
   - L1 `kev-harness` 維持 shadow-only。
   - 不改 `kev-harness`、`rag-harness`、`agent-context-mcp-server`、`mcts-dual-system` 的產品碼。

## 整合者階段調整紀錄（2026-12-30）

1. **分階段 BDD 測試與清單邊界對齊（對應 R1 B4）**：
   - M1 僅於整合分支提交經使用者核准之 v1 規格（`docs/acceptance/routing-telemetry.md`，tag `routing-telemetry-base-v1`）。
   - 依 `bdd-acceptance` §3.4／§9 多階段紅燈規範，每個實作階段 `p<N>` 由紅燈提交（trailer `Phase: routing-telemetry-p<N>`）於階段分支追加對應案例列至 `docs/acceptance/routing-telemetry.tests.md`，並建立 `tests/test_routing_telemetry_p<N>_bdd.py`；因此各階段（含 M2／`p1`）允許修改檔案納入 `docs/acceptance/routing-telemetry.tests.md`、`tests/test_routing_telemetry_p<N>_bdd.py`，並同時保留本規劃書所列 `tests/telemetry/` 模組單元測試（M2：`tests/telemetry/test_domain.py`、`tests/telemetry/test_summarize.py`、`tests/telemetry/run.sh`）。
   - `ac_trace.py` 驗收指令使用標準 JUnit runner：`PYTHONDONTWRITEBYTECODE=1 python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p*.py' tests`（單階段部分驗收以 `--run --cases <IDs>` 並預期 exit 3；4.6／4.7 完整驗收不帶 `--cases` 並預期 exit 0）。
2. **列舉白名單封閉契約定案（對應 R1 B1）**：
   - `triage.features.matched_risk_tags` 僅接受 `l0-triage.py` 之 `HARD_RISK_TAGS` 正規化集合（35 項封閉列舉）。
   - `breaker.reason_codes` 僅接受 `l0-circuit-breaker.py` 之正規化原因代碼封閉列舉（13 項：`consecutive_failures_threshold_reached`、`scope_out_of_bounds`、`half_open_probe_failed`、`circuit_already_open`、`absolute_path_forbidden`、`path_traversal_escape`、`invalid_path_type`、`invalid_empty_path`、`invalid_nul_byte`、`invalid_control_char`、`invalid_path`、`missing_observation`、`empty_sample`）；未觸發時為空陣列 `[]`。
   - `task_id` 嚴格依 `^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$` 驗證（允許內部 `..` 如 `a..b`，仍拒絕以 `.` 開頭或含路徑分隔符 `/`、`\`），與檔案路徑穿越檢查分離（對應 R1 B2）。

