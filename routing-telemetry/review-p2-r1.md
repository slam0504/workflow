本輪發現 1 項資料完整性阻塞：追加事件可能把原本有效的 JSONL 變成無法解析的內容，需修正後再審。

基準 SHA：254048f6a010839c19086345921afceb94702c52
受審 SHA：9370ecaeb0d037aebb29fcb2c5e1fa1680102c8c

**問題清單**

- [阻塞] **追加前未處理既有檔案缺少結尾換行的情況。**讀取端以換行切分後解析，因此接受最後一筆沒有換行的有效事件；寫入端僅在新事件尾端加換行，直接追加時會形成 `既有JSON新JSON\n`，使兩筆事件黏在同一行。正常寫入成功後，`record-outcome` 仍回 exit 0，後續查詢卻無法解析。證據：[讀取邏輯:1269](/Users/eason/playground/workflow-rt-p2/teamwork-workflow/skill/scripts/l0-routing-telemetry.py:1269)、[序列化:1319](/Users/eason/playground/workflow-rt-p2/teamwork-workflow/skill/scripts/l0-routing-telemetry.py:1319)、[直接追加:1377](/Users/eason/playground/workflow-rt-p2/teamwork-workflow/skill/scripts/l0-routing-telemetry.py:1377)、[成功回傳:1863](/Users/eason/playground/workflow-rt-p2/teamwork-workflow/skill/scripts/l0-routing-telemetry.py:1863)。
  
  本次以記憶體內位元組檢查確認：合法既有事件不帶換行，接上與實作相同的新事件序列化結果，得到 `JSONDecodeError: Extra data`；既有事件帶換行的對照組則維持兩筆有效紀錄。檢查命令 exit 0，未呼叫寫入 API。這是程式碼與位元組層級的確認，尚未執行實際檔案重現。

  此項屬第 4.4 節第一層「資料損毀缺陷」，不套用第二層重大三條件。請在持鎖期間檢查既有尾端，選擇安全補充分隔並納入大小計算，或在寫入前明確拒絕；補上實際 CLI 回歸測試，確認原紀錄完整、追加後可通過 `validate`／`summarize`。

**範圍、完成條件與交接核對**

- 實際差異共 7 檔，符合 M3 原訂範圍及追加的 BDD 測試／清單／runner 範圍；未見修改禁止變更的既有三個 L0 模組。依據：[plan.md:197](/Users/eason/playground/workflow-records/routing-telemetry/plan.md:197)、[階段調整:340](/Users/eason/playground/workflow-records/routing-telemetry/plan.md:340)，以及 `git diff --name-only <基準> <受審>` 輸出。
- HEAD 與受審版本一致；`git merge-base --is-ancestor <基準> <受審>` exit 0。本機 `origin` 追蹤參照亦與交接兩個版本一致，但未連線確認遠端即時狀態。
- 紅燈提交至受審版本的 BDD 測試與測試清單無差異：`git diff --exit-code 589e143 9370eca -- tests/test_routing_telemetry_p2_bdd.py docs/acceptance/routing-telemetry.tests.md` exit 0。測試確實透過子程序呼叫真實入口，並核對檔案內容及摘要：[測試入口:55](/Users/eason/playground/workflow-rt-p2/tests/test_routing_telemetry_p2_bdd.py:55)、[事件斷言:273](/Users/eason/playground/workflow-rt-p2/tests/test_routing_telemetry_p2_bdd.py:273)、[摘要斷言:473](/Users/eason/playground/workflow-rt-p2/tests/test_routing_telemetry_p2_bdd.py:473)。
- 保存的驗收報告明確限定為本階段 2 個案例，不能代替整體驗收；本次讀取其 JUnit，確認 4 個唯一 testcase、0 failures／errors／skipped。這是既有證據核對，並非本輪重跑結果。依據：[acceptance-run-p2.md:3](/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p2.md:3)、[案例與版本:9](/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p2.md:9)，及本次 XML 解析命令 exit 0。

**本輪實測結果**

| 測試／檢查 | 結果 |
|---|---|
| `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest discover -s tests/telemetry -p test_domain.py -v` | exit 0，9 tests，OK |
| 記憶體內直接呼叫 `_evaluate_triage_record_input` 的九格路由矩陣 | exit 0，6 組接受、3 組以 `downgrade_forbidden` 拒絕 |
| 5 個變更 Python 檔以 `ast.parse(..., feature_version=(3,9))` 檢查 | exit 0，5/5 通過；僅代表語法相容檢查 |
| `bash -n tests/telemetry/run.sh` | exit 0 |
| `git diff --check <基準> <受審>` | exit 0 |
| 核准規格雜湊比對 | 與核准紀錄相符；解析命令 exit 0 |
| `git --no-optional-locks status --porcelain=v1 --untracked-files=all` | exit 0，無變更輸出 |

**未驗證項目與原因**

嚴格唯讀限制下，未執行以下會建立、追加或刪除檔案的指令：

- `unittest discover` 的 `test_summarize.py`、`test_record.py`、`test_path_isolation.py`、`test_downgrade.py`。
- `bash tests/telemetry/run.sh`。
- BDD `junit_runner.py --out …`、`ac_trace.py --run …`。
- `bash tests/triage/run.sh`、`bash tests/breaker/run.sh`、`bash tests/integration/triage_breaker/run.sh`。

例如 [test_record.py:121](/Users/eason/playground/workflow-rt-p2/tests/telemetry/test_record.py:121) 與 [run.sh:25](/Users/eason/playground/workflow-rt-p2/tests/telemetry/run.sh:25) 會建立暫存目錄。交接記載的這些測試結果保留為執行者證據，未標成本輪獨立實測通過。實際檔案追加、併發及 I/O 失敗行為亦未重跑。

**試跑觀察**

macOS 工具啟動時嘗試建立 `/tmp/xcrun_db-*` 快取，遭唯讀環境拒絕；上述成功命令仍正常完成並回 exit 0。兩次 heredoc 檢查因 shell 無法建立暫存檔而回 exit 1，已改以不需暫存檔的 `python3 -B -c` 重跑成功。本輪未修改檔案，未執行任何 git 寫入操作。

審查結論：需修正