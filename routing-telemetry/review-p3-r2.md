基準 SHA：42aa188c90d61441b3baf31a79871eeb1140cc3b
受審 SHA：6bb01c738259ef88641ff6d853f502bfeffeb558

本輪未發現須阻塞的問題，R1 路徑缺陷已由程式修改與回歸案例處理。以下程式路徑相對於 `/Users/eason/playground/workflow-rt-p3`；紀錄路徑相對於 `/Users/eason/playground/workflow-records/routing-telemetry`。

**問題清單**

1. **[建議] 補齊完整回歸證據。** `plan.md:222` 要求執行 `bash tests/run-all.sh`，但 `handoff-p3.md:80–86` 仍只有局部測試與 selftest 結果。本次因嚴格唯讀未補跑。此為證據缺口，沒有實測失敗證據，不據此判定測試失敗。
2. **[建議] 更新交接開頭的完整變更清單。** `handoff-p3.md:10` 仍稱完整範圍為 4 檔，但實際為 5 檔，包含 R2 新修改的 `tests/telemetry/run.sh`。後者已記於 `handoff-p3.md:75–76`，建議同步修正開頭，避免接手者漏看。

**變更、完成條件與既有評語查核**

- **R1 路徑缺陷已修正。** `init-run.sh:135–152` 檢查既有路徑元件，`init-run.sh:282` 執行預檢，遙測路徑不再先呼叫 `mkdir -p`；只有 CLI 成功後才建立一般產物（`init-run.sh:305–334`）。底層先讀取、評估並驗證輸入，再進入寫入程序（`l0-routing-telemetry.py:1776–1783、1309–1327`）；目錄建立使用 `dir_fd` 與 `O_NOFOLLOW`（同檔 `976–999、1037–1049`）。這是靜態查核結論，未執行寫入重現。
- **回歸測試對應原缺陷。** 新增案例檢查 symlink 父目錄、symlink run-dir、拒絕後不留下多層目錄，以及合法多層目錄成功產生有效遙測（`tests/telemetry/test_init_run.sh:236–305`）。R1 的測試入口建議亦已處理：`tests/telemetry/run.sh:109–110` 直接呼叫該測試。
- **變更範圍符合規劃。** 實際 5 檔均由 `plan.md:217、340` 授權；`git diff --name-status` 實測 exit 0，未見其他變更。
- **BDD 測試使用真實流程。** 測試透過子程序執行 Shell／CLI，並核對產物與事件欄位（`tests/test_routing_telemetry_p3_bdd.py:38–71、161–205、383–429`），未以 mock 取代受測流程。紅燈提交為受審版本祖先，且紅燈至受審版本的 BDD 測試與清單無差異；兩項 Git 檢查均 exit 0。
- **部分驗收證據與本輪版本相符。** `acceptance-run-p3.md:9–15` 記錄指定案例 2/2 通過、測試命令 exit 0，並綁定本輪版本；本次讀取 `.scratch/ac-runs/761da03d/junit.xml`，確認 2 tests、0 failures、0 errors、無 skipped。該報告明載不能代替完整合併驗收（`acceptance-run-p3.md:3`）。

**本次實測驗證**

| 測試／檢查 | 實測結果 |
|---|---|
| `/bin/bash -n teamwork-workflow/skill/scripts/init-run.sh` | exit 0 |
| `/bin/bash -n tests/telemetry/test_init_run.sh` | exit 0 |
| `/bin/bash -n tests/telemetry/run.sh` | exit 0 |
| `/opt/homebrew/bin/shellcheck -S warning` 檢查上述三檔 | exit 0，無診斷 |
| `/opt/homebrew/bin/python3 -B -m unittest discover -s tests/telemetry -p test_domain.py -v` | exit 0，9 tests，OK |
| `init-run.sh --adopted-route standard` | 預期 exit 2，明確要求 `--triage-input` |
| `init-run.sh --triage-input=` | 預期 exit 2，明確拒絕空值 |
| `init-run.sh --help` | exit 0，包含新旗標 |
| 指定版本間 `git diff --check` | exit 0 |
| 工作樹對受審版本 `git diff --exit-code` | exit 0，無差異 |
| 停用可選鎖及快取更新的 `git status --porcelain --untracked-files=all` | exit 0，無髒污輸出 |

**未驗證項目與原因**

- 未執行 `tests/telemetry/test_init_run.sh`、`tests/telemetry/run.sh`、P3 JUnit runner／`ac_trace.py --run`、`teamwork-workflow/tests/selftest.sh`、`tests/run-all.sh`：這些流程會建立、修改或刪除測試檔案，違反本次嚴格唯讀要求。
- 交接所列 58 項入口斷言、7/7 runner 階段及 235 項 selftest 通過，僅視為既有執行紀錄，未冒充本次實測（`handoff-p3.md:82–85`）。
- 未執行路徑缺陷的寫入重現，也未即時連線確認遠端狀態；本輪結論限於指定版本、本機檔案及已取得的證據。

**試跑觀察**

Git 讀取檢查均回傳 exit 0，但 macOS Git 啟動器輸出 `xcrun_db` 暫存快取建立遭拒訊息；本次未升權、未修改檔案，也未執行任何 Git 寫入。

審查結論：通過