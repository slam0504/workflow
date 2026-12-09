M11 第 1 輪未發現阻塞問題；程式整合符合規劃。完整測試採用與受審 SHA 相符的既有執行紀錄，並清楚區分本次獨立重跑結果。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p12`
- 基準 SHA：`efbcff7`
- 受審 SHA：`660ffe6aae0d73b8e3de61c4a75a644f008d3c47`
- 依據：指定的 `request.md`、`milestones.md:313–329` 與 `audit-checklist.md`。
- 實際變更：僅 `.github/workflows/ci.yml`、`tests/run-all.sh`，符合 M11 檔案邊界，未修改既有測試或禁止檔案。

以下程式路徑相對於工作目錄；`logs/m11-r1.log` 相對於使用者指定的需求與規劃所在目錄。

## 2. 驗收標準逐項核對

| 項目 | 核對結果與證據 |
|---|---|
| 總驗收涵蓋既有與新增測試 | `tests/run-all.sh:63–81` 列入全部 10 套 shell 測試；`:86–98` 執行兩項品質檢查及 BDD unittest；`:103–108` 檢查包含未追蹤檔的工作樹狀態。 |
| Ubuntu CI 整合 | `.github/workflows/ci.yml:60–82` 納入新增測試與中立性檢查；`:84–91` 保留 Python 測試及乾淨工作樹檢查。 |
| macOS Bash 3.2 整合 | `.github/workflows/ci.yml:101–109` 保留版本檢查；`:154–161` 將指定的七套新增測試與中立性檢查交給既有 `run_and_scan`。 |
| 保留既有 CI 名稱與順序 | 比對 `git diff HEAD~1 HEAD`：既有 job 名稱及既有步驟的相對順序保留，未刪除或弱化檢查。 |
| 全量語法與追蹤範圍 | 本次以 `git ls-files -z '*.sh'` 逐支執行 `/bin/bash -n`，32 支全部通過，包含新增的 `tests/run-all.sh`，exit 0。 |

對應需求 AC：

- **AC-1／AC-2**：安裝、卸載、設定、adapter、reviewer 與入口測試均已接入總驗收和兩平台 CI。既有紀錄分別列出 200、120、123、218、76、188 項通過；本次以 parser 核對固定案例總數與 PASS 筆數一致。
- **AC-3**：本次獨立執行兩項 `--ci` 檢查均 exit 0；四份核心文件符合大小限制，中立性檢查涵蓋 10 個目標、1 個檔案白名單例外。
- **AC-4**：本機 `/bin/bash` 為 3.2.57；32 支腳本語法通過。ShellCheck 缺少時確實輸出 SKIP，符合 M11 明訂的處理方式（`tests/run-all.sh:50–59`）。
- **AC-5**：既有完整紀錄的 SHA 與本次 HEAD 相符（`logs/m11-r1.log:1–3`）；10 套 shell 測試通過（`:1299`）、267 項 Python 測試通過（`:1309–1315`）、工作樹乾淨且總驗收 exit 0（`:1317–1322`）。本次前後 `git status --porcelain --untracked-files=all` 亦無狀態項目。

## 3. 問題清單與對抗查證

**[阻塞] 無。**

依雙層判定，未發現第一層規格失敗、越界修改、測試弱化或 stub；亦無符合第二層重大三條件的缺陷。

**[建議] 完成摘要應反映 ShellCheck 的實際狀態。**  
`tests/run-all.sh:111` 在 ShellCheck 被跳過時，仍於摘要寫出 `shellcheck ... verified`。前面的 SKIP 已明確揭露，因此不構成靜默假綠，也不列阻塞；建議摘要改成顯示通過或跳過。

對抗查證結果：

- 總驗收本次 exit 1 發生於 `tests/scan-quiet.sh:14` 建立暫存目錄遭拒，尚未執行目標測試，不能誤判為功能失敗。
- M11 未改動既有測試；runner 會攔截子測試非 0 結果（`tests/run-all.sh:78–80`），掃描器也會檢查 quiet-error（`tests/scan-quiet.sh:31–45`）。
- 未修改程式執行變異測試；案例總數、實際入口及失敗傳遞採讀檔與紀錄交叉核對，未以通過摘要單獨判定。

## 4. 未驗證項目與原因

- **完整測試未於本次獨立重跑完成**：`/bin/bash tests/run-all.sh` exit 1，原因是唯讀沙盒禁止建立 `.tmp-scan-quiet.*`。完整通過結果來自已讀取並核對 SHA 的既有紀錄。
- **ShellCheck 未執行**：本機未安裝；仍待 CI 實際驗證，未宣稱通過。
- **指定 Python YAML 指令未完成**：缺少 `yaml` 模組，exit 1；替代使用 Ruby `YAML.safe_load` 成功解析，並確認兩個預期 job，exit 0。
- **遠端 Ubuntu／macOS CI 未確認**：本次審查 CI 定義及本機證據，未取得遠端執行結果。
- Git 指令出現沙盒禁止建立 `xcrun` 快取的警告，但相關讀取成功回傳。全程未修改檔案或執行 git 寫入。

審計結論：通過