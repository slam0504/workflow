本輪需修正：發現兩項第一層硬阻塞，分別是 ShellCheck 驗證失敗，以及 3C 閘門漏判第一層硬阻塞。全程未修改檔案、未執行 git 寫入。

**審查範圍**

- 基準 SHA：`139153e9c59656a88bdfcb46d1603525e74040d7`
- 受審 SHA：`ab166ce6ce804b07e2d885bc3d87ac38bd8d6476`
- 工作目錄：`/Users/eason/playground/workflow-l0-p2`
- 依據：草案第 4.4 節、git-branch-workflow 與 bdd-acceptance skills。
- 實測 HEAD 等於受審 SHA；基準與紅燈 commit 均為其祖先。diff 僅含規劃允許的四個檔案，符合 `docs/plans/workflow-l0-gates-plan.md:16`。

**問題清單**

1. **[阻塞] 新增程式碼未通過規定的 ShellCheck。**

   位置：`teamwork-workflow/skill/scripts/invoke-auditor.sh:453`、`:457`。

   實測：
   ```text
   shellcheck -S warning teamwork-workflow/skill/scripts/invoke-auditor.sh
   exit 1
   SC2337：pipefail 下，管線接 grep -q 的結束碼存在競爭條件
   ```

   本機 ShellCheck 為 `0.12.0`；以同一版本檢查基準 SHA 的腳本，結果為 `BASE_SHELLCHECK_EXIT 0`，確認是本輪新增問題。規劃明訂須通過 `shellcheck -S warning`（`docs/plans/workflow-l0-gates-plan.md:20`），因此屬第一層驗證失敗。修正時仍須維持 Bash 3.2 與禁止 heredoc／herestring 的契約。

2. **[阻塞] 3C 閘門會漏掉標題型阻塞項下的第一層硬阻塞。**

   位置：`teamwork-workflow/skill/scripts/l0-state-gate.py:740–742`。

   `_extract_blocker_blocks()` 處理阻塞標題時，遇到下一個清單項便停止，未將小節內的清單內容納入判定。純記憶體呼叫實際解析函式，重現如下：

   ```text
   - [阻塞] 測試失敗（tests/a.py:1）
   => _check_prev_audit_no_tier1(): (False, [...])

   ## [阻塞] 驗收結果
   - 第一層硬阻塞：測試失敗（tests/a.py:1）
   => _check_prev_audit_no_tier1(): (True, [])
   => blocks 僅含「## [阻塞] 驗收結果」
   ```

   標題型 `[阻塞]` 及其小節內文是既有合法格式（`teamwork-workflow/skill/references/artifacts.md:126`）。錯誤結果會被 `l0-state-gate.py:891–895` 採用，使 `prev_audit_no_tier1_blocker` 被判為真，違反 `WFL0_S04_2` 的拒絕條件（`docs/acceptance/workflow-l0-gates.md:83`）。

   須保留阻塞小節內的清單內容，並補上此格式的回歸測試。現有測試只涵蓋將「測試失敗」直接寫在阻塞清單項的形式（`tests/test_workflow_l0_gates_p2_bdd.py:698–705`）。

- **[建議]** 無額外獨立項目。

**驗證結果**

| 檢查 | 本次結果與證據 |
|---|---|
| Bash 3.2 語法 | `/bin/bash` 為 `3.2.57`；`bash -n .../invoke-auditor.sh` exit 0 |
| heredoc／herestring | 腳本內 `<<` 計數為 0 |
| ShellCheck | exit 1，兩處 SC2337，詳見阻塞 1 |
| Python 相依 | AST 檢查 imports 僅包含標準函式庫；來源為 `l0-state-gate.py:11–20` |
| CLI 結束碼與診斷 | `--help` exit 0；不符合資格的 `confirm-gate --round 2` exit 1；缺檔及無里程碑 Markdown 均 exit 2、空 stdout、stderr 有診斷且無 traceback |
| 紅燈 Phase trailer | `verify-trailers.sh --red-commit 6e2482cd70f5545f7cd934c0c7c41f36458983b9 --phase workflow-l0-gates-p2` exit 0 |
| 核准鏈 | `ac_trace.py --verify-chain .../acceptance-approval-v1.md` exit 0、結論通過；該檔已追蹤、與紀錄分支 HEAD 相同，歷史僅見建立 commit `385ab7e` |
| 紅燈後測試變更 | 六個 `test_WFL0_*` 方法 AST 完全一致：`BDD_AST_UNCHANGED 6 True`；未削弱原六項測試斷言 |
| 編碼與空白 | 四個變更檔均可 UTF-8 解碼、無 BOM、無 CR；`git diff --check` exit 0 |
| 文件品質 | `doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci` 均 exit 0 |
| 工作樹 | 審查後 `git status --porcelain --untracked-files=all` 輸出為空 |

BDD 證據另外核對如下：

- 六個 p2 案例皆已登記（`docs/acceptance/workflow-l0-gates.tests.md:10–15`）；關鍵斷言位於測試檔 `:299`、`:423`、`:469`、`:596`、`:841`、`:966`，涵蓋規格要求的路由、升級、交接及相容行為，但缺少阻塞 2 的合法格式案例。
- 紅燈原因符合尚未實作的目標：前五案缺少新腳本，第六案未拒絕 round 2（`../workflow-records/workflow-l0-gates/red-p2.md:28–33`）。保存的 JUnit 為 `13 tests / 6 failures / 0 errors`。
- 綠燈報告綁定受審 SHA，指定六案通過、例外為零（`../workflow-records/workflow-l0-gates/acceptance-run-p2.md:9–18`）；保存的 JUnit 為 `17 tests / 0 failures / 0 errors / 0 skipped`。
- 保存的 `data-sources.jsonl` 宣告為 `fake`，與測試建立合成檔案及 git repo 的方式一致（`tests/test_workflow_l0_gates_p2_bdd.py:73–94`、`:170–210`）。
- 該報告明確是**部分驗收**，不能替代 4.6／4.7 完整驗收（`acceptance-run-p2.md:1–3`）；規劃中的最終驗證指令包含完整 `--run` 與逐版核對（`docs/plans/workflow-l0-gates-plan.md:6–9`）。

**未驗證項目與原因**

- 未重跑 Python BDD／回歸測試、`test-entries.sh`、`selftest.sh`、`tests/run-all.sh`：它們會建立暫存檔、測試 repo 或輸出紀錄，不符合本次嚴格唯讀限制。上述測試的保存結果與交接宣告，未當成本次獨立重跑結果。
- 未重跑 `ac_trace.py --red`／`--run`：會建立執行目錄與證據檔；本次僅讀取既有報告、JUnit、資料來源宣告並核對程式碼。
- `test-entries.sh` 的動態相容性未獨立重跑；交接宣告為 `217 passed, 0 failed`（`handoff-p2.md:39`）。本次已確認原測試未被修改，並完成 Bash 3.2 語法與禁止 `<<` 的靜態檢查。

**試跑觀察**

- 交接記錄稱當時未安裝 ShellCheck（`handoff-p2.md:38`）；本次環境可執行，因此取得了上述實際失敗結果，不能沿用「未檢查」狀態判定通過。
- 系統 `/usr/bin/git` 起初出現無法建立 xcrun 快取的訊息；後續改用既有 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀核對，未提升權限或建立快取。

審查結論：需修正