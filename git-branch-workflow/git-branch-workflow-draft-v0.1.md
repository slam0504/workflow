# Git 分支與 commit 工作流草案

- 版本：v0.1（草案，徵求意見）
- 日期：2026-11-24
- 適用：多個 session（人或 AI）平行開發同一個專案、需要跨 session 或換環境接手的情境

## 1. 目標

1. 規劃完成後，互不影響的階段可以用 git worktree 平行開發。
2. 任何 session 或任何環境 `git clone` 下來後，只看 git 歷史就能理解每個階段做了什麼、為什麼這樣做。
3. 追查問題時可以用指令定位到階段，不必靠人工翻對話紀錄。

## 2. 三條核心原則

| 原則 | 內容 |
|---|---|
| commit 記錄過去 | 做了什麼、為什麼這樣做 |
| 交接檔記錄未來 | 還沒做完什麼、下一個驗證點、卡在哪 |
| 以階段為單位 squash | 階段分支合併回整合分支時壓成一個 commit；整合分支進 `main` 時保留這些階段 commit |

不在專案最後一次 squash 全部 commit，因為那會把歷程壓成一條訊息，`main` 上就看不到階段邊界。

## 3. 分支結構

```
main
 └─ feat/<topic>                     整合分支：規劃書、共用契約、各階段 squash commit
     ├─ feat/<topic>-p1-<slug>       階段分支（worktree A）
     ├─ feat/<topic>-p2-<slug>       階段分支（worktree B）
     │   └─ fix/<topic>-p2-r1        審查修正分支（必要時才開）
     └─ feat/<topic>-p3-<slug>
```

命名用連字號 `-` 而不是斜線 `/` 分隔階段：git 不允許 `feat/X` 和 `feat/X/p1` 兩個分支同時存在（已實測：`cannot lock ref ... 已存在`）。

## 4. 流程

### 4.1 規劃

**為什麼**：所有平行分支必須從同一份規劃書出發，否則各 session 對範圍的理解會不一致。

**怎麼做**：
```bash
git switch -c feat/<topic> main
# 撰寫規劃書，定稿後
git commit -m "docs: <topic> 規劃書定稿"
git tag <topic>-plan-v1
```
規劃書必須為每個階段寫明：負責的檔案／模組範圍、需要哪些共用契約、階段的完成條件。

### 4.2 先完成共用契約，再開分支

**為什麼**：git 只能偵測文字衝突，偵測不到語意衝突。A 改了某個函式的行為、B 依賴舊行為，兩邊各自測試都會通過，合併後才壞掉。

**怎麼做**：
- interface、DB schema、生成的 mock、lockfile、共用設定等，先在 `feat/<topic>` 上完成並 commit。
- 各階段分支只能依賴這些已定案的契約；需要修改契約時，回到整合分支修改，再同步到各階段分支（見 4.3）。
- 判斷不了是否互不影響的階段，改成依序進行，不要平行。

### 4.3 階段開發

**為什麼**：每個階段在獨立 worktree 中進行，互不干擾；分支推到遠端，換環境也能接手。

**怎麼做**：
```bash
git worktree add -b feat/<topic>-p1-<slug> ../<repo>-p1 <topic>-plan-v1
cd ../<repo>-p1
# 各自安裝相依套件、設定 .env、確認 port / 本機 DB 不衝突
git push -u origin feat/<topic>-p1-<slug>
```
- 階段內的 commit 可以細碎，用途是讓下一個 session 接手；格式見 5.1。
- 整合分支有更新（例如契約修改、其他階段已合併）需要同步時，用 `git merge feat/<topic>`，不用 rebase。階段分支最後會被 squash，merge commit 不會留到整合分支，也不需要 force push。

worktree 注意事項：
- 不共用：`node_modules`、venv、`.env`、build 產物，每個 worktree 都要各自準備。
- 共用：`.git/info/exclude`、hooks（已實測 `info/exclude` 在 worktree 間共用）。
- 同一個分支不能同時在兩個 worktree checkout。

### 4.4 審查與修正

**為什麼**：修正要能追溯到是哪一輪審查提出的，但不必為每個小問題都開分支。

**怎麼做**：
- 小修正：直接在階段分支 commit，subject 標明審查輪次，例如 `fix: 依審查 r1 修正分頁邊界`。
- 需要另開 `fix/<topic>-p<N>-r<M>` 的情況：審查期間原分支需要凍結，或修正範圍大到需要獨立審查。修正驗證完成後合併回**階段分支**，不直接進整合分支，這樣階段 squash 時才會包含修正。

### 4.5 階段合併（squash）

**為什麼**：階段內的細碎 commit 適合開發中接手，不適合長期保存；壓成一個階段 commit，歷史的單位就跟「一次審查、一次驗證」對齊。

**怎麼做**：
```bash
git log --reverse feat/<topic>..feat/<topic>-p1-<slug>   # 先讀完整個階段的歷程
git switch feat/<topic>
git merge --squash feat/<topic>-p1-<slug>              # 只暫存變更，不會自動 commit
git commit                                              # 依 5.2 格式撰寫階段 commit
```
- squash 訊息寫得好不好，決定後人能不能看懂這個階段。必須先讀過階段的完整 log 再寫摘要，可以交給模型整理，但要人工確認。
- 如果走 MR：階段 MR 的目標分支設成 `feat/<topic>`，並開啟 squash。

### 4.6 整合驗證

**為什麼**：各階段分支的綠燈只代表「各自正確」，「合起來也正確」必須在整合分支上另外驗證。

