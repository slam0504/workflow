# Git 分支與 commit 工作流草案

- 版本：v0.9.2（納入驗證紅旗、規劃審查包／高風險切片、舉證與對抗查證、純文件 Skip-Review 留痕與雙層阻塞／確認輪 3C；修訂內容見第 10 節）
- 日期：2026-12-08
- 適用：多個 session（人或 AI）平行開發同一個專案、需要跨 session 或換環境接手的情境
- 用語：本文的「MR」泛指 GitLab merge request 與 GitHub pull request；兩個平台操作上的差異集中在 4.9

## 1. 目標

1. 規劃完成後，互不影響的階段可以用 git worktree 平行開發。
2. 任何人或新 session 換到新環境後，只靠遠端 repo 和指定的持久紀錄，就能說明目前完成到哪、為什麼這樣做、哪些還沒驗證、下一步怎麼執行。
3. 追查問題時可以用指令定位到階段，再由階段 commit 與驗證 commit 追查審查與驗證紀錄。

## 2. 核心原則

| 原則 | 內容 |
|---|---|
| commit 記錄過去 | 做了什麼、為什麼這樣做 |
| 交接紀錄記錄未來 | 目前狀態、未完成事項、下一個驗證點，放在跨環境取得得到的位置 |
| 審查與驗證綁定版本 | 每份審查或驗證結論都對應到確切的 commit SHA |
| 以階段為單位 squash | 階段分支合併回整合分支時壓成一個 commit；整合分支進 `main` 時保留這些階段 commit（整合驗證紀錄 commit `chore(verify)` 為允許例外） |

### 為什麼歷程要寫在 commit，不能只放在 MR

- MR 的描述、討論串、審查意見、pipeline 結果都存在 GitLab 等平台的資料庫裡，不在 git 物件裡。`git clone`、mirror 到其他 remote、換平台（例如 GitLab 換到 GitHub）時，這些內容都不會跟著 repo 走。
- 就算在同一個平台內匯出再匯入，MR 編號和網址也可能改變，commit 裡寫的 MR 連結就會失效。
- 結論寫入已推送、並保留在分支或 tag 可追溯歷史中的 commit，完整取得該歷史（非 shallow clone）後即可閱讀，不需依賴原平台。
- 因此本規範以 commit 作為歷程依據：要理解一個階段需要的結論（目的、關鍵決策、合併前審查與驗證結論）必須寫進階段 squash commit；合併後的整合驗證結論則以獨立的驗證紀錄 commit 保存。MR、票單只放細節（完整討論、測試輸出），連結失效時不影響理解。

### 歷程保存的承諾範圍

- **開發期間**：保留階段內的細部 commit，用來讓下一個 session 接手。
- **長期保存**：只保證保留階段成果、關鍵決策、審查與驗證結論，以階段 squash commit 與整合驗證 commit 的內容為準；它引用的 MR 或外部紀錄只當補充。
- 階段內的細部 commit 在 squash 並刪除階段分支後，**不保證**還找得到（見 4.8、第 8 節）。某次修正的理由如果值得長期追查，必須寫進階段 squash 摘要。

## 3. 分支結構與角色

```
main
 └─ feat/<topic>                     整合分支：規劃書、共用契約、各階段 squash commit 與驗證 commit
     ├─ feat/<topic>-p1-<slug>       階段分支（worktree A）
     ├─ feat/<topic>-p2-<slug>       階段分支（worktree B）
     │   └─ fix/<topic>-p2-r1        審查修正分支（必要時才開）
     └─ feat/<topic>-p3-<slug>       相依階段，前置階段整合並驗證後才建立
```

命名用連字號 `-` 而不是斜線 `/` 分隔階段：git 不允許 `feat/X` 和 `feat/X/p1` 兩個分支同時存在（已實測：`cannot lock ref ... 已存在`）。

| 角色 | 工作位置 | 職責 |
|---|---|---|
| 整合者（一個人或一個 session） | 固定的整合 worktree，只有這裡 checkout `feat/<topic>` | 建立共同起點、核對 SHA 並依序合併階段、執行整合驗證與記錄、合併回 `main` |
| 階段執行者 | 各自的階段 worktree | 開發、提交審查、維護交接紀錄；**不在**階段 worktree 切換到整合分支 |

同一個分支不能同時在兩個 worktree checkout，所以整合操作必須集中在整合 worktree 進行。

## 4. 流程

**指令區塊的共同規則**（4.5–4.9）：
- 核對與動作以 `&&` 串接，任一核對不通過，後面的動作不會執行。不用 `|| echo` 這類只印提示的寫法，因為整段仍會回傳成功。
- 跨區塊的前提以 shell 變數傳遞：區塊開頭先 `unset`，只有核對通過才會設定變數；前一個區塊失敗時變數是空的，下一個區塊的核對就會失敗。所以同一節的區塊要在同一個終端機依序執行。
- `<驗證指令>` 換成專案的完整驗證（test / lint / build / typecheck），並且直接串在記錄驗證結果的指令前面：驗證失敗就不會留下「驗證通過」的紀錄。

### 4.1 規劃

**為什麼**：所有平行分支要從同一份規劃出發，而且開工前就要判斷哪些階段真的可以平行。

**怎麼做**：
```bash
git switch -c feat/<topic> main
# 撰寫規劃書，定稿後
git commit -m "docs: <topic> 規劃書定稿"
git tag <topic>-plan-v1          # 只標記規劃定稿，不作為階段分支起點
```
規劃書中每個階段都要列出：

| 欄位 | 說明 |
|---|---|
| 範圍 | 負責的檔案／模組 |
| 前置階段 | 必須先整合並通過 4.6 驗證的階段；沒有就寫「無」 |
| 共用檔案負責者 | 多個階段都會碰到的檔案由誰修改 |
| 允許開始條件 | 例如「`<topic>-base-v1` 已建立」或「p1 已整合並通過 4.6」 |
| 完成條件 | 可以獨立判斷是否達成的驗收條件 |

判斷不了是否互不影響的階段，改成依序進行。

規劃審查包與階段切片原則：
- **規劃審查包（純事實＋定界）**：規劃書送審前整理純事實審查包（目標範圍、既有程式／契約證據、驗證指令與檔案邊界），不夾帶主觀辯護，並明確標出允許修改邊界與結尾檢查，避免資訊截斷或跨界修改。
- **高風險獨立階段切片**：涉及金流／帳務、權限／驗證、批次刪資料或破壞性遷移的變更，應切片為獨立階段（獨立階段分支與 worktree、單獨送審與整合驗證），避免混在一般功能階段中稀釋審查注意力。
- **小任務單階段批次送審**：低風險、無需平行拆解的小任務，合併為單一階段 `p1` 批次實作與送審；流程與各關卡核對仍不得省略。

### 4.2 共用契約與共同起點

**為什麼**：git 只偵測得到文字衝突，偵測不到語意衝突。共用契約先定案，平行階段才有一致的依據；共同起點要在契約完成**之後**建立，否則階段分支會漏掉契約。

**怎麼做**（在整合 worktree）：
```bash
# interface、DB schema、生成的 mock、lockfile、共用設定等完成並 commit 後
git tag <topic>-base-v1          # 第一批平行階段的共同起點
git push origin feat/<topic> <topic>-plan-v1 <topic>-base-v1
```
- 各階段只能依賴已定案的契約；需要修改契約時，由整合者在整合分支修改，再通知各階段同步（見 4.3）。
- 之後每一批新的平行階段開始前，都在整合分支上打新的 `<topic>-base-v<N>`。

### 4.3 階段開發

**為什麼**：每個階段在獨立 worktree 進行，互不干擾；分支推到遠端，換環境也能接手。

**起點規則**：
- 平行階段：從當批的 `<topic>-base-v<N>` 建立。
- 相依階段：前置階段整合回 `feat/<topic>` 並通過 4.6 驗證（已留下 `chore(verify)` commit）後，由整合者打新的 base tag，再從該 tag 建立。

**怎麼做**：
```bash
git worktree add -b feat/<topic>-p1-<slug> ../<repo>-p1 <topic>-base-v1
cd ../<repo>-p1
# 各自安裝相依套件、設定 .env、確認 port / 本機 DB 不衝突
git push -u origin feat/<topic>-p1-<slug>
```
- 階段內的 commit 可以細碎；格式見 5.1。
- 需要同步整合分支的更新（例如契約修改）時，在階段 worktree 執行：
  ```bash
  git fetch origin
  git merge origin/feat/<topic>
  ```
  不用 rebase。階段分支最後會被 squash，merge commit 不會留到整合分支，也不需要 force push。同步後依 4.4 重新確認受影響部分。

worktree 注意事項：
- 不共用：`node_modules`、venv、`.env`、build 產物，每個 worktree 都要各自準備。
- 共用：`.git/info/exclude`、hooks（已實測 `info/exclude` 在 worktree 間共用）。

### 4.4 審查與修正

**為什麼**：只寫審查輪次無法知道審查者看的是哪個版本、哪些問題已處理；審查結論必須綁定確切版本，之後的變更才知道要重驗什麼。

