本輪需修正：前輪六個具體反例均已改善，K/L/M 未削弱既有斷言；但另確認兩項詞法判定缺陷，仍未達成 M6 完成條件。

基準 SHA：d623e0d91581996b418c25773d175aa40b9303b5
受審 SHA：26532196d91e70786a67ec5343afff0bd1787a77

依草案 §4.4、bdd-acceptance §9 執行獨立唯讀審查。本輪未修改檔案、未執行 Git 寫入；結束時 `git --no-optional-locks status --porcelain --untracked-files=all` exit 0，輸出為空。以下相對路徑以指定工作目錄為根目錄。

**問題清單**

1. **[阻塞] 反引號命令替換未追蹤內層引號，會刪除字串內容並誤停。**

   `backtick` 分支直接依空白更新 token 起點，遇到 `#` 就截斷至結尾反引號，沒有處理內層單引號。證據：[pre-audit.sh:2349](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2349)、[pre-audit.sh:2366](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2366)。

   實測輸入：

   ```bash
   x=`printf 'a #one'`
   printf '%s' "$x"
   ```

   將 `#zero` 依序修改為 `#one`、`#two`：

   - 三份輸入的 `bash -n`、實際執行均 exit 0，輸出分別為 `a #zero`、`a #one`、`a #two`。
   - 正式 `substantive_text_lines()` 卻全部產生相同的 `x=`printf 'a`` 正規化內容。
   - 正式 `fingerprint_text_pair()` 兩輪皆為 `EMPTY`。
   - 真實斷路器結果：`should_trip=true`、`no_progress_rounds:2>=2`、`executed_abort=false`。診斷命令 exit 0。

   這違反保留字串有效內容的完成條件。[slice-m6.md:55](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/slice-m6.md:55)。須補上反引號內引號的回歸案例。

2. **[阻塞] YAML plain scalar 內的撇號被當成引號開頭，純註解修改仍可被判為進展。**

   YAML 掃描器遇到任何單／雙引號都開啟跨行引號狀態，未區分未加引號的文字值。證據：[pre-audit.sh:2808](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2808)、[pre-audit.sh:2775](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2775)。

   實測輸入：

   ```yaml
   title: don't panic
   # comment one
   ```

   保持第一行不變，只將註解由 `zero` 改為 `one`、`two`：

   - Ruby `YAML.safe_load` 三份輸入均解析為 `{"title":"don't panic"}`，exit 0。
   - 正式正規化函式保留了第二行註解，兩輪指紋不同。
   - 真實斷路器結果：`should_trip=false`、`reasons=()`。診斷命令 exit 0。

   因此沒有有效修改時仍可能漏停，違反 M6 有效內容正規化要求。[slice-m6.md:56](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/slice-m6.md:56)。須區分 plain scalar 與引號字串，補上純註解修改的回歸案例。

上述兩項均屬第一層「規格／完成條件未達」，不依第二層重大三條件升級。[建議] 無另列。

**前輪阻塞逐項核對**

本輪抽取正式函式於記憶體執行，搭配真實斷路器；以下診斷命令最終均 exit 0，未建立測試產物。

| 前輪項目 | 本輪結果與證據 |
|---|---|
| R1-1：引號外 shell 跳脫 | 原始有效修改產生不同、非 `EMPTY` 指紋；跳脫引號後的純註解修改產生相同指紋並觸發停派。實作：[pre-audit.sh:2507](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2507)；回歸：[測試:2047](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2047)、[測試:2123](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2123)。 |
| R1-2：跨行 `${…}` | `#one`、`#two` 修改可區分，`should_trip=false`。實作：[pre-audit.sh:2444](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2444)；回歸：[測試:2229](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2229)。 |
| R1-3：heredoc delimiter 後接分號 | 原始反例兩輪指紋非空且不同，未誤停。實作：[pre-audit.sh:2189](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2189)；回歸：[測試:2303](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2303)。 |
| R1-4：YAML 區塊字串 | 原始 `prompt: \|` 內 `#one`／`#two` 可區分，未誤停；但 YAML 其他合法文字值仍有上述問題。回歸：[測試:2379](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2379)。 |
| Final Audit R2-1：Python 多行字串 | 原始 `# Mode`／`// Submode` 修改可區分，未誤停。實作：[pre-audit.sh:2139](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2139)；K 斷言：[測試:1670](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1670)。 |
| Final Audit R2-2：未追蹤純註解文字檔 | 三輪 Python 純註解均收斂為 `EMPTY`，真實斷路器觸發 `no_progress_rounds`。實作：[pre-audit.sh:3146](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:3146)；L 斷言：[測試:1977](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1977)、[測試:2017](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2017)。 |

結論限於上述原始反例已改善；兩項新反例表示尚不能認定相關行為全面修復。

**bdd-acceptance §9 核對**

