本輪需修正：S1、S2 已補齊，紅燈後未削弱既有斷言；但 B3 的符號連結防護仍略過 `.git`，尚不能認定原 repo 已完全隔離。

**1. 審查版本與範圍**

- 基準 SHA：`a4a1beb9c62a488d22307f713e17adc27f43a0c5`
- 受審 SHA：`32916e22110c3dc86077b4f910fae404f1252d3e`
- 工作目錄：`/Users/eason/playground/workflow-p1`
- 本輪為 r4，非確認輪 3C。已載入 `git-branch-workflow`、`bdd-acceptance`，依草案 §4.4 審查完整變更，重點複核 `a84c4f6..32916e2`。

本輪實測：`HEAD` 與本機遠端追蹤分支均為受審 SHA；基準、紅燈及 r3 SHA 均為其祖先。11 個異動檔符合 [plan.md:21](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/plan.md:21) 的允許範圍。審查前後 `git --no-optional-locks status --porcelain --untracked-files=all` 均無輸出。

**2. 問題清單**

**[阻塞] B3：`.git` 符號連結仍可繞過預檢，讓副本共用原 repo 的 Git 資料**

具體程式路徑：

1. `cp -Rp` 保留符號連結；只有原 `.git` **不是目錄**時才重建副本 `.git`。但 `-d` 會跟隨指向目錄的符號連結，因此 `.git -> /外部/git-dir` 會跳過重建。見 [pre-audit.sh:119](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:119)。
2. 符號連結預檢明確將 `${sandbox_dir}/.git` 整項排除，連 `.git` 本身是符號連結也不檢查。見 [pre-audit.sh:233](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:233)。
3. 驗收仍在這份副本執行。例：`printf B > src/app.sh; git add src/app.sh` 會透過共用的 `.git` 改動原 repo 的 index（暫存區）。見 [pre-audit.sh:665](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:665)。
4. 原工作樹快照在指令執行後才比較；即使回報污染，也無法防止已發生的修改。見 [pre-audit.sh:669](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:669)、[pre-audit.sh:728](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:728)。

本機唯讀查證輸出：

```text
existing symlink: /var -> private/var
directory test follows symlink: true
find without prune:
/var
same prune predicate as pre-audit:233:
```

另依本機 `/usr/share/man/man1/cp.1:108`，`-R` 會複製符號連結本身。

這是**程式路徑與元件行為查證，未執行寫入反例**。缺陷違反 [規格:48](/Users/eason/playground/workflow-p1/docs/acceptance/tw-ctx-opt-s1.md:48)「全程不改動受檢工作樹」的保護要求，屬第一層資料保護／規格未達阻塞，不套用第二層重大三條件。

修正應在執行驗收前拒絕或安全重建這類 `.git`，並確認副本 Git 管理資料內的連結不會連回原 repo；補上原 index／內容不變的回歸測試。[交接紀錄:13](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/handoff-p1.md:13)「所有符號連結」的描述也須與實際範圍一致。

**[建議]：本輪無新增獨立建議。**

**3. 前輪修正與紅燈後測試複核**

| 項目 | 結果與證據 |
|---|---|
| B3 一般工作檔連結 | 已加入執行前拒絕及原檔位元組不變斷言；見 [測試:864](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:864)、[測試:908](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:908)。仍有上述 `.git` 缺口。 |
| B3 雙重快照 | 已同時擷取副本與原工作樹前後快照並比較；見 `pre-audit.sh:658、668、728`。這是異動偵測，不能取代執行前隔離。 |
| S1 去重複函式 | 已修復。實測：`functions: 13 duplicates: {}`。 |
| S2 真實 linked worktree | 已補齊。使用真正 `git worktree add`，確認 `.git` 為檔案，檢查正常 exit 0、污染 exit 2，以及 linked worktree 與主 repo 內容保留；見 [測試:922](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:922)、[測試:983](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:983)。本輪未重新執行此寫入型測試。 |

對 `7101f12..32916e2` 的實測比較：

```text
assertion AST: red=152 r4=204 removed=0 added=52
git diff --numstat: 337 insertions, 1 deletion
test method sets equal: True
```

13 個測試中，11 個方法的語法樹完全不變；其餘兩個方法的 diff 為：

- `S01_1`：保留原 fixture 文字，增加巢狀內容及包含／排除斷言，見 `tests/test_tw_ctx_opt_s1_bdd.py:318`。
- `S02_2`：在既有斷言之後增加回歸子案例，見同檔 `:675、820、851、908、983`。

唯一刪除行是 fixture 字串行的替換；相同原文仍保留。逐段 diff 與斷言比較未發現刪除、放寬或繞過既有斷言。

**4. BDD 既有七項（v4 6.2）**

