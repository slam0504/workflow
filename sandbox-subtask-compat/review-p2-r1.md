本輪發現一項外部連結保護缺陷，需修正後重新送審。全程未修改檔案或執行 git 寫入。

基準 SHA：79bd2151d675ddac652d5a2a4f04eef56bfaa757
受審 SHA：b71922772591bd990f97e0c012dc7c97d6bdc7d4

**問題清單**

- **[阻塞] 複製模式的來源 symlink 可使外部連結被判為可移除。** `uninstall.sh:320` 只檢查 `.workflow` 本身；`:366` 檢查設定中的根目錄，卻未檢查 `.workflow/<skill>/skill` 的路徑元件。`:462` 呼叫 `wf_skill_source_dir`，後者以 `cd -P` 解析來源實體位置（`lib/installer-lib.sh:666–671`）；`wf_symlink_state` 再比較解析後的位置（`:756–758`），相同即回傳 `ok`，最後於 `uninstall.sh:561` 移除連結。

  具體反例：合法 `--copy` 安裝後，將 `.workflow/teamwork-workflow/skill` 換成指向 `/external/skill` 的 symlink，再將 `.claude/skills/teamwork-workflow` 改為直接指向同一外部目錄。依上述程式路徑，來源與目標均解析成 `/external/skill`，因此外部連結會被移除，違反 `docs/acceptance/sandbox-subtask-compat.md:56` 的保留要求。這是靜態查證結果，未執行刪除反例。

  請在解析來源前檢查複製來源的全部路徑元件，並確認實體來源位於允許範圍；補上來源目錄被替換為外部 symlink 的回歸測試。現有外部連結測試僅替換目標，沒有替換來源（`tests/test_sandbox_subtask_compat_p2_bdd.py:182–188`）。此項屬第一層安全／規格未達阻塞。

- **[建議] 將主要安全情境拆成獨立測試。** 紅燈在雙語 help 檢查即停止（`red-p2.md:28`、測試檔 `:64`），尚未到達卸載行為。紅燈原因確實與新功能尚未實作相符，但無法單獨證明後續移除與保護斷言曾因目標行為缺失而失敗。

**本輪實際驗證**

以下命令均為 exit 0：

- `git diff --check 79bd215 b719227`。
- `git diff --exit-code c487b77 b719227 -- tests`：紅燈後測試未修改，沒有削弱斷言。
- 規格與核准 commit 的內容比對、規格及紅燈 commit 的祖先檢查。
- `/bin/bash -n uninstall.sh`、`shellcheck -S warning uninstall.sh locales/en.sh locales/zh-TW.sh`。
- 記憶體內靜態檢查：未含 `<<` 或遞迴 `rm`；新增 Python 測試通過 AST 語法解析。
- 英文、繁中 `uninstall.sh --help`：均包含 `--project-dir`。
- `ac_trace.py --verify-chain …/acceptance-approval-v1.md`：結論通過。
- 核准檔的 `git ls-files --error-unmatch`、`git diff --exit-code HEAD`：已追蹤且未修改；歷史僅見建立紀錄的 `d90e73e`。
- 紅燈 commit 的 `Phase: sandbox-subtask-compat-p2` trailer 核對。
- 變更白名單核對：5/5 符合 `docs/plans/sandbox-subtask-compat-plan.md:17`。
- 工作樹檢查：輸出空白。

另以唯讀抽取的 `_check_project_rel_dir_safe` 探測既有路徑：合法目錄 exit 0；一般檔案與既有 symlink 均按預期回傳 exit 2。這確認 helper 本身有效；阻塞點在於來源路徑未呼叫該防護。

**保存證據複核，非本輪重跑**

- 紅燈：`.scratch/ac-runs/06b3749f/junit.xml:3` 記錄 1 項測試、1 failure、0 error／skip；失敗內容與 `red-p2.md:28` 一致。
- 部分驗收：`.scratch/ac-runs/a4083e22/junit.xml:3` 記錄 1 項測試、0 failure／error／skip；`acceptance-run-p2.md:9–18` 綁定指定案例、受審版本及 v1 規格。
- 規格、紅綠報告與工具內容雜湊吻合；測試清單於 `docs/acceptance/sandbox-subtask-compat.tests.md:11` 正確登記唯一 p2 測試。
- `fake` 資料宣告與程式碼相符：測試自行建立專案並呼叫實際安裝／卸載腳本，未 mock 移除邏輯（測試檔 `:42–46`、`:79–90`、`:217–233`；資料紀錄 `.scratch/ac-runs/a4083e22/data-sources.jsonl:1`）。
- 關鍵斷言確實檢查預覽、移除、實體目錄、外部連結、設定與父目錄 symlink 保護（測試檔 `:104–149`、`:221–251`、`:266–378`），但未涵蓋上述來源替換反例。
- 交接所述既有回歸結果有保存 log 支持：`m2-r1-verify.log:241` 為 235 passed、0 failed；`:370` 為 128 passed、0 failed。
- 部分驗收明示不能取代 4.6／4.7（`acceptance-run-p2.md:1–3`）；完整驗收與逐版核對仍列於規劃書 `:8–10`，未將部分驗收當成完整驗收。

上述紀錄路徑以 `/Users/eason/playground/workflow-records/sandbox-subtask-compat/` 為根目錄；回歸 log 使用交接紀錄 `handoff-p2.md:19` 所列完整路徑。

**未驗證項目與原因**

- 未重跑 p2 BDD、`ac_trace.py --red`／`--run --cases`、安裝／卸載反例、pre-audit 或回歸套件：會建立、修改或刪除檔案，不符合嚴格唯讀限制。參見測試檔 `:70`、`:178–180`，以及 `bdd-acceptance/tools/ac_trace.py:1069–1079`。
- 未實測新增阻塞反例的移除結果；判定依據為上述完整程式路徑。
- 未執行完整 15 案例驗收及 `tests/run-all.sh`；交接紀錄 `:20` 明列尚待後續階段執行。
- 部分驗收外層 exit 3 僅有 `handoff-p2.md:18` 記載；保存報告記錄的是測試子程序 exit 0（`acceptance-run-p2.md:14`），本輪未重新量測外層結束碼。

**試跑觀察**

系統 git／Python 包裝器曾嘗試建立 xcrun 快取，遭唯讀環境拒絕；後續使用實際開發工具執行檔完成檢查，未解除唯讀限制。這些環境訊息未列為產品測試失敗。

審查結論：需修正