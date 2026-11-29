# 試跑紀錄

- 2026-11-30｜整合者｜4.1｜規劃書放在 `workflow-records`（草案 9.1 第 1 點允許專案自訂），所以 4.1 的「在整合分支 commit 規劃書」沒有照抄；`gbw-adopt-plan-v1` 標在紀錄分支的規劃書 commit，`gbw-adopt-base-v1` 標在 `feat/gbw-adopt` 起點（等於 main）。Codex 審查也提出此差異，建議記為流程觀察。
- 2026-11-30｜階段執行者／整合者｜5.1、5.2、5.3｜commit 格式沒有提到 `Co-Authored-By` 這類工具規定的 trailer；本次放在既有 trailer 之後、同一段，`%(trailers:key=...)` 解析正常。
- 2026-11-30｜整合者｜4.7 步驟 1｜`main` 在 4.6 之後沒有更新時，1a 的 merge 顯示 Already up to date，受測版本就是 4.6 的驗證 commit，tree 相同的驗證又做一次並多一個 `chore(verify)` commit；單一階段的小改動在 `main` 上會多出兩個驗證 commit 加一個 merge commit。目前照草案執行，是否簡化由人決定。
- 2026-11-30｜審查者（Codex）｜4.4｜`-s read-only` 下 Codex 無法執行會建立暫存檔的測試（模擬腳本、install 測試），驗證指令只能列為未驗證，只做語法檢查與差異比對；macOS 另會出現 `/tmp/xcrun_db-*` 寫入被拒的訊息，不影響結果。
- 2026-11-30｜整合者｜環境｜本機沒有設定 git `user.name`／`user.email`，commit 身分由 git 依主機名稱自動產生（與這台機器既有 commit 相同），未更改。
- 2026-11-30｜階段執行者｜8.1 環境準備時間｜文件類 repo，不需要安裝相依套件，準備時間約 0。
- 2026-11-30｜整合者｜4.6、4.7｜`<驗證指令>` 規劃為 `bash git-branch-workflow/sim-v0.6.sh`，實際執行時接成 `| tail -n 1 | grep -qx '結果：68 過 0 敗…'`，以結果行判定；腳本本身失敗時也會回傳非 0，兩者等價，但與規劃書字面不同。
