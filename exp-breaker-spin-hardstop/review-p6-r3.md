本輪需修正：八個既有反例均已改善，K/L/M/N 未削弱既有斷言；但仍重現兩項詞法缺陷，尚未達成 M6 完成條件。

基準 SHA：d623e0d91581996b418c25773d175aa40b9303b5
受審 SHA：4fe81f9475926f6f69452bd51b7b92e3c3b14b99

依 git-branch-workflow 草案 §4.4、bdd-acceptance §9 的 v4 七項與 v5 六項執行一般第 3 輪審查，非確認輪 3C。已讀指定交接、前兩輪審查、M6 切片、Final Audit R2、審查包及其原始 log。以下相對路徑均以 `/Users/eason/playground/workflow-p6` 為根目錄。

全程未修改檔案、未執行 Git 寫入。結束時 `git --no-optional-locks status --porcelain --untracked-files=all` exit 0，輸出為空。

**問題清單**

1. **[阻塞] YAML 多行 plain scalar 的續行縮排門檻逐行提高，純註解修改仍可避開停派。**

   掃描器每處理一行 plain scalar，都重新設定 `plain_min_cont_indent = 當行縮排 + 1`，而非維持該 scalar 的續行門檻。因此第三行與第二行使用相同合法縮排時，第三行可能被誤判為新節點，其開頭撇號便啟動跨行引號狀態。

   證據：[pre-audit.sh:2831](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2831)、[pre-audit.sh:2973](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2973)、[pre-audit.sh:3004](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3004)。

   實測反例：

   ```yaml
   title: hello
     world
     'foo
   # comment zero
   ```

   只將最後一行註解依序改為 `one`、`two`：

   - Ruby `YAML.safe_load` 三次均成功，解析結果皆為 `{"title":"hello world 'foo"}`，exit 0。
   - 正式 `substantive_text_lines()` 卻保留最後一行註解。
   - 正式追蹤檔指紋兩輪不同；未追蹤檔指紋亦不同。
   - 真實 `evaluate_input_payload()` 回傳 `should_trip=false`、`reasons=[]`，沒有有效修改仍被當成進展。記憶體診斷命令 exit 0。

   應維持同一 plain scalar 的續行狀態，並補上至少三行 scalar 的追蹤／未追蹤回歸案例。這是 R2 YAML 問題的未涵蓋變體，不能認定該行為已全面修復。

2. **[阻塞] Rust 一般多行字串仍在行尾清除引號狀態，字串內 `//` 修改會被刪除並誤停。**

   Rust 被列入 `single_line_quotes`，未使用反斜線續行的一般字串在每行結束時被清除引號狀態；下一行字串內容因此可能被當成註解。

   證據：[pre-audit.sh:3061](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3061)、[pre-audit.sh:3277](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3277)。

   實測反例：

   ```rust
   fn main() {
       let x = "hello
   //zero
   world";
   }
   ```

   將字串內的 `zero` 依序改成 `one`、`two`：

   - 本機 Rust parser：`rustfmt --emit stdout --edition 2021` 經 stdin 解析三份輸入，皆 exit 0，輸出保留不同的 `//…` 字串內容。
   - 正式正規化函式將三份輸入正規化為相同內容。
   - 正式追蹤檔兩輪指紋皆為 `EMPTY`；未追蹤檔三份指紋亦相同。
   - 真實斷路器回傳 `should_trip=true`、`no_progress_rounds:2>=2`、`executed_abort=false`。記憶體診斷命令 exit 0。

   應保留 Rust 一般字串的跨行狀態，補上字串內容修改不誤停及真正註解修改可收斂的對照測試。

兩項均屬第一層「規格／完成條件未達」：M6 明定保留其他語言字串內容，並讓純註解修改收斂，見 [slice-m6.md:55](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/slice-m6.md:55)、[slice-m6.md:56](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/slice-m6.md:56)。不依第二層重大三條件升級。[建議] 無另列。

**既有阻塞逐項實證核對**

本輪以 `/opt/homebrew/bin/python3 -B -c …` 抽取正式正規化、指紋函式，搭配真實斷路器於記憶體執行；診斷命令 exit 0。

| 來源與項目 | 本輪結果 |
|---|---|
| R2-1：反引號內單引號字串 | `#one`／`#two` 產生不同、非空指紋，`should_trip=false`。原始反例解除；回歸見 `tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2584`。 |
| R2-2：`don't panic` 後純註解 | 兩輪皆為 `EMPTY`，觸發 `no_progress_rounds:2>=2`。原始反例解除；回歸見同檔 `:2842`、`:2952`。但多行變體仍失敗，見阻塞 1。 |
| R1-1：引號外 shell 跳脫 | 跳脫空白後的有效 `#` 修改可區分；跳脫引號後的純註解修改收斂為 `EMPTY` 並觸發停派。 |
| R1-2：跨行 `${…}` | 兩輪有效內容指紋不同，`should_trip=false`。 |
| R1-3：heredoc delimiter 後接分號 | 本文 `#one`／`#two` 可區分，`should_trip=false`。 |
| R1-4：YAML 區塊字串 | `prompt: \|` 本文修改可區分，`should_trip=false`。 |
| Final Audit R2-1：Python 多行字串 | `# Mode`／`// Submode` 內容保留，兩輪指紋不同，未誤停。K 斷言見同檔 `:1670`。 |
| Final Audit R2-2：未追蹤純註解檔 | 三份 Python 純註解均回傳 `None`，彙整為 `EMPTY`，真實斷路器觸發停派。L 斷言見同檔 `:1977`、`:2017`。 |

