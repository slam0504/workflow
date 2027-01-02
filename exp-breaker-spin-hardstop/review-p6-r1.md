本輪需修正：原始兩個反例已改善，但仍確認四類詞法缺陷，會造成有效修改誤停或純註解修改漏停，尚未達成 M6 完成條件。

基準 SHA：d623e0d91581996b418c25773d175aa40b9303b5
受審 SHA：e39e7c5a2d64f161801a33760bed68a217cd85ff

審查依草案 4.4、bdd-acceptance 第 9 節執行。以下相對路徑以 `/Users/eason/playground/workflow-p6` 為根目錄。全程未修改檔案、未執行 Git 寫入；工作樹內容與受審版本一致，`git --no-optional-locks status --porcelain --untracked-files=all` exit 0、輸出為空。

**問題清單**

**[阻塞] 1. 未處理引號外的 shell 跳脫，造成兩種相反誤判。**

掃描器只在引號內處理反斜線；引號外仍直接依前一字元判斷 `#` 是否為註解，並將跳脫的引號當成字串開頭。證據：[pre-audit.sh:2246](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2246)、[pre-audit.sh:2300](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2300)、[pre-audit.sh:2328](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2328)。

有效內容遺失的反例：

```bash
printf '%s\n' a\ #one
```

以 `#zero` 為基準，兩輪改成 `#one`、`#two`：

- `bash -n` 與實際執行皆 exit 0；輸出分別為 `a #one`、`a #two`。
- 正式 `fingerprint_text_pair()` 兩輪皆回傳無有效差異，彙整為 `["EMPTY", "EMPTY"]`。
- 真實斷路器回傳 `should_trip=true`、`no_progress_rounds:2>=2`。

純註解漏停的反例：

```bash
echo \"
# comment 1
```

只將第二行改成 `comment 2`、`comment 3`，shell 每次輸出皆相同；掃描器卻保留註解，未追蹤檔產生三個不同的 `U_TEXT` 指紋。追蹤檔的兩輪診斷亦得到不同指紋、`should_trip=false`。這同時違反有效內容保留與純註解收斂要求。

**[阻塞] 2. 參數展開狀態每行重設，多行 `${…}` 內的有效 `#` 仍被刪除。**

`param_brace_depth` 在每一行重新設為零，無法保留跨行參數展開狀態。證據：[pre-audit.sh:2236](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2236)、[pre-audit.sh:2270](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2270)。

```bash
unset v
printf '%s' ${v:-
#one}
```

以 `#zero` 為基準，兩輪改成 `#one`、`#two`。三份輸入的 `bash -n` 與實際執行皆 exit 0，實際輸出不同；正式指紋卻為 `["EMPTY", "EMPTY"]`，真實斷路器誤觸發 `no_progress_rounds:2>=2`。

**[阻塞] 3. heredoc delimiter 後接分號時無法辨識，本文仍被當成註解。**

delimiter 正規表示式的結尾條件未接受 `;`。證據：[pre-audit.sh:2045](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2045)、[pre-audit.sh:2188](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2188)。

```bash
cat <<EOF; :
#one
EOF
```

`#zero`、`#one`、`#two` 三份輸入的 `bash -n` 均 exit 0，但本文修改被刪除，兩輪指紋均為 `EMPTY`，真實斷路器回傳 `should_trip=true`。對照組 `cat <<EOF` 能正確保留本文，問題可定位在 delimiter 辨識條件。本輪未執行 heredoc 本體。

**[阻塞] 4. YAML 區塊字串仍被當成一般 shell 註解處理。**

`.yaml`／`.yml` 被分到 `hash` 模式，卻沒有追蹤 YAML 區塊字串。證據：[pre-audit.sh:2105](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2105)、[pre-audit.sh:2197](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2197)、[pre-audit.sh:2300](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2300)。

```yaml
prompt: |
  #one
```

本輪使用 Ruby YAML parser 實測，`#one`、`#two` 分別解析為不同字串，命令皆 exit 0。正式指紋卻將兩者正規化成相同內容；相對基準的兩輪指紋均為 `EMPTY`，造成誤停。這不符合 M6「不得刪除字串內或無法確定為註解之內容」的要求。

上述四項均屬第一層「規格／完成條件未達」，不依第二層重大三條件升級。各項修正須補上相應回歸案例。[建議] 無另列。

**原始阻塞與回歸查核**

本輪以 `/opt/homebrew/bin/python3 -B -c …` 在記憶體抽取正式函式，搭配真實斷路器執行；診斷命令 exit 0，結果如下。這些是定點查核，並非完整寫檔端到端驗收。

