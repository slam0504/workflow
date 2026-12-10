# Teamwork 結構化交接檔格式（Artifacts Schema）

單次 Teamwork Run 的所有交接檔統一放在 `<run-dir>/`（由 `scripts/init-run.sh` 建立），確保跨 subagent、跨 AI Agent 宿主、跨角色（Planner / Auditor）與 Self-Succession 皆可無損接手。

---

## 1. `request.md`（Phase 1 需求規格）

```markdown
# Request: <topic>

## 目標
- ...

## 非目標（Out of Scope）
- ...

## 邊界條件與限制
- ...

## 可驗證驗收標準
- [ ] AC-1: ...（驗證方式：`<指令>`）
- [ ] AC-2: ...（驗證方式：`<指令>`）

## 執行環境與流程備註
- 目標路徑：`<target-repo-dir>`
- 是否套用 git-branch-workflow：是 / 否
```

---

## 2. `context-map.md`（Explorer 盤點結果）

```markdown
# Context Map

## 相關目錄與關鍵檔案
- `<path>`: <職責>

## 現有介面與契約
- ...

## 測試與驗證指令
- 單元測試：`<cmd>`
- 整合／驗收：`<cmd>`

## 潛在衝突點與風險
- ...

## 相關知識庫約束
- （可選，啟用 `WORKFLOW_RAG_DB` 時填寫；未啟用可省略）

## 本機記憶脈絡
- （可選，啟用 `WORKFLOW_AC_ROOT` 時記錄查詢摘要與 `[ac:SRC_ID/REL_PATH]` 來源；未啟用可省略）
```

---

## 3. `milestones.md`（Planner 產出）

`check-artifacts.sh milestones` 會驗證以下必備標題、`### M<N>:`（含半號 `### M<N>.5:`）與子任務／目標驗收完整性；若為規劃預審使用者例外放行，檔案頂部須明確標註 `Plan-Audit-Status: unreviewed (user-override)` 並附 `## 未解除風險`：

```markdown
# Milestones: <topic>
Plan-Audit-Status: reviewed

## 規劃總覽
...

## 介面契約與共用規範
...

## 里程碑清單

### M1: <名稱>
- **目標**：...
- **前置依賴**：無 / M<K>
- **子任務**：
  - [ ] 子任務 1：...
  - [ ] 子任務 2：...
- **允許修改檔案**：`...`
- **禁止修改檔案**：`...`
- **建議 Builder Tier**：`fast` | `default` | `high`
- **自動化驗收指令**：`<cmd>`
- **對應驗收標準**：AC-1, AC-2

## 平行工作軌與風險控管
...
```

> `Plan-Audit-Status` 僅允許填寫 `reviewed` 或 `unreviewed (user-override)`（嚴禁在同行附加註解）。
> 半號插隊（如 `### M2.5: <名稱>`）：插入半號里程碑前，**必須**補齊 `- **子任務**：` 條目與驗收指令，`check-artifacts.sh milestones` 會拒絕缺子任務清單的半號里程碑。

---

## 4. `progress.md`（Orchestrator 維護，供主動／被動巡檢）

`check-stale.sh` 會讀取 `Updated-At`（格式 `YYYY-MM-DD HH:MM:SS`）與 `Status` 判斷是否停滯：

```markdown
# Progress: <topic>

- **Updated-At**: YYYY-MM-DD HH:MM:SS
- **Current-Orchestrator-Gen**: 1
- **Subagent-Dispatches-In-Gen**: 0
- **Status**: planning | running | waiting-handover | auditing-final | done | blocked
- **Plan-Audit-Status**: reviewed | unreviewed (user-override)

## 里程碑狀態
| Milestone | 狀態 | 當前輪次 | Builder Tier | 審計報告 | 備註 |
|---|---|---|---|---|---|
| M1 | pending / running / passed / skipped-audit | 0 | fast | audit-m1-r1.md / audit-m1-skip.md | - |
```

