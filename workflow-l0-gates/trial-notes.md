# 試跑觀察紀錄：workflow-l0-gates

## 1. BDD `Phase:` trailer 補強成果（跨 squash 零例外追溯）

- 在 Phase 0 倉庫 #1（`ai-harness`）實作時，發現紅燈 commit 若缺少 `Phase:` trailer，整合分支 squash merge 後 `ac_trace.py --run` 無法自動追溯跨 squash 紅燈證據，需額外登記核准例外。
- 本次於倉庫 #2（`workflow`）p1 階段實作 `ac_trace.py --red --phase <phase>` 與 `bdd-acceptance/skill/SKILL.md` §3/§9 補強，並於 `p1`、`p2`、`p3` 全面套用。
- 最終 §4.6 整合驗證（`feat/workflow-l0-gates` `f7aeb31`）結果：`p1`（`365db4b9`）、`p2`（`6e2482cd`）、`p3`（`19f66848`）三組紅燈 commit 全數自動經由 squash commit 的 `Phase`＋`Reviewed-SHA` 追溯通過，達成 **17/17 必驗案例、0 核准例外**。

## 2. `verify-trailers.sh --review-report` 狗食觀察（後續可優化）

- `p1`、`p2`、`p3` 整合時皆實測以 `git-branch-workflow/skill/scripts/verify-trailers.sh --msg-file` 檢核 squash commit 訊息（全部一次通過），並以 `--red-commit` 檢核 p3 紅燈 commit（通過）。
- 惟於 `p2` 整合時狗食 `verify-trailers.sh --review-report` 檢查 `review-p2-r2.md`，於該報告第 60 行 Markdown 表格儲存格中因句中文字包含「`與受審 SHA：BDD_AST_UNCHANGED`」，觸發欄位解析將 `BDD_AST_UNCHANGED` 誤判為受審 SHA 值。
- 影響範圍：不影響 `--msg-file` 與 `--red-commit`，也不影響獨立審查報告標準格式（行首鍵值）。
- 後續改善建議：若未來擴充 `verify-trailers.sh --review-report`，可優先比對行首／清單項目（`^-?\s*\*?\*?受審 SHA`）並略過 Markdown 表格內非行首匹配，或優先採用合法 40 碼 hex SHA 欄位。

## 3. Codex 唯讀審查觀察

- `p1` 第 1 輪一次通過；`p2` 第 2 輪通過；`p3` 經 R1／R2／R3／3C 通過，實證揭露數項規則引擎邊界（`l0-audit-gates.py` 無冒號執行語境一般命令、並列連接詞重複動詞禁止列舉、5,000 位超大整數無 traceback、ShellCheck `SC2337`），所有修復均補齊回歸測試且原 17 個 `test_WFL0_*` BDD 測試 AST 零更動。
- 唯讀沙盒下審查者無法直接執行會建立暫存檔或 `.scratch/ac-runs/` 的測試入口，已透過保存完整的 `acceptance-run-final.md` 與 `verify-run-all-final.log` 補足可稽核原始輸出。
