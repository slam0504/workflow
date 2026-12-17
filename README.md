# workflow

提供給開發者的 AI 協作工作流程規範與 Agent 無關安裝調度工具集。

狀態：維護中

## 功能

- [x] 執行 Git 分支與 worktree 平行開發工作流（`git-branch-workflow` v0.9.2，含獨立唯讀審查與 `workflow-records` 紀錄分支）
- [x] 編排跨 Agent 自主協作開發流程（`teamwork-workflow` v0.2，含前置唯讀平行探勘 `invoke-swarm.sh`、中立角色與相對模型等級）
- [x] 建立 BDD 規格指紋核准與自動化驗收追溯鏈（`bdd-acceptance` v5，含 `ac_trace.py` 與 `junit_runner.py`）
- [x] 透過互動與非互動安裝器建立 symlink 並管理本機 `roles.conf`（`install.sh`、`uninstall.sh`）
- [x] 強制唯讀與 1-Agent 防自我審查隔離執行（`lib/wf-dispatch.sh`，禁止續接或可寫旗標）
- [x] 依系統語言自動切換 CLI 說明與互動導引（內建 `zh-TW` 與 `en`，可由 `locales/` 擴充）
- [x] 執行跨工作流品質門禁（核心規範檔大小上限 `doc-size-gate.sh`、Agent 中立性檢查 `check-agent-neutrality.sh`）

### 已知限制與尚未驗證項目

- GitLab／GitHub 平台實際合併行為、API／CLI 呼叫與公司 GitLab 版本設定尚未實機驗證。
- 人工解衝突流程、真實專案試跑與換環境接手演練尚未完成實戰驗證。
- `bdd-acceptance` 工具尚未於 Windows 實機執行（CRLF 僅於測試中以位元組轉換驗證），亦尚未以真實 PHPUnit 產生的 JUnit XML 實測。

## 使用技術

- Bash 3.2（相容 macOS `/bin/bash` 3.2 與 Linux Bash）
- Python 3（僅使用標準函式庫，供 `bdd-acceptance` 核對與 BDD 測試使用）
- Git 2（worktree、commit trailer 與歷史追溯）
- GitHub Actions（Ubuntu 與 macOS 雙平台 CI）

## 安裝與執行

### 環境需求

- Bash 3.2 以上（macOS 內建 `/bin/bash` 3.2 或 Linux Bash）
- Git 2（支援 `git switch`、`worktree` 與 commit trailer）
- Python 3（僅使用標準函式庫，供 `bdd-acceptance` 工具與 BDD 測試使用）
- ShellCheck（選用；本機未安裝時由 GitHub Actions Ubuntu CI 執行 `-S warning` 驗證）

### 安裝步驟

```bash
git clone git@github.com:slam0504/workflow.git
cd workflow
/bin/bash install.sh
```

完成互動選單後終端會印出 `[OK] Wrote config:` 並於已選 Agent 的 skills 目錄建立 symlink；若處於僅允許寫入專案工作區的沙盒環境，可改用 `install.sh --project-dir <dir> --copy` 於專案內建立 `.workflow/` 自包含執行目錄與相對路徑 symlink（並可搭配 `uninstall.sh --project-dir <dir>` 安全卸載）。

### 執行測試

```bash
/bin/bash tests/run-all.sh
```

指令會依序執行全部 `.sh` 腳本的 `bash -n` 語法檢查、ShellCheck（若已安裝）、透過 `tests/scan-quiet.sh` 執行的 20 項 Bash 3.2 測試套件、兩項核心品質門禁（`doc-size-gate.sh` 與 `check-agent-neutrality.sh`），以及 `bdd-acceptance/tools/tests` 與 `tests/test_*_bdd.py` Python 單元測試。

## 使用方式

### 安裝器與安全卸載器

[`install.sh`](install.sh) 會依序引導選擇已安裝的 AI Agent、配置 `host`／`planner`／`auditor`／`reviewer` 角色與要安裝的 Skill，並寫出本機 `roles.conf`；[`uninstall.sh`](uninstall.sh) 預設以預覽模式列出即將移除的 symlink。以下指令依序對應互動安裝、非互動安裝、狀態檢查、預覽卸載、移除 symlink，以及一併刪除已驗證的 `roles.conf`：

