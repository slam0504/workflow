# teamwork-workflow

跨 AI Agent 通用的多 Agent 自主協作工作流，採**宿主中立（Agent-Agnostic）＋ 角色解耦**：

- **規劃（Planner）**：透過 [invoke-planner.sh](skill/scripts/invoke-planner.sh) 依本機 `roles.conf` 解析 `role.planner`，以全新唯讀程序或 `host-subtask` 獨立唯讀子任務執行規劃。
- **審查（Auditor）**：透過 [invoke-auditor.sh](skill/scripts/invoke-auditor.sh) 依本機 `roles.conf` 解析 `role.auditor`，以全新唯讀程序或 `host-subtask` 獨立唯讀子任務執行 Milestone Audit 與 Final Audit（支援 3-Agent、2-Agent 與 1-Agent 反自我審查隔離）。
- **總控、編排、探索、實作（Host）**：由任意具檔案讀寫與 Shell 能力的宿主 AI Agent 依 [runtime-adapters.md](skill/references/runtime-adapters.md) 與中立模型等級（`high` / `default` / `fast` / `lite`）執行；具體模型與參數映射統一收斂於 repo 根目錄 `agents.d/*.sh`。
- **前置平行探勘（Swarm Research，可選）**：透過 [invoke-swarm.sh](skill/scripts/invoke-swarm.sh) 依純文字或 JSON 任務清單受控並行派發嚴格唯讀探勘子任務（預設 `--tier fast`），產出各 `task-<id>.md` 並彙整為 `research-synthesis.md`（經 `check-artifacts.sh research-synthesis` 驗證），再以 `invoke-planner.sh --research` 交由獨立 Planner 裁定。
- **主動提醒與領域盲點檢查（Proactive Domain Review）**：詳見 [proactive-review.md](skill/references/proactive-review.md)——依任務級別與類型分級觸發（簡單免問），涵蓋 Sentinel 3–5 條隱性前提反問與快速決策、Planner `Need-Clarification`（exit 6、1 輪上限）與讀檔節制、以及 Auditor `[領域提醒]`／`[阻塞]` 分級攔截。

## 目錄結構

```text
teamwork-workflow/
├── README.md                          # 本說明檔
├── teamwork-spec.md                   # 跨 Agent 通用規格書（含 1-Agent 隔離規範）
├── skill/
│   ├── SKILL.md                       # Skill 入口（宿主中立 SOP + Progressive Disclosure）
│   ├── references/
│   │   ├── runtime-adapters.md        # 跨宿主轉接說明（指向 agents.d/*.sh 與 roles.conf）
│   │   ├── roles.md                   # 各角色 Prompt 模板
│   │   ├── artifacts.md               # 結構化交接檔格式定義
│   │   ├── audit-checklist.md         # 審計反偷懶檢查清單
│   │   └── proactive-review.md        # 主動提醒與領域盲點檢查權威契約
│   └── scripts/
│       ├── init-run.sh                # 初始化單次 run 目錄與狀態檔
│       ├── invoke-swarm.sh            # 前置唯讀平行探勘調度與 research-synthesis 彙整
│       ├── invoke-planner.sh          # 中立 Planner 唯讀規劃入口（依 roles.conf 調度）
│       ├── invoke-auditor.sh          # 中立 Auditor 唯讀審計入口（依 roles.conf 調度）
│       ├── check-artifacts.sh         # 驗證交接檔與審計報告結構完整性
│       └── check-stale.sh             # 檢查 progress.md 是否逾時停滯（支援主動／被動巡檢）
└── tests/
    ├── selftest.sh                    # 核心契約與向後相容 wrapper 驗收腳本
    ├── test-entries.sh                # 中立調度入口（invoke-planner / invoke-auditor）測試
    └── test-swarm.sh                  # 前置平行探勘（invoke-swarm / --research）測試
```

> **向後相容 wrapper**：`skill/scripts/` 仍保留固定 Agent 專用舊入口作為向後相容 wrapper（直接固定 `--agent` 轉呼叫 `invoke-planner.sh` / `invoke-auditor.sh`，不依賴 `roles.conf`）；新任務請一律使用 `invoke-planner.sh` 與 `invoke-auditor.sh`。

## 安裝與角色設定

請從 repo 根目錄執行統一安裝器 `install.sh`（依序：**選擇使用的 Agent → 分配角色 → 選擇要安裝的 Skill**，自動寫入 `roles.conf` 並建立對應 symlink）：

```bash
# 互動式安裝（推薦）
bash install.sh

# 檢視目前設定與 symlink 狀態
bash install.sh --status

# 預覽卸載 / 實際卸載（僅移除指向本 repo 的 symlink）
bash uninstall.sh
bash uninstall.sh --yes
```

- 支援 3-Agent、2-Agent 與 1-Agent 任一組合；詳細非互動旗標、環境變數覆寫與衝突備份（`--backup`）請執行 `bash install.sh --help` 或參閱 repo 根目錄 `README.md`。
- 若目標 Agent 的 `readonly_cli` 為 `unverified`，`invoke-planner.sh` / `invoke-auditor.sh` / `invoke-swarm.sh` 會回傳 exit 5 並保留提示檔路徑；Host 須開啟獨立唯讀子任務完成輸出後，再執行 `bash skill/scripts/check-artifacts.sh milestones|audit <output>`（或 `invoke-swarm.sh --synthesize-only` 產出並驗證 `research-synthesis.md`）。

## 自動化驗證

```bash
bash tests/scan-quiet.sh bash teamwork-workflow/tests/selftest.sh
bash tests/scan-quiet.sh bash teamwork-workflow/tests/test-entries.sh
bash tests/scan-quiet.sh bash teamwork-workflow/tests/test-swarm.sh
bash workflow-qa/check-agent-neutrality.sh --ci --only teamwork-workflow
```
