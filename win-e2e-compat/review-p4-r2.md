本輪需修正：第 1 輪 B1 的修正通過隔離驗證，但確認強制 Windows 模擬下仍有一項測試失敗，依第一層硬阻塞規則列為阻塞。

**1. 審查版本與範圍**

- 基準 SHA：`aafc52c88f98059bf49182c086355fa83cc1e297`
- 受審 SHA：`aca4ce3ce0d35c286426a275f3ee67fad51cdb55`
- 依據：草案第 4.4 節；本輪為第 2 輪，非確認輪 3C，審查完整基準至受審差異。
- 實測 HEAD、本機遠端追蹤 ref 均等於受審 SHA；`merge-base` 等於基準 SHA；4 個變更檔案均與受審提交內容相同。
- 變更範圍符合 [plan.md:305](/Users/eason/playground/workflow-records/win-e2e-compat/plan.md:305) 與 [第 306 行起的追加裁示](/Users/eason/playground/workflow-records/win-e2e-compat/plan.md:306)，未發現越界修改。

**2. 問題清單**

**[阻塞] B2：`T11.2` 的預期忽略強制 Windows 模擬，造成已知測試失敗。**

[tests/test-adapter.sh:929](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:929) 僅依 `uname` 設定 `is_win_host`；[第 935 行](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:935) 呼叫 dispatcher 時會繼承外層 `WF_TEST_FORCE_WINDOWS=1`。adapter 因而正確追加 Windows 設定，見 [agents.d/codex.sh:43](/Users/eason/playground/workflow-p4/agents.d/codex.sh:43)，但 [tests/test-adapter.sh:940](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:940) 仍要求非 Windows 主機不得出現 `--config`。

本次載入實際 adapter、原本的主機偵測、原斷言與 assertion helpers，在記憶體內以 dispatcher 使用的 `%q` 格式重現：

```text
T11.2 forced-Windows isolated exit=1
HOST=0 OUT=codex exec -C '' -s read-only -o /output --skip-git-repo-check --config windows.sandbox=\"unelevated\"
Summary: 0 passed, 1 failed
[FAIL] T11.2 non-Windows codex dry-run omits --config
```

這是隔離重現，並非完整套件重跑；也與 [handoff-p4.md:23](/Users/eason/playground/workflow-records/win-e2e-compat/handoff-p4.md:23) 記載的實際失敗一致。依本次「測試／驗證失敗一律需修正」規則，不能以其他 236 項通過抵銷。

修正應讓主機情境測試明確隔離強制模擬變數，或讓預期與有效平台判定一致，並保留 Windows 設定的正向驗證。

**[建議]：無新增項目。**

既有問題的查核結果：

- **r1 B1 已修正**：Windows 偵測加入 Bash `OSTYPE`，兩套測試的受限 PATH 也加入 `uname`。證據：[agents.d/codex.sh:43](/Users/eason/playground/workflow-p4/agents.d/codex.sh:43)、[tests/test-adapter.sh:46](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:46)、[tests/test-reviewer-adapter.sh:57](/Users/eason/playground/workflow-p4/tests/test-reviewer-adapter.sh:57)。本次平台分支隔離檢查 9/9 符合預期。
- **r1 S1 已處理**：兩個 assertion helper 僅排除核准配對，原拒絕正則仍保留；本次驗證非法設定、孤立參數及不完整 mock 紀錄仍會失敗。證據：[tests/test-adapter.sh:145](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:145)、[tests/test-reviewer-adapter.sh:150](/Users/eason/playground/workflow-p4/tests/test-reviewer-adapter.sh:150)，隔離檢查合計 14/14 符合預期。

**3. 驗證結果**

| 本次執行項目 | 實測結果 |
|---|---|
| `git diff --check <基準> <受審>` | exit 0，無輸出 |
| 全部追蹤中 shell 檔案 `/bin/bash -n` | 52/52 通過 |
| 同一批檔案 `shellcheck -S warning` | 52 檔，exit 0 |
| 實際 adapter 平台分支隔離檢查 | 9/9 符合預期；含缺少外部工具、OSTYPE、uname fallback 與強制模擬 |
| 實際 `wf_validate_readonly_cmd` 隔離檢查 | 12/12 符合預期 |
| 兩套實際 assertion helper 隔離檢查 | 14/14 符合預期 |
| 強制 Windows 下原 `T11.2` 隔離重現 | **exit 1，失敗** |
| 審查前後工作樹檢查 | `git --no-optional-locks status --porcelain` 均無輸出 |

白名單檢查包含合法配對回傳 0；缺少唯讀旗標、其他設定值、等號形式、短參數、缺值，以及合法配對後追加非法設定、`--yolo` 或 `resume`，均回傳 4。對應實作：[lib/wf-dispatch.sh:130](/Users/eason/playground/workflow-p4/lib/wf-dispatch.sh:130)、[第 174 行](/Users/eason/playground/workflow-p4/lib/wf-dispatch.sh:174)、[第 223 行](/Users/eason/playground/workflow-p4/lib/wf-dispatch.sh:223)。

已讀取交接指定的 [p4-r2-run-all.log](/Users/eason/.gemini/antigravity-cli/brain/1363d6ec-cdb5-4c6a-88b0-2b60f3151908/scratch/p4-r2-run-all.log:393)：第 393 行為 adapter `237 passed, 0 failed`，第 823 行為 reviewer adapter `93 passed, 0 failed`，第 3015–3016 行記錄完整本機檢查通過。這支持歷史執行結果；其中第 375 行的 `T11.2` 走非 Windows、未強制模擬情境，未覆蓋 B2。

**4. 未驗證項目與原因**

- 未重跑 `/bin/bash tests/test-adapter.sh`、`/bin/bash tests/test-reviewer-adapter.sh`、兩者的強制 Windows 版本及 `tests/run-all.sh`：測試會建立、修改與刪除檔案，且執行 `git init`，違反嚴格唯讀限制。證據：[tests/helpers.sh:15](/Users/eason/playground/workflow-p4/tests/helpers.sh:15)、[tests/test-adapter.sh:41](/Users/eason/playground/workflow-p4/tests/test-adapter.sh:41)、[tests/test-reviewer-adapter.sh:54](/Users/eason/playground/workflow-p4/tests/test-reviewer-adapter.sh:54)。
- 未在 Windows Server 2022 與真實 Codex `0.177.3` 重驗可讀取檔案且禁止寫入；本次未操作該環境，交接明列待 M9 執行：[handoff-p4.md:27](/Users/eason/playground/workflow-records/win-e2e-compat/handoff-p4.md:27)。
- 未確認即時遠端已推送狀態；僅確認本機遠端追蹤 ref，未執行會更新 Git 狀態的 `fetch`。
- 未獨立重現交接中的 Python 測試數與 skipped 數；本輪僅讀取既有完整檢查紀錄。

**5. 試跑觀察**

系統 `git` 嘗試建立 `/tmp/xcrun_db-*` 快取時遭唯讀 sandbox 拒絕，後續改用 `/Library/Developer/CommandLineTools/usr/bin/git`。另一次 heredoc 指令因 shell 嘗試建立暫存檔而在執行前遭拒，改以 `python3 -B -c` 完成記憶體內檢查。本次未修改檔案，未執行 Git 寫入或請求升權。

審查結論：需修正