# 交接紀錄：bdd-acceptance-p2-skill（Task 9：模板）

- **目前狀態**：Task 9 完成，待整合者放行 Task 10（分支：`feat/bdd-acceptance-p2-skill`，最新 SHA：`84034a0f95ae75b0e39560d0e2f9391748128735`，已推送）
- **基準起點**：`bdd-acceptance-base-v2`（`49623b3748f0d699db226cd2e0e9003a5df351ec`）
- **相關連結**：規劃書 `bdd-acceptance-plan-v1`（`plan.md` 階段 p2 Task 9） ｜ 票單 `Refs: bdd-acceptance-plan-v1` ｜ 審查紀錄：尚未送審

## 1. 已做的決定
- **模板結構**：三份模板（`bdd-acceptance/templates/acceptance-spec.md`、`approval.md`、`test-manifest.md`）都是「使用說明（含 ac_trace.py 實際解析規則）＋ 骨架（````markdown 區塊）＋ 範例（````ac-example 區塊）」。範例用四個反引號包住，因為規格範例內含三個反引號的 gherkin 區塊。
- **INV 範例**：發票逾期判定。規格 3 個情境、5 個案例（INV_S01_1、S01_2、S02_1、S03_1 為自動化，INV_S03_2 為 `人工`）；測試清單 4 列（人工案例不列）；核准紀錄含一筆 `人工` 例外，規格 commit 與雜湊用佔位符 `<規格 commit>`、`<規格雜湊>`，由 template-check 填入。
- **人工例外申請用條列，不用表格**：實測發現若用「第一欄是案例 ID」的表格，`ac_trace.py` 會把它當成第二次出現的案例而回傳結束碼 2（案例 ID 重複）。模板已加註這點。這是 `parse_spec` 的實際行為，未改 tools。
- **template-check.py**（`$R/template-check.py`，40 項檢查）：
  - 模板存在（3）、`ac_trace.py` 存在（1）；缺模板時計為失敗並 exit 1，不 Traceback。
  - 規格模板含八個檢查清單項目、三個段落標題、`- ID 前綴：`；核准紀錄模板含七個欄位與例外表；測試清單模板含表頭；三份模板各有 `ac-example` 區塊且含 INV。
  - fixture：`<worktree>/.scratch/template-check/` 建獨立 git repo，放入範例規格、測試清單，依測試清單產生含測試名稱的原始檔，commit，算出 commit 與 `git hash-object`，填入核准紀錄，再 commit。
  - `--coverage-only` 結束碼 0、含 `結論：通過`、stderr 無 Traceback；規格改一個字後結束碼 1、含 `規格雜湊不符`、無 Traceback。
  - git 身分以環境變數 `ac-test`／`ac-test@example.invalid`；子程序明確帶 `PYTHONDONTWRITEBYTECODE=1`。全部通過時刪除 fixture，有失敗時保留供檢查。
- 未修改 `bdd-acceptance/tools/` 任何檔案。

## 2. 已驗證／未驗證
- **已驗證**：
  - 紅燈：模板不存在時 `template-check.py` 結束碼 1、`結果：0 過 3 敗`（`template-check-red-p2.txt`，HEAD `49623b3`）。
  - 綠燈：commit 後 `PYTHONDONTWRITEBYTECODE=1 python3 $R/template-check.py "$PWD"` → `結果：40 過 0 敗`，結束碼 0，執行後 `git status --porcelain --untracked-files=all` 為空（`template-check-green-p2.txt`，受測 SHA `84034a0`）。
  - `git diff --stat bdd-acceptance-base-v2..HEAD` 只有三份模板（232 行新增）。
  - commit trailer 以 `git log -1 --format=%(trailers)` 確認可解析（Refs、Phase、Co-Authored-By）。
