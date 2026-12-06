# teamwork-workflow

跨 AI Agent 通用的多 Agent 自主協作工作流（借鏡 Google Antigravity `/teamwork` 架構），採**宿主中立（Agent-Agnostic）＋ 跨工具異質分工**：

- **規劃（Planning）**：固定交給 **Claude Code CLI**（`claude -p --permission-mode plan` 唯讀規劃）
- **審查（Auditing）**：固定交給 **Codex CLI**（`codex exec -s read-only -o` 唯讀審計）
- **總控、編排、探索、實作**：由**任意具 Shell 能力的宿主 AI Agent**（AGY、Claude Code、Codex、Cursor、OpenCode 等）依 [runtime-adapters.md](skill/references/runtime-adapters.md) 執行，並使用中立模型等級（`high` / `default` / `fast` / `lite`）對應到各宿主模型。

## 目錄結構

```text
teamwork-workflow/
├── README.md                          # 本說明檔
├── teamwork-spec.md                   # 跨 Agent 通用規格書（v0.2）
├── skill/
│   ├── SKILL.md                       # Skill 入口（宿主中立 SOP + Progressive Disclosure）
│   ├── references/
│   │   ├── runtime-adapters.md        # AGY / Claude Code / Codex / 一般 Agent 能力與模型映射表
│   │   ├── roles.md                   # 各角色 Prompt 模板
│   │   ├── artifacts.md               # 結構化交接檔格式定義
│   │   └── audit-checklist.md         # Codex 審計反偷懶檢查清單
│   └── scripts/
│       ├── init-run.sh                # 初始化單次 run 目錄與狀態檔
│       ├── invoke-claude-planner.sh   # 封裝 Claude 唯讀規劃呼叫（支援 --dry-run）
│       ├── invoke-codex-auditor.sh    # 封裝 Codex 唯讀審計呼叫與結論檢查（支援 --dry-run）
│       ├── check-artifacts.sh         # 驗證交接檔與審計報告結構完整性
│       └── check-stale.sh             # 檢查 progress.md 是否逾時停滯（支援主動／被動巡檢）
└── tests/
    └── selftest.sh                    # 自動化驗收腳本
```

## 安裝為 Skill（各 Agent 通用）

使用 symlink 安裝（修改本 repo 內檔案即生效）：

```bash
# Antigravity (AGY)
mkdir -p ~/.gemini/config/skills
ln -s /Users/eason/playground/workflow/teamwork-workflow/skill ~/.gemini/config/skills/teamwork-workflow

# Claude Code（/teamwork-workflow）
mkdir -p ~/.claude/skills
ln -s /Users/eason/playground/workflow/teamwork-workflow/skill ~/.claude/skills/teamwork-workflow

# Codex（$teamwork-workflow）
mkdir -p ~/.agents/skills
ln -s /Users/eason/playground/workflow/teamwork-workflow/skill ~/.agents/skills/teamwork-workflow

# 單一專案內（支援 .agents/skills/ 的任意工具）
mkdir -p <project>/.agents/skills
ln -s /Users/eason/playground/workflow/teamwork-workflow/skill <project>/.agents/skills/teamwork-workflow
```

## 自動化驗證

```bash
bash /Users/eason/playground/workflow/teamwork-workflow/tests/selftest.sh
```
