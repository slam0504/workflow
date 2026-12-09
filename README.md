# workflow

AI 協作開發用的工作流程文件。每個工作流放在各自的子目錄。

## 目錄

| 子目錄 | 內容 | 狀態 |
|---|---|---|
| [`git-branch-workflow/`](git-branch-workflow/) | Git 分支與 commit 工作流：多個 session（人或 AI）用 git worktree 平行開發，並以 git 作為跨 session、換環境接手的歷程依據 | v0.9.2，2026-11-30 起正式採用（全域套用），`sim-v0.6.sh` 90 項通過 |
| [`teamwork-workflow/`](teamwork-workflow/) | 跨 AI Agent 通用的多 Agent 自主協作工作流：Claude 規劃、Codex 審查、宿主執行 | v0.2，`selftest.sh` 175 項通過 |
| [`bdd-acceptance/`](bdd-acceptance/) | BDD 規格驅動、案例指紋核准與自動化驗收追溯工作流：規格模板、核准與差異核對腳本 `ac_trace.py`、skill | v5 定稿，267 項 unittest、133 案例自我驗收、51 項模板檢查與壓力測試全數通過 |
| [`workflow-qa/`](workflow-qa/) | 跨工作流共用的品質門禁與自動化測試（核心規範檔大小上限門禁、bash 3.2 相容測試） | 已啟用，`test-doc-size-gate.sh` 19 項通過 |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | 雙平台 CI（Ubuntu `bash -n`／`shellcheck`／shell 全套測試與 `bdd-acceptance` unittest＋乾淨工作目錄檢查，以及 macOS `/bin/bash` 3.2 相容＋quiet-error 驗證） | 已啟用 |

## git-branch-workflow

### 檔案

| 檔案 | 用途 |
|---|---|
| `git-branch-workflow-draft.md` | 現行草案（v0.9.2），修訂紀錄見第 10 節 |
| `git-branch-workflow-draft-v0.*.md` | 歷史版本（v0.1–v0.9） |
| `sim-v0.6.sh` | 在暫存目錄建立 repo，模擬草案 4.5–4.9 的指令區塊（正常流程、異常情境、驗證紅旗與 `Skip-Review` 模擬）；執行方式：`bash sim-v0.6.sh` |
| `sim-v0.5.sh` | 舊版模擬腳本，結果已作廢，僅保留紀錄 |
| `trial-templates.md` | 試跑用的交接紀錄等模板（v0.9.2） |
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

- 已完成：v0.9.2（含 P0 驗證紅旗、雙層阻塞 3C、白名單 `Skip-Review` 留痕）已通過 Codex 獨立審查與整合驗證；`sim-v0.6.sh` 90 項全部通過。
- 尚未驗證：GitLab／GitHub 平台實際的合併行為與 API／CLI 呼叫、公司 GitLab 版本與合併設定、人工解衝突、真實專案試跑、換環境接手演練（見草案第 8 節）。
- 2026-11-29 至 2026-11-30 全域試跑期間，使用者回報各專案使用無問題；檢查本機 Claude session 紀錄，期間沒有真實專案完整走過一輪流程（規則生效後的 session 大多沒有修改追蹤中的檔案），所以「真實專案試跑」與「換環境接手演練」仍列在尚未驗證，正式採用後持續觀察。
- 待決事項見草案第 9.2 節。

## teamwork-workflow

### 檔案

| 檔案 | 用途 |
|---|---|
| `README.md` | 工作流簡介、目錄結構與各宿主 skill 安裝方式 |
| `teamwork-spec.md` | 跨 Agent 通用規格書（v0.2 — Agent-Agnostic） |
| `skill/SKILL.md` | Skill 入口：宿主中立 SOP、角色矩陣與狀態流轉 |
| `skill/references/*.md` | 宿主能力與模型映射（`runtime-adapters.md`）、角色模板（`roles.md`）、交接檔格式（`artifacts.md`）、審計清單（`audit-checklist.md`） |
| `skill/scripts/*.sh` | 執行與檢查腳本（`init-run.sh`、`invoke-claude-planner.sh`、`invoke-codex-auditor.sh`、`check-artifacts.sh`、`check-stale.sh`） |
| `tests/selftest.sh` | 自動化驗收測試腳本；執行方式：`bash teamwork-workflow/tests/selftest.sh` |