| 項目 | 核對結果與證據 |
|---|---|
| 1. 實際使用情境 | 切片、邊界、驗收、prompt 與 SOP 均有案例；原 repo 保護仍有 B3 缺口。規格 `docs/acceptance/tw-ctx-opt-s1.md:38、48、69、85`。 |
| 2. 關鍵斷言有效 | 包含輸出內容、排除內容、退出碼及原檔內容檢查，見測試 `:300、312、820、908、983`；尚未涵蓋 `.git` 連結。 |
| 3. 紅燈原因 | 保存 JUnit 解析為 **13 tests、12 failures、0 errors/skips**；失敗為腳本尚不存在、新旗標不支援及 SOP 未更新。見 [red-p1.md:28](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1.md:28)。 |
| 4. 規格與核准一致 | 本輪 `--verify-chain`、`--coverage-only` 均 exit 0；規格 blob 為 `aa06c6abba2a0d38699f2751e21401c76a9b544d`，符合核准紀錄 `:5–8`。 |
| 5. 資料來源一致 | 紅燈與 r4 各 13 筆皆為 fake，測試名稱集合與 JUnit 相符；對照隔離 repo、fixture、mock CLI，見測試 `:87、155、183`。mock 僅支持調度與 prompt 組裝。 |
| 6. 測試清單完整 | `--coverage-only`：13 案、13 列、無發現；非實際驗收。 |
| 7. 紅燈後未削弱 | 原 152 個斷言全部保留，增加 52 個；詳見上節實測。 |

**5. BDD 新增六項（v5 6.8）**

| 項目 | 核對結果與證據 |
|---|---|
| 1. 完整核准鏈 | 紀錄目錄僅有 v1；本輪以該檔執行 `--verify-chain`，exit 0。 |
| 2. 非情境區段 | 基準至受審 SHA 的規格 diff 為空，未另帶入判定規則。 |
| 3. 4.6／4.7 指令 | [plan.md:7](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/plan.md:7) 要求全套測試、完整 `--run` 與逐版核對，明禁 `--cases`／`--regression`；未驗證未來實際整合執行。 |
| 4. 跨階段測試修改 | 本案為 p1；完整核對紅燈至受審 SHA 的測試差異，未削弱斷言。 |
| 5. 「既有」案例 | 唯一既有案例 `TWS1_S04_2` 方法語法樹不變，仍執行品質門禁與既有 Teamwork 套件；見測試 `:1704、1720、1742`。 |
| 6. 紀錄分支版本 | 核准檔 `git ls-files --error-unmatch` 通過、`git diff --exit-code HEAD` 無差異；歷史僅建立紀錄的 `63b8ae4`，無後續改寫。核准例外為空，見核准紀錄 `:11–14`。 |

**6. 本輪驗證結果**

| 實際執行項目 | 實測結果 |
|---|---|
| 46 個追蹤中 `.sh` 的 `/bin/bash -n` | 0 failures |
| 6 個異動 Shell 檔的 `shellcheck -S warning` | exit 0，無診斷 |
| `workflow-qa/doc-size-gate.sh --ci` | exit 0，四份文件符合上限 |
| `workflow-qa/check-agent-neutrality.sh --ci` | exit 0，10 targets checked |
| BDD `TWS1_S03_4`、`TWS1_S04_1` | `Ran 2 tests … OK` |
| 核准鏈、coverage-only | 均 exit 0 |
| `git diff --check a4a1beb 32916e2` | exit 0，無輸出 |
| 保存 r4 JUnit／資料來源解析 | 13 tests、0 failures/errors/skips；13 筆 fake；名稱集合一致 |

[acceptance-run-p1-r4.md:7](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/acceptance-run-p1-r4.md:7) 的 13/13 與保存 JUnit 相符；HEAD、規格雜湊、工具雜湊亦吻合。這是**保存證據核對**，並非本輪重新執行完整驗收，也不能消除未覆蓋的 B3 缺口。

**7. 未驗證項目與原因**

- 未重跑完整 `ac_trace.py --run`、`tests/run-all.sh`、其餘 BDD、Teamwork `test-entries.sh`／`selftest.sh`：會建立檔案、隔離 repo、mock CLI，或執行 git 寫入，違反本輪嚴格唯讀限制。副作用見測試 `:87、155、924`。
- 未執行 `.git` 連結寫入反例、歷史紅燈回放、變異測試。
- 未驗證真實 Planner／Auditor CLI、遠端即時推送狀態及後續 4.6／4.7 整合驗證。
- 交接所列 `scan-quiet.sh` 與全套測試結果，未當作本輪獨立重驗結果。

**8. 試跑觀察**

- 系統 git 啟動器嘗試建立 xcrun 暫存快取而被拒絕；改用 CommandLineTools git 完成唯讀檢查。
- 一次 heredoc 在 shell 建立暫存檔時被拒絕，尚未執行分析程式；改用 `python3 -c` 完成檢查。
- 全程未修改檔案、未執行 git 寫入；審查紀錄以本回覆交付。

審查結論：需修正