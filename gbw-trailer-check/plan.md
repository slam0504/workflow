# 規劃書：gbw-trailer-check（workflow repo）

- 日期：2026-12-03
- 目的：ai-harness 兩次（2026-12-02 bdd-sync-milestone、2026-12-03 m10-bdd-v16）在 4.5 squash commit 的 `Reviewed-SHA` 那段 trailer 和 `Co-Authored-By` 之間多了一個空行。git 只把最後一段當 trailer，`Reviewed-SHA` 讀不到，到 4.8 清理才被擋下，這時 commit 已進 `main`、無法修正。修正 skill 第 6 節第 2 點，讓問題在 commit 前就被擋下。
- 使用者核定（2026-12-03，原話）：「SKILL 修正：這個 session 走完整流程改。 範圍限 §6.2：Co-Authored-By 與其他 trailer 之間不留空行；commit 前用 git interpret-trailers --parse 核對必要欄位及值，失敗就停止。用有、無空行的訊息驗證，避免修正後仍漏讀。」
- 規劃書存放：沿用 gbw-adopt 前例，放在 `workflow-records`，不進 `main`；`gbw-trailer-check-plan-v1` 標在紀錄分支的這個 commit。
- 共用契約：無；`gbw-trailer-check-base-v1` 打在 `feat/gbw-trailer-check` 起點（等於 `main` 的 `2ad1a2b`）。
- 不改：草案 `git-branch-workflow-draft.md`（草案 5.2 是否補同一條規則由使用者另行決定）、歷史版本、模擬腳本、README、trial-templates、skill 其他小節。

## 階段

| 欄位 | p1（slug：`skill`） |
|---|---|
| 範圍 | `git-branch-workflow/skill/SKILL.md` 第 6 節第 2 點 |
| 前置階段 | 無 |
| 共用檔案負責者 | p1 |
| 允許開始條件 | `gbw-trailer-check-base-v1` 已建立並推送 |
| 完成條件 | 見下方 |

### p1 要做的事

在 `SKILL.md` 第 6 節第 2 點（「不能開互動編輯器」）現有段落之後，加兩個子項（縮排三格，對齊第 1 點的子項寫法），文字如下；可以微調用字，但核對區塊的指令與語意不可改：

```markdown
   - trailer 要放在訊息檔最後一段而且連續：`Refs`、`Phase`、`Reviewed-SHA`、`Review` 和 `Co-Authored-By` 等其他 trailer 之間不留空行。git 只把最後一段當 trailer，中間多一個空行，`Reviewed-SHA` 就讀不到；4.6、4.7 不會發現，到 4.8 清理才被擋下，那時 commit 已經合併，無法修正。
   - 寫好訊息檔後，在設定 `REVIEWED` 之後、4.5 步驟 2 之前，同一次指令呼叫裡先核對訊息檔；核對失敗就停止，不執行步驟 2，改正訊息檔後重新核對：
     ```bash
     T=$(git interpret-trailers --parse "<訊息檔>") \
       && printf '%s\n' "$T" | grep -Fqx 'Phase: <topic>-p<N>' \
       && printf '%s\n' "$T" | grep -Fqx "Reviewed-SHA: $REVIEWED" \
       && printf '%s\n' "$T" | grep -Fqx 'Refs: <票號>' \
       || exit 1
     ```
     `--parse` 只輸出 git 認得的 trailer，所以 `Reviewed-SHA` 被空行隔開時這裡就會失敗。核對在 commit 之前，失敗不會改動任何 git 狀態。
```

### 完成條件
- `git diff gbw-trailer-check-base-v1..HEAD --stat` 只包含 `git-branch-workflow/skill/SKILL.md`，且只動第 6 節第 2 點。
- 驗證指令全部通過。
- commit 符合草案 5.1，已推送；交接紀錄已寫在 `/Users/eason/playground/workflow-records/gbw-trailer-check/handoff-p1.md`（模板 A：`/Users/eason/playground/workflow/git-branch-workflow/trial-templates.md`）。

## 驗證指令

1. `bash git-branch-workflow/sim-v0.6.sh`：預期最後一行為 68 過 0 敗（草案指令沒改，作為 repo 既有檢查）。
2. `bash /Users/eason/playground/workflow-records/gbw-trailer-check/trailer-check-test.sh <SKILL.md 路徑>`：從 SKILL.md **抽出**新加的核對區塊（不是另抄一份），代入佔位符後對下列訊息檔執行，預期全部符合，腳本最後輸出 `結果：N 過 0 敗` 並 exit 0：
   - 正確訊息（trailer 連續，含 `Co-Authored-By`）→ 通過
   - `Review` 與 `Co-Authored-By` 之間多一個空行 → 擋下
   - ai-harness `f7c4e11` 的實際訊息原文（已存成 fixture）→ 擋下
   - `Reviewed-SHA` 值與 `REVIEWED` 不同 → 擋下
   - 缺 `Phase` → 擋下
   - `Phase` 是 `p10`（前綴相同）→ 擋下
   - 沒有 `Co-Authored-By`、trailer 連續 → 通過
   - 同一份 `f7c4e11` 訊息只拿掉空行 → 通過（確認上一項是因空行而擋下）
   - 訊息檔不存在 → 擋下

   腳本已在套用本規劃文字的 SKILL.md 副本上試跑：9 過 0 敗；在目前 `main` 的 SKILL.md 上跑會因找不到核對區塊而 exit 1。

## 未驗證項目（預期）
- 新 session 的整合者是否確實照這兩個子項執行：要等下一次真實 topic 的 4.5 才看得到。
