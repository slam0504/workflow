# workflow

AI 協作開發用的工作流程規範與 Agent 無關（Agent-Agnostic）安裝／調度工具集。每個工作流放在各自的子目錄，並透過中立角色（`host`／整合者／階段執行者、`planner`、`auditor`、`reviewer`）與相對模型等級（`high`／`default`／`fast`／`lite`）解耦具體 AI Agent 與模型。

## 目錄

| 路徑 | 內容 | 狀態 |
|---|---|---|
| [`git-branch-workflow/`](git-branch-workflow/) | Git 分支與 commit 工作流：由 `host`（整合者）統籌、獨立 worktree 階段執行者平行開發、獨立唯讀 `reviewer` 審查，並以 git 作為跨 session 接手歷程 | v0.9.2，已支援中立 `invoke-reviewer.sh` 轉接 |
| [`teamwork-workflow/`](teamwork-workflow/) | 跨 AI Agent 通用的多 Agent 自主協作工作流：`host` 總控編排、`planner` 唯讀規劃、`auditor` 獨立唯讀審計 | v0.2（Agent-Agnostic），已支援 `invoke-planner.sh` 與 `invoke-auditor.sh` |
| [`bdd-acceptance/`](bdd-acceptance/) | BDD 規格驅動、案例指紋核准與自動化驗收追溯工作流：規格模板、核准與差異核對腳本 `ac_trace.py`、skill | v5 定稿，含 267 項 unittest、133 案例自我驗收與獨立 `reviewer` 審查流程 |
| `install.sh` / `uninstall.sh` / [`lib/`](lib/) / [`locales/`](locales/) / [`agents.d/`](agents.d/) | 統一互動／非互動安裝器與安全卸載器、本機 `roles.conf` 管理、通用角色調度器 `wf-dispatch.sh`、CLI 多語系目錄與 Agent 註冊表 | 已啟用，相容 macOS `/bin/bash` 3.2 |
| [`tests/`](tests/) | 共用設定庫、調度器、安裝／卸載、CLI i18n（`test-i18n.sh`、`test_cli_i18n_bdd.py`）與 `reviewer` 轉接測試，以及 Bash 3.2 靜默錯誤掃描包裝腳本 `scan-quiet.sh` | 已啟用 |
| [`workflow-qa/`](workflow-qa/) | 跨工作流共用的品質門禁與自動化檢查（核心規範檔大小上限門禁 `doc-size-gate.sh`、Agent 中立性檢查 `check-agent-neutrality.sh`） | 已啟用 |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | 雙平台 CI（Ubuntu `bash -n`／`shellcheck`／shell 測試與 `bdd-acceptance` unittest＋乾淨工作目錄檢查，以及 macOS `/bin/bash` 3.2 相容＋quiet-error 驗證） | 已啟用 |

## 安裝與角色配置導引

本 repo 統一由根目錄 [`install.sh`](install.sh) 完成安裝，流程依序為：

1. **選擇已使用的 AI Agent**：挑選本機已安裝或將使用的 1 至多個 Agent。
2. **決定各角色分配**：設定 `host`、`planner`、`auditor` 與可選的 `reviewer`（未指定時預設同 `auditor`）。
3. **選擇要安裝的 Skill**：可安裝全部或指定子集（預設 `teamwork-workflow,git-branch-workflow,bdd-acceptance`）。
4. **寫出 `roles.conf` 並建立 symlink**：寫入本機設定檔並為每個已選 Agent 的 skills 目錄建立 symlink。

> **僅支援 symlink 安裝**：調度與執行腳本一律透過 `cd -P` 解析實體路徑回推 repo 根目錄（修改 repo 內檔案亦即同步生效），不支援複製檔案安裝。

### `install.sh` 用法

```bash
# 互動模式（從標準輸入依序引導選擇 Agent、角色與 Skill）
bash install.sh

# 非互動模式（必須提供 --agents）
bash install.sh --non-interactive --agents <csv> [選項]

# 檢視目前 roles.conf 設定與各 symlink 狀態
bash install.sh --status
```

