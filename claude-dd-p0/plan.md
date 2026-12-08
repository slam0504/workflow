# 規劃書：`claude-dd-p0`（P0 9 項借鑑 + 3 項有條件契約變更）

- **Topic**：`claude-dd-p0`
- **整合分支**：`feat/claude-dd-p0`（整合 worktree：`../workflow-int-p0`）
- **起點基準**：`main`（`9cdfd7d`）
- **規劃書版本**：`claude-dd-p0-plan-v1`
- **共同起點 Tag**：`claude-dd-p0-base-v1`
- **紀錄位置**：`../workflow-records/claude-dd-p0/`（`workflow-records` 分支）
- **依據報告**：`claude-dd-analysis-report.md`（使用者已確認：採既有兩目錄 + `workflow-qa/` + `.github/workflows/`；啟動 P0 9 項；允許 3 項契約變更採「有條件放寬＋硬底線」）

---

## 一、共用契約與跨階段約束（4.2）

1. **目錄職責邊界（零重疊）**：
   - `p1` 僅改動 `teamwork-workflow/**`
   - `p2` 僅改動 `git-branch-workflow/**`
   - `p3` 僅改動 `workflow-qa/**`、`.github/workflows/ci.yml`、根目錄 `README.md`
2. **宿主中立與 Bash 3.2 相容**：
   - `teamwork-workflow/skill/SKILL.md` 不可硬編碼宿主專用名詞（`invoke_subagent`、`ask_question`、`flash_lite`、`EnterPlanMode`、`ExitPlanMode`、`AskUserQuestion`、`PreToolUse`、`Workflow`、`sonnet`、`opus`、`haiku`）。
   - 所有 `.sh` 腳本必須通過 `/bin/bash`（macOS bash 3.2.57）執行且 `bash -n` 通過、無 bash 4+ 語法（如 `declare -A`、`${var,,}`、`mapfile`）、不產生 bash 3.2 quiet-error。
3. **共用文件大小上限（`workflow-qa/doc-size-limits.conf` 契約值）**：
   - `teamwork-workflow/skill/SKILL.md`: `16000` bytes
   - `teamwork-workflow/teamwork-spec.md`: `24000` bytes
   - `git-branch-workflow/skill/SKILL.md`: `20000` bytes
   - `p1` 與 `p2` 修改後之上述檔案位元組數必須低於此上限。
4. **3 項契約變更護欄（有條件放寬＋硬底線）**：
   - **變更 1（純文件／微改動免審 `SKIP` 留痕）**：
     - 白名單：僅限純文件、註解、無邏輯設定檔或已被機械檢查完全覆蓋之微改動；**排除**任何程式碼／腳本／測試變更及引用他處行號／函式／指令語意之規範檔；**禁止**以「改動行數少」跳過程式碼審查。
     - `teamwork-workflow`：寫 `<run-dir>/audit-m<N>-skip.md`（含理由、變更檔清單、自核輸出），`progress.md` 記 `skipped-audit`；**Final Success Audit 不可免除**；`check-artifacts.sh skip <file>` 強制拒絕缺理由或含程式碼副檔名之 skip 檔。
     - `git-branch-workflow`：寫 `workflow-records/<topic>/skip-p<N>.md`，4.5 squash commit 使用 `Skip-Review: <階段> <理由>` 與 `Skip-Reviewed-SHA: <SHA>`，嚴禁偽造或代填 `Reviewed-SHA`。
   - **變更 2（實作後審計雙層阻塞＋重大三條件＋確認輪 `3C`）**：
     - 第一層（無條件硬阻塞）：自動化驗證／測試失敗、規格／AC 未達、假測試／過度 mock／刪改既有測試、越界修改、未實作 stub、安全／權限／資料損毀缺陷 → 一律 `需修正`。
     - 第二層（非驗證失敗類發現）：同時符合「常走的路（或金額／權限／刪資料）＋照做會壞／錯／跳過使用者決定＋錯了不報錯且後續自動化關卡抓不到」才列 `[阻塞]`，其餘歸 `[建議]`。
     - 確認輪 `3C`：連續第 3 輪修正後仍未過且**已無第一層硬阻塞**時，使用者可選進入單次確認輪 `3C`（僅審第 3 輪修正 diff；範圍外非硬阻塞邊角發現不擋結論；若引入第一層硬阻塞仍必判 `需修正`）。`git-branch-workflow` 4.4 確認輪通過後仍須對齊最新 `Reviewed-SHA`。
   - **變更 3（Phase 1 規劃第 3 輪／未跑成允許使用者明示「不審直接交」）**：
     - Claude Planner 失敗仍必停止上報。
     - 規劃預審（Plan Audit）第 3 輪／確認輪仍未過或預審 CLI 未跑成時，由使用者三選一（修訂重審／停下／明示「不審直接交」）；若選「不審直接交」，須在 `milestones.md` 與 `progress.md` 明確標註 `Plan-Audit-Status: unreviewed (user-override)` 並列出未解除風險，絕不可由 Agent 自行決定，且不得偽造 Phase 2 `audit-*.md` 通過。