**怎麼做**：
1. 審查紀錄寫在 MR 或其他持久位置（預設 `workflow-records/<topic>/review-p<N>-r<M>.md`），至少包含：

   | 欄位 | 內容 |
   |---|---|
   | 基準 SHA | 審查當下目標分支（`feat/<topic>`）的 SHA |
   | 受審 SHA | 被審查的階段分支 SHA |
   | 審查結論 | 通過／需修正／確認輪 `3C` 結果，及問題清單 |
   | 驗證結果 | 跑了哪些 test / lint / build，結果如何 |
   | 未驗證項目 | 沒跑或無法在本機驗證的項目，及原因 |

   完整紀錄可以放在 MR；但合併前的審查與驗證結論和受審 SHA 必須寫進階段 squash commit（5.2），MR 連結只當補充。commit 不貼完整測試輸出。
2. 舉證與對抗查證原則：
   - **強制讀檔舉證**：審查紀錄中的每項發現或通過結論，必須附上具體 `路徑:行號` 或實測命令輸出，不得憑記憶或推測斷言。
   - **預設批評可能是錯的、不表決**：整合者與審查者面對問題或批評時，不採多數決／不盲從既有評語，應先實際讀檔或重跑指令查證該批評是否成立再決斷。
3. 雙層阻塞判定與確認輪 `3C`：
   - **第一層（無條件硬阻塞）**：自動化測試／驗證失敗、規格或完成條件未達、假測試／過度 mock／刪改既有測試、越界修改（超出階段範圍）、未實作 stub、安全／權限／資料損毀缺陷 → 一律判 `需修正`。
   - **第二層（非驗證失敗類發現：重大三條件）**：非屬第一層之發現，須同時符合以下三項才列為 `[阻塞]`（判 `需修正`），其餘歸 `[建議]`：
     1. 常走的路（高頻核心路徑，或涉金額／權限／刪資料）；
     2. 照做會壞、做錯或跳過使用者明確決定；
     3. 錯了不報錯且後續自動化關卡抓不到。
   - **單次確認輪 `3C`**：連續第 3 輪修正後仍未過、且確認**已無第一層硬阻塞**時，整合者可經使用者選擇進入單次確認輪 `3C`：僅審查第 3 輪修正 diff；範圍外的非硬阻塞邊角發現歸 `[建議]`、不擋結論；若引入第一層硬阻塞仍必判 `需修正`。`3C` 通過後，仍須以該輪**最新受審 SHA** 作為 4.5 的 `Reviewed-SHA`（不可沿用舊輪 SHA）。
4. 修正方式：
   - 小修正：直接在階段分支 commit，subject 標明對應的審查輪次，例如 `fix: 依審查 r1 修正分頁邊界`。
   - 審查期間原分支需要凍結，或修正範圍大到需要獨立審查時，才開 `fix/<topic>-p<N>-r<M>`，驗證後合併回**階段分支**，不直接進整合分支。
5. 重驗規則：審查後只要有新增修正、同步整合分支或解決衝突，都要重新確認受影響部分，並在審查紀錄補上新的受審 SHA。**最後一次審查的受審 SHA 必須等於準備合併的 SHA**，才能進入 4.5。
6. 純文件／微改動白名單免審（`Skip-Review` 留痕）：
   - **白名單**：僅限純文件、註解、無邏輯設定檔，或已被機械檢查完全覆蓋之微改動。
   - **明確排除**：任何程式碼、腳本、測試檔變更，以及「引用他處行號、函式名稱或指令語意」之規範檔；**嚴禁以「改動行數少」為由跳過程式碼審查**。
   - **留痕與禁止偽造**：符合白名單且免除該階段審查時，須於持久紀錄位置寫入 `workflow-records/<topic>/skip-p<N>.md`（詳列免審理由、變更檔清單、機械自核輸出），並於 4.5／5.2 改用 `Skip-Review` 與 `Skip-Reviewed-SHA` trailer；**嚴禁**在未經審查時偽造或以 `git rev-parse` 代填 `Reviewed-SHA`。

### 4.5 階段合併（squash）

**為什麼**：階段內的細碎 commit 適合開發中接手，不適合長期保存；壓成一個階段 commit，歷史的單位就跟「一次審查、一次驗證」對齊。合併由整合者在整合 worktree 依序進行，避免多個階段同時改動整合分支。合併前要用指令核對 SHA，核對不通過就不執行合併：如果只靠人看，審查之後才推上來的 commit 會被略過，並在 4.8 刪除分支時失去保存。

**怎麼做**（在整合 worktree，一次只合併一個階段，以下指令在同一個終端機執行）：
```bash
unset MERGED_SHA
git fetch origin
REVIEWED=<Reviewed-SHA>
STAGE=origin/feat/<topic>-p1-<slug>

# 1. 閱讀該階段完整歷程
git log --reverse origin/feat/<topic>.."$REVIEWED"

# 2. 核對通過才 squash 並 commit：遠端階段分支頂端必須等於受審 SHA，整合 worktree 必須乾淨
test "$(git rev-parse "$STAGE")" = "$REVIEWED" \
  && test -z "$(git status --porcelain)" \
  && git merge --squash "$REVIEWED" \
  && git commit \
  && MERGED_SHA=$(git rev-parse HEAD)   # git commit 依 5.2 格式撰寫階段 commit
```
- 步驟 2 全部通過才會設定 `MERGED_SHA`，4.6 步驟 1 要求 HEAD 等於它，所以 4.5 到 4.6 要在同一個終端機連續執行。走 MR 合併時改由 4.9 的同步核對設定。
- 步驟 2 的任一條件不成立，後面的指令都不會執行：
  - 遠端頂端不等於受審 SHA：停止，回到 4.4 審查新版本，取得新的 `Reviewed-SHA` 後再重來。
  - 整合 worktree 不乾淨：先查明來源再處理，不要直接合併。
- squash 發生衝突時（`merge --squash` 回傳失敗並列出衝突檔案），不在整合 worktree 解決，因為解決結果沒有 SHA 可以審查：
  ```bash
  git reset --merge                # 還原整合 worktree
  git status --porcelain           # 確認沒有任何輸出
  ```
  `merge --squash` 不會建立 `MERGE_HEAD`，所以不能用 `git merge --abort` 取消（已實測：會出現「沒有要終止的合併」）。還原後交回階段執行者：依 4.3 把整合分支 merge 進階段分支並解決衝突 → 依 4.4 重新審查、取得新的 `Reviewed-SHA` → 重新執行 4.5。
- 目標分支（`feat/<topic>`）自審查基準 SHA 以來如果已合入其他階段，整合者須確認沒有語意衝突；最後由 4.6 的整合驗證把關。
- 走 MR 合併時，不靠人看畫面比對 SHA，改用平台的 SHA 條件式合併，合併後再同步核對，見 4.9。
- squash 訊息寫得好不好，決定後人能不能看懂這個階段。必須先讀過階段的完整 log 再寫摘要，可以交給模型整理，但要人工確認。
- 本機 `merge --squash` 只會產生一個 commit。走 MR 時結果依平台而定：GitHub 只產生一個 squash commit；GitLab 選「Merge commit」時會**另外產生一個 merge commit**（見 4.9）。
- **白名單免審階段**：若該階段依 4.4 第 6 點免除審查並已留痕 `skip-p<N>.md`，不可填寫或代填 `Reviewed-SHA`，改以 `SKIP_REVIEWED=<階段分支核對後頂端 SHA>` 核對遠端階段分支頂端與工作目錄乾淨後，依 5.2 `Skip-Review`／`Skip-Reviewed-SHA` 格式（最後一段連續無空行，先以 `git interpret-trailers --parse` 確認不含 `Reviewed-SHA`）執行 squash commit：
  ```bash
  unset MERGED_SHA
  git fetch origin
  SKIP_REVIEWED=<階段分支核對後頂端 SHA>
  STAGE=origin/feat/<topic>-p1-<slug>
  test -n "${SKIP_REVIEWED:-}" \
    && test "$(git rev-parse "$STAGE")" = "$SKIP_REVIEWED" \
    && test -z "$(git status --porcelain)" \
    && git merge --squash "$SKIP_REVIEWED" \
    && git commit -F <含 Skip-Review 與 Skip-Reviewed-SHA 之訊息檔> \
    && MERGED_SHA=$(git rev-parse HEAD)
  ```

### 4.6 整合驗證

**為什麼**：各階段分支的綠燈只代表「各自正確」，「合起來也正確」必須在整合分支上另外驗證。整合測試在 squash commit 建立後才執行，因此驗證結論以獨立的驗證 commit 保存進 git 歷史。驗證 commit 只能記錄結論、不能夾帶任何程式變更，所以驗證前要固定受測 SHA 並確認工作目錄就是這個版本，驗證後再核對一次。

