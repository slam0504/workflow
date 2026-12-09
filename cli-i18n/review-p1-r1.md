本輪需修正：發現 1 項測試隔離缺陷。受審 SHA 的 CI 全部通過，但未涵蓋外部 `WORKFLOW_CONFIG` 造成的設定檔路徑逸出。

**1. 審查範圍**

- 基準 SHA：`e8e84c5081e43ab6ae35416349d6b76986effc96`
- 受審 SHA：`be12886af807f9217e909be3e387c6a934a86cca`
- 工作目錄：`/private/tmp/workflow-cli-i18n-p1`
- 依草案第 4.4 節及 BDD skill 第 9 節審查。17 個變更檔案均在核准範圍內，對照 `/Users/eason/playground/workflow-records/cli-i18n/plan.md:18` 與 `git diff --name-status`。
- 本輪未修改任何檔案、未執行 git 寫入；結束時 `git status --porcelain` 輸出空白，exit 0。

**2. 問題清單**

**[阻塞] B1：BDD 安裝測試未隔離 `WORKFLOW_CONFIG`，可能在暫存 HOME 之外建立設定檔。**

`tests/test_cli_i18n_bdd.py:48–65` 的 `_clean_env()` 複製目前環境，但未移除 `WORKFLOW_CONFIG`。安裝測試於 `:347–352`、`:375–380`、`:400–404` 使用暫存 `--home` 執行實際安裝；然而 `install.sh:73–79` 明確讓 `WORKFLOW_CONFIG` 優先於 `--home`，不存在的設定檔會由 `install.sh:605–610` 寫入。

本輪透過同一 `_run_cli()` helper 執行 **dry-run**，指定暫存 home 與另一個設定檔位置，實測：

```text
WORKFLOW_CONFIG retained: /private/tmp/workflow-cli-i18n-p1/.scratch/reviewer-outside-test-home.conf
exit: 0
[DRY-RUN] Config path: /private/tmp/workflow-cli-i18n-p1/.scratch/reviewer-outside-test-home.conf
sentinel exists: False intended home exists: False
```

這證明測試的設定檔位置可逸出預定隔離目錄；本輪沒有實際建立檔案。若繼承的變數指向真實 HOME 內尚不存在的設定檔，正式測試會在該處寫入。既有檔案的衝突檢查仍存在，因此此處**不主張會覆寫既有設定**。

這違反 `docs/acceptance/cli-i18n.md:84` 宣告的隔離安裝、不觸碰真實 HOME 條件，屬第一層「規格未達／安全缺陷」，不套用第二層重大三條件。

修正應在測試環境移除或明確隔離 `WORKFLOW_CONFIG`，並以外部設定檔哨兵驗證安裝結果只出現在指定測試目錄。

**[建議] S1：一併清除測試繼承的 `WORKFLOW_AGENTS_DIR`。**

同一 `_clean_env()` 也保留此變數，而 `lib/workflow-common.sh:43–49` 會優先使用它載入 Agent 註冊表。建議沿用 `tests/helpers.sh:22–28` 的環境清理範圍，避免測試結果依執行者設定而改變。這項尚無實測失敗，不另列阻塞。

**3. BDD 十三項查核**

下列紀錄檔路徑均位於 `/Users/eason/playground/workflow-records/cli-i18n/`。

| 既有七項（v4 6.2） | 查核結果與證據 |
|---|---|
| ① 實際使用情境 | 涵蓋語系優先序、回退、安全輸入、八支 CLI、互動安裝及擴充；規格 `docs/acceptance/cli-i18n.md:27–99`。隔離條件有 B1 缺陷。 |
| ② 關鍵斷言 | 實際檢查輸出、結束碼、marker、設定檔及 symlink，未以 mock 取代 CLI；`tests/test_cli_i18n_bdd.py:145–146`、`:215–224`、`:279–281`、`:293–338`、`:355–366`、`:450–470`。 |
| ③ 紅燈原因 | `red-p1.md:28–40` 顯示缺少引擎、中文用法／提示及 README 說明；保存的紅燈 JUnit 實測解析為 14 tests、13 failures、0 errors，唯一通過者為既有案例 S04_2。 |
| ④ 規格與核准一致 | `--verify-chain`、`--coverage-only` 均 exit 0；規格雜湊皆為 `a4812f813fdfe1657ed80276bf9736375d3d8350`。 |
| ⑤ 資料來源宣告 | `.scratch/ac-runs/e0a79a23/data-sources.jsonl:1–14` 與測試程式一致：14 個案例均為受控環境／暫存資料的 `fake` 模式，實際執行 Bash CLI。環境隔離缺陷另見 B1。 |
| ⑥ 測試清單完整 | `docs/acceptance/cli-i18n.tests.md:5–18` 共 14 列；`--coverage-only` 回報 14 案例、14 列、無發現。補充 shell 測試涵蓋八支 CLI 的未知選項，見 `tests/test-i18n.sh:230–240`。 |
| ⑦ 紅燈後斷言未削弱 | `git diff --exit-code 93a612a be12886 -- tests/test_cli_i18n_bdd.py docs/acceptance/cli-i18n.tests.md`：exit 0、無差異。 |

