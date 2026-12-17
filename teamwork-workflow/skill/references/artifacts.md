# Teamwork 結構化交接檔格式（Artifacts Schema）

單次 Teamwork Run 的所有交接檔統一放在 `<run-dir>/`（由 `scripts/init-run.sh` 建立），確保跨 subagent、跨 AI Agent 宿主、跨角色（Planner / Auditor）與 Self-Succession 皆可無損接手。其中 `handover`、`review-pack`、`skip` 與 `constraints` 骨架可直接由 `scripts/scaffold-artifact.sh` 生成（免讀完整範本即可輸出合規結構）；知識庫與本機記憶快取規範詳見 [memory-rag.md](./memory-rag.md)。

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
- 任務類型：<純程式實作|評估|架構|採購|…>
- 任務級別：<簡單|中等|複雜>

## 領域隱性前提與盲點確認
- [納入] <前提>：<決策內容>
- [非目標] <前提>：<排除說明>
- [略過] <前提>：<略過說明>
- <前提>：豁免：<簡明理由>
```

> **向後相容**：未宣告或 `TODO` 之 `任務類型`／`任務級別`、或 `簡單` 且無盲點區段之 4 標題 `request.md` 仍通過 `check-artifacts.sh request`；觸發條件與決策標記驗證見 [proactive-review.md](./proactive-review.md)。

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

可用 `scripts/scaffold-artifact.sh --type handover --gen <G> --output <run-dir>/handover.md` 生成骨架；`check-artifacts.sh handover` 驗證以下 5 個標題：
- `## 已完成里程碑與證據`、`## 未完成里程碑`、`## 當前工作樹與環境狀態`、`## 已知地雷與決策紀錄`、`## 下一步精確指令`（頂部標題 `# Handover: Generation <G> -> <G+1>`）。

---

## 6. `audit-m<N>-r<R>.md` / `audit-plan.md` / `audit-final.md`（Auditor 產出）

`check-artifacts.sh audit` 要求依序填寫下列四節。通過時，驗收核對須附檔案行號或實測指令及結束碼，且不得留下阻塞問題。**最後非空行**必須是 `審計結論：通過` 或 `審計結論：需修正`、所有 `[阻塞]` 條目（清單 `- [阻塞]`／`* [阻塞]`／`1. [阻塞]` 或標題 `#{1,6} .*\[阻塞\]`，fenced code block 內忽略）於所屬縮排續行或小節內文必附結構化證據（明確檔案路徑搭配行號／錨點，或 `證據：`／`命令：`／`實測：` 標記＋反引號指令＋反引號外數字退出碼），且嚴禁含 `Plan-Audit-Status: unreviewed`：

```markdown
# Audit Report: <M<N> Round <R> | Final>

## 審查範圍與依據
- M1，依需求 AC-1 核對

## 驗收標準逐項核對
- AC-1: 通過（實測：`bash tests/run.sh` exit 0）

## 問題清單（阻塞項 / 建議項）
- 無

## 未驗證項目與原因
- 無

審計結論：通過
```

若有 `[阻塞]`（例如測試失敗，實測：`bash tests/run.sh` exit 1），逐項核對須如實記錄失敗，結論填 `審計結論：需修正`。

---

## 7. `review-pack.md`（純事實審查包，送審／預審前置摘要）

里程碑送審由 `scripts/pre-audit.sh` 自動產出（加 `--constraints` 可附帶 `## 命中約束清單`）；規劃預審可用 `scripts/scaffold-artifact.sh --type review-pack --output <run-dir>/review-pack.md` 生成骨架後送 `invoke-auditor.sh --mode plan`（沙盒 `--isolation` 與 `.rejected` 留存見 [runtime-adapters.md](./runtime-adapters.md)）。`check-artifacts.sh review-pack` 驗證 `## 審查範圍`、`## 純事實清單` 與最後非空行嚴格為 `<<<審查包結束>>>`。

---

## 8. `audit-m<N>-skip.md`（白名單純文件／微改動免審留痕）

僅限白名單（純文件、註解、無邏輯設定檔、或已被機械檢查完全覆蓋之純格式微改動；排除程式碼／腳本／測試檔與引用他處行號／函式／指令語意之規範檔；**Final Success Audit 不可免除**）。可用 `scripts/scaffold-artifact.sh --type skip --milestone M<N> --output <run-dir>/audit-m<N>-skip.md` 生成骨架；`check-artifacts.sh skip` 驗證 `## 跳過理由`、`## 變更檔案清單`（每行單一白名單路徑如 `- \`docs/notes.md\``）與 `## 自核證據`。

---

## 9. `constraints.md`（單點約束快取）

可用 `scripts/scaffold-artifact.sh --type constraints --topic <slug> --output <run-dir>/constraints.md` 生成骨架，格式與 `--constraints` 按路徑過濾規則見 [memory-rag.md](./memory-rag.md)。

---

## 10. `research-synthesis.md`（前置平行探勘彙整報告）

由 `scripts/invoke-swarm.sh` 依純文字（`<id> | <goal> | <scope>`、`<goal> | <scope>` 或 `<goal>`，`#` 為註解）或 JSON（陣列或 `{"tasks":[...]}`）任務清單受控並行派發唯讀探勘，寫入各 `task-<id>.md` 後彙整產出（`exit 5` 降級補齊子報告後可用 `--synthesize-only` 彙整）。執行 `check-artifacts.sh research-synthesis` 驗證以下 4 個非空章節，並以 `invoke-planner.sh --research <run-dir>/research-synthesis.md` 交由獨立 Planner 裁定：

```markdown
# Research Synthesis

## 調研範圍與子任務清單
- `<id>`：<goal>（範圍：`<scope>`，子報告：`task-<id>.md`）

## 客觀事實與程式碼證據
- ...

## 技術方案比較與取捨
- ...

## 未決風險與待 Planner 裁定事項
- ...
```
