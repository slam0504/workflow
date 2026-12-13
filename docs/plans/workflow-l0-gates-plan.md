# 實作規劃書：workflow Phase 0 L0 確定性閘門與 Phase trailer 補強（workflow-l0-gates）

- 驗收規格：`docs/acceptance/workflow-l0-gates.md`（ID 前綴：`WFL0`，v1 commit `c11c45dc2298c8b02417b790f127c281a5e5f34a`）
- 核准紀錄：`../workflow-records/workflow-l0-gates/acceptance-approval-v1.md`（已通過 `ac_trace.py --verify-chain`）
- 測試清單：`docs/acceptance/workflow-l0-gates.tests.md`
- 整合驗證指令（4.6／4.7）：
  1. `PYTHONDONTWRITEBYTECODE=1 python3 -B bdd-acceptance/tools/ac_trace.py --verify-chain ../workflow-records/workflow-l0-gates/acceptance-approval-v1.md`
  2. `PYTHONDONTWRITEBYTECODE=1 python3 -B bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/workflow-l0-gates.md --approval ../workflow-records/workflow-l0-gates/acceptance-approval-v1.md --manifest docs/acceptance/workflow-l0-gates.tests.md --tests tests --red-evidence ../workflow-records/workflow-l0-gates/red-p1.md ../workflow-records/workflow-l0-gates/red-p2.md ../workflow-records/workflow-l0-gates/red-p3.md --cmd "python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_workflow_l0_gates_*_bdd.py' tests"`
  3. `PYTHONDONTWRITEBYTECODE=1 bash tests/run-all.sh`

## 階段切分表

| 階段 | 範圍 | 前置階段 | 共用檔案負責者 | 允許開始條件 | 完成條件（BDD 案例 ID） |
|---|---|---|---|---|---|
| `p1-bdd-git-gates` | `bdd-acceptance/tools/ac_trace.py`（`--red --phase` 檢核與無 `--phase` 提醒）、`bdd-acceptance/skill/SKILL.md`（§3／§9 補載 `Phase:` trailer）、`git-branch-workflow/skill/scripts/verify-trailers.sh`（WF-14）、`git-branch-workflow/skill/SKILL.md`、`tests/test_workflow_l0_gates_p1_bdd.py`、`docs/acceptance/workflow-l0-gates.tests.md`（新增 p1 5 列） | 無 | `docs/acceptance/workflow-l0-gates.tests.md`（p1 負責新增 `WFL0_S01..S02` 列） | `workflow-l0-gates-base-v1` 已建立 | `WFL0_S01_1`, `WFL0_S01_2`, `WFL0_S01_3`, `WFL0_S02_1`, `WFL0_S02_2` 皆於帶 `Phase: workflow-l0-gates-p1` 之紅燈 commit 留紅燈（`red-p1.md`）後轉綠，並通過獨立審查與整合驗證 |
| `p2-teamwork-state-gates` | `teamwork-workflow/skill/scripts/l0-state-gate.py`（`route-plan`／`audit-route`／`escalation`／`succession`／`confirm-gate`，WF-02/04/05/06/10）、`teamwork-workflow/skill/scripts/invoke-auditor.sh`（正整數 `--round`、`--progress`、`--enforce-3c-gate`、`--user-authorized`）、`tests/test_workflow_l0_gates_p2_bdd.py`、`docs/acceptance/workflow-l0-gates.tests.md`（追加 p2 6 列） | `p1-bdd-git-gates` | `docs/acceptance/workflow-l0-gates.tests.md`（p2 負責追加 `WFL0_S03..S04` 列） | `p1-bdd-git-gates` 已合併並通過 4.6，`workflow-l0-gates-base-v2` 已建立 | `WFL0_S03_1`, `WFL0_S03_2`, `WFL0_S03_3`, `WFL0_S04_1`, `WFL0_S04_2`, `WFL0_S04_3` 皆於帶 `Phase: workflow-l0-gates-p2` 之紅燈 commit 留紅燈（`red-p2.md`）後轉綠，並通過獨立審查與整合驗證 |
| `p3-audit-artifact-e2e` | `teamwork-workflow/skill/scripts/check-artifacts.sh`（`skip --workdir [--base-ref]` 真實 git diff／untracked 差集檢核，WF-07）、`teamwork-workflow/skill/scripts/l0-audit-gates.py`（`verify-refs`／`audit-preflight`，WF-11/13）、`tests/test_workflow_l0_gates_p3_bdd.py`、`docs/acceptance/workflow-l0-gates.tests.md`（追加 p3 6 列） | `p2-teamwork-state-gates` | `docs/acceptance/workflow-l0-gates.tests.md`（p3 負責追加 `WFL0_S05..S06` 列） | `p2-teamwork-state-gates` 已合併並通過 4.6，`workflow-l0-gates-base-v3` 已建立 | `WFL0_S05_1`, `WFL0_S05_2`, `WFL0_S06_1`, `WFL0_S06_2`, `WFL0_S06_3`, `WFL0_S06_4` 皆於帶 `Phase: workflow-l0-gates-p3` 之紅燈 commit 留紅燈（`red-p3.md`）後轉綠，且完整 17/17 必驗案例 `ac_trace.py --run`、`--verify-chain` 與 `tests/run-all.sh` 全數通過 |

## 共用契約（base-v1）
1. 腳本語言與相容性：所有 `.sh` 遵守 Bash 3.2 相容、禁止 heredoc／herestring（`<<`）、通過 `bash -n`、`shellcheck -S warning` 與 `tests/scan-quiet.sh`；所有 `.py` 純 Python 3.9+ 標準函式庫零第三方依賴；所有檔案 UTF-8 無 BOM、LF 換行。
2. 品質守門：所有更新之規範 `.md` 必須通過 `workflow-qa/doc-size-gate.sh --ci` 與 `workflow-qa/check-agent-neutrality.sh --ci`（禁止出現代理或模型品牌名稱）。
3. 紅燈 commit `Phase:` trailer 紀律：每個階段的紅燈前測試 commit 必須包含連續 trailer `Phase: workflow-l0-gates-p<N>`，使最終 4.6 完整驗收達成 17/17 必驗案例零例外追溯。
4. 測試資料來源工具（`tests/_wfl0_helpers.py`）：提供 `record_data_source(case_id, test_id, mode, detail)` 與安全環境隔離工具，所有測試均使用暫存目錄合成 `fake` 資料，不讀寫本機使用者設定。