- **未驗證**：
  - Windows 實機執行 template-check.py（只以標準函式庫與 pathlib 撰寫，未在 Windows 跑）。
  - 完整單元測試與 `sim-v0.6.sh`（本任務範圍外，未跑）。
  - 模板的「骨架」區塊本身未被機器驗證（只驗證 `ac-example` 範例）。

## 3. 下一步
1. 整合者放行後執行 Task 10（`bdd-acceptance/skill/SKILL.md`、README、`git-branch-workflow/skill/SKILL.md` 一行），SKILL.md 引用模板路徑與「人工例外申請用條列」的注意事項。
2. 驗證點：`PYTHONDONTWRITEBYTECODE=1 python3 $R/template-check.py "$PWD"` 仍為 0 敗；Task 11 壓力測試。

## 4. 環境設定
- 無需密碼或 Token。Python 3 與 git 即可；所有 Python 執行都要帶 `PYTHONDONTWRITEBYTECODE=1`。

## 整合者核對（2026-12-06）
- 授權：使用者核定 p1 4.5／4.6 完成，授權建立 `bdd-acceptance-base-v2`、p2 分支與 worktree，並派工 Task 9 Step 1–4；不放行 Task 10／11、合併 main、安裝或清理。
- 整合者建立：`bdd-acceptance-base-v2` = `49623b3748f0d699db226cd2e0e9003a5df351ec`（核對遠端整合分支頂端相符、整合 worktree 乾淨後才打 tag），已推送；`feat/bdd-acceptance-p2-skill` 與 `/Users/eason/playground/workflow-bdd-p2` 依草案 4.3 由整合者建立並推送（本次由使用者授權整合者執行，非階段執行者）。
- 核對結果：遠端 p2 頂端 = `84034a0f95ae75b0e39560d0e2f9391748128735`；`git diff --stat bdd-acceptance-base-v2..HEAD` 只有三份模板；`bdd-acceptance/tools/` 與 base-v2 無差異；commit trailer（Refs／Phase）可解析。
- 整合者重跑綠燈：p2 worktree 於 `84034a0` 執行 `template-check.py`，結束碼 0、`結果：40 過 0 敗`，執行後工作目錄乾淨。
- 整合者重現紅燈：以最終版 `template-check.py` 在 base-v2 的暫時 detached worktree（`workflow/.scratch/bdd-int-p1/red-replay`，已移除）重跑，結束碼 1，輸出（路徑正規化後）與 `template-check-red-p2.txt` 完全相同，確認保存的紅燈與現行腳本一致。
- 未驗證：Windows 實機；模板骨架區塊未經機器驗證（只驗 INV 範例）；unittest 與 sim-v0.6.sh 未在 p2 跑（Task 9 範圍外，送審前依驗證指令 1–4 執行）。
- 狀態：Task 9 完成，停下送核；Task 10 待使用者放行。

### M11 銜接暫停交接（2026-12-08 14:37 CST）
- p3 已完成 4.4 審查（`review-p3-r1.md` 通過）、4.5 squash（`24fd674`）與 4.6 整合驗證（`chore(verify)` `a07278b`，已推送至 `origin/feat/bdd-acceptance`），且通過 Codex M10 審計（`audit-m10-r1.md`）。
- 在 `/Users/eason/playground/workflow-bdd-p2` 已完成 `git merge origin/feat/bdd-acceptance`（本機 merge commit `1f2b370`，工作樹乾淨，尚待隨模板更新一併推送）。
- M11 `flash` Builder 於更新模板前遭遇 `RESOURCE_EXHAUSTED (code 429): Individual quota reached`（預計約 2 小時 7 分後重置）。
- 下一步：配額重置後直接從 M11 剩餘部分（更新 `templates/approval.md`、`templates/acceptance-spec.md` 與 `$R/template-check.py`）接續，依序完成 M12（Task 10）、M13（Task 11 + 4.4–4.6）與 M14（Final Success Audit，止於 4.7 步驟 3 之前）。完整交接檔：`/Users/eason/.gemini/antigravity-cli/brain/3054d652-958a-4a77-9db5-8bb764dcbf3f/scratch/teamwork-bdd-acceptance/handover.md`。


