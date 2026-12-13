本輪需修正：發現 1 項預檢規格未達；語法、ShellCheck 與 diff 格式檢查通過。整合測試因嚴格唯讀限制未執行。

**審查範圍**

- 基準 SHA：`5d372d06a4e2f5fbf0cfb74ea807907838e92073`
- 受審 SHA：`9e2307ed13524e4621e889357471fb294a8fba5e`
- 實測 `git rev-parse HEAD` 等於受審 SHA；`git merge-base <基準> <受審>` 等於基準 SHA。
- `git diff --numstat` 顯示僅修改 `uninstall.sh`、`tests/test-uninstall.sh`、`tests/test_cli_i18n_bdd.py`，符合 [plan.md:150](/Users/eason/playground/workflow-records/agy-skills-to-agents/plan.md:150) 的允許範圍。

**問題清單**

1. **[阻塞] 舊目錄不存在時，祖先路徑的 symlink 安全檢查被略過。**

   [uninstall.sh:345](/Users/eason/playground/workflow-p5/uninstall.sh:345) 使用共用函式取得狀態，並於 [uninstall.sh:356](/Users/eason/playground/workflow-p5/uninstall.sh:356) 放行 `absent`。但共用函式在 [lib/installer-lib.sh:325](/Users/eason/playground/workflow-p5/lib/installer-lib.sh:325) 先因末端目錄不存在回傳 `absent`，直到第 330 行才檢查祖先 symlink。

   因此，若 `.gemini` 或其他祖先是 symlink，而其下 `config/skills` 不存在，並將新 skills 路徑 override 到安全位置，預檢便不會設定 `has_unsafe`。依 [uninstall.sh:398](/Users/eason/playground/workflow-p5/uninstall.sh:398) 後續控制流程，仍可能移除新路徑項目及指定清除的設定檔。

   本次以既有 symlink 作為 home、搭配安全的新路徑 override，直接呼叫實際函式，未建立或刪除檔案，輸出：

   ```text
   new path unsafe: no
   legacy path unsafe: yes
   legacy status: absent
   strict cleanup dry-run rc: 0
   ```

   這違反 [plan.md:146](/Users/eason/playground/workflow-records/agy-skills-to-agents/plan.md:146)「不安全路徑一律中止」，也使 [handoff-p5.md:16](/Users/eason/playground/workflow-records/agy-skills-to-agents/handoff-p5.md:16) 的中止保證不完整。依草案第 4.4 節，屬第一層「規格或完成條件未達」，必須修正。

   建議在卸載預檢中，先獨立檢查舊路徑所有元件的安全性，再接受 `absent`；補上「祖先為 symlink、末端不存在、新路徑 override 安全」案例，確認 exit 2，且新連結與設定檔均保留。此修正可留在 M5 允許修改的檔案內。

2. **[建議] 新增的 `/tmp` 測試目錄未納入失敗時清理。**

   [tests/test-uninstall.sh:743](/Users/eason/playground/workflow-p5/tests/test-uninstall.sh:743) 另建 `/tmp/wf-uninst-equiv.*`，只在第 756–757 行正常走完時清理；既有 EXIT trap 僅清理 `WF_TEST_TMP`，見 [tests/helpers.sh:8](/Users/eason/playground/workflow-p5/tests/helpers.sh:8)。中途命令失敗時可能留下目錄。建議將此額外目錄納入 EXIT 清理；保留 `/tmp` 與實體路徑等價性的測試目的即可。

**驗證結果**

| 本次實際執行項目 | 結果 |
|---|---|
| `/bin/bash -n uninstall.sh` | exit 0 |
| `/bin/bash -n tests/test-uninstall.sh` | exit 0 |
| `/opt/homebrew/bin/shellcheck -S warning uninstall.sh locales/en.sh locales/zh-TW.sh tests/test-uninstall.sh` | exit 0 |
| Python `ast.parse` 解析 `tests/test_cli_i18n_bdd.py` | `Python AST: OK` |
| 掃描 `uninstall.sh` 的禁用語法 | `forbidden syntax: no matches` |
| `git diff --check <基準> <受審>` | exit 0，無 diff 格式問題 |
| 共用函式的唯讀安全反例 | 重現上述 `unsafe=yes`、`status=absent`、strict dry-run exit 0 |

其他靜態核對結果：

- 清理呼叫傳入 `is_dry_run`、`strict_unsafe=1` 與全部 `WF_ALL_SKILLS`，見 [uninstall.sh:441](/Users/eason/playground/workflow-p5/uninstall.sh:441)。
- 共用函式只處理狀態為 `ok` 的連結，預覽與實際刪除分支分開，見 [lib/installer-lib.sh:402](/Users/eason/playground/workflow-p5/lib/installer-lib.sh:402)。
- 新增雙語案例實際呼叫 install/uninstall CLI 並檢查連結狀態，未以 mock 取代清理流程，見 [tests/test_cli_i18n_bdd.py:566](/Users/eason/playground/workflow-p5/tests/test_cli_i18n_bdd.py:566)。
- 真實 HOME 比對已移至測試尾端，監控清單也加入舊路徑，見 [tests/test-uninstall.sh:22](/Users/eason/playground/workflow-p5/tests/test-uninstall.sh:22)、[tests/test-uninstall.sh:849](/Users/eason/playground/workflow-p5/tests/test-uninstall.sh:849)。

**未驗證項目與原因**

- 未執行以下指令，因其會建立、修改或刪除測試檔案，違反本次嚴格唯讀限制：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-i18n.sh`
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py`
  - `/bin/bash tests/run-all.sh`

  寫入依據見 [tests/scan-quiet.sh:14](/Users/eason/playground/workflow-p5/tests/scan-quiet.sh:14)、[tests/helpers.sh:17](/Users/eason/playground/workflow-p5/tests/helpers.sh:17)、[tests/test_cli_i18n_bdd.py:567](/Users/eason/playground/workflow-p5/tests/test_cli_i18n_bdd.py:567)。交接所列測試通過數是執行者紀錄，本次未獨立重現。

- 未執行完整 CLI 刪除反例；目前證據為實際共用函式輸出與卸載控制流程讀檔。
- 未驗證 Windows NTFS junction、實機 agy 行為及遠端分支同步狀態。

**試跑觀察**

Git 讀取命令出現 `xcrun_db` 快取寫入遭 sandbox 拒絕的訊息，但仍取得指定 SHA、diff 與狀態；未提升權限。前後 `git status --porcelain=v1` 均無變更輸出。本次未修改檔案、未執行 git 寫入。

審查結論：需修正