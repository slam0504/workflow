本輪未發現阻塞項；M7.5 的修正與新增回歸案例符合規劃。此結論限於讀檔、靜態檢查及唯讀預覽，不代表本輪已重跑完整驗收。

**1. 審查範圍**

- 基準 SHA：`379305d9e0ca0efedd9b74c63e6899a7eb03e163`
- 受審 SHA：`4e045176485b5161aa42e03dfa75dce30a26f0c6`
- 工作目錄：`/Users/eason/playground/workflow-p7`
- 依據：草案 §4.4、[plan.md:197](/Users/eason/playground/workflow-records/agy-skills-to-agents/plan.md:197)、指定交接紀錄及兩個 SHA 間的完整差異。
- `git rev-parse HEAD` 與受審 SHA 相同；祖先檢查 exit 0。審查前後 `git status --porcelain --untracked-files=all` 均無輸出。

**2. 問題清單**

[阻塞] 無。

[建議] 新增路徑等價案例直接在系統暫存目錄建立 fixture。  
[test-installer.sh:962](/Users/eason/playground/workflow-p7/tests/test-installer.sh:962) 使用 `mktemp -d /tmp/wf-p7-codex-equiv.XXXXXX`，繞過既有 `WORKFLOW_TEST_TMP` 隔離機制。建議後續整理此特殊案例的執行方式，明確區分工作目錄內 fixture 與 macOS `/tmp` 別名驗證。既有同類機制見該檔第 807 行；未發現此新增案例造成產品缺陷，不符合第二層重大三條件。

[建議] 補上可定位的交接證據。  
[handoff-p7.md:13](/Users/eason/playground/workflow-records/agy-skills-to-agents/handoff-p7.md:13) 引用相對切片路徑；本輪在階段及整合工作目錄讀取均得到 `No such file or directory`。第 25–30 行記載測試結果，但未附原始日誌位置。建議補上持久化絕對路徑，並將第 3 行「全套 BDD/TDD 驗收」限縮為已列出的檢查，避免與第 35 行尚未執行的全量回歸混淆。M7.5 範圍仍可由 `plan.md:197–212` 核對，因此不列阻塞。

**3. 完成條件核對**

| 項目 | 判定與證據 |
|---|---|
| 修改範圍 | 符合。`git diff --name-status` 僅列出規劃允許的 5 個檔案，對應 `plan.md:205–206`。 |
| B2：保護其他 agent 的舊路徑目標 | 實作符合。[installer-lib.sh:329](/Users/eason/playground/workflow-p7/lib/installer-lib.sh:329) 比對所有額外受保護目錄；[install.sh:1014](/Users/eason/playground/workflow-p7/install.sh:1014) 收集全部選取 agent，並於第 1406、1456 行傳入預覽及正式清理。 |
| 卸載不重複清理 | 實作符合。[uninstall.sh:308](/Users/eason/playground/workflow-p7/uninstall.sh:308) 收集目錄，第 352 行判定等價；第 450 行僅對 `ready` 執行額外清理。新增案例檢查兩筆移除、第三方及非規劃連結保留，見 [test-uninstall.sh:913](/Users/eason/playground/workflow-p7/tests/test-uninstall.sh:913)。 |
| 保留安全預檢 | 靜態核對符合。舊目錄不存在時仍檢查祖先 symlink，見 `uninstall.sh:353`；任何不安全結果於第 374–376 行、移除迴圈之前 exit 2。 |
| B1：雙向縮減保留 | 測試設計符合。兩個方向均呼叫實際 installer，檢查三個共用連結及 `--status`，見 [test-installer.sh:978](/Users/eason/playground/workflow-p7/tests/test-installer.sh:978)、[第 1006 行](/Users/eason/playground/workflow-p7/tests/test-installer.sh:1006)。依 `plan.md:23`，不再沿用「必須新增部分卸載旗標」的批評。 |
| HOME 最終檢查 | 已移至所有新增案例之後，見 [test-installer.sh:1025](/Users/eason/playground/workflow-p7/tests/test-installer.sh:1025)。既有斷言保留，僅調整位置與總數。 |

**4. 本輪實際驗證**

- Bash `3.2.57`；5 個變更檔案執行 `/bin/bash -n`：exit 0。
- 相同 5 檔執行 `shellcheck -S warning`：exit 0。
- 指定 SHA 範圍執行 `git diff --check`：exit 0。
- 正式腳本禁用模式檢查 `rm -r|rm -rf|<<<|declare -A`：無命中。
- 直接呼叫原始函式，未替換安全函式，結果如下：

```text
legacy=absent
newline_protected=skip-equivalent
positional_protected=skip-equivalent
old_cleanup_signature_rc=0
os_alias=skip-equivalent
protected_actual_home=skip-equivalent
protected_preview_exit=0
```

- 完整 installer 唯讀預覽：`WORKFLOW_SKILLS_DIR_CODEX=/Users/eason/.gemini/config/skills`，搭配 `--agents agy,codex --skills teamwork-workflow --dry-run --backup`：exit 0。輸出規劃兩處安裝，未出現 `remove legacy symlink`。這僅驗證預覽流程，未執行任何備份或安裝。
- 本機遠端追蹤 ref 指向受審 SHA；未連線確認遠端即時狀態。
- RAG 查詢回傳 `NO_HITS`；本機記憶 MCP 因無法取得互動核准而未完成查詢，未據此推斷不存在其他限制。

**5. 未驗證項目與原因**

- 未執行 installer、uninstall、config-lib、i18n 測試套件及 `tests/run-all.sh`：會建立、修改或刪除 fixture。寫入位置可見 [helpers.sh:17](/Users/eason/playground/workflow-p7/tests/helpers.sh:17)、[scan-quiet.sh:14](/Users/eason/playground/workflow-p7/tests/scan-quiet.sh:14)。
- 未執行 Python i18n unittest：包含建立目錄及 symlink 的案例，見 [test_cli_i18n_bdd.py:540](/Users/eason/playground/workflow-p7/tests/test_cli_i18n_bdd.py:540)。
- 交接記載的 `339/339`、`235/235`、`144/144`、`167/167`、Python `16/16` 及歷史失敗重現，均屬執行者回報；本輪未獨立重現。
- 未驗證實際刪除、Windows junction、真實 agy／codex 載入及合併後整合回歸。

**6. 試跑觀察**

初次預覽因現有連結指向整合 checkout，而非受審 worktree，回報 `conflict-foreign-link` 並 exit 1；直接核對連結後，確認其對整合 checkout 的狀態為 `ok`。加入 `--backup --dry-run` 後預覽 exit 0，故初次結果屬預期衝突拒絕，並非驗收失敗。

系統 `/usr/bin/git` 曾嘗試建立 `xcrun_db` 快取並遭沙盒拒絕；後續改用 `/Library/Developer/CommandLineTools/usr/bin/git` 完成唯讀檢查，未提權、未執行 git 寫入。

審查結論：通過