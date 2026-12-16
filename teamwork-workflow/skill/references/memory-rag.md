# Teamwork 記憶層與知識庫唯讀整合規範（Memory & RAG）

本文件定義專案知識庫（`WORKFLOW_RAG_DB`）與本機記憶層（`WORKFLOW_AC_ROOT`）之單點萃取快取（`constraints.md`）、按路徑過濾及唯讀查證規則（全程嚴格唯讀，不寫回任何記憶或索引）。

---

## 1. Phase 1 單點萃取至 `constraints.md`

為避免下游 Builder 與 Auditor 重複查詢全庫，Phase 1 由 Explorer／Planner 單次彙整生效裁示與本機記憶至 `<run-dir>/constraints.md`（可用 `scripts/scaffold-artifact.sh --type constraints --topic <slug> --output <run-dir>/constraints.md` 生成骨架）。

每條規則須包含 `(paths: ...)` 路徑標記與來源／雜湊標記：

```markdown
# Constraints Cache: <topic>

- [C-GLOBAL] (paths: `*`) <全域通用規範> [source: rag#g1]
- [C-MOD] (paths: `src/auth.sh`, `src/auth/*`) <特定模組或目錄約束> [ac:SRC_ID/REL_PATH]
```

- **路徑標記**：`(paths: ...)` 支援反引號、逗號、頓號或空白分隔多個路徑／glob；全域規則標記 `*`。
- **來源標記**：知識庫規則保留 `[source: ...]` 與雜湊；本機記憶規則統一標記 `[ac:SRC_ID/REL_PATH]`。

---

## 2. 按路徑過濾（`slice-milestone.sh` 與 `pre-audit.sh`）

1. **里程碑切片（給 Builder／Auditor）**：
   ```bash
   bash ./scripts/slice-milestone.sh \
     --milestones <run-dir>/milestones.md --milestone M<N> \
     --constraints <run-dir>/constraints.md --output <run-dir>/slice-m<N>.md
   ```
   依目標里程碑 `- **允許修改檔案**` 進行雙向匹配（約束路徑／glob 命中里程碑路徑，或里程碑路徑／glob 命中約束路徑）並保留 `*` 全域規則，輸出至 `## 命中約束摘要`（位於 `<<<切片結束>>>` 之前）。
2. **前置審查包（給 Auditor）**：
   ```bash
   bash ./scripts/pre-audit.sh \
     --workdir <target-repo-dir> --milestones <run-dir>/milestones.md \
     --milestone M<N> --round <R> --constraints <run-dir>/constraints.md \
     --verify-cmd "<cmd>" --output <run-dir>/review-pack.md
   ```
   依實際追蹤變更與未追蹤檔案清單過濾出命中約束與 `*` 全域規則，完整保留原行來源與雜湊標記，輸出至 `## 命中約束清單`（位於 `<<<審查包結束>>>` 之前）。
3. **缺檔安全失敗**：若指定 `--constraints <file>` 但檔案不存在，兩支腳本皆立刻回傳 `exit 1` 並停止，不建立或殘留 `--output`。

---

## 3. 唯讀介面、並存順序與雜湊驗證

兩層上下文可並存互補（調度器注入順序：`WORKFLOW_RAG_DB` 在前、`WORKFLOW_AC_ROOT` 在後），且所有角色皆須遵守唯讀邊界：

| 層級 | 啟用條件 | 唯讀工具／CLI | 審計／查證重點 |
|---|---|---|---|
| **專案知識庫（RAG）** | `WORKFLOW_RAG_DB` / `WORKFLOW_RAG_HARNESS_ROOT` | `tw_adapter.py <role>`、唯讀 MCP `rag_query` / `rag_verify` | 反查 diff 觸及之 `approved` 裁示，透過 `rag_verify` 核對無 `SOURCE_HASH_MISMATCH` |
| **本機記憶（AC）** | `WORKFLOW_AC_ROOT` + `WORKFLOW_AC_PYTHON`（選配 `WORKFLOW_AC_CONFIG_DIR` / `WORKFLOW_AC_LOCAL_CONFIG`） | `PYTHONPATH=<WORKFLOW_AC_ROOT>/src <WORKFLOW_AC_PYTHON> -B -m agent_context.cli workflow <role>`、唯讀 MCP `search_context` / `get_context` | 引用統一寫為 `[ac:SRC_ID/REL_PATH]` 並記載於 `context-map.md`；`sentinel` 子命令固定回傳 exit `64` |

- **嚴禁寫回護欄**：禁止任何角色呼叫 `rag_draft`、`stage_draft`、`--write`、`rebuild`、`reconcile`、`index`、`worker` 等狀態修改操作或參數。
- **MCP 隔離模式（冷啟動）**：未啟用 RAG／本機記憶時，調度器會對支援隔離旗標的外部 CLI 附加冷啟動設定／MCP 隔離參數（可能同時略過使用者自訂設定檔中除認證以外的其他非預設設定，詳見 `agents.d/*.sh`）；若需完整保留使用者外部 CLI 設定或額外 MCP Server，可設定環境變數 `WORKFLOW_DISABLE_MCP_ISOLATION=1` 停用自動隔離。
