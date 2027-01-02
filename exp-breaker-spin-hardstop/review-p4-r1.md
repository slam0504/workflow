本輪需修正：已確認實質變更可能被誤判為空轉，且量化實驗報告未滿足核准規格。既有測試通過紀錄不抵銷這些缺失。

基準 SHA：05e038362bde4d2e4ab66a23b6587d55e71adad1
受審 SHA：9ad3421cd068f583556483327391989170dbbbf7

以下相對路徑均以 `/Users/eason/playground/workflow-p4` 為根目錄；紀錄檔位於 `../workflow-records/exp-breaker-spin-hardstop/`。

**問題清單**

1. **[阻塞] 實質 binary 變更被判為 `EMPTY`，會錯誤觸發硬停派。**  
   `teamwork-workflow/skill/scripts/pre-audit.sh:2038–2051` 只保留文字 diff 的增刪行，忽略 binary、模式等變更；`:2070–2074` 因此將它們判為 `EMPTY`。  
   本輪將原始指紋計算區段抽出，在記憶體中餵入同一 binary 檔案兩個不同版本的 Git diff，再呼叫實際領域判定，實測 exit `0`：
   ```text
   production fingerprint block, two distinct binary edits: ['EMPTY', 'EMPTY']
   domain result: True ['no_progress_rounds:2>=2']
   ```
   這會將有進展的兩輪修改當成空轉，接著經 `pre-audit.sh:2222` 寫入硬停派。應保留能區分實質變更的指紋資訊，並補上對應回歸測試。屬第一層「規格行為未達」。

2. **[阻塞] EBSH_S05_1 結構化報告缺少必要明細，且執行後被刪除。**  
   核准規格 `docs/acceptance/exp-breaker-spin-hardstop.md:94` 要求輸出含各項分子／分母的結構化 JSON 報告。但：
   - `tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1242–1247` 的 `wasted_round_reduction` 沒有分子、分母。
   - `:1263–1266` 只檢查 `all_passed` 與四項指標數量，抓不到上述缺漏。
   - `:1267–1268` 最後呼叫清理；`:73–74` 會刪除包含 `report.json` 的整個目錄。

   因此報告短暫存在且不完整，無法交付核准規格要求的實驗產物。應保留完整報告，包含節省輪數、基準輪數及可追溯明細，並驗證這些欄位。屬第一層「完成條件未達」。

3. **[阻塞] 新增暫存檔仍使用系統暫存位置。**  
   `teamwork-workflow/skill/scripts/pre-audit.sh:1951` 新增：
   ```bash
   mktemp "${TMPDIR:-/tmp}/preaudit-breaker-out.XXXXXX"
   ```
   未設定 `TMPDIR` 時必定使用 `/tmp`，已設定時也未限制在工作目錄內。這違反本次提供的 AGENTS.md 暫存位置規則；規劃書 `docs/plans/exp-breaker-spin-hardstop-plan.md:25` 亦要求測試資料隔離且禁止寫入 `/tmp`。既有腳本採相同模式不能豁免新增程式碼。應將本次新增暫存檔放在工作目錄內的隔離位置。

4. **[建議] 外層攔截量測應確認拒絕原因，避免把任意失敗算成成功攔截。**  
   `tests/test_exp_breaker_spin_hardstop_p4_bdd.py:1200–1209` 將「非零 exit 且無輸出檔」均計為未繞過；缺少相依工具或其他入口錯誤也可能符合。建議逐探針檢查預期 exit 與 hard-stop／授權拒絕訊息。此項本身未證明目前實測結果錯誤，列為建議。

**BDD 第 9 節逐項核對**

