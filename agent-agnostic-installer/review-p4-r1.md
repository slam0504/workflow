M3 第 1 輪審計發現 **2 項阻塞**：設定檔缺少防覆蓋保護，以及真實 HOME 保護測試不足。既有測試紀錄顯示 171 項斷言通過，但不能排除這兩項缺陷。

**1. 審查範圍與依據**

- 工作目錄：`/tmp/workflow-p4`，實體路徑為 `/private/tmp/workflow-p4`。
- 基準：`df6ae2821e6c00ac4905d9d5ac5bc95e61891967`。
- 受審 HEAD：`ce850923921df108d406320a057c2c2cb94aba53`。
- 已讀指定的 `request.md`、`milestones.md` M3 與共用契約、`audit-checklist.md`。
- 完整讀取本次新增的 `install.sh`、`lib/installer-lib.sh`、`tests/test-installer.sh`，並追查 `workflow-common.sh`、Agent adapters、測試 helpers 及原始執行紀錄。

`git diff HEAD^ HEAD --name-status` 僅列上述三個新增檔案，未發現越界修改。卸載屬 M4，不列為本輪缺漏。全程未修改檔案、未執行 git 寫入。

**2. 驗收標準逐項核對**

以下程式碼路徑均相對於 `/tmp/workflow-p4`。

| M3 驗收項目 | 核對結果與證據 |
|---|---|
| skills 路徑解析、四種連結狀態 | 已實作。`lib/workflow-common.sh:179–199` 支援 home 與環境變數覆寫；`lib/installer-lib.sh:248–278` 判定四種狀態。 |
| 非互動與互動安裝流程 | 已實作。`install.sh:333–481` 依序處理 Agent、角色及 skills；`tests/test-installer.sh:199–205` 涵蓋七種組合，`:240–286` 涵蓋三種互動情境與無效角色。 |
| 正確設定與連結終點 | 測試直接檢查設定值與實際 symlink，未 mock 核心安裝邏輯。見 `tests/test-installer.sh:175–195`。 |
| 冪等、衝突拒絕與備份 | skill 連結部分已涵蓋，見 `lib/installer-lib.sh:319–372`、`tests/test-installer.sh:288–353`；**設定檔保護未達，見阻塞 B1**。 |
| `--dry-run` 與 `--status` | 本輪三 Agent dry-run 正常列出分工與九個連結；後續查詢同一未建立設定檔回傳 exit 2。完整狀態案例見 `tests/test-installer.sh:383–420`。 |
| 隔離 HOME 與污染偵測 | `tests/helpers.sh:15–28` 有重導 HOME、清除相關覆寫；**污染偵測不足，見阻塞 B2**。 |
| Bash 3.2、語法與 ShellCheck | 本機 `/bin/bash` 為 3.2.57；本輪逐檔 `bash -n` 全部 exit 0。ShellCheck 未安裝，未驗證。 |
| 測試執行與工作樹 | 已讀原始紀錄，171 項安裝斷言與 123 項設定函式庫斷言通過；本輪完整重跑受唯讀沙盒限制。審計前後 porcelain 均無狀態項目，但 git 有系統快取寫入警告。 |

既有執行證據：[m3-r1.log](/Users/eason/.gemini/antigravity-cli/brain/b30df15f-9918-4e76-a782-931adda38ef6/scratch/teamwork-agent-agnostic-installer/logs/m3-r1.log:1)。紀錄標示受審 SHA；第 175–176 行為 `171 passed, 0 failed`、`RC_INSTALLER=0`，第 301–302 行為設定函式庫 `123 passed`、`RC_CONFIG=0`。本輪另以 parser 計數，安裝測試確有 171 行 `[PASS]`，與摘要一致。

**3. 問題清單**

**[阻塞] B1：設定檔可在未指定 `--backup` 時覆蓋既有檔案**

證據：`/tmp/workflow-p4/install.sh:520–535` 的衝突預檢只檢查 skill 連結；`:566–569` 隨後直接呼叫 `wf_cfg_write`。其實際寫入在 `/tmp/workflow-p4/lib/workflow-common.sh:428` 使用 `mv "$tmp_file" "$file"`，沒有既有檔案拒絕或備份判定。

對抗查證：既有合法設定檔需要支援重跑，不能因此要求拒絕所有設定更新；但目前也沒有區分合法既有設定與任意使用者檔案。本輪唯讀預覽：

```sh
/bin/bash install.sh --non-interactive --agents claude \
  --home /tmp/workflow-p4/.audit-unused-home \
  --config /tmp/workflow-p4/README.md --dry-run
```

exit 0，接受現存 `README.md` 作為設定檔目的地。實際覆蓋未執行；資料遺失風險由上述寫入路徑確認。

這違反需求的防誤覆蓋限制，屬第一層安全／資料損毀阻塞。應在安裝器預檢設定檔目的地，保留同設定重跑能力，對其他既有內容拒絕或要求明確備份，並補測試。

**[阻塞] B2：真實 HOME 測試無法偵測既有內容遭修改**

證據：`/tmp/workflow-p4/tests/test-installer.sh:13–29` 僅記錄四個路徑的存在狀態、頂層 symlink 目標或第一層檔名；`:445–447` 只比較這份摘要。

對抗查證：此檢查能抓到新增頂層項目，因此不是完全無效；但覆寫既有 `~/.config/workflow/roles.conf`，或修改既有 skill 目錄內的檔案，都不會改變摘要，`T10 real HOME untouched` 仍可通過。

M3 子任務 6 明確要求意外碰到真實 HOME 時測試失敗。目前測試不足以驗證此要求，屬第一層驗收未達。應比較相關內容與連結狀態，並在隔離 fixture 中證明偵測器能抓到既有檔案被改寫；不應為測試而修改真實 HOME。

**[建議] S1：symlink 解析加入循環偵測或跳轉上限**

`/tmp/workflow-p4/lib/installer-lib.sh:118–126` 持續追蹤連結，沒有循環終止條件。循環連結可能使預檢或狀態查詢無法結束。本輪未建立 fixture 實測；此項未達第二層重大三條件，列為建議。

**4. 未驗證項目與原因**

- **完整測試獨立重跑**：命令 `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh` exit 1，原因為 `mktemp` 遭唯讀沙盒拒絕，尚未進入測試。這不是產品測試失敗；既有通過紀錄亦未冒稱本輪重跑結果。
- **實際建立、備份、覆蓋及互動寫入**：遵守嚴格唯讀限制，僅讀碼與核對既有紀錄。
- **變異測試**：未修改實作執行；已追查斷言與終點狀態，並指出 HOME 檢查的漏判。
- **ShellCheck、CI 與全部回歸套件**：ShellCheck 未安裝；CI 未取得本輪結果，其餘完整回歸留待整合驗證，未宣稱通過。

雙層判定：B1、B2 均屬第一層阻塞；S1 保留為建議。結論不以既有測試票數或審查包摘要取代讀碼判定。

審計結論：需修正