常用旗標：

| 旗標 | 說明 |
|---|---|
| `--agents <csv>` | 逗號分隔的已註冊 Agent ID 清單（`--non-interactive` 必填） |
| `--host <id>` / `--planner <id>` / `--auditor <id>` | 覆寫對應角色指派（ID 必須包含在所選 `agents` 內） |
| `--reviewer <id>` | 可選，覆寫送審角色 `reviewer`（省略時預設同 `auditor`） |
| `--skills <csv>` | 逗號分隔要安裝的 Skill（預設 `teamwork-workflow,git-branch-workflow,bdd-acceptance`） |
| `--home <dir>` | 覆寫 home 目錄基準（影響預設 `roles.conf` 路徑與各 Agent skills 目錄） |
| `--config <path>` | 覆寫本機 `roles.conf` 檔案路徑 |
| `--non-interactive` | 非互動模式，不讀取 stdin 提示 |
| `--dry-run` | 預覽預計寫入的設定與 symlink 變更，不實際寫檔 |
| `--backup` | 遇衝突時將既有檔案／目錄或外部 symlink 改名為 `<target>.bak.<epoch>` 後再寫入 |
| `--status` | 讀取 `roles.conf` 並逐項檢查目標 symlink 狀態 |

- **衝突拒絕與備份保護**：
  - 目標已是指向本 repo 同一 `skill` 目錄的 symlink → **冪等略過**。
  - 目標為實體檔案／目錄或指向其他位置的 symlink → **預設拒絕寫入**（於預檢階段中止、exit 非 0 並列出衝突路徑）；只有明確加上 `--backup` 時才會改名為 `<target>.bak.<epoch>`，**任何情況下都不會刪除使用者原有檔案**。

### `uninstall.sh` 用法

```bash
# 預設為預覽模式（dry-run）：僅列出將執行的動作，不移除任何檔案
bash uninstall.sh

# 實際移除指向本 repo 的 skill symlinks（保留 roles.conf）
bash uninstall.sh --yes

# 實際移除 symlinks 並一併刪除經過驗證的 roles.conf
bash uninstall.sh --yes --purge-config
```

- **安全規則**：僅移除「確實指向本 repo `<skill>/skill`」的 symlink；實體檔案、目錄或指向外部的 symlink 一律保留並回報。同樣支援 `--dry-run`、`--home <dir>` 與 `--config <path>`，絕不遞迴刪除目錄。

### 環境變數覆寫

| 變數名稱 | 說明 | 優先序 |
|---|---|---|
| `WORKFLOW_CONFIG` | 覆寫 `roles.conf` 檔案路徑（預設 `${XDG_CONFIG_HOME:-$HOME/.config}/workflow/roles.conf`） | `--config` > `WORKFLOW_CONFIG` > `--home`／`WORKFLOW_HOME` |
| `WORKFLOW_HOME` | 覆寫預設 home 目錄基準（影響預設 `roles.conf` 與 skills 目錄） | `--home` > `WORKFLOW_HOME` > `$HOME` |
| `WORKFLOW_SKILLS_DIR_<AGENT>` | 依大寫 Agent ID 直接覆寫該 Agent 的 skills 目錄（例如將 `<AGENT>` 換成大寫 ID） | `WORKFLOW_SKILLS_DIR_<AGENT>` > `--home`／`WORKFLOW_HOME` |
| `WORKFLOW_LANG` | 指定 CLI 顯示語系（如 `zh-TW`、`en`），優先覆寫系統環境變數 | `WORKFLOW_LANG` > `LC_ALL` > `LC_MESSAGES` > `LANG` |
| `WORKFLOW_LOCALES_DIR` | 指定額外語系目錄（讀取 `<lang>.sh`） | `WORKFLOW_LOCALES_DIR` > 內建 `locales/` |

### CLI 多語系（i18n）支援

