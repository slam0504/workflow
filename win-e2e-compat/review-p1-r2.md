本輪需修正：前輪 ShellCheck 阻塞已解除，但 M4 的 `ac_*` 路徑處理仍未符合規劃要求。

**審查版本與範圍**

- 目標：`win-e2e-compat-p1` 第 2 輪，依 `git-branch-workflow` 草案 §4.4 審查，非確認輪 3C。
- 基準 SHA：`d0e4ff05f685b2426d2dad64f34f0313751ec6d3`
- 受審 SHA：`4588bdbc8413b50581ba0d4e9c1cea11e2ea11cb`
- 工作目錄：`/Users/eason/playground/workflow-p1`；以下程式路徑均相對此目錄。
- 實測 `git rev-parse HEAD origin/feat/win-e2e-compat-p1-core`：兩者均為受審 SHA。
- 全程未修改檔案，未執行 Git 寫入操作。

已核對指定兩端差異及提交關係。兩端共 19 檔差異，但不能將其中 p2 的反向差異直接判成 p1 越界修改：

```text
git merge-base <基準 SHA> <受審 SHA>
2a64895d2c2f8e9ac5b4fb45edf6f9703f02e7d8

共同起點至基準：11 檔
共同起點至受審：8 檔
兩組檔案交集：[]
```

p1 新增變更的 8 檔符合 `/Users/eason/playground/workflow-records/win-e2e-compat/plan.md:281` 的允許範圍。唯讀的三參數 `git merge-tree` 預覽回傳 exit 0、未出現衝突標記；這不代表已完成實際合併或整合驗證。

**問題清單**

1. **[阻塞] `ac_*` 在正規化前拒絕合法 Windows 路徑，未達 M4 路徑契約。**

   規劃書 `/Users/eason/playground/workflow-records/win-e2e-compat/plan.md:27` 明訂外部路徑接受 `C:\`、`C:/`、`/c/`，順序為 `normalize → validate → test`；`:109` 另要求在 `_wf_validate_safe_abs_path` 前呼叫 `wf_norm_path`。

   實作順序相反：

   - `lib/wf-dispatch.sh:634` 等位置先驗證設定檔原值，到 `:654` 才正規化。
   - 環境變數在 `lib/wf-dispatch.sh:783` 先驗證，到 `:788` 才正規化。
   - `lib/wf-dispatch.sh:306` 會直接拒絕反斜線。

   從實際函式文字載入後，唯讀探針結果：

   ```text
   raw=C:\Gas\ac rc=4 normalized=/c/Gas/ac
   Error: guardrail violation: ac_root contains disallowed character (quote, backslash, or control char)
   ```

   亦透過實際 dispatcher 重現：

   ```bash
   WORKFLOW_AC_ROOT='C:\Gas\ac' \
   WORKFLOW_AC_PYTHON=/usr/bin/python3 \
   /bin/bash lib/wf-dispatch.sh \
     --role auditor --agent codex \
     --workdir /Users/eason/playground/workflow-p1 \
     --prompt-file /Users/eason/playground/workflow-p1/README.md \
     --output /Users/eason/playground/workflow-p1/.scratch/reviewer-never-created.md \
     --dry-run
   ```

   實測 exit 4，輸出上述反斜線錯誤，尚未到 runtime 存在性檢查。

   `tests/test-ac-dispatch.sh:880–883` 新增案例反而要求此輸入被拒絕；交接紀錄 `handoff-p1.md:18` 也記載先驗證再正規化。規劃書 `:278` 的裁示僅處理 CRLF／T6.11，未變更路徑契約。

   **修正條件：**讓合法磁碟機路徑依契約完成正規化，再進行路徑驗證；保留注入字元、控制字元與 traversal 防護，並補齊設定檔及環境變數案例。此項屬第一層「規格或完成條件未達」，不適用第二層重大三條件。

2. **[建議] M5 補上存在路徑的成功流程證據。**

   `teamwork-workflow/tests/selftest.sh:1205` 起新增案例主要以不存在路徑及錯誤訊息驗證正規化順序，例如 `:1206–1211`。這些案例能驗證順序，但無法證明 Windows 路徑可完成產出流程。

   建議於 M8 補上存在之 `C:\`、`C:/`、`/c/` 路徑成功案例及產出內容檢查。規劃書 `plan.md:179–185` 已將 Windows 整合重測安排在 M8，因此本項不另列阻塞。

**驗證結果**

| 本輪執行項目 | 實測結果 |
|---|---|
| 全部追蹤中 Shell 腳本 `/bin/bash -n` | PASS，52 支；Bash 3.2.57 |
| 全部 52 支腳本 `shellcheck -S warning` | exit 0；ShellCheck 0.12.0，前輪 SC2221／SC2222 已解除 |
| `workflow-qa/doc-size-gate.sh --ci` | 通過，9 個規範檔均符合上限 |
| `workflow-qa/check-agent-neutrality.sh --ci` | 通過，11 targets checked、1 exempted |
| `git diff --check <基準 SHA> <受審 SHA>` | exit 0，無輸出 |
| 審查前後 `git status --porcelain=v1 --untracked-files=all` | 均無輸出 |
| `_wf_validate_safe_abs_path` 探針 | `C:/..`、`C:/../foo`、`C:/Gas/../ac` → rc 4；`C:/Gas/ac`、`/opt/ac` → rc 0 |
| Windows 模擬解析 `bash`，PATH=`/bin:/usr/bin` | `/bin/bash`，rc 0；僅證明此輸入 |
| 三支 teamwork 腳本的不存在路徑探針 | 均依預期 exit 1，錯誤中路徑已正規化，見下方 |

M5 探針輸出：

```text
slice-milestone: Error: milestones file not found: /c/wf_nonexistent_win_test/milestones.md
pre-audit:      Error: workdir not found: /d/wf_nonexistent_win_test/repo
invoke-auditor: Error: slice file not found: /c/wf_nonexistent_win_test/slice.md
```

這些是預期拒絕結果，僅證明正規化先於存在性檢查。

前輪 T6.11 修改的授權缺件已補齊：`plan.md:278` 明確核准改測內嵌 CR，與 `tests/test-ac-dispatch.sh:463–469` 相符；本輪不將此項視為未授權刪改測試。

**未驗證項目與原因**

- 未執行 `/bin/bash tests/run-all.sh`、20 支 Shell suites、Python unittest suites：會建立 fixture、暫存目錄或輸出檔，不符合嚴格唯讀限制。寫入位置可見 `tests/helpers.sh:15–20`、`teamwork-workflow/tests/selftest.sh:88–100`、`tests/test_tw_ctx_opt_s3_bdd.py:122`。
- 交接紀錄 `handoff-p1.md:24–30` 所述完整測試通過、267 與 66 項測試結果，屬執行者紀錄，本輪未獨立重現；上述靜態檢查與品質檢查則已重跑。
- 未驗證 Windows Server 2022 真實 `.cmd` 執行、存在路徑完整流程及獨立複製 fallback；Windows 實機重測依 `plan.md:177–199` 留待 M8。
- 未執行實際 squash 合併、合併後完整迴歸或遠端查詢；本輪只核對本機 remote-tracking ref。

**試跑觀察**

系統預設 Git 啟動時嘗試建立 `/tmp/xcrun_db-*` 快取遭唯讀沙箱拒絕；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git`，唯讀查詢成功。此為工具啟動限制，未列為產品缺陷。

審查結論：需修正