---

## 二、階段拆解（4.1 必備欄位）

### 階段 p1：`feat/claude-dd-p0-p1-teamwork`（worktree：`../workflow-p0-p1`）
- **範圍**：`teamwork-workflow/teamwork-spec.md`、`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/{audit-checklist.md,roles.md,artifacts.md}`、`teamwork-workflow/skill/scripts/{invoke-claude-planner.sh,invoke-codex-auditor.sh,check-artifacts.sh}`、`teamwork-workflow/tests/selftest.sh`
- **前置階段**：無
- **共用檔案負責者**：無重疊（僅改動 `teamwork-workflow/**`）
- **允許開始條件**：`claude-dd-p0-base-v1` 已建立並推送
- **完成條件（BDD → TDD）**：
  1. P0-1：`audit-checklist.md` 納入假綠三問、假紅、mock 承重支、`git stash -u` 紅旗。
  2. P0-2：`artifacts.md` 與 `roles.md` 定義純事實審查包（`review-pack.md`，末尾哨兵 `<<<審查包結束>>>`）與規劃預審重大三條件；`check-artifacts.sh review-pack <file>` 驗收正反例（完整通過、截斷／缺哨兵失敗）。
  3. P0-3：`roles.md` 與 `audit-checklist.md` 納入強制讀檔舉證（`路徑:行` 或命令證據）與「預設批評可能是錯的、不表決」對抗查證；`check-artifacts.sh audit` 或對應檢查有負向測試驗證缺證據情境。
  4. P0-4：`invoke-claude-planner.sh` prompt 加入高風險獨立切片（金流／權限／批次刪資料）與半號插隊（如 `M2.5`）必補子任務約束；`check-artifacts.sh milestones` 檢核子任務條目完整性；`selftest.sh` 以 mock `claude` 擷取 prompt 本文斷言上述約束並測缺子任務負向失敗。
  5. P0-5 / P0-6：`roles.md` 納入路徑傳遞＋總行數＋結尾哨兵＋分段讀檔（宿主中立表述），以及 Subagent 精簡回報（1 行結論＋≤5 行事實、長 log 存檔）與顯式指路。
  6. P0-7：`teamwork-spec.md` 與 `SKILL.md` 納入任務分級（簡單／中等／複雜）與小任務合併里程碑批次送審。
  7. 契約變更 1、2、3：完整落地至規格、SOP、`check-artifacts.sh`（新增 `skip` 類型拒絕缺理由或含程式碼檔；區分 `Plan-Audit-Status: unreviewed (user-override)`）、`invoke-codex-auditor.sh`（新增 `--confirm-round` 支援與 dry-run／prompt 測試）。
  8. 驗證通過：`/bin/bash teamwork-workflow/tests/selftest.sh` 全數通過（含上述所有新增正／負向測試與 `SKILL.md` 宿主中立／大小低於 16000 bytes）。

