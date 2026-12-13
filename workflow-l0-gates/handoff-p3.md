# 交接紀錄：workflow-l0-gates-p3-audit-artifact-e2e（p3）

- **階段**：`workflow-l0-gates-p3-audit-artifact-e2e`（`Phase: workflow-l0-gates-p3`）
- **Worktree**：`/Users/eason/playground/workflow-l0-p3`
- **分支**：`feat/workflow-l0-gates-p3-audit-artifact-e2e`
- **起點**：tag `workflow-l0-gates-base-v3`（`84766a4635c6378b36b313802a8a0b4aa623fb7b`）
- **紅燈 commit SHA**：`19f668489eb05181901f4fa522481d2e0ec5a619`（`verify-trailers.sh --red-commit HEAD --phase workflow-l0-gates-p3` 驗證通過）
- **最新 HEAD SHA**：`a0f04a2b4c000d175cd96701c2a9baf5e92e7330`
- **狀態**：實作、回歸測試與完整 17/17 零例外驗收完成，待獨立審查（4.4）

## 變更檔案清單（嚴格限於規劃 4 檔）

1. `teamwork-workflow/skill/scripts/check-artifacts.sh`（+223/-11，Bash 3.2 相容、零新增 `<<`／`<<<` heredoc／herestring、`shellcheck -S warning` 零警告）：
   - 保留原有 2 個位置參數 `<type> <file>` 100% 向後相容（不帶 `--workdir` 時行為不變）。
   - 為 `skip <file>` 新增選填 `--workdir <dir>` 與 `--base-ref <ref>`（順序不限，支援 `--opt val` 與 `--opt=val`）；用於非 `skip`、缺值、`--base-ref` 缺 `--workdir`、目錄不存在／非 git repo、`--base-ref` 無效或未知選項一律回傳 exit `2` + 空 stdout + 清楚 stderr 診斷。
   - 帶 `--workdir` 時先執行既有 `check_skip_detail` 驗證章節與白名單並擷取正規化自報路徑集合（去前導 `./`、去重排序），再以唯讀 git（`-c core.quotepath=false`，涵蓋 `--base-ref`、`HEAD` 與 unborn HEAD，加 `ls-files --full-name --others --exclude-standard`）收集真實變更與未追蹤檔集合，精準比對非白名單實檔、漏報與多報，任一不符回傳 exit `1` 並於 stderr 列出差集路徑。
2. `teamwork-workflow/skill/scripts/l0-audit-gates.py`（新增，`chmod +x`，純 Python 3.9+ 標準函式庫、嚴格唯讀、exit `0`/`1`/`2`、exit `2` 時空 stdout＋清楚 stderr 診斷、零未捕捉 traceback）：
   - `verify-refs`（WF-11、`WFL0_S06_1..2`）：解析清單型與標題型 `[阻塞]` 區塊（忽略 fenced code block 內假 `[阻塞]`、排除 `[建議]`、通過報告允許空佔位符），擷取 `path:line`/`path:start-end`/`#L<n>`/`第 N 行`/`line N` 引用與命令實測證據，檢查 `REF_PATH_ESCAPE`（含 `..` 與既有／斷鏈 symlink，絕不讀取越界檔）、`REF_PATH_MISSING`、`REF_LINE_OUT_OF_RANGE`、`REF_SYMBOL_NOT_IN_WINDOW`（±`--window` 行視窗）與 `REF_BLOCKER_NO_EVIDENCE`。
   - `audit-preflight`（WF-13、`WFL0_S06_3`）：嚴格校驗 `--rulings-json` 結構與巢狀型別（畸形 JSON／null 欄位／型別錯回傳 exit `2` + 空 stdout 無 traceback），並檢核四項治理規則：`AC_REF_UNREGISTERED`（比對 `--context-map` 行內 `[ac:...]` 與 Markdown 表格）、`RAG_SOURCE_HASH_MISMATCH`、`RAG_DRAFT_CLASS_C_BLOCK` 與 `READONLY_WRITEBACK_FORBIDDEN`（子句級排除純規範否定句，同時攔截轉折實作與可執行脈絡之寫回指令）。
