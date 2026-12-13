# 交接紀錄：workflow-l0-gates-p3-audit-artifact-e2e（p3）

- **階段**：`workflow-l0-gates-p3-audit-artifact-e2e`（`Phase: workflow-l0-gates-p3`）
- **Worktree**：`/Users/eason/playground/workflow-l0-p3`
- **分支**：`feat/workflow-l0-gates-p3-audit-artifact-e2e`
- **起點**：tag `workflow-l0-gates-base-v3`（`84766a4635c6378b36b313802a8a0b4aa623fb7b`）
- **紅燈 commit SHA**：`19f668489eb05181901f4fa522481d2e0ec5a619`（`verify-trailers.sh --red-commit HEAD --phase workflow-l0-gates-p3` 驗證通過）
- **首輪實作 SHA**：`a0f04a2b4c000d175cd96701c2a9baf5e92e7330`
- **R1 修正 SHA**：`44a6398354c0f789e1543f854b1e20dd80aa72a5`（`fix(workflow-l0-gates): 修正命令證據辨識、子句否定範圍與超大整數參數處理`）
- **R2 修正 SHA**：`b8746a49401ca82bafe28d6d24708b1d3ecca300`（`fix(workflow-l0-gates): 補齊無冒號執行語境命令辨識與禁止列舉語意保留`）
- **最新 HEAD SHA（3C 修正）**：`c4674a052bebd4f564d7c0ff58b906e29fbbc66f`（`fix(workflow-l0-gates): 保留並列連接詞重複動詞禁止列舉語意`）
- **狀態**：已完成 `review-p3-r3.md` 唯一阻塞修正、回歸補強、雙版 Python 32/32 與 17/17 零例外驗收，經使用者授權進入 3C 確認輪

## 變更檔案清單（嚴格限於規劃 4 檔）

1. `teamwork-workflow/skill/scripts/check-artifacts.sh`（+223/-11，Bash 3.2 相容、零新增 `<<`／`<<<` heredoc／herestring、`shellcheck -S warning` 零警告）：
   - 保留原有 2 個位置參數 `<type> <file>` 100% 向後相容（不帶 `--workdir` 時行為不變）。
   - 為 `skip <file>` 新增選填 `--workdir <dir>` 與 `--base-ref <ref>`（順序不限，支援 `--opt val` 與 `--opt=val`）；用於非 `skip`、缺值、`--base-ref` 缺 `--workdir`、目錄不存在／非 git repo、`--base-ref` 無效或未知選項一律回傳 exit `2` + 空 stdout + 清楚 stderr 診斷。
   - 帶 `--workdir` 時先執行既有 `check_skip_detail` 驗證章節與白名單並擷取正規化自報路徑集合（去前導 `./`、去重排序），再以唯讀 git（`-c core.quotepath=false`，涵蓋 `--base-ref`、`HEAD` 與 unborn HEAD，加 `ls-files --full-name --others --exclude-standard`）收集真實變更與未追蹤檔集合，精準比對非白名單實檔、漏報與多報，任一不符回傳 exit `1` 並於 stderr 列出差集路徑。
2. `teamwork-workflow/skill/scripts/l0-audit-gates.py`（新增並經 R1、R2 修正，純 Python 3.9+ 標準函式庫、嚴格唯讀、exit `0`/`1`/`2`、exit `2` 時空 stdout＋清楚 stderr 診斷、零未捕捉 traceback）：
   - `verify-refs`（WF-11、`WFL0_S06_1..2`）：
     - R1／R2 修正命令證據辨識（`CMD_LABEL_PREFIX_RE`／`_is_command_invocation`／`_has_command_evidence`）：明確區分純文件／原始碼檔名（`.md`/`.txt`/`.json`/`.py` 等無參數無 `./` 與命令標籤，且純文件副檔名即使加 `實測：` 亦排除）與真實可執行命令；R2 擴充前置執行語境（不強制冒號，含 `實測執行`、`執行`、`實測`、`跑`、`呼叫`、`測試`、`驗證`、`命令`、`指令`、`run`、`ran`、`running`、`exec`、`execute`、`executed`、`command`、`cmd`、`$ ` 等），使 `實測執行 \`uname\``、`實測：\`uname\``、`ran \`uname\`` 等一般無參數命令與結束碼均通過（`rc=0`），同時保留拒絕 `README.md` 與 `src/a.py`。
     - R1 修正超大整數處理（`_parse_non_negative_int`／`_parse_report_line_number`）：`--window` 超過 12 位／64 字元或觸發 `ValueError` 時拋出 `CliInputError`（exit `2`、空 stdout、stderr 診斷、無 traceback）；報告行號錨點溢出採安全哨兵值轉回報 `REF_LINE_OUT_OF_RANGE`（exit `1`、無 traceback）；`json.loads` 同步捕捉整數轉換 `ValueError`。
   - `audit-preflight`（WF-13、`WFL0_S06_3`）：
     - R1／R2 修正寫回命令否定範圍（`CLAUSE_BREAK_RE`／`COMMA_NEW_CLAUSE_RE`／`_split_active_clause_prefix`／`_is_negated_in_same_clause`／`_scan_writeback_violations`）：僅對強句界（`。`、`；`、`;`、`！`、`!`、`？`、`?`、`\n`、英文句末 `. `）與明確轉折詞（`但`、`但是`、`不過`、`然而`、`改為`、`改用`、`instead`、`but`、`however` 等）無條件切段；遇逗號（`，`、`,`）時以遮罩反引號後之文字檢查是否出現新子句引導詞或動作動詞（`完成後`、`接著`、`然後`、`再`、`改為`、`執行`、`then`、`run` 等），區分同禁止列舉（如 `禁止執行 \`git commit\`，\`git push\``、`do not run \`git commit\`, \`git push\`, or \`git add\`.`）與跨子句後續肯定執行（如 `不得修改規格，完成後執行 \`git commit -am fix\``、`do not edit specs, then run \`git commit\`.`），並保留禁止語句內時間修飾（`禁止完成後執行 \`git commit\``）之否定語意。
