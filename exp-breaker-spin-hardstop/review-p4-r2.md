本輪仍需修正：R1［阻塞 1］只解除部分情況，Git attributes 指定的 binary diff 仍可能被誤判為空轉。R1［阻塞 2］、［阻塞 3］及［建議 4］已有對應修正。

基準 SHA：05e038362bde4d2e4ab66a23b6587d55e71adad1
受審 SHA：af6adb901eda1f62574348b654d8ac4a585231f1

以下相對路徑以 `/Users/eason/playground/workflow-p4` 為根目錄；`紀錄/` 指 `../workflow-records/exp-breaker-spin-hardstop/`。

**問題清單**

1. **[阻塞] R1［阻塞 1］未完整解除：Git 判為 binary、內容仍可解碼為 UTF-8 的檔案，實質修改仍會得到 `EMPTY`。**

   `teamwork-workflow/skill/scripts/pre-audit.sh:2056–2064` 忽略 `index …` 與 `Binary files … differ`；`:2082–2090` 只有在內容含 NUL 或 UTF-8 解碼失敗時才補入內容雜湊。因此，透過 Git attributes 設為 `-diff` 的 UTF-8 檔案仍會漏算。

   本輪唯讀反例使用真實 Git，透過 `core.attributesFile=/dev/stdin` 輸入 `* -diff`，分別取得前輪版本與本輪版本相對基準的 diff。兩份內容不同，Git 均輸出 binary diff。接著在記憶體中執行受審版本的原始指紋區段，再呼叫實際領域判定。查證程式 exit `0`，輸出：

   ```text
   前輪內容 SHA-256：0d0c7a45cf8d212197c01d1300c89e3a444afe26de7edd91f9375af0e59dd9dc
   本輪內容 SHA-256：ef8b0ecad27b1c8547eab4721c7d103c50a3f5a274250a1b40d8fa751438b93e
   fingerprints: EMPTY, EMPTY
   production domain: True ['no_progress_rounds:2>=2']
   ```

   這證明兩輪不同實質內容仍會觸發空轉判定；`:2256–2265` 隨後會呼叫硬停派。新增測試僅使用含 NUL／非 UTF-8 的 binary 內容，未涵蓋 attributes 指定的 binary（`tests/test_exp_breaker_spin_hardstop_p4_bdd.py:753–792`）。

   應讓 Git 已判為 binary 的變更保留可區分內容的指紋，並補上此反例。屬第一層「規格行為未達」，不適用第二層重大三條件。

**R1 修正核對**

| R1 項目 | R2 判定與證據 |
|---|---|
| 阻塞 1：binary／模式變更指紋 | 部分解除。已新增結構性標頭及 binary 內容／權限雜湊（`pre-audit.sh:2038–2090`），但上述反例仍成立。 |
| 阻塞 2：報告明細及持久化 | 已解除。測試補入分子、分母、執行輪數、逐正例明細，並於清理後檢查持久化報告（測試 `:1388–1518`）。現存 `report.json:21–40` 含 `33/64`、執行 `31` 輪；本輪獨立重算的 12 筆明細全部吻合。 |
| 阻塞 3：新增系統暫存檔 | 已解除本次新增檔案的問題。`BREAKER_OUT_TMP` 改在 run-dir 建立（`pre-audit.sh:1951`），正常路徑立即清除（`:2269–2270`），EXIT trap 亦納入清理（`:1218–1225`）。這不代表整支既有腳本已完全不使用系統暫存。 |
| 建議 4：探針拒絕原因 | 已解除。五項探針新增精確 exit `1` 與 `hard-stop`／`3C confirm-round gate rejected` 訊息斷言（測試 `:1352–1373`），並保留無產物及下游呼叫數為零的檢查（`:1335–1350`）。 |

**BDD 第 9 節核對**

