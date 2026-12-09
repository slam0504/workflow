# 交接紀錄：cli-i18n-p1

- 階段：`cli-i18n-p1`（分支 `feat/cli-i18n-p1-impl`，worktree `/tmp/workflow-cli-i18n-p1`）
- 基準 SHA（`origin/feat/cli-i18n`）：`e8e84c5081e43ab6ae35416349d6b76986effc96`（tag `cli-i18n-base-v1`）
- 受審 SHA（`origin/feat/cli-i18n-p1-impl`）：`be12886af807f9217e909be3e387c6a934a86cca`
- 紅燈起點 SHA：`93a612af50bdaf334db9a5982c7e4f17907096a8`（僅新增 `docs/acceptance/cli-i18n.tests.md` 與 `tests/test_cli_i18n_bdd.py`，實作 commit 未修改任何測試檔）

## 本階段變更摘要
- 新增 `lib/i18n.sh`、`locales/en.sh`、`locales/zh-TW.sh`：純 Bash 3.2 相容多語系引擎（`WORKFLOW_LANG > LC_ALL > LC_MESSAGES > LANG > en`、繁中變體正規化、缺失鍵回退 `en`、路徑穿越／特殊字元安全護欄、`WORKFLOW_LOCALES_DIR` 外部語系擴充）。
- 整合至 8 支主要 CLI：`install.sh`（含 `--help` 與互動導引，保留機器解析欄位）、`uninstall.sh`、`lib/wf-dispatch.sh`、`git-branch-workflow/skill/scripts/invoke-reviewer.sh`、`teamwork-workflow/skill/scripts/invoke-planner.sh`、`teamwork-workflow/skill/scripts/invoke-auditor.sh`、`workflow-qa/check-agent-neutrality.sh`、`workflow-qa/doc-size-gate.sh`（皆支援 `--help` stdout + exit 0，未知選項寫入對應語系 stderr + 非 0）。
- 更新 `README.md`、`tests/run-all.sh`、`.github/workflows/ci.yml`，並新增 `tests/test-i18n.sh`（167 項斷言）與 `tests/test_cli_i18n_bdd.py`（14 項 BDD 案例測試）。

## 驗證證據（已綁定 SHA）
- 規格核准紀錄 v1：`/Users/eason/playground/workflow-records/cli-i18n/acceptance-approval-v1.md`（`--verify-chain` 通過）
- 正式紅燈證據：`/Users/eason/playground/workflow-records/cli-i18n/red-p1.md`（`HEAD: 93a612a`，13 筆新增案例全數紅燈）
- 正式完整驗收報告：`/Users/eason/playground/workflow-records/cli-i18n/acceptance-run-p1.md`（`HEAD: be12886`，14/14 通過）
- 完整本地回歸日誌：`/Users/eason/.gemini/antigravity-cli/brain/b30df15f-9918-4e76-a782-931adda38ef6/scratch/cli-i18n/p1-run-all.log`（36 `.sh` `bash -n`、11 shell 套件含 `scan-quiet.sh`、2 門禁、267+14 Python unittest、乾淨樹全過；`shellcheck` 本機未安裝，由 GitHub Actions Ubuntu CI 驗證）
