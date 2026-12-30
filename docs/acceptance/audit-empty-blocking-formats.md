# 驗收規格：審計報告空值 [阻塞] 常見寫法豁免與反繞過

- 主題：擴充 `teamwork-workflow/skill/scripts/check-artifacts.sh` 的 `audit` 檢核，於 `審計結論：通過` 下放行四類常見「無阻塞」空值寫法（夾帶分類詞、括號空值、Markdown 表格空值列、第 3 節單行否定敘述句），同時維持所有反繞過與 `審計結論：需修正` 拒絕契約
- ID 前綴：AEBF

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | AEBF_S01_1、AEBF_S01_2、AEBF_S02_1、AEBF_S02_2 |
| 輸入邊界值 | 適用 | AEBF_S03_2（`審計結論：需修正` 下仍拒絕空值佔位符） |
| 無效輸入 | 適用 | AEBF_S03_1（各種以空值格式夾帶實質阻塞問題或緊接非空文字行的反繞過樣本） |
| 權限不足 | 不適用 | `check-artifacts.sh` 為本地純文字規格驗證腳本，不涉及權限模型或認證 |
| 外部相依失敗 | 不適用 | 腳本僅使用 POSIX `awk`／`grep` 與本地檔案，無外部網路或服務相依 |
| 重複或併發操作 | 不適用 | 單次唯讀檢核，無共享可變狀態或檔案寫入 |
| 狀態轉換 | 不適用 | 無狀態轉換，僅依檔案內容與結論行判定退出碼 |
| 真實入口路徑 | 適用 | AEBF_S04_1 以 `/bin/bash` 真實執行 `check-artifacts.sh`、靜態檢查與既有 `selftest.sh` |

## 人工例外申請

無。

## 索取清單

無。

## AEBF_S01 清單項空值佔位符（夾帶分類詞與括號空值）

```gherkin
Scenario: 審計結論為通過時，清單或獨立行 [阻塞] 夾帶分類詞或以括號包住空值應通過驗證
  Given 一份包含四個必備章節、有效 AC 證據且結尾為「審計結論：通過」的審計報告
  When 第 3 節問題清單以「- [阻塞] 問題：無」「- **[阻塞] 項目**：無」或「- [阻塞]（無）」等空值寫法表示無阻塞
  Then 執行 check-artifacts.sh audit 應回傳 exit 0
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AEBF_S01_1 | `審計結論：通過` 下，清單或獨立行 `[阻塞]` 夾帶分類名詞（`問題`／`項目`／`項`／`清單`／`阻塞項目`）後接空值 | `- [阻塞] 問題：無`、`- **[阻塞] 項目**：無`、`- [阻塞] 阻塞項目：無`、`- [阻塞] 清單：無`、`- [阻塞] 項：無` 執行 `check-artifacts.sh audit` 皆回傳 exit `0` | 正常 | 新增 | integration | fake（於暫存目錄建立對應 fixture 檔案，以 `/bin/bash` 呼叫 `check-artifacts.sh audit`） |
| AEBF_S01_2 | `審計結論：通過` 下，`[阻塞]` 後以全形或半形括號包住空值關鍵字 | `- [阻塞]（無）`、`- [阻塞](無)`、`- **[阻塞]**（無）`、`- [阻塞] (none)`、`- [阻塞]（無阻塞問題）` 執行 `check-artifacts.sh audit` 皆回傳 exit `0` | 正常 | 新增 | integration | fake（於暫存目錄建立對應 fixture 檔案，以 `/bin/bash` 呼叫 `check-artifacts.sh audit`） |

## AEBF_S02 Markdown 表格空值列與第 3 節單行否定敘述句

```gherkin
Scenario: 審計結論為通過時，第 3 節以表格空值列或單行否定敘述句表達無阻塞應通過驗證
  Given 一份包含四個必備章節、有效 AC 證據且結尾為「審計結論：通過」的審計報告
  When 第 3 節以 Markdown 表格空值列或單行否定敘述句表達無 [阻塞] 項
  Then 執行 check-artifacts.sh audit 應回傳 exit 0
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AEBF_S02_1 | `審計結論：通過` 下，第 3 節 Markdown 表格列出 `[阻塞]` 空值列 | `| [阻塞] | 無 |`、`| **[阻塞]** | None |`、`| [阻塞] | 無（本輪無阻塞） |`、`| [阻塞] | 無 | — |` 執行 `check-artifacts.sh audit` 皆回傳 exit `0` | 正常 | 新增 | integration | fake（於暫存目錄建立含 Markdown 表格之 fixture，以 `/bin/bash` 呼叫 `check-artifacts.sh audit`） |
| AEBF_S02_2 | `審計結論：通過` 下，第 3 節以單行否定敘述句表達無 `[阻塞]` | `本輪無 [阻塞] 項。`、`無 [阻塞] 問題。`、`未發現 [阻塞] 項目。`、`本輪未發現任何 [阻塞] 項。`、`- 本輪無 [阻塞] 項。` 執行 `check-artifacts.sh audit` 皆回傳 exit `0` | 正常 | 新增 | integration | fake（於暫存目錄建立含否定敘述句之 fixture，以 `/bin/bash` 呼叫 `check-artifacts.sh audit`） |

