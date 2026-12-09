# 規劃書：`ci-fix`（修正雙平台 CI 失敗：ShellCheck 警告與 macOS UTF-8 awk collation 問題）

- **Topic**：`ci-fix`
- **整合分支**：`feat/ci-fix`（整合 worktree：`../workflow-int-ci-fix`）
- **起點基準**：`main`（`9d40e0a`）
- **規劃書版本**：`ci-fix-plan-v1`
- **共同起點 Tag**：`ci-fix-base-v1`
- **審查要求**：屬腳本與測試修正，必經獨立唯讀 Codex 審查（`codex exec -s read-only`），不適用免審白名單。
- **驗證指令**：
  1. `for s in $(git ls-files '*.sh'); do /bin/bash -n "$s" || exit 1; done`
  2. `LC_ALL=C /bin/bash teamwork-workflow/tests/selftest.sh`
  3. `LC_ALL=en_US.UTF-8 /bin/bash teamwork-workflow/tests/selftest.sh`
  4. `LC_ALL=en_US.UTF-8 /bin/bash git-branch-workflow/sim-v0.6.sh`
  5. `LC_ALL=en_US.UTF-8 /bin/bash workflow-qa/tests/test-doc-size-gate.sh`
  6. `LC_ALL=en_US.UTF-8 /bin/bash workflow-qa/doc-size-gate.sh --ci`
  7. macOS Bash 3.2 quiet-error 掃描（比照 `.github/workflows/ci.yml`）
  （另確認 `sim-v0.5.sh` 亦可執行且無 ShellCheck `-S warning` 項目；推送後由 GitHub Actions Ubuntu `shellcheck -S warning` 與 macOS Bash 3.2 雙平台 CI 終驗）

## 階段 p1：`feat/ci-fix-p1-shellcheck-locale`（worktree：`../workflow-ci-fix-p1`）
- **範圍**：
  - `git-branch-workflow/sim-v0.5.sh`
  - `git-branch-workflow/sim-v0.6.sh`
  - `teamwork-workflow/skill/scripts/check-artifacts.sh`
  - `teamwork-workflow/tests/selftest.sh`
  - `README.md`（若 `selftest.sh` 新增回歸測試使總數變動，同步根目錄 README 測試項目數）
- **前置階段**：無
- **共用檔案負責者**：`p1` 單階段涵蓋上述五個檔案，不修改範圍外任何檔案。
- **允許開始條件**：`ci-fix-base-v1` 已建立並推送至 `origin`
- **完成條件**：
  1. **修復 Ubuntu `shellcheck -S warning` 全部報錯**：
     - `git-branch-workflow/sim-v0.5.sh`：修正第 12 行 SC2115（`rm -rf "${W:?}"/*`）與第 12、14、20、96、105、110、139 行共 8 處 SC2164（`cd ... || exit 1`）。
     - `git-branch-workflow/sim-v0.6.sh`：修正第 26 行 SC2115（`rm -rf "${W:?}"/*`），以及 `M`、`H2`、`SQ`、`R` 的 SC2034 警告（不刪改既有 S1–S24 斷言，預期總數維持 90 項）。
  2. **修復 macOS BSD `awk` 在 `LC_ALL=en_US.UTF-8` 下的 `strcoll()` 誤判問題**：
     - `teamwork-workflow/skill/scripts/check-artifacts.sh`：於腳本開頭設定 `export LC_ALL=C`（確保 `awk` 的 `==`/`!=` 採位元組精確比對且 `length()`/`index()`/`substr()` 位移一致），並將腳本內所有 awk 正規式字元集 `[：:]` 改為 `(：|:)`，避免在 `LC_ALL=C` 下單 byte 匹配誤把 `，` 等全形符號當作 `：`。
  3. **補齊自動化回歸測試（BDD/TDD）**：
     - `teamwork-workflow/tests/selftest.sh`：補上 UTF-8 locale（若系統有 `en_US.UTF-8` 或 `C.UTF-8`）呼叫 `check-artifacts.sh skip` 通過的回歸測試，以及 `milestones.md` 以全形逗號 `，` 取代冒號時不得誤判為有效 `目標`／`自動化驗收指令` 欄位的負向測試。
     - `README.md`：若 `selftest.sh` 測試總數增加，同步更新 `README.md` 第 10 行與第 70 行的測試項目數。
  4. **驗證通過且交接完整**：
     - 所有本機驗證指令在 `LC_ALL=C` 與 `LC_ALL=en_US.UTF-8` 下皆全數通過（含 `/bin/bash` 3.2 quiet-error 掃描）。
     - Commit 符合 5.1 格式（含 `Refs: ci-fix-plan-v1` 與 `Phase: ci-fix-p1`），已推送至 `origin/feat/ci-fix-p1-shellcheck-locale`。
     - 交接紀錄已寫至 `workflow-records/ci-fix/handoff-p1.md`。
