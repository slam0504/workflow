# 交接紀錄：win-e2e-compat-p3-test-portability

- **一句話結論**：完成審查 r2 修正（6 支 Python BDD 測試檔內全部 shell 腳本／`.sh` fixture 改以 `write_bytes(...encode("utf-8"))`／二進位附加固定 LF），macOS 6/6 全綠並已推送（最新 SHA：`a6113e05d46e345e810ba3d6962254d69a20643f`）。
- **關鍵事實（最多 5 行）**：
  1. 修改僅限 18 個測試與測試輔助檔（`tests/helpers.sh`、6 支 `tests/test_*_bdd.py`、9 支 `tests/test-*.sh`、`teamwork-workflow/tests/test-{entries,swarm}.sh`），零生產檔變動（`git diff --name-only win-e2e-compat-base-v2..HEAD | grep -vE '^(tests/|teamwork-workflow/tests/|workflow-qa/tests/)'` 為空）。
  2. 全面清查 6 支 `tests/test_*_bdd.py`，將 5 支含 shell／`.sh` fixture 的檔案（`test_cli_i18n_bdd.py`、`test_swarm_research_bdd.py`、`test_tw_ctx_opt_s1_bdd.py`、`test_tw_ctx_opt_s2_bdd.py`、`test_windows_p0_bdd.py`；`test_tw_ctx_opt_s3_bdd.py` 無 shell fixture）中所有 mock CLI、adapter、locale、stub、`.sh` 及 bash 讀取計數／精確位元組比對檔全面改為 `write_bytes((...).encode("utf-8"))` 或 `open("ab")`（固定 LF，相容 Python 3.9–3.15），且保留 `WINP0_S03_1`/`WINP0_S03_2` 刻意測試 `\r\n` 之案例不變。
  3. Python AST 自動掃描 6 支 `tests/test_*_bdd.py` 確認：殘留以 `write_text` 或文字模式 `open` 寫出之 shell／可執行／`.sh` fixture 為 **0** 處；66 個測試方法與 591 個 `assert*` 呼叫與前版 100% 一致。
  4. `PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh` 於已提交清潔工作樹（`a6113e05d46e345e810ba3d6962254d69a20643f`）6/6 全綠（52 scripts `bash -n` 與 `shellcheck -S warning`、20 shell suites、2 quality gates、267+66 Python tests），完整輸出（含首行 `Tested-SHA`）存於 `/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p3-r3-run-all.log`。
  5. 關鍵決策：除經 `plan.md` 整合者裁示核准之 `test_cli_i18n_bdd.py:384-388` Windows `isjunction()` 相容調整外，其餘既有斷言均未更動；`tests/helpers.sh` 維持 r1 實測通過之 Bash 3.2 無 `<<` 實作。

