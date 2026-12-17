第 3 輪審查通過：前輪唯一阻塞已有對應修正，原六個 `test_SBX_*` 及共用 helper 未削弱。本結論限於本次 4.4 審查，不代表已完成 4.6 整合驗證。

基準 SHA：bfd83e2315cbea108deb9b6080b1266a57b5266f
受審 SHA：198502b91e472c8d10a3d9f3bebc15d471776b4a

**審查結果與問題清單**

- **前輪阻塞修正成立。** `_check_project_rel_dir_safe` 逐段拒絕 symlink、非目錄元件及 `..`；skill 安裝規劃另以原始專案實體根目錄核對邊界。證據：`install.sh:1112`、`:1130`、`:1136`、`:1166`、`:1193`。非複製模式的設定父目錄也在建立安裝內容前受檢查，見 `install.sh:1212`、`:1244`；實際 skill／設定寫入位於 `:2045`、`:2056`。
- **新增回歸測試直接覆蓋前輪反例。** 測試涵蓋 `.claude/skills`、`.claude` 與非複製模式 `.workflow` 指向外部目錄，搭配 `--copy`／`--backup` 共十次安裝呼叫；斷言要求拒絕、回報 symlink 路徑、外部目錄維持空白且沒有建立另一組安裝目錄。證據：`tests/test_sandbox_subtask_compat_p1_bdd.py:1219`、`:1251`、`:1288`、`:1320`。
- **原六項測試未削弱。** 本輪以 AST 比對紅燈 commit `1a6f0aa`：移除新增回歸類別後，整份測試模組完全一致，輸出為 `test_SBX count: 6`，檢查 exit 0。共用 helper 與測試清單的 `git diff --exit-code 1a6f0aa 198502b -- tests/_sbx_helpers.py docs/acceptance/sandbox-subtask-compat.tests.md` 亦為 exit 0。
- **範圍符合 p1。** 基準至受審版本共修改十二個檔案，逐項白名單核對輸出 `scope whitelist: 12 of 12 PASS`、exit 0；依據為 `docs/plans/sandbox-subtask-compat-plan.md:16`。本輪修正僅涉及 `install.sh` 與 p1 測試檔。
- **[建議] 交接紀錄補上原始驗證紀錄的確切路徑。** `handoff-p1.md:19`、`:20` 宣告 pre-audit、339/339 與 Teamwork 審計結果，但未提供相應原始 log／審計檔的完整位置；本輪無法將這些宣告列為已獨立複核結果。此項不影響已有原始 JUnit 支持的九項測試結果。

**本輪實際執行的驗證**

- `git diff --check bfd83e2 198502b`：exit 0。
- 全部五十三支已追蹤 shell 腳本執行 `/bin/bash -n`：全部通過，檢查 exit 0。
- 受影響 shell 腳本的禁用 `<<` 檢查：通過，exit 0。
- 五支調度 CLI 的英文／繁中 `--help`：共十次，全部 exit 0，均包含 `--isolation`。
- 唯讀抽取新增 helper，以既有檔案與 symlink 探測：合法目錄、尚未建立路徑均 exit 0；`..`、非目錄元件、symlink 父目錄均 exit 2。整體檢查 exit 0，未建立測試檔案。
- 對抗查證原邊界問題：同一既有 symlink 路徑，相對於 symlink 根目錄檢查為 exit 0，相對於原始根目錄為 exit 1；確認新增原始專案邊界核對具有實際作用。
- `ac_trace.py --verify-chain …/acceptance-approval-v1.md`：exit 0、結論通過。目錄只有 v1；核准檔已追蹤且與紀錄分支 HEAD 相同，兩項 git 檢查均 exit 0，歷史僅見 `d90e73e`。
- 規格與核准 commit 的內容比對、祖先檢查：均 exit 0；目前規格雜湊符合 `acceptance-approval-v1.md:6`。
- 紅燈 commit 的 Phase trailer 核對：exit 0。
- 工作樹狀態檢查：exit 0、輸出空白。

**保存證據複核；非本輪重跑**

- `.scratch/ac-runs/0aefff9a/junit.xml:3`：六項測試、六項失敗、零 error／skip。失敗訊息為新參數尚未支援，符合目標行為未實作的紅燈原因。
- `.scratch/ac-runs/00010db2/junit.xml:3`：九項測試、零 failure／error／skip；第十二行包含本輪新增回歸測試。`acceptance-run-p1.md:15` 綁定本次受審版本，第九至十四行記錄六個指定案例通過及測試指令 exit 0。
- 原六項案例登記完整，見 `docs/acceptance/sandbox-subtask-compat.tests.md:5–10`。已核對關鍵斷言確實檢查優先序、exit 3／5、參數轉傳、安裝結構、冪等性及衝突保護，見測試檔 `:327`、`:467`、`:704`、`:735`、`:802`、`:879`、`:950`。
- 資料來源六筆均宣告 `fake`，符合建立隔離設定、專案與 mock CLI 的程式碼；mock 位於外部 CLI 邊界，安裝與調度仍呼叫實際腳本。證據：`.scratch/ac-runs/00010db2/data-sources.jsonl:1–6`、測試檔 `:124`、`:733`、`:789`。

**未驗證項目與原因**

- 未重跑九項測試、`ac_trace.py --red`／`--run --cases`、安裝反例、pre-audit、`tests/run-all.sh` 或安裝／設定回歸套件：這些操作會建立、修改或刪除檔案；部分測試另執行測試用 git 寫入，見測試檔 `:36–69`，不符合嚴格唯讀限制。
- 未獨立驗證交接所稱 pre-audit、339/339 與 Teamwork 審計結果，原因如上述建議。
- 未執行 4.6 整合驗證。保存報告明示為部分驗收、不能取代 4.6／4.7，見 `acceptance-run-p1.md:1–3`；後續完整驗收要求保留於規劃書 `:8–10`。

**試跑觀察**

系統 git／Python 包裝器曾嘗試建立 xcrun 快取而遭唯讀限制拒絕；shell heredoc 也因需建立暫存檔遭拒絕。後續改用 CommandLineTools 執行檔與記憶體內 `python -c`，完成上述檢查，未要求解除唯讀限制、未修改檔案、未執行 git 寫入。

審查結論：通過