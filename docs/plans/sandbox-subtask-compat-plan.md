# 實作規劃書：單一 Agent 沙盒環境調度、專案自包含安裝與純規劃審計補強（sandbox-subtask-compat）

- 驗收規格：`docs/acceptance/sandbox-subtask-compat.md`（ID 前綴：`SBX`，v1 commit `117a031b259bb1e39cd6b37893c15b638cc5429e`）
- 核准紀錄：`../workflow-records/sandbox-subtask-compat/acceptance-approval-v1.md`（經 `ac_trace.py --verify-chain` 核對）
- 測試清單：`docs/acceptance/sandbox-subtask-compat.tests.md`
- 分支策略：最終成果保留於獨立整合分支 `feat/sandbox-subtask-compat`，**不執行 4.7 合併回 `main`**（維持 `main` 零異動）。
- 整合驗證指令（4.6）：
  1. `PYTHONDONTWRITEBYTECODE=1 python3 -B bdd-acceptance/tools/ac_trace.py --verify-chain ../workflow-records/sandbox-subtask-compat/acceptance-approval-v1.md`
  2. `PYTHONDONTWRITEBYTECODE=1 python3 -B bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/sandbox-subtask-compat.md --approval ../workflow-records/sandbox-subtask-compat/acceptance-approval-v1.md --manifest docs/acceptance/sandbox-subtask-compat.tests.md --tests tests --red-evidence ... --cmd "python3 -B bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_sandbox_subtask_compat_*_bdd.py' tests"`（單階段未全數完成前於階段內以 `--cases` 驗證，全部 4 階段合入後執行不帶 `--cases` 之完整 15/15 `--run`）
  3. `PYTHONDONTWRITEBYTECODE=1 bash tests/run-all.sh`

## 階段切分表（依序執行，高風險卸載獨立成 `p2`）