主要 CLI `--help`／用法說明（`install.sh`、`uninstall.sh`、`lib/wf-dispatch.sh`、`invoke-reviewer.sh`、`invoke-planner.sh`、`invoke-auditor.sh`、`check-agent-neutrality.sh`、`doc-size-gate.sh`）與 `install.sh` 互動導引皆支援依環境自動切換語言，同時保留 `[DRY-RUN]`、`ok`、`missing`、`with --yes` 等既有機器解析欄位。

- **語言偵測優先序**：`WORKFLOW_LANG` > `LC_ALL` > `LC_MESSAGES` > `LANG` > 預設 `en`（`C`／`POSIX` 或無法辨識／不安全字串一律安全回退 `en`）。
- **內建語系**：`zh-TW`（自動對應 `zh_TW`、`zh_HK`、`zh_MO`、`zh-Hant`、`zh` 等變體）與 `en`（fallback）。
- **擴充新語系**：在 `locales/`（或 `WORKFLOW_LOCALES_DIR` 指定目錄）新增 `locales/<lang>.sh`，實作 `wf_locale_lookup_<safe_id>()`（將 `<lang>` 中的 `-` 轉為 `_`，依鍵名輸出翻譯文字並回傳 `0`，未知鍵回傳 `1`）；未翻譯鍵會自動回退 `en`。

<!-- neutrality-allow:start -->
### 內建 Agent 與 3 / 2 / 1 Agent 預設分工表

目前內建三個已註冊 Agent（定義於 `agents.d/*.sh`）：

| Agent ID | 名稱 | 預設 skills 目錄 | Skills 目錄環境變數覆寫 |
|---|---|---|---|
| `agy` | Antigravity (AGY) | `~/.gemini/config/skills` | `WORKFLOW_SKILLS_DIR_AGY` |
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

安裝指令範例：

```bash
# 3-Agent 預設配置（host=agy, planner=claude, auditor=codex）
bash install.sh --non-interactive --agents agy,claude,codex

# 1-Agent 配置（全部角色皆為 claude，以全新唯讀程序隔離）
bash install.sh --non-interactive --agents claude
```
<!-- neutrality-allow:end -->

### 1-Agent 反自我審查機制

即使 `planner`、`auditor` 或 `reviewer` 與 `host` 為同一 Agent（1-Agent 或部分 2-Agent 配置），**嚴禁在同一個對話 session 內進行自我規劃或自我審查**。通用調度器 [`lib/wf-dispatch.sh`](lib/wf-dispatch.sh) 依目標 Agent 的 `readonly_cli` 能力強制實施兩種隔離模式：

1. **`external-cli`（`readonly_cli=yes`）**：以該 Agent 嚴格唯讀參數組啟動**全新無頭程序**（fresh process）；護欄層明確禁止 `--resume`、`--continue`、`-c`、`--session` 等續接旗標與任何可寫／越權旗標（違規即回傳 **exit 4** 中止，絕不降級放行）。
2. **`host-subtask`（`readonly_cli=unverified`）**：當目標 Agent 尚無已驗證的無頭唯讀 CLI 時，調度器拒絕以非唯讀指令執行，改為保留完整 prompt 檔案並印出明確指引後回傳 **exit 5**；`host` 必須另行開啟**全新獨立唯讀子任務**（不繼承原對話歷史）完成輸出，再補跑對應驗證腳本。

## 擴充其他 Agent

本架構以 [`agents.d/`](agents.d/) 作為單一註冊表，擴充新的 AI Agent **只需新增 `agents.d/<id>.sh` 一個檔案，不需修改調度器（`lib/wf-dispatch.sh`）或安裝／卸載器（`install.sh`、`uninstall.sh`）**。`lib/workflow-common.sh` 會依檔案與函式存在性自動載入並驗證介面。

每個 `agents.d/<id>.sh` 只定義函式、不直接執行副作用，須實作以下 **6 個必要契約函式**（與 2 個可選函式）：

