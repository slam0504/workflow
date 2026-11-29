# 試跑配套模板（對應 Git 分支與 commit 工作流草案 v0.9.1）

## 模板 A：階段交接紀錄（對應第 6 節）

```markdown
# 交接紀錄：<topic>-p<N>-<slug>

- **目前狀態**：進行中 / 待審查 / 已通過審查待合併（分支：`feat/<topic>-p<N>-<slug>`，最新 SHA：`<SHA>`）
- **基準起點**：`<topic>-base-v<N>`（`<BASE_SHA>`）
- **相關連結**：規劃書 `<連結或 tag>` ｜ 票單 `<Refs>` ｜ 審查紀錄 `<MR 或文件連結>`

## 1. 已做的決定
- **決策項目**：採用做法與理由（若屬長期架構取捨，須同步寫入階段 squash commit）

## 2. 已驗證／未驗證
- **已驗證**：
  - `<測試/建置指令>` → 通過（受測 SHA：`<SHA>`）
- **未驗證**：
  - `<項目>` → 原因（例如：需整合後才能測 / 缺少測試環境）

## 3. 下一步
1. 下一個具體動作與檔案位置
2. 下一個驗證點與執行指令

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 需準備 `<.env 變數或相依服務>`，取得方式：`<例如：向團隊密碼庫取得 / 複製 .env.example 並修改 port 為 3001>`
```

## 模板 B：AI Session 協作規範（可貼入專案 AGENTS.md 或 CLAUDE.md）

```markdown
## Git 工作流與角色邊界（遵循 v0.9.1 規範）

### 角色隔離
- **階段執行者（Phase Worker）**：僅在各自的階段 worktree（`feat/<topic>-p<N>-<slug>`）作業。**嚴禁**在階段 worktree 切換至 `feat/<topic>` 或 `main`。
- **整合者（Coordinator）**：僅在固定的整合 worktree 操作 `feat/<topic>`，負責建立 `<topic>-base-v<N>`、依序合併階段、執行整合驗證與合併回 `main`。

### 開發與交接紀律
1. **同步整合分支**：需要同步整合分支的更新時，才執行 `git fetch origin && git merge origin/feat/<topic>`；同步時禁止使用 `rebase` 或 `force push`。
2. **Commit 格式**：階段內一般 commit 最後一段必須包含 `Refs: <票號>` 與 `Phase: <topic>-p<N>`（不可有空行分隔）。
3. **交接更新**：每次 session 結束前，必須更新專案指定的交接紀錄並填寫最新 SHA；新 session 啟動時必須先讀取交接紀錄與 `git log <base-tag>..HEAD`。
4. **指令防呆**：執行合併、驗證記錄或分支清理時，嚴格依照工作流文件中的 `&&` 串接指令執行；任一 SHA 核對失敗立即中止，不得自行繞過。
```