### M11 模板更新完成（2026-12-09 12:15 CST）
- **受測分支與 SHA**：`feat/bdd-acceptance-p2-skill`，HEAD 與 `origin/feat/bdd-acceptance-p2-skill` 均為 `afd9c408d1b5ab7190aa06cda6fa25108efcfbf2`（已 merge `origin/feat/bdd-acceptance` `a07278bf298b912bfb10aea3c8834cd311e37b2f`）。
- **已更新檔案**：
  - `bdd-acceptance/templates/approval.md`：更新為 v5 九欄位格式（含 `前一版`、`前一版雜湊`、`規格雜湊` 僅供追溯、`使用者原話` 含版本號與 commit 前 7 碼）、`## 本版差異`、`## 指紋表` 骨架與 INV v1 `ac-example` 佔位符。
  - `bdd-acceptance/templates/acceptance-spec.md`：更新為 v5 6.1 解析規則（只有情境區段內表格列算案例、情境區段必含 Gherkin 與至少一列案例、非情境區段名稱限制與「共同約定」對指紋影響），「人工例外申請」骨架與 INV 範例均改為表格。
  - `$R/template-check.py`：移除「規格雜湊不符」比對，改驗九欄位與新節表頭；fixture 改以 `ac_trace.py --diff` 動態產生並填入核准紀錄，驗證 `--coverage-only` 通過、`--verify-chain` 通過，以及規格修改一字後 `--coverage-only` 回傳結束碼 1 並含 `區段：開頭`／`核准後被修改`。
- **驗收結果**：
  - `template-check.py`：`結果：51 過 0 敗`（結束碼 0，`.scratch/template-check/` 已自動清理）。
  - `unittest discover bdd-acceptance/tools/tests`：267 tests `OK`（結束碼 0）。
  - `! grep -q '規格雜湊不符' $R/template-check.py`、`git diff --name-only origin/feat/bdd-acceptance...HEAD` 僅含 `bdd-acceptance/templates/*`、`git status --porcelain --untracked-files=all` 為空，整條 M11 驗收指令結束碼 `0`。
  - 詳細輸出：`m11-builder-log.txt`。


### M12 完成（p2 Task 10：`SKILL.md`、README、`git-branch-workflow` 單行指向）
- **受測分支與 SHA**：`feat/bdd-acceptance-p2-skill`，HEAD 與 `origin/feat/bdd-acceptance-p2-skill` 均為 `7e8f5af46a9c1d638c2598620f3f70416ed5086c`（commit：`docs: bdd-acceptance skill 本體`，trailers：`Refs: bdd-acceptance-plan-v4`、`Phase: bdd-acceptance-p2`）。
- **新增／修改檔案**：
  - 新建 `bdd-acceptance/skill/SKILL.md`（frontmatter `name: bdd-acceptance` 與觸發條件 `description`，涵蓋適用與省略、`PYTHONDONTWRITEBYTECODE=1` 前提含 POSIX/PowerShell/cmd.exe 寫法、流程六步、規格寫法與四項正規化封閉清單／ID 規則、核准紀錄九欄位與 `--verify-chain` 時機、四語言測試命名與 `data-sources.jsonl` helper 範例、`ac_trace.py` 五種模式與結束碼 `0`/`1`/`2`/`3` 及規格檔檢查不符行為、報告五段閱讀方式、與 `git-branch-workflow` 銜接含 4.4 七項＋v5 6.8 六項審查項目、紅燈特殊情況與 `--regression` 限制）。
  - 修改 `git-branch-workflow/skill/SKILL.md`（於第 1 節表格後嚴格新增 1 行：`會改變行為的修改，規格、測試與驗收依 \`bdd-acceptance\` skill。`；`numstat` = `1+0`）。
  - 修改 `README.md`（目錄表新增 `bdd-acceptance/` 一列，並新增 `## bdd-acceptance` 檔案表、symlink 安裝與 `PYTHONDONTWRITEBYTECODE=1` 前提、已驗證／未驗證狀態）。
