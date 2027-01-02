本輪需修正：原三項阻塞已有對應補正，但文字 diff 指紋引入回歸，僅刪改鄰接註解就能讓無有效進展的重送避開停派。

基準 SHA：e073d15ae76abfac917d54758f1ee8352b0f3b7a
受審 SHA：e9881614a97ca27bc845c396cc583d6f4c36c43f

依草案 4.4、bdd-acceptance 第 9 節審查，文字依 sepia 校對。以下相對路徑均以 `/Users/eason/playground/workflow-p5` 為根目錄。

**問題清單**

[阻塞] 原始 hunk 範圍包含已被濾除的註解，導致相同有效修改產生不同指紋。

`pre-audit.sh` 先保存原始基準側範圍，再過濾註解與空白；輸出指紋時仍使用未正規化的範圍。證據：[pre-audit.sh:2128](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2128)、[pre-audit.sh:2136](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2136)、[pre-audit.sh:2078](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2078)。

本輪以兩版原始計算區段、記憶體 diff 輸入及真實斷路器函式實測：

- 基準內容為 `v = 1`，下一行為 `# baseline comment`。
- 第一輪只改成 `v = 2`，hunk 範圍為 `-1`。
- 第二輪維持 `v = 2`，只刪除該註解，範圍變成 `-1,2`。
- 兩種狀態交替六輪，沒有新的有效程式碼修改。

```text
base fingerprints=
  diff:6a1501f5da6f687d
  diff:6a1501f5da6f687d
should_trip=True
reasons=['circuit_already_open', 'no_progress_rounds:2>=2']

review fingerprints=
  diff:b09912be12db4a99
  diff:560cde6124033432
should_trip=False
reasons=[]
```

`python3 -B -c …` 對照檢查以 `assert d.should_trip` 結束，實測 exit 1。這是本輪新增的驗證失敗，屬第一層阻塞；也直接反駁交接所稱「純註解增刪不影響原程式碼 hunk 指紋」。證據：[handoff-p5.md:16](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/handoff-p5.md:16)。

修正須保留跨檔案及不同有效修改位置的辨識能力，同時排除註解／空白對範圍的影響，並新增上述回歸測試。

[建議] 補上舊歷史事件缺少 `allowed_files` 的自動化回歸測試。新增 G 情境第一輪已由新版腳本保存事件範圍，第二輪因此不會覆蓋「舊事件缺欄位」的回填分支。回填程式與本輪記憶體檢查均正確，此項不另列阻塞。證據：[測試:1309](/Users/eason/playground/workflow-p5/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1309)、[pre-audit.sh:2276](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2276)。

**原三項阻塞查核**

| 項目 | 本輪判定與證據 |
|---|---|
| 阻塞 1：語料數量與純空轉原因 | 已解除。逐筆及各正例前綴呼叫真實領域函式，得到 26 負例、22 多輪負例、12 正例，其中震盪與零進展各 6 組；正例均無越界、連續失敗數均小於 3，無預填 `actual_tripped` 鍵。記憶體檢查 exit 0。 |
| 阻塞 2：檔案與基準位置身分 | 原碰撞已修正，但未達「無回歸」。跨檔案、同檔不同位置的指紋分離檢查通過；鄰接註解反例失敗，詳見上列阻塞。 |
| 阻塞 3：事件範圍保存與回填 | 已解除原反例。新事件保存當輪範圍，回填發生在覆蓋頂層範圍之前。本輪分別檢查新版事件與缺欄位舊事件，M1／M2 均保留各自範圍且 `should_trip=False`，exit 0。證據：[pre-audit.sh:2225](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2225)、[pre-audit.sh:2276](/Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/pre-audit.sh:2276)。 |

**驗證結果**

- `bash -n teamwork-workflow/skill/scripts/pre-audit.sh`：exit 0。
- `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh`：exit 0。
- 真實 `l0-circuit-breaker.py --batch … --thresholds …`：exit 0；38 組、誤報率 `0.0`、召回率 `1.0`、節省比例 `0.462686567`。
- 記憶體重新計算上述三項指標，均與 [report.json:5](/Users/eason/playground/workflow-p5/.scratch/exp-breaker-spin-hardstop/report.json:5) 一致，exit 0。未重新驗證其中的未授權繞過率。
- `ac_trace.py --coverage-only`：exit 0，10 案例對應 10 筆測試；此模式沒有執行測試。
- `ac_trace.py --verify-chain …/acceptance-approval-v1.md`：exit 0。核准檔已追蹤、與紀錄分支 HEAD 相同，檔案歷史僅見初次新增。
- v5-4 跨階段測試審查：從 p4 的 Reviewed-SHA 到本輪 HEAD，測試檔確為 `+288/-0`。AST 遞迴比對確認原有節點與順序保留；新增 F／G 呼叫真實腳本，新增語料斷言未取代或削弱既有斷言。檢查 exit 0。
- `git diff --check`：exit 0；變更僅限允許的三個檔案。最終 `git --no-optional-locks status --porcelain --untracked-files=all`：exit 0，無變更輸出。

對照審查包所指的原始 log，確有 10 tests、selftest 241/0、紅線 37/0、同步 4/0、遙測 E2E 13/0 的紀錄；這些是既有執行證據，未當成本輪重跑結果。證據：[驗證 log:4](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r1-verify.log.DSH6Ma:4)、[驗證 log:249](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r1-verify.log.DSH6Ma:249)、[驗證 log:289](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r1-verify.log.DSH6Ma:289)、[驗證 log:301](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r1-verify.log.DSH6Ma:301)、[驗證 log:315](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m5-r1-verify.log.DSH6Ma:315)。

**未驗證項目與原因**

- 未執行完整 unittest、`ac_trace.py --run`、selftest、`tests/run-all.sh`、跨倉三套件及 Final Audit：會建立檔案、暫存目錄，部分會建立及提交合成 Git repo，不符合嚴格唯讀限制。
- 指紋及歷史回填實測使用原始計算區段、記憶體輸入與真實領域函式，未驗證完整 `pre-audit.sh` 寫檔流程。
- 未重跑紅燈歷史與完整變異測試；未將既有通過數視為已排除本輪反例。

**試跑觀察**

Git 讀取指令出現 xcrun 嘗試建立 `/tmp` 快取而遭沙盒拒絕的訊息；未提升權限。初次 heredoc 檢查也因 shell 需要暫存檔而未啟動，後改用不建立檔案的 `python3 -B -c`。語料檢查曾因把描述字串中的 `actual_tripped` 誤當資料鍵而失敗；改成遞迴檢查 JSON 鍵後通過，未修改受審資料。

審查結論：需修正