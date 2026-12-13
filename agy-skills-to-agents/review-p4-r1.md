本輪通過，未發現阻塞問題；有一項測試保護範圍的建議。完整卸載測試因嚴格唯讀限制未重跑，交接所載結果與本輪實測分別列示。

**1. 審查版本與範圍**

- 基準 SHA：`48757047e4c7a1dbda1add082aeaeaaec5cf0a4a`
- 受審 SHA：`681acae0645368fce5c76d0640d708b4ca441017`
- 工作目錄：`/Users/eason/playground/workflow-p4`
- 依據：`/Users/eason/playground/workflow/git-branch-workflow/git-branch-workflow-draft.md:131–160`。
- `git diff --name-status <基準> <受審>` 僅列出 `uninstall.sh`、`tests/test-uninstall.sh`，符合 `/Users/eason/playground/workflow-records/agy-skills-to-agents/plan.md:126–139` 的 M4 範圍。
- `git rev-parse HEAD` 回傳受審 SHA；`git status --porcelain` 無狀態項目；兩個檔案對受審 SHA 的 `git diff --exit-code` 無差異。

**2. 結論與問題清單**

[阻塞] 無。

完成條件查核：

- **依目標路徑字串去重並保留第一筆**：`uninstall.sh:354–373` 使用字串相等比較，同步保留 agent、skill、source、target；預覽與實際卸載均讀取去重後陣列，見 `uninstall.sh:375–394`。
- **安全預檢仍涵蓋所有 agent**：路徑檢查在 `uninstall.sh:307–330`；發現不安全路徑於 `uninstall.sh:342–345` 中止，早於去重與刪除。去重沒有繞過後列 agent 的預檢。
- **測試直接檢查目標行為**：`tests/test-uninstall.sh:562–580` 檢查預覽筆數、第一個 agent、無重複 missing 訊息、實際 symlink 狀態及第三方檔案內容；`tests/test-uninstall.sh:582–626` 檢查單一 agent 與 override 分離路徑。這些案例呼叫實際安裝／卸載程式，未以 mock 取代刪除行為。
- **既有測試調整符合路徑遷移**：`tests/test-uninstall.sh:120`、`:146–148`、`:526–542` 改用 `.agents/skills`；既有第三方檔案、目錄及外部 symlink 保留斷言仍在 `tests/test-uninstall.sh:214–224`。
- **交接版本一致**：`/Users/eason/playground/workflow-records/agy-skills-to-agents/handoff-p4.md:11–12` 的受審版本與基準均符合本次指定值。

[建議] **讓真實 HOME 未變動檢查涵蓋新增 T9。**

`tests/test-uninstall.sh:544–545` 已完成 `REAL_HOME_AFTER` 比對，但新增 T9 的安裝／卸載操作在 `tests/test-uninstall.sh:554–626` 才執行。建議將最終比對移至 T9 後，讓保護涵蓋整份測試。既有 helper 仍會隔離 HOME 並清除路徑覆寫環境變數（`tests/helpers.sh:15–28`），目前沒有誤寫證據，因此不符合第二層阻塞三條件。

**3. 本輪實際驗證**

| 檢查 | 實測結果 |
|---|---|
| `/bin/bash --version` | Bash `3.2.57(1)-release` |
| `/bin/bash -n uninstall.sh` | exit 0 |
| `/bin/bash -n tests/test-uninstall.sh` | exit 0 |
| `/opt/homebrew/bin/shellcheck -S warning uninstall.sh tests/test-uninstall.sh` | exit 0，無診斷 |
| `git diff --check <基準> <受審>` | exit 0，無差異格式診斷 |
| 掃描 `uninstall.sh` 的遞迴 rm、`<<`、`declare -A`、agent 旗標 | `[]`，無符合項目 |
| 新增 T9 斷言數 | 24；總數由 123 更新為 147，見 `tests/test-uninstall.sh:628` |

另以 Python 讀取 `uninstall.sh:348–373` 的實際程式區塊，透過 `/bin/bash -c` 在記憶體內執行，未建立檔案。檢查包含空陣列、共用目標保留第一筆、不同路徑不合併，以及含空白且不相鄰的重複路徑；並比對保留下來的四組陣列資料：

```text
empty: PASS exit=0 kept=[]
shared-first: PASS exit=0 kept=[0, 1]
separate: PASS exit=0 kept=[0, 1]
nonadjacent: PASS exit=0 kept=[0, 1]
```

這是去重區塊驗證，不等同完整卸載整合測試。

**4. 未驗證項目與原因**

- 未執行 `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`：包裝器會建立、刪除日誌目錄（`tests/scan-quiet.sh:13–24`）；測試本體亦會建立 fixture 並執行實際卸載（例如 `tests/test-uninstall.sh:559–579`），違反本輪嚴格唯讀要求。
- 未重現紅燈階段。交接記載紅燈為 `143 passed, 4 failed`、完成後為 `147 passed, 0 failed`，見 `/Users/eason/playground/workflow-records/agy-skills-to-agents/handoff-p4.md:21–24`；本輪未取得原始日誌，這些數字僅視為執行者回報。
- 未執行 `tests/run-all.sh`、舊路徑清理驗證及真實 agy／codex 行為測試：前兩者分屬 M7、M5，見 `plan.md:141–158`、`:176–195`；真實 agent 行為亦列為未能在本機驗證，見 `plan.md:224–226`。
- 未查詢遠端分支，因此未獨立確認推送狀態。

**5. 試跑觀察**

系統 Git 呼叫時出現 `xcrun` 嘗試建立 `/tmp/xcrun_db-*` 快取遭拒的訊息；所用唯讀 Git 指令仍回傳 exit 0 並提供上述結果。本輪未因此要求提權，也未執行任何檔案或 Git 寫入。

審查結論：通過