**怎麼做**（在整合 worktree，同一個終端機）：
```bash
# 1. 固定受測 SHA：HEAD 是 4.5 或 4.9 核對過的合併結果、工作目錄完全乾淨，才會設定 VERIFY_SHA
unset VERIFY_SHA
test -n "${MERGED_SHA:-}" \
  && test "$(git rev-parse HEAD)" = "$MERGED_SHA" \
  && test -z "$(git status --porcelain)" \
  && VERIFY_SHA=$(git rev-parse HEAD) \
  && echo "OK：受測版本 $VERIFY_SHA"

# 2. 驗證通過才記錄：HEAD 沒變、追蹤中的檔案沒被改動，才建立驗證紀錄 commit；
#    建立後確認它的 tree 與受測版本相同，才推送
test -n "${VERIFY_SHA:-}" \
  && <驗證指令> \
  && test "$(git rev-parse HEAD)" = "$VERIFY_SHA" \
  && git diff --quiet HEAD \
  && git commit --only --allow-empty \
       -m "chore(verify): <topic>-p<N> 整合驗證通過" \
       -m "驗證結果：<跑了哪些檢查與結果；未驗證項目>" \
       --trailer "Validated-SHA: $VERIFY_SHA" \
       --trailer "Refs: <票號>" \
       --trailer "Phase: <topic>-p<N>" \
  && test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$VERIFY_SHA^{tree}")" \
  && git push origin feat/<topic>
```
- 步驟 2 沒有完成推送，就停止並查明原因，不要補建驗證紀錄。tree 核對失敗時，驗證 commit 只在本機、沒有推送，查明後用 `git reset --soft HEAD~1` 撤回。
- `--allow-empty` 不保證建立的是空 commit：index 有暫存內容時會一起提交（已實測）。實際把關的是建立前的 `git diff --quiet HEAD` 與建立後的 tree 核對；`--only` 不帶路徑時會略過暫存內容（已實測），是多一層保護，模擬腳本拿掉它結果不變。
- 步驟 1 要求工作目錄完全乾淨，避免殘留檔案影響測試結果；步驟 2 只檢查追蹤中的檔案，驗證產生的未追蹤檔案（例如 coverage 報告）不影響。
- trailer 必須用 `--trailer` 加入，不能各自用 `-m`：git 只把訊息的最後一個段落當 trailer，每個 `-m` 都會自成一段，結果只有最後一行會被解析（已實測）。
- 驗證失敗時，**停止合併下一個階段**，從整合分支開 `fix/<topic>-integ-<N>` 修正；修正同樣經 4.5 或 4.9 合併並取得 `MERGED_SHA`，重新通過驗證、留下 `chore(verify)` commit 後，才繼續。
- **完成前驗證紅旗**（不得僅因指令回傳 0 就視為通過）：
  - **假綠三問**：① 變異是否生效（測試真的走過本次改動，而非無條件為真或略過）？② 測試總數是否吻合預期（無靜默跳過或提前中止）？③ 是否到達目標狀態（HEAD、tree 與遠端推送後狀態與預期一致）？
  - **假紅警訊**：失敗若源自 import、路徑或 fixture 錯誤而未到達被測斷言，不可誤判為功能回歸，須修好前置條件並重跑觀察斷言執行。
  - **mock 承重支警訊**：若測試把受測核心邏輯或關鍵邊界全部 mock 掉，不算有效驗證，須保留真實路徑或補整合測試。
  - **`git stash -u` 不可省 `-u`**：若暫存工作目錄以進行驗證，必須執行 `git stash -u`（含未追蹤檔），不可省略 `-u`；否則未追蹤檔殘留會造成假通或導致步驟 1 的 `git status --porcelain` 核對失敗（驗證未過或受未追蹤檔干擾時，不得建立 `chore(verify)`）。

### 4.7 合併回 main

**為什麼**：保留階段 commit 與驗證紀錄 commit，`git log` 看得到階段邊界，`git bisect` 也能定位到是哪個階段引入問題。合併前要驗證「目前的 `main` 加上整合分支」的結果，並把驗證時的 `main` 版本記錄成 `Main-Base`；最後合併前確認本機與遠端的 `main` 都還是這個版本。只用 `git merge --ff-only origin/main` 做不到這點：本機 `main` 如果有額外的 commit，它會顯示「已經是最新的」並保留那些 commit，之後就會連同未驗證的內容一起推上去（已實測）。

**步驟 1：併入最新 main 並驗證**（在整合 worktree，同一個終端機）
```bash
# 1a. 記錄 main 基準並併入（不用 rebase，整合分支是共用分支）
unset MAIN_BASE VERIFY_SHA
git fetch origin \
  && test -z "$(git status --porcelain)" \
  && MAIN_BASE=$(git rev-parse origin/main) \
  && git merge --no-edit "$MAIN_BASE" \
  && test -z "$(git status --porcelain)" \
  && VERIFY_SHA=$(git rev-parse HEAD) \
  && echo "OK：受測版本 $VERIFY_SHA，main 基準 $MAIN_BASE"

# 1b. 驗證通過才記錄
test -n "${VERIFY_SHA:-}" && test -n "${MAIN_BASE:-}" \
  && <驗證指令> \
  && test "$(git rev-parse HEAD)" = "$VERIFY_SHA" \
  && git diff --quiet HEAD \
  && git commit --only --allow-empty \
       -m "chore(verify): <topic> 合併回 main 前整合驗證通過" \
       -m "驗證結果：<跑了哪些檢查與結果；未驗證項目>" \
       --trailer "Validated-SHA: $VERIFY_SHA" \
       --trailer "Main-Base: $MAIN_BASE" \
       --trailer "Refs: <票號>" \
  && test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$VERIFY_SHA^{tree}")" \
  && git push origin feat/<topic>
```
- 1a 併入 `main` 發生衝突時，`VERIFY_SHA` 不會被設定。在整合 worktree 解決衝突並完成 merge commit 後，執行下面這行再接 1b；解決結果由這次驗證涵蓋：
  ```bash
  test -z "$(git status --porcelain)" && VERIFY_SHA=$(git rev-parse HEAD) && echo "OK：受測版本 $VERIFY_SHA"
  ```

**步驟 2：合併前核對**（在 checkout `main` 的工作目錄；換 session 也能做，基準從驗證紀錄 commit 讀出）
```bash
unset FINAL MAIN_BASE
git fetch origin \
  && F=$(git rev-parse origin/feat/<topic>) \
  && B=$(git log -1 --format='%(trailers:key=Main-Base,valueonly)' "$F") \
  && test -n "$B" \
  && test "$(git rev-parse origin/main)" = "$B" \
  && FINAL=$F && MAIN_BASE=$B \
  && echo "OK：整合分支頂端是 4.7 驗證紀錄，遠端 main 仍是驗證時的版本"
```
- 讀不到 `Main-Base`，代表整合分支頂端不是 4.7 的驗證紀錄 commit（驗證後又有新 commit）；遠端 `main` 不一致，代表驗證後 `main` 有更新。兩種情況都回到步驟 1。

**步驟 3：合併**
- 走 MR：建立 `feat/<topic>` → `main` 的 MR，**不可**開 squash。合併前執行步驟 2，再依 4.9 帶 `FINAL` 做 SHA 條件式合併，並執行 4.9 的「合併回 main 後的核對」；不需要下面的本機指令。
- 不走 MR（接續步驟 2 的終端機；步驟 2 失敗時 `MAIN_BASE` 為空，以下核對會失敗）：
  ```bash
  test -n "${FINAL:-}" && test -n "${MAIN_BASE:-}" \
    && git switch main \
    && test -z "$(git status --porcelain)" \
    && git merge --ff-only "$MAIN_BASE" \
    && test "$(git rev-parse main)" = "$MAIN_BASE" \
    && test "$(git rev-parse origin/main)" = "$MAIN_BASE" \
    && git merge --no-ff -m "Merge branch 'feat/<topic>'" "$FINAL" \
    && git push origin main
  ```
  - `git merge --ff-only "$MAIN_BASE"` 只負責把落後的本機 `main` 快轉到驗證基準；本機有額外 commit 時它會顯示「已經是最新的」但不會移動，所以後面一定要再核對 `main` 等於 `MAIN_BASE`（已實測）。核對不通過會停在合併之前，用 `git log origin/main..main` 檢視多出的 commit；不要直接 reset，那可能是尚未處理的工作。
  - push 被拒絕（核對後遠端 `main` 又更新）時，用 `git reset --hard ORIG_HEAD` 撤回本機這次合併，再回到步驟 1。

### 4.8 清理與分支生命週期

**為什麼**：worktree 和分支會累積；但刪除分支等於放棄階段內的細碎 commit，而且 git 的刪除檢查不能用來證明已經整合。刪除時要確認階段分支上沒有未整合的 commit，也就是分支頂端仍等於 squash commit 記錄的 `Reviewed-SHA`；而且這個條件要在**刪除當下**由 git 檢查，因為核對完到刪除之間，仍可能有人推上新的 commit。

