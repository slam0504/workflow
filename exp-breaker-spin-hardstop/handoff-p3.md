# Handoff: exp-breaker-spin-hardstop-p3（M3 invoke-auditor.sh 實戰預設開啟 3C 閘門與 wrapper 相容修正，Round 2）

結論：`exp-breaker-spin-hardstop-p3`（M3 高風險獨立切片）已完成 `review-p3-r1.md` 唯一阻塞（將向後相容 wrapper `invoke-codex-auditor.sh` 納入 `p3` 範圍並補齊 3C 閘門與證據參數轉送、恢復並強化 `selftest.sh` wrapper 成功路徑、純新增 `+158 / -0` 回歸測試）修正，部分驗收（exit `3`）與 `pre-audit.sh` Round 2（exit `0`）通過，送交第 2 輪獨立唯讀審查。

- **目前狀態**：分支 `feat/exp-breaker-spin-hardstop-p3-auditor-3c`（worktree `/Users/eason/playground/workflow-p3`），最新基準 SHA `2a65c84a582db36f1da332b65c5cb157a6725842`（`origin/feat/exp-breaker-spin-hardstop`，已合入 `p3` 允許範圍修訂），紅燈 commit `bede38c8996a9b0bdd49a061584b92cbeadd3186`，範圍同步 merge commit `895ca59`，受審頂端 SHA `d76c386854381b1fe143774d38f55d5ed2563712`（階段分支全部四筆 commit 皆具連續 `Refs: exp-breaker-spin-hardstop-plan-v1` 與 `Phase: exp-breaker-spin-hardstop-p3` trailer）。
- **已做的決定（含 R2 修正）**：
  - 回應 `review-p3-r1.md` `[阻塞 1]`：整合者依草案 4.2／4.3 於整合分支更新 `docs/plans/exp-breaker-spin-hardstop-plan.md` 將 `teamwork-workflow/skill/scripts/invoke-codex-auditor.sh` 納入 `p3` 允許範圍並以 `git merge` 同步至 `workflow-p3`；`invoke-codex-auditor.sh` 完整解析、校驗並轉送 `--slice`、`--review-pack`、`--prev-audit`、`--progress`、`--enforce-3c-gate`、`--no-enforce-3c-gate` 與 `--user-authorized`（含 `--dry-run` 與實戰 `exec` 兩條路徑）。
  - 恢復並強化測試覆蓋：`selftest.sh` 恢復 `CODEX_PROMPT_SCOPE_FILE` 經 `invoke-codex-auditor.sh --no-enforce-3c-gate` 之提示詞驗證，並新增經 `invoke-codex-auditor.sh` 提供完整五項資格（真實 commit range、clean `review-pack`、無第一層硬阻塞之 `prev-audit`、`--user-authorized`）預設實戰 3C 通過正測（零新增 heredoc）；`tests/test_exp_breaker_spin_hardstop_p3_bdd.py` 自紅燈 commit 至 `d76c386` 為純新增 `+158 / -0`（零刪除既有斷言），補齊 wrapper 正反實戰與互斥旗標驗證。
- **已驗證／未驗證**：
  - `ac_trace.py --verify-chain ../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md`：exit `0`（`結論：通過`）。
  - `ac_trace.py --run --cases EBSH_S03_1 EBSH_S03_2`（綁定 `red-p3.md`）：exit `3`（`結論：通過`，產出 `../workflow-records/exp-breaker-spin-hardstop/acceptance-run-p3.md`）。
  - `pre-audit.sh --milestone M3 --round 2 --base-ref 2a65c84a582db36f1da332b65c5cb157a6725842`（涵蓋 `test_exp_breaker_spin_hardstop_p3_bdd.py`、`test_workflow_l0_gates_p2_bdd.py`、`test_tw_ctx_opt_s2_bdd.py`、`test-entries.sh` `252/0`、`selftest.sh` `PASS=241 FAIL=0`）：exit `0`（審查包：`/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/review-pack-m3.md`）。
  - 未驗證項目：完整 10 案例 `ac_trace.py --run`（無 `--cases`）與 `>= 30` 組軌跡動態重播實驗將於 M4 完成後於 4.6 執行。
- **下一步**：執行 `invoke-reviewer.sh --round 2` 進行 `p3` 第 2 輪獨立唯讀審查，通過後 squash 合併進 `feat/exp-breaker-spin-hardstop` 並推進 `p4`（M4）。
- **環境設定**：POSIX `/bin/bash`（相容 macOS Bash 3.2）、Python 3.9+（全程 `PYTHONDONTWRITEBYTECODE=1`），零機密環境變數。
- **相關連結**：
  - 前輪審查紀錄：`/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/review-p3-r1.md`
  - 核准與驗收證據：`/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md`、`red-p3.md`、`acceptance-run-p3.md`
  - 前置機械審查包：`/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/review-pack-m3.md`