### 階段 p2：`feat/claude-dd-p0-p2-gbw`（worktree：`../workflow-p0-p2`）
- **範圍**：`git-branch-workflow/git-branch-workflow-draft.md`、`git-branch-workflow/skill/SKILL.md`、`git-branch-workflow/trial-templates.md`、`git-branch-workflow/sim-v0.6.sh`
- **前置階段**：無
- **共用檔案負責者**：無重疊（僅改動 `git-branch-workflow/**`）
- **允許開始條件**：`claude-dd-p0-base-v1` 已建立並推送
- **完成條件（BDD → TDD）**：
  1. 草案升版至 v0.9.2（第 10 節完整記錄本批修訂內容）。
  2. P0-1：4.6 納入假綠／假紅／mock 承重支與 `git stash -u` 驗證紅旗；`sim-v0.6.sh` 新增情境驗證「驗證失敗或未追蹤檔干擾時不建立 `chore(verify)`」。
  3. P0-2 / P0-3 / P0-4 / P0-6 / P0-7：4.1 納入規劃審查包與高風險獨立階段切片、4.4 納入舉證與對抗查證、`trial-templates.md` 與 `skill/SKILL.md` 納入精簡交接回報格式與單階段 `p1` 批次送審。
  4. 契約變更 1：定義白名單純文件／微改動 `Skip-Review`＋`Skip-Reviewed-SHA` trailer（與 `Reviewed-SHA` 嚴格區分，禁偽造），記錄於 `workflow-records/<topic>/skip-p<N>.md`；`sim-v0.6.sh` 新增情境驗證 `Skip-Review`＋`Skip-Reviewed-SHA` 核對與防止空行拆斷／偽造 `Reviewed-SHA` 失敗。
  5. 契約變更 2：4.4 納入雙層阻塞（第一層硬阻塞必重審，第二層非驗證失敗套用重大三條件）與單次確認輪 `3C`（通過後仍須對齊最新 `Reviewed-SHA`）。
  6. 驗證通過：`/bin/bash git-branch-workflow/sim-v0.6.sh` 全數通過（同步更新 `EXPECTED`），且 `git-branch-workflow/skill/SKILL.md` 低於 20000 bytes。

### 階段 p3：`feat/claude-dd-p0-p3-qa-ci`（worktree：`../workflow-p0-p3`）
- **範圍**：`workflow-qa/README.md`、`workflow-qa/doc-size-gate.sh`、`workflow-qa/doc-size-limits.conf`、`workflow-qa/tests/test-doc-size-gate.sh`、`.github/workflows/ci.yml`、`README.md`
- **前置階段**：無
- **共用檔案負責者**：根目錄 `README.md` 專屬由 `p3` 負責
- **允許開始條件**：`claude-dd-p0-base-v1` 已建立並推送
- **完成條件（BDD → TDD）**：
  1. P0-8（`workflow-qa/`）：實作純 bash 3.2 相容 `doc-size-gate.sh` 與設定檔 `doc-size-limits.conf`（`teamwork-workflow/skill/SKILL.md=16000`、`teamwork-workflow/teamwork-spec.md=24000`、`git-branch-workflow/skill/SKILL.md=20000`），具備 `HEAD` 優先防同 commit 自肥基準、12 位整數長度檢查防 bash 3.2 溢位、`--ci` 模式 symlink 置換拒絕與越界增長阻擋／超限縮小放行。
  2. P0-8 自測：`workflow-qa/tests/test-doc-size-gate.sh` 涵蓋 5 類正／負向情境（正常大小通過、超出上限變大失敗、已超限但縮小通過、同 commit 調高上限不採計、CI 模式 symlink 置換失敗）＋ 12 位溢位負向測試，於 `/bin/bash` 3.2 全通過。
  3. P0-9（`.github/workflows/ci.yml`）：配置 Ubuntu job（`bash -n`、`shellcheck -S warning` 覆蓋所有腳本、`doc-size-gate.sh --ci`、`selftest.sh`、`sim-v0.6.sh`、`test-doc-size-gate.sh`）與 macOS job（強制驗證 `/bin/bash` 為 3.2、跑全套測試並掃描 quiet-error 字樣）。
  4. 根目錄 `README.md` 補登 `workflow-qa/` 與 `.github/workflows/ci.yml` 目錄說明與驗證指令。
  5. 驗證通過：`/bin/bash workflow-qa/tests/test-doc-size-gate.sh` 與 `/bin/bash workflow-qa/doc-size-gate.sh --ci` 全通過，且所有 `.sh` 通過 `bash -n`。

---

## 三、整合驗證指令（4.6 / 4.7）

```bash
/bin/bash -n teamwork-workflow/skill/scripts/*.sh teamwork-workflow/tests/selftest.sh git-branch-workflow/sim-v0.6.sh workflow-qa/doc-size-gate.sh workflow-qa/tests/test-doc-size-gate.sh \
  && /bin/bash teamwork-workflow/tests/selftest.sh \
  && /bin/bash git-branch-workflow/sim-v0.6.sh \
  && /bin/bash workflow-qa/tests/test-doc-size-gate.sh \
  && /bin/bash workflow-qa/doc-size-gate.sh --ci
```
（註：本機未安裝 `shellcheck`，將於驗證紀錄中如實列為本機未驗證項目、由 GitHub Actions Ubuntu CI 承接。）
