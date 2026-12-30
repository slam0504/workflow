基準 SHA：42aa188c90d61441b3baf31a79871eeb1140cc3b
受審 SHA：e8c5c1defa43184ae87a4dd3da0012667c6cf09b

本輪需修正：發現一項路徑隔離缺陷。以下程式路徑相對於 `/Users/eason/playground/workflow-rt-p3`；紀錄路徑相對於 `/Users/eason/playground/workflow-records/routing-telemetry`。

**問題清單**

1. **[阻塞] 路徑安全驗證前已有目錄寫入副作用。**  
   `teamwork-workflow/skill/scripts/init-run.sh:195` 先執行 `mkdir -p`，到第 199–210 行才呼叫具有路徑隔離檢查的 CLI。前面的檢查僅處理字串形式的暫存路徑與 `..`（第 156–163 行），未檢查父目錄 symlink。CLI 雖會拒絕 symlink（`teamwork-workflow/skill/scripts/l0-routing-telemetry.py:1015–1018`），拒絕發生時目錄建立可能已跟隨 symlink 產生副作用；錯誤處理也只移除最後一層目錄，無法清除新建的中間目錄（`init-run.sh:212–217`）。這不符合 `plan.md:73` 的違規請求不得修改檔案及第 78 行的路徑隔離契約。  
   此項依靜態程式路徑判定，未執行寫入重現；屬草案第 4.4 節第一層安全缺陷。修正應確保目錄建立本身遵守相同的路徑隔離，並補上拒絕後無目錄副作用的入口測試。

2. **[建議] 補齊規劃要求的完整回歸證據。**  
   `plan.md:222` 列有 `bash tests/run-all.sh`，但 `handoff-p3.md:37–44` 僅記錄局部測試與 selftest，未提供完整 runner 結果。這是證據缺口，不能據此推定測試失敗；本次亦受唯讀限制無法補跑。

3. **[建議] 將新增入口測試納入持續執行的測試入口。**  
   `tests/telemetry/run.sh:36–109` 未呼叫新增的 `tests/telemetry/test_init_run.sh`；目前交接是獨立執行它（`handoff-p3.md:40`）。建議納入既有 runner，避免後續僅執行遙測套件時漏掉入口回歸。

**範圍與完成條件核對**

- 變更限於交接列出的 4 檔；新增 BDD 測試與清單已由 `plan.md:340` 擴充允許範圍，未發現越界修改。依據：`git diff --name-status`，exit 0。
- BDD 測試呼叫真實 Shell／CLI，並檢查產物、事件欄位與統計，未以 mock 取代目標流程。依據：`tests/test_routing_telemetry_p3_bdd.py:38–71、161–205、321–367`。
- 紅燈提交是受審版本的祖先，且該提交至受審版本的 BDD 測試檔無差異。兩項 Git 檢查均 exit 0。
- 部分驗收報告記錄指定案例 2/2 通過、測試命令 exit 0，並明載不能作為完整合併驗收（`acceptance-run-p3.md:3、9–15`）。交接所記 exit 3 符合工具的部分驗收語意，不是測試失敗（`bdd-acceptance/tools/ac_trace.py:2305–2307`）。

**本次實測驗證**

| 測試／檢查 | 結果 |
|---|---|
| `/bin/bash -n teamwork-workflow/skill/scripts/init-run.sh` | exit 0 |
| `/bin/bash -n tests/telemetry/test_init_run.sh` | exit 0 |
| `/opt/homebrew/bin/shellcheck -S warning` 檢查上述兩檔 | exit 0，無診斷 |
| `/opt/homebrew/bin/python3 -B -m unittest discover -s tests/telemetry -p test_domain.py -v` | exit 0，9 tests，OK |
| `init-run.sh --adopted-route standard` | 預期 exit 2，明確要求 `--triage-input` |
| `init-run.sh --triage-input=` | 預期 exit 2，明確拒絕空值 |
| `init-run.sh --help` | exit 0，包含新旗標 |
| 指定版本間 `git diff --check` | exit 0 |
| 工作樹對受審版本核對、工作區狀態 | exit 0，無差異、無髒污輸出 |

**未驗證項目與原因**

- 未重跑 `tests/telemetry/test_init_run.sh`、P3 JUnit／`ac_trace.py --run`、`tests/telemetry/run.sh`、`teamwork-workflow/tests/selftest.sh` 與 `tests/run-all.sh`：這些流程會建立或刪除測試檔案，與本次嚴格唯讀要求衝突。其既有通過數僅視為交接／報告記錄，不列為本次實測。
- 未執行路徑缺陷的寫入重現，原因同上。
- 未連線確認遠端最新狀態；本機遠端追蹤 ref 與受審版本相符，不能替代即時遠端確認。

**試跑觀察**

本機已有 ShellCheck，本次已補做交接中未執行的檢查並通過。Git 讀取命令雖均回傳 exit 0，仍輸出 `xcrun_db` 暫存快取建立遭拒訊息；未申請升權，也未執行任何 Git 寫入。

審查結論：需修正