本輪需修正：發現 2 項第一層硬阻塞。靜態檢查通過，但不代表完整測試或 Windows 整合驗證通過。

**審查版本與範圍**

- 基準 SHA：`8b40fafab9c9f938b4ebfffcf14d1855547f3358`
- 受審 SHA：`249d21d172bc43425dbf85adc3818d9b7c1b488b`
- 審查依據：`/Users/eason/playground/workflow/git-branch-workflow/git-branch-workflow-draft.md:131–164`
- 交接紀錄：`/Users/eason/playground/workflow-records/win-e2e-compat/handoff-p3.md`
- 實測確認：HEAD 與本機 `origin/feat/win-e2e-compat-p3-test-portability` 均等於受審 SHA；基準為其祖先，`merge-base --is-ancestor` 結束碼為 0。未連線更新遠端資訊。

**問題清單**

1. **[阻塞] Windows 分支產生的 shell wrapper 未固定使用 LF 換行。**

   位置：`tests/test_windows_p0_bdd.py:271–274`、`tests/test_swarm_research_bdd.py:266–269`、`:275–278`。

   新增分支透過 `Path.write_text(..., encoding="utf-8")` 寫入 shell wrapper，未指定換行方式。Windows 文字寫入預設會將 `\n` 轉成 `\r\n`，使 `exec ... "$@"` 尾端多出 `\r`，可能污染傳給工具的最後一個參數。

   本輪以記憶體中的 Windows 換行模型產生相同 wrapper，再透過 `/bin/sh -s -- -c 'exit 0'` 執行，結果如下：

   ```text
   Windows text newline model: b'#!/bin/sh\r\nexec /bin/bash "$@"\r\n'
   CRLF wrapper exit: 255
   stderr: b'/bin/bash: line 0: exit: 0\r: numeric argument required\n'
   LF control exit: 0
   ```

   這是本機機制重現，尚非 Windows 實機結果。請以二進位寫入等相容方式固定 LF，並於 Windows 驗證 wrapper 的參數傳遞。此問題直接影響 M7 的 Windows 可執行目標（規劃書 `plan.md:161`），屬完成條件未達的第一層阻塞。

2. **[阻塞] 修改既有斷言，超出「只改 setup、斷言不改」的授權範圍。**

   位置：`tests/test_cli_i18n_bdd.py:384–388`。

   原斷言只接受 `is_symlink()`；本輪改成也接受 `os.path.isjunction()`，擴大了通過條件。AST 比對實測：

   ```text
   Python self.assert call counts base/review: [591, 591]
   Files with changed assertion AST: ['tests/test_cli_i18n_bdd.py']
   ```

   對抗查證後，確認 Junction 有實作依據：`lib/installer-lib.sh:127–134` 在 Windows 使用 Junction。因此，這項調整具有合理用途，不能直接判定為錯誤測試；但規劃書 `plan.md:166` 明訂「只動 setup 區段，斷言一字不改」，`:267` 再次要求不改斷言，而目前裁示紀錄 `:277–278` 僅核准 P1 的另一項調整。

   請先取得此斷言調整的明確核定並更新規劃與交接紀錄，或恢復既有斷言。交接紀錄 `handoff-p3.md:18` 所稱「保留既有斷言」也須據實修正。此項依第一層「刪改既有測試／越界修改」判定阻塞。

3. **[建議] 對齊 M7 的範圍檢查指令與實際允許路徑。**

   規劃書 `plan.md:172` 只允許 `tests/`，但本輪亦修改 `teamwork-workflow/tests/test-entries.sh` 與 `test-swarm.sh`；交接紀錄 `handoff-p3.md:23` 已改用包含其他測試目錄的檢查式。

   依 `plan.md:283` 對 P3「測試 setup 與共用 helper」的較新定界，本輪未將這兩個測試檔判為生產檔越界；建議同步修正驗收指令，避免後續機械檢查與定界不一致。

**驗證結果**

本輪實際執行，且未寫入檔案：

| 檢查 | 實測結果 |
|---|---|
| 指定 SHA 差異與路徑分類 | 18 個變更檔；非測試檔清單為 `[]` |
| `git diff --check <基準> <受審>` | 通過，結束碼 0 |
| 6 個變更 Python 檔的 AST 語法解析 | 全部通過 |
| 12 個變更 shell 檔的 `/bin/bash -n` | 全部通過 |
| 全部 52 個追蹤 shell 檔的 `/bin/bash -n` | 全部通過 |
| `shellcheck -S warning`，52 個腳本 | 通過，結束碼 0 |
| `/bin/bash workflow-qa/doc-size-gate.sh --ci` | 全部列出的大小限制通過 |
| `/bin/bash workflow-qa/check-agent-neutrality.sh --ci` | 通過；檢查 11 個目標，1 個白名單豁免 |
| 載入 helper 後執行 `wf_test_python` | 回傳 `/opt/homebrew/bin/python3`；Bash 為 `3.2.57(1)-release` |
| CRLF wrapper 與 LF 對照 | CRLF 結束碼 255；LF 結束碼 0 |
| 審查前後工作樹狀態 | `git status --porcelain --untracked-files=all` 均為空 |

**未驗證項目與原因**

- **未執行 `/bin/bash tests/run-all.sh`、各 shell suite 與 Python unittest**：測試會建立暫存檔、執行安裝或建立測試用 Git repository，違反本輪嚴格唯讀限制。可見 `tests/helpers.sh:15–20`、`teamwork-workflow/tests/test-swarm.sh:64–66`、`tests/test_cli_i18n_bdd.py:359–366`。
- **未執行 Windows 實機驗證**：本輪未操作 VM；規劃書 `plan.md:177–182` 將合併後的 Windows 整合重測安排於 M8。
- **未獨立確認交接所述 6/6 完整測試及 `HELPERS_OK`**：`handoff-p3.md:22–24` 有結果摘要，但未附可追溯的原始輸出路徑。本輪不將其視為獨立重測結果。
- **未驗證即時遠端是否仍為受審 SHA**：僅讀取本機遠端追蹤參照，未執行 `fetch`。

**試跑觀察**

最初使用系統 `git` 時，工具鏈嘗試建立 `/tmp/xcrun_db-*`，遭唯讀沙箱拒絕。後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀查核，未要求寫入權限，也未執行任何 Git 寫入操作。

審查結論：需修正