```bash
/bin/bash install.sh
/bin/bash install.sh --non-interactive --agents <csv>
/bin/bash install.sh --non-interactive --project-dir <dir> --copy --agents <csv> --isolation host-subtask
/bin/bash install.sh --status
/bin/bash uninstall.sh
/bin/bash uninstall.sh --yes
/bin/bash uninstall.sh --yes --purge-config
/bin/bash uninstall.sh --project-dir <dir> --yes --purge-config
```

`install.sh` 常用旗標：

| 旗標 | 說明 |
|---|---|
| `--agents <csv>` | 逗號分隔的已註冊 Agent ID 清單（`--non-interactive` 必填） |
| `--host <id>` / `--planner <id>` / `--auditor <id>` | 覆寫對應角色指派（ID 必須包含在所選 `agents` 內） |
| `--reviewer <id>` | 可選，覆寫送審角色 `reviewer`（省略時預設同 `auditor`） |
| `--skills <csv>` | 逗號分隔要安裝的 Skill（預設 `teamwork-workflow,git-branch-workflow,bdd-acceptance`） |
| `--home <dir>` | 覆寫 home 目錄基準（影響預設 `roles.conf` 路徑與各 Agent skills 目錄） |
| `--project-dir <dir>` | 於專案目錄建立 `<dir>/.workflow/`（含 `roles.conf`）與 `<dir>/<agent_skills_subdir>` 相對連結，並支援免 `--config` 自動探測（不可與 `--home` 混用） |
| `--copy` | 搭配 `--project-dir` 使用，複製 `lib/`、`agents.d/`、`locales/` 與所選 skills 至 `<dir>/.workflow/`（預設寫入 `isolation=host-subtask`、`inline_budget=32768`） |
| `--isolation <mode>` | 指定隔離模式（`auto`｜`external-cli`｜`host-subtask`），寫入 `roles.conf` 或覆寫調度預設 |
| `--config <path>` | 覆寫本機 `roles.conf` 檔案路徑 |
| `--non-interactive` | 非互動模式，不讀取 stdin 提示 |
| `--dry-run` | 預覽預計寫入的設定與 symlink 變更，不實際寫檔 |
| `--backup` | 遇衝突時將既有檔案／目錄或外部 symlink 改名為 `<target>.bak.<epoch>` 後再寫入 |
| `--status` | 讀取 `roles.conf` 並逐項檢查目標 symlink 狀態 |

- **衝突拒絕與備份保護**：目標若已指向本 repo 同一 `skill` 目錄會冪等略過；若為實體檔案／目錄或指向外部位置的 symlink，預設於預檢階段拒絕寫入並回傳非 0，僅在明確加上 `--backup` 時改名為 `<target>.bak.<epoch>`。
- **安全卸載規則**：`uninstall.sh` 僅移除確實指向本 repo `<skill>/skill` 或 `<dir>/.workflow/<skill>/skill` 的 symlink，實體檔案、目錄（含 `<dir>/.workflow/`）或外部 symlink 一律保留並回報，且絕不遞迴刪除目錄（支援 `--dry-run`、`--home <dir>`、`--project-dir <dir>`、`--config <path>` 與 `--purge-config`）。

### CLI 多語系（i18n）

主要 CLI `--help`／用法說明（`install.sh`、`uninstall.sh`、`lib/wf-dispatch.sh`、`invoke-reviewer.sh`、`invoke-swarm.sh`、`invoke-planner.sh`、`invoke-auditor.sh`、`check-agent-neutrality.sh`、`doc-size-gate.sh`）與 `install.sh` 互動導引皆支援依環境自動切換語言，同時保留 `[DRY-RUN]`、`ok`、`missing`、`with --yes` 等既有機器解析欄位。

