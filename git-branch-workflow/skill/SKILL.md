---
name: git-branch-workflow
description: >
  在 git repo 修改追蹤中的檔案時使用（功能開發、bug 修正、重構；不論使用者有沒有提到 commit），或使用者提到階段分支、
  整合分支、worktree 平行開發、Reviewed-SHA、chore(verify)、交接紀錄時使用。依「Git 分支與 commit
  工作流草案」執行：Claude 主 session 擔任整合者並負責所有 git 寫入，階段實作交給 subagent，
  審查交給獨立的唯讀 claude -p session。Claude Code 用 /git-branch-workflow。
---

# git-branch-workflow

## 0. 規範來源

- 唯一依據是草案：[git-branch-workflow-draft.md](../git-branch-workflow-draft.md)（相對於本 skill 目錄；skill 以 symlink 安裝時，以 symlink 指向的實際位置計算）。
  本 skill 只補充 AI agent 執行草案時的分工與注意事項，不複製草案的指令；指令一律回草案對應小節讀取當下版本。
- 先讀草案第 3 節（角色）與第 4 節開頭「指令區塊的共同規則」，再依角色讀需要的小節，不必一次讀完整份。
- 交接紀錄模板：同目錄的 `trial-templates.md` 模板 A。
- 顯式規則指路：執行任何動作前先對照上表／下表指出之草案對應小節與允許範圍；不可憑印象省略核對或越界修改。
- 本 skill 與草案衝突時以草案為準，並記入試跑紀錄（第 7 節）。

## 1. 適用範圍與角色

- 適用：在 git repo 修改追蹤中的檔案（功能開發、bug 修正、重構），不論使用者有沒有提到 commit；成果一律經整合分支、審查後才進 `main`。只讀的問答、調查、審查不需要開整合分支。
- 不適用：使用者明確要求直接修改、不走流程時。
- 專案自己的 CLAUDE.md／AGENTS.md 另有 git 流程規範時，以專案為準，不套用本 skill。
- 角色由執行環境決定，不需要使用者指定：

| 執行環境 | 角色 | 負責 | 不可做 | 要讀的草案小節 |
|---|---|---|---|---|
| Claude 主 session | 整合者 | 4.1 規劃、4.2 共用契約與 base tag、派工給階段執行者、送審、4.5 依序合併、4.6 整合驗證、4.7 合併回 `main`、4.8 清理、紀錄分支的 commit 與推送 | 自己在階段 worktree 開發 | 4.1、4.2、4.5–4.8、5.2、5.3 |
| Claude subagent（被派到某個階段） | 階段執行者 | 4.3 建立 worktree、開發、commit 與推送、4.4 依審查修正、寫交接紀錄檔 | 切換到 `feat/<topic>` 或 `main`；rebase、force push；合併、建立 `chore(verify)`、刪除分支；commit 紀錄分支 | 4.3、4.4、5.1、第 6 節 |
| 獨立 `claude -p` 唯讀 session | 審查者 | 依 4.4 審查受審 SHA，回覆完整審查紀錄 | 任何 git 寫入；修改 repo 檔案 | 4.4 |

使用者在對話中明確指定其他分工時，依使用者指示。

## 2. 整合者開工

1. `git fetch origin`、`git branch --show-current`、`git worktree list`，並讀紀錄分支（第 3 節）裡進行中 topic 的交接與審查紀錄。
2. 有進行中的 topic 就從紀錄接續；沒有就從 4.1 開始。先向使用者說明目前狀態與下一步再動手。
3. 專案設定盡量自己查，查不到才問：
   - 遠端：`origin`。repo 沒有遠端就停止並問使用者。
   - `<驗證指令>`：從專案 CLAUDE.md／AGENTS.md、`package.json` scripts、Makefile、CI 設定推得，寫進規劃書。
   - 預設不走 MR（4.5、4.7 在本機合併，4.9 不適用）；使用者要求走 MR 時才依 4.9。
4. 需求只需要一個階段或屬低風險小任務時，合併規劃成單一階段 `p1` 批次實作與送審，流程不省略。規劃審查包須為純事實＋明確定界（草案 4.1）；涉及金流／帳務、權限／驗證、批次刪資料之高風險變動須切為獨立階段。
5. 對外且不易撤回的動作先問使用者：4.7 步驟 3（合併並推送 `main`）、4.8 刪除遠端分支。推送 `feat/*` 分支、tag 與紀錄分支不必每次確認。

