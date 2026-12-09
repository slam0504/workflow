# 規劃書：`auditor-followups`（處理 882eab9 審查剩下的 4 項建議）

- **Topic**：`auditor-followups`
- **整合分支**：`feat/auditor-followups`（整合 worktree：`../workflow-auditor-followups`）
- **起點基準**：`feat/claude-only-audit`（`882eab9`）。本 repo 依使用者 2026-12-09 決定只用這個分支，因此由它擔任草案 4.1／4.7 裡 `main` 的角色：整合分支從它開出，最後合回它。
- **規劃書版本**：`auditor-followups-plan-v1`
- **共同起點 Tag**：`auditor-followups-base-v1`（= `882eab9`，沒有共用契約要先定案）
- **審查要求**：包含測試腳本修改，必須交獨立唯讀 `claude -p` 審查，不適用免審白名單。
- **驗證指令**（在階段 worktree 根目錄執行，全部要通過）：
  1. `for s in $(git ls-files '*.sh'); do /bin/bash -n "$s" || exit 1; done`
  2. `bash teamwork-workflow/tests/selftest.sh`
  3. `/bin/bash teamwork-workflow/tests/selftest.sh`（macOS 內建 Bash 3.2）
  4. `bash git-branch-workflow/sim-v0.6.sh`
  5. `bash workflow-qa/tests/test-doc-size-gate.sh`
  6. `bash workflow-qa/doc-size-gate.sh --ci`
  本機沒有 ShellCheck；推送後由 GitHub Actions（Ubuntu `shellcheck -S warning` 與 macOS Bash 3.2）補驗。

## 階段 p1：`feat/auditor-followups-p1-tests-docs`（worktree：`../workflow-auditor-followups-p1`）

- **範圍**（只允許修改這些檔案）：
  - `teamwork-workflow/tests/selftest.sh`
  - `teamwork-workflow/skill/references/runtime-adapters.md`
  - `teamwork-workflow/teamwork-spec.md`
  - `git-branch-workflow/skill/SKILL.md`
  - `README.md`（根目錄）
- **前置階段**：無
- **共用檔案負責者**：單一階段，p1 負責上列全部檔案。
- **允許開始條件**：`auditor-followups-base-v1` 已建立並推送到 `origin`。
- **明確不改**：`invoke-claude-auditor.sh`、`invoke-claude-planner.sh`、`check-artifacts.sh` 等腳本行為；歷史草案 `git-branch-workflow/git-branch-workflow-draft-v0*.md`；`docs/superpowers/` 下的歷史設計與計畫文件。
- **完成條件**：
  1. **失敗路徑看得出原因**（`selftest.sh` 第 8c 節，約 992–1053 行）：下列 5 個 `assert_fail` 案例，除了 exit 非 0，還要比對 stderr 含有該路徑專屬的錯誤訊息（訊息字串以腳本現有內容為準，不改腳本）：
     - 空輸出 → `invoke-claude-auditor.sh` 的 `claude produced empty output`
     - 結論行無效 → `check-artifacts.sh` 的 `audit report last non-empty line must be`
     - claude 結束碼非 0 → `claude exited non-zero`
     - 找不到 claude CLI → `claude CLI not found in PATH`
     - `--confirm-round` 沒給 `--confirm-scope` → `--confirm-round requires --confirm-scope`
     既有斷言不得刪除或放寬；可以把一個 `assert_fail` 換成「exit 非 0 且 stderr 相符」的等價或更嚴格斷言。
  2. **mock 記錄 cwd**：`$MOCK_BIN/claude` 在設定環境變數（例如 `MOCK_CLAUDE_CWD_OUT`）時把 `$PWD` 寫入檔案；新增斷言確認 auditor 與 planner 的非 dry-run 呼叫都在 `--workdir` 的絕對路徑（`$ABS_REPO_DIR`）裡執行 claude，而不是呼叫端目錄。
  3. **變異檢查**（在階段 worktree 暫時修改腳本、跑 selftest、再用 `git checkout -- <檔案>` 還原，不得 commit 變異）：
     - 拿掉 `invoke-claude-auditor.sh` 的 `cd "$WORKDIR"` → 第 2 項的 auditor cwd 斷言失敗
     - 拿掉 `invoke-claude-planner.sh` 的 `cd "$WORKDIR"` → 第 2 項的 planner cwd 斷言失敗
     - 拿掉 `invoke-claude-auditor.sh` 的空輸出檢查（`if [[ ! -s "$TMP_OUT" ]]` 區塊）→ 空輸出案例的 stderr 斷言失敗
     結果（每次變異的失敗斷言名稱）寫進交接紀錄；還原後 `git status --porcelain` 須為空。
  4. **git log／git show 也能寫檔**：把 `runtime-adapters.md:40`、`teamwork-spec.md:92`、`git-branch-workflow/skill/SKILL.md:93` 的剩餘風險說明改成涵蓋 `git diff`／`git log`／`git show` 的 `--output=<file>`（`Bash(git log:*)`、`Bash(git show:*)` 同樣放行）。SKILL.md 那句「審查結束後整合者要確認階段 worktree 沒有多出檔案」保留。
  5. **版本號一致**：根目錄 `README.md` 第 10 行（teamwork-workflow 版本）與第 51 行（`teamwork-spec.md` 說明）的 `v0.2` 改成 `v0.3`，與 `teamwork-spec.md:1`、`teamwork-workflow/README.md:14` 一致。
  6. **測試總數同步**：selftest 新總數同步到根目錄 `README.md` 所有寫到 selftest 項數的地方（目前第 10 行寫 172）；`git grep -n '172'` 確認沒有漏掉。
  7. **驗證與交接**：上面 6 條驗證指令全部通過；commit 符合草案 5.1（含 `Refs: auditor-followups-plan-v1`、`Phase: auditor-followups-p1`）並推送到 `origin/feat/auditor-followups-p1-tests-docs`；交接紀錄寫到 `/Users/eason_tseng/playground/workflow-records/auditor-followups/handoff-p1.md`（模板 A）。
