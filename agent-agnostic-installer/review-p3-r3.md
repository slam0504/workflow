M2 第 3 輪仍有一項第一層阻塞：prompt 在護欄檢查後才加入 CLI 參數，可能被解讀為續接旗標。第 2 輪的 `--teleport` 漏判已修正。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p3`，實體路徑 `/private/tmp/workflow-p3`。
- 受審 SHA：`4e9317e9e87dc16502e94676d84bd08496bc8017`。
- 比較基準：`df6ae28`；另核對 `df900a3..HEAD` 的本輪修正。
- 已讀使用者指定的 `request.md`、`milestones.md`、`audit-checklist.md`，以及同一 run 目錄的前兩輪報告、`review-pack.md`、`logs/m2-r3.log`。
- 已讀完整調度器及 adapter 測試、直接依賴的設定解析函式、三個內建 adapter 與測試 helper。

本次是一般第 3 輪審計，非限定 diff 的 `3C`。全程未修改檔案，未執行 git 寫入。以下程式路徑均相對於 `/tmp/workflow-p3`。

## 2. 驗收標準逐項核對

| M2 驗收項目 | 證據與判定 |
|---|---|
| 參數、設定檔及 `--agent` 解析 | `lib/wf-dispatch.sh:199`、`:300` 實作兩種入口；`:317` 實作 reviewer 沿用 auditor。對應測試見 `tests/test-adapter.sh:289`、`:309`。完整設定檔測試本輪未能重跑。 |
| 缺設定、未知 Agent、缺 CLI 明確失敗 | 本輪實測：不存在的 `--config` 為 **exit 2**，訊息指向 `install.sh`；未知 Agent 為 **exit 2**；以 `PATH=/usr/bin:/bin` 分派 Codex 為 **exit 3**。實作見 `lib/wf-dispatch.sh:303`、`:309`、`:450`。 |
| 唯讀、全新程序及續接護欄 | 正常 dry-run 含 Claude `--permission-mode plan`、Codex `-s read-only`；續接檢查見 `lib/wf-dispatch.sh:88`。但 prompt 未納入安全的參數傳遞，**未達標，見 B1**。 |
| AGY 隔離降級 | 本輪分派 `--agent agy` 為 **exit 5**，列出 prompt／output，明確要求 host 開獨立唯讀子任務。實作見 `lib/wf-dispatch.sh:345`。 |
| 模型優先順序與 dry-run | Claude、Codex 均以 `--tier high --model audit-model --dry-run` 實測 **exit 0**，使用指定模型，輸出 agent、isolation、command。實作見 `lib/wf-dispatch.sh:401`、`:438`。 |
| 七種 Agent 組合、同 Agent 獨立審計 | `tests/test-adapter.sh:138` 起涵蓋七種組合；`:236` 起檢查同 Agent 的 CLI 呼叫與無續接參數。既有 log 記錄通過，本輪未能完整重跑。 |
| 錯誤 adapter、執行失敗與輸出檢查 | 負向案例見 `tests/test-adapter.sh:475`；執行及輸出案例見 `:699`。`lib/wf-dispatch.sh:472`、`:486` 拒絕缺少或空的輸出。 |
| Bash 3.2、語法、ShellCheck | 本機 `/bin/bash` 為 **3.2.57**；兩個新增檔案分別執行 `/bin/bash -n` 均 **exit 0**。ShellCheck 未安裝。 |
| 檔案邊界及工作樹 | `git diff --name-only df6ae28..HEAD` 僅列 `lib/wf-dispatch.sh`、`tests/test-adapter.sh`，符合 M2 邊界。`git diff --exit-code HEAD` 為 **0**，狀態無變更項目；Git 另有沙盒診斷，詳見第 4 節。 |

AC-2 因 B1 尚未達標；AC-4 的語法檢查通過，完整執行及 ShellCheck 仍有驗證限制。AC-1、AC-3、AC-5 的其他里程碑交付不在本輪完成判定範圍。

### 執行結果與反偷懶核對

已核對 `logs/m2-r3.log`：

- 第 1 行 SHA 與本輪受審版本相符。
- 第 182–183 行：adapter 測試 **178 passed／0 failed、RC_ADAPTER=0**。
- 第 308–309 行：共用函式測試 **123 passed／0 failed、RC_CONFIG=0**。

本輪獨立計數確有 **178、123 筆 `[PASS]`**，與摘要一致。這是既有執行紀錄的內容核對，不能代替本輪重跑。

測試實際呼叫調度器，mock 位於外部 CLI 邊界，並檢查 argv、輸出內容、錯誤碼及檔案副作用，未見把調度核心替換成固定結果。Diff 未見刪改既有測試或越界修改。未執行檔案變異測試，不能宣稱已證明所有核心分支遭破壞時都會失敗。

## 3. 問題清單

### [阻塞] B1：prompt 可繞過護欄，被 CLI 解讀為選項

**證據：`/tmp/workflow-p3/lib/wf-dispatch.sh:434`、`:456`、`:466`、`:482`。**

程式先驗證 `CMD`，之後才讀取 prompt，執行：

```bash
"${CMD[@]}" "$PROMPT_TEXT"
```

兩個執行模式都沒有使用選項終止符 `--`，也未以其他方式保證 prompt 只被當成資料。Shell 雙引號只保證它是一個參數，無法阻止 CLI 將該參數解讀為選項。

本輪在記憶體載入受審原始驗證函式及 Claude adapter，結果為：

```text
內建 Claude CMD 通過護欄：exit 0
之後附加 prompt=--continue：
claude -p --permission-mode plan --tools Read,Glob,Grep
  --output-format text --no-session-persistence --continue

