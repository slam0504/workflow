# Handoff: routing-telemetry-p4（M5 `pre-audit.sh` 串接 breaker／outcome 與審查包四態呈現）

- Worktree：`/Users/eason/playground/workflow-rt-p4`
- Branch：`feat/routing-telemetry-p4-pre-audit`
- Stage：`routing-telemetry-p4`（M5，紅燈基線 `2cefe76`）
- 執行者 Git 寫入：無（staging、commit 與 push 由整合者執行）

## 完整送審範圍（`48b7d19..HEAD`，已同步 `routing-telemetry-base-v4` 並完成提交推送）

本階段完整送審範圍涵蓋 4 個檔案（紅燈提交 `2cefe76` 之 2 檔，加本輪 M5 實作與測試 2 檔）：

1. `docs/acceptance/routing-telemetry.tests.md`（紅燈提交 `2cefe76` 更新；本輪未動）
   - 追加 `WFRT_S04_1` 與 `WFRT_S04_2` 對應至 `tests/test_routing_telemetry_p4_bdd.py`。
2. `tests/test_routing_telemetry_p4_bdd.py`（紅燈提交 `2cefe76` 新增；本輪未動）
   - 驗證 `pre-audit.sh` 省略旗標／不存在檔／觸發熔斷＋結果記錄之四態審查包、`check-artifacts.sh review-pack` 合規性、零 `.scratch/circuit-breaker` trace 副作用，以及毀損／越界／symlink／降級／`executed_abort=true` fail-closed 與 `--fixture-only` 回歸。
3. `teamwork-workflow/skill/scripts/pre-audit.sh`（本輪修改）
   - 新增 5 個選填遙測旗標、參數防呆、Step A–D 遙測探測與寫入鏈，以及審查包 `### 路由遙測` 四態呈現。
4. `tests/telemetry/test_pre_audit.sh`（本輪新增，權限 `0755`，相容 Bash 3.2，不含 `WFRT_S\d{2}_\d+` 識別碼）
   - 於 `./.scratch/` 建立合成 git repo、`milestones.md` 與 `run-dir`（`trap` 自動清理），涵蓋 9 組測試（四態、預設邊界、fail-closed 8 情境、17 組非法參數、內部探測降級、`confirm-gate` 無誤觸發與 `--fixture-only` 回歸）。

## M5 實作變更（`2cefe76..HEAD`）

- **5 個選填遙測旗標與防呆（未增 `--no-pending`，既有旗標與預設行為維持不變）**：
  - 支援 `--telemetry-file`、`--telemetry-allowed-root`、`--breaker-input`、`--task-id`、`--record-outcome` 之 `--opt val` 與 `--opt=val` 兩種形式；缺值、純空白或 `--opt --next` 吞旗標皆明確報錯並回 exit `2`。
  - 提供 `--telemetry-allowed-root` 但缺 `--telemetry-file` → exit `2`；提供 `--breaker-input` 或 `--record-outcome` 但缺 `--telemetry-file` 或 `--task-id` → exit `2`；`--record-outcome` 非 `passed|failed|reworked|escalated` 於寫前即回 exit `2`。
  - 安全邊界：僅於呼叫端明確提供 `--telemetry-allowed-root` 時才傳遞 `--allowed-root`；未傳時嚴格省略，交由 `l0-routing-telemetry.py` 執行預設 `<workflow-repo>/.scratch` 邊界，絕不代填 `dirname "$TELEMETRY_FILE"`，亦不對遙測路徑做 `abspath` 展開。
- **Step A–D 執行順序、2A recommend-only 與 fail-closed**：
  - 未傳 `--telemetry-file`：直接輸出 `- state: unavailable`，不呼叫遙測寫入、不建檔、不影響既有 exit code。
  - Step A（寫前探測）：以 `PYTHONDONTWRITEBYTECODE=1 "$py_bin" -B "$STATE_GATE" telemetry summarize --json [--allowed-root ...] --file "$TELEMETRY_FILE"` 探測。`rc == 2` 時設 `HARD_BLOCK=1`、於 `HARD_BLOCKS_FILE` 記錄 `[硬阻塞:路由遙測違規]`（僅附符合 `[a-z0-9_:-]{1,48}` 之去識別化 `reason`，零本機路徑洩漏）、跳過 Step B–D 不改動原檔並最終回 exit `2`；`rc != 0` 且 `rc != 2`（如缺少閘門腳本或非預期錯誤）降級為 `unknown (<reason>)`，不覆寫既有硬阻塞。
  - Step B（`--breaker-input`）：呼叫 `record-breaker`，`rc == 0` 與 `rc == 1`（驗核回傳 JSON 確為 `should_trip=true` 且 `executed_abort=false`）皆視為合法成功，不因熔斷推薦中止審查包；其餘皆 fail-closed（`[硬阻塞:路由遙測熔斷記錄失敗]`，exit `2`）。
  - Step C（`--record-outcome`）：呼叫 `record-outcome`，非 `0` 則 fail-closed（`[硬阻塞:路由遙測結果記錄失敗]`，exit `2`）。
  - Step D（寫後重跑 `summarize --json`）：寫入成功後重取同一快照並以 Python 嚴格驗型渲染；`rc == 2` 則 fail-closed（exit `2`）。
  - 另將 `pre-audit.sh` 末段 UTF-8 驗證改為使用 `resolve_fixture_python_bin` 搭配 `PYTHONDONTWRITEBYTECODE=1` 與 `-B`，讓腳本脫離 repo 根目錄時亦能正常執行。