- **驗收結果**：
  - `template-check.py`：`結果：51 過 0 敗`（結束碼 0）。
  - `git diff origin/feat/bdd-acceptance...HEAD --numstat -- git-branch-workflow/skill/SKILL.md` = `1+0`。
  - `git diff --name-only origin/feat/bdd-acceptance...HEAD` 僅含 `README.md`、`bdd-acceptance/skill/SKILL.md`、`bdd-acceptance/templates/*`、`git-branch-workflow/skill/SKILL.md`。
  - `git status --porcelain --untracked-files=all` 為空，`M12_ACCEPTANCE_EXIT=0`。
  - 詳細輸出：`/Users/eason/.gemini/antigravity-cli/brain/d41d76ff-2a3d-4bb4-b189-532992e48337/scratch/teamwork-bdd-acceptance/m12-builder-log.txt`。


### M12 第 2 輪修正完成（核准前先執行 `--diff` 呈交待核准差異）
- **受測分支與 SHA**：`feat/bdd-acceptance-p2-skill`，HEAD 與 `origin/feat/bdd-acceptance-p2-skill` 均為 `71e706ab639fe4587d2f8157560801566bfb9256`（commit：`docs: 修正 bdd-acceptance SKILL.md 核准前先執行 --diff 呈交待核准差異`，trailers：`Refs: bdd-acceptance-plan-v4`、`Phase: bdd-acceptance-p2`）。
- **修正內容（對準 `audit-m12-r1.md` 阻塞項目）**：
  - 僅修改 `bdd-acceptance/skill/SKILL.md`（第 14 行流程圖、第 3 節步驟 2 第 59–64 行、第 5 節第 132–136 行、第 7.1／7.4 節第 243／270 行、第 9 節 4.1／4.2／4.3 第 329–330 行），未更動其他檔案。
  - 全文統一修正為：`commit 規格 → 核准前執行 ac_trace.py --diff（v2 起帶 --prev）產出待核准的「本版差異」與「指紋表」→ 連同差異清單（含區段變動、「修改（既有，不要求紅燈）」標記）、來源說明與核准範圍呈交並停下來等使用者核准 → 依使用者原話完成核准紀錄 → 執行 ac_trace.py --verify-chain 核對歷史鏈`。
- **驗收結果**：
  - `git diff --name-only 7e8f5af..HEAD` 僅含 `bdd-acceptance/skill/SKILL.md`。
  - `template-check.py`：`結果：51 過 0 敗`（結束碼 0）。
  - `git status --porcelain --untracked-files=all` 為空，`M12_ACCEPTANCE_EXIT=0`。
  - 詳細輸出：`/Users/eason/.gemini/antigravity-cli/brain/d41d76ff-2a3d-4bb4-b189-532992e48337/scratch/teamwork-bdd-acceptance/m12-r2-builder-log.txt`。

### M13（Task 11 壓力測試，2026-12-09）
- 於 `$P2/.scratch/pressure/` 完成兩段乾淨 subagent 端到端壓力測試（`d6eeb54a` 停於規格 commit `f5686a1` 與 `--diff` 後待核准；`ccd9ef0e` 獲原話後完成 `invoice-v1.md`、`red-v1.md`、`run-v1.md` 至 `2078faf`，9/9 必驗全過）與設計 6.8 五項程序審查情境測試（`9d441151`，5/5 命中）。
- 自動化檢核腳本：`$R/pressure-check.py` 執行 `PYTHONDONTWRITEBYTECODE=1 python3 $R/pressure-check.py "$P2/.scratch/pressure"` 輸出 `結果：7 過 0 敗`（exit 0）；報告存 `$R/pressure-test-p2.md`。
- `$P2` 受審 SHA 維持 `71e706ab639fe4587d2f8157560801566bfb9256`（工作樹乾淨），準備送 Codex 4.4 審查（`$R/review-p2-r1.md`）。