| 新增六項（v5 6.8） | 查核結果與證據 |
|---|---|
| ① 完整核准歷史鏈 | 目錄僅有 v1；本輪以該完整版本集合執行 `--verify-chain`，通過。 |
| ② 非情境區段規則 | 開頭、檢查清單與例外區段未另藏放寬判定規則；`docs/acceptance/cli-i18n.md:1–25`，例外為「無」。 |
| ③ 完整驗證指令 | `plan.md:8–11` 包含完整 `--run` 與 `--verify-chain`，無 `--cases`、`--regression` 或改寫結束碼包裝。本輪尚未進入 4.6／4.7。 |
| ④ 跨階段測試變更 | 本次為 p1 首輪，尚無較早階段的 Reviewed-SHA；已核對紅燈 commit 至受審 SHA，測試與清單無差異，祖先檢查 exit 0。 |
| ⑤ 「既有」行為分類 | S04_2 保留英文提示及機器欄位；紅燈 JUnit 中該案例已通過。規格 `:85`、測試 `:368–423`、驗收報告 `:77–78` 相符。 |
| ⑥ 核准檔來源與例外 | v1 的 `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit 0；歷史僅 `69ff46a` 建立紀錄，無較早版本可遭事後修改。`acceptance-approval-v1.md:11–14` 無例外。 |

**4. 驗證結果與未驗證項目**

| 本輪實際執行 | 結果 |
|---|---|
| `/bin/bash --version` | Bash 3.2.57 |
| 全部 36 支追蹤中 `.sh` 執行 `/bin/bash -n` | 0 failures；包含全部 13 支新增／修改腳本 |
| 唯讀 BDD 子集：S01_1–4、S02_1、S03_1–3、S05_2 | `Ran 9 tests`、`OK` |
| 八支 CLI 的繁中未知選項 | 全部 stdout 空白、stderr 含「用法」；六支 exit 1、兩支 QA 腳本 exit 2 |
| `--verify-chain`、`--coverage-only` | 均通過；後者僅為對照檢查 |
| 兩項品質檢查 | 文件大小及 Agent 中立性檢查皆 exit 0 |
| `git diff --check` | exit 0 |

另已直接查核受審 SHA 的 [GitHub Actions run 96](https://github.com/slam0504/workflow/actions/runs/48303000894)：

- [Ubuntu job](https://github.com/slam0504/workflow/actions/runs/48303000894/job/148299974202)：`shellcheck -S warning` 步驟成功；267 與 14 個 Python 測試均通過。
- [macOS job](https://github.com/slam0504/workflow/actions/runs/48303000894/job/148299974938)：日誌確認 checkout 為受審 SHA、Bash 3.2.57，相容性及靜默錯誤掃描成功。

保存證據也相符：`acceptance-run-p1.md:7–23` 綁定受審 SHA、14/14 通過；指定 `p1-run-all.log:1465–1492` 記錄 11 套 shell 測試、兩項品質檢查、267+14 Python 測試及乾淨工作樹通過。該本機日誌的 ShellCheck 是略過，以上 CI 證據補足實際執行結果。

本輪因嚴格唯讀，**未重跑**完整 `tests/run-all.sh`、`tests/test-i18n.sh`、267 項工具測試、完整 BDD 安裝案例及 `ac_trace.py --red／--run`：它們會建立測試檔案、symlink、JUnit 或驗收產物。上述完整結果採查閱既有證據與同 SHA CI，並非宣稱本輪重跑。B1 的實際寫入路徑亦未執行，僅以 dry-run 與寫入程式碼確認。

**5. 試跑觀察**

初始 `/usr/bin/git` 呼叫出現 xcrun 嘗試建立快取遭唯讀環境拒絕的訊息；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成查核，未提升權限。紀錄 worktree 原有兩個未追蹤審查檔，本輪未修改。

審查結論：需修正