若把 --continue 納入驗證：exit 4
```

另外實際執行：

```bash
claude -p --permission-mode plan --tools Read,Glob,Grep \
  --output-format text --no-session-persistence --help
```

**exit 0，輸出 CLI help**，證明最後一個參數確實會被解析為選項。`claude --help` 本輪亦為 **exit 0**，明列 `--continue` 會續接目前目錄最近的對話。

因此，prompt 檔內容若為 `--continue`，組出的實際指令會包含規格禁止的續接旗標。現有測試 prompt 固定為一般文字（`tests/test-adapter.sh:44`），未涵蓋此情況。

**雙層判定：第一層阻塞。** 此項直接違反 M2「拒絕任何續接旗標」及獨立乾淨 session 的要求，不需套用第二層重大三條件。

修正應確保 prompt 永遠以資料傳遞，並加入以 `--continue`、`--help` 為 prompt 內容的測試，驗證 CLI 收到的是原始 prompt。單純把 prompt 文字加入旗標黑名單，會錯誤拒絕合法內容。

本輪未實際啟動續接 session；上述續接風險依據為原始碼、實際 argv 組裝及本機 CLI 選項定義。

### 既有批評重新查證

- **第 2 輪 B1 已修正：** `lib/wf-dispatch.sh:97` 已拒絕 `--teleport` 及其等號形式；本輪記憶體內重測 `--teleport=session-1` 為 **exit 4**。
- **第 1 輪模型旗標問題已修正：** `lib/wf-dispatch.sh:423` 限制模型旗標為 `-m`／`--model`，`:434` 位於模型組裝之後。
- **第 1 輪輸出檢查建議已補強：** `lib/wf-dispatch.sh:486` 檢查檔案存在且非空。

**[建議]：無其他需另列的已確認問題。**

## 4. 未驗證項目與原因

1. **完整測試及 quiet-error 掃描未完成。** 下列命令均 **exit 1**：

   ```bash
   /bin/bash tests/scan-quiet.sh /bin/bash tests/test-adapter.sh
   /bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh
   ```

   原因為唯讀沙盒拒絕建立 `.tmp-scan-quiet.*`，尚未進入測試。此為環境限制，不判為產品測試失敗，亦未提升權限重跑。

2. **ShellCheck、CI 與真實模型整合未驗證。** 本機無 `shellcheck`；本輪未執行付費模型呼叫、實際續接 session 或完整端到端輸出流程。

3. **變異測試及歷史先失敗再通過的順序未驗證。** 本輪僅核對現有測試、既有 log、唯讀分支及記憶體內對抗案例。

4. **Git 有環境診斷。** SHA、diff、狀態命令可取得結果，但 stderr 出現無法建立 `/tmp/xcrun_db-*` 快取的訊息；未將其宣稱為無診斷的完整驗證。

本輪判定依據是已定位的 B1，並非沙盒限制或單純缺少測試重跑。

審計結論：需修正