3. `tests/test_workflow_l0_gates_p3_bdd.py`（新增並於 R1、R2 各自追加 1 項回歸測試）：
   - `WorkflowL0GatesP3BddTests` 6 個 BDD 驗收測試（`WFL0_S05_1..2`、`WFL0_S06_1..4`）與既有 `WorkflowL0GatesP3Regressions` 測試方法 AST 完全維持不變。
   - R1 於 `WorkflowL0GatesP3Regressions` 追加 `test_r1_cmd_evidence_clause_negation_and_huge_window_exit_2`（名稱不含 `WFL0_S`），涵蓋無參數 `pytest` 命令證據 vs `README.md`/`src/a.py` 純檔名拒絕、同子句否定 vs 跨子句／轉折後執行寫回命令攔截、5,000 位數 `--window` exit 2 無 traceback 及 5,000 位數報告行號 `REF_LINE_OUT_OF_RANGE`。
   - R2 於 `WorkflowL0GatesP3Regressions` 追加 `test_r2_exec_context_bare_cmd_and_prohibition_enumerations`（名稱不含 `WFL0_S`），涵蓋 `實測執行 \`uname\``／`實測：\`uname\``／`ran \`uname\`` 通過 vs `README.md`／`src/a.py` 拒絕，以及 9 組寫回禁止／列舉通過與跨子句肯定執行攔截正反例。
   - 3C 於 `l0-audit-gates.py` 將 `COMMA_NEW_CLAUSE_RE` 拆為 `COMMA_HARD_CLAUSE_RE`／`COMMA_VERB_CLAUSE_RE`／`COMMA_PARALLEL_CONJ_RE`（並列禁止連接詞涵蓋 `或是／或者／亦或／或／以及／及／與／or／nor`，刻意排除 `並／並且／and`），使重複動詞並列禁止列舉保留前段否定語意（rc=0），而後續肯定與時間順序子句維持攔截（rc=1）；並於 `WorkflowL0GatesP3Regressions` 尾端追加 `test_r3_parallel_conj_prohibition_enumerations`（4 組 rc=0 + 6 組 rc=1）。
4. `docs/acceptance/workflow-l0-gates.tests.md`（+6）：僅追加 p3 6 列（總計 17 列），未更動既有 p1+p2 11 列。

## 驗證與證據結果（3C 修正後重跑通過）

- **完整 17/17 零例外驗收**（`/Users/eason/playground/workflow-records/workflow-l0-gates/acceptance-run-p3.md`）：
  - `ac_trace.py --run`（傳入 `red-p1.md` + `red-p2.md` + `red-p3.md`）→ **exit 0、`結論：通過`**、**必驗案例 17 個（核准例外 0 個）：通過 17 個、未通過 0 個**（`HEAD: c4674a052bebd4f564d7c0ff58b906e29fbbc66f`，執行目錄 `.scratch/ac-runs/f65579be`）。
  - `ac_trace.py --verify-chain /Users/eason/playground/workflow-records/workflow-l0-gates/acceptance-approval-v1.md` → **exit 0、`結論：通過`**。
- **既有測試 AST 未改確認**：
  - 比對紅燈 `19f668489eb05181901f4fa522481d2e0ec5a619`（6 個 `test_WFL0_*`）與最新 `HEAD`（`c4674a05`）：`ALL 6 AST MATCH: True`；所有既有回歸測試方法均維持未改，僅尾端追加 `test_r3_parallel_conj_prohibition_enumerations`。
- **雙版 Python 測試與純標準函式庫**：
  - `PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tests -p 'test_workflow_l0_gates_*_bdd.py' -v`（Python 3.9.6）：**Ran 32 tests ... OK**。
  - `PYTHONDONTWRITEBYTECODE=1 /opt/homebrew/bin/python3 -B -m unittest discover -s tests -p 'test_workflow_l0_gates_*_bdd.py' -v`（Python 3.15.2）：**Ran 32 tests ... OK**。
- **ShellCheck 與完整整合驗證**：
  - `PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin shellcheck -S warning teamwork-workflow/skill/scripts/check-artifacts.sh` → **exit 0**（3C 未修改 `.sh` 檔）。
  - 完整 `tests/run-all.sh` 將於 p3 整合後的 §4.6 驗證節點於 `workflow-l0-integ` 全量執行並留存輸出。
- **編碼與工作樹潔淨度**：
  - 修改檔案皆通過 UTF-8 無 BOM、LF 換行與 `git diff --check` 驗證；`git status --porcelain --untracked-files=all` 為空，無 `__pycache__`。
  - 紀錄檔皆寫於 `/Users/eason/playground/workflow-records/workflow-l0-gates/`，未於紀錄 worktree 執行 `git commit`。