## 3. 紀錄存放（預設）

交接紀錄、審查紀錄、試跑紀錄放在獨立的紀錄分支 `workflow-records`，不放在階段分支：寫在階段分支會改變受審 SHA，每次更新紀錄都要重新審查。

- worktree：`../<repo>-records`（`<repo>` 是主 checkout 的目錄名稱）
- 檔案：`<topic>/handoff-p<N>.md`、`<topic>/review-p<N>-r<M>.md`、`<topic>/skip-p<N>.md`、`trial-log.md`
- 建立（整合者，只做一次；遠端已有就沿用）：
  ```bash
  git fetch origin
  if git show-ref --verify --quiet refs/remotes/origin/workflow-records; then
    git worktree add ../<repo>-records workflow-records
  else
    git worktree add --orphan -b workflow-records ../<repo>-records
  fi
  ```
- 只有整合者在紀錄 worktree commit 與推送（`git push -u origin workflow-records`）。subagent 與審查者只寫檔或回覆內容，避免多方同時操作同一個 worktree。
- 紀錄分支不合併進 `main`，4.8 也不刪除它。

## 4. 派工給階段執行者（subagent）

每個階段派一個 subagent；互不影響的階段可以平行派出。prompt 要自包含：

- 要先載入 `git-branch-workflow` skill，角色是 `<topic>-p<N>` 的階段執行者（顯式指路：必讀草案 4.3、4.4、5.1、第 6 節與禁止越界清單）
- 規劃書中這個階段的範圍（明確允許修改檔案）、完成條件、允許開始條件
- 分支名稱、base tag、worktree 路徑（`../<repo>-p<N>`）、`<驗證指令>`
- 交接紀錄檔的絕對路徑（在紀錄 worktree）
- 完成條件：commit 符合 5.1、已推送、驗證指令通過、交接紀錄已寫；回報與交接須採精簡格式（首行結論＋最多 5 行關鍵事實，長輸出存檔附路徑）並附上分支頂端 SHA

審查要求修正時，派新的 subagent，附上審查紀錄的路徑。

## 5. 送審（整合者呼叫唯讀 Claude 審查者）

階段執行者回報後，整合者取得基準 SHA（`git rev-parse origin/feat/<topic>`）與受審 SHA（遠端階段分支頂端），在 `<階段 worktree>` 內執行（Bash timeout 設 600000，或放背景執行）：

```bash
cd <階段 worktree> && claude -p --permission-mode plan --setting-sources "" \
  --tools "Read,Glob,Grep,Bash" \
  --allowedTools "Bash(git diff:*)" "Bash(git log:*)" "Bash(git show:*)" "Bash(git status:*)" \
  --add-dir <紀錄 worktree> <草案所在目錄> \
  --model opus --output-format text --no-session-persistence \
  "你是 git-branch-workflow 的審查者。依草案 4.4 審查 <topic>-p<N> 第 <M> 輪：基準 SHA <基準 SHA>，受審 SHA <受審 SHA>，交接紀錄 <交接紀錄路徑>。草案路徑：<草案絕對路徑>。不要寫計畫檔或呼叫 ExitPlanMode，直接輸出完整報告。最後的回覆就是完整審查紀錄（基準 SHA、受審 SHA、審查結論與問題清單、驗證結果、未驗證項目、試跑觀察），最後一行寫「審查結論：通過」或「審查結論：需修正」。" \
  > <紀錄 worktree>/<topic>/review-p<N>-r<M>.md
```

- 審查者預設只能讀 cwd（階段 worktree）；交接紀錄所在的紀錄 worktree 與草案所在目錄須以 `--add-dir` 開放（實測未開放時讀取被拒）。
- 審查者無法用 `$git-branch-workflow` 載入 skill，所以 prompt 直接給草案的絕對路徑（`<草案絕對路徑>`，位於 `<草案所在目錄>` 內），由整合者填入實際值。`--model opus` 可依需要改成其他模型。
- 唯讀由三層保證：`--setting-sources ""` 忽略使用者與專案的允許規則，`--allowedTools` 只放行唯讀的 git 指令，再加上 plan 模式。剩餘風險：`git diff --output=<檔案>` 仍可寫檔，因此審查結束後整合者要確認階段 worktree 沒有多出檔案。
- 審查者不能執行測試，需要跑測試的項目一律列為未驗證並說明原因。
- 審查紀錄由 stdout 轉向寫出：使用前先確認檔案存在且非空；指令的結束碼不是 0，或輸出為空，視為審查失敗，不得當作通過。
- 用 `tail -n 1` 讀結論行判定結果：
  - 需修正：依第 4 節派新的 subagent 修正，再送下一輪（`<M>` 加 1）。
  - 通過：commit 並推送紀錄分支，以這份紀錄的受審 SHA 作為 4.5 的 `Reviewed-SHA`。
  - 檔案不存在或為空、沒有結論行，或紀錄中的受審 SHA 與送審時不同：停止並回報，不要自行判定通過。
