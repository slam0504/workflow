# 規劃書：ci-bdd-acceptance（CI 納入 bdd-acceptance 測試與大小門禁）

- **Topic**：`ci-bdd-acceptance`
- **基準起點**：`origin/main`（`3c26d9169622d3492af5b4f188a6188e8eef4c8f`）
- **規劃書 Tag**：`ci-bdd-acceptance-plan-v1`
- **共同起點 Tag**：`ci-bdd-acceptance-base-v1`
- **整合分支／worktree**：`feat/ci-bdd-acceptance`（`/Users/eason/playground/workflow-int-ci-bdd`）
- **階段分支／worktree（單一階段 p1）**：`feat/ci-bdd-acceptance-p1-ci`（`/Users/eason/playground/workflow-ci-bdd-p1`）
- **審查要求**：涉及 `.github/workflows/ci.yml` CI 執行行為與 `workflow-qa/doc-size-limits.conf` 門禁設定，必走 Codex 4.4 唯讀審查（不適用免審白名單）。

## 階段 p1 允許修改檔案與完成條件
- **允許修改**：
  - `.github/workflows/ci.yml`
  - `workflow-qa/doc-size-limits.conf`
  - `workflow-qa/README.md`
  - `README.md`
- **禁止修改**：`bdd-acceptance/**`、`teamwork-workflow/**`、`git-branch-workflow/**`、`workflow-qa/doc-size-gate.sh`、`workflow-qa/tests/test-doc-size-gate.sh`。
- **實作項目**：
  1. `.github/workflows/ci.yml` 的 `lint-and-test-ubuntu` job 新增步驟 `Run bdd-acceptance unittest suite`：
     - 帶環境變數 `PYTHONDONTWRITEBYTECODE=1` 執行 `python3 -m unittest discover bdd-acceptance/tools/tests`；
     - 執行後驗證 `git status --porcelain --untracked-files=all` 為空（確認無 `__pycache__` 或暫存檔殘留）。
     - 驗證 YAML 語法合法（`python3 -c` 檢查或 `yaml` 結構與縮排正確）。
  2. `workflow-qa/doc-size-limits.conf` 新增 `bdd-acceptance/skill/SKILL.md=36000`（目前為 `29,186 bytes`，留約 23% 彈性空間）。
  3. 同步更新 `workflow-qa/README.md`（納入 `bdd-acceptance` 與設定檔範例）及根目錄 `README.md`（CI 與 `doc-size-limits.conf` 說明同步）。
- **驗證指令**（在 `/Users/eason/playground/workflow-ci-bdd-p1` 執行，全部必過）：
  1. `for s in $(git ls-files '*.sh'); do /bin/bash -n "$s" || exit 1; done`
  2. `bash workflow-qa/doc-size-gate.sh --ci`（輸出須明確含 `OK: bdd-acceptance/skill/SKILL.md` 且 `<= 36000 bytes`）
  3. `/bin/bash workflow-qa/doc-size-gate.sh --ci`（Bash 3.2）
  4. `bash workflow-qa/tests/test-doc-size-gate.sh`（19/19）
  5. `bash teamwork-workflow/tests/selftest.sh`（175/175）
  6. `bash git-branch-workflow/sim-v0.6.sh`（90/90）
  7. 模擬無全域 git config 環境（`HOME=$(mktemp -d)` + `GIT_CONFIG_NOSYSTEM=1`）執行 `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`（267/267 OK，且執行後 `git status --porcelain --untracked-files=all` 為空！）
- **交接紀錄**：`/Users/eason/playground/workflow-records/ci-bdd-acceptance/handoff-p1.md`（階段執行者寫檔，整合者 commit）。
