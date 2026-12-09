M3 第 2 輪未發現阻塞。第 1 輪的設定檔防覆蓋與 HOME 污染偵測問題已修正；完整測試的獨立重跑受唯讀沙盒限制，以下明確區分本輪實測與既有紀錄。

**1. 審查範圍與依據**

- 目標：`/tmp/workflow-p4`，實體路徑 `/private/tmp/workflow-p4`。
- 受審 HEAD：`cbd5d9da5493c286068e370ef344619d680a897f`。
- 依據：指定的 `request.md`、`milestones.md` 共用契約及 M3、`audit-checklist.md`。
- 完整讀取 `install.sh`、`lib/installer-lib.sh`、`tests/test-installer.sh`，並追查共用設定函式、Agent adapters、測試 helpers、第 1 輪報告與 `logs/m3-r2.log`。

`git diff df6ae28..HEAD --name-only` 僅列 M3 允許的上述三個檔案，未發現修改禁止檔案。卸載屬 M4，未列為 M3 缺漏。全程未修改檔案、未執行 git 寫入。

**2. 驗收標準逐項核對**

下列程式碼定位均相對於 `/tmp/workflow-p4`。

| M3 驗收項目 | 核對結果與證據 |
|---|---|
| skills 路徑與四種狀態 | 符合。`lib/workflow-common.sh:179–198` 處理 home 與環境變數覆寫；`lib/installer-lib.sh:254–284` 判定 `ok`、`missing`、兩種衝突狀態。 |
| 互動／非互動流程與角色分配 | 符合。`install.sh:336–484` 依序選 Agent、分配角色、選 skills。本輪七種 Agent 組合的 dry-run 全部 exit 0，角色結果符合規劃表；互動與覆寫測試見 `tests/test-installer.sh:267–313`。 |
| 設定檔與 symlink 終點 | 符合。`tests/test-installer.sh:203–221` 檢查實際設定值與每個連結目標，未 mock 核心安裝邏輯。 |
| 冪等與防覆蓋 | 符合。`lib/installer-lib.sh:409–445` 區分相同設定、既有檔案及 symlink；`install.sh:546–569` 在寫入前統一拒絕衝突。冪等測試見 `tests/test-installer.sh:315–327`。 |
| `--backup` 保留原內容 | 符合。`lib/installer-lib.sh:287–322` 選擇未占用的備份名稱並改名；`install.sh:600–608` 備份衝突設定。測試檢查原檔內容與原連結目標，見 `tests/test-installer.sh:423–462`。 |
| `--dry-run` 與 `--status` | 符合。`install.sh:572–591` 在寫入前結束；`:184–240` 列出設定摘要與逐項狀態。測試涵蓋正常、缺少及衝突狀態，見 `tests/test-installer.sh:464–550`。本輪三 Agent 預覽列出九個連結且 exit 0。 |
| 隔離 HOME 與污染偵測 | 符合本次要求。`tests/helpers.sh:15–28` 重導 HOME 並清除相關覆寫；`tests/test-installer.sh:13–48` 遞迴記錄內容校驗值與連結目標，`:554–571` 驗證既有設定檔、巢狀檔案遭修改時快照會改變。 |
| Bash 3.2、測試與修改邊界 | 本輪 `/bin/bash` 為 3.2.57，三個受審檔案逐檔 `bash -n` 均 exit 0。既有同 SHA 紀錄顯示安裝測試 200 項、設定函式庫測試 123 項通過；ShellCheck 未安裝。 |

既有執行證據為 [m3-r2.log](/Users/eason/.gemini/antigravity-cli/brain/b30df15f-9918-4e76-a782-931adda38ef6/scratch/teamwork-agent-agnostic-installer/logs/m3-r2.log:1)：

- 第 1 行 SHA 與目前 HEAD 相同。
- 第 204–205 行：`200 passed, 0 failed (EXPECTED=200)`、`RC_INSTALLER=0`。
- 第 330–331 行：`123 passed, 0 failed (EXPECTED=123)`、`RC_CONFIG=0`。
- 本輪以 parser 計數，兩套分別確有 200、123 行 `[PASS]`，與摘要一致。

**第 1 輪問題的對抗查證**

- **B1 已解除。** 本輪重跑以既有 `README.md` 為設定目的地的 dry-run，現在 exit 1 並指出衝突路徑；加上 `--backup` 後 exit 0，明確列出備份動作。實際寫入路徑也已加入相同預檢與備份處理。
- **B2 已解除。** 已親自核對遞迴快照及兩項隔離自測，原先僅比較頂層名稱的缺口已補上。
- **S1 已處理。** `lib/installer-lib.sh:120–124` 加入 40 次連結跳轉上限；循環連結案例見 `tests/test-installer.sh:160–162`、`:368–377`。

**3. 問題清單與雙層判定**

**[阻塞]：無。**

第一層未發現 AC 未達、核心邏輯被 mock、刪弱既有測試、越界修改或未實作佔位內容。測試有檢查設定、連結及保留內容等終點狀態；本輪沒有修改實作執行變異測試，因此未宣稱已證明所有斷言的變異敏感度。

**[建議] S1：區分互動輸入的 EOF 與按 Enter 接受預設值。**

`/tmp/workflow-p4/install.sh:449`、`:455`、`:461`、`:467`、`:481` 使用 `read ... || true`。本輪實測：

```sh
printf 'claude\n' | /bin/bash install.sh \
  --home /tmp/workflow-p4/.audit-unused-home \
  --config /tmp/workflow-p4/.audit-unused-config --dry-run
```

exit 0；輸入在 Agent 選擇後結束，後續仍全部採預設值。建議 EOF 時明確中止，避免截斷的 stdin 被當成完成問答。

規格未明定 EOF 必須拒絕，且使用者已選擇 Agent、角色預設也已顯示；目前證據不足以認定違反 AC 或同時滿足第二層重大三條件，因此列為建議。

**4. 未驗證項目與原因**

- **完整測試獨立重跑：** `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` exit 1，原因為建立 `.tmp-scan-quiet.*` 遭唯讀沙盒拒絕，尚未進入受測程式。這是環境限制，未列為產品測試失敗；上述 200／123 項結果來自已讀取的同 SHA 紀錄。
- **實際建立、備份與互動寫入：** 本輪僅執行預覽及讀碼，未進行寫入操作。
- **ShellCheck、完整回歸與 CI：** ShellCheck 不在 PATH；未取得本輪 CI 結果，也未重跑全部既有套件。本結論限 M3，不代表 AC-1～AC-5 的最終整合驗收。
- **工作樹狀態：** 審計前後 `git status --porcelain --untracked-files=all` 均無狀態項目且指令成功，但 stderr 有系統 `xcrun` 快取寫入遭沙盒拒絕的訊息；未隱藏此環境警告。

審計結論：通過