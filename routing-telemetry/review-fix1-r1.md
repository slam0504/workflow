基準 SHA：33e287329bdb4ae34b1e5a31fe51da37c363360f
受審 SHA：105861646c2ecb0325ae8dd74be7f6e49ea86371

本輪需修正：新增檢查仍會漏掉「尚不存在、僅大小寫不同、實際指向同一檔案」的輸出路徑。依草案第 4.4 節，此項屬完成條件未達及資料損毀風險，適用第一層硬阻塞。

**問題清單**

- **[阻塞] B1：不分大小寫的檔案系統上，新檔案的大小寫別名未被拒絕。**

  [pre-audit.sh:501](/Users/eason/playground/workflow-rt-fix1/teamwork-workflow/skill/scripts/pre-audit.sh:501) 建立的路徑變體仍保留檔名大小寫；[pre-audit.sh:537](/Users/eason/playground/workflow-rt-fix1/teamwork-workflow/skill/scripts/pre-audit.sh:537) 的 `samefile` 在目標不存在時略過比對，後續 inode 比對也無法識別尚不存在的檔案。

  本次以工作目錄外的 `/Users/eason/playground/workflow-records/routing-telemetry` 為測試目錄，先實測 `plan.md` 與 `PLAN.MD` 的 `samefile=True`，再從受審檔原樣擷取 resolver 與 `telemetry_paths_overlap` 函式執行唯讀查證：

  ```text
  candidate: REVIEW-FIX1-NEVER-CREATED.JSONL
  telemetry: review-fix1-never-created.jsonl
  兩個路徑均不存在
  guard_exit=1；預期重疊應回傳 0
  查證程式 exit 1
  ```

  這會讓 [pre-audit.sh:842](/Users/eason/playground/workflow-rt-fix1/teamwork-workflow/skill/scripts/pre-audit.sh:842) 放行。依後續程式路徑，合法的 `--breaker-input` 可先建立遙測檔（[pre-audit.sh:1565](/Users/eason/playground/workflow-rt-fix1/teamwork-workflow/skill/scripts/pre-audit.sh:1565)、[l0-routing-telemetry.py:1353](/Users/eason/playground/workflow-rt-fix1/teamwork-workflow/skill/scripts/l0-routing-telemetry.py:1353)），結尾再以大小寫別名執行 `mv`，仍可能將 JSONL 覆寫為審查包（[pre-audit.sh:1756](/Users/eason/playground/workflow-rt-fix1/teamwork-workflow/skill/scripts/pre-audit.sh:1756)）。**判定函式的漏判已實測；實際覆寫未執行。**

  新增的不存在目標測試只使用完全相同的路徑字串，未涵蓋此反例（[test_pre_audit.sh:738](/Users/eason/playground/workflow-rt-fix1/tests/telemetry/test_pre_audit.sh:738)）。修正須涵蓋不存在目標的檔案系統大小寫語意，並補上寫入前拒絕、無遙測檔及審查包產出的自動化斷言。

**範圍與交接核對**

- `git diff --stat <base> <review>` exit `0`：僅修改 `pre-audit.sh` 與 `test_pre_audit.sh`，符合[交接紀錄:14](/Users/eason/playground/workflow-records/routing-telemetry/handoff-fix1.md:14)。
- 測試 diff 顯示，既有部分僅更改九個組別標題，新增第十組，未刪除既有斷言；新增測試實際呼叫正式腳本並檢查退出碼、檔案雜湊及產物（[test_pre_audit.sh:685](/Users/eason/playground/workflow-rt-fix1/tests/telemetry/test_pre_audit.sh:685)）。
- 防護位置確實早於第一個 `mktemp`，也早於遙測寫入；但上述別名漏判使修復未完整達成（[pre-audit.sh:841](/Users/eason/playground/workflow-rt-fix1/teamwork-workflow/skill/scripts/pre-audit.sh:841)、[pre-audit.sh:930](/Users/eason/playground/workflow-rt-fix1/teamwork-workflow/skill/scripts/pre-audit.sh:930)）。

**本次實測結果**

下列命令均在指定工作目錄執行，未進行 git 寫入：

| 檢查 | 結果 |
|---|---|
| 分別執行 `/bin/bash -n` 檢查兩個變更腳本 | 各 exit `0` |
| `shellcheck -S warning` 檢查兩個變更腳本 | exit `0` |
| `git diff --check <base> <review>` | exit `0` |
| `git merge-base --is-ancestor <base> <review>` | exit `0` |
| `python3 -B -m unittest discover -s tests/telemetry -p test_domain.py -v` | exit `0`，9 項通過 |
| `bash workflow-qa/doc-size-gate.sh --ci` | exit `0` |
| `bash workflow-qa/check-agent-neutrality.sh --ci` | exit `0`，檢查 12 個目標 |
| 正式 CLI 的同路徑新檔、非正規同路徑、預期 verify log 碰撞 | 各 exit `2`，錯誤訊息符合預期，目標均未建立；檢查程式 exit `0` |
| 不存在目標的大小寫別名反例 | 函式錯誤回傳 `1`；查證程式 exit `1` |
| 最後的 `git status --porcelain --untracked-files=all`、`find teamwork-workflow tests -name __pycache__` | 均無輸出，exit `0` |

另已讀取既有提交後證據：日誌記載新增十組測試及相關回歸通過；完整驗收報告記載指定受審版本 10/10、0 skipped。這些是**既有執行紀錄**，並未涵蓋本次發現的反例（[verify-fix1.log:20](/Users/eason/playground/workflow-records/routing-telemetry/verify-fix1.log:20)、[acceptance-run-fix1.md:7](/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-fix1.md:7)）。

**未驗證項目與原因**

因嚴格唯讀，本次未重新執行下列會建立檔案、測試倉庫或驗收報告的命令：

- 雙 Python 版本的 `tests/telemetry/test_pre_audit.sh`、`tests/telemetry/run.sh`。
- `tests/integration/routing_telemetry/run.sh`、`tests/pending/run.sh`、`tests/integration/triage_breaker/run.sh`。
- `test_tw_ctx_opt_s1_bdd.py`／`test_tw_ctx_opt_s2_bdd.py` 的 25 項測試，以及完整 BDD／`ac_trace.py --run`。
- 大小寫別名造成實際覆寫的完整重現。

測試套件的建目錄及 git 寫入可見 [test_pre_audit.sh:32](/Users/eason/playground/workflow-rt-fix1/tests/telemetry/test_pre_audit.sh:32)、[test_pre_audit.sh:178](/Users/eason/playground/workflow-rt-fix1/tests/telemetry/test_pre_audit.sh:178)。本次未將既有日誌當成本輪重新執行的結果。

**試跑觀察**

系統 `/usr/bin/git` 與 `/usr/bin/python3` 啟動器曾嘗試建立 `/tmp/xcrun_db-*` 快取，遭唯讀環境拒絕；後續改用 Command Line Tools 內的實際執行檔，檢查可正常完成。全程未要求提權，亦未修改檔案。

審查結論：需修正