- **目前狀態**：待 r3 複審（分支：`feat/win-e2e-compat-p3-test-portability`，最新 SHA：`a6113e05d46e345e810ba3d6962254d69a20643f`）
- **基準起點**：`win-e2e-compat-base-v2`（`8b40fafab9c9f938b4ebfffcf14d1855547f3358`）
- **相關連結**：規劃書 [plan.md](file:///Users/eason/playground/workflow-records/win-e2e-compat/plan.md)（M7 與檔尾整合者裁示紀錄） ｜ 票單 `win-e2e-compat-plan-v1` ｜ 審查 r1 [review-p3-r1.md](file:///Users/eason/playground/workflow-records/win-e2e-compat/review-p3-r1.md) ｜ 審查 r2 [review-p3-r2.md](file:///Users/eason/playground/workflow-records/win-e2e-compat/review-p3-r2.md) ｜ r3 實測輸出 [p3-r3-run-all.log](file:///Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p3-r3-run-all.log)

## 1. 已做的決定
- **全面消除 Python BDD 測試之 shell 腳本 CRLF 寫入（r2 修正）**：
  - `tests/test_cli_i18n_bdd.py`：`partial.sh`、`evil.sh`、`ja.sh`（被 `lib/i18n.sh` source 或驗證）全面改用 `write_bytes((...).encode("utf-8"))`。
  - `tests/test_swarm_research_bdd.py`：共用 helper `_make_executable`（寫出 mock `claude`/`fakecli`/planner mock `claude`）、`agents.d/{agent_id}.sh` adapter，以及 bash `cat` 算術讀取的 `active`/`max` 計數檔全部改用 `write_bytes(...encode("utf-8"))`。
  - `tests/test_tw_ctx_opt_s1_bdd.py`：`mock_codex`、`mock_claude`、`fail80.sh` 與 repo 內 `src/app.sh`、`other/util.sh` 的寫入／附加全面改用 `write_bytes(...encode("utf-8"))` 與 `open("ab")`。
  - `tests/test_tw_ctx_opt_s2_bdd.py`：`mock-python3`（`ac_python`）、`_init_constraints_repo`（含 `src/auth.sh`、`lib/util.sh`、`billing/pay.sh`）與 `src/auth.sh` 修改改用 `write_bytes(...encode("utf-8"))`。
  - `tests/test_windows_p0_bdd.py`：`_make_mock_cli_bin`（`claude`、`codex`）、`agents.d/{agent_id}.sh`、`fake_py3`（`python3`）、`iso_38`（`python3`/`python` 3.8 stub）及 `WINP0_S02_1` 精確位元組比對用 `prompt.txt` 改用 `write_bytes(...encode("utf-8"))`；刻意測試 `\r\n` 的 `WINP0_S03_1` / `WINP0_S03_2` 維持原樣不變。
  - `tests/test_tw_ctx_opt_s3_bdd.py`：AST 掃描確認無任何 shell／`.sh` fixture。
- **Windows wrapper 固定 LF 換行與 shebang 防遞迴**：`wf_test_link_tool` 以 `printf '#!/bin/sh\nexec %s "$@"\n'` / `printf '#!/usr/bin/env bash\nexec %s "$@"\n'` 寫出純 LF；Python 端 wrapper 同樣採 `write_bytes((...).encode("utf-8"))`。非 `bash` 工具使用 `#!/usr/bin/env bash`，而 `bash` 本身使用 `#!/bin/sh`，避免 `PATH="$CLEAN_BIN"` 下 `env bash` 遞迴呼叫 `${CLEAN_BIN}/bash`。
- **skill 目錄連結同步採用 `wf_test_dir_link`**：`tests/test-config-lib.sh`、`tests/test-reviewer-adapter.sh`、`teamwork-workflow/tests/test-entries.sh`、`teamwork-workflow/tests/test-swarm.sh` 建立模擬安裝 skill 目錄連結處改用 `wf_test_dir_link`，POSIX 維持 `ln -s`，Windows 走 NTFS Junction。
- **核准之 Junction 斷言調整與其餘斷言不變原則**：除經 `plan.md` 整合者裁示核准之 `test_cli_i18n_bdd.py:384-388` Windows `isjunction()` 相容調整外，其餘既有斷言均未更動。

## 2. 已驗證／未驗證
- **已驗證**：
  - Python AST 掃描 6 支 `tests/test_*_bdd.py` → 0 處殘留以 `write_text` 或文字模式 `open` 寫出之 shell／可執行／`.sh` fixture；66 test methods、591 `assert*` 呼叫與前版一致。
  - `PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh` → 通過 6/6（受測 SHA：`a6113e05d46e345e810ba3d6962254d69a20643f`；52 scripts `bash -n` & `shellcheck -S warning`、20 shell suites、2 quality gates、267 `bdd-acceptance` + 66 `test_*_bdd.py` [1 skipped: `WINP0_RUN_GCP_SANDBOX!=1`]、clean tree；完整輸出：[p3-r3-run-all.log](file:///Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p3-r3-run-all.log)）
  - `git diff --name-only win-e2e-compat-base-v2..HEAD | grep -vE '^(tests/|teamwork-workflow/tests/|workflow-qa/tests/)'` → 空輸出（0 生產檔修改）
  - `/bin/bash` 單元實測 `wf_test_python`、`wf_test_link_tool`、`wf_test_dir_link`（於 r1 SHA `249d21d` 實測 POSIX 與 Windows stub 模擬通過 `HELPERS_OK`；r2/r3 未更動 `tests/helpers.sh`）
- **未驗證**：
  - Windows Server 2022 (`wf-win-2022`) 實機執行全套測試與 wrapper 參數傳遞 → 原因：依規劃書里程碑順序，將於 M8（M3–M7 合併至整合分支後）在 GCP Spot VM 上統一實測。

## 3. 下一步
1. 整合者依 `git-branch-workflow` 送交 r3 複審 `feat/win-e2e-compat-p3-test-portability`（`a6113e05d46e345e810ba3d6962254d69a20643f`）並進行階段合併。
2. M3–M7 全部合併至整合分支後，於 M8 在 Windows Server 2022 VM 執行 `bash tests/run-all.sh` 實機驗證。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 本階段無新增環境變數或憑證需求；驗證需 `shellcheck` 與 Python 3.9+。