因此，**八個原始反例均通過定點查核，但相關完成條件尚未全部達成**。

**K/L/M/N 與 bdd-acceptance §9**

| 核對項目 | 結果與證據 |
|---|---|
| v4-1、v4-2：實際情境、關鍵斷言 | K/L/M/N 呼叫正式 `pre-audit.sh --run-dir`，檢查指紋、遙測、停派檔及第三輪入口退出碼。沒有以 mock 取代核心判定。見 `tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1618`、`:1977`、`:2554`、`:2619`、`:2803`、`:2948`。 |
| v4-3：紅燈原因 | 已讀 p1–p4 紅燈結果，並用 `git show` 核對歷史來源：缺少 spin 設定、hard-stop 腳本及新旗標，與尚未實作的目標相符。證據為紀錄目錄 `red-p1.md:28`、`red-p2.md:28`、`red-p3.md:28`、`red-p4.md:28`。未重播歷史紅燈。 |
| v4-4、v5-1：規格與核准鏈 | `ac_trace.py --verify-chain` exit 0；核准目錄只有 v1。`--coverage-only` exit 0，10 案／10 列、無發現；此為對照檢查，非驗收。 |
| v4-5：資料來源 | 四份現存 JUnit 對應 JSONL 各 10 筆、10 個案例，全部為 `fake`；符合隔離工作區及正式腳本鏈的宣告。解析命令 exit 0；宣告見 `tests/test_exp_breaker_spin_hardstop_p4_bdd.py:381`。 |
| v4-6：測試清單 | 規格、manifest、測試名稱的 `--coverage-only` 對照通過，10 案／10 列。 |
| v4-7、v5-4：斷言未削弱 | AST 遞迴比對確認既有節點及順序保留；K/L/M/N 為新增內容。詳細數字如下，檢查 exit 0。 |
| v5-2、v5-5：非情境規則及既有分類 | 規格與 manifest 相對基準未變，`git diff --quiet` exit 0；未修改案例分類。 |
| v5-3：整合驗證命令 | 計畫包含完整 `--run`、`--verify-chain`、全套測試，未使用 `--cases`／`--regression` 或改寫退出碼。見 `docs/plans/exp-breaker-spin-hardstop-plan.md:6`。 |
| v5-6：核准紀錄身分 | v1 的 `ls-files --error-unmatch`、`diff --quiet HEAD` 均 exit 0；歷史僅有建立紀錄的 `8eeae48`，無後續修改、無核准例外。 |

測試檔靜態比對結果：

| 比對起點 | 新增／刪除 | 斷言數 | 既有 AST 保留 |
|---|---:|---:|---|
| 本輪基準 | **+1535/-0** | 206 → 358 | 是 |
| R1 受審版本 | +1109/-0 | 245 → 358 | 是 |
| R2 受審版本 | +572/-0 | 301 → 358 | 是 |
| p4 Reviewed-SHA | +2102/-0 | 152 → 358 | 是 |
| p4 紅燈 commit | +2536/-0 | 90 → 358 | 是 |

p1、p2、p3 測試相對各自最後 Reviewed-SHA 的 `git diff --quiet` 亦均 exit 0。這支持「未削弱既有斷言」，不代表案例覆蓋已完整。

**其他驗證結果**

本輪實際執行並通過：

- `bash -n teamwork-workflow/skill/scripts/pre-audit.sh`：exit 0。
- `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh`：exit 0。
- 基準至受審版本的 `git diff --check`：exit 0。
- `bash workflow-qa/check-agent-neutrality.sh --ci`：exit 0，12 targets、1 項既有豁免。
- `bash workflow-qa/doc-size-gate.sh --ci`：exit 0，列管檔案均符合上限。
- 變更範圍檢查：僅允許的兩個檔案；腳本 +1303/-13、測試 +1535/-0，沒有越界修改。
- 真實 `evaluate_batch_payload()` 記憶體重播：38 組、26 負例、12 正例；誤報率 0、召回率 1、節省比例 0.462686567，`executed_abort=false`；命令 exit 0。

已讀審查包原始 log：既有結果為 BDD 10 tests OK、selftest 241/0、紅線 37/0、門檻同步 4/0、遙測 E2E 13/0。證據：[log:4](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r3-verify.log.VuvTdW:4)、[log:249](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r3-verify.log.VuvTdW:249)、[log:289](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r3-verify.log.VuvTdW:289)、[log:315](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r3-verify.log.VuvTdW:315)。

四份現存 JUnit 均為 10 tests、0 failures、0 errors、0 skipped。上述 log 與 JUnit 是既有產物，不列為本輪重跑結果，也不能覆蓋本輪確認的反例。

**未驗證項目與原因**

- 未重跑完整 unittest、`ac_trace.py --run`、`tests/run-all.sh`、selftest、跨倉紅線／門檻／遙測 E2E：會建立產物，部分會初始化及提交合成 Git repo，不符合嚴格唯讀限制。寫入行為見 `tests/test_exp_breaker_spin_hardstop_p4_bdd.py:64`、`:188`、`:193`。
- 新反例完成正式正規化、指紋及真實斷路器查核；未完成實際寫入 `hard-stop.json` 的端到端重現。
- 未執行完整變異測試，不能宣稱所有斷言均已實證能攔截實作遭破壞。
- Final Audit R3 與合併後整合驗證尚未執行；交接將其列為後續工作，見 [handoff-p6.md:32](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/handoff-p6.md:32)。

試跑觀察：Git 讀取命令曾嘗試建立 `/tmp/xcrun_db-*` 快取，遭沙盒拒絕；讀取結果仍成功取得，未提升權限或放寬唯讀限制。

審查結論：需修正