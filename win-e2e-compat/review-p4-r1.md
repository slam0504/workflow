本輪需修正：確認一項新增 Windows 測試失敗問題。生產程式的參數產生與精準白名單檢查通過本次隔離驗證，但完整套件與 Windows 實機未重跑。

**1. 審查版本與範圍**

- 基準 SHA：`aafc52c88f98059bf49182c086355fa83cc1e297`
- 受審 SHA：`1af28a1e3049d44d9504401b1aaf96944a206b99`
- 依據：git-branch-workflow 草案第 4.4 節；本輪為第 1 輪，非 3C。
- 實測 `git rev-parse HEAD`、受審 SHA 的父提交與本機遠端追蹤 ref，均符合指定版本；審查前後 `git --no-optional-locks status --porcelain` 均為空輸出。
- diff 僅包含 `agents.d/codex.sh`、`lib/wf-dispatch.sh`、`tests/test-adapter.sh`，符合 [plan.md:209](/Users/eason/playground/workflow-records/win-e2e-compat/plan.md:209) 的允許清單。

**2. 問題清單**

**[阻塞] B1：Windows 的新增 `T11.2` 與測試 PATH 設定不相容，會失敗。**

證據鏈：

- [tests/test-adapter.sh:46](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:46) 建立 `CLEAN_BIN` 的工具清單未包含 `uname`。
- [tests/test-adapter.sh:913](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:913) 在外層環境判定 Windows，隨後於第 918 行以 `PATH="$CLEAN_BIN"` 執行 dispatcher。
- [agents.d/codex.sh:46](/Users/eason/playground/workflow-p4/agents.d/codex.sh:46) 依賴 `uname` 判定 Windows；找不到時保留 `is_win=0`，不追加設定。
- [tests/test-adapter.sh:925](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:925) 的 Windows 分支卻要求輸出包含該設定。

本次從實際檔案載入 adapter、原斷言與 assertion helper，在記憶體中重現缺少 `uname` 的子程序 PATH，並依 dispatcher 的 `%q` 格式產生輸出：

```text
mode=no_uname [DRY-RUN] command: codex exec -C /workspace -s read-only -o /output.md --skip-git-repo-check < <prompt>
[FAIL] T11.2 Windows codex dry-run includes --config windows.sandbox=unelevated
mode=has_uname ... --config windows.sandbox=\"unelevated\" < <prompt>
[PASS] T11.2 Windows codex dry-run includes --config windows.sandbox=unelevated
SUMMARY PASS=1 FAIL=1
```

這是隔離重現，並非 Windows 完整套件實測。原套件遇到此失敗會由 [tests/helpers.sh:195](/Users/eason/playground/workflow-p4/tests/helpers.sh:195) 回傳非零，且它列於 [tests/run-all.sh:71](/Users/eason/playground/workflow-p4/tests/run-all.sh:71) 的必要套件中。依第一層「測試／驗證失敗」判定阻塞。

修正時須讓測試子程序能可靠辨識 Windows，並保留對精準白名單以外設定的拒絕檢查。

**[建議] S1：修正交接紀錄對既有四項斷言的失敗預判。**

[handoff-p4.md:9](/Users/eason/playground/workflow-records/win-e2e-compat/handoff-p4.md:9) 預告四項既有斷言會匹配新增的 `ARG=--config`。正則確實會匹配該參數，見 [tests/test-adapter.sh:148](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:148) 與 [tests/test-reviewer-adapter.sh:153](/Users/eason/playground/workflow-p4/tests/test-reviewer-adapter.sh:153)；但目前兩套測試的受限 PATH 都未提供 `uname`，不能據此直接認定四項在原生 Windows 必然失敗。

應區分「設定有產生時的正則衝突」與本次確認的 `T11.2` 問題。若修正 PATH 後確實觸發既有斷言，須精準排除獲准的參數配對，並由整合者處理跨出本階段檔案清單的修改授權。

**3. 驗證結果**

| 檢查 | 本次結果 |
|---|---|
| SHA、父提交、變更檔案與工作樹 | 符合；三個受審檔案內容逐一比對指定 SHA，全部相同 |
| `git diff --check <基準> <受審>` | exit 0，無輸出 |
| `/bin/bash -n` 全部追蹤中 shell 檔案 | 52/52 通過 |
| `shellcheck -S warning` 同一批檔案 | 52 個，exit 0 |
| 實際 `wf_validate_readonly_cmd` 隔離檢查 | 10/10 符合預期 |
| adapter 平台分支隔離檢查 | Darwin、Linux 不加設定；MINGW、MSYS、CYGWIN 及強制 Windows 均加設定 |
| 新增 Windows `T11.2` | 缺少 `uname` 時重現失敗，提供 Windows `uname` 回應時通過 |

白名單隔離檢查包含：合法配對回傳 0；其他設定值、`--config=...`、`-c`、附著式 `-c...`、缺值、缺少唯讀旗標，以及合法配對後再接非法設定或 `--yolo`，均回傳 4。對應實作為 [lib/wf-dispatch.sh:130](/Users/eason/playground/workflow-p4/lib/wf-dispatch.sh:130)、[第 174 行](/Users/eason/playground/workflow-p4/lib/wf-dispatch.sh:174) 與 [第 223 行](/Users/eason/playground/workflow-p4/lib/wf-dispatch.sh:223)。

已讀取交接所附的 `p4-r1-run-all.log`：第 388 行記錄 `232 passed, 0 failed`，結尾記錄完整本機檢查通過。這支持交接中的歷史執行結果；該次 `T11.2` 走的是非 Windows 分支（log 第 375 行），未覆蓋 B1。

**4. 未驗證項目與原因**

- 未執行 `/bin/bash tests/test-adapter.sh`、`tests/test-reviewer-adapter.sh` 及完整 `tests/run-all.sh`：會建立、修改與刪除測試檔案，adapter 套件還會執行 `git init`，違反本次嚴格唯讀限制。證據：[tests/helpers.sh:15](/Users/eason/playground/workflow-p4/tests/helpers.sh:15)、[tests/test-adapter.sh:41](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:41)。
- 未在 Windows Server 2022／真實 Codex `0.177.3` 驗證可讀取檔案且禁止寫入：本次未操作該環境；交接也明列待 M9 執行，見 [handoff-p4.md:25](/Users/eason/playground/workflow-records/win-e2e-compat/handoff-p4.md:25)。
- 未向遠端確認已推送狀態：僅確認本機 `origin/feat/win-e2e-compat-p4-codex-win-sandbox` 追蹤 ref 等於受審 SHA，未執行會更新 Git 狀態的 `fetch`。

**5. 試跑觀察**

系統 `git` 啟動時嘗試建立 `/tmp/xcrun_db-*` 快取，遭 sandbox 拒絕。後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀檢查，無須升權。本次未修改檔案或執行 Git 寫入。

審查結論：需修正