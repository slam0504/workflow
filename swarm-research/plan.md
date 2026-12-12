# 規劃書：Teamwork Workflow 前置唯讀平行探勘（swarm-research）

- 主題：`swarm-research`
- 整合分支：`feat/swarm-research`
- 規劃書 Tag：`swarm-research-plan-v1`
- 共同起點 Tag：`swarm-research-base-v1`（BDD 規格 commit `e19362b`）
- 驗收規格：`docs/acceptance/swarm-research.md`
- 核准紀錄：`../workflow-records/swarm-research/acceptance-approval-v1.md`（v1）
- 完整驗證指令：
  1. `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --verify-chain ../workflow-records/swarm-research/acceptance-approval-v1.md`
  2. `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/swarm-research.md --approval ../workflow-records/swarm-research/acceptance-approval-v1.md --manifest docs/acceptance/swarm-research.tests.md --tests tests --red-evidence ../workflow-records/swarm-research/red-p1.md --cmd "PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/junit_runner.py --junit {junit_dir}/junit.xml --start-dir tests --pattern test_swarm_research_bdd.py"`
  3. `/bin/bash tests/run-all.sh`

## 階段清單（單階段批次實作與送審）

### p1: 前置唯讀平行探勘調度、規範同步與完整自動化測試（`feat/swarm-research-p1-impl`）

| 欄位 | 內容 |
|---|---|
| 範圍 | 新增 `teamwork-workflow/skill/scripts/invoke-swarm.sh`、`teamwork-workflow/tests/test-swarm.sh`、`docs/acceptance/swarm-research.tests.md`、`tests/test_swarm_research_bdd.py`；修改 `teamwork-workflow/skill/scripts/invoke-planner.sh`、`teamwork-workflow/skill/scripts/check-artifacts.sh`、`locales/en.sh`、`locales/zh-TW.sh`、`teamwork-workflow/README.md`、`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/teamwork-spec.md`、`teamwork-workflow/skill/references/artifacts.md`、`teamwork-workflow/tests/selftest.sh`、`tests/run-all.sh` |
| 前置階段 | 無 |
| 共用檔案負責者 | p1（單階段全權負責，不修改 `lib/wf-dispatch.sh` 與 `lib/workflow-common.sh`） |
| 允許開始條件 | `swarm-research-base-v1` 已建立，且 `acceptance-approval-v1.md` 通過 `--verify-chain` |
| 完成條件 | 全部 11 項案例（`SWARM_S01_1`、`SWARM_S01_2`、`SWARM_S01_3`、`SWARM_S02_1`、`SWARM_S02_2`、`SWARM_S03_1`、`SWARM_S03_2`、`SWARM_S04_1`、`SWARM_S04_2`、`SWARM_S05_1`、`SWARM_S05_2`）具紅燈證據後由紅轉綠、`ac_trace.py --run` 與 `--verify-chain` 通過、`/bin/bash tests/run-all.sh` 全綠 |
