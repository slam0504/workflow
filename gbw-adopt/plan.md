# 規劃書：gbw-adopt（workflow repo）

- 日期：2026-11-30
- 目的：git-branch-workflow 全域試跑結束，使用者決定正式採用（三個預設維持：紀錄放 `workflow-records`、預設不走 MR、小改動也走完整單一階段流程），剩下持續觀察。把這個 repo 的狀態文字更新為正式採用。
- 規劃書存放：放在 `workflow-records` 分支，不進 `main`（草案 9.1 第 1 點：由專案自行決定）；`gbw-adopt-plan-v1` tag 標在紀錄分支的這個 commit。
- 共用契約：無；`gbw-adopt-base-v1` 打在 `feat/gbw-adopt` 起點（等於 `main` 的 `1351696`）。

## 階段

| 欄位 | p1（slug：`status`） |
|---|---|
| 範圍 | `README.md`、`git-branch-workflow/trial-templates.md`、`git-branch-workflow/skill/SKILL.md` |
| 前置階段 | 無 |
| 共用檔案負責者 | p1 |
| 允許開始條件 | `gbw-adopt-base-v1` 已建立並推送 |
| 完成條件 | 見下方 |

### p1 要做的事

1. 套用 `git stash` 中的既有修改（`stash@{0}`，訊息「gbw-adopt: README 本機設定一節、trial-templates v0.9.1（待併入 p1）」）：README 新增 `skill/SKILL.md` 一列與「本機設定（試跑中）」一節、trial-templates 版本標示改為 v0.9.1。
2. README：
   - 目錄表 `git-branch-workflow/` 的狀態欄改為：v0.9.1，2026-11-30 起正式採用（全域套用），持續觀察。
   - 「本機設定（試跑中）」標題拿掉「（試跑中）」；該節內提到 `ai-agent-config` 規則一節名稱的「Git 開發工作流（試跑中）」改為「Git 開發工作流」。
   - 「驗證狀態」補一點：2026-11-29 至 2026-11-30 全域試跑期間，使用者回報各專案使用無問題；檢查本機 Claude session 紀錄，期間沒有真實專案完整走過一輪流程（規則生效後的 session 大多沒有修改追蹤中的檔案），所以「真實專案試跑」與「換環境接手演練」仍列在尚未驗證，正式採用後持續觀察。
3. `skill/SKILL.md`：
   - 標題「# git-branch-workflow（試跑版）」改為「# git-branch-workflow」。
   - §7 「這套流程還在試跑。遇到下列情況時」改為「流程已正式採用，仍持續觀察。遇到下列情況時」。
   - 其餘「試跑紀錄」「`trial-log.md`」的名稱不改（草案第 8 節的試跑驗收項目仍未完成，沿用同一份紀錄）。
4. 草案 `git-branch-workflow-draft.md` 與歷史版本、模擬腳本都不改。

### 完成條件
- 上述 1–3 全部反映在階段分支，`git diff gbw-adopt-base-v1..HEAD --stat` 只包含範圍內三個檔案。
- 階段分支內 `grep -n "試跑中\|試跑版\|還在試跑" README.md git-branch-workflow/skill/SKILL.md` 沒有輸出。
- `<驗證指令>` 通過。
- commit 符合草案 5.1，已推送；交接紀錄已寫。

## 驗證指令

`bash git-branch-workflow/sim-v0.6.sh`（模擬草案 4.5–4.9 指令區塊，預期 68 項全過；本次不改草案指令，作為 repo 既有檢查）

## 未驗證項目（預期）
- skill 文字修改後，新 session 的觸發行為不受影響：無法在本機自動測試，靠後續觀察。
