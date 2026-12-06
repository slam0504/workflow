# 試跑紀錄

- 2026-11-30｜整合者｜4.1｜規劃書放在 `workflow-records`（草案 9.1 第 1 點允許專案自訂），所以 4.1 的「在整合分支 commit 規劃書」沒有照抄；`gbw-adopt-plan-v1` 標在紀錄分支的規劃書 commit，`gbw-adopt-base-v1` 標在 `feat/gbw-adopt` 起點（等於 main）。Codex 審查也提出此差異，建議記為流程觀察。
- 2026-11-30｜階段執行者／整合者｜5.1、5.2、5.3｜commit 格式沒有提到 `Co-Authored-By` 這類工具規定的 trailer；本次放在既有 trailer 之後、同一段，`%(trailers:key=...)` 解析正常。
- 2026-11-30｜整合者｜4.7 步驟 1｜`main` 在 4.6 之後沒有更新時，1a 的 merge 顯示 Already up to date，受測版本就是 4.6 的驗證 commit，tree 相同的驗證又做一次並多一個 `chore(verify)` commit；單一階段的小改動在 `main` 上會多出兩個驗證 commit 加一個 merge commit。目前照草案執行，是否簡化由人決定。
- 2026-11-30｜審查者（Codex）｜4.4｜`-s read-only` 下 Codex 無法執行會建立暫存檔的測試（模擬腳本、install 測試），驗證指令只能列為未驗證，只做語法檢查與差異比對；macOS 另會出現 `/tmp/xcrun_db-*` 寫入被拒的訊息，不影響結果。
- 2026-11-30｜整合者｜環境｜本機沒有設定 git `user.name`／`user.email`，commit 身分由 git 依主機名稱自動產生（與這台機器既有 commit 相同），未更改。
- 2026-11-30｜階段執行者｜8.1 環境準備時間｜文件類 repo，不需要安裝相依套件，準備時間約 0。
- 2026-11-30｜整合者｜4.6、4.7｜`<驗證指令>` 規劃為 `bash git-branch-workflow/sim-v0.6.sh`，實際執行時接成 `| tail -n 1 | grep -qx '結果：68 過 0 敗…'`，以結果行判定；腳本本身失敗時也會回傳非 0，兩者等價，但與規劃書字面不同。
- 2026-12-03｜審查者（Codex，整合者轉記）｜4.4｜gbw-trailer-check p1 第 1 輪：Codex 在 `-s read-only` 下執行 `sim-v0.6.sh`，`mktemp` 失敗後 `W` 為空，`rm -rf "$W"/*` 指向根目錄項目，出現大量權限拒絕後中止（rc 130）；唯讀沙箱擋下才沒有實際刪除。屬既有腳本問題，不在本 topic 範圍。建議修正腳本（`mktemp` 失敗即退出、`rm` 前確認 `W` 非空），並在修正前不要讓審查者在唯讀環境執行它。
- 2026-12-03｜整合者｜4.1、4.4｜gbw-trailer-check 規劃書指定的核對指令被 Codex r1 指出漏擋矛盾重複值，屬規劃書本身的問題（階段執行者照抄）；規劃書改為 v2 並打 `gbw-trailer-check-plan-v2`，再派新的 subagent 修正。
- 2026-12-03｜整合者｜4.5（skill 6.2 新核對首次實用）｜gbw-trailer-check p1 的 squash 訊息在 4.5 步驟 2 前先跑新核對區塊，通過後才 squash；commit 後 `%(trailers:key=Reviewed-SHA,valueonly)` 讀回 `9bd0ed4…`，與審查紀錄一致。4.6、4.7 步驟 1 照草案執行（4.7 1a 為 Already up to date，同 2026-11-30 觀察），腳本存於 `gbw-trailer-check/scripts/`。
- 2026-12-03｜整合者｜4.7 步驟 2、3｜使用者核准合併、先不清理（原話：「依你提供的審查與測試結果，可以進入 4.7 步驟 2、3……任一核對失敗就停止。分支清理另依 4.8 核對；這次合併不一併授權替代核對或刪除。」）。步驟 2 另加核對 `Main-Base` 等於 `2ad1a2b`，本機 `--no-ff` 合併並推送，`main` 為 `3725f6b`（`^1=2ad1a2b`、`^2=4414df2`）。4.8 清理未執行：階段分支 `feat/gbw-trailer-check-p1-skill`（`../workflow-trailer-p1`）、整合分支 `feat/gbw-trailer-check`（`../workflow-int-trailer`）保留。草案 5.2 是否補同一條規則仍待使用者決定。
- 2026-12-05｜整合者｜skill 第 4 節（派工）｜bdd-acceptance p1 工作量大（53 個驗收案例、兩支腳本），經使用者同意改為在同一個 p1 分支與 worktree 上依序每個 Task 派一個新的 subagent（同一時間只有一個執行者），每次交接記錄目前 SHA、已完成項目與待處理問題；Codex 仍審查整個階段。與 skill「每個階段派一個 subagent」不同，觀察是否需要修訂 skill。
- 2026-12-06｜階段執行者（整合者轉記）｜8.1 環境準備時間｜bdd-acceptance p1 Task 1：worktree 建立約 0.04 秒；S11 樣本產生工具安裝 venv＋pytest 約 21 秒、npm（jest＋jest-junit）約 73 秒、gotestsum 約 11 秒（裝在 `.scratch/junit-samples/`，不 commit）；37 個測試約 26–31 秒。
- 2026-12-06｜階段執行者（整合者轉記）｜Global Constraints（bdd-acceptance）｜repo 沒有 `.gitignore`，`.git/info/exclude` 只排除 `.scratch/`；在受測 worktree 執行 unittest 會產生未追蹤的 `tests/__pycache__`，之後 `ac_trace.py --run` 的乾淨檢查會判定為非正式證據。Task 1 以 `PYTHONDONTWRITEBYTECODE=1` 避開；處理方式待使用者決定。
- 2026-12-06｜整合者｜skill 第 4 節（派工 prompt）｜p1 Task 2 派工時把使用者「執行前 worktree 須乾淨、不自動清理」寫成「發現既有 `__pycache__` 就停止」，執行者因 `.scratch/`（已被 `.git/info/exclude` 排除）內的 venv 快取而停止。整合者澄清停止條件為 `.scratch/` 以外出現快取或 `git status --porcelain --untracked-files=all` 不為空，續行。教訓：派工轉述使用者規則時保留原判定標準，不要改寫成更寬的條件。
- 2026-12-06｜整合者｜bdd-acceptance 整合者閘門｜Task 2 執行者回報對照表只有一處「缺」；整合者抽查另發現 ACT_S08_6 的「trailer 被空行隔開」測試實際讀得到 `Reviewed-SHA`（空行插在 `Phase` 與 `Reviewed-SHA` 之間，git 只認最後一段），與 `phase_missing` 情境相同。執行者自評的對照表不足以通過閘門，另派唯讀審查逐案例核對。
- 2026-12-07｜審查者（Codex，整合者轉記）｜4.4｜teamwork-workflow p1 第 1–2 輪：`-s read-only` 沙盒阻擋 `selftest.sh` 建立 `mktemp` 暫存目錄與 Bash heredoc 暫存檔，完整功能測試列為未驗證；第 2 輪另以記憶體內 Python 驗證腳本原文的 `abspath` 與命令組裝分支作為補充證據。
- 2026-12-07｜整合者｜4.7 步驟 3｜teamwork-workflow 合併回 `main` 時，主工作樹因其他工具留下未追蹤的 `.agent/` 目錄被 `test -z "$(git status --porcelain)"` 核對擋下；停止並詢問使用者後，將 `.agent/` 加入本機 `.git/info/exclude`（保留檔案內容），重跑 4.7 步驟 2–3 順利合併推送（`a5ee28b`）。
