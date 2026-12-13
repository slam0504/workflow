# 交接紀錄：win-e2e-compat-p4-codex-win-sandbox

- **一句話結論**：已完成 M8.5 審查 r2 修正（解除唯一阻塞項 B2）並通過完整本機與強制 Windows 模擬門禁待 r3 審查（最新 SHA：`09a62331ac38e6823a7f72fa524f87cf38f7edec`）
- **關鍵事實（最多 5 行）**：
  1. 本輪僅修改 `tests/test-adapter.sh`（+1/-1 行，全分支累計變更仍限允許清單 4 檔），工作樹乾淨並已推送 `origin/feat/win-e2e-compat-p4-codex-win-sandbox`。
  2. **B2 修正**：於 `tests/test-adapter.sh` 的 `T11.1`/`T11.2` 主機情境測試呼叫 `$DISPATCH` 時顯式設定 `WF_TEST_FORCE_WINDOWS=0`，隔離外層模擬環境變數污染；`T11.3`–`T11.8` 維持 `WF_TEST_FORCE_WINDOWS=1` 正向驗證 Windows 行為，未弱化任何斷言且無 heredoc。
  3. `WF_TEST_FORCE_WINDOWS=1 /bin/bash tests/test-adapter.sh` → **237 passed, 0 failed**（`EXPECTED=237`，log：`/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p4-r3-win-adapter.log`）。
  4. `WF_TEST_FORCE_WINDOWS=1 /bin/bash tests/test-reviewer-adapter.sh` → **93 passed, 0 failed**（`EXPECTED=93`，log：`/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p4-r3-win-reviewer-adapter.log`）。
  5. `PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh` → **6/6 全綠**（52/52 `bash -n` 與 `shellcheck -S warning`、20 shell suites、2 quality gates、267+66 Python tests 含 `skipped=1`、clean tree），完整 log：`/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p4-r3-run-all.log`。

- **目前狀態**：待第 3 輪審查（分支：`feat/win-e2e-compat-p4-codex-win-sandbox`，最新 SHA：`09a62331ac38e6823a7f72fa524f87cf38f7edec`）
- **基準起點**：`win-e2e-compat-base-v3`（`aafc52c88f98059bf49182c086355fa83cc1e297`）
- **相關連結**：規劃書 `/Users/eason/playground/workflow-records/win-e2e-compat/plan.md`（2026-12-13 整合者裁示） ｜ 審查 r1 `/Users/eason/playground/workflow-records/win-e2e-compat/review-p4-r1.md` ｜ 審查 r2 `/Users/eason/playground/workflow-records/win-e2e-compat/review-p4-r2.md` ｜ 門禁 log `/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p4-r3-run-all.log`

## 1. 已做的決定
- **Windows 偵測不依賴單一外部工具（r1 B1）**：`agents.d/codex.sh` 的 `agent_codex_readonly_argv` 先檢查 `${WF_TEST_FORCE_WINDOWS:-0} = "1"`，再檢查 Bash 內建 `${OSTYPE:-}` 是否為 `msys*|cygwin*`，未命中才回退呼叫 `uname -s 2>/dev/null || true` 比對 `MINGW*|MSYS*|CYGWIN*`；同時在 `tests/test-adapter.sh` 與 `tests/test-reviewer-adapter.sh` 的 `CLEAN_BIN` 加入 `uname`。
- **唯讀護欄白名單收斂**：在 `lib/wf-dispatch.sh` 的 `wf_validate_readonly_cmd` 僅將獨立 `--config` 拆出 `case`，嚴格比對 `$# -ge 2` 且 `$next_arg = 'windows.sandbox="unelevated"'` 才 `prev_arg="$next_arg"; shift 2; continue`（不設定 `has_readonly`），其餘 `--config`、`--config=*`、`-c` 等仍沿用原錯誤訊息與 `return 4`。
- **精準排除白名單參數配對（r1 S1）**：在兩支測試套件的 `assert_no_continuation_flags` 使用單引號 POSIX `awk`（無 heredoc）僅移除成對白名單參數（包含純 `ARG=` 2 行格式與 mock CLI 產出的 `ARG=`/`OPT=` 4 行成對格式），確保既有 `T1a.10`、`T1f.4`、`T1.16`、`T2.8` 在 Windows 與 `WF_TEST_FORCE_WINDOWS=1` 下只放行核准配對，任何其他 `--config` 值或孤立 `--config` 仍照常觸發失敗。
- **主機情境測試顯式隔離強制模擬變數（r2 B2）**：`tests/test-adapter.sh` 第 935 行在 `T11.1`/`T11.2` 呼叫 `$DISPATCH` 時明確設定 `WF_TEST_FORCE_WINDOWS=0`，使外層以 `WF_TEST_FORCE_WINDOWS=1` 執行整支測試套件時，主機情境測試依實際主機平台判定（非 Windows 省略 `--config`、Windows 含 `--config windows.sandbox="unelevated"`），同時 `T11.3`–`T11.8` 維持 `WF_TEST_FORCE_WINDOWS=1` 正向驗證。

## 2. 已驗證／未驗證
- **已驗證**（受測 SHA：`09a62331ac38e6823a7f72fa524f87cf38f7edec`）：
  - `WF_TEST_FORCE_WINDOWS=1 /bin/bash tests/test-adapter.sh` → **237 passed, 0 failed**（`EXPECTED=237`；log：`/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p4-r3-win-adapter.log`）
  - `WF_TEST_FORCE_WINDOWS=1 /bin/bash tests/test-reviewer-adapter.sh` → **93 passed, 0 failed**（`EXPECTED=93`；log：`/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p4-r3-win-reviewer-adapter.log`）
  - `PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh` → **6/6 全綠**（52/52 `bash -n` 與 `shellcheck -S warning`、20 shell suites、2 quality gates、267+66 Python tests 含 `skipped=1`、clean tree；log：`/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p4-r3-run-all.log`）
- **未驗證**：
  - Windows Server 2022 VM（Git Bash）上直接以新分支重跑 `tests/run-all.sh` 與真實 Codex `0.177.3` 整合驗收 → 待整合者審查合併後於 M9 執行

## 3. 下一步
1. 整合者依 `git-branch-workflow` 第 5 節對 `09a62331ac38e6823a7f72fa524f87cf38f7edec` 呼叫第 3 輪唯讀審查者（基準 `aafc52c88f98059bf49182c086355fa83cc1e297`，受審 SHA `09a62331ac38e6823a7f72fa524f87cf38f7edec`）。
2. 審查通過並合併後，於 M9 在 Windows Server 2022 VM 執行雙平台最終迴歸。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無新增環境變數或憑證需求；測試模擬變數為 `WF_TEST_FORCE_WINDOWS=1`（`T11.1`/`T11.2` 主機情境顯式隔離為 `WF_TEST_FORCE_WINDOWS=0`）。