- **語言偵測優先序**：`WORKFLOW_LANG` > `LC_ALL` > `LC_MESSAGES` > `LANG` > 預設 `en`（`C`／`POSIX` 或無法辨識／不安全字串一律安全回退 `en`）。
- **內建語系**：`zh-TW`（自動對應 `zh_TW`、`zh_HK`、`zh_MO`、`zh-Hant`、`zh` 等變體）與 `en`（fallback）。
- **擴充新語系**：在 `locales/`（或 `WORKFLOW_LOCALES_DIR` 指定目錄）新增 `locales/<lang>.sh`，實作 `wf_locale_lookup_<safe_id>()`（將 `<lang>` 中的 `-` 轉為 `_`，依鍵名輸出翻譯文字並回傳 `0`，未知鍵回傳 `1`）；未翻譯鍵會自動回退 `en`。

<!-- neutrality-allow:start -->
### 內建 Agent 與預設分工

目前內建三個已註冊 Agent（定義於 `agents.d/*.sh`）：

| Agent ID | 名稱 | 預設 skills 目錄 | Skills 目錄環境變數覆寫 |
|---|---|---|---|
| `agy` | Antigravity (AGY) | `~/.agents/skills` | `WORKFLOW_SKILLS_DIR_AGY` |
| `claude` | Claude Code | `~/.claude/skills` | `WORKFLOW_SKILLS_DIR_CLAUDE` |
| `codex` | Codex | `~/.agents/skills` | `WORKFLOW_SKILLS_DIR_CODEX` |

`install.sh` 依已選 Agent 自動計算預設角色分工（規則：`host` 優先序 `agy > claude > codex`；`auditor` 優先取非 `host` 者且順序為 `codex > claude > agy`；3-Agent 時 `planner` 取剩餘者，其餘情況由 `host` 兼任並以全新程序隔離；`reviewer` 預設同 `auditor`）：

| 配置模式 | 已選 Agent | `host` | `planner` | `auditor`（預設兼 `reviewer`） |
|---|---|---|---|---|
| **3-Agent** | `agy,claude,codex` | `agy` | `claude` | `codex` |
| **2-Agent** | `claude,codex` | `claude` | `claude`（fresh） | `codex` |
| **2-Agent** | `agy,codex` | `agy` | `agy`（fresh） | `codex` |
| **2-Agent** | `agy,claude` | `agy` | `agy`（fresh） | `claude` |
| **1-Agent** | 僅 `claude`／僅 `codex`／僅 `agy` | 同一 Agent | 同一 Agent（fresh） | 同一 Agent（fresh 獨立唯讀） |

3-Agent 預設配置（`host=agy`、`planner=claude`、`auditor=codex`）與 1-Agent 隔離配置（以全新唯讀程序執行）安裝指令如下：

```bash
/bin/bash install.sh --non-interactive --agents agy,claude,codex
/bin/bash install.sh --non-interactive --agents claude
/bin/bash install.sh --non-interactive --project-dir <proj> --copy --agents claude
```

> **目前內建支援範圍聲明**：本 repo 目前僅內建 `agy`、`claude`、`codex` 三個 adapter（`agents.d/agy.sh`、`agents.d/claude.sh`、`agents.d/codex.sh`），**尚未內建支援** Cursor、OpenCode 或 Copilot 等其他 Agent。
<!-- neutrality-allow:end -->

### 1-Agent 防自我審查與沙盒調度機制

即使 `planner`、`auditor` 或 `reviewer` 與 `host` 為同一 Agent（1-Agent 或部分 2-Agent 配置），仍維持嚴格**唯讀**邊界並**禁止於同一對話（session）自我審查**或自我規劃。通用調度器 [`lib/wf-dispatch.sh`](lib/wf-dispatch.sh) 依 `--isolation` > `WORKFLOW_ISOLATION` > `roles.conf` `isolation=` > `readonly_cli` 優先序實施隔離模式（支援 `auto`｜`external-cli`｜`host-subtask`）：