### 本機設定

- **分工**：任意具 Shell 能力的宿主 AI Agent（AGY、Claude Code、Codex、Cursor、OpenCode 等）執行總控、編排、探索與實作；規劃固定呼叫 Claude Code CLI（唯讀 `plan` 模式），審計固定呼叫 Codex CLI（`codex exec -s read-only -o`）。
- **skill 安裝**（symlink，修改 repo 內檔案即生效）：
  ```bash
  ln -s "$PWD/teamwork-workflow/skill" ~/.gemini/config/skills/teamwork-workflow   # Antigravity (AGY)
  ln -s "$PWD/teamwork-workflow/skill" ~/.claude/skills/teamwork-workflow          # Claude Code：/teamwork-workflow
  ln -s "$PWD/teamwork-workflow/skill" ~/.agents/skills/teamwork-workflow          # Codex：$teamwork-workflow
  ```

### 驗證狀態

- 已完成：`bash teamwork-workflow/tests/selftest.sh` 175 項全部通過（含 P0 護欄與三項契約變更檢核）。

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

- 已驗證：267 個 `unittest` 全數通過；`ACT` 規格 133 案例自我完整驗收（`ac_trace.py --run`）通過；`ac_trace.py --verify-chain` 核准歷史鏈通過；`template-check.py`（51 項檢查）通過；`SKILL.md` 壓力測試（Task 11：`pressure-check.py` 7 過 0 敗、2A 裸核准拒收防竄改、2B 零引導全流程 7 過 0 敗、設計 6.8 五項程序審查情境 5/5 命中）通過；JUnit 樣本中 `pytest.xml`、`jest.xml`、`go.xml` 由真實工具產生。
- 尚未驗證：Windows 實機執行（CRLF 僅於測試以位元組轉換驗證）、真實 PHPUnit 產生的 JUnit XML（`phpunit.xml` 依 PHPUnit 13.5.1 原始碼手寫）、真實專案試跑。

## workflow-qa 與 CI

### 檔案

| 檔案 | 用途 |
|---|---|
| `workflow-qa/README.md` | 門禁用途、設定檔格式、`pre-commit` hook 安裝方式與驗證指令說明 |
| `workflow-qa/doc-size-gate.sh` | 核心規範檔大小上限門禁（支援 `--staged` 預提交防自肥比對與 `--ci` 禁 symlink 檢查） |
| `workflow-qa/doc-size-limits.conf` | 核心規範檔位元組上限設定（`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/teamwork-spec.md`、`git-branch-workflow/skill/SKILL.md`、`bdd-acceptance/skill/SKILL.md`） |
| `workflow-qa/tests/test-doc-size-gate.sh` | 隔離暫存 repo 行為測試（涵蓋正常通過、超限攔截、超限縮小放行、同 commit 改上限不採計、symlink 拒絕、12 位數溢位與非法值檢查） |
| `.github/workflows/ci.yml` | 雙平台 GitHub Actions CI：Ubuntu（`bash -n`、`shellcheck -S warning`、shell 測試、`doc-size-gate.sh --ci`、`bdd-acceptance` unittest 與乾淨工作目錄檢查）與 macOS（`/bin/bash` 3.2 版本守衛與 quiet-error 掃描） |

### 驗證與執行方式

```bash
for f in workflow-qa/doc-size-gate.sh workflow-qa/tests/test-doc-size-gate.sh; do /bin/bash -n "$f"; done
/bin/bash workflow-qa/tests/test-doc-size-gate.sh
/bin/bash workflow-qa/doc-size-gate.sh --ci
```
