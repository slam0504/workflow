# 交接紀錄：teamwork-workflow-p1-skill

- **目前狀態**：待審查（分支：`feat/teamwork-workflow-p1-skill`，最新 SHA：`52061bf145635a3a4a16d72e2c5706d4d8345a37`）
- **基準起點**：`teamwork-workflow-base-v1`（`3725f6bd3ec82e427b8abc0f9ccbd103b66f8915`）
- **相關連結**：規劃書 `teamwork-workflow-plan-v1`（`plan.md`） ｜ 票單 `teamwork-workflow-plan-v1` ｜ 審查紀錄 `review-p1-r1.md`（第 1 輪，需修正）

## 1. 已做的決定
- **工作流納管與目錄索引**：將 `teamwork-workflow/` 全部檔案（`README.md`、`teamwork-spec.md`、`skill/**`、`tests/selftest.sh`）納入版本控管，並於根目錄 `README.md` 比照 `git-branch-workflow` 補上「目錄」條目與 `## teamwork-workflow` 小節（含主要檔案、各宿主 symlink 安裝指令與驗證狀態）。
- **第 2 輪修正（解決 `review-p1-r1.md` 兩項 P2 問題）**：
  - **切換目錄前固定絕對路徑**：`invoke-claude-planner.sh`（`WORKDIR`、`REQUEST`、`CONTEXT`、`OUTPUT`）與 `invoke-codex-auditor.sh`（`WORKDIR`、`REQUEST`、`MILESTONES`、`CHECKLIST`、`OUTPUT`）於 `cd "$WORKDIR"` 及組裝 `PROMPT`/`CMD` 前，透過支援未建父目錄的 `abspath` 函式統一轉成絕對路徑；`--dry-run` 不建立輸出目錄，並完整印出正規化後路徑。
  - **非 Git 目錄 Codex 審計支援**：`invoke-codex-auditor.sh` 以 `git -C "$WORKDIR" rev-parse --is-inside-work-tree` 檢查是否為 Git work tree；若非 Git repository，自動在 `CMD` 加入 `--skip-git-repo-check`。
  - **自動化回歸測試與文件同步**：`teamwork-workflow/tests/selftest.sh` 新增「不同呼叫端目錄 + 全相對路徑 `--dry-run`／mock CLI 寫檔」及「非 Git 目錄／`git init` 目錄 `--skip-git-repo-check`」測試（42 → 64 項），同步更新根目錄 `README.md` 驗證項數。
- **變更檔案清單**（共 14 個檔案）：
  - `README.md`（修改：新增目錄索引與 `## teamwork-workflow` 小節）
  - `teamwork-workflow/README.md`（新增）
  - `teamwork-workflow/teamwork-spec.md`（新增）
  - `teamwork-workflow/skill/SKILL.md`（新增）
  - `teamwork-workflow/skill/references/artifacts.md`（新增）
  - `teamwork-workflow/skill/references/audit-checklist.md`（新增）
  - `teamwork-workflow/skill/references/roles.md`（新增）
  - `teamwork-workflow/skill/references/runtime-adapters.md`（新增）
  - `teamwork-workflow/skill/scripts/check-artifacts.sh`（新增）
  - `teamwork-workflow/skill/scripts/check-stale.sh`（新增）
  - `teamwork-workflow/skill/scripts/init-run.sh`（新增）
  - `teamwork-workflow/skill/scripts/invoke-claude-planner.sh`（新增）
  - `teamwork-workflow/skill/scripts/invoke-codex-auditor.sh`（新增）
  - `teamwork-workflow/tests/selftest.sh`（新增）

## 2. 已驗證／未驗證
- **已驗證**：
  - `bash teamwork-workflow/tests/selftest.sh` → 通過（PASS=64, FAIL=0；受測與提交內容一致，受審 SHA：`52061bf145635a3a4a16d72e2c5706d4d8345a37`）
  - `git diff --check` → 通過（無空白或換行格式錯誤）
- **未驗證**：
  - `invoke-claude-planner.sh` 與 `invoke-codex-auditor.sh` 真實非 `--dry-run` CLI 呼叫與實際專案端到端試跑 → 原因：本階段驗收僅涵蓋 `selftest.sh`（含 `--dry-run`、mock CLI 相對路徑寫檔與結構檢查）

## 3. 下一步
1. 整合者派 Codex（`codex exec -s read-only`）對 `feat/teamwork-workflow-p1-skill` 最新 SHA `52061bf145635a3a4a16d72e2c5706d4d8345a37` 進行第 2 輪審查。
2. 審查通過後依草案 4.5–4.7 合併至 `feat/teamwork-workflow`、執行整合驗證 `bash teamwork-workflow/tests/selftest.sh` 並合併回 `main`。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無額外 `.env` 或服務需求；僅需具備 `bash`（以及實際使用 planner/auditor 時需安裝 `claude`、`codex` CLI）。
