# 交接紀錄：tw-ctx-opt-s2-p1（r2 修正後）

- **結論**：已依 `review-p1-r1.md` 徹底修復 B1（`slice-milestone.sh` Glob／前綴交集 DP）、B2（補交綁定最新受審 SHA 之完整 `tests/run-all.sh` 全綠實測紀錄）與 S1（`memory-rag.md` 補充 MCP 隔離與 `WORKFLOW_DISABLE_MCP_ISOLATION=1` 說明），並將 `--ephemeral` 移至 `agent_codex_mcp_isolation_argv` 讓 `test-config-lib.sh` 123/123 維持相容；最新受審 SHA `7f6dee109662a91c325ebd2c5ece698895c9e449`，進入 4.4 第 2 輪獨立唯讀審查。
- **分支與基準**：
  - 階段分支：`feat/tw-ctx-opt-s2-p1-opt`（已推送至 `origin`）
  - 基準 SHA（`origin/feat/tw-ctx-opt-s2` / `tw-ctx-opt-s2-base-v1`）：`12a9166f565d8fc8fb8d91198b5f943797e84fdb`
  - 紅燈 SHA（含 `Phase: tw-ctx-opt-s2-p1`）：`eca9d9f53acd453feea3f0b30ef85ef8e2acf56c`
  - r1 受審 SHA：`8d59f74c56cd611e228345ee4e78de9eb8895c27`
  - **r2 受審 SHA**（含 `Phase: tw-ctx-opt-s2-p1`）：`7f6dee109662a91c325ebd2c5ece698895c9e449`
  - Worktree：`/Users/eason/playground/workflow-s2-p1`（工作目錄乾淨）
- **r1->r2 修正摘要（`8d59f74..7f6dee1`）**：
  - B1（`slice-milestone.sh`）：新增純 `LC_ALL=C awk` 的 `patterns_intersect` 非空交集 DP（`src/auth/` vs `src/*.sh` 命中，`scripts/*.py` vs `scripts/*.sh` 與 `src/auth/` vs `src/other/*` 排除）；`tests/test_tw_ctx_opt_s2_bdd.py` 的 `test_TWS2_S01_1_slice_milestone_constraints_filter` 末尾增補 53 行回歸斷言（零刪改既有斷言）。
  - S1（`memory-rag.md`）：於第 3 節補充 Agent 中立的 MCP 冷啟動隔離與 `WORKFLOW_DISABLE_MCP_ISOLATION=1` 行為說明（3993 <= 6000 bytes）。
  - B2 補測與契約修正（`agents.d/codex.sh`、`agents.d/claude.sh`、`lib/wf-dispatch.sh`）：執行完整 `tests/run-all.sh` 時發現 `tests/test-config-lib.sh` T8h/T8i 斷言 `agent_codex_readonly_argv` 精確輸出不含 `--ephemeral`，已將 `--ephemeral` 移至 `agent_codex_mcp_isolation_argv`（由 `wf-dispatch.sh` 統一傳入 `$RAG_ACTIVE`、`$AC_ACTIVE`、`${WORKFLOW_DISABLE_MCP_ISOLATION:-0}`），維持 `test-config-lib.sh` 123/123 與 `TWS2_S02_1` 雙重相容。
- **驗證與 BDD 證據（均綁定 `7f6dee109662a91c325ebd2c5ece698895c9e449`）**：
  - 核准紀錄：`tw-ctx-opt-s2/acceptance-approval-v1.md`（`--verify-chain` 通過）
  - 紅燈證據：`tw-ctx-opt-s2/red-p1.md`（10 個新增案例真實紅燈）
  - r2 完整 BDD 驗收：`tw-ctx-opt-s2/acceptance-run-p1-r2.md`（11/11 必驗案例通過；紅燈後僅於 `tests/test_tw_ctx_opt_s2_bdd.py` 增補 53 行回歸斷言，無削弱）
  - r2 全套驗證完整紀錄：`tw-ctx-opt-s2/run-all-p1-r2.log`（`HEAD=7f6dee109662a91c325ebd2c5ece698895c9e449`、`EXIT=0`；含 47 `.sh` `bash -n`、`shellcheck -S warning` 47 scripts、全部 17 組 shell test suites、2 項品質門禁、267 + 38 Python unittests 與乾淨工作樹檢查）。
- **下一步**：由整合者呼叫 `invoke-reviewer.sh` 執行 p1 r2 獨立唯讀審查。
