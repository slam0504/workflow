# 交接紀錄：windows-p0-compat-p1-impl-v2

- **一句話結論**：已在合規 v2 階段分支 `feat/windows-p0-compat-p1-impl-v2` 重建含 5.1 `Phase: windows-p0-compat-p1` trailer 之紅燈 commit（`e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d`）與實作 commit（`816bd48434599d68a08eaf5ff8d307070f9f72a8`），與 R2 通過樹 `8ce619184ce5ac3cb84141804d8a806f4be94179` 零差異，且已通過 `tests/run-all.sh`（6/6）與含 GCP Windows 實機 267 項測試之完整 `ac_trace.py --run`（12/12），待 4.4 獨立唯讀審查。
- **關鍵事實（最多 5 行）**：
  1. 合規 commit 鏈：紅燈 `<RED_SHA>` = `e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d`、實作 `<HEAD_SHA>` = `816bd48434599d68a08eaf5ff8d307070f9f72a8`，兩筆皆具連續 trailer `Refs: windows-p0-compat-plan-v1` 與 `Phase: windows-p0-compat-p1`，且已推送至 `origin/feat/windows-p0-compat-p1-impl-v2`。
  2. 真實紅燈證據：`windows-p0-compat/red-p1-v2.md`（exit 0、`HEAD` = `e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d`），11 筆新增案例全為真紅燈（含 `WINP0_S05_2` 於 GCP `WINP0_GCP_VM=wf-win-2022` 失敗）。
  3. 樹一致性與測試不變性：`git diff 8ce619184ce5ac3cb84141804d8a806f4be94179 HEAD` 為空（0 行差異）；紅燈後測試檔差異 `git diff e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d HEAD -- tests/test_windows_p0_bdd.py docs/acceptance/windows-p0-compat.tests.md` 為 0 行。
  4. macOS 完整測試：`PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin /bin/bash tests/run-all.sh` 於 `816bd48434599d68a08eaf5ff8d307070f9f72a8` 通過（6/6 階段全綠：42 腳本 `bash -n` 與 `shellcheck -S warning`、16 shell 套件、2 品質閘門、267 + 26 Python 測試含 1 sandbox skip、工作目錄乾淨）。
  5. 完整 BDD 驗收：`ac_trace.py --run`（搭配 `red-p1-v2.md`）於 `816bd48434599d68a08eaf5ff8d307070f9f72a8` 通過（12/12 全綠，含 `WINP0_S05_2` GCP Windows 實機 267/267 測試，紅燈至 HEAD 測試檔無差異；報告 `windows-p0-compat/acceptance-run-p1-v2.md`）。

- **目前狀態**：待 4.4 獨立唯讀審查（分支：`feat/windows-p0-compat-p1-impl-v2`，紅燈 SHA：`e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d`，最新 SHA：`816bd48434599d68a08eaf5ff8d307070f9f72a8`）
- **基準起點**：`windows-p0-compat-base-v1`（`117c44affb04e3875c563c9c84ecf0ff274f8dfc`）
- **相關連結**：規劃書 `windows-p0-compat-plan-v1`（`windows-p0-compat/plan.md`）｜ 核准紀錄 `windows-p0-compat/acceptance-approval-v1.md` ｜ 票單 `windows-p0-compat-plan-v1` ｜ 紅燈報告 v2 `windows-p0-compat/red-p1-v2.md` ｜ 舊分支 R2 審查紀錄 `windows-p0-compat/review-p1-r2.md`

## 1. 已做的決定
- **重開合規 v2 分支重建 Phase trailer**：不改寫舊分支 `feat/windows-p0-compat-p1-impl`（`8ce619184ce5ac3cb84141804d8a806f4be94179`），改於 `feat/windows-p0-compat-p1-impl-v2` 從 `windows-p0-compat-base-v1`（`117c44affb04e3875c563c9c84ecf0ff274f8dfc`）重建合規紅燈 commit 與實作 commit，補齊 5.1 `Phase: windows-p0-compat-p1` trailer 以支援 4.6 squash 後 `ac_trace.py --run` 跨邊界紅燈追溯。
- **實作樹逐位元組對齊 R2 通過版本**：直接自 `8ce619184ce5ac3cb84141804d8a806f4be94179` 還原所有已通過 Codex R2 審查的實作與 shell 測試檔（涵蓋 P0-1 Windows Directory Junction、P0-2 `stdin` 傳遞與 `.cmd` 解析、P0-3 CRLF 與磁碟機路徑正規化、P0-4 Python 3.9+ 解析與 RAG guidance 引號處理、P0-5 `remove_loose_object` 唯讀權限解除），確保零樹差異。

## 2. 已驗證／未驗證
- **已驗證**：
  - `PYTHONDONTWRITEBYTECODE=1 WINP0_RUN_GCP_SANDBOX=1 PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin python3 bdd-acceptance/tools/ac_trace.py --red ... --report /Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md` → 通過（exit 0；受測 SHA：`e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d`；11 筆新增案例全為真紅燈，含 `WINP0_S05_2` 於 GCP Windows 失敗）
  - `git diff 8ce619184ce5ac3cb84141804d8a806f4be94179 HEAD` → 空（0 行差異）
  - `git diff e872ecc1ad0081fd6e2d4238dcb4dbfef9fe8a2d HEAD -- tests/test_windows_p0_bdd.py docs/acceptance/windows-p0-compat.tests.md` → 空（0 行差異）
  - `PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin /bin/bash tests/run-all.sh` → 通過（exit 0；受測 SHA：`816bd48434599d68a08eaf5ff8d307070f9f72a8`；6/6 階段全綠）
  - `PYTHONDONTWRITEBYTECODE=1 WINP0_RUN_GCP_SANDBOX=1 PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin python3 bdd-acceptance/tools/ac_trace.py --run ... --red-evidence /Users/eason/playground/workflow-records/windows-p0-compat/red-p1-v2.md --report /Users/eason/playground/workflow-records/windows-p0-compat/acceptance-run-p1-v2.md` → 通過（exit 0；受測 SHA：`816bd48434599d68a08eaf5ff8d307070f9f72a8`；12/12 全綠，含 Windows 實機 267/267 測試，紅燈後測試檔無差異）
  - `git status --porcelain --untracked-files=all` → 空（工作目錄乾淨）
- **未驗證**：
  - `feat/windows-p0-compat-p1-impl-v2` 之 4.4 獨立審查、4.5 squash 合併與 4.6 整合驗證 → 依序執行。

## 3. 下一步
1. 送交獨立唯讀審查者執行 4.4 審查（`windows-p0-compat/review-p1-v2-r1.md`）。
2. 通過後依 4.5 squash 合併至 `feat/windows-p0-compat` 並執行 4.6 整合驗證。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 執行 `WINP0_S05_2` 實機 Windows 驗收須設定 `WINP0_RUN_GCP_SANDBOX=1`、`WINP0_GCP_PROJECT=wf-win-test-20261211`、`WINP0_GCP_ZONE=asia-east1-b`、`WINP0_GCP_VM=wf-win-2022`（預設值同此）；未設 `WINP0_RUN_GCP_SANDBOX=1` 時該測試以 `AC-MISSING:` skip。
