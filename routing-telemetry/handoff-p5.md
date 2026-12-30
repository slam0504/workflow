# Handoff: routing-telemetry-p5（M7(w) 端到端整合、操作手冊與全量守門）

- Worktree：`/Users/eason/playground/workflow-rt-p5`
- Branch：`feat/routing-telemetry-p5-e2e-docs`
- Stage：`routing-telemetry-p5`（M7(w)，紅燈基線 `b954310`）
- 執行者 Git 寫入：無（staging、commit 與 push 由整合者執行）

## 完整送審範圍（`ccc36e3..HEAD`，涵蓋紅燈基線與 M7(w) 實作）

本階段送審範圍涵蓋 5 個檔案（紅燈提交 `b954310` 之 2 檔，加實作提交 `b38af76` 之 3 檔；受大小限制規範檔、`teamwork-workflow/skill/scripts/*` 與 `thresholds.json` 全階段未改動，且實作提交 `b954310..b38af76` 未改動 `docs/acceptance/*` 與 `tests/test_routing_telemetry_p*.py`）：

1. `docs/acceptance/routing-telemetry.tests.md`（紅燈提交 `b954310` 更新；本輪未動）
   - 追加 `WFRT_S05_1` 與 `WFRT_S05_2` 對應至 `tests/test_routing_telemetry_p5_bdd.py`。
2. `tests/test_routing_telemetry_p5_bdd.py`（紅燈提交 `b954310` 新增；本輪未動）
   - 驗證日常端到端閉環（`init-run.sh` → `pre-audit.sh` → `summarize --json`）三端一致、`teamwork-workflow/skill/docs/routing-telemetry.md` 契約文件、`tests/integration/routing_telemetry/run.sh`，以及文件大小、宿主中立性與 L0 分流／熔斷既有守門。
3. `teamwork-workflow/skill/docs/routing-telemetry.md`（本輪新增）
   - `routing-telemetry/1` 操作手冊。
4. `tests/integration/routing_telemetry/run.sh`（本輪新增，權限 `0755`，相容 Bash 3.2，不含 `WFRT_S\d{2}_\d+`）
   - 日常端到端閉環整合腳本。
5. `tests/telemetry/run.sh`（本輪更新）
   - 追加第 `8/8` 步執行 `/bin/bash tests/telemetry/test_pre_audit.sh`。

## M7(w) 實作變更（`b954310..HEAD`）

- **操作手冊 `teamwork-workflow/skill/docs/routing-telemetry.md`**：
  - 說明 `l0-routing-telemetry.py` 純領域層與 I/O 外層分界、`routing-telemetry/1` append-only JSONL、1 MiB（`1,048,576` B）單檔與 8 KiB（`8,192` B）單行上限、白名單去識別化，以及 35 項 `matched_risk_tags` 與 13 項 `reason_codes` 封閉列舉。
  - 明載三類事件責任與呼叫時點：`triage`（`init-run.sh --triage-input --adopted-route`）、`breaker`（`pre-audit.sh --telemetry-file --telemetry-allowed-root --breaker-input --task-id`，遵守 `2A recommend-only` 且 `executed_abort: false`，`should_trip=true` 回 exit `1` 但安全落盤不中止審查包）、`outcome`（Orchestrator 透過 `pre-audit.sh --record-outcome` 或 `l0-state-gate.py telemetry record-outcome`）。
  - 明載 `task_id` 格式規則 `^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$`（允許內部 `..`）、每任務獨立 `<run-dir>` 隔離（拒絕 `/tmp`、`/private/tmp`、`..` 與 symlink 逃逸）、`fast < standard < mcts` 全等級禁降級（含 `record-triage` 還原原始 `l0_route`）、`### 路由遙測` 四態語意（`available`／`zero`／`unavailable`／`unknown (<reason>)`＋違規 fail-closed exit `2`）與退出碼矩陣（`0`／`1`／`2`）。
  - 全檔無本機家目錄路徑與特定宿主／模型品牌字樣，通過中立性正則掃描與 `doc-size-gate.sh --ci`。
- **端到端整合腳本 `tests/integration/routing_telemetry/run.sh`**：
  - 於 `./.scratch/` 建立隔離合成 git repo、`milestones.md` 與 `run-dir`（`trap` 自動清理）。
  - 依序執行 `init-run.sh --triage-input <low_json> --adopted-route standard` → `pre-audit.sh`（帶觸發熔斷輸入，驗證 `2A recommend-only` exit `0` 與 `check-artifacts.sh review-pack`）→ `l0-state-gate.py telemetry record-outcome --result escalated` → 再跑 `pre-audit.sh` 產出 `review-pack-final.md`（exit `0` 與 `check-artifacts.sh review-pack`）→ `validate` 與 `summarize --json`（exit `0`）。
  - 以 Python 嚴格比對 `routing-telemetry.jsonl`、`review-pack-final.md`（`### 路由遙測`）與 `summarize --json` 同一快照之全部 10 項數值與布林（含 `state=available`）完全一致，並確認 `.scratch/circuit-breaker` 零 trace 副作用。