| 函式名稱 | 必要／可選 | 契約說明 |
|---|---|---|
| `agent_<id>_label` | 必要 | 輸出人類可讀的 Agent 顯示名稱 |
| `agent_<id>_skills_subdir` | 必要 | 輸出相對於 home 的 skills 安裝子目錄（例如 `.<id>/skills`） |
| `agent_<id>_cli_bin` | 必要 | 輸出執行該 Agent CLI 的指令名稱（須通過 `command -v` 檢查） |
| `agent_<id>_readonly_cli` | 必要 | 輸出 `yes`（具備無頭唯讀 CLI）或 `unverified`（未驗證，強制走 `host-subtask` exit 5） |
| `agent_<id>_readonly_argv <role> <workdir> <output>` | 必要 | 每行輸出一個唯讀 CLI 參數；禁止輸出續接或可寫旗標 |
| `agent_<id>_tier_model <tier>` | 必要 | 將相對等級 `high`／`default`／`fast`／`lite` 映射為該 Agent 的模型名（`default` 不輸出） |
| `agent_<id>_model_flag` | 可選 | 輸出指定模型用的 CLI 旗標（如 `--model` 或 `-m`） |
| `agent_<id>_output_mode` | 可選 | 輸出結果傳遞模式：`stdout`、`file` 或 `none`（省略時預設 `stdout`） |

<!-- neutrality-allow:start -->
> **目前內建支援範圍聲明**：本 repo 目前僅內建 `agy`、`claude`、`codex` 三個 adapter（`agents.d/agy.sh`、`agents.d/claude.sh`、`agents.d/codex.sh`），**尚未內建支援** Cursor、OpenCode 或 Copilot 等其他 Agent。如需支援其他 Agent，請依上方契約新增 `agents.d/<id>.sh` 並執行 `tests/test-config-lib.sh` 與 `tests/test-adapter.sh` 驗證。
<!-- neutrality-allow:end -->

## git-branch-workflow

### 檔案

| 檔案 | 用途 |
|---|---|
| `git-branch-workflow-draft.md` | 現行草案（v0.9.2），修訂紀錄見第 10 節 |
| `git-branch-workflow-draft-v0.*.md` | 歷史版本（v0.1–v0.9） |
| `sim-v0.6.sh` | 在暫存目錄建立 repo，模擬草案 4.5–4.9 的指令區塊（正常流程、異常情境、驗證紅旗與 `Skip-Review` 模擬）；執行方式：`bash git-branch-workflow/sim-v0.6.sh` |
| `sim-v0.5.sh` | 舊版模擬腳本，結果已作廢，僅保留紀錄 |
| `trial-templates.md` | 試跑用的交接紀錄等模板（v0.9.2） |
| `skill/SKILL.md` | 中立角色分工、紀錄存放、送審方式與試跑紀錄規則；指令本身一律回草案讀取 |
| `skill/scripts/invoke-reviewer.sh` | 4.4 獨立唯讀送審入口：透過 `lib/wf-dispatch.sh --role reviewer` 依 `roles.conf`（或 `--agent`）調度審查者 |

### 運作方式

- **觸發**：透過根目錄 `install.sh` 安裝後，依所用 AI Agent 的 skill 觸發方式啟用；在 git repo 修改追蹤中的檔案時套用（若專案根目錄的專案規則檔另有 git 流程規範，則以專案為準）。
- **分工**：主 session（`host`）擔任整合者並負責所有 git 寫入；階段實作交給獨立 worktree 的階段執行者（subagent／子任務）；獨立審查透過 `skill/scripts/invoke-reviewer.sh` 交由設定的唯讀審查者（`reviewer`）執行。
- **紀錄**：交接、審查、試跑紀錄放在各 repo 的 `workflow-records` 分支（worktree `../<repo>-records`），不放在階段分支，避免更新紀錄就改變受審 SHA。

### 驗證狀態

- 已完成：v0.9.2（含 P0 驗證紅旗、雙層阻塞 3C、白名單 `Skip-Review` 留痕）已完成獨立審查與整合驗證；`sim-v0.6.sh`（90 項）與 `tests/test-reviewer-adapter.sh` 全部通過。
- 尚未驗證：GitLab／GitHub 平台實際的合併行為與 API／CLI 呼叫、公司 GitLab 版本與合併設定、人工解衝突、真實專案試跑、換環境接手演練（見草案第 8 節）；待決事項見草案第 9.2 節。