1. **`external-cli`（`readonly_cli=yes`）**：以該 Agent 嚴格唯讀參數組啟動全新無頭程序；護欄層禁止 `--resume`、`--continue`、`-c`、`--session` 等續接旗標與任何可寫／越權旗標，違規即回傳 **exit 4** 中止（無可用 CLI 維持 **exit 3**）。
2. **`auto`（沙盒自適應）**：`PATH` 具備目標 CLI 且 `readonly_cli=yes` 時走 `external-cli`；沙盒缺外部 CLI 時自動降級走 `host-subtask`（**exit 5**）；若 CLI 存在但沙盒封鎖網路，請明確指定 `host-subtask`。
3. **`host-subtask`（`readonly_cli=unverified` 或顯式指定）**：當目標 Agent 尚無已驗證的無頭唯讀 CLI 或受限於沙盒環境時，調度器保留完整 prompt 檔案並印出指引後回傳 **exit 5**，由 `host` 另行開啟全新獨立唯讀子任務完成輸出。

#### 純規劃審計、跨專案 `--workdir` 與敏感掃描規範

- **純規劃／架構評估審計**：執行 `invoke-auditor.sh --mode plan`（必填 `--review-pack`，不可混用 `--confirm-round`），專注審查規劃完整性與風險揭露而不檢查尚未開始的程式碼實作。
- **跨專案共同上層 `--workdir`**：跨多專案或兄弟 repo 盤點與審計時，可將 `--workdir` 指向各專案的**共同上層**目錄，並可透過 `WORKFLOW_INLINE_BUDGET` 或 `roles.conf` `inline_budget=` 控制內嵌上限。
- **敏感掃描去識別化原則**：盤點或審計觸及**敏感**／**機密**／**憑證**設定時，僅能以**去識別化**方式記錄檔案行號與**鍵名**，**不得輸出憑證原值或明文**。

### 擴充其他 Agent

本架構以 [`agents.d/`](agents.d/) 作為單一註冊表，擴充新的 AI Agent 只需新增 `agents.d/<id>.sh` 一個檔案，不需修改 `lib/wf-dispatch.sh`、`install.sh` 或 `uninstall.sh`。每個 adapter 檔案只定義函式、不直接執行副作用，須實作 6 個必要函式與最多 2 個可選函式，並可執行 `tests/test-config-lib.sh` 與 `tests/test-adapter.sh` 驗證介面：

| 函式名稱 | 必要／可選 | 契約說明 |
|---|---|---|
| `agent_<id>_label` | 必要 | 輸出人類可讀的 Agent 顯示名稱 |
| `agent_<id>_skills_subdir` | 必要 | 輸出相對於 home 的 skills 安裝子目錄（例如 `.<id>/skills`） |
| `agent_<id>_cli_bin` | 必要 | 輸出執行該 Agent CLI 的指令名稱（須通過 `command -v` 檢查） |
| `agent_<id>_readonly_cli` | 必要 | 輸出 `yes`（具備無頭唯讀 CLI）或 `unverified`（強制走 `host-subtask` exit 5） |
| `agent_<id>_readonly_argv <role> <workdir> <output>` | 必要 | 每行輸出一個唯讀 CLI 參數；禁止輸出續接或可寫旗標 |
| `agent_<id>_tier_model <tier>` | 必要 | 將相對等級 `high`／`default`／`fast`／`lite` 映射為模型名（`default` 不輸出） |
| `agent_<id>_model_flag` | 可選 | 輸出指定模型用的 CLI 旗標（如 `--model` 或 `-m`） |
| `agent_<id>_output_mode` | 可選 | 輸出結果傳遞模式：`stdout`、`file` 或 `none`（省略時預設 `stdout`） |

### 三大工作流入口與文件

| 工作流／模組 | 版本／狀態 | 核心用途 | 入口文件 |
|---|---|---|---|
| `git-branch-workflow` | v0.9.2 | 由 `host` 負責 git 寫入、獨立 worktree 平行實作、`invoke-reviewer.sh` 唯讀送審與 `workflow-records` 紀錄分支 | [git-branch-workflow/git-branch-workflow-draft.md](git-branch-workflow/git-branch-workflow-draft.md) |
| `teamwork-workflow` | v0.2 | `host` 總控編排、`invoke-swarm.sh` 前置唯讀平行探勘、`invoke-planner.sh` 唯讀規劃與 `invoke-auditor.sh` 獨立審計（依相對模型等級調度） | [teamwork-workflow/README.md](teamwork-workflow/README.md) |
| `bdd-acceptance` | v5 | 規格模板、案例指紋核准鏈與 `ac_trace.py`／`junit_runner.py` 自動化驗收（267 項 unittest、133 案例自我驗收） | [bdd-acceptance/skill/SKILL.md](bdd-acceptance/skill/SKILL.md) |
| `workflow-qa` | 已啟用 | 跨工作流核心規範檔大小上限門禁（`doc-size-gate.sh`）與 Agent 中立性檢查（`check-agent-neutrality.sh`） | [workflow-qa/README.md](workflow-qa/README.md) |