---

## 5. `handover.md`（Self-Succession 交接檔）

`check-artifacts.sh handover` 會驗證以下必備標題存在：

```markdown
# Handover: Generation <G> -> <G+1>

## 已完成里程碑與證據
- M1: 通過（`audit-m1-r1.md`，關鍵 commit / 產物：...）

## 未完成里程碑
- M2: ...

## 當前工作樹與環境狀態
- Git 分支 / worktree：...
- 已知待清理暫存檔：...

## 已知地雷與決策紀錄
- ...

## 下一步精確指令
1. 啟動 M2 Builder（Tier: `fast`）...
```

---

## 6. `audit-m<N>-r<R>.md` / `audit-final.md`（Auditor 產出）

`check-artifacts.sh audit` 會驗證檔案非空、**最後一行**必須是 `審計結論：通過` 或 `審計結論：需修正`、所有 `[阻塞]` 條目（清單 `- [阻塞]`／`* [阻塞]`／`1. [阻塞]` 或標題 `#{1,6} .*\[阻塞\]`，fenced code block 內忽略）於所屬縮排續行或小節內文必附結構化證據（明確檔案路徑搭配行號／錨點，或 `證據：`／`命令：`／`實測：` 標記＋反引號指令＋反引號外數字退出碼），且嚴禁含 `Plan-Audit-Status: unreviewed`：

```markdown
# Audit Report: <M<N> Round <R> | Final>

## 審查範圍與依據
- ...

## 驗收標準逐項核對
- AC-1: 通過 / 不通過（證據：<檔案路徑>:<行號> 或實測命令輸出）

## 問題清單（阻塞項 / 建議項）
- [阻塞] ...（<檔案路徑>:<行號> 或 證據：`<cmd>` exit 1）

## 未驗證項目與原因
- ...

審計結論：通過
```

---

## 7. `review-pack.md`（純事實審查包，送審／預審前置摘要）

用於規劃預審或里程碑送審前彙整可核對事實，`check-artifacts.sh review-pack` 會驗證必備標題與**最後非空行嚴格為 `<<<審查包結束>>>`**（防截斷哨兵）：

```markdown
# Review Pack: <topic / M<N>>

## 審查範圍
- 目標範圍與對應規格：`<run-dir>/request.md`、`<run-dir>/milestones.md`
- 檔案清單與總行數：`<path>`（`<N>` 行，結尾哨兵：`...`）

## 純事實清單
- 變更檔案與關鍵符號：`...`
- 已執行指令與原始結果：`<cmd>` -> exit `<code >`（摘要或 log 路徑）
- 已知未驗證或待確認項：`...`

<<<審查包結束>>>
```

---

## 8. `audit-m<N>-skip.md`（白名單純文件／微改動免審留痕）

僅限白名單（純文件、註解、無邏輯設定檔、或已被機械檢查完全覆蓋之純格式微改動；排除任何程式碼／腳本／測試檔與引用他處行號／函式／指令語意之規範檔；**Final Success Audit 不可免除**）。`check-artifacts.sh skip` 會驗證必備標題並對 `## 變更檔案清單` 採嚴格單一路徑與白名單檢核（每條須為 `- ` 或 `* ` 清單項且僅含單一乾淨路徑，可選一組反引號與最多一組尾端說明括號；僅放行 `.md`/`.txt`/`.rst`/`.adoc`/`LICENSE` 與靜態圖檔，多路徑並列、非清單文字或非白名單類型一律拒絕）：

```markdown
# Audit Skip Record: M<N>

## 跳過理由
- 符合白名單項目：<純文件 / 註解 / 無邏輯設定檔 / 已有機械檢查覆蓋之純格式微改動>
- 說明：...

## 變更檔案清單
- `<docs/notes.md>`

## 自核證據
- 執行的機械檢查指令：`<cmd>` -> exit 0（關鍵輸出摘要）
```
