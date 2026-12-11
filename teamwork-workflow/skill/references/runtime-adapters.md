# Runtime Adapters（跨 AI Agent 轉接與角色配置說明）

本文件說明 Teamwork 如何透過 repo 根目錄的 Agent 註冊表 `agents.d/*.sh`、本機設定檔 `roles.conf` 與通用調度器 `lib/wf-dispatch.sh`，將中立角色與相對模型等級（`high` / `default` / `fast` / `lite`）轉接至實際執行的 AI Agent（本檔屬白名單 adapter 參考文件）。

---

## 1. 設定與單一事實來源（`roles.conf` + `agents.d/*.sh`）

- **本機設定檔**：`${WORKFLOW_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/workflow/roles.conf}`，由 repo 根目錄 `install.sh` 互動或旗標產生與維護（包含 `agents`、`role.host`、`role.planner`、`role.auditor`、`role.reviewer`、`skills`）。
- **Agent 註冊表**：具體 Agent 的 skills 路徑、CLI 執行檔、唯讀參數組與模型等級對映，**統一收斂在 repo 根目錄 `agents.d/<id>.sh`**（例如 `agents.d/agy.sh`、`agents.d/claude.sh`、`agents.d/codex.sh`），由 `lib/workflow-common.sh` 依 `agent_<id>_*` 函式介面載入：
  - `agent_<id>_label` / `agent_<id>_skills_subdir` / `agent_<id>_cli_bin`
  - `agent_<id>_readonly_cli`（`yes`｜`unverified`）與 `agent_<id>_readonly_argv`
  - `agent_<id>_tier_model <tier>`、`agent_<id>_model_flag`、`agent_<id>_output_mode`

---

## 2. 相對模型等級（Reasoning Tier）對映原則

規格書、規劃書與交接檔一律只寫 `high` / `default` / `fast` / `lite`，不硬寫具體模型名：

- **`default`**：沿用目前 session 預設模型（調度器不額外傳遞模型旗標）。
- **`high` / `fast` / `lite`**：透過 `wf-dispatch.sh --tier <tier>` 轉交 `agents.d/<id>.sh` 的 `agent_<id>_tier_model` 解析（目前 `agy.sh` 對映 `pro` / `flash` / `flash_lite`，`claude.sh` 對映 `opus` / `sonnet` / `haiku`，`codex.sh` 交由預設設定或明確 `--model` 覆寫；完整與最新映射請直接以 `agents.d/*.sh` 為準）。
- **`--model <m>`**：明確指定模型時優先於 `--tier`。

---

## 3. 3 / 2 / 1 Agent 角色分配與隔離策略

`install.sh` 依使用者選用的 Agent 自動套用預設分工（也可用 `--host` / `--planner` / `--auditor` / `--reviewer` 覆寫）：

| 配置模式 | 已選 Agent | `host` | `planner` | `auditor`（預設兼 `reviewer`） |
|---|---|---|---|---|
| **3-Agent** | `agy,claude,codex` | `agy` | `claude` | `codex` |
| **2-Agent** | `claude,codex` | `claude` | `claude`（fresh） | `codex` |
| **2-Agent** | `agy,codex` | `agy` | `agy`（fresh） | `codex` |
| **2-Agent** | `agy,claude` | `agy` | `agy`（fresh） | `claude` |
| **1-Agent** | 僅單一 Agent（任選其一） | 該 Agent | 該 Agent（fresh） | 該 Agent（fresh 獨立唯讀） |

### 兩種隔離模式（`lib/wf-dispatch.sh`）

1. **`external-cli`（`readonly_cli=yes`，如 `claude`、`codex`）**：
   - `scripts/invoke-planner.sh` 與 `scripts/invoke-auditor.sh` 透過 `wf-dispatch.sh` 組出嚴格唯讀參數組，以**全新無頭程序**執行。
   - 護欄強制禁止 `--resume`、`--continue`、`-c`、`--session` 等續接旗標與可寫／越權旗標（違反回傳 exit 4）；即使 `auditor` 與 `host` 為同一 Agent（1-Agent 或 2-Agent），仍為獨立程序隔離。
2. **`host-subtask`（`readonly_cli=unverified`，如 `agy`）**：
   - 當該角色對應的 Agent 尚無已驗證的無頭唯讀 CLI 時，`wf-dispatch.sh` 拒絕降級放行非唯讀命令，而是輸出保留的 prompt 檔路徑與目標輸出路徑並回傳 **exit 5**。
   - Host 必須依輸出指引開啟**全新獨立唯讀子任務**（不沿用原對話歷史），產出結果後手動補跑 `scripts/check-artifacts.sh milestones|audit <output>` 完成驗證。

> 舊有固定入口腳本已收斂為固定 `--agent` 的向後相容 wrapper（不依賴 `roles.conf`），新流程請一律使用 `invoke-planner.sh` 與 `invoke-auditor.sh`。

---

## 4. 宿主內部抽象能力對照與降級策略

| 抽象能力 | 有原生 subagent / 排程之宿主 | 純對話／單一 session 宿主降級策略 |
|---|---|---|
| **向使用者提問確認** | 宿主問答工具或純文字提問 | 純文字提問 |
| **派發子任務（Explorer / Orchestrator / Builder）** | 派發隔離 subagent（依中立 tier 對應宿主參數） | 由主 session 依里程碑**循序執行** |
| **平行寫檔隔離** | 原生 branch/worktree 隔離或標準 `git worktree` | 依里程碑循序執行（無 git repo 則嚴格切分不重疊路徑） |
| **巡檢與防卡死機制** | **事件驅動為主＋單次條件逾時防呆**（收到子代理回覆即取消計時器；僅於逾時且 `check-stale.sh <run-dir>/progress.md --alert-only` 回傳 exit `1`（`STALE`）時喚醒 Sentinel）；僅具傳統週期排程者退回低頻週期巡檢（搭配 `--alert-only`） | **被動巡檢**：於里程碑交接點執行 `check-stale.sh` |
| **Self-Succession（自我接班）** | Sentinel 終止舊 Orchestrator 並派全新實例讀 `handover.md` | 寫完 `handover.md` 後提示使用者開新對話或 `/compact` 續跑 |
