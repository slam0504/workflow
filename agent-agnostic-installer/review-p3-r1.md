M2 第 1 輪需修正：發現兩項第一層阻塞，皆涉及規格要求的唯讀與獨立 session 護欄。

## 1. 審查範圍與依據

受審目錄：`/tmp/workflow-p3`，實體路徑為 `/private/tmp/workflow-p3`。

受審版本：`95c5058796e18d851cd181f8b2b801f2c5989861`；比較基準：`df6ae28`。

已讀依據：

- 指定的 `request.md`：AC-2、AC-4 與反自我審查限制。
- 指定的 `milestones.md`：介面契約 §3、§5、§8，以及 M2 全部子任務、檔案邊界與驗收指令。
- 指定的 `audit-checklist.md`：讀檔舉證、對抗查證及雙層阻塞判定。
- 同一 run 目錄的 `review-pack.md`、`logs/m2-r1.log`。

完整閱讀新增調度器、測試，以及直接使用的共用函式庫與三個 adapter。全程未修改檔案、未執行 git 寫入。

## 2. 驗收標準逐項核對

| 核對項目 | 證據與結果 |
|---|---|
| 參數解析、設定檔與 `--agent` 解析 | `/tmp/workflow-p3/lib/wf-dispatch.sh:163`、`:255`：實作兩種解析路徑，reviewer 未設定時沿用 auditor。測試位於 `tests/test-adapter.sh:284`、`:304`。完整設定檔路徑本次未能重跑。 |
| 缺設定、缺 CLI 明確失敗 | 本次直接執行：指定不存在的 `--config` 回傳 **exit 2**，訊息指向 `install.sh`；以 `PATH=/usr/bin:/bin` 執行 Codex 分派回傳 **exit 3**，明確指出 CLI 不存在。對應實作為 `lib/wf-dispatch.sh:264`、`:394`。 |
| 全新程序、唯讀與續接護欄 | 內建正常指令含唯讀參數；但對抗測試證明護欄漏判，且完整指令組裝後未重新驗證。**未達標，見 B1、B2。** |
| AGY 隔離降級 | 本次直接執行 AGY auditor 分派，回傳 **exit 5**，列出 prompt／output 路徑，並要求 host 開獨立唯讀子任務。對應 `lib/wf-dispatch.sh:300`。 |
| `--model`／`--tier` 優先順序與 dry-run | 本次 Claude、Codex 均以 `--model audit-model --tier high --dry-run` 執行，**exit 0**；指令使用明確指定模型，並輸出 agent、isolation、command。對應 `lib/wf-dispatch.sh:360`、`:382`。 |
| 3／2／1 Agent 與同 Agent 審計測試 | `tests/test-adapter.sh:131` 至 `:279` 涵蓋七種組合；同 Agent 案例檢查程序呼叫記錄及續接參數。既有 log 記錄 **124 passed／0 failed**，但未涵蓋 B1、B2。 |
| Bash 3.2、語法與 ShellCheck | 本機 `/bin/bash` 為 **3.2.57**。兩個新增檔案分別執行 `/bin/bash -n` 均 **exit 0**。ShellCheck 未安裝，未驗證。 |
| 修改範圍與工作樹 | `git diff df6ae28 HEAD --name-status` 僅列兩個允許新增檔案；禁止修改範圍的 diff 為空。`git status --porcelain=v1 --untracked-files=all` 無狀態項目，但 Git 另有沙盒快取診斷，詳見未驗證項目。 |

反偷懶檢查結果：測試實際呼叫調度器，mock 位於外部 CLI 邊界，未見把調度核心本身替換成固定結果。獨立計數既有 log，確有 **124／123 筆 `[PASS]`**，與摘要一致；這只能證明既有紀錄內容一致，不能代替本次重跑或證明測試完整。

## 3. 問題清單

### [阻塞] B1：漏判實際可用的續接與停用沙盒參數

證據：`/tmp/workflow-p3/lib/wf-dispatch.sh:97`、`/tmp/workflow-p3/lib/wf-dispatch.sh:101`。