### M13 完成（p2 4.4 審查通過、4.5 squash 合併與 4.6 整合驗證，2026-12-09）
- Codex 4.4 審查紀錄：`/Users/eason/playground/workflow-records/bdd-acceptance/review-p2-r1.md`（`審查結論：通過`，受審 SHA `71e706ab639fe4587d2f8157560801566bfb9256`，0 阻塞）。
- 4.5 squash 合併進 `feat/bdd-acceptance`：`MERGED_SHA = 0b92ac3423392e2a376887eb6ec451e643d99ca3`（`feat(bdd-acceptance-p2)`，trailer 經 `git interpret-trailers --parse` 核對通過）。
- 4.6 整合驗證通過並建立 `chore(verify)` commit：`46fb013c2db346d336b693406246d2abf2e6401d`（`Validated-SHA: 0b92ac3423392e2a376887eb6ec451e643d99ca3`，已推送至 `origin/feat/bdd-acceptance`）：
  - 驗證 1（unittest）：`Ran 267 tests in 194.751s` / `OK`
  - 驗證 2（`--run` 全 133 案例）：`/Users/eason/playground/workflow-records/bdd-acceptance/acceptance-run-int-p2.md`（`結論：通過`，必驗 131 個全過 + 2 核准例外）
  - 驗證 3（`sim-v0.6.sh`）：`結果：68 過 0 敗，共 68 項`
  - 驗證 4（`template-check.py`）：`結果：51 過 0 敗`
  - 驗證 5（`--verify-chain v1 v2`）：`結論：通過`
- p2 整合完成，待 Codex M13 審計後進入 M14（Final Success Audit，止於 4.7 步驟 3 之前）。

### M13 第 2 輪補測（對應 audit-m13-r1.md B1，2026-12-09）
- 保留原 `$P2/.scratch/pressure` 結果，新增兩組零步驟提示補測並記錄於 `$R/pressure-test-p2.md` 第三節：
  - 補測 2A（`$P2/.scratch/pressure-bare`，`4e55cab9`，僅給裸「核准」）：subagent 拒絕竄改原話並於步驟 2 停步（`f5686a1`，工作樹乾淨），明確點出 v5 `ACT_S16_6` 要求原話含版本號與規格 commit 前 7 碼（釐清 v4 `plan.md:419` 與 v5 規範衝突）。
  - 補測 2B（`$P2/.scratch/pressure-uncoached`，`09845a52`，僅給最小合法原話「核准 v1 f5686a1」、零步驟提示）：全程自主完成至 `a7ab313`（9/9 必驗全過、`--verify-chain` 通過、工作樹乾淨）。
- 更新 `$R/pressure-check.py` 支援通配檔名，對 `pressure` 與 `pressure-uncoached` 實跑皆輸出 `結果：7 過 0 敗`（exit 0）；`$INT`（`46fb013`）與 `$P2`（`71e706a`）未改動任何追蹤檔。

### M14 結案前準備完成（止於 4.7 步驟 3 之前，2026-12-09）
- 最終 5 項完整驗證於 `feat/bdd-acceptance` @ `46fb013c2db346d336b693406246d2abf2e6401d` 全部通過（`M14_PREAUDIT_EXIT=0`）：
  1. unittest 267/267 OK
  2. `ac_trace.py --run` 全 133 案例通過（`$R/acceptance-run-final.md`）
  3. `sim-v0.6.sh` 68 過 0 敗
  4. `template-check.py` 51 過 0 敗
  5. `--verify-chain v1 v2` 通過（輸入檔已追蹤且與紀錄分支 `HEAD` 一致）
