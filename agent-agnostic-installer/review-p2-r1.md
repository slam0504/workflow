M7 第 1 輪需修正：新增測試使用系統暫存目錄，違反本次明確的暫存檔規則。核心掃描邏輯的 19 項記憶體測試通過，但完整 fixture 測試尚未重跑。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p2`（實體路徑 `/private/tmp/workflow-p2`）。
- 受審提交：`191eff7b14b4258571f3cc017a1fd45fd961857d`，比較範圍 `HEAD^..HEAD`。
- 需求與規劃：使用者指定目錄下的 `request.md`、`milestones.md`，以 **M7** 及其對應 AC-3、AC-4 為本輪範圍。
- 判定規則：指定的 `audit-checklist.md`、本次對話提供的協作規則。

已讀取全部四個新增檔案及相關既有檢查程式。全程未修改檔案，未執行 git 寫入。

## 2. 驗收標準逐項核對

| 項目 | 證據與判定 |
|---|---|
| 禁用詞偵測、行號與 exit 1 | `workflow-qa/check-agent-neutrality.sh:109–122` 實作大小寫不敏感、詞邊界、路徑與行號輸出。直接擷取原始 AWK 程式，以 stdin 執行 **19/19** 案例通過，涵蓋各禁用詞、合法近似詞、大小寫及標記區段。此為部分實測，並非完整套件通過。 |
| 受檢文件清單 | `workflow-qa/neutrality-targets.conf:4–13` 包含三個 SKILL、teamwork-spec、目前全部四個 references、兩份 README，共 10 個目標。 |
| 白名單與區段豁免 | `workflow-qa/neutrality-allowlist.conf:7` 僅豁免 adapter 文件；檢查程式 `:83–107`、`:235–256` 支援區段標記與設定格式驗證。記憶體實測確認區段內放行、區段外攔截，以及未閉合、多餘結尾、巢狀標記報錯。 |
| `--ci`、`--root`、`--only` | `workflow-qa/check-agent-neutrality.sh:131–174`、`:179–187`、`:279–315` 有參數、設定檔／目標 symlink 拒絕及無匹配範圍報錯。完整檔案系統測試未重跑。 |
| fixture 測試品質 | `workflow-qa/tests/test-agent-neutrality.sh:73–272` 實際呼叫受測腳本，未 mock 核心邏輯。靜態核算為 **28 項**，與 `:23`、`:275–282` 的預期總數及核對一致；未把靜態計數當成執行成功證據。 |
| Bash 3.2 與語法 | 本機 `/bin/bash` 為 **3.2.57**。兩支新增腳本分別執行 `/bin/bash -n <檔案>`，均 exit 0；完整 Bash 3.2 測試執行仍待驗證。 |
| 大小門禁及修改邊界 | `/bin/bash workflow-qa/doc-size-gate.sh --ci` exit 0，四個核心文件均未超限。`git diff HEAD^ HEAD --name-status` 僅列出 M7 允許新增的四個檔案，未修改既有測試或禁止檔案。 |

另實跑 `/bin/bash workflow-qa/check-agent-neutrality.sh --ci`，exit 1，回報 10 個受檢目標中的既有 Agent 綁定文字。**此結果不列為阻塞**：M7 子任務 5 明確排除此階段的全庫中立性通過要求，文件修訂屬後續里程碑。

## 3. 問題清單

### [阻塞] B1：新增測試將 fixture 放入系統暫存目錄

**證據：`/tmp/workflow-p2/workflow-qa/tests/test-agent-neutrality.sh:15`**

```bash
TMP_ROOT=$(mktemp -d)
```

未明確指定工作目錄內的路徑，因此使用系統預設暫存位置。這與本次對話要求「代理人建立的測試目錄、暫存檔一律放在目前工作目錄內」直接衝突。

已對抗查證：規劃確實要求使用 `mktemp -d` 隔離，但並未要求只能使用系統位置；採用工作目錄內明確路徑即可同時滿足隔離與目前規則。既有大小門禁測試也使用相同寫法，不能作為新增測試的例外。

此項屬**第一層規格合規未達**，不需套用第二層重大三條件。應改用工作目錄內的暫存路徑、處理建立失敗，並確保不留下未追蹤檔案。

### [建議] S1：負向測試應核對精確退出碼

**證據：`workflow-qa/tests/test-agent-neutrality.sh:44–54`、`:118`**

目前僅確認非 0 與輸出文字；例如規格要求的禁用詞 exit 1 若退化為 exit 2，測試仍可能通過。建議讓這類案例核對精確退出碼。現有實作確實回傳 1，因此未將此測試強度建議列為阻塞。

未發現其他具有足夠證據的阻塞項目。

## 4. 未驗證項目與原因

- **完整 28 項中立性測試、既有 doc-size fixture 測試**：均會建立／刪除檔案；依嚴格唯讀要求未執行。
- **`tests/scan-quiet.sh` 驗收指令**：本工作樹尚無此檔案，不能宣稱完成 quiet-error 全套驗證。
- **ShellCheck**：`command -v shellcheck` exit 1，本機未提供。
- **實際變異測試、TDD 先失敗再通過的歷史證據**：未修改受測物，亦未取得可核對的執行紀錄。19 項記憶體測試不替代這些證據。
- **工作樹乾淨性**：審查前後 `git status --porcelain --untracked-files=all` 均無狀態條目；但 git 同時輸出沙盒禁止建立 `xcrun_db` 快取的警告，不將此描述為完全無環境異常的驗證。

審計結論：需修正