**怎麼做**（在整合 worktree，核對與刪除為同一段指令）：
```bash
unset REVIEWED
P='^Phase: <topic>-p1$'
STAGE=feat/<topic>-p1-<slug>
git fetch origin \
  && R_SQ=$(git log -1 --all-match --grep="$P" --grep='^Reviewed-SHA:' --format=%H origin/feat/<topic>) \
  && S_SQ=$(git log -1 --all-match --grep="$P" --grep='^Skip-Reviewed-SHA:' --format=%H origin/feat/<topic>) \
  && { { test -n "$R_SQ" && test -z "$S_SQ" \
         && test "$(git log -1 --format='%(trailers:key=Phase,valueonly)' "$R_SQ")" = '<topic>-p1' \
         && test -z "$(git log -1 --format='%(trailers:key=Skip-Review,valueonly)' "$R_SQ")" \
         && REVIEWED=$(git log -1 --format='%(trailers:key=Reviewed-SHA,valueonly)' "$R_SQ"); } \
    || { test -n "$S_SQ" && test -z "$R_SQ" \
         && test "$(git log -1 --format='%(trailers:key=Phase,valueonly)' "$S_SQ")" = '<topic>-p1' \
         && test -n "$(git log -1 --format='%(trailers:key=Skip-Review,valueonly)' "$S_SQ")" \
         && REVIEWED=$(git log -1 --format='%(trailers:key=Skip-Reviewed-SHA,valueonly)' "$S_SQ"); }; } \
  && test -n "$REVIEWED" \
  && test -n "$(git log -1 --all-match --grep="$P" --grep='^Validated-SHA:' --format=%H origin/feat/<topic>)" \
  && test "$(git rev-parse "origin/$STAGE")" = "$REVIEWED" \
  && { ! git show-ref --verify --quiet "refs/heads/$STAGE" \
       || test "$(git rev-parse "$STAGE")" = "$REVIEWED"; } \
  && git push --force-with-lease="refs/heads/$STAGE:$REVIEWED" origin --delete "$STAGE" \
  && { ! git show-ref --verify --quiet "refs/heads/$STAGE" \
       || { { test ! -d ../<repo>-p1 || git worktree remove ../<repo>-p1; } \
            && git update-ref -d "refs/heads/$STAGE" "$REVIEWED"; }; }
```
依序確認：整合分支有該階段的 squash commit（具 `Reviewed-SHA`，或無 `Reviewed-SHA` 時同時具備合法且與 `Phase` 連續無空行之 `Skip-Review` 與 `Skip-Reviewed-SHA`；兩者互斥不可混用，亦不可無條件跳過核對）、有 4.6 驗證紀錄、遠端階段分支頂端等於核對後的 `REVIEWED`（即 `Reviewed-SHA` 或 `Skip-Reviewed-SHA`）；本機有同名階段分支時，它的頂端也要等於 `REVIEWED`。全部通過才刪除：
- 遠端：`--force-with-lease=<ref>:<預期值>` 讓遠端在刪除當下確認分支仍等於 `Reviewed-SHA`。核對後才有人推上新 commit 時，刪除會以 `stale info` 被拒絕（已實測）。
- 本機沒有階段分支（例如在沒有建立過該分支的另一台機器清理）時，只核對並刪除遠端，略過 worktree 與本機分支；本機有分支但 worktree 目錄不存在時，略過 worktree 移除。
- worktree：有未提交的變更時 `git worktree remove` 會拒絕，先查明。
- 本機：`git update-ref -d <ref> <預期值>` 只在分支仍等於 `Reviewed-SHA` 時刪除，不一致會拒絕（已實測）。這裡不用 `git branch -d`：它的檢查對象是**上游分支**（設定了 upstream 時），不是整合分支。前面執行過 `push -u`，所以只要階段分支已完整推送，即使還沒整合，`-d` 也會成功，只會印出警告（已實測）；反過來，squash 合併過、但沒有設定 upstream 的分支，`-d` 會判定「沒有完全合併」而失敗。**`-d` 成功與否都不能當作整合完成的證明。**
- 任一步被拒絕就停止，交回階段執行者確認多出的 commit。

階段分支完成 squash 合併後就結束使用。後續追加的工作從整合分支另開新分支，不沿用舊分支。依 GitLab 官方文件 *Squash and merge*，squash 合併後繼續在來源分支工作，歷史會與目標分支分歧，必須 rebase 或把目標分支併回才能同步；GitHub 官方文件 *About pull request merges* 也提醒同一個分支 squash 後繼續使用，可能要重複解決相同的衝突。本規範選擇直接結束使用，省去這個步驟。

### 4.9 走 MR 時的平台操作：GitLab 與 GitHub

**為什麼**：4.5、4.7 的合併可以在本機做，也可以由平台透過 MR 執行。走 MR 時，按下合併的是平台，本機的 SHA 核對管不到那一刻，而且平台指令的結果不一定是表面上那樣：省略旗標不等於關閉選項（`glab` 只在選項為 true 時送出欄位），指令成功也不等於已經合併（自動合併、merge queue 會在排隊時就結束）。所以每次合併都要「合併前讀回、明確指定選項、合併後讀回」，核對通過才進行後續步驟。

**共同規則**（兩個平台都適用）：
- 合併前讀回 MR：仍是開啟狀態；來源與目標分支正確（4.5 是階段分支 → 整合分支，4.7 是整合分支 → `main`），而且來源在同一個 repo（不是 fork）；來源分支頂端等於要合併的 SHA；平台不會在合併時刪除來源分支；沒有已排程的自動合併。同一個來源分支可能同時有指向不同目標的 MR，只核對 SHA 擋不住填錯編號。
- 本版不支援 merge queue：目標分支要求 merge queue 時，合併指令只會把 MR 排入佇列，平台稍後仍可能自行合併，與「不排程自動合併」矛盾，所以合併前檢查並拒絕。
- 合併時帶 SHA 條件（4.5 帶 `Reviewed-SHA`，4.7 帶步驟 2 的 `FINAL`），並**明確**指定是否 squash、不刪來源分支、不排程自動合併。
- 合併後讀回平台狀態，確認是已合併，取得合併結果的 SHA，存入 `PLATFORM_SHA`。讀不到（例如仍在排隊）就停止，稍後只重跑讀回那兩行；**待合併不能當成完成**。
- squash commit 的訊息用指令直接指定為 5.2 格式（含 trailer），不使用平台的預設訊息。
- **白名單免審邊界**：本版白名單免審路徑（`Skip-Review`／`Skip-Reviewed-SHA`）僅限本機 4.5 合併；走平台 MR（4.9）時一律維持正常審查取得 `Reviewed-SHA`。
- 階段分支一律由 4.8 刪除。

**4.5 走 MR 合併後的同步核對**（在整合 worktree，接續合併的終端機）：
```bash
unset MERGED_SHA
test -n "${PLATFORM_SHA:-}" \
  && git fetch origin \
  && test "$(git rev-parse origin/feat/<topic>)" = "$PLATFORM_SHA" \
  && test "$(git ls-remote origin refs/heads/feat/<topic>-p1-<slug> | cut -f1)" = "$REVIEWED" \
  && test -z "$(git status --porcelain)" \
  && git merge --ff-only origin/feat/<topic> \
  && test "$(git rev-parse HEAD)" = "$PLATFORM_SHA" \
  && test "$(git log -1 --all-match --grep='^Phase: <topic>-p1$' --grep='^Reviewed-SHA:' \
       --format='%(trailers:key=Reviewed-SHA,valueonly)' HEAD)" = "$REVIEWED" \
  && MERGED_SHA=$PLATFORM_SHA \
  && echo "OK：整合分支 $MERGED_SHA 已包含受審版本 $REVIEWED"
```
- 依序確認：平台回報的合併結果就是遠端整合分支頂端；遠端階段分支仍在且等於受審 SHA（用 `ls-remote` 直接查遠端，因為 `fetch` 預設不會移除已刪除分支的本機紀錄）；本機整合分支快轉到合併結果；squash commit 記錄的就是受審 SHA。
- 全部通過才設定 `MERGED_SHA`，4.6 步驟 1 要求 HEAD 等於它。任一項不通過時 `MERGED_SHA` 是空的，就算接著執行 4.6 也不會建立驗證紀錄（模擬腳本 S17–S19）。
- 遠端階段分支已被平台刪除時：細部 commit 只剩本機或其他 clone 的副本，先查明並補推，再重跑這段核對。

**4.7 走 MR 合併回 main 後的核對**（在 checkout `main` 的工作目錄，接續 4.7 步驟 2 的終端機）：
```bash
test -n "${PLATFORM_SHA:-}" && test -n "${FINAL:-}" && test -n "${MAIN_BASE:-}" \
  && git fetch origin \
  && test "$(git rev-parse origin/main)" = "$PLATFORM_SHA" \
  && test "$(git rev-parse "$PLATFORM_SHA^1")" = "$MAIN_BASE" \
  && test "$(git rev-parse "$PLATFORM_SHA^2")" = "$FINAL" \
  && echo "OK：main 的合併來源是 4.7 驗證紀錄"
```
- 確認 `main` 的新頂端是一個 merge commit，兩個父節點分別是驗證時的 `main` 與 4.7 驗證紀錄 commit。平台誤用 squash 時沒有第二個父節點，核對會失敗（模擬腳本 S20、S21）。

