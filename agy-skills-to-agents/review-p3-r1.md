本輪審查通過，未發現阻塞問題；有一項測試補強建議。結論涵蓋指定差異、靜態檢查與唯讀實測，完整安裝測試未重跑。

1. **審查範圍與版本**

   - 基準 SHA：`6e45a7ae454d777f96a57b35c1d376ec8df6ea08`
   - 受審 SHA：`1ecb3d5690e64dc7cc7eb31c09807e1516ffbc04`
   - 工作目錄：`/Users/eason/playground/workflow-p3`
   - 依據：草案第 4.4 節、規劃書 M3，以及指定交接紀錄。
   - 實測 `git rev-parse HEAD` 與本機遠端追蹤階段分支，均輸出受審 SHA。未執行 fetch，故未確認伺服器即時分支狀態。

2. **審查結論與問題清單**

   **[阻塞] 無。**

   已核對的通過事項：

   - **修改範圍符合 M3。** `git diff --numstat <基準> <受審>` 僅列出 `install.sh`、`lib/installer-lib.sh`、兩份 locale、`tests/test-installer.sh`、`tests/test_cli_i18n_bdd.py`，符合 `/Users/eason/playground/workflow-records/agy-skills-to-agents/plan.md:117` 的允許清單。
   - **清理時序符合契約。** 所有新連結成功後才處理設定檔；設定寫入失敗會退出，清理呼叫在其後，而且只對包含 agy 的選取生效。證據：`install.sh:1429–1450`。dry-run 使用獨立預覽呼叫，證據：`install.sh:1399–1401`。
   - **清理對象有限制。** 必須先通過舊目錄狀態檢查、目錄包含關係檢查、連結檢查與 `wf_symlink_state == ok`，才會移除；dry-run 不進入移除分支。證據：`lib/installer-lib.sh:360–425`。移除使用 `rm -f`，失敗才退回 `rmdir`，證據：`lib/installer-lib.sh:142–150`。
   - **既有測試斷言未被刪除或放寬。** 測試差異唯一刪除行是原本的 `wf_test_summary 231`，新增案例後改為 `295`。證據：指定 SHA 間的 `git diff -- tests/test-installer.sh`；新總數位於 `tests/test-installer.sh:916`。
   - **新增案例實際檢查檔案系統結果。** 包含舊連結移除、第三方保留、dry-run、等價 override、全部 skills、預檢失敗、非 agy 與不安全 symlink 路徑；未以 mock 取代清理行為。證據：`tests/test-installer.sh:732–914`、`tests/test_cli_i18n_bdd.py:540–564`。

   **[建議] 補上「預檢通過、實際寫入失敗」時保留舊連結的回歸測試。**

   現有失敗案例在新路徑先放入衝突檔，因此驗證的是預檢拒絕，尚未涵蓋後續新連結或設定檔寫入失敗。證據：`tests/test-installer.sh:845–858`。目前程式在這兩處失敗都會先退出，靜態未見時序缺陷，因此此項不構成阻塞。證據：`install.sh:1431`、`install.sh:1442`、`install.sh:1450`。

3. **本輪驗證結果**

   | 檢查／實測 | 結果 |
   |---|---|
   | `/bin/bash -n lib/installer-lib.sh install.sh locales/en.sh locales/zh-TW.sh tests/test-installer.sh` | `rc=0` |
   | `/opt/homebrew/bin/shellcheck -S warning`，同上五檔 | `rc=0` |
   | `git diff --check <基準> <受審>` | `rc=0`，無輸出 |
   | 禁用語法掃描：`rm -r\|rm -rf\|<<\|<<<\|declare -A`，四份產品腳本 | `rg rc=1`，無符合項目 |
   | `git --no-optional-locks status --porcelain` | `rc=0`，無輸出 |
   | Bash 3.2 路徑函式實測 | 版本 `3.2.57(1)-release`；尾斜線與 Windows 路徑正規化符合預期 |
   | 等價路徑實測 | `/tmp` 與 `/private/tmp`、`lib/` 與 `./lib` 均回傳 `0`；不同目錄回傳 `1` |
   | 不安全路徑判定 | 根目錄及含 `..` 路徑回傳 `0`；真實目錄回傳 `1`，符合函式定義 |
   | 清理狀態實測 | 等價 override 輸出 `skip-equivalent`；不存在的舊目錄輸出 `absent` |
   | 三個新增訊息 key，分別以全新 en／zh-TW shell 執行 | 均 `rc=0`；中文翻譯與參數正確，保留 `[DRY-RUN]`、`[OK]`、`[WARN]` |

4. **未驗證項目與原因**

   - 未執行以下完整測試，因為會建立、修改或刪除測試資料，超出本輪嚴格唯讀限制：
     - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
     - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-i18n.sh`
     - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh`
     - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py`

     寫入行為可見 `tests/helpers.sh:15–21`、`tests/test-installer.sh:732–737`、`tests/test_cli_i18n_bdd.py:540–558`。因此，交接紀錄的 **295／167／144／15 全數通過**僅列為執行者回報，未冒稱本輪獨立重現。來源：`/Users/eason/playground/workflow-records/agy-skills-to-agents/handoff-p3.md:34–39`。

   - 交接紀錄列出的初始測試失敗數，未取得原始執行輸出，未獨立確認歷史測試過程。來源：同交接紀錄第 33 行。
   - Windows NTFS junction 實機、真實 agy 使用，以及 M5 uninstall 整合未驗證；本機為 macOS，M5 也不屬本輪範圍。來源：同交接紀錄第 41 行、規劃書第 141–151 行。

5. **試跑觀察**

   - 預設 `git` 啟動時曾輸出無法建立 `/tmp/xcrun_db-*` 快取的錯誤。後續改用實際執行檔 `/Library/Developer/CommandLineTools/usr/bin/git --no-optional-locks` 完成唯讀核對，未要求放寬權限。
   - 雙語實測最初在同一 shell 修改 `WORKFLOW_LANG`，仍輸出初始化時的英文；查證 `lib/i18n.sh:154–180`、`lib/i18n.sh:224` 後，改以每種語言各自啟動新 shell，兩語均正確。此現象不是本次變更缺陷。
   - 本輪未修改任何檔案，未執行任何 git 寫入操作。

審查結論：通過