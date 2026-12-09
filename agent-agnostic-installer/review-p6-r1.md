M4 第 1 輪有一項阻塞：缺少或空白的 `skills` 會跳過卸載項目檢核，卻仍允許清除設定檔，造成 skill 連結殘留且後續卸載直接回報無事可做。

**1. 審查範圍與依據**

- 工作目錄：`/tmp/workflow-p6`，實體路徑為 `/private/tmp/workflow-p6`。
- 基準 SHA：`60cea5c`；受審 SHA：`4ccd9316df0dd0b2b575fdb1b5ab0d2b78352ffa`。
- 需求與規劃：使用者指定目錄下的 `request.md`、`milestones.md`，聚焦 M4 與其對應的 AC-1、AC-4。
- 判定規則：指定的 `audit-checklist.md`，採強制讀檔舉證、對抗查證及雙層阻塞判定。
- 已讀取兩個新增檔案全文，以及其直接使用的共用函式、測試 helper、審查包與 `logs/m4-r1.log`。

`git diff --name-status 60cea5c HEAD` 僅列出新增的 `uninstall.sh`、`tests/test-uninstall.sh`，符合 M4 修改範圍；未修改既有測試或禁止檔案。全程未修改檔案或執行 git 寫入。

**2. 驗收標準逐項核對**

下表程式路徑均相對於 `/tmp/workflow-p6`。既有執行證據來自指定 run 目錄的 `logs/m4-r1.log`，不代表本次獨立重跑成功。

| 驗收項目 | 核對結果與證據 |
|---|---|
| 預設預覽，只有 `--yes` 才刪除；`--dry-run` 優先 | 符合。`uninstall.sh:271–274` 決定執行模式；測試 `tests/test-uninstall.sh:113–135` 核對預覽後連結與設定檔仍存在。既有 log 第 12–26 行記載通過。 |
| 只移除指向本 repo 對應 skill 的 symlink；保留實體檔案、目錄與外部連結 | 正常及已列出的惡意情境符合。`lib/installer-lib.sh:254–284` 比對解析後實體目標，`uninstall.sh:337–364` 分類處理。測試第 187–249 行檢查實際連結及檔案內容；既有 log 第 49–64 行記載通過。刪除指令只有非遞迴的 `rm -f`。 |
| 路徑限制與惡意情境 | 已涵蓋 skills 目錄及父目錄為 symlink、`..` 路徑、外部 repo、注入字元、異常設定檔類型。`uninstall.sh:239–265、291–328`；測試第 262–455 行。混合安全／不安全 Agent 會在刪除前整批拒絕。另有下述空白 inventory 缺口。 |
| 重複卸載、設定檔清除與 HOME 隔離 | 正常情境符合。`uninstall.sh:227–230、372–388`；測試第 153–185、457–493 行。測試 helper 第 15–29 行建立隔離 HOME；哨兵另外驗證既有內容未變。缺少／空白 `skills` 時未完整達成安全卸載。 |
| Bash 3.2、語法、回歸與範圍限制 | 本次確認 `/bin/bash` 為 3.2.57，兩檔分別執行 `bash -n` 均成功，`git diff --check 60cea5c HEAD` exit 0。既有 log 記載卸載 108 項、安裝回歸 200 項通過。ShellCheck 尚未驗證；動態重跑受沙盒限制。 |

反偷懶檢查結果：

- 測試實際呼叫安裝器／卸載器，並檢查刪除後狀態、保留內容與連結目標，未發現以 mock 取代核心卸載邏輯。
- 卸載測試有 106 個 assertion 呼叫及兩個靜態檢查，與預期 108 筆及既有 log 數量吻合。
- 未發現新增 stub、跳過既有測試或越界修改。未進行會修改檔案的變異測試，因此不宣稱已實證每個分支遭破壞後測試都會失敗。
- 本次測試重跑失敗發生於暫存目錄建立階段，屬環境限制，不是卸載功能失敗。

**3. 問題清單**

**[阻塞] B1：缺少或空白 `skills` 時仍可刪除設定檔，留下未卸載連結**

證據：`/tmp/workflow-p6/uninstall.sh:263–269、284、372–381`。

- 第 263 行以 `|| true` 吞掉 `skills` 不存在的結果；第 264 行只在值非空時驗證。
- 第 284 行在清單為空時跳過全部卸載計畫。
- 第 372–381 行仍會依 `--yes --purge-config` 刪除設定檔，最後 exit 0。
- 後續再執行時，第 227–230 行因設定檔不存在而直接回報 `nothing to uninstall`；原有連結仍可能殘留。

已對抗查證「共用驗證器是否會先攔截」：`lib/workflow-common.sh:268–280` 對 `skills` 不做驗證，因此前面的 `wf_cfg_validate` 無法攔截。相對地，`lib/installer-lib.sh:226–229` 明確拒絕空 skill 清單，但卸載腳本跳過了這項檢查。現有惡意設定測試未涵蓋缺少及空白 `skills`。

**雙層判定：列為第二層阻塞。** 此問題同時符合三條件：位於清除設定檔的高風險路徑；會留下未卸載連結並移除卸載所需資訊；過程回傳成功且現有測試未攔截。

最小修正是於建立卸載計畫前，拒絕缺少或空白的 `skills`，並補上兩種輸入的測試，確認非零退出且設定檔與連結均保留。此項結論依據已讀程式控制流程；完整刪除情境尚未在本次沙盒重現。

**[建議] 無另列項目。**

**4. 未驗證項目與原因**

- `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`：本次 exit 1，`mktemp` 建立工作目錄內暫存目錄遭 `Operation not permitted`，尚未進入測試。
- `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`：同樣於暫存目錄建立階段 exit 1。
- ShellCheck：本機無此指令，未驗證；規劃允許交由 CI 執行，本次未取得 CI 結果。
- 既有 log 第 112–113、315–318 行記載 108／200 項通過及語法檢查成功，且第 1 行綁定本次受審 SHA；這是已讀取的既有證據，未冒充本次重跑結果。
- 本次 `git status --porcelain --untracked-files=all` 無變更輸出，但 git 另有沙盒阻擋 `xcrun` 快取寫入的診斷。未重跑 M4 以外的全量套件，也未將本輪審計當作 AC-1～AC-5 的最終驗收。

審計結論：需修正