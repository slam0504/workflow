M1 需修正：發現兩項第一層阻塞；完整測試仍受唯讀環境限制，不能判定通過。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p1`，實體路徑為 `/private/tmp/workflow-p1`。
- 受審 SHA：`958f898d8ce1d98691750c0fbdbd438b68ebafd6`。
- 比較基準：父提交 `48a4e8ec78b31b74016eb929588b3e4239f2175a`。
- 依據：使用者指定的 `request.md`、`milestones.md`，以及 `/Users/eason/.gemini/config/skills/teamwork-workflow/references/audit-checklist.md`。
- 範圍限定於 `milestones.md:121–139` 的 M1；未將後續安裝器、調度器與文件中立化要求提前列為缺失。

已讀取全部七個新增檔案與相關測試、CI 掃描邏輯。全程未修改檔案、未執行 git 寫入。

## 2. 驗收標準逐項核對

以下程式路徑均相對於 `/tmp/workflow-p1`。

| M1 項目 | 核對結果與證據 |
|---|---|
| 設定路徑、讀寫與驗證 | **部分符合、部分未驗證**。`lib/workflow-common.sh:76–93` 實作路徑優先序，已實測 `WORKFLOW_CONFIG`、`XDG_CONFIG_HOME` 覆寫。`:175–395` 實作讀取、驗證及同目錄暫存檔後 `mv`；實際寫入、失敗保留舊檔與原子替換未執行。 |
| 三個 Agent adapter 與擴充契約 | **內建 adapter 齊備，但擴充契約不符**。三檔均只定義函式；`agents.d/agy.sh:16–22` 明確回傳 `unverified` 並拒絕產生未驗證的唯讀指令。載入器額外要求規格未列出的函式，見阻塞 B2。 |
| 七種組合預設分工、模型等級 | **等級映射通過；分工未能完整驗證，且發現錯誤處理缺陷**。等級映射已在 Bash 3.2 實測，結果符合三個 adapter。`tests/test-config-lib.sh:75–82` 包含七種組合及排列變化；分工實測受 here-document 限制，見 B1。 |
| 測試 helper、靜默錯誤掃描與案例 | **靜態覆蓋存在，整套未重跑**。`tests/helpers.sh:14–27` 隔離 HOME；`tests/scan-quiet.sh:22–44` 傳遞子程序失敗並掃描輸出。`tests/test-config-lib.sh:84–247` 涵蓋設定讀寫、缺鍵、未知 Agent、角色不在清單、危險字元與等級映射。 |
| 語法、修改邊界與乾淨工作樹 | **通過可執行檢查**。七檔逐一 `/bin/bash -n`，exit 0；`git diff --check HEAD^ HEAD`，exit 0。提交僅新增 M1 允許的七檔，未修改禁止檔案。`git status --porcelain --untracked-files=all` 無項目輸出，但 git 同時出現沙盒快取警告。 |

另已實測：

- `/bin/bash` 為 **3.2.57**。
- `/bin/bash workflow-qa/doc-size-gate.sh --ci` **exit 0**，四份核心文件均未超限。
- M1「先失敗再通過」的歷史執行順序：**未取得可核對紀錄**，不能由最終程式碼或提交訊息推定成立。

## 3. 問題清單

### [阻塞] B1：here-document 建立失敗後，仍回傳成功並略過驗證

**定位：**`lib/workflow-common.sh:413–421`、`:442–465`、`:470–472`。

`wf_default_assignment` 使用 here-document 驗證 Agent 及選擇分工，但沒有檢查相關迴圈的失敗狀態。Bash 3.2 無法建立暫存檔時，函式仍繼續輸出並回傳 0。

實測命令：

```bash
/bin/bash -c 'source lib/workflow-common.sh; wf_default_assignment mystery; rc=$?; printf "observed exit=%s\n" "$rc"; exit "$rc"'
```

**證據：上述命令 exit 0**，輸出包含：

```text
cannot create temp file for here document: Operation not permitted
host=mystery
planner=mystery
auditor=mystery
observed exit=0
```

對抗查證結果：暫存檔無法建立確實源自唯讀沙盒，**不是將沙盒限制本身判為產品缺陷**；缺陷是函式遇到該錯誤仍成功回傳，甚至接受未知 Agent。同一限制也使三方組合輸出 `planner=agy`，而非規格要求的 `claude`。

**判定：第一層——錯誤路徑處理未達要求。**應傳遞失敗，避免輸出可被後續流程誤用的成功結果。

### [阻塞] B2：符合已定義契約的新增 adapter 仍被拒絕

**定位：**`lib/workflow-common.sh:114–126`；依據為指定 `milestones.md:57–65`。

規格定義六個必要函式，並承諾新增一個 adapter 檔即可擴充。載入器卻額外強制要求：

- `agent_<id>_model_flag`
- `agent_<id>_output_mode`

以記憶體內六函式 adapter fixture、僅攔截 adapter 的 `source` 輸入，呼叫實際 `wf_load_agent`，結果 **exit 1**：

```text
Error: agent "agy" missing required function agent_agy_model_flag
```

對抗查證結果：三個內建 adapter 都提供額外函式，因此既有成功案例不會暴露此落差；擴充測試的 dummy 也提供了八個函式（`tests/test-config-lib.sh:303–323`），未驗證六函式契約。

**判定：第一層——M1 明定的擴充契約未達。**應提供相容預設，或先正式修訂契約與其相依規劃。

### [建議] 補足故障與契約測試

`tests/test-config-lib.sh:105–107` 只檢查成功寫入後無暫存殘留，未驗證寫入／替換故障；擴充案例也未測最小契約。建議加入對應案例，並確認刻意破壞相關分支時，測試確實因目標斷言失敗。

本輪兩項阻塞均屬第一層，不以第二層「重大三條件」升格品質建議，也不以意見數量判定。

## 4. 未驗證項目與原因

- **完整 M1 測試與掃描包裝：**未執行。`tests/helpers.sh:15–19`、`tests/scan-quiet.sh:13–23` 必須建立暫存目錄及寫入檔案，與本次嚴格唯讀限制不相容。
- **設定檔實際寫入及原子替換：**未執行；同上。沒有以靜態閱讀冒充整合驗證。
- **ShellCheck：**`command -v shellcheck` 未找到工具，未取得本次受審 SHA 的 CI 結果。
- **完整回歸、變異測試及先失敗再通過紀錄：**未執行或未取得證據。已讀測試會呼叫實際核心函式，未見刪改既有測試；但不能據此宣稱全部測試有效或通過。
- **外部 CLI 真實唯讀執行：**未啟動 Claude、Codex 或 AGY。此次僅核對 adapter 內容與可唯讀執行的映射；完整調度屬後續里程碑。

審計結論：需修正