#### GitLab

**專案設定**（Settings > Merge requests）：
- Merge method 選「Merge commit with semi-linear history」（試跑採用，理由與代價見本節最後），並保持「Enable automatic rebase prior to merge」關閉。
- Squash 選「Allow」或「Encourage」：選「Require」時 4.7 也會被 squash，選「Do not allow」時 4.5 無法走 MR。
- 不要把「Delete source branch」設為預設。

**4.5 階段合併**：不用 `glab mr merge`。它只在選項為 true 時送出欄位，省略 `--squash`、`-d` 不等於明確關閉，而且 `--auto-merge` 預設為 true（`glab` 1.115.0 說明）。改用 `glab api` 直接呼叫合併 API，每個選項都明確送出：
```bash
unset PLATFORM_SHA
MR=<MR 編號>
SRC=feat/<topic>-p1-<slug> DST=feat/<topic> WANT=$REVIEWED
glab api "projects/:fullpath/merge_requests/$MR" \
  | jq -e --arg s "$WANT" --arg src "$SRC" --arg dst "$DST" \
      '.state == "opened" and .sha == $s and .source_branch == $src and .target_branch == $dst
       and .source_project_id == .target_project_id
       and .force_remove_source_branch != true and .merge_when_pipeline_succeeds != true' >/dev/null \
  && glab api --method PUT "projects/:fullpath/merge_requests/$MR/merge" \
       -f sha="$WANT" -F squash=true -F should_remove_source_branch=false -F auto_merge=false \
       -f squash_commit_message="$(cat squash-msg.txt)" >/dev/null \
  && PLATFORM_SHA=$(glab api "projects/:fullpath/merge_requests/$MR" \
       | jq -r 'select(.state == "merged") | .merge_commit_sha // empty') \
  && test -n "$PLATFORM_SHA"
```
- 合併前讀回的條件見共同規則。`merge_when_pipeline_succeeds` 為 true 表示已有人設定自動合併（官方 API 文件），先在 MR 上取消再重跑。merge train 屬於 merge queue 類機制，本版不支援（GitLab 需要 Premium 以上）。
- `sha` 不一致時 API 回傳 409，不會合併（官方 API 文件）。
- `.force_remove_source_branch` 為 true 表示專案設定會強制刪除來源分支；官方文件沒有寫明送出 `should_remove_source_branch=false` 能否蓋過它，所以合併前先擋下。
- 結果：整合分支上出現 squash commit 加一個 merge commit（官方文件 *Merge methods*：semi-linear「A merge commit is created for every merge」）。`merge_commit_sha` 是這個 merge commit，也就是整合分支的新頂端（模擬腳本 S16）。

**4.7 合併回 main**：同一段指令，第三行改為 `SRC=feat/<topic> DST=main WANT=$FINAL`，改送 `-F squash=false`，不送 `squash_commit_message`（可用 `-f merge_commit_message="Merge branch 'feat/<topic>'"` 指定 merge commit 訊息），之後執行上面的「合併回 main 後的核對」。

**驗證後目標分支又更新（時間差）**：試跑採用 semi-linear。它仍產生 merge commit，但只在可以快轉時才允許合併（官方文件 *Merge methods*，Free 也可用），所以目標分支在驗證後有更新，MR 就無法合併，必須重新同步與驗證：
- 4.7：步驟 1 已併入 `main`，`main` 沒有更新時可以合併；`main` 更新後 MR 會被擋下，回到 4.7 步驟 1。
- 4.5（代價）：merge method 是專案層級設定，階段 MR 也受同樣限制。每合併一個階段並推送驗證紀錄後，其他階段都要先依 4.3 併入整合分支，SHA 改變後依 4.4 重新確認並取得新的 `Reviewed-SHA`，才能合併。
- 必須保持「Enable automatic rebase prior to merge」關閉：開啟後，平台在合併當下於伺服器端 rebase，不修改原來源分支，也不重跑 CI（官方文件 *Merge methods*，Automatic rebase before merge）。原來源分支的 SHA 仍符合 `sha` 核對，但實際合併進去的結果已不同於受審版本，所以 `sha` 核對攔不下來，只能靠這項設定保持關閉。
- 不要使用 MR 上的 rebase 按鈕或 `/rebase` 快速指令：它會在平台上 rebase 來源分支（官方文件 *Merge request conflicts*，Rebase in the GitLab UI），來源分支的 commit 被改寫、SHA 改變。合併前讀回的 `sha` 核對會因此失敗，但改寫已經發生；必須重新審查並取得新的 `Reviewed-SHA`，不能沿用原本的確認。
- merge train（Premium 以上）屬於 merge queue 類機制，本版不支援。
- 試跑時要確認平台確實拒絕合併，並記錄其他階段同步、重新審查的成本，再決定是否正式採用（8.1、9.1 第 6 點）。

#### GitHub

**repo 設定**（Settings > General > Pull Requests）：
- 同時開啟「Allow merge commits」與「Allow squash merging」。
- 關閉「Automatically delete head branches」。
- 不要對 `feat/*` 設「Require a pull request before merging」：階段分支與整合分支都符合這個樣式，會擋下 4.3 的直接推送與 4.6 推送驗證紀錄（依規則套用範圍推論，未實測）。`main` 可以用 ruleset（依分支套用的規則組）的同一條規則，限定只能用 merge 合併。

**4.5 階段合併**：
```bash
unset PLATFORM_SHA
PR=<PR 編號>
SRC=feat/<topic>-p1-<slug> DST=feat/<topic> WANT=$REVIEWED
test "$(gh api 'repos/{owner}/{repo}' --jq .delete_branch_on_merge)" = false \
  && test "$(gh api "repos/{owner}/{repo}/rules/branches/$DST" \
       --jq '[.[] | select(.type == "merge_queue")] | length')" = 0 \
  && test "$(gh api graphql -F owner='{owner}' -F name='{repo}' -f branch="$DST" \
       -f query='query($owner:String!,$name:String!,$branch:String!){repository(owner:$owner,name:$name){mergeQueue(branch:$branch){id}}}' \
       --jq '.data.repository.mergeQueue == null')" = true \
  && test "$(gh pr view "$PR" --json state,headRefOid,headRefName,baseRefName,isCrossRepository,autoMergeRequest \
       --jq '[.state, .headRefOid, .headRefName, .baseRefName, (.isCrossRepository | tostring), (.autoMergeRequest == null | tostring)] | join(" ")')" \
       = "OPEN $WANT $SRC $DST false true" \
  && gh pr merge "$PR" --squash --match-head-commit "$WANT" \
       --subject "<5.2 標題>" --body-file squash-msg.txt \
  && PLATFORM_SHA=$(gh pr view "$PR" --json state,mergeCommit \
       --jq 'select(.state == "MERGED") | .mergeCommit.oid') \
  && test -n "$PLATFORM_SHA"
```
- merge queue 可以從舊版分支保護（classic branch protection）或 ruleset 啟用（官方文件 *Managing a merge queue*），REST 的 rules 端點只說明會回傳 ruleset 的規則，所以兩邊都查：REST 有沒有 `merge_queue` 規則、GraphQL 的 `mergeQueue` 是否為 null。目標分支要求 merge queue 時，`gh pr merge` 即使沒加 `--auto`，也會啟用自動合併或把 PR 加入佇列（`gh` 2.100.0 說明），所以本版在合併前就拒絕。
- PR 已有 `autoMergeRequest`（有人設定了自動合併）時，先用 `gh pr merge "$PR" --disable-auto` 取消再重跑。
- 不加 `--auto`，也不加 `-d`／`--delete-branch`（它會連本機分支一起刪除）。最後仍要讀回 `MERGED`：讀不到時，先確認 PR 沒有自動合併或佇列狀態，再查明原因。
- 結果：只產生一個 squash commit（官方文件 *About pull request merges*：「turns all commits … into one commit on the base branch」；模擬腳本 S15），`mergeCommit.oid` 就是它。

**4.7 合併回 main**：同一段指令，第三行改為 `SRC=feat/<topic> DST=main WANT=$FINAL`，用 `--merge`（GitHub 的 merge commit 等同 `--no-ff`），不加 `--subject`／`--body-file` 也可以，之後執行上面的「合併回 main 後的核對」。

**驗證後目標分支又更新（時間差）**：`main` 開啟「Require status checks to pass」並勾選「Require branches to be up to date before merging」，驗證後 `main` 有更新，PR 就不能合併，回到 4.7 步驟 1。這需要 `main` 已設定必要的狀態檢查。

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
- 交接內容（下一步、未完成事項）不寫進 commit，寫進交接紀錄（第 6 節）。
- trailer 必須連在一起放在訊息最後一段，中間不能有空行。

### 5.2 階段 squash commit（整合分支上）

