M2 第 4 輪未發現仍成立的阻塞；第 3 輪的 prompt 旗標注入問題已修正。完整測試採用受審版本的既有執行紀錄，本輪獨立重跑受唯讀沙盒限制，詳列如下。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p3`，實體路徑 `/private/tmp/workflow-p3`。
- 受審 SHA：`90ecb0ea7367affeb41a2a1faa553d5c09534021`。
- 比較基準：`df6ae28`；另檢查最新提交相對第 3 輪的修正。
- 已讀指定的 `request.md`、`milestones.md`、`audit-checklist.md`，以及同一 run 目錄的 `review-pack.md`、前三輪問題記錄與 `logs/m2-r4.log`。
- 檢查調度器、adapter 測試、共用設定解析、三個內建 adapter 及測試 helper。

本次為一般第 4 輪 Milestone Audit，並非限定 diff 的 `3C`。全程未修改檔案，未執行 git 寫入。

以下程式定位均相對於 `/tmp/workflow-p3`；`logs/m2-r4.log` 位於使用者指定規格檔的同一 run 目錄。

## 2. 驗收標準逐項核對

| M2 驗收項目 | 證據與結果 |
|---|---|
| 參數、設定檔與明確指定 Agent | `lib/wf-dispatch.sh:203` 解析參數，`:305` 實作 `--agent` 不讀設定檔，`:312` 起解析角色設定，`:321` 實作 reviewer 沿用 auditor。對應測試見 `tests/test-adapter.sh:330`、`:356`。 |
| 七種 Agent 組合 | `tests/test-adapter.sh:175` 起涵蓋三 Agent、三種雙 Agent、三種單 Agent。既有受審版本 log 記錄全部通過；本輪未能完整重跑。 |
| 同 Agent 的獨立唯讀審計 | `tests/test-adapter.sh:278`、`:296` 檢查 host 與 auditor 相同時仍呼叫 CLI、帶唯讀參數且不帶續接參數。執行位置見 `lib/wf-dispatch.sh:470`、`:486`。 |
| 續接、擴權及非唯讀護欄 | `lib/wf-dispatch.sh:88` 起檢查 argv。本輪在記憶體載入原始函式：正常 Claude／Codex 指令均 **exit 0**；`--continue`、`--teleport=session-1`、停用沙盒旗標及 adapter 夾帶 `--` 均 **exit 4**。 |
| prompt 僅作資料傳遞 | `lib/wf-dispatch.sh:470`、`:486` 均使用 `"${CMD[@]}" -- "$PROMPT_TEXT"`；`:97` 禁止 adapter 提前加入 `--`。`tests/test-adapter.sh:853` 起驗證兩種輸出模式的 `--continue`／`--help` prompt 位於終止符後，並檢查輸出。第 3 輪問題已解除。 |
| 錯誤碼與 AGY 降級 | 本輪直接執行調度器：缺設定 **exit 2** 且提示 `install.sh`；未知 Agent **exit 2**；限制 PATH 後缺 Codex CLI **exit 3**；AGY **exit 5**，明確要求 host 開獨立唯讀子任務。實作見 `lib/wf-dispatch.sh:313`、`:349`、`:454`。 |
| 模型優先順序及 dry-run | `lib/wf-dispatch.sh:405` 實作 `--model` 優先於 tier；`:427` 限制模型旗標。Claude、Codex 本輪以 `--tier high --model audit-model --dry-run` 均 **exit 0**，使用指定模型，並輸出 agent、isolation、command。`--model --continue` 為 **exit 4**。 |
| 執行失敗與輸出檢查 | `lib/wf-dispatch.sh:472` 傳遞 CLI 失敗；`:476`、`:490` 拒絕空輸出或缺檔。測試見 `tests/test-adapter.sh:763`、`:810`；受審版本 log 記錄通過。 |
| Bash 3.2 與語法 | 本機 `/bin/bash` 為 **3.2.57**。兩個新增檔案分別執行 `/bin/bash -n`，均 **exit 0**。完整 Bash 3.2 執行證據來自既有 log；ShellCheck 尚待驗證。 |
| 修改邊界與工作樹 | `git diff --name-only df6ae28..HEAD` 僅列 `lib/wf-dispatch.sh`、`tests/test-adapter.sh`。`git diff --check df6ae28..HEAD`、`git diff --exit-code HEAD` 均 **exit 0**；`git status --porcelain --untracked-files=all` **exit 0、空輸出**。 |

本輪支持 **AC-2 的 M2 調度器部分通過**；AC-4 的語法與既有 Bash 3.2 測試證據成立，ShellCheck 依規劃 A4 留待 CI。其他里程碑負責的安裝、文件、入口整合及全量回歸，不納入本輪完成宣告。

### 執行紀錄與反偷懶核對

已核對 `logs/m2-r4.log`：

- 第 1 行 SHA 與目前 HEAD 相符，工作樹無變更。
- 第 222–223 行：**218 passed、0 failed、RC_ADAPTER=0**。
- 第 348–349 行：**123 passed、0 failed、RC_CONFIG=0**。
- 本輪獨立計數確有 **218、123 筆 `[PASS]`**，與摘要一致。

測試實際呼叫調度器；mock 位於外部 CLI 邊界，並檢查 argv、角色解析、錯誤碼、輸出內容及檔案副作用，未見將調度核心替換成固定結果。新增 prompt 測試亦檢查參數位置，並非只驗證 mock 回傳成功。

相對基準未見既有測試遭刪改、越界修改或未實作佔位符。完整變異測試及歷史先失敗再通過的執行順序，本輪未驗證。

## 3. 問題清單與雙層判定

**[阻塞]：無。**

既有批評已重新對照目前程式：

- 第 3 輪 prompt 注入：兩個執行模式均補上終止符，並有對應測試，已解除。
- 第 2 輪 `--teleport` 漏判：本輪原始函式實測為 **exit 4**。
- 第 1 輪模型旗標注入：目前僅允許 `-m`／`--model`，且完整模型參數加入後才驗證，見 `lib/wf-dispatch.sh:427`、`:438`。
- 原輸出存在性建議已補強，見 `lib/wf-dispatch.sh:490`。

**[建議]：無其他需另列的已確認問題。**

第一層未發現仍成立的驗收失敗、安全缺陷或越界修改；亦未發現符合第二層「重大三條件」的品質問題。沙盒造成的測試啟動失敗列為驗證限制，不當作產品測試失敗。

## 4. 未驗證項目與原因

1. **完整測試未能獨立重跑。** 下列命令均 **exit 1**，因沙盒拒絕建立 `.tmp-scan-quiet.*`，尚未進入測試：

   ```bash
   /bin/bash tests/scan-quiet.sh /bin/bash tests/test-adapter.sh
   /bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh
   ```

   本報告引用的是已核對 SHA 與案例數的既有執行紀錄，不能視為本輪重新執行。

2. **ShellCheck、CI、真實模型整合未驗證。** 本機沒有 `shellcheck`；未啟動付費模型或續接 session。審查包聲稱的真實 CLI prompt 測試，本輪未重做，不作獨立實測結論。

3. **全量既有回歸及變異測試未執行。** 本輪限於 M2；不宣告 AC-5 全量回歸或整個專案完成。

4. **Git 有沙盒診斷。** 上述 Git 命令雖均回傳 0 並取得結果，stderr 仍出現無法建立 `/tmp/xcrun_db-*` 快取的訊息。

審計結論：通過