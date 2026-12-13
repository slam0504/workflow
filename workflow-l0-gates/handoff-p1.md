# 交接紀錄：workflow-l0-gates-p1-bdd-git-gates（p1）

- **階段**：`workflow-l0-gates-p1-bdd-git-gates`（`Phase: workflow-l0-gates-p1`）
- **Worktree**：`/Users/eason/playground/workflow-l0-p1`
- **分支**：`feat/workflow-l0-gates-p1-bdd-git-gates`
- **起點**：tag `workflow-l0-gates-base-v1`（`83d7ae1e4c760a87bcf24b1f941d25294e3feed2`）
- **紅燈 commit SHA**：`365db4b9ffb487ad5d8dd2820a1e0f59d72900dc`（`git log -1 --format='%(trailers:key=Phase,valueonly)'` 驗證輸出：`workflow-l0-gates-p1`）
- **最新 HEAD SHA**：`56c0ac3f85aea251b7a039640dab4eadf0d29bb6`
- **狀態**：實作與全套驗證完成，待整合者送審（4.4）

## 變更檔案清單（嚴格限於規劃 6 檔）

1. `bdd-acceptance/tools/ac_trace.py`（+73）：新增 `--phase <phase>` 選填旗標（僅限 `--red`，誤配 `--run`／`--diff`／`--verify-chain`／`--coverage-only` 或空白值回傳 exit `2`）；實作 `red_phase_findings()` 讀取 `HEAD` 的 `Phase` trailer，帶 `--phase` 時強制驗證唯一非空且相符（不符回傳致命 `Finding("red-phase", ...)` 與 exit `1`），不帶 `--phase` 時維持單分支向後相容（exit `0`）並於缺少唯一非空 `Phase` 時附加非致命提醒（`fatal=False`）。
2. `bdd-acceptance/skill/SKILL.md`（+5/-4，共 29,991 bytes <= 36,000 bytes）：於第 3 節步驟 4、第 7.1／7.4 節與第 9 節（4.3）載明多階段 `git-branch-workflow` 紅燈前測試 commit 須附連續 `Phase: <topic>-p<N>` trailer 並搭配 `ac_trace.py --red ... --phase <topic>-p<N>` 檢核。
3. `git-branch-workflow/skill/scripts/verify-trailers.sh`（新增，`chmod +x`，純 Bash 3.2 相容、零 heredoc／herestring）：實作三互斥唯讀模式（`--msg-file` 含一般審查／白名單免審、`--review-report` 嚴格檢核結尾 `審查結論：通過` 與受審 SHA、`--red-commit` 檢核 `Phase` trailer），符合 `exit 0/1/2` 契約（exit `2` 時 stdout 空、stderr 清楚診斷）。
4. `git-branch-workflow/skill/SKILL.md`（+11，共 15,223 bytes <= 20,000 bytes）：第 6 節第 2 點補充 `./scripts/verify-trailers.sh` 呼叫範例。
5. `tests/test_workflow_l0_gates_p1_bdd.py`（新增）：`WorkflowL0GatesP1BddTests` 5 個 BDD 驗收測試（`WFL0_S01_1..3`、`WFL0_S02_1..2`）及獨立類別 `WorkflowL0GatesP1Regressions` 2 個邊界回歸測試。
6. `docs/acceptance/workflow-l0-gates.tests.md`（+5）：追加 p1 5 列測試清單登記。

## 驗證與證據結果

- **紅燈證據**（`/Users/eason/playground/workflow-records/workflow-l0-gates/red-p1.md`）：
  - `ac_trace.py --red WFL0_S01_1 WFL0_S01_2 WFL0_S01_3 WFL0_S02_1 WFL0_S02_2` → **exit 0、`結論：通過`**、5/5 真實紅燈（`HEAD: 365db4b9ffb487ad5d8dd2820a1e0f59d72900dc`，`當時執行`）。
- **部分驗收（轉綠）**（`/Users/eason/playground/workflow-records/workflow-l0-gates/acceptance-run-p1.md`）：
  - `ac_trace.py --run --cases WFL0_S01_1 WFL0_S01_2 WFL0_S01_3 WFL0_S02_1 WFL0_S02_2 --red-evidence .../red-p1.md` → **exit 3、`結論：通過`**、必驗 5/5 通過、核准例外 0 個（`HEAD: 56c0ac3f85aea251b7a039640dab4eadf0d29bb6`）。
- **原 5 個 `test_WFL0_*` AST 未改確認**：
  - 比對 `365db4b9ffb487ad5d8dd2820a1e0f59d72900dc` 與 `56c0ac3f85aea251b7a039640dab4eadf0d29bb6` 之 `WorkflowL0GatesP1BddTests.test_WFL0_*`（5/5 方法）AST 完全一致；實作階段僅於獨立類別 `WorkflowL0GatesP1Regressions` 追加邊界回歸測試（方法名不含 `WFL0_S`）。
- **既有 `bdd-acceptance` 測試套件**：
  - `PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover bdd-acceptance/tools/tests` → **267/267 OK**。
- **雙版 Python p1 測試**：
  - `/usr/bin/python3`（Python 3.9.6）：7/7 OK。
  - `/opt/homebrew/bin/python3`（Python 3.15.2）：7/7 OK。
- **全套本機驗收（`PYTHONDONTWRITEBYTECODE=1 bash tests/run-all.sh`）**：
  - **exit 0 全套通過**：`1/6 bash -n`（53 scripts）、`2/6 shellcheck`（本機未安裝，SKIPPED 由 CI 驗證）、`3/6` 全部 20 個 shell 套件經 `tests/scan-quiet.sh` 通過、`4/6` 兩項品質守門（`doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci`）通過、`5/6` Python 套件通過（267 + 75 tests，後者含 1 筆既有 Windows-only skip）、`6/6` clean working tree 通過。
- **編碼與潔淨度**：
  - 6 個變更檔皆為 UTF-8 無 BOM、LF 換行；worktree `git status --porcelain --untracked-files=all` 為空，無殘留 `__pycache__`。
  - 紀錄檔已寫入 `/Users/eason/playground/workflow-records/workflow-l0-gates/`（`red-p1.md`、`acceptance-run-p1.md`、`handoff-p1.md`），未於紀錄 worktree 執行 `git commit`。
