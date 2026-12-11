本輪需修正：r4 指出的兩個符號連結缺口已修復，紅燈後未削弱既有斷言；但沙盒原樣保留 Git `core.worktree` 設定，仍可能讓驗收中的 Git 指令操作原工作樹。

**1. 審查版本與範圍**

- 基準 SHA：`a4a1beb9c62a488d22307f713e17adc27f43a0c5`
- 受審 SHA：`22890c324b910c059dcdf3275b20b1a2a6dde964`
- 工作目錄：`/Users/eason/playground/workflow-p1`
- 本輪為 r5，非確認輪 3C。已載入 `git-branch-workflow`、`bdd-acceptance`，依草案 §4.4 審查基準至受審版本，重點複核 `32916e2..22890c3`。

實測 `HEAD` 與本機遠端追蹤分支均等於受審 SHA；基準及紅燈 SHA 均為其祖先。11 個異動檔符合 [plan.md:21](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/plan.md:21) 的允許範圍。審查前後 `git --no-optional-locks status --porcelain --untracked-files=all` 均無輸出。

**2. 問題清單**

**[阻塞] B4：複製的 Git 設定仍可將工作樹導回原 repo**

觸發條件是受檢 repo 的 Git 設定含有指向原工作目錄的絕對 `core.worktree`。目前程式：

1. 一般 repo 直接複製整份 `.git`；重建 `.git` 時也原樣複製 `config`，沒有移除或重新綁定工作樹設定。見 [pre-audit.sh:119](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:119)、[pre-audit.sh:131](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:131)。
2. 預檢只檢查檔案系統符號連結；`core.worktree` 是普通設定文字，不會被攔截。見 [pre-audit.sh:233](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:233)。
3. 隨後直接在副本執行驗收指令，沒有先確認 Git 實際工作樹就是副本。見 [pre-audit.sh:650](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:650)、[pre-audit.sh:665](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:665)。

因此，即使 `.git` 與 index 已獨立，驗收若執行 `git restore -- src/app.sh`，Git 仍可能覆寫原工作樹的檔案。事後快照比較只能發現已發生的異動，不能保護原本未提交的內容。見 [pre-audit.sh:669](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:669)、[pre-audit.sh:728](/Users/eason/playground/workflow-p1/teamwork-workflow/skill/scripts/pre-audit.sh:728)。

唯讀元件查證：

```text
$ GIT_OPTIONAL_LOCKS=0 /Library/Developer/CommandLineTools/usr/bin/git \
    --git-dir=/Users/eason/playground/workflow/.git \
    -c core.worktree=/Users/eason/playground/workflow-p1 \
    rev-parse --show-toplevel
/Users/eason/playground/workflow-p1
```

本機 Git 文件亦明訂：即使設定位於另一個目錄的 `.git/config`，Git 仍會使用 `core.worktree` 指定的工作樹。證據：`/Library/Developer/CommandLineTools/usr/share/man/man1/git-config.1:3622`。

這是**程式路徑、Git 文件及唯讀元件查證；未執行覆寫原檔的完整反例**。缺陷違反 [規格:48](/Users/eason/playground/workflow-p1/docs/acceptance/tw-ctx-opt-s1.md:48)「全程不改動受檢工作樹」，屬第一層資料保護／規格未達阻塞。

修正須在驗收前拒絕或安全處理這類設定，確認 Git 實際工作樹位於沙盒，並增加原檔位元組不變的回歸測試；不能只依賴事後偵測。

**[建議]：無新增獨立建議。**

**3. r4 B3 與紅燈後測試複核**

| 項目 | 結果與證據 |
|---|---|
| `.git` 本身為符號連結 | 已修復原判斷缺口：先判斷 `-L`，再移除副本連結並重建實體 `.git`。見 `pre-audit.sh:120、121、131、136`。 |
| `.git/` 內部符號連結 | 已取消 prune，納入全沙盒掃描；不安全連結會在驗收前阻斷。見 `pre-audit.sh:233、650、655`。 |
| 回歸測試 (j1) | 真實移動 Git 目錄並建立 `.git` 連結；驗收執行檔案修改與 `git add`，檢查 exit 2、原 index 無差異及原檔內容不變。見 [測試:1002](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:1002)、同檔 `:1029、1042、1044`。 |
| 回歸測試 (j2) | 建立 `.git/info/escape-link`，檢查連結逃逸阻塞、確切路徑及原檔內容不變。見 [測試:1047](/Users/eason/playground/workflow-p1/tests/test_tw_ctx_opt_s1_bdd.py:1047)、同檔 `:1075、1084、1087`。 |
| 測試涵蓋限制 | (j1)/(j2) 均未設定 `core.worktree`，因此不能排除 B4。fixture 初始化見同檔 `:87`，新增案例見 `:1004、1049`。 |

對 `7101f12..22890c3` 的實測比較：

```text
assertion AST red=152 r5=215 removed=0 added=63
test sets equal: True
unchanged methods: 11
duplicate top-level functions: []
git diff --numstat: 426 insertions, 1 deletion
```

逐段 diff 確認：

- `S01_1` 保留原 fixture 文字，增補巢狀內容及包含／排除斷言，見 `tests/test_tw_ctx_opt_s1_bdd.py:236、318`。
- `S02_2` 在既有斷言之後追加回歸子案例，見同檔 `:675、1002、1047`。
- 唯一刪除行是 fixture 字串行的替換；原文字仍保留。未發現刪除、放寬或繞過既有斷言。

