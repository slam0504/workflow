# Teamwork 結構化交接檔格式（Artifacts Schema）

單次 Teamwork Run 的所有交接檔統一放在 `<run-dir>/`（由 `scripts/init-run.sh` 建立），確保跨 subagent、跨 AI Agent 宿主、跨工具（Claude CLI／各宿主）與 Self-Succession 皆可無損接手。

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
```

---

## 3. `milestones.md`（Claude Planner 產出）

`check-artifacts.sh milestones` 會驗證以下必備標題與 `### M<N>:` 存在：

```markdown
# Milestones: <topic>

## 規劃總覽
...

## 介面契約與共用規範
...

## 里程碑清單

### M1: <名稱>
- **目標**：...
- **前置依賴**：無 / M<K>
- **允許修改檔案**：`...`
- **禁止修改檔案**：`...`
- **建議 Builder Tier**：`fast` | `default` | `high`
- **自動化驗收指令**：`<cmd>`
- **對應驗收標準**：AC-1, AC-2

## 平行工作軌與風險控管
...
```

---

## 4. `progress.md`（Orchestrator 維護，供主動／被動巡檢）

`check-stale.sh` 會讀取 `Updated-At`（格式 `YYYY-MM-DD HH:MM:SS`）與 `Status` 判斷是否停滯：

```markdown
# Progress: <topic>

- **Updated-At**: YYYY-MM-DD HH:MM:SS
- **Current-Orchestrator-Gen**: 1
- **Subagent-Dispatches-In-Gen**: 0
- **Status**: planning | running | waiting-handover | auditing-final | done | blocked

## 里程碑狀態
| Milestone | 狀態 | 當前輪次 | Builder Tier | 審計報告 | 備註 |
|---|---|---|---|---|---|
| M1 | pending | 0 | fast | - | - |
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

## 6. `audit-m<N>-r<R>.md` / `audit-final.md`（Claude Auditor 產出）

`check-artifacts.sh audit` 會驗證檔案非空且**最後一行**必須是 `審計結論：通過` 或 `審計結論：需修正`：

```markdown
# Audit Report: <M<N> Round <R> | Final>

## 審查範圍與依據
- ...

## 驗收標準逐項核對
- AC-1: 通過 / 不通過（證據：...）

## 問題清單（阻塞項 / 建議項）
- [阻塞] ...（檔案與行號）

## 未驗證項目與原因
- ...

審計結論：通過
```