| 階段 | 範圍 | 前置階段 | 共用檔案負責者 | 允許開始條件 | 完成條件（BDD 案例 ID） |
|---|---|---|---|---|---|
| `p1-isolation-and-install` | `lib/workflow-common.sh`、`lib/wf-dispatch.sh`、`lib/installer-lib.sh`、`install.sh`、`teamwork-workflow/skill/scripts/invoke-planner.sh`（`--isolation` 轉傳）、`teamwork-workflow/skill/scripts/invoke-auditor.sh`（`--isolation` 轉傳）、`teamwork-workflow/skill/scripts/invoke-swarm.sh`（`--isolation` 轉傳）、`git-branch-workflow/skill/scripts/invoke-reviewer.sh`（`--isolation` 轉傳）、`locales/en.sh`、`locales/zh-TW.sh`、`tests/test_sandbox_subtask_compat_p1_bdd.py`、`docs/acceptance/sandbox-subtask-compat.tests.md`（新增 p1 6 列） | 無 | `locales/*.sh`、`docs/acceptance/sandbox-subtask-compat.tests.md`（p1 新增 `SBX_S01..S02_3` 列） | `sandbox-subtask-compat-base-v1` 已建立 | `SBX_S01_1`、`SBX_S01_2`、`SBX_S01_3`、`SBX_S02_1`、`SBX_S02_2`、`SBX_S02_3` 於帶 `Phase: sandbox-subtask-compat-p1` 之紅燈 commit 留紅燈（`red-p1.md`）後轉綠，並通過獨立審查與 4.6 驗證 |
| `p2-project-uninstall`（高風險檔案移除獨立切片） | `uninstall.sh`、`locales/en.sh`、`locales/zh-TW.sh`、`tests/test_sandbox_subtask_compat_p2_bdd.py`、`docs/acceptance/sandbox-subtask-compat.tests.md`（追加 p2 1 列） | `p1-isolation-and-install` | `locales/*.sh`、`docs/acceptance/sandbox-subtask-compat.tests.md`（p2 追加 `SBX_S02_4` 列） | `p1` 已合併並通過 4.6，`sandbox-subtask-compat-base-v2` 已建立 | `SBX_S02_4` 於帶 `Phase: sandbox-subtask-compat-p2` 之紅燈 commit 留紅燈（`red-p2.md`）後轉綠（嚴守絕不遞迴刪除目錄鐵律），並通過獨立審查與 4.6 驗證 |
| `p3-auditor-planner-validator` | `teamwork-workflow/skill/scripts/invoke-auditor.sh`（`--mode plan`、`CHECKLIST` 內嵌、`inline_budget`／`WORKFLOW_INLINE_BUDGET`、外部檔超預算提醒、`.rejected` 保留）、`teamwork-workflow/skill/scripts/check-artifacts.sh`（`### [阻塞]` 分類與子清單舉證修正、合法證據範例提示）、`teamwork-workflow/skill/scripts/invoke-planner.sh`（`# Milestones:` 首行骨架、純 H1→H2 正規化、`.rejected` 保留）、`locales/en.sh`、`locales/zh-TW.sh`、`tests/test_sandbox_subtask_compat_p3_bdd.py`、`docs/acceptance/sandbox-subtask-compat.tests.md`（追加 p3 6 列） | `p2-project-uninstall` | `locales/*.sh`、`docs/acceptance/sandbox-subtask-compat.tests.md`（p3 追加 `SBX_S03..S04` 列） | `p2` 已合併並通過 4.6，`sandbox-subtask-compat-base-v3` 已建立 | `SBX_S03_1`、`SBX_S03_2`、`SBX_S04_1`、`SBX_S04_2`、`SBX_S04_3`、`SBX_S04_4` 於帶 `Phase: sandbox-subtask-compat-p3` 之紅燈 commit 留紅燈（`red-p3.md`）後轉綠，並通過獨立審查與 4.6 驗證 |
| `p4-docs-and-gates` | `teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/roles.md`、`teamwork-workflow/skill/references/artifacts.md`、`teamwork-workflow/skill/references/runtime-adapters.md`、`teamwork-workflow/teamwork-spec.md`、`README.md`、`teamwork-workflow/skill/scripts/check-artifacts.sh`（消除審查包哨兵字面量之 `<<`）、`tests/test_sandbox_subtask_compat_p4_bdd.py`、`docs/acceptance/sandbox-subtask-compat.tests.md`（追加 p4 2 列） | `p3-auditor-planner-validator` | `docs/acceptance/sandbox-subtask-compat.tests.md`（p4 追加 `SBX_S05_1..2` 列） | `p3` 已合併並通過 4.6，`sandbox-subtask-compat-base-v4` 已建立 | `SBX_S05_1` 於帶 `Phase: sandbox-subtask-compat-p4` 之紅燈 commit 留紅燈（`red-p4.md`）後連同 `SBX_S05_2` 轉綠，且完整 15/15 必驗案例 `ac_trace.py --run`、`--verify-chain`、`doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci`、`tests/run-all.sh` 通過 |
| `p5-host-subtask-finalize`（回應 Final Audit 補強） | `teamwork-workflow/skill/scripts/invoke-planner.sh`、`teamwork-workflow/skill/scripts/invoke-auditor.sh`、`install.sh`、`locales/en.sh`、`locales/zh-TW.sh`、`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/roles.md`、`teamwork-workflow/skill/references/runtime-adapters.md`、`teamwork-workflow/teamwork-spec.md`、`tests/test_sandbox_subtask_compat_p5_bdd.py` | `p4-docs-and-gates` | `locales/*.sh` | `p4` 已合併並通過 4.6，`sandbox-subtask-compat-base-v5` 已建立 | `invoke-planner.sh` 與 `invoke-auditor.sh` 之 `host-subtask`（exit 5）保留 `.pending.*` 候選檔並提供 `--finalize-candidate <cand> --output <out>` 共用正規化／驗證／`.rejected` 留存與原子發布流程；`install.sh --copy` 移除全樹 `__pycache__`/`*.pyc` 額外刪除副作用；全套 15/15 `ac_trace.py --run`、`tests/run-all.sh` 與 Teamwork Final Audit 全數通過 |

## 共用契約（base-v1）
1. 相容性與靜態禁令：所有 `.sh` 遵守 Bash 3.2 相容、嚴禁出現 `<<`（含註解與字串）、通過 `bash -n` 與 `tests/scan-quiet.sh`；既有 `wf_cfg_write_rag_ac`（14 參數）、`wf_format_cfg_content_ac`（13 參數）、`wf_config_state_ac`（14 參數）簽名與未設新鍵時之逐位元組輸出完全不變。
2. `roles.conf` 新選配鍵規範：
   - `isolation=auto|external-cli|host-subtask`（優先序：`--isolation` > `WORKFLOW_ISOLATION` > `roles.conf` `isolation` > 預設依 `readonly_cli`）。
   - `inline_budget=<非負整數>`（優先序：`--inline-budget` > `WORKFLOW_INLINE_BUDGET` > `roles.conf` `inline_budget` > 預設 Auditor `8192` / Planner `16384`）。
3. 設定檔自動探測順序（僅當未傳 `--config`、未設 `WORKFLOW_CONFIG` 且未設 `WORKFLOW_HOME` 時啟用）：
   - `wf-dispatch.sh` 先檢查 `<WORKDIR>/.workflow/roles.conf`；
   - `wf_config_path` 檢查 `<REPO_ROOT>/roles.conf`；
   - 否則回退 `${XDG_CONFIG_HOME:-$HOME/.config}/workflow/roles.conf`。
4. 品質門禁與紅燈紀律：所有規範 `.md` 必須通過 `workflow-qa/doc-size-gate.sh --ci` 與 `workflow-qa/check-agent-neutrality.sh --ci`；各階段紅燈測試 commit 必含連續 trailer `Phase: sandbox-subtask-compat-p<N>`；測試共用工具為 `tests/_sbx_helpers.py`。