在記憶體中載入原始 `wf_validate_readonly_cmd` 函式，直接測試，兩組皆回傳 **0**：

```text
claude -p --permission-mode plan -r session-1
codex exec -s read-only --dangerously-bypass-approvals-and-sandbox
```

本次本機 CLI help 查證：

- `claude --help`，exit 0：`-r` 是 `--resume` 的別名。
- `codex exec --help`，exit 0：`--dangerously-bypass-approvals-and-sandbox` 會停用沙盒及確認提示。

因此這些參數具有規格禁止的實際語意，並非僅名稱可疑。未執行任何續接或停用沙盒的真實 session。

現有負向測試未涵蓋這兩組參數：`/tmp/workflow-p3/tests/test-adapter.sh:494`、`:509`。

**判定：第一層阻塞。** 違反 M2「拒絕任何續接旗標」及強制唯讀要求。應補齊實際 CLI 參數檢查與對應負向測試。

### [阻塞] B2：唯讀驗證後仍可加入改變權限的 adapter 參數

證據：`/tmp/workflow-p3/lib/wf-dispatch.sh:356`、`/tmp/workflow-p3/lib/wf-dispatch.sh:370`、`/tmp/workflow-p3/lib/wf-dispatch.sh:378`。

程式先驗證 `CMD`，再取得 adapter 的 `model_flag` 並附加參數；後段只排除部分續接旗標，未檢查權限旗標，也未重新驗證完整指令。

本次在記憶體執行原始組裝區段，以錯誤 adapter 回傳 `model_flag=--sandbox`，模型值設為 `workspace-write`，得到：

```text
FINAL_ARGV: <codex> <exec> <-s> <read-only> <--sandbox> <workspace-write>
FINAL_REVALIDATE_RC=4
```

也就是原程式會繼續傳遞一組**自身驗證器會拒絕**的完整參數。此重現未執行真實 CLI，亦未修改 adapter 檔案。

**判定：第一層阻塞。** M2 明確要求錯誤或被改成非唯讀的 adapter 必須被拒絕。應在全部參數組裝完成後驗證，並限制模型參數介面只能表達模型選擇；補上此路徑的負向測試。

### [建議] S1：file 模式缺少輸出存在性與非空檢查

證據：`/tmp/workflow-p3/lib/wf-dispatch.sh:423`。

file 模式只檢查 CLI exit code；CLI 回傳 0 卻未產生報告時，調度器仍會成功結束。stdout 模式已有非空檢查，兩者行為不一致。

建議加入「CLI exit 0，但沒有輸出／輸出為空」測試。依第二層判定，本項不列阻塞：後續 Teamwork 入口另規劃產物驗證，尚不能認定後續關卡必然抓不到。

## 4. 未驗證項目與原因

- **完整測試與 quiet-error 掃描未完成。** 下列兩個命令均 **exit 1**，原因是唯讀沙盒拒絕建立 `.tmp-scan-quiet.*`，尚未進入測試：

  ```text
  /bin/bash tests/scan-quiet.sh /bin/bash tests/test-adapter.sh
  /bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh
  ```

  此為環境限制，不判作產品測試失敗。既有 `logs/m2-r1.log:128`、`:254` 記錄 124／123 個斷言通過，屬既有執行證據。

- **ShellCheck 未執行：** 本機找不到 `shellcheck`；不能宣稱 AC-4 全數通過。
- **真實模型服務整合、檔案變異測試與歷史測試先失敗再通過的順序未驗證：** 本次僅執行唯讀分支、dry-run、CLI help 與記憶體內對抗測試。
- **Git 環境診斷：** Git 命令可回傳 SHA、diff 與狀態，但 stderr 出現無法建立 `/tmp/xcrun_db-*` 快取的訊息；未將其計入產品 quiet-error 驗證通過。

B1、B2 已有原始碼定位及對抗重現，依第一層規則必須修正；結論不依賴第二層三條件，也未因既有測試通過紀錄而豁免。

審計結論：需修正