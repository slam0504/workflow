基準 SHA：e804c666930b80e8da83115ac1a0c51abd635649
受審 SHA：31dc9634d04ebe4159f526976ace4c7f05967671

本輪需修正：發現候選檔發布失敗仍回傳成功的問題。全程未修改檔案，未執行 Git 寫入。

**1. 問題清單**

- **[阻塞] 收尾函式會吞掉檔案操作失敗，Planner 另有候選原文遺失風險。**  
  兩支腳本以 `finalize_* ... || fin_rc=$?` 呼叫函式，Bash 因而停用函式內的 `set -e` 效果；未檢查的 `mv` 失敗後仍會執行成功訊息及 `return 0`。位置：`teamwork-workflow/skill/scripts/invoke-auditor.sh:305`、`:308`、`:332`、`:847`；`teamwork-workflow/skill/scripts/invoke-planner.sh:373`、`:376`、`:400`、`:690`。  
  唯讀反例使用受審函式原文、真實 `check-artifacts.sh` 與既有合法報告，只將 `mv` 替換為回傳 73 的函式：
  ```text
  direct process_exit=73
  current-callsite process_exit=0
  Audit report verified: /nonexistent/audit-output.md
  ```
  Planner 正規化分支還會先刪除原始候選檔，再發布正規化檔；若發布失敗，原文已被刪除且仍回傳成功。位置：`teamwork-workflow/skill/scripts/invoke-planner.sh:353`–`:358`。這屬第一層資料完整性缺陷。請明確檢查檔案操作回傳碼，發布成功後才清理候選原文，並補上失敗情境測試。

- **[建議] 更新交接紀錄的成功日誌連結，保留兩次執行結果的區別。**  
  `handoff-p5.md:25` 所連的 `m4.5-r1-verify.log` 實際記錄 `T9.1 real HOME untouched` 失敗，最後為 `test-ac-installer.sh` exit 1（該日誌 `:1898`、`:1905`）。後續成功日誌是 `m4.5-r1-verify.log.DNRZvW`，已由 `review-pack.md:41` 指向，其 `:3455`–`:3456` 記錄完整通過。因此沒有把早期失敗誤判為目前仍失敗，但交接引用應修正。

**2. 本輪實測結果**

- 逐支執行 `/bin/bash -n` 並檢查 `<<`：指定 **12 支腳本全部通過**，無 `<<`；清單依 `tests/test_sandbox_subtask_compat_p4_bdd.py:26`–`:39`。
- `workflow-qa/doc-size-gate.sh --ci`：exit 0。
- `workflow-qa/check-agent-neutrality.sh --ci`：exit 0，12 個目標通過。
- `ac_trace.py --coverage-only`：exit 0，15 個案例對照通過；此項不是驗收。
- `ac_trace.py --verify-chain acceptance-approval-v1.md`：exit 0。核准檔已追蹤、與紀錄分支 HEAD 相同，歷史僅有建立核准紀錄的 commit。
- `git diff --quiet c6246b1 31dc963 -- tests`：exit 0，紅燈後測試未修改。
- `git diff --check e804c666 31dc963`：exit 0。
- 工作樹乾淨，本機 HEAD 與遠端階段分支均符合本次送審版本。

**3. 完成條件與既有證據核對**

- 變更的 10 個檔案均在 M4.5 允許範圍內，對照 `milestones.md:136`–`:137`。
- exit 5 保留候選檔及印出收尾指令的程式路徑已存在：Planner `:695`–`:704`、Auditor `:852`–`:859`。
- Planner 的 H1→H2、Need-Clarification exit 6、驗證失敗保留原文與既有輸出保護已有實作及斷言：`invoke-planner.sh:325`–`:376`、`tests/test_sandbox_subtask_compat_p5_bdd.py:180`–`:330`；上述發布錯誤處理仍須修正。
- 安裝程式已移除全樹快取刪除，來源收集仍排除快取：`install.sh:1345`、`:1385`、`:1616`–`:1647`。
- `red-p5.md:17` 起的三項失敗均落在目標斷言，並非前置環境錯誤。
- 已讀取保存的 JUnit：**25 tests、0 failures、0 errors、0 skipped**，包含新增 3 項 P5 測試；15 筆資料來源宣告對應規格案例。來源：`.scratch/ac-runs/bc6ba865/junit.xml`、`data-sources.jsonl`。
- 後續完整回歸日誌記錄 20 套 Shell 測試及兩組 Python 測試通過；Python 共 270 與 140 項，後者略過 1 項。來源：`m4.5-r1-verify.log.DNRZvW:3421`–`:3456`。這是既有執行證據，非本輪重跑。

**4. 未驗證項目與原因**

- 未重跑 P5 unittest、完整 `ac_trace.py --run`、`tests/run-all.sh` 及安裝／卸載整合測試：會建立檔案，部分測試會初始化及提交測試 Git repository，違反本輪嚴格唯讀限制。
- 未執行真正的檔案發布失敗操作；反例僅驗證受審函式的 Bash 回傳碼行為，沒有實際搬移或刪除檔案。
- ShellCheck 未執行；既有成功日誌 `:123` 亦明列未安裝而略過，未查核 CI 補驗結果。

**5. 試跑觀察**

本機 Git／Python 啟動器曾印出無法建立 `/tmp/xcrun_db-*` 的沙盒診斷；上述唯讀查核仍取得結果。未升權或放寬唯讀限制。

審查結論：需修正

