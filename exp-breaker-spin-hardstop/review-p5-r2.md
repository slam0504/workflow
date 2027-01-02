本輪需修正：R1 的替換型反例已修復，舊歷史回填測試也已補齊；但純新增程式碼仍會因刪除鄰接註解而改變指紋，無有效進展的重送仍可避開停派。

基準 SHA：e073d15ae76abfac917d54758f1ee8352b0f3b7a
受審 SHA：0009eb1407c4db82c60b3ebefdf0eac9f8ae0466

本輪依草案 §4.4、bdd-acceptance §9 審查完整基準差異，重點複核 R1 修正；非 3C 確認輪。以下相對路徑以 `/Users/eason/playground/workflow-p5` 為根目錄。全程未修改檔案或執行 Git 寫入。

**問題清單**

[阻塞] 純新增程式碼仍使用未正規化的 hunk 起點，刪除鄰接註解即可改變有效指紋。

沒有有效刪除行時，`_flush_hunk()` 將新增內容錨定於 `cur_old_start`；這個值直接取自原始 hunk。刪除行雖會濾除註解，卻沒有消除其對純新增錨點的影響。證據：[pre-audit.sh:2073](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2073)、[pre-audit.sh:2149](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2149)、[pre-audit.sh:2158](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2158)。

本輪以 Git `diff --no-index --unified=0` 從記憶體管線產生真實 hunk，再執行受審檔案的原始指紋計算區段及真實斷路器函式。基準內容為：

```python
x = 1
# trailing comment
```

第一輪在兩行之間新增 `v = 2`；第二輪保留相同程式碼，只刪除下方註解。實測：

```text
保留註解：
@@ -1,0 +2 @@
+v = 2
effective: +@1:v = 2
fingerprint: diff:a1dc084236698273

刪除註解：
@@ -2 +2 @@
-# trailing comment
+v = 2
effective: +@2:v = 2
fingerprint: diff:d919352c040d0f20

兩種狀態交替六輪：
should_trip=False
reasons=[]

相同指紋連續兩輪之對照：
should_trip=True
reasons=['no_progress_rounds:2>=2']
```

`PYTHONDONTWRITEBYTECODE=1 python3 -c …` 最後以指紋應相等的斷言結束，**exit 1**。這是實測驗證失敗，依第一層規則判需修正。

新增 H 情境只測試 `v = 1 → v = 2` 的替換，未涵蓋上述純新增情況：[測試:1323](/Users/eason/playground/workflow-p5/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1323)、[測試:1337](/Users/eason/playground/workflow-p5/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1337)。因此交接所稱「鄰接註解刪改不影響指紋」尚未完整成立：[handoff-p5.md:17](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/handoff-p5.md:17)。

修正須讓純新增內容的錨點也不受註解刪改影響，同時保留跨檔案、不同有效修改位置的辨識能力，並補上此反例。

[建議] 無新增項目。

**R1 與完成條件複核**

| 項目 | 判定與證據 |
|---|---|
| R1 鄰接註解阻塞 | **部分修復，尚未解除。** 原 H 型替換案例分別刪除、改寫上下註解，記憶體檢查均得到相同指紋；純新增反例仍失敗，詳見上列阻塞。 |
| R1 舊歷史回填測試建議 | **已補齊。** I 情境明確建立只有頂層 `allowed_files`、事件缺欄位的歷史，再呼叫真實腳本，檢查舊、新事件各自範圍及不誤停：[測試:1450](/Users/eason/playground/workflow-p5/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1450)、[測試:1492](/Users/eason/playground/workflow-p5/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1492)。獨立執行原始歷史更新區段與真實領域函式，新範圍為清單及未宣告兩種情況均通過，exit 0。 |
| v5-4 跨階段測試修改 | **未發現削弱既有斷言。** 從 p4 Reviewed-SHA 到受審版本實測為 `+476/-0`；相對 R1 為 `+188/-0`。AST 遞迴比對確認原有節點與順序保留，原有 152 個斷言呼叫均完整保留，目前為 197 個；檢查 exit 0。 |
| Final Audit 語料補正 | **符合本輪數量與類型要求。** 獨立計算得到 26 負例、22 多輪負例、12 純空轉正例，震盪與無進展各 6 組；各正例前綴的連續失敗數小於 3，無越界原因。檢查 exit 0。新增測試保留舊斷言並加強限制：[測試:1649](/Users/eason/playground/workflow-p5/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1649)、[測試:1730](/Users/eason/playground/workflow-p5/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1730)。 |
| 修改範圍與版本 | `git diff --name-only BASE HEAD` 僅列出審查包允許的三個檔案；`git diff --quiet HEAD`、基準祖先檢查與最終乾淨狀態檢查均 exit 0。 |

**驗證結果**

本輪實際執行：

- `bash -n teamwork-workflow/skill/scripts/pre-audit.sh`：exit 0。
- `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh`：exit 0。
- `l0-circuit-breaker.py --batch … --thresholds …`：exit 0；38 組，誤報率 `0.0`、召回率 `1.0`、節省比例 `0.462686567`。另獨立計算節省 `31/67`，與 [report.json:21](/Users/eason/playground/workflow-p5/.scratch/exp-breaker-spin-hardstop/report.json:21) 一致。
- `ac_trace.py --coverage-only`：補齊必要 `--approval` 後 exit 0，10 案例對應 10 筆測試；此模式未執行測試。初次漏參數為 exit 2，屬審查命令錯誤。
- `ac_trace.py --verify-chain …/acceptance-approval-v1.md`：exit 0。核准檔已追蹤、與紀錄分支 HEAD 相同，歷史僅見初次新增。
- `git diff --check BASE HEAD`：exit 0；最終 `git --no-optional-locks status --porcelain --untracked-files=all`：exit 0，輸出為空。

已讀取審查包所指原始 log，其中記錄 10 tests、selftest 241/0、紅線 37/0、同步 4/0、遙測 E2E 13/0；這些是既有執行證據，沒有列為本輪重跑結果。證據：[驗證 log:4](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r2-verify.log.qP6mrj:4)、[驗證 log:249](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r2-verify.log.qP6mrj:249)、[驗證 log:289](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r2-verify.log.qP6mrj:289)、[驗證 log:301](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r2-verify.log.qP6mrj:301)、[驗證 log:315](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r2-verify.log.qP6mrj:315)。

**未驗證項目與原因**

- 未重跑完整 unittest、`ac_trace.py --run`、selftest、`tests/run-all.sh`、跨倉套件及 Final Audit：會建立檔案、暫存目錄，部分會初始化及提交合成 Git repo，不符合嚴格唯讀限制。
- 指紋與歷史回填採原始計算區段、記憶體輸入及真實領域函式驗證，未執行完整 `pre-audit.sh` 寫檔流程。
- 未重跑紅燈歷史與完整變異測試；未重新驗證 [report.json:30](/Users/eason/playground/workflow-p5/.scratch/exp-breaker-spin-hardstop/report.json:30) 的未授權繞過率，不能把報告的 `all_passed` 當成本輪完整驗收結論。

**試跑觀察**

系統 Git wrapper 嘗試建立 `/tmp/xcrun_db-*` 快取而遭唯讀沙盒拒絕；後續直接使用 Command Line Tools Git，相關檢查成功，未提升權限。歷史記憶僅用於定位唯讀規則，審查判定均已依本輪檔案與實測重新核對。

審查結論：需修正

