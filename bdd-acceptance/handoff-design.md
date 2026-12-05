# bdd-acceptance 交接紀錄：設計階段完成

- 日期：2026-12-05
- 整合分支：`feat/bdd-acceptance`（worktree `/Users/eason/playground/workflow-int-bdd`），已推送
- 設計文件：`bdd-acceptance/bdd-acceptance-design.md`，commit `d20cb4e`（v4 定稿）

## 已完成
- brainstorming 完成；設計文件經四輪設計審查（使用者轉貼審查意見），第四輪通過。
- 使用者決定：強化不取代 superpowers TDD／writing-plans；自動化優先；模擬資料優先，必要時才索取；資料一次問完、執行中不介入；採方案 A；保留一次規格核准點。

## 下一步
1. 新 session 載入 `git-branch-workflow`（整合者）與 `superpowers:writing-plans`，以設計文件為輸入撰寫實作計畫。
2. 計畫需寫清楚（第四輪審查要求）：首次開發腳本時，只有測試的舊 commit 如何經外部 `junit_runner.py` 產生 JUnit；回放報告記錄外部工具版本，與「當時執行」紀錄分開。
3. 計畫定稿後依草案 4.1 commit 並打 `bdd-acceptance-plan-v1`，再派階段執行者。

## 待驗證（實作後以測試驗證）
- squash 後經 `Phase`／`Reviewed-SHA` 追溯紅燈證據、核准例外豁免、回放、`--regression`。

## 範圍外待使用者決定
- 是否在 ai-agent-config 全域 CLAUDE.md／AGENTS.md 加觸發規則。

## 其他
- 上一個 topic `gbw-trailer-check` 已合併回 main，但 4.8 清理（分支與 worktree `workflow-int-trailer`、`workflow-trailer-p1`）尚未執行，本 session 未處理。
