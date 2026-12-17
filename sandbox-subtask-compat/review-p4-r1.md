基準 SHA：44a1ddcdc0db3218cc363de08dbbd4a445a3df68
受審 SHA：2b832a7fbeb1224f643655f8efa42bd03eede82d

本輪需修正：`SBX_S05_2` 的測試自行放寬已核准的靜態契約，因此既有 15/15 報告不足以證明完成條件全部達成。

以下 repo 路徑相對於 `/Users/eason/playground/workflow-p4`；紀錄路徑為 `../workflow-records/sandbox-subtask-compat/`。

**問題清單**

1. **[阻塞] `SBX_S05_2` 未依核准規格驗證，新增了未核准的字串例外。**

   規格要求全部受影響腳本不得含 `<<`；共用契約更明確包含註解與字串：`docs/acceptance/sandbox-subtask-compat.md:100`、`docs/plans/sandbox-subtask-compat-plan.md:22`。

   測試卻先移除兩處 `<<<審查包結束>>>` 再檢查：`tests/test_sandbox_subtask_compat_p4_bdd.py:189`、`:197`。本輪對相同 12 支腳本執行**不排除字串**的唯讀檢查，**exit 1**，找到：
   
   - `teamwork-workflow/skill/scripts/check-artifacts.sh:1104`
   - `teamwork-workflow/skill/scripts/check-artifacts.sh:1105`

   已實證確認基準版本也有這兩處，並非本輪新增；但這只能證明既有衝突，不能授權放寬本階段驗收。規格 diff 為空，核准紀錄亦未列此例外：`git diff --exit-code 44a1ddc 2b832a7 -- docs/acceptance/sandbox-subtask-compat.md` **exit 0**；`../workflow-records/sandbox-subtask-compat/acceptance-approval-v1.md:11`。

   交接引用 `milestones.md:8` 作為例外依據也不成立：該行實為 M2 高風險操作說明，靜態禁令位於該檔 `:13`。參見 `../workflow-records/sandbox-subtask-compat/handoff-p4.md:17`。

   此項屬第一層「規格／完成條件未達」。應由整合者取得明確規格修訂核准，或在另行授權的修改範圍內滿足原契約，再更新測試與驗收證據。

2. **[建議] 將「無網路自動降級」改成實作實際支援的條件。**

   `README.md:140`、`teamwork-workflow/skill/references/runtime-adapters.md:48`、`teamwork-workflow/teamwork-spec.md:43` 宣稱無網路會自動切換 `host-subtask`。實作僅檢查 CLI 是否可解析，沒有網路判斷；CLI 執行失敗會直接回傳其結束碼：`lib/wf-dispatch.sh:922`、`:1177`。

   建議寫明：`auto` 在 CLI 缺失時降級；CLI 存在但無法連網時，可明確指定 `host-subtask`。此問題未符合第二層「錯了不報錯」條件，列為建議。

**BDD 與文件核對**

- `SBX_S05_1`：四份核心文件均包含指定機制與唯讀反自審條款，本輪實際單獨執行該測試，**1 test、OK、exit 0**。斷言位置：`tests/test_sandbox_subtask_compat_p4_bdd.py:83` 至 `:150`。兩份參考文件亦已補上 plan 模式與指標：`teamwork-workflow/skill/references/roles.md:58`、`:115`；`teamwork-workflow/skill/references/artifacts.md:133`、`:162`。文件行為誤述另列建議 2。
- 紅燈原因符合目標：原始 JUnit 為 **2 tests、1 failure、0 errors、0 skipped**；失敗列出四份文件缺少的條款，`SBX_S05_2` 當時已通過。證據：`.scratch/ac-runs/0330e7bf/junit.xml:3`；`../workflow-records/sandbox-subtask-compat/red-p4.md:28`。
- 紅燈後未修改測試：`git diff --exit-code 76e7465 2b832a7 -- tests` **exit 0**；紅燈 commit 有正確 Phase trailer，且為受審版本祖先。
- 資料來源宣告與測試一致：p4 直接讀取文件並執行真實腳本，宣告為 fake，未替換受測腳本：`.scratch/ac-runs/0330e7bf/data-sources.jsonl:1`、`:2`；`tests/test_sandbox_subtask_compat_p4_bdd.py:66`、`:158`、`:213`。
- 完整驗收報告確實記載 **15/15、0 例外、測試指令 exit 0**，綁定受審版本，並列出四階段紅燈追溯：`../workflow-records/sandbox-subtask-compat/acceptance-run-p4.md:7`、`:12`、`:39`。其結果仍受阻塞項 1 的測試缺口限制。
- 八個變更檔均在 p4 允許範圍內；未修改規格或既有測試。依據：`docs/plans/sandbox-subtask-compat-plan.md:19`；本輪 `git diff --stat 44a1ddc 2b832a7` 輸出。

**本輪實際驗證**

| 檢查 | 結果 |
|---|---|
| `ac_trace.py --verify-chain`，輸入目錄內唯一 v1 | exit 0 |
| 核准檔 `git ls-files --error-unmatch`、與 HEAD 比對 | 通過；歷史僅建立紀錄 |
| `ac_trace.py --coverage-only` | exit 0；15 案例、15 列，非驗收 |
| `SBX_S05_1` 單獨 unittest | exit 0 |
| 12 支受影響腳本 `/bin/bash -n` | 全部 exit 0 |
| 按測試既有例外檢查 `<<` | 通過 |
| 按原契約、不排除字串檢查 `<<` | **exit 1，兩處違反** |
| `doc-size-gate.sh --ci` | exit 0，全部受管文件符合上限 |
| `check-agent-neutrality.sh --ci` | exit 0，12 targets、1 exempted |
| `git diff --check 44a1ddc 2b832a7` | exit 0 |
| 審查前後工作樹狀態 | 無變更 |

**未驗證項目與原因**

- 未重跑完整 `SBX_S05_2`、15 案例 `ac_trace.py --run`、`--red`、`junit_runner.py` 或 `tests/run-all.sh`：會建立暫存目錄、測試 fixture 或報告，違反嚴格唯讀要求。
- 完整驗收報告所指向的綠燈原始執行目錄目前不存在，無法直接核對其 JUnit 與 `data-sources.jsonl`；該路徑位於系統暫存區：`../workflow-records/sandbox-subtask-compat/acceptance-run-p4.md:23`。本輪已確認目錄不存在。
- 留存回歸摘要記載 20 套 shell suites、270 與 136 個 Python tests，其中 **1 skip、shellcheck 未執行**；不能視為全部檢查均已執行。證據：交接所指 `review-pack.md:55`、`:60`、`:69`。CI shellcheck 結果未查核。
- Teamwork Final Audit 與合併後 4.6 驗證仍是交接列出的後續工作，本輪未替其背書：`../workflow-records/sandbox-subtask-compat/handoff-p4.md:27`。

**試跑觀察**

macOS Git 啟動器輸出無法建立 `/tmp/xcrun_db-*` 快取的訊息，但上述唯讀 Git 查詢仍取得有效輸出與列示結束碼。本輪未修改檔案、未執行 Git 寫入，也未放寬權限。

審查結論：需修正