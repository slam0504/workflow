本輪通過：前輪阻塞已由讀檔及唯讀預檢實測確認排除，未發現新增阻塞。完整測試因嚴格唯讀限制未重跑。

**審查範圍**

- 目標：`agy-skills-to-agents-p5` 第 2 輪，一般複審，非確認輪 3C。
- 基準 SHA：`5d372d06a4e2f5fbf0cfb74ea807907838e92073`
- 受審 SHA：`1ca87c45b10919e2e8b2db2bf5ff27cad0746f2e`
- 實測 `git rev-parse HEAD` 等於受審 SHA；`git merge-base <基準> <受審>` 等於基準 SHA。
- 完整 diff 僅修改 `uninstall.sh`、`tests/test-uninstall.sh`、`tests/test_cli_i18n_bdd.py`，符合 [plan.md:150](/Users/eason/playground/workflow-records/agy-skills-to-agents/plan.md:150) 的範圍。

**問題清單與完成條件核對**

- **[阻塞] 無未解決項目。** 前輪「末端不存在時略過祖先 symlink 檢查」已修正：[uninstall.sh:349](/Users/eason/playground/workflow-p5/uninstall.sh:349) 先檢查路徑元件，再接受共用函式的 `absent`；不安全時於任何移除迴圈之前 exit 2，見 [uninstall.sh:374](/Users/eason/playground/workflow-p5/uninstall.sh:374)。下列唯讀實測亦確認相同反例由 r1 的 exit 0 改為 r2 的 exit 2。
- **[建議] 無新增項目。** 前輪額外暫存目錄清理建議已處理：[tests/test-uninstall.sh:63](/Users/eason/playground/workflow-p5/tests/test-uninstall.sh:63) 的 EXIT trap 同時清理額外目錄與既有測試目錄；額外路徑於第 754 行登錄。
- **清理範圍符合契約。** 僅在選取 agy 時預檢；清理呼叫傳入預覽旗標、`strict_unsafe=1` 與全部 `WF_ALL_SKILLS`，見 [uninstall.sh:344](/Users/eason/playground/workflow-p5/uninstall.sh:344)、[uninstall.sh:450](/Users/eason/playground/workflow-p5/uninstall.sh:450)。共用函式只移除狀態為 `ok` 的連結，並分開預覽與實際刪除，見 [lib/installer-lib.sh:402](/Users/eason/playground/workflow-p5/lib/installer-lib.sh:402)。
- **回歸測試驗證實際行為。** 新增案例呼叫真實 CLI，檢查 exit 2、安全連結與設定檔保留，見 [tests/test-uninstall.sh:858](/Users/eason/playground/workflow-p5/tests/test-uninstall.sh:858)、[tests/test-uninstall.sh:875](/Users/eason/playground/workflow-p5/tests/test-uninstall.sh:875)。雙語案例亦呼叫真實 CLI，見 [tests/test_cli_i18n_bdd.py:566](/Users/eason/playground/workflow-p5/tests/test_cli_i18n_bdd.py:566)。完整 diff 未刪除既有行為斷言；真實 HOME 檢查移至測試結尾，第 903 行，總數更新為 223。
- **交接版本一致。** [handoff-p5.md:11](/Users/eason/playground/workflow-records/agy-skills-to-agents/handoff-p5.md:11) 的待複審 SHA 與本輪相符；其驗證數字仍屬執行者紀錄，本輪未獨立重現。

**本輪驗證結果**

| 實際執行項目 | 結果 |
|---|---|
| 分別執行 `/bin/bash -n uninstall.sh`、`/bin/bash -n tests/test-uninstall.sh` | 均 exit 0；Bash 3.2.57 |
| `/opt/homebrew/bin/shellcheck -S warning uninstall.sh tests/test-uninstall.sh locales/en.sh locales/zh-TW.sh` | exit 0；ShellCheck 0.12.0 |
| Python `ast.parse` 解析雙語測試檔 | `Python AST: OK`；辨識 16 個測試方法 |
| 掃描 `uninstall.sh` 的禁用語法 | `forbidden syntax: no matches` |
| `git diff --check <基準> <受審>` | exit 0 |
| 受審檔案與工作目錄版本比對 | `git diff --exit-code <受審> -- <三個變更檔>` exit 0 |
| 審查前後工作目錄狀態 | `git status --porcelain=v1` 均無變更輸出 |

另外，使用現有 symlink 作為 home、指定安全的新路徑，從實際原始碼擷取預檢區塊執行；未執行刪除迴圈、未替換安全檢查函式。輸出如下：

```text
r1 original counterexample: rc=0 status=absent unsafe=0
r2 same counterexample: rc=2
Error: refusing unsafe or symlinked legacy agy skills directory: ...
Error: aborted before removing any files due to unsafe directory or path checks
r2 safe absent legacy: rc=0 status=absent unsafe=0
r2 OS /tmp ancestor absent legacy: rc=0 status=absent unsafe=0
r2 equivalent paths: rc=0 status=skip-equivalent unsafe=0
r2 agents exclude agy: rc=0 status=skip-not-agy unsafe=0
read-only preflight probes: 6/6 expectations met; no CLI removal loop executed
```

**未驗證項目與原因**

以下指令會建立、修改或刪除測試檔案，故依嚴格唯讀要求未執行：

- `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`
- `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
- `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-i18n.sh`
- `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py`
- `/bin/bash tests/run-all.sh`

寫入依據見 [tests/scan-quiet.sh:14](/Users/eason/playground/workflow-p5/tests/scan-quiet.sh:14)、[tests/helpers.sh:17](/Users/eason/playground/workflow-p5/tests/helpers.sh:17)、[tests/test_cli_i18n_bdd.py:567](/Users/eason/playground/workflow-p5/tests/test_cli_i18n_bdd.py:567)。

因此，交接所列 223／295／167／16 項通過數、歷史失敗結果、完整刪除後保留狀態及 EXIT 清理效果，本輪未獨立重現。Windows NTFS junction、實機 agy 行為與遠端同步狀態亦未驗證。

**試跑觀察**

Git 讀取命令出現 `xcrun_db` 快取寫入遭 sandbox 拒絕訊息，但仍成功取得 SHA、diff 與狀態；未提升權限。本輪未修改檔案，未執行 git 寫入操作。

審查結論：通過