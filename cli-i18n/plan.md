# 實作規劃書：CLI 指令說明與安裝導引多語系（cli-i18n）

- 主題：`cli-i18n`
- 整合分支：`feat/cli-i18n`
- 驗收規格：`docs/acceptance/cli-i18n.md`（commit `e8e84c5081e43ab6ae35416349d6b76986effc96`，tag `cli-i18n-plan-v1`）
- 核准紀錄：`workflow-records/cli-i18n/acceptance-approval-v1.md`
- 共用起點：`cli-i18n-base-v1`
- 完整驗證指令：
  - `TMPDIR=/tmp /bin/bash tests/run-all.sh`
  - `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/cli-i18n.md --approval /Users/eason/playground/workflow-records/cli-i18n/acceptance-approval-v1.md --manifest docs/acceptance/cli-i18n.tests.md --tests tests --red-evidence /Users/eason/playground/workflow-records/cli-i18n/red-p1.md --cmd "PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_cli_i18n_bdd.py tests"`
  - `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --verify-chain /Users/eason/playground/workflow-records/cli-i18n/acceptance-approval-v1.md`

## 階段切片（單階段 `p1`）

| 欄位 | 內容 |
|---|---|
| 階段 | `cli-i18n-p1`（分支 `feat/cli-i18n-p1-impl`，worktree `/tmp/workflow-cli-i18n-p1`） |
| 範圍 | 新增 `lib/i18n.sh`、`locales/en.sh`、`locales/zh-TW.sh`、`docs/acceptance/cli-i18n.tests.md`、`tests/test-i18n.sh`、`tests/test_cli_i18n_bdd.py`；修改 `install.sh`、`uninstall.sh`、`lib/wf-dispatch.sh`、`git-branch-workflow/skill/scripts/invoke-reviewer.sh`、`teamwork-workflow/skill/scripts/invoke-planner.sh`、`teamwork-workflow/skill/scripts/invoke-auditor.sh`、`workflow-qa/check-agent-neutrality.sh`、`workflow-qa/doc-size-gate.sh`、`README.md`、`tests/run-all.sh`、`.github/workflows/ci.yml` |
| 前置階段 | 無 |
| 共用檔案負責者 | `cli-i18n-p1` |
| 允許開始條件 | `acceptance-approval-v1.md` 已通過 `--verify-chain` 且 `cli-i18n-base-v1` 已建立並推送 |
| 完成條件 | 全部 14 筆案例（`I18N_S01_1..4`、`I18N_S02_1..3`、`I18N_S03_1..3`、`I18N_S04_1..2`、`I18N_S05_1..2`）中 13 筆「新增」具正式紅燈證據，實作後 `ac_trace.py --run`、`--verify-chain`、`tests/run-all.sh`（含 `scan-quiet.sh`、`doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci`、267+ unittest）全數通過，並通過獨立唯讀審查 |
