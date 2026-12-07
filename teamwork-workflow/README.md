# teamwork-workflow

跨 AI Agent 通用的多 Agent 自主協作工作流（借鏡 Google Antigravity `/teamwork` 架構），採**宿主中立（Agent-Agnostic）＋ 跨工具異質分工**：

- **規劃（Planning）**：固定交給 **Claude CLI**（`claude -p --permission-mode plan` 唯讀規劃，模型預設 `opus`）
- **審查（Auditing）**：同樣固定交給 **Claude CLI**，但另開獨立唯讀 session（`claude -p --permission-mode plan --setting-sources ""`，模型預設 `opus`），不在實作對話中自審
- **總控、編排、探索、實作**：由**任意具 Shell 能力的宿主 AI Agent**（AGY、Claude Code、Cursor、OpenCode 等）依 [runtime-adapters.md](skill/references/runtime-adapters.md) 執行，並使用中立模型等級（`high` / `default` / `fast` / `lite`）對應到各宿主模型。

## 目錄結構

```text
teamwork-workflow/
├── README.md                          # 本說明檔
├── teamwork-spec.md                   # 跨 Agent 通用規格書（v0.3）
├── skill/
│   ├── SKILL.md                       # Skill 入口（宿主中立 SOP + Progressive Disclosure）
│   ├── references/
│   │   ├── runtime-adapters.md        # AGY / Claude Code / 一般 Agent 能力與模型映射表
│   │   ├── roles.md                   # 各角色 Prompt 模板
│   │   ├── artifacts.md               # 結構化交接檔格式定義
│   │   └── audit-checklist.md         # Claude Auditor 審計反偷懶檢查清單
│   └── scripts/
│       ├── init-run.sh                # 初始化單次 run 目錄與狀態檔
│       ├── invoke-claude-planner.sh   # 封裝 Claude 唯讀規劃呼叫（支援 --dry-run）
│       ├── invoke-claude-auditor.sh   # 封裝 Claude 唯讀審計呼叫與結論檢查（支援 --dry-run）
│       ├── check-artifacts.sh         # 驗證交接檔與審計報告結構完整性
│       └── check-stale.sh             # 檢查 progress.md 是否逾時停滯（支援主動／被動巡檢）
└── tests/
    └── selftest.sh                    # 自動化驗收腳本
```

## 安裝為 Skill（各 Agent 通用）

使用 symlink 安裝（修改本 repo 內檔案即生效）。以下指令都在 repo 根目錄執行：

```bash
# Antigravity (AGY)
mkdir -p ~/.gemini/config/skills
ln -s "$PWD/teamwork-workflow/skill" ~/.gemini/config/skills/teamwork-workflow

# Claude Code（/teamwork-workflow）
mkdir -p ~/.claude/skills
ln -s "$PWD/teamwork-workflow/skill" ~/.claude/skills/teamwork-workflow

# 其他讀取 ~/.agents/skills 的 Agent（$teamwork-workflow）
mkdir -p ~/.agents/skills
ln -s "$PWD/teamwork-workflow/skill" ~/.agents/skills/teamwork-workflow

# 單一專案內（支援 .agents/skills/ 的任意工具）
mkdir -p <project>/.agents/skills
ln -s "$PWD/teamwork-workflow/skill" <project>/.agents/skills/teamwork-workflow
```

## 自動化驗證

```bash
bash teamwork-workflow/tests/selftest.sh
```
