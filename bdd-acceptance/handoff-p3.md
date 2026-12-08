# 交接紀錄：bdd-acceptance-p3（per-case）

## 目前狀態
- 整合者前置作業 Step 5–6（M1）完成：
  - `bdd-acceptance-plan-v4` = `42f81a6ad59fa672cf37783f45e655b91e8349f1`（已推送至 `origin`）
  - `bdd-acceptance-base-v3` = `0694e5dee7e975739189a4a18bea2c3aabd0ab20`（已推送至 `origin`）
  - 階段分支 `feat/bdd-acceptance-p3-per-case` @ `0694e5dee7e975739189a4a18bea2c3aabd0ab20`（worktree `/Users/eason/playground/workflow-bdd-p3`，已推送至 `origin`）
  - 整合 worktree `/Users/eason/playground/workflow-int-bdd` 未追蹤 `.pyc` 已依使用者 2026-12-08 對話框授權刪除，工作樹乾淨。

## 已做的決定
- 2026-12-08 經使用者透過對話框確認：核准設計第 12 版（SHA-256 `da7f3956…`）四項決策與同步後的 p3 計畫（同步 `ACT_S18_2`、`ACT_S22_9`、`\u2028`），授權完成 p3 與 p2 至 4.6 整合驗證，於 4.7 步驟 3 合併回 `main` 前回報確認。
- 採用 `teamwork-workflow` 與 `git-branch-workflow` 雙軌執行。

## 已驗證／未驗證
- **已驗證（M1，2026-12-08 02:46 UTC）**：
  - `git -C /Users/eason/playground/workflow-int-bdd ls-remote origin refs/tags/bdd-acceptance-plan-v4 refs/tags/bdd-acceptance-base-v3 refs/heads/feat/bdd-acceptance refs/heads/feat/bdd-acceptance-p3-per-case refs/heads/workflow-records`：
    - `0694e5dee7e975739189a4a18bea2c3aabd0ab20 refs/heads/feat/bdd-acceptance`
    - `0694e5dee7e975739189a4a18bea2c3aabd0ab20 refs/heads/feat/bdd-acceptance-p3-per-case`
    - `42f81a6ad59fa672cf37783f45e655b91e8349f1 refs/heads/workflow-records`
    - `0694e5dee7e975739189a4a18bea2c3aabd0ab20 refs/tags/bdd-acceptance-base-v3`
    - `42f81a6ad59fa672cf37783f45e655b91e8349f1 refs/tags/bdd-acceptance-plan-v4`
  - M1 完整驗收指令退出碼 0（`M1_FULL_VERIFY_EXIT=0`）。
  - 既有 89 測試於 `workflow-int-bdd` 執行：`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests` → `Ran 89 tests in 61.672s OK`。
- **未驗證**：p3 Tasks 1–9 與 p2 Tasks 9–11 尚未執行。

## 下一步
- 完成 M1 Codex 複審後，啟動 M2（p3 Task 1：`helpers.py` 擴充）。

## 環境設定
- 所有 Python 指令必須帶環境變數 `PYTHONDONTWRITEBYTECODE=1`。
- 外部 CLI 路徑：`PATH=/opt/homebrew/bin:$PATH`（`claude`、`codex`）。

## 相關連結
- 規劃書：`/Users/eason/playground/workflow-records/bdd-acceptance/plan.md`（tag `bdd-acceptance-plan-v4`）
- 核准紀錄 v2：`/Users/eason/playground/workflow-records/bdd-acceptance/acceptance-approval-v2.md`
- Teamwork 執行紀錄：`/Users/eason/.gemini/antigravity-cli/brain/3054d652-958a-4a77-9db5-8bb764dcbf3f/scratch/teamwork-bdd-acceptance/`（含 `m1-evidence.txt`）

---

## M2（p3 Task 1：測試輔助程式擴充）
- **分支／SHA**：`feat/bdd-acceptance-p3-per-case` @ `b2d1038d7ce20a70777576c34c070fdc3bf8a808`（已推送至 `origin`）
- **修改檔案**：`bdd-acceptance/tools/tests/helpers.py`（+193/-21 行，`RECORD_FORMAT_DEFAULT = "legacy"`）
- **步驟 2 實測（既有 89 測試）**：
  - 指令：`cd /Users/eason/playground/workflow-bdd-p3 && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`
  - 輸出：`Ran 89 tests in 62.630s` / `OK`（退出碼 0）
- **步驟 3 實測（暫時測試驗證 `table` 格式失敗型態，已於確認後刪除）**：
  - 指令：`cd /Users/eason/playground/workflow-bdd-p3 && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s .scratch -p 'test_table_tmp.py' -v`
  - 輸出：
    ```text
    test_table_format_fails_without_diff (test_table_tmp.TableFormatRedTests) ... FAIL
    AssertionError: 差異輸出不可用（結束碼 2）：錯誤：the following arguments are required: --approval, --manifest, --tests
    Ran 1 test in 0.306s
    FAILED (failures=1)
    ```
  - 確認：1 FAIL、0 ERROR、訊息含「差異輸出不可用」；暫時測試檔已刪除。
- **M2 完整自動化驗收（commit 後於 `b2d1038` 執行）**：
  - 既有 89 測試：`Ran 89 tests in 62.843s` / `OK`
  - `RECORD_FORMAT_DEFAULT = "legacy"` 存在於 `helpers.py`
  - `git diff --quiet bdd-acceptance-base-v3 HEAD -- bdd-acceptance/tools/ac_trace.py bdd-acceptance/tools/junit_runner.py` 通過
  - `git diff --name-only bdd-acceptance-base-v3 HEAD` = `bdd-acceptance/tools/tests/helpers.py`
  - `git status --porcelain --untracked-files=all` 為空
  - 整體退出碼：`M2_ACCEPTANCE_EXIT=0`
- **下一步**：M2 Codex 複審後，啟動 M3（p3 Task 2：`ACT_S12`–`ACT_S15` 測試）。