## teamwork-workflow

### 檔案

| 檔案 | 用途 |
|---|---|
| `README.md` | 工作流簡介、目錄結構、安裝導引與自動化驗證指令 |
| `teamwork-spec.md` | 跨 Agent 通用規格書（v0.2 — Agent-Agnostic，含 1-Agent 隔離規範） |
| `skill/SKILL.md` | Skill 入口：宿主中立 SOP、角色矩陣與狀態流轉 |
| `skill/references/*.md` | 轉接層說明（`runtime-adapters.md`）、角色模板（`roles.md`）、交接檔格式（`artifacts.md`）、審計清單（`audit-checklist.md`） |
| `skill/scripts/*.sh` | 執行與檢查腳本（`init-run.sh`、`invoke-planner.sh`、`invoke-auditor.sh`、`check-artifacts.sh`、`check-stale.sh` 與向後相容固定 Agent wrapper） |
| `tests/selftest.sh`、`tests/test-entries.sh` | 核心契約、向後相容 wrapper 與中立調度入口驗收測試 |

### 運作方式

- **分工**：由設定為 `host` 的宿主 AI Agent 擔任總控、編排、探索與實作，並依相對模型等級（`high`／`default`／`fast`／`lite`）調度子任務；規劃透過 `skill/scripts/invoke-planner.sh` 依 `roles.conf` 解析 `role.planner` 執行，審計透過 `skill/scripts/invoke-auditor.sh` 解析 `role.auditor` 執行。兩者皆經由 [`lib/wf-dispatch.sh`](lib/wf-dispatch.sh) 強制唯讀與隔離執行，具體模型與 CLI 參數僅存於 `agents.d/*.sh`。

### 驗證狀態

- 已完成：`teamwork-workflow/tests/selftest.sh` 與 `teamwork-workflow/tests/test-entries.sh` 全部通過（含 P0 護欄、三項契約變更檢核與 3／2／1 Agent 中立入口驗證）。

## bdd-acceptance

### 檔案

| 檔案 | 用途 |
|---|---|
| `bdd-acceptance-design.md` | 設計文件 v4 本文與 v5 標頭說明 |
| `bdd-acceptance-design-v5-per-case.md` | v5 修訂文件「以案例為核准與紅燈證據的單位」（第 12 版） |
| `skill/SKILL.md` | 觸發條件、流程六步、規格／核准／測試規則、`ac_trace.py` 模式與參數、與 `git-branch-workflow` 及獨立 `reviewer` 審查銜接 |
| `templates/acceptance-spec.md` | 驗收規格模板（含八項案例展開檢查清單、人工例外申請、索取清單與 INV 範例） |
| `templates/approval.md` | 核准紀錄模板（v5 九欄位、「本版差異」、「指紋表」與 INV 範例） |
| `templates/test-manifest.md` | 測試清單模板（含 INV 範例） |
| `tools/ac_trace.py` | 核對腳本（只用 Python 3 標準函式庫；支援 `--coverage-only`、`--diff`、`--verify-chain`、`--red`、`--run`、`--run --cases`、`--run --regression`） |
| `tools/junit_runner.py` | 以 Python 標準函式庫執行 `unittest` 並輸出 JUnit XML |
| `tools/acceptance-spec.md` | 腳本自己的驗收規格（`ACT` 前綴，133 案例） |
| `tools/test-manifest.md` | 腳本自己的測試清單 |
| `tools/tests/` | 腳本自己的測試套件（267 個 unittest）與 JUnit fixtures |

### 運作前提

- **Python 執行前提**：執行 `ac_trace.py`（及 `junit_runner.py`）與受測測試時，必須以環境變數設定 `PYTHONDONTWRITEBYTECODE=1` 讓子程序繼承（POSIX 加前綴或 `export`、PowerShell 用 `$env:PYTHONDONTWRITEBYTECODE = "1"`、cmd.exe 用 `set PYTHONDONTWRITEBYTECODE=1`；不可用 `python3 -B`），避免產生 `__pycache__` 破壞乾淨檢查。
- **安裝與啟用**：透過根目錄 `install.sh` 安裝後，依目前 AI Agent 的 skill 呼叫方式觸發；獨立審查（4.4）採中立 `reviewer`（`invoke-reviewer.sh` 或同等唯讀獨立 session）。