> 執行 `bdd-acceptance/tools/ac_trace.py`（及 `junit_runner.py`）與受測 Python 測試時，必須設定環境變數 `PYTHONDONTWRITEBYTECODE=1` 讓子程序繼承，避免產生 `__pycache__` 破壞乾淨工作目錄檢查。

## 環境變數

| 名稱 | 必填 | 用途 | 去哪裡拿 |
|---|---|---|---|
| `WORKFLOW_CONFIG` | 否 | 覆寫 `roles.conf` 檔案路徑（優先序：`--config` > `WORKFLOW_CONFIG` > 自動探測 `.workflow/roles.conf` > `--home`／`WORKFLOW_HOME`） | 使用者自行指定本機路徑 |
| `WORKFLOW_HOME` | 否 | 覆寫預設 home 目錄基準（影響預設 `roles.conf` 與 skills 目錄；設定時停用專案 `.workflow/roles.conf` 自動探測） | 使用者自行指定本機目錄 |
| `WORKFLOW_ISOLATION` | 否 | 指定調度隔離模式（`auto`｜`external-cli`｜`host-subtask`；優先序：`--isolation` > `WORKFLOW_ISOLATION` > `roles.conf` `isolation=`） | 依沙盒或本機執行環境設定 |
| `WORKFLOW_INLINE_BUDGET` | 否 | 覆寫 `invoke-planner.sh`／`invoke-auditor.sh` 檔案內嵌上限（預設分別為 `16384`／`8192`；優先序：`--inline-budget` > `WORKFLOW_INLINE_BUDGET` > `roles.conf` `inline_budget=`） | 依專案文件體積調整整數位元組上限 |
| `WORKFLOW_SKILLS_DIR_<AGENT>` | 否 | 依大寫 Agent ID 覆寫該 Agent 的 skills 目錄 | 使用者依本機 Agent 設定指定 |
| `WORKFLOW_LANG` | 否 | 指定 CLI `--help` 與互動導引語系（最高優先序，預設 `en`） | 填入 `zh-TW`、`en` 或自訂語系代碼 |
| `WORKFLOW_LOCALES_DIR` | 否 | 覆寫外部語系檔目錄（載入 `<lang>.sh`，未翻譯鍵回退 `en`） | 使用者自行指定含 `<lang>.sh` 的目錄 |
| `PYTHONDONTWRITEBYTECODE` | 執行 `ac_trace.py` 時必填 | 設為 `1` 避免 Python 產生 `__pycache__` 破壞乾淨工作目錄檢查 | 於執行指令前設為 `1` |

## 資料夾結構

```text
agents.d/              # Agent adapter registry
bdd-acceptance/        # BDD spec approval and ac_trace.py acceptance tools
docs/                  # Acceptance specifications (acceptance/cli-i18n.md)
git-branch-workflow/   # Git branch and worktree parallel workflow
lib/                   # Shared config, i18n, and read-only dispatch libraries
locales/               # Built-in CLI locale message catalogs (en, zh-TW)
teamwork-workflow/     # Agent-agnostic multi-agent autonomous workflow
tests/                 # Unified test runner and shell/Python test suites
workflow-qa/           # Core doc size gate and agent-neutrality checks
.github/               # GitHub Actions CI workflows (Ubuntu and macOS)
install.sh             # Unified interactive and non-interactive installer
uninstall.sh           # Safe symlink uninstaller (dry-run by default)
LICENSE                # MIT License
```

## 作者與聯絡

`slam0504`｜[GitHub 個人頁面（slam0504）](https://github.com/slam0504)｜[GitHub Issues 問題回報](https://github.com/slam0504/workflow/issues)

## 授權

本專案採用 [MIT License](LICENSE) 授權。
