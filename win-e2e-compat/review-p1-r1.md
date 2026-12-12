本輪需修正：實測 ShellCheck 失敗，符合草案第 4.4 節的第一層硬阻塞。

**審查版本與範圍**

- 目標：`win-e2e-compat-p1` 第 1 輪。
- 工作目錄：`/Users/eason/playground/workflow-p1`；以下相對路徑均以此為準。
- 基準 SHA：`2a64895d2c2f8e9ac5b4fb45edf6f9703f02e7d8`
- 受審 SHA：`58f38cae4b21cab163198f81fcb22712b92b61e9`
- 實測 `git rev-parse HEAD origin/feat/win-e2e-compat-p1-core`：兩者均為受審 SHA。
- 已閱讀全部 8 檔差異、直接呼叫端、相關測試與指定交接紀錄。`git diff --name-only` 的結果與交接紀錄第 5 行列出的檔案一致；正式允許修改邊界仍受下述規劃書缺件限制。
- 全程未修改檔案，未執行 Git 寫入操作。

**問題清單**

1. **[阻塞] 新增的路徑檢查使必要靜態驗證失敗。**

   位置：[lib/wf-dispatch.sh:321](/Users/eason/playground/workflow-p1/lib/wf-dispatch.sh:321)。

   `*/..` 已涵蓋後面的 `[A-Za-z]:/..`，`*/../*` 已涵蓋後面的 `[A-Za-z]:/../*`。使用 ShellCheck 0.12.0，依 `tests/run-all.sh:55–59` 的方式，對全部 52 支追蹤中的 Shell 腳本執行：

   ```text
   shellcheck -S warning "${files[@]}"
   SC2221 (warning): This pattern always overrides a later one on line 321.
   SC2222 (warning): This pattern never matches because of a previous pattern on line 321.
   shellcheck: exit=1 scripts=52
   ```

   CI 也使用相同的 warning 門檻（`.github/workflows/ci.yml:36–46`）。這是已實測的驗證失敗，依草案第 4.4 節第 151 行列為硬阻塞，不適用第二層重大三條件。請移除重複模式並重跑檢查。

2. **[建議] 補上可直接查閱的正式規劃書與 M3–M5 完成條件。**

   交接紀錄 `/Users/eason/playground/workflow-records/win-e2e-compat/handoff-p1.md:13` 僅指向 `win-e2e-compat-plan-v1`。實測：

   ```text
   git rev-parse win-e2e-compat-plan-v1 win-e2e-compat-base-v1
   2a64895d2c2f8e9ac5b4fb45edf6f9703f02e7d8
   2a64895d2c2f8e9ac5b4fb45edf6f9703f02e7d8
   ```

   該 tag 的追蹤檔案清單及目前紀錄目錄中未找到本題規劃書。因此本輪能核對交接列出的行為，無法獨立確認完整完成條件與正式修改邊界。這是證據不足，未直接判定規格未達。

3. **[建議] 交接結論應區分已執行通過與跳過的檢查。**

   交接紀錄第 3 行寫「6/6 全綠」，第 25 行則明列 ShellCheck 跳過；runner 本身允許缺少 ShellCheck 時跳過（`tests/run-all.sh:55–65`）。建議改為「當時可執行項目通過，ShellCheck 未執行」，並補入本輪失敗結果。本輪環境有 ShellCheck，不能據此否定先前環境曾未安裝。

**驗證結果**

| 本輪執行項目 | 實測結果 |
|---|---|
| `/bin/bash -n` 檢查全部追蹤中的 Shell 腳本 | `PASS (52 scripts)`；Bash 3.2.57 |
| `shellcheck -S warning` 檢查全部 52 支腳本 | **exit 1**；SC2221、SC2222 |
| `git diff --check 2a64895d 58f38cae` | exit 0，無輸出 |
| `git status --porcelain=v1 --untracked-files=all` | 審查前後均無輸出 |
| 載入共用函式，以 `WF_TEST_FORCE_WINDOWS=1 PATH=/bin:/usr/bin` 解析 `bash` | `/bin/bash`，rc 0；僅證明此輸入 |
| `wf_norm_path` 接受 `C:/Gas/sub`、`C:\Gas\sub` | 兩者均輸出 `/c/Gas/sub` |
| 從實際檔案載入 `_wf_validate_safe_abs_path`，單獨測試 | `C:/Gas/ac`、`/opt/ac` → rc 0；含 `..`、反斜線、尾端或內嵌 CR → rc 4 |
| `slice-milestone.sh` 傳入不存在的 Windows milestones 路徑 | exit 1，錯誤顯示已正規化的 `/c/wf_nonexistent_win_test/milestones.md` |
| `pre-audit.sh` 傳入不存在的 Windows workdir | exit 1，錯誤顯示 `/d/wf_nonexistent_win_test/repo` |
| `invoke-auditor.sh --dry-run` 傳入不存在的 Windows slice | exit 1，錯誤顯示 `/c/wf_nonexistent_win_test/slice.md` |

上述三項不存在路徑檢查符合預期拒絕行為，只證明正規化先於存在性檢查，沒有證明完整成功流程。

其他讀檔核對：

- M3 確實逐一搜尋 PATH 目錄，先檢查可執行檔，再檢查可讀 `.cmd`（`lib/workflow-common.sh:127–168`）；新增測試涵蓋前段 `.cmd`、同目錄優先順序及略過目錄（`tests/test-config-lib.sh:410–445`）。本輪未重跑這些測試。
- M4 在驗證前僅去除單一尾端 CR（`lib/wf-dispatch.sh:629–648`），新增測試另保留雙 CR、注入字元及 traversal 拒絕案例（`tests/test-ac-dispatch.sh:831–883`）。
- T6.11 的既有斷言確實被修改（`tests/test-ac-dispatch.sh:463–469`）。交接第 16 行記載裁示理由，既有 CRLF 規格也支持合法 CRLF（`docs/acceptance/windows-p0-compat.md:69`）；但整合者裁示原文未取得，本輪不將其視為已獨立確認的授權。
- M5 的輸入正規化位於存在性檢查之前（`slice-milestone.sh:179–200`、`pre-audit.sh:443–477`、`invoke-auditor.sh:250–285`）。

**未驗證項目與原因**

- 未執行 `/bin/bash tests/run-all.sh`、三支相關測試套件及 Python unittest suites：會建立暫存目錄、fixture 或輸出檔，不符合本輪嚴格唯讀限制。相關寫入可見 `tests/helpers.sh:15–20`、`teamwork-workflow/tests/selftest.sh:88–89`、`tests/run-all.sh:92–119`。交接第 23 行的測試數與通過結果僅屬執行者紀錄，本輪未獨立重現。
- 兩項 quality gates 未重跑。
- Windows Server 2022 實機、`.cmd` 真正執行、存在之 Windows 路徑完整流程及獨立複製 fallback 未驗證；交接第 26 行將 Windows 實機複測安排於 M8。
- 正式完成條件、完整允許修改邊界及 T6.11 裁示原文未取得。唯讀 context 搜尋被工具拒絕，回覆 `interactive approval is unavailable in exec mode`，未取得額外證據。
- 未連線核對遠端目前頂端；本輪只確認本機 remote-tracking ref。

**試跑觀察**

- 系統 Git 啟動時嘗試建立 `/tmp/xcrun_db-*` 快取遭拒；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git`，唯讀查詢成功且無該訊息。
- 首次以 process substitution 載入單一驗證函式未成功，探針回傳 127；改為讀取同一段實際函式文字後重新執行，取得上表結果。首次探針無效，未列為產品缺陷。

審查結論：需修正