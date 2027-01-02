本輪需修正：歷輪列出的具體反例均已解除，K/L/M/N/O/P/Q 未削弱既有斷言；但確認本輪引入新的 JS 函式本體語境回歸，仍會刪除 regex 有效內容並誤觸發停派。

基準 SHA：d623e0d91581996b418c25773d175aa40b9303b5
受審 SHA：d8a5dcec8b4d93cdec32be764f58a6cb18e92b05

依草案 §4.4、`bdd-acceptance` §9 的 v4 七項與 v5 六項執行一般第 6 輪審查，非確認輪 3C。已讀前五輪紀錄、指定交接、M6 切片、Final Audit R2、機械審查包及相關原始輸出。以下相對路徑以 `/Users/eason/playground/workflow-p6` 為根目錄。

全程未修改檔案、未執行 Git 寫入。結束時 `git --no-optional-locks status --porcelain --untracked-files=all` exit 0，標準輸出為空。

**問題清單**

1. **[阻塞] 函式運算式、箭頭函式與方法的本體未建立敘述起點，巢狀函式宣告後的 regex 內容遭刪除。**

   本輪用同一個 `is_block` 同時表示「大括號內是否為敘述區塊」與「大括號結束後能否接 regex」。函式運算式、箭頭函式及方法本體進入時，可能被設為 `is_block=False`，接著以 `stmt_start=is_block` 初始化內部狀態。因此本體開頭的巢狀 `function` 不被辨識為宣告，其結束後的合法 regex 便被當成除法；字面值內的 `//` 隨後截斷整行。

   實作證據：

   - 本體分類及內部狀態：[pre-audit.sh:3431](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3431)、[:3438](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3438)。
   - 函式宣告依賴敘述起點：[pre-audit.sh:3555](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3555)、[:3567](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3567)。
   - 結束大括號後的 regex 判定及註解截斷：[pre-audit.sh:3454](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3454)、[:3338](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3338)。

   四個獨立反例：

   ```javascript
   const f = () => { function g(){} /[//zero]/.test('x'); };
   const f = function(){ function g(){} /[//zero]/.test('x'); };
   const o = { m(){ function g(){} /[//zero]/.test('x'); } };
   class C { m(){ function g(){} /[//zero]/.test('x'); } }
   ```

   各自僅將 `zero` 依序改為 `one`、`two`，實測如下：

   | 查核 | 實測結果 |
   |---|---|
   | `/opt/homebrew/bin/node --check`，經 stdin 輸入 | 四組各三份輸入，全部 exit 0 |
   | 執行箭頭函式原位置的 regex，觀察其 `.source` | 分別為 `[//zero]`、`[//one]`、`[//two]`，全部 exit 0 |
   | 正式 `substantive_text_lines()` | 四組均截斷於巢狀函式後的 `/[`，三份內容正規化結果相同 |
   | 正式追蹤指紋 | 四組兩輪均為 `["EMPTY", "EMPTY"]` |
   | 正式未追蹤指紋 | 各組三份內容均產生相同 `U_TEXT` 指紋 |
   | 真實 `evaluate_input_payload()` | 追蹤及未追蹤情境均為 `should_trip=true`、`no_progress_rounds:2>=2`、`executed_abort=false` |
   | 從 Git 抽取 R5 正式函式執行相同反例 | 四組兩輪均有互異有效指紋，確認是本輪引入的回歸 |

   記憶體診斷命令 `/opt/homebrew/bin/python3 -c …` 最終 exit 0；未建立檔案。

   此項違反 M6 保留字面值、有效修改不得誤停的完成條件，屬第一層「規格／完成條件未達」，不依第二層重大三條件升級。規範證據：[slice-m6.md:55](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/slice-m6.md:55)。

   修正須區分本體內部的敘述語境與本體結束後的運算式語境，並加入上述變體的獨立追蹤／未追蹤回歸案例，同時保留 Q5 函式運算式除法與真正註解收斂對照。

建議：無另列。

**歷輪阻塞逐項實證核對**

本輪抽取正式正規化、追蹤／未追蹤指紋函式，搭配真實斷路器於記憶體執行；診斷命令 exit 0。下列結論限於列出的具體反例。