- 雙層阻塞與對抗查證（草案 4.4）：
  - 審查紀錄須附強制讀檔舉證（`路徑:行號` 或實測命令輸出）；面對批評採「預設批評可能是錯的、不表決」實證查核。
  - 第一層無條件硬阻塞（測試／驗證失敗、規格未達、假測試／過度 mock／刪改測試、越界修改、未實作 stub、安全／權限／資料損毀）一律判 `需修正`；第二層非驗證失敗類套用重大三條件，未達三條件者歸 `[建議]`。
  - 連續 3 輪修正後仍未過且已無第一層硬阻塞時，使用者可選單次確認輪 `3C`（僅審第 3 輪修正 diff；通過後仍須以最新受審 SHA 作為 `Reviewed-SHA`）。
- 白名單免審（`Skip-Review` 留痕，草案 4.4／5.2）：僅限純文件、註解、無邏輯設定檔或已被機械檢查完全覆蓋之微改動（排除任何程式碼／腳本／測試及引用他處行號／函式／指令語意之規範檔；嚴禁以改動行數少跳過程式碼審查）。免審時須寫 `<紀錄 worktree>/<topic>/skip-p<N>.md`（理由、檔案清單、自核輸出），於 4.5 改用 `Skip-Review`＋`Skip-Reviewed-SHA`，絕不可偽造或代填 `Reviewed-SHA`。
- Claude 審查者：只讀（只能執行 git diff／log／show／status），不執行任何 git 寫入；需要跑測試但被唯讀限制擋下時，列為未驗證項目並說明原因。

## 6. agent 執行草案指令區塊時的調整

草案的指令區塊以「同一個互動終端機」為前提。agent 的 shell 工具與互動終端機不同，只允許做下列調整，其他部分照草案原樣執行：

1. **shell 變數不會跨工具呼叫保留**：Claude Code 的 Bash 工具每次呼叫都是新的 shell，`MERGED_SHA`、`VERIFY_SHA`、`FINAL`、`MAIN_BASE`、`REVIEWED` 等變數在下一次呼叫會消失。草案要求在同一個終端機依序執行的區塊（例如 4.5 步驟 2 接 4.6、4.7 步驟 1a 接 1b、4.7 步驟 2 接步驟 3），要放在**同一次**指令呼叫裡執行，可以先寫成暫存腳本再用 `bash <腳本>` 執行。不要另外加 `set -e` 或改寫 `&&` 串接。
   - 變數消失時核對會失敗而停止，不會誤合併。**不可**為了讓核對通過而手動把 SHA 填回變數，那等於跳過核對。