## AEBF_S03 反繞過與非通過結論拒絕契約

```gherkin
Scenario: 企圖以空值格式夾帶實質阻塞內容，或在審計結論為需修正時使用空值佔位符，皆須被拒絕
  Given 一份包含偽裝空值夾帶實質問題，或結尾為「審計結論：需修正」卻僅填空值佔位符的審計報告
  When 執行 check-artifacts.sh audit
  Then 應回傳非 0 退出碼並於 stderr 輸出明確錯誤訊息
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AEBF_S03_1 | `審計結論：通過` 下，借新格式夾帶實質阻塞或緊接無縮排文字行一律拒絕 | `- [阻塞] 問題：缺少參數驗證`、`- [阻塞]（無）但缺整合測試`、`| [阻塞] | 缺少參數驗證 |`、`| [阻塞] | 無 | 缺少整合測試 |`、`本輪無 [阻塞] 項，但 [阻塞] 缺測試`、`存在 1 個 [阻塞] 項`、`- [阻塞] 問題：無` 緊接無縮排 `缺少核心驗證` 皆回傳非 `0` 且 stderr 含 `Error:` | 錯誤 | 新增 | integration | fake（於暫存目錄建立各反繞過樣本 fixture，以 `/bin/bash` 呼叫 `check-artifacts.sh audit`） |
| AEBF_S03_2 | `審計結論：需修正` 下，新支援之清單空值格式仍須被拒絕 | `- [阻塞] 問題：無` 與 `- [阻塞]（無）` 搭配 `審計結論：需修正` 執行 `check-artifacts.sh audit` 皆回傳非 `0` 且 stderr 含 `Error:` | 邊界 | 新增 | integration | fake（於暫存目錄建立 `審計結論：需修正` fixture，以 `/bin/bash` 呼叫 `check-artifacts.sh audit`） |

## AEBF_S04 真實 CLI 入口與既有套件回歸

```gherkin
Scenario: 變更後的 check-artifacts.sh 維持既有測試與靜態檢查全綠
  Given 修改後的 teamwork-workflow/skill/scripts/check-artifacts.sh
  When 執行語法檢查、ShellCheck 與既有 teamwork-workflow/tests/selftest.sh
  Then 全部檢查與既有測試均以 exit 0 通過且無退化
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AEBF_S04_1 | 語法檢查、ShellCheck 與既有 `selftest.sh` 全數通過 | `/bin/bash -n`、`shellcheck -S warning`（對 `check-artifacts.sh`）與 `bash teamwork-workflow/tests/selftest.sh` 全數以 exit `0` 通過 | 入口 | 既有 | integration | fake（於 repo 根目錄以 `/bin/bash` 執行靜態檢查與既有回歸腳本） |
