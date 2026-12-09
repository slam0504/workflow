# 審查紀錄：auditor-followups-p1 第 1 輪

- **基準 SHA**：`882eab9a90de2a79d393f5f2cd7aa034eb8c4909`
- **受審 SHA**：`f0cab69cc0476722ea97c791bff66aeeaff97587`（階段 worktree 的 HEAD 等於這個 SHA，`git status --porcelain` 為空）
- **審查依據**：草案 4.4、規劃書 `auditor-followups-plan-v1` 的 p1 範圍與完成條件 1–7、交接紀錄 `handoff-p1.md`

## 審查結論與問題清單

**結論：通過。** 沒有第一層硬阻塞，也沒有第二層 `[阻塞]`。

### 逐項查證

**1. 範圍：沒有越界**
- `git diff --name-only 882eab9 f0cab69` 只列出 5 個檔：`README.md`、`git-branch-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/runtime-adapters.md`、`teamwork-workflow/teamwork-spec.md`、`teamwork-workflow/tests/selftest.sh`。
- 這 5 個檔都在規劃書的允許清單內。
- 規劃書寫明不改的檔案都沒有變動，包括 `invoke-claude-*.sh`、`check-artifacts.sh`、歷史草案和 `docs/superpowers/`。

**2. 既有斷言沒有刪除或放寬（完成條件 1）**
- 新的 helper 在 `teamwork-workflow/tests/selftest.sh:39-50`，名稱是 `assert_fail_stderr`。它檢查兩件事：結束碼不是 0（`rc -eq 0` 就判 fail），而且 stderr 含有指定字串（`grep -Fq --`）。
- 原本的 `assert_fail`（`selftest.sh:29-36`）只檢查結束碼不是 0，所以新 helper 在原條件上再多加一個條件，是更嚴格的檢查。
- 舊 helper `assert_fail`、`assert_ok` 的內容都沒改。
- 那 5 個案例只換了呼叫的 helper，其他斷言（`no partial audit output left`、`no audit output left after claude crash`、`no tmp audit output left…`）原封不動（`selftest.sh:1025,1051,1052`）。
- 5 個比對字串都在現有腳本裡找得到，而且腳本沒有被修改：

  | 案例 | selftest 位置 | 比對字串來源 |
  |---|---|---|
  | 空輸出 | `selftest.sh:1016` | `invoke-claude-auditor.sh:222` 的 `claude produced empty output` |
  | 結論行無效 | `selftest.sh:1030` | `check-artifacts.sh:151` 的 `audit report last non-empty line must be` |
  | claude 結束碼非 0 | `selftest.sh:1043` | `invoke-claude-auditor.sh:216` 的 `claude exited non-zero` |
  | 找不到 claude CLI | `selftest.sh:1054` | `invoke-claude-auditor.sh:206` 的 `claude CLI not found in PATH` |
  | 沒給 `--confirm-scope` | `selftest.sh:1063` | `invoke-claude-auditor.sh:65` 的 `--confirm-round requires --confirm-scope …` |

- 第 5 個字串開頭是 `--`，helper 用 `grep -Fq -- "$pattern"`，不會被當成 grep 的選項。
- 在 `set -euo pipefail`（`selftest.sh:2`）下，`err="$(...)" || rc=$?` 不會讓整個腳本提前結束。用到的寫法（`<<<`、`local`）Bash 3.2 都支援。

**3. 新斷言會在對應功能壞掉時失敗（完成條件 2、3）**
- mock 只在設定了 `MOCK_CLAUDE_CWD_OUT` 時才把 `$PWD` 寫進檔案（`selftest.sh:949-951`）。這個變數只在 planner 和 auditor 兩次非 dry-run 呼叫時設定，兩者各寫各的檔案（`planner-cwd.txt`、`auditor-cwd.txt`），不會互相蓋掉或讀到舊值。
- 斷言在 `selftest.sh:993` 和 `selftest.sh:1008`，內容是 `test "$(cat …)" = "$ABS_REPO_DIR"`。
  - `ABS_REPO_DIR` 用 `cd && pwd` 取得邏輯路徑（`selftest.sh:908`）。
  - 兩支腳本也一樣用 `cd && pwd` 正規化 `WORKDIR`（`invoke-claude-auditor.sh:114`、`invoke-claude-planner.sh:79`），然後在子 shell 裡 `cd "$WORKDIR"`（`auditor:212`、`planner:159`）。
  - 所以兩邊比較的都是邏輯路徑，macOS 上 `/var` 和 `/private/var` 的符號連結差異不會讓測試誤判。
  - 如果拿掉 `cd`，`$PWD` 會變成呼叫端目錄 `CALLER_DIR`，跟 `ABS_REPO_DIR` 不同，斷言就會失敗。
  - 如果 cwd 檔案沒有產生，`cat` 輸出空字串，斷言也會失敗，不會無條件通過。