| 來源／項目 | 本輪實測結果 |
|---|---|
| Final Audit R2：Python 三引號內 `# Mode`、`// Submode` | 分別修改均保留有效內容，指紋可區分 |
| Final Audit R2：未追蹤 Python 純註解 | 收斂為無有效內容，觸發零進展停派；實質程式碼修改可區分 |
| R1：shell 跳脫空白後的有效 `#` | 指紋可區分，未誤停 |
| R1：shell 跳脫引號後的純註解 | 修改收斂，觸發停派 |
| R1：跨行 `${…}` | 內部 `#` 修改可區分，未誤停 |
| R1：heredoc delimiter 後接分號 | 本文修改可區分，未誤停 |
| R1：YAML 區塊字串 | 本文修改可區分，未誤停 |
| R2：反引號內單引號字串 | 字串內 `#` 保留，未誤停 |
| R2：`don't panic` 後純註解 | 修改收斂，觸發停派 |
| R3：三行 YAML plain scalar 後純註解 | 追蹤／未追蹤修改均收斂，觸發停派 |
| R3：Rust 一般跨行字串 | 字串內 `//` 保留，追蹤／未追蹤指紋可區分 |
| Rust 巢狀區塊註解對照 | 真正註解修改收斂，觸發停派 |
| R4：`if (true)` 後 regex | 追蹤／未追蹤有效修改可區分，未誤停 |
| R5：區塊、`while`、`debugger` 換行後 regex | 有效修改可區分，未誤停 |
| R5：物件除法後純註解 | 修改收斂，觸發停派 |
| R5：函式預設物件參數後 regex | 追蹤／未追蹤有效修改可區分，未誤停 |
| R5：函式解構參數後 regex | 追蹤／未追蹤有效修改可區分，未誤停 |
| Q5：函式運算式除法後純註解 | 修改收斂，觸發停派 |

因此，歷輪具體反例已解除；但因上述新回歸，不能認定詞法完成條件已全部達成。

**K/L/M/N/O/P/Q 與斷言保留**

AST（程式語法樹）遞迴比對確認既有節點及順序保留；檢查命令 exit 0：

| 比對起點 | 測試新增／刪除 | 斷言呼叫數 | 既有 AST 保留 |
|---|---:|---:|---|
| 本輪基準 | **+2726/-0** | 206 → 471 | 是 |
| R1 | +2300/-0 | 245 → 471 | 是 |
| R2 | +1763/-0 | 301 → 471 | 是 |
| R3 | +1191/-0 | 358 → 471 | 是 |
| R4 | +756/-0 | 397 → 471 | 是 |
| R5 | **+457/-0** | 425 → 471 | 是 |
| p4 Reviewed-SHA | +3293/-0 | 152 → 471 | 是 |
| p4 紅燈 commit | +3727/-0 | 90 → 471 | 是 |

p1、p2、p3 測試相對各自最後 Reviewed-SHA 的 `git diff --quiet` 均 exit 0。

K–Q 呼叫正式 `pre-audit.sh --run-dir`，檢查指紋、遙測、停派檔及入口退出碼；未以 mock 取代核心判定。位置為 `tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1598`、`:1835`、`:2024`、`:2561`、`:3133`、`:3568`、`:3867`。Q1–Q4 各自獨立修改並還原／移除檔案；Q5 檢查真正註解收斂與第三輪 exit 1，見同檔 `:3900`、`:3990`、`:4079`、`:4152`、`:4317`。

這支持既有斷言未削弱，不代表新增案例已完整涵蓋完成條件。

**bdd-acceptance §9 核對**

| 要求 | 查核結果與證據 |
|---|---|
| v4-1、v4-2：實際情境與關鍵斷言 | K–Q 驗證正式流程及結果，具有驗證價值；仍缺上述函式本體變體。證據為前述案例位置 |
| v4-3：紅燈原因 | 已讀 p1–p4 `red-pN.md:28` 起的結果，並查核歷史來源：缺 spin 設定、hard-stop 腳本、預設資格檢查、新旗標及 replay corpus，符合目標尚未實作；歷史查核命令 exit 0。未重播紅燈 |
| v4-4：規格與核准一致 | `ac_trace.py --coverage-only` exit 0，10 案／10 列、無發現；此為對照檢查，非驗收 |
| v4-5：資料來源 | 七份現存 JSONL 各 10 筆、10 個案例，全部為 `fake`；符合隔離合成工作區宣告，解析命令 exit 0。程式宣告見測試 `:381` |
| v4-6：測試清單 | 規格、manifest、測試名稱的 `--coverage-only` 對照通過 |
| v4-7、v5-4：紅燈後及跨階段斷言 | 上表差異與 AST 比對通過；p1–p3 測試未變 |
| v5-1：完整核准鏈 | 核准目錄只有 v1；`--verify-chain` exit 0 |
| v5-2、v5-5：非情境規則及既有分類 | 規格、manifest、規劃書相對基準未變，`git diff --quiet` exit 0；既有案例分類未改 |
| v5-3：整合驗證命令 | 包含完整 `--run`、`--verify-chain`、全套測試，未使用 `--cases`／`--regression` 或改寫退出碼。見 `docs/plans/exp-breaker-spin-hardstop-plan.md:6` |
| v5-6：核准紀錄身分 | 紀錄 worktree 的 `ls-files --error-unmatch`、`diff --quiet HEAD` 均 exit 0；歷史只有建立 commit `8eeae48`。無核准例外，見核准紀錄 `acceptance-approval-v1.md:11` |

