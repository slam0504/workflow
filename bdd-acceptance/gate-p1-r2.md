# 整合者閘門 第 2 輪：bdd-acceptance-p1

- 受核對：p1 分支 `5cdace9bcee0f1f30d7d24b5cbe484867c69030d`（本機與遠端一致），基準 `f9a3dd3`；規劃書 v4.2（`208c8be`）
- 方式：整合者親自讀 `f9a3dd3..5cdace9` 全部測試差異，並在 p1 worktree 重跑開發中的測試（非正式證據）
- 整合者結論：第 1 輪 13 項缺口都已處理；有 4 項修正 subagent 的自行決定待使用者核定，`T` 尚未確定

## 已確認（本次 tool 輸出）
- `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -v bdd-acceptance/tools/tests`：Ran 89、FAIL 89、ERROR 0、ok 0，「被測腳本不存在」訊息 178 次（每個失敗的標題與內文各一次）；執行後 `git status --porcelain --untracked-files=all` 為空。
- 測試清單 `::test_` 列 89 = 原始碼 `def test_` 89。
- 斷言對照表沒有標「缺」的子項。
- 逐項：S04_3 補規格路徑、版本取自 fixture 核准紀錄、`是` 的判斷、時間解析與範圍；S08_5／S08_3／S03_4／S02_1／S02_3 改為同一行約定；S08_6 新增 `reviewed_gap` 情境並以 `git interpret-trailers --parse` 檢查前提，舊情境註解已更正；S05_6 改為只有 `INV_S03_1` 的規格加未登記的 `test_INV_S03_12_x`；S05_8 限定 `section(..., "未通過案例")`；S01_2 新增只有 failure／只有 error；S11、S02_4、S05_6 標記為完整 ID 且在方法內。

## 待使用者核定（subagent 自行決定）
1. S04_3 時間格式：接受 `T` 或空白分隔、時區可省略（省略時視為本機時間），容許 2 秒誤差。
2. S04_3 `受測工作目錄之外`：標籤之後的文字含 `是` 且不含 `否`。
3. S04_3 版本：fixture 核准紀錄檔名是 `approval-v1.md`，若報告的 `核准紀錄版本` 行只印檔名也會含 `v1` 而誤通過。整合者建議改用不會出現在檔名中的版本值，或另加「該行不含 `approval-`」的條件。
4. S11 與 S02_4：一個方法一個標記，涵蓋該方法的多個子項（S11 的通過／失敗／skip、S02_4 的結束碼與欄位名稱）。

## 未核對
- 新斷言對真正的 `ac_trace.py`、`junit_runner.py` 都沒有跑過。
- Windows 未測。