3. `tests/test_workflow_l0_gates_p3_bdd.py`（新增）：`WorkflowL0GatesP3BddTests` 6 個 BDD 驗收測試（`WFL0_S05_1..2`、`WFL0_S06_1..4`，含跨工作目錄全 L0 CLI `exit 0/1/2` 與目標 repo 零異動 E2E）及獨立類別 `WorkflowL0GatesP3Regressions` 5 個邊界回歸測試（標題型 `[阻塞]` 與 `[建議]` 排除、symlink 逃逸、畸形 JSON／null／無效輸入 exit 2、規範否定句 vs 轉折寫回指令、unborn HEAD／UTF-8 檔名／旗標順序與 exit 2）。
4. `docs/acceptance/workflow-l0-gates.tests.md`（+6）：僅追加 p3 6 列（總計 17 列），未更動既有 p1+p2 11 列。

## 驗證與證據結果

- **紅燈 commit `Phase:` trailer 驗證**：
  - `bash git-branch-workflow/skill/scripts/verify-trailers.sh --red-commit HEAD --phase workflow-l0-gates-p3` → **exit 0**（`commit=19f668489eb05181901f4fa522481d2e0ec5a619, phase=workflow-l0-gates-p3`）。
- **紅燈證據**（`/Users/eason/playground/workflow-records/workflow-l0-gates/red-p3.md`）：
  - `ac_trace.py --red WFL0_S05_1 WFL0_S05_2 WFL0_S06_1 WFL0_S06_2 WFL0_S06_3 WFL0_S06_4 --phase workflow-l0-gates-p3` → **exit 0、`結論：通過`**、6/6 真實紅燈（`HEAD: 19f668489eb05181901f4fa522481d2e0ec5a619`，`當時執行`）。
- **完整 17/17 零例外驗收**（`/Users/eason/playground/workflow-records/workflow-l0-gates/acceptance-run-p3.md`）：
  - `ac_trace.py --verify-chain .../acceptance-approval-v1.md` → **exit 0、`結論：通過`**。
  - `ac_trace.py --run`（不帶 `--cases`、不帶 `--regression`，傳入 `red-p1.md` + `red-p2.md` + `red-p3.md`）→ **exit 0、`結論：通過`**、**必驗案例 17 個（核准例外 0 個）：通過 17 個、未通過 0 個**（`HEAD: a0f04a2b4c000d175cd96701c2a9baf5e92e7330`，p1/p2 跨 squash 追溯零例外通過）。
- **原 6 個 `test_WFL0_*` AST 未改確認**：
  - 比對 `19f668489eb05181901f4fa522481d2e0ec5a619` 與 `a0f04a2b4c000d175cd96701c2a9baf5e92e7330`：`BDD_AST_UNCHANGED 6 True`，且排除 `WorkflowL0GatesP3Regressions` 後原測試模組 AST 完全一致（`ORIGINAL_TEST_MODULE_AST_UNCHANGED_EXCEPT_NEW_REGRESSION_CLASS True`）；回歸方法名均不含 `WFL0_S`。
- **Shell 語法、ShellCheck 與既有相容測試**：
  - `PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin shellcheck -S warning teamwork-workflow/skill/scripts/check-artifacts.sh` → **exit 0（ShellCheck 0.12.0，零警告輸出）**。
  - `/bin/bash -n teamwork-workflow/skill/scripts/check-artifacts.sh` → **exit 0**（Bash 3.2.57，diff 中 `<<` 計數為 0）。
  - `/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/selftest.sh` → **exit 0（PASS=220 FAIL=0）**。
  - `/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-entries.sh` → **exit 0（217 passed, 0 failed）**。
  - `/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-swarm.sh` → **exit 0（70 passed, 0 failed）**。
- **雙版 Python 測試與純標準函式庫**：
  - `python3`（Python 3.9.6）：`Ran 29 tests ... OK`（p1 + p2 + p3 + regressions 全過）。
  - `/opt/homebrew/bin/python3`（Python 3.15.2）：`Ran 29 tests ... OK`（p1 + p2 + p3 + regressions 全過）。
  - `l0-audit-gates.py` AST imports 僅含標準函式庫：`['__future__', 'argparse', 'json', 'os', 'pathlib', 're', 'sys', 'typing']`。
- **品質守門**：
  - `bash workflow-qa/doc-size-gate.sh --ci` → **exit 0**。
  - `bash workflow-qa/check-agent-neutrality.sh --ci` → **exit 0**。
- **編碼與工作樹潔淨度**：
  - 4 個變更檔皆通過 UTF-8 無 BOM、LF 換行與 `git diff --check` 驗證。
  - `git status --porcelain --untracked-files=all` 為空，無殘留 `__pycache__`。
  - 紀錄檔（`red-p3.md`、`acceptance-run-p3.md`、`handoff-p3.md`）皆寫於 `/Users/eason/playground/workflow-records/workflow-l0-gates/`，未於紀錄 worktree 執行 `git commit`。