```
feat(<topic>-p<N>): <這個階段完成了什麼>

目的：<為什麼需要這個階段>
關鍵決策：<採用的做法與理由>
放棄的方案：<只有實際討論過取捨時才寫，否則整行省略>
合併前驗證：<合併前的審查結論；已通過的檢查；未驗證項目，沒有就寫「無」>

Refs: <票號>
Phase: <topic>-p<N>
Reviewed-SHA: <最後一次審查的受審 SHA>
Review: <MR 或審查紀錄連結；換環境後可能失效，只當補充>
```
- 這是長期保存的紀錄，body 3–5 行，足以說明目的、成果和關鍵取捨即可，不為了套範本補內容。
- 「合併前驗證」這一行不可省略（記錄合併當下已完成的審查與檢查；整合後的驗證另由 4.6 的 `chore(verify)` commit 記錄）。
- `Reviewed-SHA` 僅作為文字識別受審版本，不會建立 git 父子關聯，也不承諾在階段分支刪除後仍保留該原始 commit。
- **白名單免審階段（`Skip-Review` 留痕）**：僅當階段符合 4.4 第 6 點白名單且已建立 `workflow-records/<topic>/skip-p<N>.md` 時，省略 `Reviewed-SHA:` 與 `Review:`，改為在最後一段（與 `Refs`、`Phase` 連續無空行）寫入：
  ```
  Skip-Review: <topic>-p<N> <免審理由>
  Skip-Reviewed-SHA: <階段分支受核對頂端 SHA>
  ```
  `Reviewed-SHA` 與 `Skip-Review`／`Skip-Reviewed-SHA` 嚴格互斥，絕不可偽造或以 `git rev-parse` 代填 `Reviewed-SHA`。

### 5.3 驗證紀錄 commit（整合分支上）

```
chore(verify): <topic>-p<N> 整合驗證通過

驗證結果：<跑了哪些檢查與結果；未驗證項目，沒有就寫「無」>

Validated-SHA: <執行驗證當下的 commit SHA>
Main-Base: <僅 4.7 使用：驗證時的 origin/main SHA>
Refs: <票號>
Phase: <topic>-p<N>
```
- 專門用於保存 4.6（階段整合後）與 4.7（合併 `main` 前）的驗證結論，確保不依賴外部平台即可在 git 歷史中追溯。
- 建立指令見 4.6、4.7：trailer 一律用 `--trailer` 加入，並以 `--only` 搭配 tree 核對，確保驗證紀錄 commit 不含任何程式變更。

### 5.4 trailer 查詢

最後一段的 `Key: value` 是 git trailer，git 可以直接解析：
```bash
git log --oneline --grep='^Phase: <topic>-p1$'                       # 某階段的所有 commit（$ 避免連 p10、p11 一起找到）
git log --format='%h %s | %(trailers:key=Refs,valueonly)'            # 列出每個 commit 對應的票號
git log --format='%h %s | %(trailers:key=Validated-SHA,valueonly)'   # 列出所有驗證紀錄與對應的受測 SHA
```

## 6. 交接紀錄

**為什麼**：「下一步要做什麼」只在開發中有用，寫進 commit 會在完成後變成雜訊；但交接紀錄如果只存在本機，換環境就無法接手。

**怎麼做**：
- 每個專案事先指定**持久存放位置**：repo 內的固定目錄（若放進 repo，需注意合併進 `main` 前是否清理）、票單，或團隊文件平台三選一。是否進 repo 由專案決定，但不可只存在本機。
- 每個階段一份交接紀錄，固定包含：

  | 欄位 | 內容 |
  |---|---|
  | 目前狀態 | 完成到哪，對應的分支與 SHA |
  | 已做的決定 | 決定內容與理由 |
  | 已驗證／未驗證 | 各項目的執行方式（指令）與結果；未驗證的寫原因 |
  | 下一步 | 下一個要做的事與驗證點 |
  | 環境設定 | 需要哪些設定、**從哪裡取得**；不寫密碼、token 等機密值 |
  | 相關連結 | 規劃書版本、審查紀錄、票單 |

- session 結束前更新交接紀錄（首行寫一句話結論＋最多 5 行關鍵事實，長測試／命令輸出存檔並附路徑，對應 `trial-templates.md` 模板 A）；下一個 session 開始時先讀交接紀錄，再讀 `git log <base tag>..HEAD`。

## 7. 已知劣勢與風險

1. **語意衝突仍可能發生**：4.2 的契約先行只能降低風險，最後仍要靠 4.6 的整合驗證。
2. **細部歷程不長期保存**：這是刻意的取捨（第 2 節）；如果有人期待事後查到每一個細部 commit，會落空。
3. **整合者是瓶頸**：階段合併依序進行，整合與驗證的速度就是平行開發的上限。
4. **squash 訊息與審查紀錄的品質要靠紀律**：目前沒有工具強制檢查格式或 SHA 是否對得上。
5. **worktree 環境成本**：每個 worktree 都要各自安裝相依套件；大型專案受限於磁碟空間與安裝時間，能同時開的 worktree 數量有限。
6. **分支與 tag 數量增加**：命名規則和清理步驟沒落實的話，遠端會累積很多過期分支和 tag。
7. **與既有 MR 流程的相容性**：如果 repo 強制所有 MR 都 squash（例如 GitLab 的「Require」），4.7「保留階段 commit」就無法成立；GitLab 的 squash 與 merge method 是專案層級設定，選「Merge commit」或試跑採用的 semi-linear 時，整合分支上每個階段都會多一個 merge commit。GitHub 的 squash 只產生一個 commit。設定方式見 4.9。
8. **核對與合併之間仍有時間差**：4.7 步驟 2 核對後、實際合併前，遠端 `main` 仍可能更新。本機合併會被 push 拒絕擋下；走 MR 時要靠平台設定把關：GitHub 用「Require branches to be up to date before merging」；GitLab 試跑採用 semi-linear，代價是其他階段要同步並重新確認（4.9）。平台實際是否擋下仍待試跑確認（第 8 節）。

## 8. 待驗證假設與試跑驗收

### 8.1 待驗證假設

| 假設 | 依據 | 驗證方式 |
|---|---|---|
| 不能依賴平台保留已合併 MR 的細部 commit | GitLab 官方文件 *Merge request troubleshooting*：「The merge request `head` ref is deleted 14 days after a merge request is closed or merged.」文件沒有標示適用版本，也沒說可以調整。GitHub 官方文件只寫 `refs/pull/<N>/head` 是唯讀，沒有寫保留多久 | 確認實際平台的版本與行為；合併後立即 `ls-remote` 只能證明「當下還在」，不能證明長期保留 |
| 目標 repo 的 MR 設定允許「階段 MR squash、整合 MR 不 squash」 | GitLab：squash 選項為專案層級，「Allow」「Encourage」允許逐次決定（官方文件 *Squash and merge*）。GitHub：可同時允許 merge 與 squash，ruleset 可依分支限定合併方式（官方文件 *Available rules for rulesets*） | 檢視 repo 實際設定，並在試跑時各合併一次確認結果 |
| SHA 條件式合併在頂端不一致時確實會拒絕 | GitLab 官方 API 文件（`sha` 不一致回傳 409）；GitHub `gh pr merge --match-head-commit` 說明 | 試跑時故意帶舊的 SHA 合併一次，確認被拒絕 |
| 4.9 的平台指令照寫的方式運作：`glab api` 的 `:fullpath` 與 `-F` 布林值、合併 API 回傳後讀回即為 `merged`、`gh pr view` 的 `mergeCommit` | `glab` 1.115.0 `api` 說明（`:fullpath`、`-F` 會把 `true`／`false` 轉成布林值）；GitLab 官方 API 文件（`state`、`merge_commit_sha`、`auto_merge`）；`gh` 2.100.0 `pr view` 說明（JSON 欄位） | 試跑時逐段執行並檢查輸出；合併剛完成時讀回可能還不是 `merged`，屆時只重跑讀回那兩行 |
| GitHub 在自訂 squash 訊息後不會另外附加 `Co-authored-by` 等 trailer，或附加後仍能解析 5.2 的 trailer | 尚無（讀過的官方文件沒有提到） | 試跑時用多位作者的 PR 合併，執行 `git log -1 --format='%(trailers)'` 檢查。解析不到時 4.9 的同步核對與 4.8 都會失敗並停止，不會誤刪 |
| 4.9 能偵測 GitHub 目標分支的 merge queue：沒有 merge queue 時 GraphQL `mergeQueue` 回傳 null，REST rules 端點沒有 `merge_queue` 規則 | REST 官方文件列有 `merge_queue` 規則類型；GraphQL 文件只寫「The merge queue for a specified branch」，沒寫沒有佇列時的回傳值 | 試跑時在沒有與有 merge queue 的分支各查一次，並確認 REST 端點接受含 `/` 的分支名稱（例如 `feat/<topic>`）。判斷錯誤或查詢失敗時都是拒絕合併，不會誤合併 |
| 平行 2–3 個 worktree 時，環境準備成本可以接受 | 尚無 | 試跑時記錄每個 worktree 的準備時間 |
| 階段 squash 訊息與驗證 commit 品質足夠作為長期紀錄 | 尚無 | 由 8.2 的交接演練判斷 |
| 平台能在合併時擋下「目標分支已更新、合併結果未驗證」的情況 | GitLab：試跑採用的 semi-linear 只在可快轉時允許合併（官方文件 *Merge methods*，Free 可用）。GitHub「Require branches to be up to date before merging」（官方文件 *Available rules for rulesets*） | 試跑時各做一次「驗證後目標分支更新」，確認平台拒絕合併。GitLab 另外記錄每次階段合併後，其他階段同步與重新審查的次數和時間，作為是否正式採用 semi-linear 的依據 |

