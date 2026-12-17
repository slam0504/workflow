基準 SHA：e804c666930b80e8da83115ac1a0c51abd635649
受審 SHA：4079ee93886c20a6fe17cf6a015047ac3f5bf10d

本輪需修正：前輪錯誤碼與候選原文保留問題已修正，但 Planner 新的暫存位置使「原子發布」完成條件無法保證。全程未修改檔案，未執行 Git 寫入。

**1. 問題清單**

- **[阻塞] Planner 正規化發布可能跨檔案系統，失去原子發布保證。**  
  `teamwork-workflow/skill/scripts/invoke-planner.sh:350` 改在 `${TMPDIR:-/tmp}` 建立正規化檔，`:365` 直接將它 `mv` 至輸出位置，沒有確保兩者位於相同檔案系統。當暫存目錄與專案位於不同磁碟或掛載點，`mv` 會改採複製、刪除；本機說明 `/usr/share/man/man1/mv.1:141–154` 明載此行為，甚至先移除目的檔。此時讀取者可能看到未完成內容，搬移失敗也可能破壞既有正式輸出；保留原始候選檔不能保護舊輸出。  
  `docs/plans/sandbox-subtask-compat-plan.md:20` 明確要求原子發布，故屬第一層完成條件未達。請將最終發布用暫存檔建於輸出目錄，檢查建立及搬移結果，成功後才清理原始候選檔。

- **[建議] 權限失敗測試應確認失敗發生於發布步驟。**  
  新測試確實使用 `0555` 目錄，沒有 mock 檔案操作；但斷言只有 exit 1、沒有成功訊息及候選內容完整，未核對失敗原因。若 Planner 提早在 `mktemp` 或驗證步驟失敗，也會符合目前斷言。請增加發布失敗診斷的斷言，並區分建立暫存檔失敗與發布失敗。位置：`tests/test_sandbox_subtask_compat_p5_bdd.py:575–610`。

**2. 前輪修正複核**

- 收尾函式的 `mktemp`、所有 `mv`，以及 finalize 入口的 `mkdir -p` 已有顯式錯誤檢查。位置：Planner `:333–395`、`:423–429`；Auditor `:298–311`、`:336–342`。
- Planner 已先發布正規化檔，成功後才刪除原始候選檔。位置：`invoke-planner.sh:365–371`。這修正了前輪「先刪原文」問題，但仍有上述跨檔案系統風險。
- 原紅燈測試類別 AST 完全一致；以 Python AST 比對紅燈 commit 與本輪版本，exit 0，輸出：`Original red-test class AST identical; 3 original tests unchanged`。
- 成功日誌引用已一致：`handoff-p5.md:23` 與 `review-pack.md:41` 均指向 `logs/m4.5-r2-verify.log`；該日誌 `:3456–3457` 記錄可執行檢查全部通過，並揭露 ShellCheck 略過。

上述 `review-pack.md` 與日誌位於：
`/Users/eason/.gemini/antigravity-cli/brain/5b6965d3-85c2-477b-ad87-0b69ae3d0d1a/scratch/teamwork-runs/sandbox-subtask-compat/`。

**3. 本輪實測結果**

- 12 支指定腳本逐支執行 `/bin/bash -n`：全部 exit 0，且均不含 `<<`。清單依 `tests/test_sandbox_subtask_compat_p4_bdd.py:26–39`。
- `bash workflow-qa/doc-size-gate.sh --ci`：exit 0。
- `bash workflow-qa/check-agent-neutrality.sh --ci`：exit 0，12 個目標通過。
- `ac_trace.py --coverage-only`：exit 0，15 個案例與測試清單對照通過；此項不是驗收。
- `ac_trace.py --verify-chain acceptance-approval-v1.md`：exit 0。核准檔的 `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit 0；歷史僅有建立核准紀錄的 commit。
- 唯讀故障注入：擷取受審函式，保留 `finalize_* ... || fin_rc=$?` 呼叫方式，令 Auditor `mv`、Planner `mktemp`、Planner 正規化發布 `mv` 分別回傳 73。三項均得到 `finalize_rc=1`、程序 exit 1，沒有發布成功訊息。檔案操作以函式替代，未實際建立、搬移或刪除檔案；此項僅驗證錯誤碼傳遞。
- `git diff --check`：exit 0；10 個變更檔案均在允許範圍內，對照 `milestones.md:136–137`。
- P1–P4 測試及驗收規格相對基準未修改，`git diff --quiet ... -- <上述檔案>`：exit 0。
- 工作樹乾淨；本機 HEAD、遠端追蹤分支均符合送審版本。這是本機 ref 核對，未執行 fetch。

**4. 保存證據與完成條件**

- `workflow-records/sandbox-subtask-compat/acceptance-run-p5.md:5–23` 記錄本輪版本完整驗收：15/15、exit 0，沒有使用 `--cases` 或 `--regression`。
- 已讀取其對應 `.scratch/ac-runs/bd269d38/junit.xml`：26 tests、0 failures、0 errors、0 skipped，包含新增權限測試；`data-sources.jsonl` 有 15 個案例，均宣告 `fake`。
- 成功日誌 `:11–19` 記錄 P5 四項測試通過；`:3443–3457` 記錄兩組 Python 測試分別為 270 項與 141 項，後者略過 1 項，以及 20 套 Shell 測試通過。以上均為保存證據，非本輪重跑。
- `red-p5.md:19–37` 的三項紅燈落在目標斷言，並非前置環境錯誤。
- 安裝程式已移除全樹快取刪除；來源收集仍排除快取，位置：`install.sh:1345`、`:1385`、`:1643–1647`。
- 最終整合驗證與 Final Success Audit 仍列為後續步驟，尚不能視為專案結案。依據：`handoff-p5.md:28`。

**5. 未驗證項目與原因**

- 未重跑 P5 unittest、完整 `ac_trace.py --run`、`tests/run-all.sh`、安裝／卸載整合測試：會建立檔案，部分測試會初始化與提交測試 Git repository，違反嚴格唯讀限制。
- 未實際重跑 `chmod 0555` 權限測試或跨檔案系統發布：均涉及檔案寫入。本輪跨檔案系統判定依受審程式碼、明文完成條件及本機 `mv` 說明，未宣稱已重現資料損毀。
- 未執行 ShellCheck，也未取得 CI 補驗結果；保存日誌 `:123–124` 明列未安裝而略過。
- 未驗證外部 Agent 的實際生成品質；P5 證據驗證的是保留候選、驗證與發布流程。

**6. 試跑觀察**

初始 `/usr/bin/git` 啟動器嘗試建立 `/tmp/xcrun_db-*`，遭唯讀沙盒拒絕；後續直接使用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀查核，未升權。

審查結論：需修正