2. **不能開互動編輯器**：4.5 的 `git commit` 會開編輯器。先依 5.2 格式把訊息寫進檔案，把該處的 `git commit` 換成 `git commit -F <訊息檔>`。訊息檔要放在 worktree 以外，放在 worktree 內會讓 `git status --porcelain` 核對失敗；改放在該 worktree 的 git 目錄（例如 `"$(git rev-parse --git-dir)/wf-commit-msg.txt"`），commit 完刪除。不要放 `$TMPDIR` 或 `/tmp`，重開機會被清空。
   - trailer 要放在訊息檔最後一段而且連續：`Refs`、`Phase`、`Reviewed-SHA`、`Review` 和 `Co-Authored-By` 等其他 trailer 之間不留空行。git 只把最後一段當 trailer，中間多一個空行，`Reviewed-SHA` 就讀不到；4.6、4.7 不會發現，到 4.8 清理才被擋下，那時 commit 已經合併，無法修正。
   - 寫好訊息檔後，在設定 `REVIEWED` 之後、4.5 步驟 2 之前，同一次指令呼叫裡先核對訊息檔；核對失敗就停止，不執行步驟 2，改正訊息檔後重新核對：
     ```bash
     test -n "$REVIEWED" \
       && T=$(git interpret-trailers --parse "<訊息檔>") \
       && test "$(printf '%s\n' "$T" | grep '^Phase:')" = 'Phase: <topic>-p<N>' \
       && test "$(printf '%s\n' "$T" | grep '^Reviewed-SHA:')" = "Reviewed-SHA: $REVIEWED" \
       && ! printf '%s\n' "$T" | grep -q '^Skip-Review:' \
       && ! printf '%s\n' "$T" | grep -q '^Skip-Reviewed-SHA:' \
       && test "$(printf '%s\n' "$T" | grep '^Refs:')" = 'Refs: <票號>' \
       || exit 1
     ```
     `--parse` 只輸出 git 認得的 trailer，所以 `Reviewed-SHA` 被空行隔開時這裡就會失敗；每個欄位都要剛好一行而且值相符，同一欄位多出矛盾的值也會擋下，且不得混用 `Skip-Review`／`Skip-Reviewed-SHA`。核對在 commit 之前，失敗不會改動任何 git 狀態。
     若該階段為 4.4 白名單免審（已寫 `skip-p<N>.md`），改設 `SKIP_REVIEWED` 並核對不含 `Reviewed-SHA`、恰有一行相符階段且理由非空之 `Skip-Review`，以及對應的 `Skip-Reviewed-SHA`：
     ```bash
     test -n "$SKIP_REVIEWED" \
       && T=$(git interpret-trailers --parse "<訊息檔>") \
       && test "$(printf '%s\n' "$T" | grep '^Phase:')" = 'Phase: <topic>-p<N>' \
       && ! printf '%s\n' "$T" | grep -q '^Reviewed-SHA:' \
       && test "$(printf '%s\n' "$T" | grep -c '^Skip-Review:')" -eq 1 \
       && printf '%s\n' "$T" | grep -q '^Skip-Review: <topic>-p<N> [^[:space:]]' \
       && test "$(printf '%s\n' "$T" | grep '^Skip-Reviewed-SHA:')" = "Skip-Reviewed-SHA: $SKIP_REVIEWED" \
       && test "$(printf '%s\n' "$T" | grep '^Refs:')" = 'Refs: <票號>' \
       || exit 1
     ```
3. **佔位符全部換成實際值**：`<topic>`、`<slug>`、`<repo>`、`<驗證指令>`、`<票號>` 等換完才執行，不可留下角括號。沒有票號時 `Refs` 寫規劃書 tag（例如 `<topic>-plan-v1`）。`<Reviewed-SHA>` 必須取自審查紀錄，**不可**用 `git rev-parse` 現取遠端頂端代替，亦不可將免審階段偽填為 `Reviewed-SHA`，否則 4.5 的核對就失去意義。
4. **核對失敗就停止**：任何 `test` 核對失敗或整段回傳非 0，停止並回報失敗的是哪一項、相關 SHA 是什麼。不改寫指令、不拿掉核對、不加 `--force`、不手動補建驗證紀錄；依草案該節列出的處理方式處理，草案沒寫到的情況問使用者。
5. **驗證紅旗與 `git stash -u`（草案 4.6）**：驗證須確認假綠三問（變異生效／測試總數吻合／到達目標狀態），防範假紅與 mock 承重支；若使用 `git stash` 清理工作目錄，必須用 `git stash -u` 不可省 `-u`，避免未追蹤檔殘留造成假通或阻塞 4.6 核對。
6. 認為草案指令的順序或旗標需要調整時，不要自行修改，記入試跑紀錄，由人決定是否修訂草案。

## 7. 交接與試跑紀錄

- 階段執行者結束前依模板 A 寫交接紀錄（填最新 SHA）；整合者在 session 結束前 commit 並推送紀錄分支，確保換環境後能接續。
- 流程已正式採用，仍持續觀察。遇到下列情況時，在紀錄分支的 `trial-log.md` 追加一筆（日期、角色、草案小節、發生什麼事、怎麼處理）；subagent 與審查者改為在回報或審查紀錄中寫出，由整合者轉記：
  - 草案指令照抄無法執行，或第 6 節的調整不夠用
  - 核對擋下（不論是否預期中）
  - 草案沒寫到、必須問使用者才能繼續的情況
  - 每個 worktree 的環境準備時間（草案 8.1）
  - 流程明顯不合實際使用情境的地方
