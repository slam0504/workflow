本輪需修正：發現兩項第一層硬阻塞，分別涉及安裝覆寫保護與已核准的設定搜尋行為。既有六個案例的轉綠證據成立，但未涵蓋這兩個反例。

基準 SHA：bfd83e2315cbea108deb9b6080b1266a57b5266f
受審 SHA：1704c97929996c4857687d28d9a6bb37b8d81379

**問題清單**

1. **[阻塞] `--copy` 未保護 `.workflow` 內既有檔案及外部連結。**  
   安裝前的衝突檢查只涵蓋 skill 連結與設定檔（`install.sh:1541`、`install.sh:1558`）；複製階段直接以 `cp -p` 覆寫執行檔（`install.sh:1255`、`install.sh:1258`、`install.sh:1268`），未檢查目的檔是否為既有衝突檔或 symlink。

   具體反例：專案已有自訂 `.workflow/lib/workflow-common.sh`、尚無 `roles.conf` 時，執行 `--project-dir <proj> --copy` 不會在前置檢查拒絕，而會覆寫該檔；若 `.workflow/lib` 指向外部目錄，複製亦可能寫出專案範圍。這違反 `SBX_S02_3` 的不覆寫衝突檔案要求（`docs/acceptance/sandbox-subtask-compat.md:55`），並構成資料／路徑安全缺陷。現有測試僅構造 `.claude/skills/teamwork-workflow` 衝突，未涵蓋複製目的地（`tests/test_sandbox_subtask_compat_p1_bdd.py:937`）。

   應在任何複製前檢查目的目錄、檔案及其實體路徑，保留相同內容的冪等重跑，並依既有衝突／備份契約處理不同內容；補上上述反例。

2. **[阻塞] `XDG_CONFIG_HOME` 額外停用了專案設定自動搜尋。**  
   核准契約規定：未傳 `--config`、未設 `WORKFLOW_CONFIG` 與 `WORKFLOW_HOME` 時，先搜尋工作目錄及執行環境內的 `roles.conf`，最後才回退 XDG 路徑（`docs/plans/sandbox-subtask-compat-plan.md:26`；案例要求見 `docs/acceptance/sandbox-subtask-compat.md:54`）。

   實作卻另外要求 `XDG_CONFIG_HOME` 為空，才搜尋 `<WORKDIR>/.workflow/roles.conf`（`lib/wf-dispatch.sh:650`）及 `<REPO_ROOT>/roles.conf`（`lib/workflow-common.sh:207`）。因此，僅設定 XDG 位置就會跳過專案設定，可能讀取全域角色／隔離設定，或因找不到設定而失敗。這是規格未達，依第一層判定阻塞。

   現有測試 helper 主動移除 `XDG_CONFIG_HOME`，所以六例通過無法排除此反例（`tests/_sbx_helpers.py:44`）。應依核准順序修正，並新增保留 XDG 設定時的案例。

上述兩項均由實際程式路徑查證；涉及寫入的反例未在本輪執行。

**驗證結果**

本次實際執行：

- `git status --porcelain --untracked-files=all`：exit 0、輸出空白；審查結束時再次檢查亦空白。
- `git diff --check bfd83e2 1704c97`：exit 0。
- 全部 53 支已追蹤 shell 腳本執行 `/bin/bash -n`：全部通過。
- 五支調度 CLI 的英文／繁中 `--help`：共 10 次，皆 exit 0，皆包含 `--isolation`。
- `ac_trace.py --verify-chain …/acceptance-approval-v1.md`：exit 0、結論通過。
- 紀錄 worktree 的核准檔 `git ls-files --error-unmatch`、`git diff --quiet HEAD`：皆 exit 0。該檔歷史僅有 `d90e73e` 一筆，目錄中僅有 v1 核准紀錄。
- `git merge-base --is-ancestor 117a031 HEAD`：exit 0；目前規格雜湊為 `5e12ed0224d868d4796699d4b3a45deb2e2876e8`，符合核准紀錄第 5–6 行。
- 紅燈 commit 的 `verify-trailers.sh --red-commit … --phase sandbox-subtask-compat-p1`：exit 0。
- `git diff --exit-code 1a6f0aa 1704c97 -- tests docs/acceptance/sandbox-subtask-compat.tests.md`：exit 0；紅燈後未修改測試或測試清單。
- 遠端追蹤分支頂端與受審版本一致；變更的 12 個檔案均符合 p1 白名單（`docs/plans/sandbox-subtask-compat-plan.md:16`）。