- 空輸出案例：拿掉 `invoke-claude-auditor.sh:220-224` 那段檢查後，空檔案會被 `mv` 成正式輸出，接著由 `check-artifacts.sh` 報出另一種錯誤。結束碼仍然不是 0，所以舊的 `assert_fail` 會照樣通過；新的 stderr 比對則會失敗。這正是這次嚴格化要補上的缺口。
- 交接紀錄附的 `workflow-records/auditor-followups/p1-mutation.log` 和上面的推論一致：

  | 變異 | 失敗的斷言 | 摘要 |
  |---|---|---|
  | 拿掉 auditor 的 `cd` | `claude auditor runs claude inside --workdir, not caller dir` | PASS=173 FAIL=1 |
  | 拿掉 planner 的 `cd` | `claude planner runs claude inside --workdir, not caller dir` | PASS=173 FAIL=1 |
  | 拿掉空輸出檢查 | `claude auditor fails on empty output (stderr missing: claude produced empty output)` 與 `no partial audit output left` | PASS=172 FAIL=2 |

**4. 文件敘述正確（完成條件 4、5、6）**
- `runtime-adapters.md:40`、`teamwork-spec.md:92`、`git-branch-workflow/skill/SKILL.md:93` 都改成涵蓋 `git diff`、`git log`、`git show` 的 `--output=<file>`。
- 這個說法和實際放行的指令一致：`invoke-claude-auditor.sh:183` 和 `SKILL.md:87` 的 `--allowedTools` 確實都放行了 `git log` 和 `git show`。
- SKILL.md 那句「審查結束後整合者要確認階段 worktree 沒有多出檔案」有保留。
- 根目錄 `README.md` 第 10 行和第 51 行已改成 `v0.3`，和 `teamwork-spec.md:1`、`teamwork-workflow/README.md:14` 一致。`git grep -n 'v0\.2' README.md` 查不到任何結果。
- 項數：172 減掉 0（5 個斷言是替換，不是新增）再加 2，等於 174，和 `README.md:10,68` 寫的一致。`git grep -n '172'` 查不到任何結果。

**5. commit 格式（完成條件 7）**
- `f0cab69` 的 commit 訊息最後一段有 `Refs: auditor-followups-plan-v1` 和 `Phase: auditor-followups-p1`，符合草案 5.1。

### [建議]（不影響結論）
- planner 的空輸出路徑（`invoke-claude-planner.sh:163-166`）還沒有 stderr 比對斷言。這不在本輪範圍內，可以留到之後處理。

## 驗證結果（審查者自己做的唯讀查證）
- 用 `git diff`、`git log -1 --format=%B`、`git grep`、`git status`、`git rev-parse` 查了 diff、commit 訊息、殘留字串和工作樹狀態，結果都寫在上面各項。
- 讀了 `selftest.sh`、`invoke-claude-auditor.sh`、`invoke-claude-planner.sh`、`check-artifacts.sh`，對照了錯誤字串和 cwd 處理邏輯。

## 未驗證項目
- **審查者沒有實際執行任何測試**，因為審查 session 是唯讀的，不能跑測試。下面這些都以 Builder 的實測紀錄為準，我沒有重跑：
  - 6 條驗證指令：`bash -n`、selftest（`bash` 和 `/bin/bash` 3.2 各一次，交接紀錄寫 PASS=174 FAIL=0）、`sim-v0.6.sh`（90/90）、`test-doc-size-gate.sh`（19 項）、`doc-size-gate.sh --ci`。
  - 3 組變異測試（`p1-mutation.log`）。
- ShellCheck 和 macOS Bash 3.2 的 CI 結果：本機沒有 ShellCheck，要等 GitHub Actions 補驗。

## 試跑觀察
- 紀錄目錄裡已經有 `review-p1-r1.md`。我推測是整合者用 stdout 轉向建立的輸出檔，我沒有讀它的內容。
- 審查結束後，整合者應依 SKILL.md:93 確認階段 worktree 沒有多出檔案。本次審查沒有使用任何 `--output` 選項。

審查結論：通過
