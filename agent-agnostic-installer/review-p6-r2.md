M4 第 2 輪未發現阻塞問題；第 1 輪的缺少／空白 `skills` 問題已修正。既有紀錄顯示卸載測試 120 項、安裝回歸 200 項通過；本次動態重跑受唯讀沙盒限制，未進入測試。

**1. 審查範圍與依據**

- 工作目錄：`/tmp/workflow-p6`，實體路徑 `/private/tmp/workflow-p6`。
- 基準：`60cea5c`；受審 HEAD：`1b28598a30436b373d1eb0443169c7962c70934c`。
- 已閱讀指定的 `request.md`、`milestones.md` M4、`audit-checklist.md`，以及第 1 輪報告。
- 已核對 `uninstall.sh`、`tests/test-uninstall.sh`、直接使用的共用函式與測試 helper，以及指定 run 目錄下的 `logs/m4-r2.log`。
- `git diff --name-status 60cea5c HEAD` 只列出新增的兩個允許檔案，未修改禁止檔案或既有測試。全程未修改檔案或執行 git 寫入。

以下程式路徑均相對於 `/tmp/workflow-p6`；執行紀錄路徑相對於使用者指定的規格目錄。

**2. 驗收標準逐項核對**

| M4 驗收項目 | 核對結果與證據 |
|---|---|
| 預設預覽，只有 `--yes` 才刪除 | 符合。`uninstall.sh:276–279` 決定執行模式；`--dry-run` 優先。`tests/test-uninstall.sh:113–135` 檢查預覽後設定檔及連結仍存在。 |
| 只刪除指向本 repo 對應 skill 的 symlink | 符合。`lib/installer-lib.sh:254–284` 比對解析後目標；`uninstall.sh:342–373` 分類刪除或保留。測試第 187–249 行檢查實體檔案、目錄、外部、損壞、錯誤 skill 與循環連結均保留。刪除使用非遞迴的 `rm -f`。 |
| 目標須位於設定的 skills 目錄內 | 符合。`uninstall.sh:114–168` 檢查路徑及 symlink 元件，第 296–333 行在任何刪除前完成全部目標檢查。測試第 262–315、440–455 行涵蓋目錄及父目錄為 symlink、路徑穿越與混合安全／不安全 Agent。 |
| 重複卸載及 `--purge-config` | 符合。`uninstall.sh:227–230` 處理設定檔已不存在；第 377–393 行控制設定檔清除。測試第 153–185 行涵蓋重複執行、保留設定與明確清除。 |
| 異常設定檔及 HOME 隔離 | 符合已列情境。`uninstall.sh:221–273` 驗證設定類型、repo 與 skills；測試第 317–508 行涵蓋異常設定。`tests/helpers.sh:15–29` 重導 HOME；測試第 525–546 行檢查哨兵及真實 HOME 前後狀態。 |

**第 1 輪問題的對抗查證**

沒有直接沿用先前判定，而是重新核對控制流程：

- `uninstall.sh:263–266` 現在於缺少 `skills` 時回報錯誤並 exit 2。
- 第 267 行無條件呼叫 `wf_validate_skills_csv`；該函式在 `lib/installer-lib.sh:226–229` 拒絕空清單，因此不會進入刪除階段。
- `tests/test-uninstall.sh:457–508` 新增兩組情境，分別檢查 exit 2、stderr 提及 skills、設定檔及三個連結保留。
- `logs/m4-r2.log:104–115` 記錄這 12 項斷言通過。先前問題已解除。

**AC-4 與反偷懶檢查**

- 本次 `bash -n uninstall.sh tests/test-uninstall.sh` exit 0；`/bin/bash --version` 確認為 3.2.57。
- `logs/m4-r2.log:1–3` 綁定目前 HEAD、Bash 版本與測試命令；第 124–125 行記錄卸載 120 項通過、exit 0，第 327–330 行記錄安裝回歸 200 項通過及語法檢查成功。
- 重新計數：卸載測試有 118 個 assertion 呼叫，加兩個靜態檢查，共 120 項；與 log 相符。
- 測試直接呼叫真實安裝器及卸載器，檢查最終檔案、內容及連結狀態，未發現 mock 核心邏輯、空泛成功斷言、stub 或刪弱既有測試。
- `git diff --check 60cea5c HEAD` exit 0；`git status --porcelain --untracked-files=all` 無變更輸出。

**3. 問題清單與雙層判定**

- **[阻塞] 無。** 未發現第一層硬阻塞；亦無經證據確認且同時符合第二層重大三條件的問題。
- **[建議] 無另列項目。**

本次暫存目錄建立失敗發生於測試啟動前，歸為環境限制，未誤判為產品測試失敗。

**4. 未驗證項目與原因**

| 項目 | 本次結果與限制 |
|---|---|
| 卸載測試獨立重跑 | `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh` exit 1；`mktemp` 建立工作目錄內暫存目錄遭 `Operation not permitted`，尚未進入測試。 |
| 安裝回歸獨立重跑 | `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` exit 1；同樣於暫存目錄建立階段受阻。 |
| ShellCheck | 本機未安裝，明確輸出 SKIP；未取得 CI 執行結果。規劃允許交由 CI 驗證。 |
| 變異測試及全量驗收 | 未執行會修改檔案的變異測試，亦未重跑 M4 以外全量套件。本報告不代表全專案 AC-1～AC-5 最終驗收。 |

上述 120／200 項通過是本次已讀取、與受審 SHA 對應的既有執行證據，並非本次獨立重跑結果。Git 唯讀命令另有 xcrun 快取寫入遭沙盒拒絕的診斷，但命令 exit 0 並取得上述輸出。

審計結論：通過