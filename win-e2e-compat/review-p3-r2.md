本輪需修正：原 r1 的指定修正已完成，但仍有測試用 shell 腳本未固定 LF 換行，影響 M7 的 Windows 可執行目標。

**審查版本與範圍**

- 基準 SHA：`8b40fafab9c9f938b4ebfffcf14d1855547f3358`
- 受審 SHA：`98c2adca7a75964bf1ecc895628e35a73d6fa7a0`
- 工作目錄：`/Users/eason/playground/workflow-p3`
- 依據：`/Users/eason/playground/workflow/git-branch-workflow/git-branch-workflow-draft.md:131` 的第 4.4 節。
- 本輪為第 2 輪一般審查，檢查完整基準至受審差異，並核對交接紀錄及前輪問題。

實測 HEAD 與本機 `origin/feat/win-e2e-compat-p3-test-portability` 均等於受審 SHA；`merge-base --is-ancestor` 結束碼為 0。未更新遠端參照。

**問題清單**

1. **[阻塞] LF 修正尚未涵蓋既有模擬 CLI 腳本，Windows 測試 setup 仍會產生 CRLF shell 腳本。**

   位置：`tests/test_windows_p0_bdd.py:117`、`:138`。兩處仍透過 `write_text(..., encoding="utf-8")` 寫出包含 `set -euo pipefail` 的 shell 腳本，未固定換行。

   呼叫與驗收路徑可見同檔 `:455` 建立模擬 CLI、`:486` 執行 dispatch、`:510` 要求結束碼為 0。另一個相同遺漏位於 `tests/test_swarm_research_bdd.py:293`，其共用寫檔 helper 亦使用預設文字換行；`:352` 的模擬腳本同樣包含 `set -euo pipefail`。

   本輪從實際 AST 擷取 `_make_mock_cli_bin`，在記憶體中以 Windows CRLF 換行模型捕捉其產出，再送入 `/bin/bash -s`，未建立檔案：

   ```text
   mock-bin/claude Windows CRLF model exit=1
   stderr=b'/bin/bash: line 2: set: pipefail\r: invalid option name\n'
   mock-bin/claude LF control exit=0

   mock-bin/codex Windows CRLF model exit=1
   stderr=b'/bin/bash: line 2: set: pipefail\r: invalid option name\n'
   mock-bin/codex LF control exit=0
   ```

   這是本機機制重現，並非 Windows 實機結果。雖然這些 setup 寫法已存在於基準，但本階段明確負責測試套件 Windows 適配（`/Users/eason/playground/workflow-records/win-e2e-compat/plan.md:161`），因此屬本階段完成條件未達，依第一層硬阻塞判定需修正。

   請將實際執行或載入的測試用 shell 腳本固定為 LF，沿用本輪已採用的二進位寫入方式即可；保留原斷言。

2. **[建議] 同步 M7 原有範圍檢查指令。**

   `plan.md:172` 仍只接受 `tests/`，但較新的 `plan.md:286` 已核准包含 `teamwork-workflow/tests/` 與 `workflow-qa/tests/`。建議更新舊指令，避免後續照抄得到與核准範圍矛盾的結果。本輪依較新裁示判定，未將其列為越界修改。

**前輪問題核對**

- **指定 wrapper 的 LF 問題已修正**：`tests/test_windows_p0_bdd.py:271`、`:830`，以及 `tests/test_swarm_research_bdd.py:266`、`:274` 均改用 `write_bytes(...encode("utf-8"))`。上述阻塞是其他 setup 寫入點的遺漏。
- **Junction 斷言已有明確核准**：`plan.md:285` 核准 `tests/test_cli_i18n_bdd.py:384` 的調整；生產實作 `lib/installer-lib.sh:127` 確實於 Windows 建立 Junction，不再沿用 r1 的未授權判定。
- **變更範圍符合最新定界**：實測共 18 個變更檔，允許測試路徑以外清單為 `[]`。

**驗證結果**

以下均為本輪實際執行的唯讀檢查：

| 檢查 | 結果 |
|---|---|
| `git diff --check <基準> <受審>` | 結束碼 0 |
| 6 個變更 Python 檔 AST 解析 | 全部通過 |
| Python 測試方法比對 | 基準／受審均 66 個，名稱一致 |
| `self.assert*` AST 比對 | 基準／受審均 591 次；僅核准的 Junction 斷言變更 |
| 兩個 MCP config shell 測試比對 | 還原直譯器替換、setup 初始化與註解後，內容與基準完全一致 |
| 全部 52 個追蹤 shell 檔 `/bin/bash -n` | 全部通過 |
| `shellcheck -S warning`，52 個腳本 | 結束碼 0 |
| `workflow-qa/doc-size-gate.sh --ci` | 列出的大小限制全部通過 |
| `workflow-qa/check-agent-neutrality.sh --ci` | 通過；11 個目標、1 個白名單豁免 |
| 載入 helper 並呼叫 `wf_test_python` | Bash `3.2.57(1)-release`；回傳 `/opt/homebrew/bin/python3` |
| 審查前後工作樹狀態 | `git status --porcelain --untracked-files=all` 均為空 |

已讀取交接所附的原始測試輸出：

`/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p3-r2-run-all.log`

其中 `:2975` 記錄 20 個 shell suites 通過，`:2993` 記錄 267 個 Python tests，`:2998` 記錄 66 個 tests，`:3000` 為 `OK (skipped=1)`，`:3006` 為完整檢查通過。這支持交接所述 macOS 測試結果；**屬既有輸出查核，並非本輪獨立重跑**，且 log 本身未記錄受測 SHA。

**未驗證項目與原因**

- **未執行 `/bin/bash tests/run-all.sh`、各 shell suite 或 Python unittest**：這些測試會建立檔案、執行安裝或建立測試用 Git repository，違反嚴格唯讀限制。具體見 `tests/helpers.sh:17`、`teamwork-workflow/tests/test-swarm.sh:64`、`tests/test_windows_p0_bdd.py:452`。
- **未執行 Windows Server 2022 實機驗證**：本輪未操作 VM；規劃書 `plan.md:177` 將合併後 Windows 整合重測安排於 M8。本輪 CRLF 結果僅為本機機制重現。
- **未獨立重現交接所述 `HELPERS_OK`**：`handoff-p3.md:24` 記錄其於 r1 執行；本輪僅實測不寫檔的 Python 選擇 helper。
- **未確認即時遠端頂端**：未執行會更新參照的 `git fetch`。

**試跑觀察**

系統 `git` 曾嘗試建立 `/tmp/xcrun_db-*`，遭唯讀沙箱拒絕；後續使用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成查核。另一次 heredoc 因 shell 嘗試建立暫存檔而遭拒，已改用 `python3 -B -c` 在記憶體中完成檢查，未要求寫入權限。

審查結論：需修正