**六個 BDD 案例與證據核對**

| 案例 | 審查結果與斷言位置 |
|---|---|
| SBX_S01_1 | 有檢查三種設定來源、優先序、exit 5 與保留 prompt；見測試檔第 199、220、327 行。 |
| SBX_S01_2 | 有實際呼叫調度入口，檢查 mock CLI 成功、無 CLI 降級及既有 exit 3；見第 421、446、467 行。 |
| SBX_S01_3 | 有檢查非法值、雙語 help 及四支入口轉傳；見第 548、606、704 行。 |
| SBX_S02_1 | 有檢查重跑、複製結構、相對連結、預設值、覆寫 isolation 與複本入口；見第 735、749、752、758、779、802 行。 |
| SBX_S02_2 | 有檢查連結安裝、自動搜尋及 `WORKFLOW_HOME` 隔離；第 860、879 行的斷言有效，但未涵蓋上述 XDG 反例。 |
| SBX_S02_3 | 第 914、932、950 行確實檢查無效組合與 skill 路徑衝突；未涵蓋上述 runtime 複製衝突。 |

表中測試檔均指 `tests/test_sandbox_subtask_compat_p1_bdd.py`。六例皆與實際使用情境相關，清單逐例登記完整（`docs/acceptance/sandbox-subtask-compat.tests.md:5–10`）。

另已讀取原始保存證據：

- `.scratch/ac-runs/0aefff9a/junit.xml`：6 tests、6 failures、0 errors、0 skipped；失敗原因為尚不支援新參數，與紅燈報告第 28–33 行一致。
- `.scratch/ac-runs/40df3ff6/junit.xml`：6 tests、0 failures、0 errors、0 skipped；符合部分驗收報告第 9–14 行。
- 兩次 `data-sources.jsonl` 均各有六筆 `fake`，與測試建立隔離設定、專案及 mock CLI 的程式碼相符。mock 位於外部 Agent CLI 邊界，未取代受測安裝或調度邏輯。
- 規格及規劃書在本次 diff 均未修改；沒有把變更行為標為「既有」、非情境區段偷改判定或削弱紅燈斷言的情形。

**未驗證項目與原因**

- 未重跑六個 BDD 測試、`ac_trace.py --red`／`--run --cases`、`tests/run-all.sh` 與安裝反例：這些操作會建立檔案，部分測試還會執行測試用 git 寫入（測試檔第 36–69 行），不符合本輪嚴格唯讀限制。上述轉綠結果是已查閱的既有證據。
- 交接紀錄所稱全套回歸與 pre-audit 通過，本輪未獨立重跑，亦未取得完整原始輸出；不能視為本輪實測結果（`/Users/eason/playground/workflow-records/sandbox-subtask-compat/handoff-p1.md:27–28`）。
- 尚未執行 4.6／4.7 整合驗收。部分驗收報告已正確註明不可用於這兩節（`/Users/eason/playground/workflow-records/sandbox-subtask-compat/acceptance-run-p1.md:1–3`）；規劃書第 8–9 行列出的最終驗證包含逐版核對與完整 `--run`。

**試跑觀察**

系統 `git` 包裝器嘗試建立 xcrun 快取時遭唯讀環境拒絕；後續直接使用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀檢查，未要求放寬權限。全程未修改檔案、未執行 git 寫入操作。

審查結論：需修正