### 8.2 試跑驗收：換環境接手演練

除了測試 git 指令，試跑時必須做一次換環境接手演練，這是判斷第 1 節目標是否達成的主要依據。

**怎麼做**：
1. 找一位沒參與開發的人，或開一個沒有任何先前對話的新 session。
2. 只提供遠端 repo 位置和交接紀錄的位置。
3. 請對方說明：目前完成到哪、為什麼這樣做、哪些還沒驗證、下一步怎麼執行（含指令）。
4. 由原開發者核對；說錯或答不出來的部分，回頭檢查是哪一份紀錄缺漏，並修訂本規範。

## 9. 待決事項

### 9.1 本次討論結果（已採用，可再提意見）

1. **規劃書是否進 repo**：由專案自行決定；但票號必須能連到**明確的規劃版本**（例如 `<topic>-plan-v1` tag 或文件版本），不能只連到持續變動的最新內容。
2. **階段 squash commit 長度**：body 3–5 行；「放棄的方案」只有實際討論過才寫。
3. **整合驗證結果保存方式**：於 4.6、4.7 驗證通過後建立 `chore(verify)` commit 記錄 `Validated-SHA`，列為「每階段 squash」的允許例外。
4. **核對不通過就停止**：4.5 的受審 SHA、4.6／4.7 的受測版本與驗證結果、4.7 的 `Main-Base`、4.8 的階段分支頂端，都用指令核對並以 `&&` 串接，跨區塊的前提以 shell 變數傳遞；核對不通過時後續指令不會執行（見第 4 節開頭的共同規則）。4.8 的刪除另以 `--force-with-lease` 與 `update-ref -d` 在刪除當下再次確認。
5. **squash 衝突交回階段分支處理**：以 `git reset --merge` 還原整合 worktree，在階段分支解決衝突並重新審查後再合併（4.5）。
6. **GitLab 試跑採用 semi-linear**：merge method 選「Merge commit with semi-linear history」並關閉 automatic rebase，讓「驗證後目標分支更新」必須重新同步與驗證（4.9）。試跑時確認平台確實拒絕合併，並記錄其他階段同步與重新審查的成本，再決定是否正式採用。

### 9.2 仍待決定

1. **trailer 欄位**：`Refs` / `Phase` / `Reviewed-SHA` / `Validated-SHA` / `Main-Base` / `Review` 是否足夠，或需要增減？
2. **交接紀錄的預設存放位置**：repo、票單或團隊文件平台，團隊是否要統一一種？
3. **試跑專案**：先挑哪個專案試跑一輪（含 8.2 演練），再決定是否定為正式規則？
4. **驗證紀錄的替代做法（保留為替代方案，目前不採用）**：`git merge --squash` 只暫存不 commit，可以先跑整合驗證、再把結果寫進 squash commit，省去空的驗證 commit 與例外規則。採用前要補的前提：
   - 驗證失敗時的取消方式是 `git reset --merge`，不是 `git merge --abort`（squash 不建立 `MERGE_HEAD`，已實測）。
   - 4.7 比照辦理時必須用 `git merge --no-ff --no-commit`；只寫 `--no-commit`，遇到 fast-forward 仍會直接移動分支（已實測）。
   - 已實測的只有「暫存時的 tree 與 commit 後的 tree 雜湊相同」，這只證明快照一致，整套取消與重來的流程尚未驗證。
   - 目前「先 commit、再驗證、再記錄」已能解決時序問題，沒有必要為了減少空 commit 更換設計。

## 10. 修訂紀錄

