# workflow

AI 協作開發用的工作流程文件。每個工作流放在各自的子目錄。

## 目錄

| 子目錄 | 內容 | 狀態 |
|---|---|---|
| [`git-branch-workflow/`](git-branch-workflow/) | Git 分支與 commit 工作流：多個 session（人或 AI）用 git worktree 平行開發，並以 git 作為跨 session、換環境接手的歷程依據 | v0.9.1，2026-11-30 起正式採用（全域套用），持續觀察 |
| [`bdd-acceptance/`](bdd-acceptance/) | BDD 規格驅動、案例指紋核准與自動化驗收追溯工作流：規格模板、核准與差異核對腳本 `ac_trace.py`、skill | v5 設計定稿，腳本（p1／p3）已整合、模板與 skill 實作中 |

## git-branch-workflow

### 檔案

| 檔案 | 用途 |
|---|---|
| `git-branch-workflow-draft.md` | 現行草案（v0.9.1），修訂紀錄見第 10 節 |
| `git-branch-workflow-draft-v0.*.md` | 歷史版本（v0.1–v0.9） |
| `sim-v0.6.sh` | 在暫存目錄建立 repo，模擬草案 4.5–4.9 的指令區塊（正常流程與異常情境）；執行方式：`bash sim-v0.6.sh` |
| `sim-v0.5.sh` | 舊版模擬腳本，結果已作廢，僅保留紀錄 |
| `trial-templates.md` | 試跑用的交接紀錄等模板（v0.9.1） |
| `skill/SKILL.md` | 給 Claude Code 與 Codex 的 skill：角色分工、紀錄存放、送審方式、agent 執行指令區塊時的調整、試跑紀錄規則；指令本身一律回草案讀取 |

### 本機設定

- **觸發**：在 git repo 修改追蹤中的檔案時，Claude 自動套用，不需要指定角色。規則寫在 `ai-agent-config` 的 `claude/CLAUDE.md` 與 `codex/AGENTS.md`（「Git 開發工作流」一節），已安裝到 `~/.claude/CLAUDE.md`、`~/.codex/AGENTS.md`。
- **分工**：Claude 主 session 是整合者並負責所有 git 寫入；階段實作交給 subagent，各自在自己的 worktree 進行；審查由主 session 以 `codex exec -s read-only -o <審查紀錄>` 呼叫 Codex。
- **紀錄**：交接、審查、試跑紀錄放在各 repo 的 `workflow-records` 分支（worktree `../<repo>-records`），不放在階段分支，避免更新紀錄就改變受審 SHA。
- **skill 安裝**（symlink，修改 repo 內檔案即生效）：
  ```bash
  ln -s "$PWD/git-branch-workflow/skill" ~/.claude/skills/git-branch-workflow   # Claude Code：/git-branch-workflow
  ln -s "$PWD/git-branch-workflow/skill" ~/.agents/skills/git-branch-workflow   # Codex：$git-branch-workflow
  ```

### 驗證狀態

- 已完成：文件審查共六輪，v0.9.1 通過；`sim-v0.6.sh` 68 項全部通過（v0.8 時執行，v0.9 與 v0.9.1 未修改指令區塊）。
- 尚未驗證：GitLab／GitHub 平台實際的合併行為與 API／CLI 呼叫、公司 GitLab 版本與合併設定、人工解衝突、真實專案試跑、換環境接手演練（見草案第 8 節）。
- 2026-11-29 至 2026-11-30 全域試跑期間，使用者回報各專案使用無問題；檢查本機 Claude session 紀錄，期間沒有真實專案完整走過一輪流程（規則生效後的 session 大多沒有修改追蹤中的檔案），所以「真實專案試跑」與「換環境接手演練」仍列在尚未驗證，正式採用後持續觀察。
- 待決事項見草案第 9.2 節。

## bdd-acceptance

### 檔案

| 檔案 | 用途 |
|---|---|
| `bdd-acceptance-design.md` | 設計文件 v4 本文與 v5 標頭說明 |
| `bdd-acceptance-design-v5-per-case.md` | v5 修訂文件「以案例為核准與紅燈證據的單位」（第 12 版） |
| `skill/SKILL.md` | 給 Claude Code 與 Codex 的 skill：觸發條件、流程六步、規格／核准／測試規則、`ac_trace.py` 模式與參數、與 `git-branch-workflow` 銜接 |
| `templates/acceptance-spec.md` | 驗收規格模板（含八項案例展開檢查清單、人工例外申請、索取清單與 INV 範例） |
| `templates/approval.md` | 核准紀錄模板（v5 九欄位、「本版差異」、「指紋表」與 INV 範例） |
| `templates/test-manifest.md` | 測試清單模板（含 INV 範例） |
| `tools/ac_trace.py` | 核對腳本（只用 Python 3 標準函式庫；支援 `--coverage-only`、`--diff`、`--verify-chain`、`--red`、`--run`、`--run --cases`、`--run --regression`） |
| `tools/junit_runner.py` | 以 Python 標準函式庫執行 `unittest` 並輸出 JUnit XML |
| `tools/acceptance-spec.md` | 腳本自己的驗收規格（`ACT` 前綴，133 案例） |
| `tools/test-manifest.md` | 腳本自己的測試清單 |
| `tools/tests/` | 腳本自己的測試套件（267 個 unittest）與 JUnit fixtures |

### 本機設定

- **Python 執行前提**：執行 `ac_trace.py`（及 `junit_runner.py`）與受測測試時，必須以環境變數設定 `PYTHONDONTWRITEBYTECODE=1` 讓子程序繼承（POSIX 加前綴或 `export`、PowerShell 用 `$env:PYTHONDONTWRITEBYTECODE = "1"`、cmd.exe 用 `set PYTHONDONTWRITEBYTECODE=1`；不可用 `python3 -B`），避免產生 `__pycache__` 破壞乾淨檢查。
- **skill 安裝**（symlink，修改 repo 內檔案即生效）：
  ```bash
  ln -s "$PWD/bdd-acceptance/skill" ~/.claude/skills/bdd-acceptance   # Claude Code：/bdd-acceptance
  ln -s "$PWD/bdd-acceptance/skill" ~/.agents/skills/bdd-acceptance   # Codex：$bdd-acceptance
  ```

### 驗證狀態

- 已驗證：267 個 `unittest` 全數通過；`ACT` 規格 133 案例自我完整驗收（`ac_trace.py --run`）通過；`ac_trace.py --verify-chain` 核准歷史鏈通過；`template-check.py`（51 項檢查）通過；JUnit 樣本中 `pytest.xml`、`jest.xml`、`go.xml` 由真實工具產生。
- 尚未驗證：Windows 實機執行（CRLF 僅於測試以位元組轉換驗證）、真實 PHPUnit 產生的 JUnit XML（`phpunit.xml` 依 PHPUnit 13.5.1 原始碼手寫）、真實專案試跑、`SKILL.md` 壓力測試（Task 11 待執行）。