| 查核項目 | 實測結果 |
|---|---|
| 原始阻塞 1：Python 三引號字串內修改 `# Mode`／`//` | 有效內容保留，修改可區分；原始反例已解除。實作：[pre-audit.sh:2138](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2138)。 |
| 原始阻塞 2：未追蹤 `src/new.py` 連續修改純註解 | 三次均回傳 `None`，彙整為 `EMPTY`；兩輪後真實斷路器觸發 `no_progress_rounds`。實作：[pre-audit.sh:2426](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2426)。 |
| 未追蹤實質程式碼 | `x=1`、`x=2` 指紋不同。 |
| binary | NUL 與非 UTF-8 輸入均走 `U_BIN`，不同內容維持不同指紋。 |
| attributes `-diff`／`diff=binary` | 使用真實 `git check-attr`，經 stdin 提供暫態 attributes；兩種設定均走 `U_BIN`，不同內容維持不同指紋，子程序皆 exit 0。實作：[pre-audit.sh:2400](/Users/eason/playground/workflow-p6/teamwork-workflow/skill/scripts/pre-audit.sh:2400)。 |
| 跨檔／同檔位置 | 相同文字修改分別套用不同檔案，或同檔不同位置，指紋均可區分。 |
| 純註解對照 | Python、C、一般 shell 註解修改可收斂；刪除相鄰 Python 註解不改變既有實質修改的指紋。但 shell 跳脫引號反例仍失敗，見阻塞 1。 |

因此，兩個原始範例通過，尚不能認定兩項阻塞所涵蓋的行為已完整修復。

**bdd-acceptance 第 9 節核對**

- **v5-4 零削弱斷言：通過本輪靜態查核。** 相對本輪基準，測試檔為 **+426/-0**；AST 遞迴比對確認既有節點及順序保留，斷言呼叫由 **206 增至 245，移除 0**。相對 p4 Reviewed-SHA 的累計差異為 **+993/-0**；p1、p2、p3 各自測試相對其 Reviewed-SHA 均未變。檢查命令 exit 0。
- K／L 確實呼叫正式 `pre-audit.sh`，並檢查指紋、遙測及停派結果，未以 mock 取代受測判定。證據：[測試:1670](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1670)、[測試:1975](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1975)、[測試:2017](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:2017)。目前問題是案例覆蓋不足，未發現既有斷言被削弱。
- 原有紅燈報告記錄的 `--run-dir` 不支援、缺少 replay corpus，與當時目標功能尚未實作相符；本輪未回放歷史紅燈。[red-p4.md:28](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/red-p4.md:28)。
- 規格、清單與案例分類未變；`--coverage-only` 核對 **10 案／10 列，exit 0**。資料來源程式宣告與現存兩份 JSONL 均為 `fake`，各 10 筆，符合合成工作區的測試方式。[測試:381](/Users/eason/playground/workflow-p6/tests/test_exp_breaker_spin_hardstop_p4_bdd.py:381)。
- 核准目錄只有 v1；`--verify-chain` exit 0。核准檔的 `ls-files --error-unmatch`、`diff --quiet HEAD` 均 exit 0，歷史僅有建立紀錄的 `8eeae48`。無核准例外。
- 整合驗證計畫包含完整 `--run` 與 `--verify-chain`，未使用 `--cases`／`--regression` 或改寫結束碼。[規劃書:6](/Users/eason/playground/workflow-p6/docs/plans/exp-breaker-spin-hardstop-plan.md:6)。

**其他驗證結果與既有證據**

本輪以下命令皆 exit 0：

- `bash -n teamwork-workflow/skill/scripts/pre-audit.sh`
- `/opt/homebrew/bin/shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh`
- 指定基準至受審版本的 `git diff --check`
- `bash workflow-qa/check-agent-neutrality.sh --ci`：12 targets checked。
- `bash workflow-qa/doc-size-gate.sh --ci`：列管檔案均符合上限。

差異只涉及允許的兩個檔案，沒有越界修改；Git 差異統計為 **804 insertions、13 deletions**，其中測試檔無刪除。

記憶體呼叫真實 `evaluate_batch_payload()` 重播 38 組語料，結果與 [report.json:3](/Users/eason/playground/workflow-p6/.scratch/exp-breaker-spin-hardstop/report.json:3) 一致：誤報 **0/26**、召回 **12/12**、節省 **31/67＝46.27%**。報告中的外層攔截 **0/5** 本輪未重跑。

已讀 `review-pack-m6.md` 及其原始 log：既有結果為 BDD 10 tests OK、selftest 241/0、紅線 37/0、門檻同步 4/0、遙測 E2E 13/0。[原始 log:4](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r1-verify.log.R3hsTP:4)、[原始 log:249](/Users/eason/playground/ai-agent-loop/.scratch/tw-exp-e1-breaker-20270102/logs/m6-r1-verify.log.R3hsTP:249)。現存兩份 JUnit 亦均為 10 tests、0 failures、0 errors、0 skipped；這些屬既有執行證據，不列為本輪重跑結果，也不能覆蓋本輪確認的反例。

**未驗證項目與原因**

- 未執行完整 unittest、`ac_trace.py --run`、`tests/run-all.sh`、selftest 與跨倉套件：它們會寫入產物，部分會初始化及提交合成 Git repo，不符合嚴格唯讀限制。
- 未執行 Final Audit R3；交接亦將其列為合併後工作。[handoff-p6.md:29](/Users/eason/playground/workflow-records/exp-breaker-spin-hardstop/handoff-p6.md:29)。
- 新反例尚未完成寫檔端到端重現；本輪證據涵蓋正式正規化函式、指紋函式及真實斷路器，不包含實際產生 `hard-stop.json`。
- 未執行完整變異測試，不能宣稱全部測試都能攔截實作被破壞的情況。

試跑觀察：Git 讀取命令曾嘗試建立 `/tmp/xcrun_db-*` 快取，遭沙盒拒絕；相關讀取仍成功回傳，未提升權限或放寬唯讀限制。

審查結論：需修正