- **審查包 `### 路由遙測` 四態格式與既有守門相容**：
  - 嵌於 `## 純事實清單` 內、`### 待審知識庫佇列` 之後、`## 機械檢查紅旗` 與 `<<<審查包結束>>>` 之前，一律採半形 `: `，且不含 `FAIL` 或 `[硬阻塞]` 關鍵字。
  - 已於四態皆實測通過 `check-artifacts.sh review-pack` 與 `l0-state-gate.py confirm-gate`（`review_pack_clean: true`）。

## 實測驗證結果

測試環境：macOS `/bin/bash` `3.2.57(1)-release`、`ShellCheck 0.12.0`（`/opt/homebrew/bin/shellcheck`）、`/usr/bin/python3` `Python 3.9.6`，全程設 `PYTHONDONTWRITEBYTECODE=1`，執行目錄 `/Users/eason/playground/workflow-rt-p4`：

1. `/bin/bash -n teamwork-workflow/skill/scripts/pre-audit.sh tests/telemetry/test_pre_audit.sh`：exit `0`。
2. `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh tests/telemetry/test_pre_audit.sh`：exit `0`（零警告）。
3. `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/telemetry/test_pre_audit.sh`：exit `0`（9 組測試全過，含零 `.scratch/circuit-breaker` trace 副作用與零 `__pycache__` 確認）。
4. `PYTHONDONTWRITEBYTECODE=1 /bin/bash teamwork-workflow/skill/scripts/pre-audit.sh --fixture-only`：exit `0`（triage 15 筆 + circuit-breaker 23 筆通過）。
5. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-green-p4 --pattern 'test_routing_telemetry_p4_bdd.py' tests`（通過後已刪除 `.scratch/test-green-p4`）：exit `0`，`Ran 2 tests: 0 failure(s), 0 error(s), 0 skipped`。
6. `PYTHONDONTWRITEBYTECODE=1 bash tests/pending/run.sh`：exit `0`（5 階段全過，含真實 `rag_queue.py` 與 `pre-audit.sh` 端到端整合）。
7. 額外回歸：
   - `PYTHONDONTWRITEBYTECODE=1 bash tests/integration/triage_breaker/run.sh`：exit `0`（含 `pre-audit.sh --fixture-only` 與正常越界硬阻塞回歸）。
   - `PYTHONDONTWRITEBYTECODE=1 bash tests/telemetry/run.sh`：exit `0`（35 個單元／CLI 測試與 13 項冒煙檢查全過）。
   - `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest tests/test_tw_ctx_opt_s1_bdd.py tests/test_tw_ctx_opt_s2_bdd.py`：exit `0`（`Ran 25 tests`，`OK`）。
   - （備註：`tests/test-pre-audit*.sh` 本倉不存在，既有 `pre-audit.sh` 回歸由上述 `pending/run.sh`、`triage_breaker/run.sh` 與 `test_tw_ctx_opt_s1/s2_bdd.py` 覆蓋。）
8. 工作樹潔淨檢查：
   - `git status --porcelain --untracked-files=all` 僅含 `M teamwork-workflow/skill/scripts/pre-audit.sh` 與 `?? tests/telemetry/test_pre_audit.sh`。
   - `git diff --check`：exit `0`；無 `__pycache__`，無測試 `.scratch` 殘留（僅保留既有紅燈紀錄目錄 `.scratch/ac-runs`），`tests/telemetry/test_pre_audit.sh` 確認零 `WFRT_S\d{2}_\d+` 字串。

## 整合者補充（送審前固定資訊）

- 基準 SHA（`origin/feat/routing-telemetry`）：`48b7d19eca9be42f42cfe592f7de5a6719c409b8`
- 受審 SHA（`origin/feat/routing-telemetry-p4-pre-audit`）：`0e931a6add968321c4492a78afc02e23b80314cb`
- 紅燈證據：`/Users/eason/playground/workflow-records/routing-telemetry/red-p4.md`（紅燈 commit `2cefe76fa60775bed4edb39165382f043ceced78`）
- 核准紀錄：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-approval-v1.md`（v1）
- 本階段驗收報告：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p4.md（--run --cases WFRT_S04_1 WFRT_S04_2 2/2 通過，Python 3.9.6，exit 3）`