- **測試套件串接 `tests/telemetry/run.sh`**：
  - 將既有階段標記調整為 `1/8` 至 `7/8`，追加第 `8/8` 步執行 `/bin/bash tests/telemetry/test_pre_audit.sh`（回應 M5 審查建議 S2）。

## 實測驗證結果

執行環境：macOS `/bin/bash` `3.2.57(1)-release`、`ShellCheck 0.12.0`、`/usr/bin/python3` `Python 3.9.6`，全程 `PYTHONDONTWRITEBYTECODE=1`，工作目錄 `/Users/eason/playground/workflow-rt-p5`：

1. `/bin/bash -n tests/integration/routing_telemetry/run.sh tests/telemetry/run.sh`：exit `0`。
2. `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning tests/integration/routing_telemetry/run.sh tests/telemetry/run.sh`：exit `0`（零警告）。
3. `PYTHONDONTWRITEBYTECODE=1 bash tests/integration/routing_telemetry/run.sh`：exit `0`（6 步驟全過，三端快照 10 項數值與布林一致，零 trace 副作用）。
4. `PYTHONDONTWRITEBYTECODE=1 bash tests/telemetry/run.sh`：exit `0`（8 階段全過，含 `test_pre_audit.sh` 9 組測試）。
5. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-green-p5 --pattern 'test_routing_telemetry_p*.py' tests`（執行後已刪除 `.scratch/test-green-p5`）：exit `0`，`Ran 10 tests: 0 failure(s), 0 error(s), 0 skipped`。
6. `PYTHONDONTWRITEBYTECODE=1 bash workflow-qa/doc-size-gate.sh --ci`：exit `0`（9 份受控規範檔皆在上限內）。
7. `PYTHONDONTWRITEBYTECODE=1 bash workflow-qa/check-agent-neutrality.sh --ci`：exit `0`（`12 targets checked, 1 exempted by file allowlist`，且 `teamwork-workflow/skill/docs/routing-telemetry.md` 額外正則檢查 `found=0`）。
8. `PYTHONDONTWRITEBYTECODE=1 bash tests/triage/run.sh`：exit `0`（16 個單元／AST 測試＋5 項批次檢查＋`metrics/runner.py` 一致性通過）。
9. `PYTHONDONTWRITEBYTECODE=1 bash tests/breaker/run.sh`：exit `0`。
10. `PYTHONDONTWRITEBYTECODE=1 bash tests/pending/run.sh`：exit `0`（5 階段全過）。
11. `PYTHONDONTWRITEBYTECODE=1 bash tests/integration/triage_breaker/run.sh`：exit `0`（4 階段全過）。
12. 工作樹潔淨檢查：
    - `git status --porcelain --untracked-files=all` 僅含 `M tests/telemetry/run.sh`、`?? teamwork-workflow/skill/docs/routing-telemetry.md`、`?? tests/integration/routing_telemetry/run.sh`。
    - `git diff --check`：exit `0`；`tests/integration/routing_telemetry/run.sh` 權限 `-rwxr-xr-x` 且零 `WFRT_S\d{2}_\d+` 字串。

13. **R2 補齊全量回歸證據（對應 R1 阻塞）**：
    - 指令：`PYTHONDONTWRITEBYTECODE=1 bash tests/run-all.sh`（受審版本 `b38af76c2c0dd7ac60ec776ab873d99c0fd885a0`）
    - 結束碼：exit `0`
    - 摘要：`Summary: syntax (72 .sh) passed, shellcheck passed (72 scripts), 21 shell suites passed, 2 quality gates passed, bdd-acceptance tests passed, clean working tree verified.`
    - 持久完整輸出：`/Users/eason/playground/workflow-records/routing-telemetry/run-all-p5.log`

## 整合者補充（送審前固定資訊）

- 基準 SHA（`origin/feat/routing-telemetry`）：`ccc36e3779a564025b132a95f1f32ac3f6c68d1d`
- 受審 SHA（`origin/feat/routing-telemetry-p5-e2e-docs`）：`b38af76c2c0dd7ac60ec776ab873d99c0fd885a0`
- 紅燈證據：`/Users/eason/playground/workflow-records/routing-telemetry/red-p5.md`（紅燈 commit `b95431062fe7faf2a7c2eb58aef948cac87fc17a`）
- 核准紀錄：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-approval-v1.md`（v1）
- 本階段驗收報告：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p5.md（完整驗收 10/10 通過，Python 3.9.6，exit 0）`