**怎麼做**：每合併一個階段回 `feat/<topic>`，就在整合分支上跑一次完整測試（test / lint / build / typecheck）。失敗時從整合分支開 `fix/<topic>-integ-<N>` 修正。

### 4.7 合併回 main

**為什麼**：保留階段 commit，`git log` 能看到階段邊界，`git bisect` 也能定位到是哪個階段引入問題。

**怎麼做**：
```bash
git switch main
git merge --no-ff feat/<topic>
```
- 如果走 MR：這個 MR **不可** squash。需要確認 repo 的 merge method 與 squash 設定（見第 8 節）。

### 4.8 清理

**為什麼**：worktree 和分支會累積；但刪除分支等於放棄階段內的細碎 commit，要確定不再需要。

**怎麼做**：
```bash
git worktree remove ../<repo>-p1
git branch -D feat/<topic>-p1-<slug>
```
squash 合併過的分支無法用 `git branch -d` 刪除（git 會判定「沒有完全合併」，已實測），必須用 `-D`。執行 `-D` 之後，沒有其他 ref 指向的細碎 commit 會在之後被 git 垃圾回收清除。

## 5. Commit message 規範

### 5.1 一般 commit（階段分支內）

```
<type>: <subject>

<1–2 行：為什麼做這件事>

Refs: <票號>
Phase: <topic>-p<N>
```
- `type` 沿用 conventional commit：`feat` / `fix` / `refactor` / `test` / `docs` / `chore`。
- body 只寫意圖，不列檔案清單（看 diff 就知道）。
- 交接內容（下一步、未完成事項）**不寫進 commit**，寫進交接檔（第 6 節）。

### 5.2 階段 squash commit（整合分支上）

```
feat(<topic>-p<N>): <這個階段完成了什麼>

目的：<為什麼需要這個階段>
關鍵決策：<採用的做法與理由>
放棄的方案：<考慮過但沒採用的做法與原因；沒有就省略>

Refs: <票號>
Phase: <topic>-p<N>
Reviewed: <審查輪次，例如 r2>
```
這是長期保存的紀錄，篇幅比一般 commit 稍長（建議 body 3–5 行）。

### 5.3 trailer 查詢

最後幾行的 `Key: value` 是 git trailer，git 可以直接解析：
```bash
git log --oneline --grep='^Phase: <topic>-p1'                        # 某階段的所有 commit
git log --format='%h %s | %(trailers:key=Refs,valueonly)'            # 列出每個 commit 對應的票號
```
以上兩個指令已在 git 2.55 實測可用。

## 6. 交接檔

**為什麼**：「下一步要做什麼」只在開發中有用，寫進 commit 會在完成後變成雜訊。

**怎麼做**：
- 每個階段分支一份交接檔，例如 `docs/handoff/<topic>-p<N>.md`，內容：目前狀態、已做的決定、未完成事項、下一個驗證點。
- session 結束前更新交接檔；下一個 session 開始時先讀交接檔，再讀 `git log feat/<topic>..HEAD`。
- 交接檔是否 commit 依專案規定（見第 9 節待決事項）。

## 7. 已知劣勢與風險

1. **語意衝突仍可能發生**：4.2 的契約先行只能降低風險，最後仍要靠 4.6 的整合驗證。
2. **細碎 commit 會消失**：刪除階段分支後，階段內的細碎 commit 只剩 MR 頁面可能保留（依平台設定，見第 8 節），一般 `git clone` 看不到。
3. **squash 訊息品質要靠紀律**：如果寫成「p1 done」，前面的紀錄就白費了；目前沒有工具強制檢查。
4. **worktree 環境成本**：每個 worktree 都要各自安裝相依套件；大型專案受限於磁碟空間與安裝時間，能同時開的 worktree 數量有限。
5. **分支數量增加**：命名規則和清理步驟沒落實的話，遠端會累積很多過期分支。
6. **與既有 MR 流程的相容性**：如果 repo 強制所有 MR 都 squash，4.7「保留階段 commit」就無法成立，必須調整設定或改流程。

## 8. 待驗證假設

| 假設 | 驗證方式 |
|---|---|
| GitLab 會在 server 端保留已 squash MR 的原始 commit（例如 `refs/merge-requests/<id>/head`），但一般 clone 不會抓下來 | 在實際 GitLab instance 上 squash 一個測試 MR 後，用 `git ls-remote origin 'refs/merge-requests/*'` 確認 |
| 目標 repo 的 MR 設定允許「階段 MR squash、整合 MR 不 squash」 | 檢視 repo 的 Merge requests 設定（merge method、squash 選項） |
| 平行數量 2–3 個 worktree 時，環境準備成本可以接受 | 選一個專案試跑一輪，記錄每個 worktree 的準備時間 |
| 階段 squash 訊息交給模型整理，品質足夠作為長期紀錄 | 試跑時人工抽查 squash 訊息是否能讓沒參與的人看懂 |

## 9. 待決事項

1. **規劃書與交接檔是否 commit**：有些專案的規劃文件只在本機排除、不進 repo。這種專案裡，commit 無法引用規劃書路徑，追蹤錨點要改用票號（`Refs:`）。需要依專案決定。
2. **階段 squash commit 的長度**：5.2 建議 body 3–5 行，比一般「body 1–2 行」的慣例長。是否接受這個例外？
3. **trailer 欄位**：`Refs` / `Phase` / `Reviewed` 是否足夠，或需要增減？
4. **試跑專案**：先挑哪個專案試跑一輪，再決定是否定為正式規則？

## 10. 修訂紀錄

| 版本 | 日期 | 內容 |
|---|---|---|
| v0.1 | 2026-11-24 | 初版草案 |
