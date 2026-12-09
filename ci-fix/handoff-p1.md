# 交接紀錄：ci-fix-p1-shellcheck-locale

- **一句話結論**：已完成 `ci-fix-p1` 第 2 輪修正（`sim-v0.6.sh`／`sim-v0.5.sh` 預設分支 `-b main` 與 `selftest.sh` UTF-8 fallback 標籤）並通過全數本機驗證，已推送 `6013c9096f478dea088718f6796633bcd3d0d0c2` 待第 2 輪審查與遠端 CI 覆核。
- **關鍵事實（最多 5 行）**：
  1. 僅於原規劃允許 5 檔範圍內修正 `git-branch-workflow/sim-v0.6.sh:27`、`git-branch-workflow/sim-v0.5.sh:13`（`git init -q -b main --bare remote.git`）及 `teamwork-workflow/tests/selftest.sh:727-731`（區分有／無 UTF-8 locale 測試名稱）。
  2. 全數本機驗證皆於 `6013c9096f478dea088718f6796633bcd3d0d0c2` 同內容工作樹重跑通過：10 支追蹤 `.sh` `/bin/bash -n`、雙 simulation（`GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null` 下 `sim-v0.6.sh` 90/90 無 `fatal: ambiguous argument 'main'`、`sim-v0.5.sh` 17/17）。
  3. `teamwork-workflow/tests/selftest.sh` 在 `LC_ALL=C` 與 `LC_ALL=en_US.UTF-8` 均 `PASS=150 FAIL=0`；`workflow-qa/tests/test-doc-size-gate.sh` `PASS=19 FAIL=0`、`doc-size-gate.sh --ci` 通過。
  4. `git diff --name-only ci-fix-base-v1..HEAD` 僅含允許的 5 檔，且 `git diff --check` 無輸出；未驗證項目仍為本機未安裝之 `shellcheck` 與 GitHub Actions 雙平台遠端 CI。
  5. 下一步：整合者以受審 SHA `6013c9096f478dea088718f6796633bcd3d0d0c2` 送 Codex r2 審查並覆核遠端 GitHub Actions CI。

- **目前狀態**：待第 2 輪審查（分支：`feat/ci-fix-p1-shellcheck-locale`，最新 SHA：`6013c9096f478dea088718f6796633bcd3d0d0c2`）
- **基準起點**：`ci-fix-base-v1`（`9d40e0a2e7d35abe8ec0375e55eca7e999883def`）
- **相關連結**：規劃書 `ci-fix-plan-v1` ｜ 票單 `ci-fix-plan-v1` ｜ 前輪審查紀錄 `review-p1-r1.md`（受審 SHA `657d70b63d0c40f130a7cc6087e65f8a5c08db34`）

## 1. 已做的決定
- **`sim-v0.6.sh:27` 與 `sim-v0.5.sh:13`（GitHub Actions `init.defaultBranch=master` S7 失敗）**：將 `git init -q --bare remote.git` 改為 `git init -q -b main --bare remote.git`，確保遠端 bare repo `HEAD` 固定指向 `refs/heads/main`，使 `mainwt` 在 `init.defaultBranch` 非 `main` 的環境也能正確 checkout `main`。
- **`selftest.sh:727-731`（回應 r1 `[建議]`）**：維持 `PASS=150 FAIL=0` 不變，依 `$UTF8_LOCALE` 是否非空分別印出 `skip record passes under UTF-8 locale ($UTF8_LOCALE)` 或 `skip record passes under fallback C locale (UTF-8 locale unavailable)`。
- **保留 r1 已通過修正**：`sim-v0.5.sh`／`sim-v0.6.sh` ShellCheck 與 Bash 3.2 `${VERIFY_SHA}，main` 修復、`check-artifacts.sh` `LC_ALL=C` 與 `(：|:)`、`selftest.sh` 新增測試與 `README.md` 同步維持不變。

## 2. 已驗證／未驗證
- **已驗證**（受測版本 `6013c9096f478dea088718f6796633bcd3d0d0c2`）：
  - `for s in $(git ls-files '*.sh'); do /bin/bash -n "$s" || exit 1; done` → 通過（exit 0）
  - `GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null LC_ALL=en_US.UTF-8 /bin/bash git-branch-workflow/sim-v0.6.sh` → 通過（`90 過 0 敗，共 90 項（預期 90 項）`，S7 通過且無 `fatal: ambiguous argument 'main'`）
  - `GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null LC_ALL=en_US.UTF-8 /bin/bash git-branch-workflow/sim-v0.5.sh` → 通過（`17 過 0 敗`）
  - `LC_ALL=C /bin/bash teamwork-workflow/tests/selftest.sh` → 通過（`PASS=150 FAIL=0`）
  - `LC_ALL=en_US.UTF-8 /bin/bash teamwork-workflow/tests/selftest.sh` → 通過（`PASS=150 FAIL=0`）
  - `LC_ALL=en_US.UTF-8 /bin/bash workflow-qa/tests/test-doc-size-gate.sh` → 通過（`PASS=19 FAIL=0 EXPECTED=19`）
  - `LC_ALL=en_US.UTF-8 /bin/bash workflow-qa/doc-size-gate.sh --ci` → 通過（3 份核心規範檔皆在上限內）
  - `git diff --name-only ci-fix-base-v1..HEAD` 與 `git diff --check` → 僅含允許的 5 個檔案、無空白錯誤
- **未驗證**：
  - `shellcheck -S warning $(git ls-files '*.sh')` → 本機未安裝 `shellcheck`，待 GitHub Actions Ubuntu CI 驗證。
  - GitHub Actions Ubuntu／macOS 雙平台遠端 CI（對應 `6013c9096f478dea088718f6796633bcd3d0d0c2`）→ 待遠端 workflow 完成執行後確認。

## 3. 下一步
1. 整合者於 `/Users/eason/playground/workflow-ci-fix-p1` 送出 Codex r2 唯讀審查（基準 SHA：`9d40e0a2e7d35abe8ec0375e55eca7e999883def`，受審 SHA：`6013c9096f478dea088718f6796633bcd3d0d0c2`）。
2. 追蹤遠端 GitHub Actions（Ubuntu + macOS）對 `6013c9096f478dea088718f6796633bcd3d0d0c2` 的結果，審查與雙平台 CI 皆通過後依 4.5–4.7 整合驗證。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無特殊 `.env` 或服務相依；本機使用系統內建 `/bin/bash` 與 `git` 執行即可。
