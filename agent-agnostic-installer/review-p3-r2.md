M2 第 2 輪仍有一項第一層阻塞：續接護欄漏判 `--teleport`。原模型旗標注入缺陷已有修正。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p3`，實體路徑為 `/private/tmp/workflow-p3`。
- 受審 SHA：`df900a390c0e39ce293a96f9fec0162c7749f6e2`。
- 比較基準：`df6ae28`；另核對第 1 輪版本 `95c5058` 至本輪的修正。
- 已讀指定的 `request.md`、`milestones.md`、`audit-checklist.md`，以及同一 run 目錄的 `audit-m2-r1.md`、`review-pack.md`、`logs/m2-r2.log`。
- 已查閱調度器、測試、直接依賴的共用函式與三個 Agent adapter。

以下程式路徑均相對於 `/tmp/workflow-p3`。全程未修改檔案，未執行 git 寫入。

## 2. 驗收標準逐項核對

| M2 驗收項目 | 證據與結果 |
|---|---|
| 參數、設定檔及明確指定 Agent 的解析 | `lib/wf-dispatch.sh:195`、`:296` 實作兩種解析路徑；`:313` 實作 reviewer 沿用 auditor。對應測試見 `tests/test-adapter.sh:289`、`:309`。完整設定檔流程本輪未能重跑。 |
| 缺設定、缺 CLI 明確失敗 | 本輪實測：不存在的設定檔回傳 **exit 2** 並指向 `install.sh`；以 `PATH=/usr/bin:/bin` 分派 Codex 回傳 **exit 3**。實作見 `lib/wf-dispatch.sh:304`、`:446`。 |
| 唯讀、全新程序及續接護欄 | 正常 dry-run 含 Claude `--permission-mode plan`、Codex `-s read-only`；但仍有續接參數漏判，**未達標，見 B1**。 |
| AGY 隔離降級 | 本輪實測回傳 **exit 5**，列出 prompt／output 路徑，明確要求 host 開獨立唯讀子任務。實作見 `lib/wf-dispatch.sh:341`。 |
| 模型優先順序及 dry-run | Claude、Codex 均以 `--tier high --model audit-model --dry-run` 實測 **exit 0**，使用明確指定模型，並輸出 agent、isolation、command。實作見 `lib/wf-dispatch.sh:397`、`:434`。 |
| 七種 Agent 組合、同 Agent 獨立審計 | `tests/test-adapter.sh:138` 至 `:286` 覆蓋全部組合；同 Agent 案例檢查實際 CLI 呼叫記錄及無續接參數。既有 log 有通過紀錄，本輪未能完整重跑。 |
| 錯誤 adapter、輸出及執行失敗 | 負向測試見 `tests/test-adapter.sh:511`、`:557`、`:673`。本輪記憶體內執行原始組裝區段，確認 `model_flag=--sandbox` 回傳 **exit 4**；file 模式已於 `lib/wf-dispatch.sh:482` 加入輸出存在性與非空檢查。 |
| Bash 3.2、語法、ShellCheck | 本機 `/bin/bash` 為 **3.2.57**；兩個檔案分別執行 `/bin/bash -n` 均 **exit 0**。ShellCheck 未安裝。 |
| 修改邊界及工作樹 | `git diff --name-status df6ae28 HEAD` 僅列新增 `lib/wf-dispatch.sh`、`tests/test-adapter.sh`，符合 M2 邊界。`git diff --exit-code HEAD` 為 0；狀態無項目，但有沙盒快取診斷，詳見第 4 節。 |

### 執行證據與反偷懶檢查

既有 `logs/m2-r2.log`：

- 第 1 行記錄本輪受審 SHA。
- 第 157–158 行記錄 adapter 測試 **153 passed／0 failed、RC=0**。
- 第 283–284 行記錄共用函式測試 **123 passed／0 failed、RC=0**。

本輪獨立計數，兩段分別確有 **153、123 筆 `[PASS]`**。這是既有紀錄的內容核對，不能替代本輪重跑。

測試實際呼叫調度器，mock 位於外部 CLI 邊界；有檢查 argv、輸出內容、錯誤碼與檔案副作用，未見將調度核心替換成固定結果。比較 diff 未見修改既有測試或刪除斷言；未執行檔案變異測試。

## 3. 問題清單

### [阻塞] B1：續接護欄仍接受 `--teleport`

**證據：`/tmp/workflow-p3/lib/wf-dispatch.sh:97`。**

本輪從受審原始碼擷取 `wf_validate_readonly_cmd`，在記憶體中執行，未修改 adapter、未啟動模型 session：

```text
claude -p --permission-mode plan -r session-1
→ exit 4

codex exec -s read-only --dangerously-bypass-approvals-and-sandbox
→ exit 4

claude -p --permission-mode plan --teleport session-1
→ exit 0

claude -p --permission-mode plan --teleport=session-1
→ exit 0
```

前兩組證明第 1 輪指出的具體案例已修正；後兩組證明「拒絕任何續接旗標」仍未達成。

本輪 `claude --help` **exit 0**，明確將 `--teleport [session]` 說明為恢復 teleport session。這不是僅因參數名稱而推測其用途。

`tests/test-adapter.sh:511` 起的錯誤 adapter 案例未涵蓋 `--teleport`。目前內建 adapter 沒有加入此參數；缺陷位於 M2 明確要求的「錯誤 adapter 必須被護欄拒絕」路徑。

**雙層判定：第一層阻塞。** 此項直接違反 M2 子任務 2 與反自我審查要求，不需套用第二層重大三條件。應補齊此續接形式的拒絕邏輯與負向測試。

### 第 1 輪其他發現的重新查證

- **原 B2 已修正：** `lib/wf-dispatch.sh:419` 限制模型旗標只能為 `-m`／`--model`，`:430` 在模型參數組裝後驗證。記憶體內重現原注入案例，現回傳 **exit 4**。
- **原 S1 已補強：** `lib/wf-dispatch.sh:482` 拒絕缺少或空白輸出檔；測試位於 `tests/test-adapter.sh:724`、`:737`，既有 log 記錄通過，本輪未重跑。

**[建議]：無其他需另列的已確認問題。**

## 4. 未驗證項目與原因

1. **完整測試與 quiet-error 掃描未完成。** 本輪兩個命令均 **exit 1**：

   ```text
   /bin/bash tests/scan-quiet.sh /bin/bash tests/test-adapter.sh
   /bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh
   ```

   原因均為唯讀沙盒拒絕建立 `.tmp-scan-quiet.*`，尚未進入測試。這是環境限制，不判為產品測試失敗，也未提升權限重跑。

2. **ShellCheck 未驗證。** 本機找不到 `shellcheck`；依規劃仍待 CI 執行，不能宣稱 AC-4 全數完成。

3. **真實模型服務整合及完整變異測試未驗證。** 本輪只執行唯讀分支、dry-run、CLI help 與記憶體內原始碼查證。

4. **Git 有環境診斷。** 命令可取得 SHA、diff 與狀態，但 stderr 出現無法建立 `/tmp/xcrun_db-*` 快取的訊息；未將其包裝為無診斷的完整驗證通過。

本輪結論由已定位且已重現的 B1 決定，並非因沙盒限制或未執行測試而判定。

審計結論：需修正