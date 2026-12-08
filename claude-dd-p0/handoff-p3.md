# 交接紀錄：claude-dd-p0-p3-qa-ci

- **目前狀態**：待審查（r2 修正完成，分支：`feat/claude-dd-p0-p3-qa-ci`，最新 SHA：`075b0f8ebbbdb6cc06cb8a936cbba6bf9cc97833`）
- **基準起點**：`claude-dd-p0-base-v1`（`9cdfd7d3e62adf6cce0620912d2d5f411e92f1e8`）
- **相關連結**：規劃書 `claude-dd-p0-plan-v1`（`plan.md`）｜ 票單 `claude-dd-p0-plan-v1` ｜ 審查紀錄 `review-p3-r1.md`（r1 需修正；r2 待整合者送審）

## 1. 已做的決定
- **通用大小門禁實作（`workflow-qa/doc-size-gate.sh`）**：採用純 bash 3.2 寫法（不使用 bash 4+ 陣列或字串轉換語法），以 `key=value` 解析 `workflow-qa/doc-size-limits.conf`；數值解析嚴格檢查 `^[0-9]+$`、長度 `<= 12` 位且大於 `0`，防範 bash 3.2 整數溢位與空白／空設定漏檢；所有 git 路徑操作加上 `-c core.quotePath=false` 以支援 UTF-8 檔名。
- **`--staged` 與 `--ci` 模式分離**：`--staged` 優先讀取 `HEAD:<config>` 防同 commit 調高上限自肥，並允許已超限檔案縮小或持平（`staged <= HEAD`）放行、變大攔截；`--ci` 直接檢查工作目錄所有目標檔與設定檔，明確拒絕 symlink 與缺檔。
- **雙平台 CI（`.github/workflows/ci.yml`）**：Ubuntu job 改以 `git ls-files -z '*.sh'` 動態收集全部受版控 `.sh` 檔（含零命中防呆檢查），逐檔執行 `bash -n` 並以 `shellcheck -S warning` 覆蓋全部 10 支受版控腳本（補齊先前遺漏的 `git-branch-workflow/sim-v0.5.sh`）以及全套測試；macOS job 強制驗證 `/bin/bash` 版本為 `3.2` 後，以 `/bin/bash` 執行全套測試並將 stdout／stderr 導向暫存檔掃描 quiet-error 關鍵字（排除 `[PASS]` / `  PASS:` 測試標籤行）。
- **Linked worktree 相容 hook 安裝與多檔 `bash -n` 寫法修正（`workflow-qa/README.md`、`README.md`）**：移除直接寫入 `.git/hooks/pre-commit` 的範例，改用 `HOOKS_DIR="$(git rev-parse --git-path hooks)"` 取得有效 hooks 目錄（相容 linked worktree 與 `core.hooksPath`），先檢查 `[ -e "$HOOK_FILE" ]` 避免 `>>` 附加或覆蓋，並說明既有 shell hook（插入於 `exit 0`/`exec` 前）及管理工具（`pre-commit`/Husky/Lefthook）之整合方式；同步將兩份 README 中的多檔 `/bin/bash -n f1 f2` 改為 `for f in ...; do /bin/bash -n "$f"; done` 逐檔檢查。
- **根目錄 `README.md` 更新**：僅在目錄表與下方新增 `workflow-qa 與 CI` 說明區塊，保留既有的 `teamwork-workflow` 與 `git-branch-workflow` 內容不變。

## 2. 已驗證／未驗證
- **已驗證**（r2 最新受測 SHA：`075b0f8ebbbdb6cc06cb8a936cbba6bf9cc97833`）：
  - `for f in $(git ls-files '*.sh'); do /bin/bash -n "$f" || exit 1; done`（`/bin/bash` 逐檔語法檢查全部 10 支受版控 `.sh` 檔）→ 通過（`SYNTAX_OK`）
  - `/bin/bash` 執行 `git ls-files -z '*.sh'` 陣列收集驗證 → `COUNT=10`（涵蓋 `git-branch-workflow/sim-v0.5.sh` 等全部 10 支 `.sh` 檔）
  - `/bin/bash workflow-qa/tests/test-doc-size-gate.sh` → 通過（`Summary: PASS=19 FAIL=0 EXPECTED=19`）
  - `/bin/bash workflow-qa/doc-size-gate.sh --ci` → 通過（`teamwork-workflow/skill/SKILL.md` 6545 <= 16000、`teamwork-workflow/teamwork-spec.md` 7316 <= 24000、`git-branch-workflow/skill/SKILL.md` 10744 <= 20000）
  - `git rev-parse --git-path hooks` 於 linked worktree（`workflow-p0-p3`）實測 → 回傳 `/Users/eason/playground/workflow/.git/hooks`
  - `git diff --check` → 通過
  - `.github/workflows/ci.yml` Tab 字元檢查（`python3`）→ 通過（`CI_YML_NO_TABS_OK`）
  - （r1 `5271332e453861249764e3f07f9035548ddb9b6b` 已測且本次未改動 `.sh` 腳本：`doc-size-gate.sh --staged` 通過；macOS `/bin/bash` 3.2.57 執行 `selftest.sh`、`sim-v0.6.sh` 等 quiet-error 掃描通過）
- **未驗證**：
  - `shellcheck -S warning`（含補齊納入的 `git-branch-workflow/sim-v0.5.sh`）→ 原因：本機未安裝 `shellcheck`，交由 GitHub Actions `lint-and-test-ubuntu` job 驗證
  - GitHub Actions 遠端 runner 實際執行與完整 YAML schema 解析 → 原因：本機無 PyYAML 且未在本階段等待遠端 Actions 結果

## 3. 下一步
1. 由整合者呼叫 Codex 針對受審 SHA `075b0f8ebbbdb6cc06cb8a936cbba6bf9cc97833` 執行 r2 審查（基準 SHA 為 `9cdfd7d3e62adf6cce0620912d2d5f411e92f1e8`，對照 `review-p3-r1.md`）。
2. 審查通過後依 4.5–4.6 合併回 `feat/claude-dd-p0` 並與 `p1`/`p2` 一併完成整合驗證（含檢查 GitHub Actions CI 執行狀態）。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 本機開發與測試僅需 git 與 `/bin/bash`（macOS 內建 bash 3.2.57）。
- `shellcheck` 檢查於 GitHub Actions `ubuntu-latest` runner 自動提供，無需額外密鑰或設定。
