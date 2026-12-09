本輪需修正：已重現正文繞過豁免檢查，以及半形句點說明文字被誤拒的問題，均屬草案 4.4 第一層「規格未達」。

- 基準 SHA：`b6cd6a57e3e0aa2a0bce627df8181f6ca97e3f9b`
- 受審 SHA：`d69d0634a34526b1c8121d2496db2bf246230fc5`
- 已讀指定規劃書、交接紀錄及草案第 3、4 節共同規則與 4.4。本機 HEAD、兩個 `origin/*` 追蹤參照均符合指定 SHA；未連線刷新遠端。

**問題清單**

1. **[阻塞] 豁免檢查未看到被區段擷取邏輯排除的正文。**

   [check-artifacts.sh:247](/Users/eason/playground/workflow-audit-empty-p1/teamwork-workflow/skill/scripts/check-artifacts.sh:247) 僅檢查傳入的 `block`，但標題區段會跳過 fenced code block（第 331 行）；清單區段也會跳過縮排 fence，並在未縮排續行前結束（第 341–357 行）。

   以下內容最後接上 `審計結論：通過`，受審版均錯誤回傳 exit 0：

   - `- [阻塞] 無` 下一行直接寫 `缺少核心驗證`。
   - `- [阻塞] 無` 下方放入縮排的 fenced code block，內容為 `缺少核心驗證`。
   - `### [阻塞] 無` 下方放入相同 fenced code block。

   原樣擷取兩版 awk 程式，以相同輸入及 `LC_ALL=C` 比較，三例均為 **基準版 exit 1、受審版 exit 0**。這違反規劃要求「不得含後續非空白正文或縮排子項」。

   修正時應讓豁免判斷檢查原始區段的非空白續行；證據判定仍可維持不採用 fenced code 內容。請補上上述反例。

2. **[阻塞] 半形句點後的說明文字額外要求空白。**

   [check-artifacts.sh:266](/Users/eason/playground/workflow-audit-empty-p1/teamwork-workflow/skill/scripts/check-artifacts.sh:266) 對半形 `.` 使用 `[[:space:]]+`，但規劃允許空值詞後緊接句點、選填粗體及單行說明，未要求空白。

   實測以下兩例均回傳 exit 1，依規格應為 exit 0：

   ```text
   - [阻塞] None.No blocking issues
   - **[阻塞] 無.**未發現問題
   ```

   相對地，全形句號版本 `- **[阻塞] 無。**未發現問題` 回傳 exit 0。請依規格統一處理，並新增半形句點正例。

**驗證結果**

- `git diff --name-status <基準> <受審>`：僅修改允許的 `README.md`、`check-artifacts.sh`、`selftest.sh`；無越界修改。`git diff --check` 通過。
- 10 個追蹤中的 shell 腳本全部通過 `/bin/bash -n`；本機 `/bin/bash` 為 **3.2.57**。`doc-size-gate.sh --ci` 三項全部通過。
- 原樣擷取受審版 audit awk 程式，以本機 `/usr/bin/awk`、`LC_ALL=C` 在記憶體內測試：新增 **19 個案例全部符合既有斷言**。另行測試確認「需修正」不豁免、`無法／無論／無效` 不豁免、一般縮排正文與子清單不豁免。
- 新增函式未在 `[...]` 放入 UTF-8 標點，括號使用完整字串比對，未發現所指單 byte 誤判寫法。
- [selftest.sh:471](/Users/eason/playground/workflow-audit-empty-p1/teamwork-workflow/tests/selftest.sh:471) 新增 11 正例、8 反例，未刪改既有斷言；README 兩處均由 150 改為 169，數量增幅一致。但案例未涵蓋上述缺陷，覆蓋仍不足。

**未驗證項目**

- 未重跑三模式完整 `selftest.sh`、`sim-v0.6.sh`、`test-doc-size-gate.sh`：這些套件需要建立暫存檔或測試 repo，本次依唯讀審查限制未執行。交接所載 `169／90／19` 全數通過，未列為本輪獨立驗證結果。
- 本機未安裝 ShellCheck，未執行 `shellcheck -S warning`；亦未取得受審 SHA 的 CI 結果。
- 本輪 awk 測試直接使用原樣擷取的程式，未經完整 shell CLI；因此不視為完整 Bash／locale 整合驗證。

**試跑觀察**

全程未修改檔案或執行 git 寫入，工作樹維持乾淨。Git 唯讀命令出現受限的 `/tmp/xcrun_db-*` 快取警告，但 SHA 與 diff 仍成功取得。初次 heredoc 因暫存檔限制未執行，改用 `python3 -c` 後完成記憶體內查證。

審查結論：需修正