| 要求 | 結果與證據 |
|---|---|
| v4-1、v4-2：實際情境與關鍵斷言 | K/L/M 呼叫真實 `pre-audit.sh --run-dir`，檢查指紋、遙測、停派檔與第三輪入口 exit 1；測試本體沒有取代這些核心腳本。證據：[測試:1618](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1618)、[測試:1983](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1983)、[測試:2554](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2554)。 |
| v4-3：紅燈原因 | 已讀 p1–p4 紅燈結果，包含缺少 spin 設定、hard-stop 腳本、未支援旗標及 replay corpus，與各階段未實作內容相符；未重播歷史紅燈。[red-p4.md:28](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/red-p4.md:28)。 |
| v4-4、v5-1：規格與核准鏈 | `--verify-chain` exit 0；目錄只有 v1。`--coverage-only` exit 0，10 案／10 列、無發現；此結果不是驗收。 |
| v4-5：資料來源 | 三份現存 JUnit 對應的 JSONL 各 10 筆，全部為 `fake`，符合合成工作區與真實腳本鏈的宣告；解析命令 exit 0。[測試:381](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:381)。 |
| v4-6：測試清單 | `--coverage-only` 核對規格、manifest 與原始碼名稱通過，10 案／10 列，exit 0。 |
| v4-7、v5-4：紅燈後及跨階段斷言 | AST 遞迴比對保留既有節點與順序；本輪基準 **+963/-0、206→301 個斷言**；相對 R1 **+537/-0、245→301**；相對 p4 Reviewed-SHA **+1530/-0、152→301**；相對 p4 紅燈 **+1964/-0、90→301**。檢查 exit 0。p1–p3 測試相對各自 Reviewed-SHA 的 `git diff --quiet` 均 exit 0。 |
| v5-2、v5-5：非情境規則與「既有」分類 | 規格與 manifest 相對基準完全未變，`git diff --quiet` exit 0；既有 `EBSH_S05_2` 行為未改。[規格:95](/Users/eason/playground/workflow-p6/docs/acceptance/exp-breaker-spin-hardstop.md:95)。 |
| v5-3：整合驗證命令 | 計畫包含完整 `--run`、`--verify-chain` 與全套測試，未使用 `--cases`／`--regression` 或改寫結束碼。[規劃書:6](/Users/eason/playground/workflow-p6/docs/plans/exp-breaker-spin-hardstop-plan.md:6)。 |
| v5-6：紀錄分支版本 | 核准檔 `ls-files --error-unmatch`、`diff --quiet HEAD` 均 exit 0；`git log -- <核准檔>` 僅有建立紀錄的 `8eeae48`。無核准例外。[核准紀錄:11](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:11)。 |

**其他驗證結果**

本輪實際執行：

- `bash -n teamwork-workflow/skill/scripts/pre-audit.sh`：exit 0。
- `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh`：exit 0。
- 指定 SHA 範圍的 `git diff --check`：exit 0。
- `bash workflow-qa/check-agent-neutrality.sh --ci`：exit 0，12 targets checked、1 項既有豁免。
- `bash workflow-qa/doc-size-gate.sh --ci`：exit 0，列管檔案均符合上限。
- 差異範圍檢查：僅允許的兩個檔案，2061 insertions、13 deletions；測試檔無刪除。
- 真實 `evaluate_batch_payload()` 記憶體重播：38 組、26 負例、12 正例，誤報率 0、召回率 1、節省比例 0.462686567，`executed_abort=false`；命令 exit 0。

已讀本輪審查包原始 log，其既有結果為 BDD 10 tests OK、selftest 241/0、紅線 37/0、門檻同步 4/0、遙測 E2E 13/0。[log:4](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r2-verify.log.U8t98n:4)、[log:249](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r2-verify.log.U8t98n:249)。三份現存 JUnit 均為 10 tests、0 failures、0 errors、0 skipped；這些是既有產物，不能覆蓋本輪確認的新反例。

**未驗證項目與原因**

- 未重跑完整 unittest、`ac_trace.py --run`、`tests/run-all.sh`、selftest、跨倉紅線／門檻／遙測 E2E：會建立產物，部分會初始化與提交合成 Git repo，不符合嚴格唯讀限制。[測試:64](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:64)、[測試:184](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:184)。
- 兩項新反例完成正式正規化函式、指紋函式與真實斷路器查核，未完成實際寫入 `hard-stop.json` 的端到端重現。
- 未執行完整變異測試，不能宣稱所有斷言均已實證可攔截實作遭破壞。
- Final Audit R3 與合併後整合驗證尚未執行；交接將其列為後續工作。[handoff-p6.md:32](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/handoff-p6.md:32)。

**試跑觀察**

Git 讀取命令曾嘗試建立 `/tmp/xcrun_db-*` 快取，遭沙盒拒絕；相關讀取最終成功，未提升權限。首次記憶體診斷因傳入原始 dict 作為 config 而 exit 1，改用正式 `parse_breaker_thresholds()` 後 exit 0；該次錯誤不列為產品測試失敗。

審查結論：需修正