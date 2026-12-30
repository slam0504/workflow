# Runtime Adapters（跨 AI Agent 轉接與角色配置說明）

本文件說明如何透過 repo 根目錄 `agents.d/*.sh`、`roles.conf` 與 `lib/wf-dispatch.sh`，將中立角色與相對等級（`high` / `default` / `fast` / `lite`）轉接至各 AI Agent（白名單 adapter 參考文件）。

---

## 1. 設定與單一事實來源（`roles.conf` + `agents.d/*.sh`）

- **本機／專案設定檔**：優先序 `--config` > `WORKFLOW_CONFIG` > 自動探測（`<workdir>/.workflow/roles.conf` → `<repo_root>/roles.conf`，僅 `--home`／`WORKFLOW_HOME` 未設時啟用）> `${XDG_CONFIG_HOME:-${WORKFLOW_HOME:-$HOME}/.config}/workflow/roles.conf`，由 `install.sh` 維護。
- **專案自包含安裝與卸載**：`install.sh --project-dir <dir> [--copy] [--isolation <mode>]` 於 `<dir>/.workflow/` 建 `roles.conf`（`--copy` 複製 `lib/`、`agents.d/`、`locales/` 與 skills，預設 `isolation=host-subtask`、`inline_budget=32768`）並於 `<dir>/<agent_skills_subdir>` 建相對連結（例：`/bin/bash install.sh --non-interactive --project-dir <proj> --copy --agents claude`）。卸載用 `uninstall.sh --project-dir <dir> [--yes] [--purge-config]`，絕不遞迴刪目錄。
- **Agent 註冊表**：具體 Agent 的 skills 路徑、CLI 執行檔、唯讀參數組與模型等級對映，**統一收斂在 repo 根目錄 `agents.d/<id>.sh`**（例如 `agents.d/agy.sh`、`agents.d/claude.sh`、`agents.d/codex.sh`），由 `lib/workflow-common.sh` 依 `agent_<id>_*` 函式介面載入：
  - `agent_<id>_label` / `agent_<id>_skills_subdir` / `agent_<id>_cli_bin`
  - `agent_<id>_readonly_cli`（`yes`｜`unverified`）與 `agent_<id>_readonly_argv`
  - `agent_<id>_tier_model <tier>`、`agent_<id>_model_flag`、`agent_<id>_output_mode`

---

## 2. 相對模型等級（Reasoning Tier）對映原則

規格書、規劃書與交接檔一律只寫 `high` / `default` / `fast` / `lite`，不硬寫具體模型名：

- **`default`**：沿用目前 session 預設模型（調度器不額外傳遞模型旗標）。
- **`high` / `fast` / `lite`**：透過 `wf-dispatch.sh --tier <tier>` 轉交 `agents.d/<id>.sh` 的 `agent_<id>_tier_model` 解析（`agy.sh` 對映 `pro` / `flash` / `flash_lite`，`claude.sh` 對映 `opus` / `sonnet` / `haiku`，`codex.sh` 交由預設設定或 `--model` 覆寫；最新映射以 `agents.d/*.sh` 為準）。非 `default` 等級派發原生 subagent 時**必顯式傳入對應模型參數，不得留空或沿用預設 `inherit`**（AGY 對應 `Model: "flash"`／`"flash_lite"`／`"pro"`）。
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

### 隔離模式與 `--isolation` 切換（`lib/wf-dispatch.sh`）

解析優先序為 **`--isolation` > `WORKFLOW_ISOLATION` > `roles.conf` 的 `isolation=`**（預設依 `agent_<id>_readonly_cli`）。支援 `auto`｜`external-cli`｜`host-subtask`：

1. **`external-cli`（`readonly_cli=yes`，如 `claude`、`codex`）**：
   - `scripts/invoke-planner.sh`、`invoke-auditor.sh`、`invoke-swarm.sh` 與 `invoke-reviewer.sh` 透過 `wf-dispatch.sh` 組出嚴格唯讀參數組，以**全新無頭程序**執行；無可用 CLI 維持 exit 3。
   - 護欄強制禁止 `--resume`、`--continue`、`-c`、`--session` 等續接旗標與可寫／越權旗標（違反回傳 exit 4）；即使 `auditor` 與 `host` 為同一 Agent，仍為獨立程序隔離。
2. **`auto`（沙盒自適應）**：
   - `PATH` 具備該 Agent 唯讀 CLI 且 `readonly_cli=yes` 時走 `external-cli`；沙盒缺外部 CLI 時自動降級為 `host-subtask`（exit 5）；CLI 存在但網路受限時請明確指定 `host-subtask`。
3. **`host-subtask`（`readonly_cli=unverified` 如 `agy`，或顯式指定）**：
   - 不得降級放行非唯讀命令，而是輸出保留的 prompt 檔路徑與候選輸出路徑並回傳 **exit 5**。
   - Host 必須依輸出指引開啟**全新獨立唯讀子任務**（維持嚴格**唯讀**，**禁止於同一對話（session）自我審查**）寫入保留的 `.pending.*`，再執行印出的 `--finalize-candidate` 完成正規化／`check-artifacts.sh` 驗證與發布（失敗留 `.rejected`）。

> 舊有固定腳本已收斂為向後相容 wrapper，新流程一律使用 `invoke-planner.sh` 與 `invoke-auditor.sh`。

### 純規劃審計、跨專案 `--workdir` 與敏感掃描護欄

- **純規劃／架構評估審計**：`invoke-auditor.sh --mode plan`（必填 `--review-pack`，禁混 `--confirm-round`），不檢查未開始的程式碼實作。
- **跨專案 `--workdir` 與內嵌預算**：多專案／兄弟 repo 盤點或審計可將 `--workdir` 指向**共同上層**目錄；內嵌上限依 `--inline-budget` > `WORKFLOW_INLINE_BUDGET` > `roles.conf` `inline_budget=` 解析（預設 Auditor `8192`、Planner `16384`）。
- **敏感掃描去識別化**：觸及**敏感**／**機密**／**憑證**設定時，僅以**去識別化**記錄檔案行號與**鍵名**，**不得輸出憑證原值或明文**。

---

## 4. 宿主內部抽象能力對照與降級策略

| 抽象能力 | 有原生 subagent / 排程之宿主 | 純對話／單一 session 宿主降級策略 |
|---|---|---|
| **向使用者提問確認** | 宿主問答工具或純文字提問 | 純文字提問 |
| **派發子任務（Explorer / Orchestrator / Builder）** | 派發隔離 subagent；非 `default` 等級必顯式傳入對應模型參數，不得留預設 `inherit`（AGY 用 `Model: "flash"`／`"flash_lite"`／`"pro"`） | 由主 session 依里程碑**循序執行** |
| **平行寫檔隔離** | 原生 branch/worktree 隔離或標準 `git worktree` | 依里程碑循序執行（無 git repo 則嚴格切分不重疊路徑） |
| **巡檢與防卡死機制** | **事件驅動為主＋單次條件逾時防呆**（收到子代理回覆即取消計時器；僅於逾時且 `check-stale.sh <run-dir>/progress.md --alert-only` 回傳 exit `1`（`STALE`）時喚醒 Sentinel）；僅具傳統週期排程者退回低頻週期巡檢（搭配 `--alert-only`） | **被動巡檢**：於里程碑交接點執行 `check-stale.sh` |
| **Self-Succession（自我接班）** | Sentinel 終止舊 Orchestrator 並派全新實例讀 `handover.md` | 寫完 `handover.md` 後提示使用者開新對話或 `/compact` 續跑 |