**4. BDD 既有七項（v4 6.2）**

| 項目 | 核對結果與證據 |
|---|---|
| 1. 對應實際使用情境 | 切片、邊界、驗收、prompt 與 SOP 均有案例；工作樹保護仍有 B4。規格 `:38、48、69、85`。 |
| 2. 關鍵斷言有效 | 有內容包含／排除、退出碼、原 index 及原檔檢查，見測試 `:312、318、1033、1042、1084`；B4 未涵蓋。 |
| 3. 紅燈原因正確 | 保存 JUnit 為 **13 tests、12 failures、0 errors/skips**。紅燈時兩支新腳本確實不存在；其餘為新旗標及 SOP 尚未實作。見 [red-p1.md:28](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/red-p1.md:28) 及本輪歷史樹查證。 |
| 4. 規格與核准一致 | 本輪 `--verify-chain`、`--coverage-only` 均 exit 0；規格雜湊為 `aa06c6abba2a0d38699f2751e21401c76a9b544d`，符合核准紀錄。 |
| 5. 資料來源宣告一致 | 紅燈與 r5 各 13 筆均為 fake，名稱集合與各自 JUnit 相同；程式使用自建 repo、fixture 與 mock CLI，見測試 `:87、155`。 |
| 6. 測試清單完整 | `--coverage-only` 實測：13 案、13 列、無發現；此結果不是實際驗收。清單見 `docs/acceptance/tw-ctx-opt-s1.tests.md:5`。 |
| 7. 紅燈後未削弱 | 原 152 個斷言全部保留，增加 63 個；詳見上節實測及 diff。 |

**5. BDD 新增六項（v5 6.8）**

| 項目 | 核對結果與證據 |
|---|---|
| 1. 核准鏈完整 | 紀錄目錄只有 v1；本輪以該檔執行 `--verify-chain`，exit 0。 |
| 2. 非情境區段未偷渡規則 | 基準至受審 SHA 的規格 diff 為空，未改變判定規則。 |
| 3. 4.6／4.7 驗證指令 | [plan.md:7](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/plan.md:7) 要求全套測試、完整 `--run` 與逐版核對，明禁 `--cases`／`--regression`；未驗證後續實際整合執行。 |
| 4. 跨階段測試修改 | 本案為 p1；已核對紅燈至受審 SHA 的完整測試差異，未削弱斷言。 |
| 5. 「既有」案例行為 | 唯一既有案例 `TWS1_S04_2` 方法語法樹不變，仍執行品質門禁與既有 Teamwork 套件，見測試 `:1793、1800、1831`。 |
| 6. 核准檔為紀錄分支版本 | `git ls-files --error-unmatch` 通過，`git diff --exit-code HEAD` 無差異；歷史只有建立紀錄的 `63b8ae4`。核准例外為空，見核准紀錄 `:11`。 |

**6. 本輪驗證結果與 r5 驗收證據**

| 實際執行項目 | 實測結果 |
|---|---|
| 46 個追蹤中 `.sh` 的 `/bin/bash -n` | 0 failures |
| 6 個異動 Shell 檔的 `shellcheck -S warning` | exit 0，無診斷 |
| `workflow-qa/doc-size-gate.sh --ci` | exit 0，四份文件符合上限 |
| `workflow-qa/check-agent-neutrality.sh --ci` | exit 0，10 targets checked |
| BDD `TWS1_S03_4`、`TWS1_S04_1` | `Ran 2 tests … OK` |
| `ac_trace.py --verify-chain` | exit 0 |
| `ac_trace.py --coverage-only` | exit 0，13 案／13 列 |
| `git diff --check a4a1beb 22890c3` | exit 0，無輸出 |
| 保存 r5 JUnit／資料來源解析 | 13 tests、0 failures/errors/skips；13 筆 fake；名稱集合相同 |

[acceptance-run-p1-r5.md:7](/Users/eason/playground/workflow-records/tw-ctx-opt-s1/acceptance-run-p1-r5.md:7) 的 13/13 與保存的 `.scratch/ac-runs/79060722/junit.xml` 相符；HEAD、規格雜湊及工具雜湊均與本輪讀回一致。

這是**保存證據核對**，不是本輪重新執行完整驗收；13/13 不能排除未被案例覆蓋的 B4。

**7. 未驗證項目與原因**

- 未重跑完整 `ac_trace.py --run`、`tests/run-all.sh`、其餘 BDD、Teamwork `test-entries.sh`／`selftest.sh`：會建立檔案、隔離 repo、mock CLI 或執行 Git 寫入，違反嚴格唯讀限制。副作用見測試 `:87、155、925、1007`。
- 未重新執行 (j1)/(j2)、歷史紅燈回放、變異測試，以及 B4 的原檔覆寫反例。
- 未驗證真實 Planner／Auditor CLI、遠端即時推送狀態及後續 4.6／4.7 整合驗證。
- r5 驗收命令只執行指定 BDD 檔；其中 `S04_2` 呼叫的套件見測試 `:1800`，不能視為已獨立核對完整 `tests/run-all.sh` 的結果。規劃書要求的全套通過狀態，本輪仍未驗證。

**8. 試跑觀察**

系統 Git 啟動器嘗試建立 xcrun 暫存快取而被沙盒拒絕；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀查證。全程未修改檔案、未執行 Git 寫入；審查紀錄以本回覆交付。

審查結論：需修正