**其他驗證結果**

本輪實際執行：

| 檢查 | 結果 |
|---|---|
| `bash -n teamwork-workflow/skill/scripts/pre-audit.sh` | exit 0 |
| `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh` | exit 0 |
| 指定範圍 `git diff --check` | exit 0 |
| `bash workflow-qa/check-agent-neutrality.sh --ci` | exit 0；12 targets、1 項既有豁免 |
| `bash workflow-qa/doc-size-gate.sh --ci` | exit 0；列管檔案均符合上限 |
| 基準祖先、工作樹與 HEAD 一致性 | 均 exit 0 |
| 變更範圍及 commit 訊息 | 僅允許的兩檔；腳本 +2047/-13、測試 +2726/-0；七筆 commit 均具對應 `Refs`、`Phase` |
| 新增行 `<<`／`xit(` 掃描 | 0 筆命中；檢查命令 exit 0 |
| NUL／非 UTF-8 對照 | 均走 `U_BIN`；診斷命令 exit 0 |
| 真實 `evaluate_batch_payload()` 記憶體重播 | 38 組；誤報 0/26、召回 12/12、節省比例 46.27%、`executed_abort=false`；命令 exit 0 |

已核對下列既有證據，**不列為本輪重跑結果**：

- 完整驗收綁定本輪受審版本，10/10 通過、測試退出碼 0，執行目錄為 `.scratch/ac-runs/3c91173c`。[task-65.log:5](/Users/eason/.gemini/antigravity-cli/brain/2bc448a7-dc10-4229-a8c2-161d9d1cfcba/.system_generated/tasks/task-65.log:5)
- 獨立 BDD 輸出為 10 tests、OK。[task-52.log:13](/Users/eason/.gemini/antigravity-cli/brain/2bc448a7-dc10-4229-a8c2-161d9d1cfcba/.system_generated/tasks/task-52.log:13)
- 審查包原始 log 記錄 BDD 10 tests OK、selftest 241/0、紅線 37/0、門檻同步 4/0、遙測 E2E 13/0。[log:4](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r6-verify.log.8SX1nn:4)、[log:249](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r6-verify.log.8SX1nn:249)、[log:289](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r6-verify.log.8SX1nn:289)、[log:301](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r6-verify.log.8SX1nn:301)、[log:315](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r6-verify.log.8SX1nn:315)。
- 七份現存 JUnit 均為 10 tests、0 failures、0 errors、0 skipped；解析命令 exit 0。

既有測試通過不能排除本輪確認的新回歸。

**未驗證項目與原因**

- 未重跑完整 unittest、`ac_trace.py --run`、`tests/run-all.sh`、selftest 及跨倉套件：會建立產物，部分會初始化及提交合成 Git repo，不符合嚴格唯讀限制。寫入入口見 `tests/test_exp_breaker_spin_hardstop_p4_bdd.py:64`、`:172`。
- 新反例已完成正式正規化、指紋及真實斷路器查核；未執行實際寫入 `hard-stop.json` 的端到端重現。
- 未重播歷史紅燈、未執行完整變異測試，不能宣稱所有斷言都能攔截實作遭破壞。
- 未執行合併後整合驗證及 Final Audit R3；交接將其列為後續工作。[handoff-p6.md:29](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/handoff-p6.md:29)
- 審查包記錄門檻同步使用的 sibling workflow 為基準版本；其成功不能代替合併後驗證。[原始 log:292](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r6-verify.log.8SX1nn:292)

**試跑觀察**

Git 讀取曾嘗試建立 `/tmp/xcrun_db-*` 快取，遭沙盒拒絕；相關讀取仍成功，未提升權限。記憶體載入斷路器首次缺少 `__file__` 而 exit 1，補入來源路徑後診斷完成、exit 0；該次載入錯誤未列為產品失敗。既有 stash 僅讀取清單，未操作。

審查結論：需修正