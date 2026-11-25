# workflow

AI 協作開發用的工作流程文件。每個工作流放在各自的子目錄。

## 目錄

| 子目錄 | 內容 | 狀態 |
|---|---|---|
| [`git-branch-workflow/`](git-branch-workflow/) | Git 分支與 commit 工作流：多個 session（人或 AI）用 git worktree 平行開發，並以 git 作為跨 session、換環境接手的歷程依據 | v0.9.1 草案，文件複審通過，作為試跑準備基準 |

## git-branch-workflow

### 檔案

| 檔案 | 用途 |
|---|---|
| `git-branch-workflow-draft.md` | 現行草案（v0.9.1），修訂紀錄見第 10 節 |
| `git-branch-workflow-draft-v0.*.md` | 歷史版本（v0.1–v0.9） |
| `sim-v0.6.sh` | 在暫存目錄建立 repo，模擬草案 4.5–4.9 的指令區塊（正常流程與異常情境）；執行方式：`bash sim-v0.6.sh` |
| `sim-v0.5.sh` | 舊版模擬腳本，結果已作廢，僅保留紀錄 |
| `trial-templates.md` | 試跑用的交接紀錄等模板（目前標示 v0.7，試跑準備時同步） |

### 驗證狀態

- 已完成：文件審查共六輪，v0.9.1 通過；`sim-v0.6.sh` 68 項全部通過（v0.8 時執行，v0.9 與 v0.9.1 未修改指令區塊）。
- 尚未驗證：GitLab／GitHub 平台實際的合併行為與 API／CLI 呼叫、公司 GitLab 版本與合併設定、人工解衝突、真實專案試跑、換環境接手演練（見草案第 8 節）。
- 待決事項見草案第 9.2 節。
