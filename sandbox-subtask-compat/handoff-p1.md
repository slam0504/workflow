# 交接紀錄：sandbox-subtask-compat-p1-isolation-install（p1）

- **階段**：`sandbox-subtask-compat-p1-isolation-install`（`Phase: sandbox-subtask-compat-p1`）
- **Worktree**：`/Users/eason/playground/workflow-p1`
- **分支**：`feat/sandbox-subtask-compat-p1-isolation-install`
- **起點**：tag `sandbox-subtask-compat-base-v1`（`bfd83e2315cbea108deb9b6080b1266a57b5266f`）
- **紅燈 commit SHA**：`1a6f0aaaa97051ebade8f5f3089d3c147511975e`（`verify-trailers.sh --red-commit HEAD` 驗證通過）
- **最新 HEAD SHA（受審 SHA）**：`1704c97929996c4857687d28d9a6bb37b8d81379`
- **狀態**：實作與驗證完成，待獨立唯讀審查（4.4）

## 變更檔案清單（12 檔，皆於 p1 允許範圍內）

1. `tests/test_sandbox_subtask_compat_p1_bdd.py`（新增，紅燈後零修改）：涵蓋 `SBX_S01_1..3` 與 `SBX_S02_1..3` 共 6 項 BDD 測試。
2. `docs/acceptance/sandbox-subtask-compat.tests.md`（+6，紅燈後零修改）：登記 p1 6 列測試識別。
3. `lib/workflow-common.sh`：新增 `wf_valid_isolation`、`wf_cfg_validate` 對 `isolation`／`inline_budget` 檢核、`wf_cfg_write_full`（16 參數，既有 14 參數 `wf_cfg_write_rag_ac` 委派空字串維持逐位元組相容）及 `wf_config_path` 於未設 `WORKFLOW_HOME`/`XDG_CONFIG_HOME` 時探測 `<REPO_ROOT>/roles.conf`。
4. `lib/installer-lib.sh`：新增 `wf_format_cfg_content_full`（15 參數）、`wf_config_state_full`（16 參數）及相對連結計算輔助，既有 13/14 參數函式維持逐位元組相容。
5. `lib/wf-dispatch.sh`：支援 `--isolation <auto|external-cli|host-subtask>`、`WORKFLOW_ISOLATION` 與 `roles.conf` `isolation=`（三層優先序），`host-subtask` 強制走 exit 5，`auto` 依 CLI 可用性自動降級 exit 5，並於未設 `WORKFLOW_HOME` 時自動探測 `<WORKDIR>/.workflow/roles.conf`。
6. `install.sh`：支援 `--project-dir <dir>`、`--copy`、`--isolation <mode>`，建立沙盒內自包含 `.workflow/` 結構、相對連結與 `.workflow/roles.conf`（`--copy` 預設 `isolation=host-subtask`、`inline_budget=32768`，支援冪等重跑與衝突保護）。
7. `teamwork-workflow/skill/scripts/invoke-planner.sh`、`invoke-auditor.sh`、`invoke-swarm.sh`、`git-branch-workflow/skill/scripts/invoke-reviewer.sh`：轉傳 `--isolation` 並補雙語 `--help`。
8. `locales/en.sh`、`locales/zh-TW.sh`：對稱新增安裝與調度 `--isolation`/`--project-dir`/`--copy` 語系鍵。

## 驗證與證據結果

- **逐版核對**：`ac_trace.py --verify-chain /Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-approval-v1.md` → **exit 0、結論：通過**。
- **紅燈證據**（`/Users/eason/playground/workflow-records/sandbox-subtask-compat/red-p1.md`）：commit `1a6f0aa` 6/6 真紅燈（exit 0、當時執行）。
- **部分驗收轉綠**（`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p1.md`）：commit `1704c97` 6/6 通過（exit 3、紅燈至 HEAD 測試檔無差異、0 例外）。
- **前置機械閘門**：`pre-audit.sh --milestone M1 --round 1` → **exit 0**。
- **全套回歸**：20 支 shell 測試套件（含 `scan-quiet.sh`、`test-rag-config.sh` 128 項、`selftest.sh` 234 項）、兩項品質門禁與 Python 測試套件（270 + 121 項）全數通過。

## 下一步

- 執行 `invoke-reviewer.sh` 與 `invoke-auditor.sh --mode milestone --milestone M1 --round 1` 送獨立唯讀審查；通過後依 4.5 squash 合併至 `feat/sandbox-subtask-compat`、執行 4.6 整合驗證並建立 `sandbox-subtask-compat-base-v2` 進入 `p2`。
