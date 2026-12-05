# 整合者閘門 第 3 輪：bdd-acceptance-p1

- 受核對：p1 分支 `0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`（本機與遠端一致），基準 `5cdace9`；規劃書 v4.3（`1354969`，tag `bdd-acceptance-plan-v3`）
- 依據：使用者對第 2 輪（`gate-p1-r2.md`）的核定：第 1、4 項接受；第 3 項（版本）照建議修；第 2 項（受測工作目錄之外）改為擷取值後精確比對 `是`。
- 整合者結論：**通過**。`T` = `0b6ec79b1b9dc91598f316f80ee41347b3ea1f9f`，測試名稱與測試清單自此凍結；放行 Task 2 Step 9。Task 3 仍須等正式失敗紀錄完成並審查後才放行。

## 已確認（本次 tool 輸出）
- `git diff 5cdace9..0b6ec79`：只改 `test_run_source.py` 的 `test_ACT_S04_3_execution_info_in_report`（10 增 7 減）：
  - 版本：`fx.approval_path = fx.approve("v1", [], version="r-ac7")` 在第一次 `fx.ac` 之前；斷言檔名為 `approval-v1.md`、讀出的版本欄位為 `r-ac7`；報告斷言同一行含 `核准紀錄版本` 與 `r-ac7`。
  - 受測工作目錄之外：每一行標籤後的文字 `strip(" \t:：|*`")` 後，至少一行且全部精確等於 `是`。
  - 時間解析、開始 ≤ 結束、呼叫範圍與 2 秒容差未動。
- commit trailer（`git interpret-trailers --parse`）：`Refs: bdd-acceptance-plan-v1`、`Phase: bdd-acceptance-p1`、`Co-Authored-By`。
- 整合者在 p1 worktree 重跑 `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`：Ran 89、`... FAIL` 89、`... ERROR` 0、`... ok` 0；89 筆 `AssertionError` 都是「被測腳本不存在」，沒有其他 `AssertionError`；執行後 `git status --porcelain --untracked-files=all` 為空。這是開發中檢查，不是正式紅燈證據。
- 測試清單：`5cdace9..0b6ec79` 未變；原始碼 `test_` 方法 89 個，與清單 89 列集合相同（`ast` 比對）。
- 斷言對照表更新到 `0b6ec79`：`test_run_source.py` 行 165 之後的行號 +3；S04_3 版本與受測工作目錄之外兩列改寫子項說明；S02_4 補充區每個測試拆成結束碼（`_check_missing_field` 行 115）與欄位名稱（行 116）兩列；S11 每個子項列標記行與 `check_sample` 內的實際斷言行（40／41、45、47、49）。以程式核對對照表 211 個行號都落在 `AC-ASSERT` 註解或斷言上；唯一例外是 S01_1 的行 27 落在多行 `assertEqual` 中間，更正為斷言起始行 26（先前就有的偏差）。

## 未核對
- 新斷言對真正的 `ac_trace.py`、`junit_runner.py` 都沒有跑過。
- Windows 未測。

## 使用者審查：Step 9 正式失敗紀錄（2026-12-06）
- 結論：審查通過。使用者直接解析已提交的紀錄（遠端紀錄分支 `b0e5137`），確認檔案雜湊 `94b9739c37d0c113c42523ae3293840f94fffdac`、環境設定、執行前乾淨、`HEAD` = `T`；89 個測試與清單集合一致，89 FAIL／0 ERROR／0 ok，全部因缺少腳本失敗（`ac_trace.py` 83、`junit_runner.py` 6）；結束碼 1，16:54:31Z–16:54:51Z；p1 工作目錄乾淨；`bdd-acceptance-plan-v3` 指向 `1354969`。
- 放行：只有 Task 3 Step 1–4（實作 `junit_runner.py`、確認 S01 六個測試通過，依流程提交、推送並更新交接後停止），在新 session 派工。
- 未放行：Task 4 以後。測試名稱與測試清單維持凍結；正式失敗紀錄 `ac-trace-red-bootstrap.txt` 不得覆寫。
- 使用者本次未重跑測試；新斷言對真正腳本的驗證與 Windows 實測仍待完成。
