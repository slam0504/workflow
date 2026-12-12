# Handoff: swarm-research-p1

- **分支**：`feat/swarm-research-p1-impl`
- **最新 Commit SHA**：`60ec4ab945d86ee26a43aeb49183782e8061bd6e`
- **工作樹狀態**：`git status --porcelain --untracked-files=all` 為空

## r1 審查修正摘要（Commit `60ec4ab`）
- **修正 `teamwork-workflow/skill/scripts/invoke-swarm.sh` 兩欄解析（`parse_tasks_plaintext`）**：移除 `pipe_count -eq 1` 分支對 `c1` 的路徑字元攔截 `case "$c1"`，使兩欄格式嚴格依 `<goal> | <scope>` 解析並自動編號（如 `src/auth | src/auth` 解析為 `goal=src/auth`、`scope=src/auth`），同時保留三欄與 JSON `id` 之 `[A-Za-z0-9_-]` 檢查。
- **強化 `tests/test_swarm_research_bdd.py`**：
  - `SWARM_S01_3`：將非法 ID fixture 改為三欄 `../evil | Escape | src/` 與 `a/b | Slash | src/`，並補上兩欄無空白路徑目標 `src/auth | src/auth` 於 `--dry-run` 下解析成功（exit `0`）之斷言。
  - `SWARM_S04_2`：補充驗證 Planner prompt 含 `str(valid_syn.resolve())` 與 `f"({expected_lines} 行)"`。
- **同步更新 `teamwork-workflow/tests/test-swarm.sh`**：非法 ID 案例改為三欄格式並新增兩欄 `src/auth | src/auth` `--dry-run` 解析成功案例（70 passed, 0 failed）。
- **補齊交接清單**：完整列出基準至 `HEAD` 共 14 個變更檔案。

## 變更檔案清單（14 個檔案）
- 新增：`docs/acceptance/swarm-research.tests.md`
- 新增：`teamwork-workflow/skill/scripts/invoke-swarm.sh`（`+x`）
- 新增：`teamwork-workflow/tests/test-swarm.sh`（`+x`）
- 新增：`tests/test_swarm_research_bdd.py`
- 修改：`locales/en.sh`、`locales/zh-TW.sh`
- 修改：`teamwork-workflow/skill/scripts/invoke-planner.sh`、`teamwork-workflow/skill/scripts/check-artifacts.sh`
- 修改：`teamwork-workflow/README.md`、`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/teamwork-spec.md`、`teamwork-workflow/skill/references/artifacts.md`
- 修改：`teamwork-workflow/tests/selftest.sh`、`tests/run-all.sh`

## 驗證指令與結果摘要
1. `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --spec docs/acceptance/swarm-research.md --approval /Users/eason/playground/workflow-records/swarm-research/acceptance-approval-v1.md --manifest docs/acceptance/swarm-research.tests.md --tests tests --red-evidence /Users/eason/playground/workflow-records/swarm-research/red-p1.md --cmd "PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_swarm_research_bdd.py tests" --report /Users/eason/playground/workflow-records/swarm-research/acceptance-run-p1-r2.md`
   - 結束碼：`0`
   - 結論：`通過`（11/11 案例通過、0 失敗、紅燈證據無差異）
   - 驗收報告：`/Users/eason/playground/workflow-records/swarm-research/acceptance-run-p1-r2.md`
2. `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/run-all.sh`
   - 結束碼：`0`
   - 結果：`bash -n`（52 scripts）、20 個 shell 測試套件（含 `test-swarm.sh` 70/70）、2 項品質門禁（`SKILL.md` 13790 <= 16000 bytes、`teamwork-spec.md` 15267 <= 24000 bytes、`artifacts.md` 6982 <= 8000 bytes）、Python unittest（267 tests OK；66 tests OK with `skipped=1`，含 `test_swarm_research_bdd.py` 11/11 通過）與乾淨工作樹檢查皆通過；`run-all.sh` 步驟 2 因預設 PATH 未含 Homebrew 而略過 `shellcheck`，另已以 `/opt/homebrew/bin` PATH 實測 `shellcheck -S warning`（`invoke-swarm.sh`、`test-swarm.sh`）及 `SWARM_S05_2` 通過（exit `0`）。