| 版本 | 日期 | 內容 |
|---|---|---|
| v0.1 | 2026-11-24 | 初版草案 |
| v0.2 | 2026-11-24 | 依 Codex 審查修訂：①修正階段分支起點（v0.1 從規劃 tag 建立，會漏掉 4.2 的契約），新增 `<topic>-base-v<N>` 共同起點與相依階段起點規則；②新增整合者角色與固定整合 worktree，階段合併依序進行；③4.1 階段規劃新增前置階段、共用檔案負責者、允許開始條件；④4.4 審查紀錄綁定基準 SHA 與受審 SHA，新增重驗規則；⑤4.6 整合驗證失敗時停止後續合併；⑥4.7 合併前先併入最新 `main` 並驗證；⑦第 2 節明訂歷程保存的承諾範圍；⑧4.8 修正 `branch -d` 敘述（有 upstream 時檢查的是上游分支，成功不代表已整合），新增階段分支結束使用的規定；⑨Phase 查詢補上 `$` 結尾；⑩4.5 區分本機 squash 與 GitLab merge method 的結果；⑪第 6 節要求交接紀錄放在跨環境取得得到的位置，並固定欄位；⑫第 8 節依 GitLab 文件改寫保留假設，新增換環境接手演練；⑬trailer `Reviewed` 改為 `Review`，指向審查紀錄連結 |
| v0.3 | 2026-11-24 | ①第 2 節新增「為什麼歷程要寫在 commit，不能只放在 MR」：MR 內容存在平台資料庫，clone、mirror、換平台時不會跟著 repo 走；②長期保存的依據改為以階段 squash commit 內容為準，MR 與外部紀錄只當補充；③4.4 改為審查與驗證結論必須寫進 squash commit；④5.2 新增「驗證」一行（不可省略）與 `Reviewed-SHA` trailer，`Review` 連結標明只當補充 |
| v0.4 | 2026-11-24 | ①解決整合驗證結果寫入 git 的時序問題：5.2 改為記錄「合併前驗證」，4.6 與 4.7 驗證通過後新增 `chore(verify)` 空 commit 保存結果與 `Validated-SHA`，並於第 2 節列為每階段 squash 的允許例外；②4.5 合併前核對遠端階段分支頂端與 `Reviewed-SHA` 並直接對該 SHA 執行 squash，明定目標基準變動確認與衝突重驗規則；③修正第 2 節 shallow clone 例外與 5.2 `Reviewed-SHA` 不建立 git 父子關聯／不保證保留原始 commit 的精準表述；④4.3 同步整合分支前補上 `git fetch origin`；⑤4.7 本機合併回 `main` 補齊工作目錄檢查、`--ff-only` 對齊遠端與 `git push origin main`；⑥`chore(verify)` 建立指令改用 `--trailer`（原本多個 `-m` 會讓 trailer 只解析到最後一行，`\$(...)` 也不會展開成 SHA，皆已實測），5.1、5.3 補充 trailer 格式說明；⑦9.2 新增第 4–7 點審查意見待決 |
| v0.5 | 2026-11-24 | 依 Codex 第二輪審查修訂（各項 git 行為皆已實測）：①4.5 受審 SHA 核對改為指令判斷並以 `&&` 串接，不一致時不執行 squash；②4.5 squash 衝突改用 `git reset --merge` 還原（squash 不建立 `MERGE_HEAD`，`merge --abort` 無效），並交回階段分支解決與重新審查；③4.6、4.7 驗證前固定受測 SHA 並要求工作目錄乾淨，驗證後核對 HEAD 與追蹤檔案，以 `--only --allow-empty` 建立驗證紀錄並核對 tree 與受測版本相同（`--allow-empty` 會夾帶暫存內容）；④4.7 新增 `Main-Base` trailer，合併前核對本機與遠端 `main` 都等於驗證基準，並只合併核對過的整合分支 SHA（`--ff-only` 無法發現本機多出的 commit）；⑤4.8 刪除前核對階段分支頂端等於 `Reviewed-SHA`，避免刪掉未整合的 commit；⑥第 7 節新增核對與合併之間的時間差風險，第 8 節新增對應待驗證假設；⑦9.2 原第 4、5、7 點移入 9.1 並落實到流程，原第 6 點保留為替代方案並修正取消指令；⑧同目錄 `sim-v0.5.sh` 以 4.5–4.8 的指令模擬正常流程與 6 種異常情境（17 項全部通過） |
| v0.6 | 2026-11-24 | 依 Codex 第三輪審查修訂：①第 4 節開頭新增指令區塊共同規則（`&&` 串接、跨區塊以先 `unset` 的 shell 變數傳遞前提、`<驗證指令>` 直接串在記錄指令前）；②4.6、4.7 步驟改為驗證失敗或前一步失敗時不會建立驗證紀錄，4.7 併入 main 改用 `--no-edit`；③4.8 核對與刪除合為同一段指令，遠端以 `--force-with-lease=<ref>:<Reviewed-SHA>` 條件式刪除、本機以 `update-ref -d <ref> <Reviewed-SHA>` 條件式刪除，處理核對後才推上新 commit 的時間差（皆已實測）；④9.1 第 4 點同步更新；⑤4.7 步驟 3 補上 `git merge --ff-only "$MAIN_BASE"`：v0.5 要求本機 `main` 等於驗證基準，卻沒有把落後的本機 `main` 更新到基準的步驟，正常流程也會被擋下（由模擬腳本發現）；⑥模擬腳本改為 `sim-v0.6.sh`（49 項全部通過；6 個變異測試中 5 個被抓到，未被抓到的是拿掉 `--only`，說明見 4.6），修正測試失敗未被處理、部分斷言失敗不計數、情境準備失敗未停止等問題，並新增對應情境；`sim-v0.5.sh` 保留為紀錄，其結果不再作為驗收依據 |
| v0.6.1 | 2026-11-24 | ①4.8 改為本機沒有階段分支時也能清理：本機有同名分支才核對並刪除 worktree 與本機分支，worktree 目錄不存在時略過；仍維持單一 `&&` 串接，本機分支核對放在遠端刪除之前；前置核對不通過，不會開始清理；後續步驟失敗時立即停止，已完成的刪除不會自動還原（曾評估分成「遠端刪除」與「本機清理」兩段，模擬顯示第 2 段會在沒有驗證紀錄或遠端已有新 commit 時照樣刪除本機分支並回傳成功，因此不採用）；②`sim-v0.6.sh` 同步更新 4.8 區塊，新增「本機沒有階段分支」與「沒有驗證紀錄」兩個情境；③v0.6 修訂紀錄編號 ⑥⑦ 更正為 ⑤⑥ |
| v0.7 | 2026-11-24 | ①新增 4.9：走 MR 時 GitLab 與 GitHub 分別怎麼設定與合併，共同規則為 SHA 條件式合併（GitLab `glab mr merge --sha`、GitHub `gh pr merge --match-head-commit`）、用指令指定 squash 訊息、合併時不刪來源分支，並新增合併後的同步核對指令；②4.5、4.7 原本「按下合併前人工確認 SHA」改為指向 4.9；③第 7 節第 7、8 點與 8.1 補上兩個平台的差異，8.1 新增 SHA 條件式合併、GitHub 自動附加 trailer、merge queue 三項待驗證假設；④開頭新增用語說明（MR 泛指兩個平台）；⑤`sim-v0.6.sh` 新增 S15–S17（GitHub 式 squash、GitLab 式 squash 加 merge commit、平台預設訊息沒有 trailer），60 項全部通過；拿掉同步核對最後一項的變異會被 S17 抓到。平台本身的合併行為依官方文件與 `gh` 2.100.0 說明撰寫，未在實際平台執行；⑥第 4 節開頭共同規則的適用範圍改為 4.5–4.9；⑦v0.6.1 保留為 `git-branch-workflow-draft-v0.6.1.md` |
| v0.8 | 2026-11-24 | 依第四輪審查修訂：①4.9 共同規則改為「合併前讀回、明確指定選項、合併後讀回」：GitLab 改用 `glab api` 呼叫合併 API，明確送出 `squash`、`should_remove_source_branch=false`、`auto_merge=false`（`glab mr merge` 只在選項為 true 時送出欄位，且 `--auto-merge` 預設為 true），合併前擋下 `force_remove_source_branch`；GitHub 合併前讀回 `delete_branch_on_merge` 與 PR 頂端；兩者合併後都要讀回已合併狀態並取得 `PLATFORM_SHA`，排隊中不算完成；②新增 `MERGED_SHA`：4.5 本機合併或 4.9 同步核對通過才設定，4.6 步驟 1 要求 HEAD 等於它，同步核對失敗後接著執行 4.6 也不會建立紀錄；同步核對另以 `ls-remote` 確認遠端階段分支仍在；③新增 4.7 走 MR 後的核對（merge commit 的兩個父節點分別是 `MAIN_BASE` 與 `FINAL`）；④GitLab 時間差改寫為「目前選定的 Merge commit 不會阻止」，列出 semi-linear（Free 可用，需關閉 automatic rebase，代價是同步與重新審查成本）與 merge train，是否採用列入 9.2 第 5 點；第 7 節第 8 點與 8.1 同步修正，8.1 新增平台指令運作方式一項；⑤`sim-v0.6.sh` 新增 S18–S21 並擴充 S17，68 項全部通過；變異測試：拿掉 4.6 的 `MERGED_SHA` 核對、拿掉同步核對的 `ls-remote` 都會被抓到。平台 API／CLI 呼叫仍未在實際平台執行；⑥v0.7 保留為 `git-branch-workflow-draft-v0.7.md` |
| v0.9 | 2026-11-24 | 依第五輪審查修訂：①4.9 合併前讀回新增來源與目標分支核對（4.5 階段分支 → 整合分支、4.7 整合分支 → `main`），並確認來源不是 fork，避免填錯 MR／PR 編號時 SHA 核對仍通過；兩個平台的指令改用 `SRC`／`DST`／`WANT` 三個變數，4.7 只換這三個值；②本版排除 merge queue：GitHub 合併前以 REST rules 與 GraphQL `mergeQueue` 檢查目標分支，有 merge queue 就拒絕（`gh pr merge` 在這種分支即使沒加 `--auto` 也會排程合併）；兩個平台合併前都確認 MR／PR 沒有已排程的自動合併；③8.1 以 merge queue 偵測方式取代原「merge queue 與 `--match-head-commit` 並用」一項；④依審查建議與本次討論結果，GitLab 試跑採用 semi-linear 並關閉 automatic rebase：4.9 設定與時間差段落改寫（含其他階段需同步並重新確認的代價、不可使用 MR 的 rebase 按鈕），第 7 節第 7、8 點與 8.1 同步修正，原 9.2 第 5 點移為 9.1 第 6 點。平台指令只做語法檢查，未在實際平台執行；模擬腳本不涵蓋平台 API，本版未修改也未重跑；⑤v0.8 保留為 `git-branch-workflow-draft-v0.8.md` |
| v0.9.1 | 2026-11-24 | 依第六輪審查修訂：①4.9 GitLab 時間差段落把 automatic rebase 與手動 rebase 拆成兩點：automatic rebase 在伺服器端 rebase、不修改原來源分支、不重跑 CI（官方文件 *Merge methods*），原來源 SHA 仍會通過 `sha` 核對，所以只能靠設定保持關閉；MR 的 rebase 按鈕與 `/rebase` 會改寫來源分支，操作後必須重新審查並取得新的 `Reviewed-SHA`。v0.9 原文「兩者都會改寫來源分支」對 automatic rebase 不正確。「手動 rebase 會改變來源分支 SHA」是依官方文件「runs a rebase of the branch」的推論，未在平台實測；②只改說明文字，指令與模擬腳本未修改、未重跑；③v0.9 保留為 `git-branch-workflow-draft-v0.9.md` |
| v0.9.2 | 2026-12-08 | 納入 P0 借鑑與有條件契約變更：①4.1 新增規劃審查包（純事實＋定界）、高風險（金流／權限／批次刪資料）獨立階段切片建議，以及小任務合併單階段 `p1` 批次送審原則；②4.4 新增強制讀檔舉證（`路徑:行號` 或實測命令輸出）與「預設批評可能是錯的、不表決」對抗查證原則；③4.4 新增雙層阻塞（第一層無條件硬阻塞必 `需修正`，第二層非驗證失敗類套用重大三條件）與連續 3 輪修正後無第一層硬阻塞時可選單次確認輪 `3C`（通過後仍須以最新受審 SHA 作為 `Reviewed-SHA`）；④4.4、4.5、4.8、5.2 新增純文件／微改動白名單 `Skip-Review`＋`Skip-Reviewed-SHA` 留痕（須寫 `skip-p<N>.md`，與 `Reviewed-SHA` 嚴格雙向互斥、禁偽造；4.8 無 `Reviewed-SHA` 時改核對 `Skip-Reviewed-SHA` 才可清理；4.9 共同規則明訂本版免審路徑僅限本機 4.5 合併，走平台 MR 時一律維持正常審查取得 `Reviewed-SHA`）；⑤4.6 新增完成前驗證紅旗（假綠三問、假紅、mock 承重支、`git stash -u` 不可省 `-u` 防未追蹤檔殘留）；⑥第 6 節、`trial-templates.md` 與 `skill/SKILL.md` 納入精簡交接回報格式（首行結論＋最多 5 行關鍵事實、長輸出存檔附路徑）與顯式規則指路；⑦`sim-v0.6.sh` 保留原 S1–S21 斷言不刪改並擴充驗證未追蹤檔干擾／驗證失敗不建 `chore(verify)`、合法一般／免審訊息通過 `git interpret-trailers --parse` 與 4.5／4.8 核對、以及空行拆斷／雙向混用偽造／重複矛盾或他階段 `Skip-Review` 遭拒情境 |