### 驗證狀態

- 已驗證：267 個 `unittest` 全數通過；`ACT` 規格 133 案例自我完整驗收（`ac_trace.py --run`）通過；`ac_trace.py --verify-chain` 核准歷史鏈通過；`template-check.py`（51 項檢查）通過；`SKILL.md` 壓力測試通過。
- 尚未驗證：Windows 實機執行（CRLF 僅於測試以位元組轉換驗證）、真實 PHPUnit 產生的 JUnit XML、真實專案試跑。

## workflow-qa、共用測試與 CI

### 檔案

| 檔案 | 用途 |
|---|---|
| `lib/workflow-common.sh`、`lib/installer-lib.sh`、`lib/wf-dispatch.sh` | 設定檔讀寫驗證、Agent 註冊表載入、symlink 狀態判定與安全備份、通用角色唯讀調度與防自我審查護欄 |
| `lib/i18n.sh`、`locales/*.sh` | CLI 多語系偵測、安全語系正規化、缺失鍵 `en` 回退與內建語系目錄（`en.sh`、`zh-TW.sh`） |
| `tests/helpers.sh`、`tests/scan-quiet.sh` | 測試斷言與隔離 `$HOME` 工具、Bash 3.2 靜默錯誤掃描包裝腳本 |
| `tests/test-config-lib.sh`、`tests/test-adapter.sh`、`tests/test-installer.sh`、`tests/test-uninstall.sh`、`tests/test-reviewer-adapter.sh`、`tests/test-i18n.sh`、`tests/test_cli_i18n_bdd.py` | 設定庫與 7 種分工組合、調度器與護欄、安裝／卸載與隔離 `$HOME` 哨兵保護、`reviewer` 轉接與 CLI 多語系測試 |
| `workflow-qa/README.md` | 門禁用途、設定檔格式、`pre-commit` hook 安裝方式與驗證指令說明 |
| `workflow-qa/doc-size-gate.sh`、`workflow-qa/doc-size-limits.conf`、`workflow-qa/tests/test-doc-size-gate.sh` | 核心規範檔大小上限門禁（支援 `--staged` 與 `--ci`）與隔離測試 |
| `workflow-qa/check-agent-neutrality.sh`、`workflow-qa/neutrality-targets.conf`、`workflow-qa/neutrality-allowlist.conf`、`workflow-qa/tests/test-agent-neutrality.sh` | 核心文件 Agent 中立性檢查（支援 `--ci`、`--only` 與標記白名單）與測試套件 |
| `.github/workflows/ci.yml` | 雙平台 GitHub Actions CI（Ubuntu 與 macOS `/bin/bash` 3.2） |

### 驗證與執行方式

```bash
# 中立性與文件大小門禁
/bin/bash workflow-qa/check-agent-neutrality.sh --ci
/bin/bash workflow-qa/doc-size-gate.sh --ci
/bin/bash tests/scan-quiet.sh /bin/bash workflow-qa/tests/test-agent-neutrality.sh
/bin/bash tests/scan-quiet.sh /bin/bash workflow-qa/tests/test-doc-size-gate.sh

# 共用函式庫、調度器、安裝／卸載與各工作流套件（Bash 3.2 + 靜默錯誤掃描）
/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh
/bin/bash tests/scan-quiet.sh /bin/bash tests/test-adapter.sh
/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh
/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh
/bin/bash tests/scan-quiet.sh /bin/bash tests/test-reviewer-adapter.sh
/bin/bash tests/scan-quiet.sh /bin/bash tests/test-i18n.sh
/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-entries.sh
/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/selftest.sh
/bin/bash tests/scan-quiet.sh /bin/bash git-branch-workflow/sim-v0.6.sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_*_bdd.py'
```