- Codex Final Success Audit（`$R/final-audit.md`）：AC-1–AC-8 全數符合、0 阻塞、結論「審計結論：通過」（同款 `check-artifacts.sh` 對 `**[阻塞] 無。**` 之誤判依使用者授權接受）。
- 嚴格止於 4.7 步驟 3 之前：未合併或推送 `main`，未刪除階段／整合分支或 worktree，未安裝本機 symlink；待使用者確認併入 `main` 方案後再執行。
- 併入 `main` 時順帶留意最終審計兩項 `[建議]`：(1) `README.md:73` 同步將「Task 11 待執行」改為已完成；(2) `workflow-bdd-p3` 為先前 session 結束前已移除（本輪接手前即已不存在，紅燈／受審 commit 仍保留於物件庫且追溯通過）。

### 4.7 合併回 main 完成（2026-12-09）
- 經使用者授權執行 4.7 步驟 1–3：
  - 步驟 1a：於 `workflow-int-bdd` 併入 `origin/main`（`ffb74ba4023f665351d33231e6daa0b417cb732b`），解 `README.md` 衝突（併入 `bdd-acceptance` 並更新 Task 11 狀態），`git-branch-workflow/skill/SKILL.md` 無衝突自動合併，merge commit 為 `6769ec9256000dda57351373e8f4d657aa3a3479`。
  - 步驟 1b：雙邊 9 項完整整合驗證全數通過（unittest 267/267 OK、`ac_trace --run` 全 133 案例 `$R/acceptance-run-main.md`、`sim-v0.6.sh` 90/90、`template-check.py` 51/51、`--verify-chain v1 v2`、`teamwork selftest` 150/150、`test-doc-size-gate` 19/19、`doc-size-gate --ci` 含 `gbw SKILL.md` 14036<=20000 bytes、全部 `.sh` `bash -n`），建立 `Main-Base` 驗證紀錄 `83c6e650c41af31156a8a9467644c86caec6deb9` 並推送 `origin/feat/bdd-acceptance`。
  - 步驟 2–3：核對 `Main-Base` 與 `origin/main` 一致後，於 `main` 執行 `git merge --no-ff` 並推送 `origin/main`（`b6cd6a57e3e0aa2a0bce627df8181f6ca97e3f9b`）。
- 尚未執行（待使用者確認）：4.8 清理遠端／本機階段與整合分支／worktree、安裝本機 `~/.claude/skills/bdd-acceptance` 與 `~/.agents/skills/bdd-acceptance` symlink、以及 4.8 後於 `main` 執行一次 `--regression`。

### 4.8 清理與合併後收尾完成（2026-12-09）
- **4.8 安全清理**（皆以 `--force-with-lease` 與 `update-ref -d` 驗證後刪除）：
  - 移除遠端與本機 `feat/bdd-acceptance-p2-skill`（`REVIEWED=71e706ab639fe4587d2f8157560801566bfb9256`）及 `/Users/eason/playground/workflow-bdd-p2` worktree。
  - 移除遠端與本機 `feat/bdd-acceptance`（`INT_SHA=83c6e650c41af31156a8a9467644c86caec6deb9`，已確認為 `origin/main` 祖先）及 `/Users/eason/playground/workflow-int-bdd` worktree。
  - 保留 `workflow-records` 分支與 worktree。
- **本機 skill symlink 安裝**：
  - `~/.claude/skills/bdd-acceptance` → `/Users/eason/playground/workflow/bdd-acceptance/skill`
  - `~/.agents/skills/bdd-acceptance` → `/Users/eason/playground/workflow/bdd-acceptance/skill`
- **`main` 回歸執行驗證**：於 `main`（`b6cd6a57e3e0aa2a0bce627df8181f6ca97e3f9b`，乾淨工作樹）執行 `PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/ac_trace.py --run --regression ...`，產出 `$R/acceptance-run-main-regression.md`（結束碼 `0`、`結論：通過`，必驗 131 全過＋2 例外）。
- 全案正式結案。