| 項目 | 審查結果與證據 |
|---|---|
| v4-1 實際使用情境 | 涵蓋心跳、跨輪歷史、停派後重送、相容性與量化實驗；規格 `:69–95`、測試 `:377–844`。 |
| v4-2 關鍵斷言 | S04 檢查實際檔案與入口結果；S05 報告斷言不足，見問題 2；攔截量測限制見問題 4。 |
| v4-3 紅燈原因 | `red-p4.md:28–30` 分別為尚不支援 `--run-dir`、未知選項、語料不存在；紅燈版本腳本確實以未知選項 exit `1`。原因對應未實作行為。 |
| v4-4 規格與核准一致 | `ac_trace.py --verify-chain` 實測 exit `0`；核准紀錄 `:5–6` 與驗收報告 `:16–18` 相符。 |
| v4-5 資料來源 | 已讀取 `.scratch/ac-runs/a284e107/data-sources.jsonl:1–4`，四案均宣告 `fake`，符合合成 repo、語料及 mock CLI 的測試程式。mock 未替代斷路器或停派腳本本體。 |
| v4-6 測試清單完整 | `ac_trace.py --coverage-only` 實測 exit `0`，10 案例／10 列；本輪新增四案均登記。 |
| v4-7 紅燈後測試修改 | 紅燈 commit 至 HEAD 的 p4 測試檔 `git diff --quiet` exit `0`，未修改。 |
| v5-1 全版本逐版核對 | 紀錄目錄僅有 v1；以該檔執行 `--verify-chain` exit `0`。 |
| v5-2 非情境區段 | 已讀取規格 `:1–25`；未發現隱藏的案例判定規則；規格在本輪 diff 中未變更。 |
| v5-3 完整整合驗證指令 | 規劃書 `:6–9` 含逐版核對、完整 `--run` 與 `tests/run-all.sh`，未使用 `--cases`／`--regression` 或改寫結束碼。執行仍待 4.6。 |
| v5-4 跨階段測試削弱 | 基準至 HEAD 的 p1、p2、p3 測試檔 diff 為空；p4 紅燈後亦未變更。 |
| v5-5 既有案例行為 | S05_2 依規格 `:95` 執行五項既有檢查；測試 `:1278–1292` 未更改其通過條件。 |
| v5-6 核准紀錄版本身分 | 紀錄 worktree 的 `git ls-files --error-unmatch`、`git diff --exit-code HEAD` 均 exit `0`；該檔僅有建立 commit `8eeae48`。無較早版本或延後驗證例外。 |

**本輪實際執行的驗證**

- `bash -n teamwork-workflow/skill/scripts/pre-audit.sh`：exit `0`。
- `shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh`：exit `0`。
- Python AST 解析 p4 測試：exit `0`。
- 基準至受審版本 `git diff --check`：exit `0`。
- `ac_trace.py --verify-chain …/acceptance-approval-v1.md`：exit `0`。
- `ac_trace.py --coverage-only …`：exit `0`；僅證明 ID／名稱對照，非驗收。
- `l0-circuit-breaker.py --batch tests/fixtures/exp_breaker_spin/replay_corpus.json --thresholds teamwork-workflow/skill/config/thresholds.json`：exit `0`，34 組、22 負例、12 正例；誤報率 `0`、召回率 `1`、浪費輪數減少率 `0.515625`，`trace_path=null`。
- 記憶體內 binary 指紋反例：exit `0`，重現問題 1；未寫入任何檔案。
- 最後 `git --no-optional-locks status --porcelain`：exit `0`、無輸出。

變更僅有規劃允許的四個檔案；三筆階段 commit 均有連續 `Refs`／`Phase` trailer，與交接紀錄相符。證據：`git diff --name-status`、`git log --format=full`，均 exit `0`。

**已讀取的歷史驗證證據**

- `.scratch/ac-runs/a284e107/junit.xml:3–7`：四測試、失敗／錯誤／略過均為 `0`，與 `acceptance-run-p4.md:9–14` 一致。
- 指定機械審查包引用的 `logs/m4-r1-verify.log.S2lxrA:4–6` 記錄 10 tests／OK；`:249` 記錄 selftest `241/0`；`:289`、`:301`、`:315` 分別記錄跨倉檢查 `37/0`、`4/0`、`13/0`。這些是既有紀錄，非本輪重跑。

**未驗證項目與原因**

- 未重跑四案完整 BDD、單筆 CLI→metrics 重播、五項外層探針、品質／子系統套件、selftest、跨倉 E2E：它們會建立或刪除檔案，部分會初始化及提交合成 Git repo，違反本輪嚴格唯讀要求。
- 未執行 `pre-audit.sh --run-dir` 端到端：會更新心跳、歷史、遙測、停派與審查包。
- 未執行完整 `ac_trace.py --run`、`tests/run-all.sh`、Final Audit；交接紀錄將其安排於 4.6，不能將目前部分驗收視為整合驗收完成。證據：`handoff-p4.md:13–18`、`acceptance-run-p4.md:1–3`。
- 未重新驗證歷史 stash 的原始身分及內容；機械審查包 `:74` 仍列有一筆 stash 紅旗。本輪未操作 stash。

**試跑觀察**

初次使用系統 Git wrapper 出現 xcrun 暫存快取建立遭拒訊息；後續直接使用 Command Line Tools 的 Git，讀取檢查正常。未要求解除唯讀限制，未執行任何檔案修改或 Git 寫入。

審查結論：需修正