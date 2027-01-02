本輪仍需修正：R1 的空轉原因遺失已解決，批次指標語意也已補清；原實作 commit 缺少 `Phase` trailer 的問題仍存在。

基準 SHA：ba405e12d10f8acd7b48d9f321f052c8c2160633
受審 SHA：cd9281cd367749aec6682137dbbae7d6de4ac99a

本輪審查涵蓋基準至受審版本的六個變更檔案，符合 `docs/plans/exp-breaker-spin-hardstop-plan.md:15` 的 p1 範圍。工作目錄 HEAD 與本機遠端追蹤分支均指向受審版本。全程未修改檔案、未執行 git 寫入；結束時 `git status --porcelain --untracked-files=all` exit 0，輸出為空。

**問題清單**

1. **[阻塞] R1 第二項尚未完整解除：原實作 commit 仍缺少必填 `Phase` trailer。**

   本輪實測：

   | 命令 | exit | 輸出 |
   |---|---:|---|
   | `git log -1 --format='%(trailers:key=Phase,valueonly)' 9d8c1ee` | 0 | 空 |
   | `git log -1 --format='%(trailers:key=Phase,valueonly)' HEAD` | 0 | `exp-breaker-spin-hardstop-p1` |

   最新修正 commit 已合規，但新增一筆合規 commit 並未補齊原實作 commit 的 trailer。草案要求階段內 commit 遵循 5.1 格式，見 `git-branch-workflow/git-branch-workflow-draft.md:120`、`:478`；skill 的階段完成條件也要求 commit 符合 5.1。

   `../workflow-records/exp-breaker-spin-hardstop/handoff-p1.md:25` 記載保留歷史、日後 squash 的處理方式，尚不能當成已核准的規範例外。草案禁止 rebase，見 `git-branch-workflow/git-branch-workflow-draft.md:126`，因此應由規範負責人明確核定保留該歷史缺漏的例外並留存紀錄。依目前規範，此項仍屬第一層「完成條件未達」。

沒有新增建議事項。

**R1 其餘項目複核**

- **阻塞 1 已解決。** `active_spin_reasons` 已跨輪傳遞，後續 open、直接探測失敗及 half-open 探測失敗都會保留原因；成功恢復後清空。實作見 `teamwork-workflow/skill/scripts/l0-circuit-breaker.py:437`、`:454`、`:463`、`:474`、`:632`。本輪記憶體查驗中，EMPTY 第 3、4、10 輪均保留 `no_progress_rounds:2>=2`，並產生 `kind="spin_detection"` 約束；成功恢復後原因與約束均清空，查驗程序 exit 0。
- **建議 3 已處理。** 批次標註現已明訂比對最終 `decision.should_trip`，見 `teamwork-workflow/skill/docs/l0-circuit-breaker-spec.md:40`；新增對照測試見 `tests/test_exp_breaker_spin_hardstop_p1_bdd.py:477`。本輪以「已冷卻恢復的負例＋仍觸發的正例」查驗，得到誤報率 `0.0`、召回率 `1.0`、節省率 `0.25`、`ok=true`，程序 exit 0。

**BDD 第 9 節核對**