| 項目 | 結果與證據 |
|---|---|
| v4-1 實際使用情境 | 心跳、跨輪停派、相容性及量化重播均有對應；規格 `docs/acceptance/exp-breaker-spin-hardstop.md:69–95`、測試 `:378–988`。 |
| v4-2 關鍵斷言 | 心跳與停派檢查實際檔案及入口結果（測試 `:437–517`）；報告與探針斷言已補強，但有效 diff 仍有上述缺口。 |
| v4-3 紅燈原因 | `紀錄/red-p4.md:28–30` 對應未支援 `--run-dir` 及缺少語料；讀取紅燈版本亦確認未知選項分支位於當時腳本第 841 行。 |
| v4-4 規格與核准一致 | `ac_trace.py --verify-chain` exit `0`；規格相對基準無變更，`git diff --exit-code` exit `0`。 |
| v4-5 資料來源宣告 | `.scratch/ac-runs/fb8c540b/data-sources.jsonl:1–4` 均宣告 `fake`，符合合成 repo 與 mock CLI（測試 `:178–260`）；斷路器及停派腳本仍由真實入口執行。 |
| v4-6 測試清單完整 | `--coverage-only` exit `0`：10 案例、10 列，無發現；清單 `docs/acceptance/exp-breaker-spin-hardstop.tests.md:5–14`。 |
| v4-7 紅燈後修改未削弱斷言 | 紅燈至受審版本 `git diff --numstat` 為 `251 0`；修正加入子情境與斷言，未刪改原斷言。 |
| v5-1 全版本逐版核對 | 紀錄目錄只有 v1；以該完整集合執行 `--verify-chain` exit `0`。 |
| v5-2 非情境區段 | 已讀規格 `:1–25`，無另藏案例判定規則；規格未在本輪變更。 |
| v5-3 完整整合驗證指令 | 規劃書 `docs/plans/exp-breaker-spin-hardstop-plan.md:6–9` 包含逐版核對、完整 `--run` 及 `tests/run-all.sh`，未使用案例篩選或改寫結束碼。實際整合執行仍待完成。 |
| v5-4 跨階段測試削弱 | p1、p2、p3 測試相對基準皆無變更，`git diff --exit-code` exit `0`；p4 修改如 v4-7。 |
| v5-5 「既有」案例行為 | S05_2 仍執行規格列出的五項檢查並逐項要求 exit `0`（規格 `:95`、測試 `:1529–1543`），未改變通過條件。 |
| v5-6 核准紀錄版本身分 | 紀錄 worktree 的 `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit `0`；`git log --` 僅有建立 commit `8eeae48`。核准紀錄 `:11–15` 無延後驗證例外。 |

**本輪實際驗證**

- `bash -n teamwork-workflow/skill/scripts/pre-audit.sh`：exit `0`。
- `shellcheck -S warning teamwork-workflow/skill/scripts/pre-audit.sh`：exit `0`。
- p4 測試 Python AST 解析：exit `0`。
- 基準至受審版本 `git diff --check`：exit `0`。
- `ac_trace.py --verify-chain`：exit `0`。
- `ac_trace.py --coverage-only`：exit `0`；僅證明原始碼對照，不代表驗收。
- `l0-circuit-breaker.py --batch … --thresholds …`：exit `0`；34 組、22 負例、12 正例，誤報率 `0`、召回率 `1`、浪費輪數減少率 `0.515625`，`trace_path=null`。
- 持久化報告唯讀驗算：exit `0`；四項分子／分母等式成立，12 筆正例明細與實際領域重播完全一致，節省 `33/64` 輪。外層 `0/5` 本輪僅核對報告結構，未重跑探針。
- attributes binary 指紋反例：exit `0`，確認問題 1。
- 最後 `git --no-optional-locks status --porcelain`：exit `0`、無輸出。

`git diff --name-only` 僅列出規劃允許的四個檔案；`git log --format=full` 顯示四筆階段 commit 均有連續 `Refs`／`Phase` trailer，與 `紀錄/handoff-p4.md:5` 相符，兩項命令均 exit `0`。

**既有驗證證據**

- `.scratch/ac-runs/fb8c540b/junit.xml:3–7` 記錄四案通過，失敗、錯誤、略過均為零；與 `紀錄/acceptance-run-p4.md:9–15` 一致。
- 機械審查包引用的 `logs/m4-r2-verify.log.ECCP8c:4–6` 記錄 10 tests／OK；`:249` 為 selftest `241/0`；`:289`、`:301`、`:315` 分別為跨倉檢查 `37/0`、`4/0`、`13/0`。以上均為既有執行紀錄，非本輪重跑。

**未驗證項目與原因**

- 未重跑 BDD 四案、單筆 CLI→metrics、五項外層探針、品質／子系統套件、selftest 與跨倉 E2E：會建立、修改或刪除檔案，部分會初始化及提交合成 Git repo，不符合嚴格唯讀限制。
- 未執行 `pre-audit.sh --run-dir` 端到端：會更新心跳、歷史、遙測、停派及審查包。本輪反例只驗證指紋計算與領域判定。
- 未執行完整 `ac_trace.py --run`、`tests/run-all.sh`、Final Audit；交接將其安排於 4.6（`紀錄/handoff-p4.md:19–20`）。部分驗收明確不能用於 4.6／4.7 合併驗收（`紀錄/acceptance-run-p4.md:1–3`）。
- 未重新驗證歷史 stash 的身分及內容；機械審查包 `review-pack-m4.md:74` 仍保留該紅旗，本輪未操作 stash。

**試跑觀察**

初次系統 Git wrapper 嘗試建立 xcrun 暫存快取遭唯讀環境拒絕；後續直接使用 Command Line Tools Git，讀取檢查正常。未解除唯讀限制，未修改檔案或執行 Git 寫入。

審查結論：需修正