| 項目 | 結果與證據 |
|---|---|
| 既有 1：實際使用情境 | 同錯震盪、重複 diff、單輪驗證、視窗邊界及冷卻恢復均有對照。`tests/test_exp_breaker_spin_hardstop_p1_bdd.py:176`、`:204`、`:230`、`:260`。 |
| 既有 2：關鍵斷言 | 檢查狀態、原因、2A 不變量、負向約束與實際 CLI 結果。新增斷言直接檢查 R1 缺陷，沒有只檢查欄位存在。測試檔 `:412`、`:437`、`:470`、`:498`。 |
| 既有 3：紅燈原因 | 已讀紅燈 JUnit：缺少 `spin_detection`、非法門檻未拒絕及 CLI `0 != 2`，均對應未實作的目標行為。`.scratch/ac-runs/522097c5/junit.xml:3`；`../workflow-records/exp-breaker-spin-hardstop/red-p1.md:28`。 |
| 既有 4：規格與核准一致 | 規格及規劃書自基準至 HEAD 無差異，`git diff --exit-code … -- docs/acceptance/exp-breaker-spin-hardstop.md docs/plans/exp-breaker-spin-hardstop-plan.md` exit 0；核准鏈檢查通過。 |
| 既有 5：資料來源一致 | 兩案均宣告 fake，與記憶體事件及隔離 CLI 檔案一致；未以 mock 代替受測判定。`.scratch/ac-runs/79b63018/data-sources.jsonl:1`、`:2`；測試檔 `:136`、`:495`、`:517`、`:617`。 |
| 既有 6：測試清單 | p1 兩案均已登記，對應兩個測試方法。`docs/acceptance/exp-breaker-spin-hardstop.tests.md:5`、`:6`。其餘八案屬後續階段，見規劃書 `:16`。 |
| 既有 7：紅燈後修改 | 實測差異為 **+91/-0**。記憶體比對移除新增區塊後，可逐字還原紅燈測試原文；AST 斷言呼叫由 **75 增至 95**，原有呼叫全部保留，程序 exit 0。新增區塊見測試檔 `:401`。 |
| 新增 1：完整核准版本鏈 | 紀錄目錄只有 v1；以該版執行 `ac_trace.py --verify-chain` exit 0，結論通過。 |
| 新增 2：非情境區段 | 驗收規格未修改；開頭、檢查清單及例外區段沒有加入新判定規則。規格 `:3`、`:6`、`:19`，並以前述無差異檢查確認。 |
| 新增 3：整合驗證指令 | 規劃保留完整 `--run` 與 `--verify-chain`，未使用 `--cases`、`--regression` 或改寫結束碼。`docs/plans/exp-breaker-spin-hardstop-plan.md:6`。 |
| 新增 4：跨階段測試修改 | 本輪尚無跨階段合併；紅燈至 HEAD 的測試變更僅上述新增區塊，測試清單無差異，相關 `git diff --exit-code` exit 0。 |
| 新增 5：「既有」案例 | p1 兩案均標新增並具紅燈；S05_2 維持既有且本輪未修改。`docs/acceptance/exp-breaker-spin-hardstop.md:38`、`:39`、`:95`。 |
| 新增 6：核准紀錄身分與例外 | v1 的 `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit 0；檔案歷史只有建立紀錄 `8eeae48`，無延後驗證例外。`../workflow-records/exp-breaker-spin-hardstop/acceptance-approval-v1.md:11`。 |

新增區塊未改動既有輸入或預期值，也沒有新增 skip、提前 return 或例外吞略；既有測試檢查未被削弱。

**本輪驗證結果**

下列 Python 查驗均設定 `PYTHONDONTWRITEBYTECODE=1`。

| 測試／檢查 | 實測結果 |
|---|---|
| `git diff --check ba405e1 cd9281c` | exit 0 |
| 基準、紅燈 commit 祖先關係 | `git merge-base --is-ancestor` 均 exit 0；base tag 指向基準 |
| `verify-trailers.sh --red-commit 9b5ed1f --phase exp-breaker-spin-hardstop-p1 …` | exit 0 |
| `ac_trace.py --verify-chain …/acceptance-approval-v1.md` | exit 0，通過 |
| `python3 -m unittest tests.breaker.test_breaker.TestArchitectureAndSpec -v` | exit 0，2 tests 通過 |
| `bash workflow-qa/check-agent-neutrality.sh --ci` | exit 0，12 targets |
| `bash workflow-qa/doc-size-gate.sh --ci` | exit 0，9 個受控文件通過 |
| 唯讀記憶體查驗 | exit 0；延長空轉、探測失敗、冷卻恢復、普通連敗、批次冷卻對照通過；12 組非法門檻全數拒絕 |
| 基準回歸比對 | exit 0；六組既有事件 fixture 的八個原有 decision 欄位與基準一致；既有批次 fixture `ok=true`、誤報率 `0.0` |
| 相容性查驗 | exit 0；遙測白名單與基準的完整 13 碼集合相同，兩種新原因正常對映；metrics 原有 12 鍵及值不變 |
| 既有綠燈產物 | `.scratch/ac-runs/79b63018/junit.xml:3` 記錄 2 tests、0 failures、0 errors、0 skipped；屬交付證據，非本輪重跑 |

**未驗證項目與原因**

- 未重跑完整 p1 BDD、`ac_trace.py --red／--run`：會建立目錄、寫入測試輸入、資料宣告及 JUnit。寫入位置見 `tests/test_exp_breaker_spin_hardstop_p1_bdd.py:78`、`:495`、`:550`。本輪記憶體查驗不能代替完整 CLI 驗收。
- 未重跑 `tests/breaker/run.sh`、`tests/telemetry/run.sh`、`tests/run-all.sh`、跨倉 E2E 或 `pre-audit.sh`：會建立暫存目錄或輸出檔案，超出嚴格唯讀範圍。例見 `tests/breaker/run.sh:22`、`tests/telemetry/run.sh:25`、`teamwork-workflow/skill/scripts/pre-audit.sh:1046`。交接所載通過結果未計為本輪實測。
- 未執行 4.6／4.7 整合驗證；現有部分驗收明載不能代替合併驗收，見 `../workflow-records/exp-breaker-spin-hardstop/acceptance-run-p1.md:3`。

試跑觀察：系統 git 包裝入口曾嘗試建立 `/tmp/xcrun_db-*` 快取，被沙箱拒絕；後續改用 `/Applications/Xcode.app/Contents/Developer/usr/bin/git`，唯讀核對正常。未申請寫入權限。

審查結論：需修正