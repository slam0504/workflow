# Milestones: agy-skills-to-agents
Plan-Audit-Status: reviewed

## 規劃總覽

**結果：** 本規劃書共 7 個里程碑（M1–M7），分 3 條平行工作軌，把 agy 預設 skills 路徑從 `~/.gemini/config/skills` 改為 `~/.agents/skills`。規劃只輸出在這則回覆，因為本 session 的 Write 與 ExitPlanMode 工具被停用，計畫檔沒有寫入。

### Context
- agy 與 codex 改用同一個 skills 目錄後，同一個 `target_path` 會被兩個 agent 各處理一次。若不去重，install 與 uninstall 都會重複寫入、重複刪除。
- 舊路徑 `~/.gemini/config/skills/<skill>` 上已安裝的 symlink 需要安全清理，這屬於批次刪除，獨立成里程碑。
- `agent_agy_mcp_config_relpath`（`.gemini/config/mcp_config.json`）**不改**。

### 已確認事實（讀過 code）
1. `agents.d/agy.sh` 只有 L8-10 回傳 `.gemini/config/skills`。
2. `install.sh` 的 `plan_targets` 在 L1003-1030 建立，沒有依 `target_path` 去重。衝突預檢在 L1294-1305，dry-run 在 L1342-1373，實際寫入在 L1392-1396。
3. `uninstall.sh` 的 plan 在 L292-340，用 `_path_has_symlink_component` 與 `wf_path_within_dir`。逐項處理在 L347-388，用 `rm -f`，失敗時退回 `rmdir`。預設是預覽，要加 `--yes` 才會實際刪除。它沒有 `--agent(s)` 旗標。
4. `lib/installer-lib.sh` 有 `WF_ALL_SKILLS`（L5）、`wf_symlink_state`（L381-412）、`wf_install_skill_link`（L452-512）。
5. 舊路徑字串出現在 README.md L105、`tests/test-config-lib.sh`、`test-installer.sh`、`test-uninstall.sh`、`test-ac-installer.sh`（L522）、`test-rag-installer.sh`（L409）。

### Planner 裁決
| # | 裁決 | 需使用者確認 |
|---|---|---|
| 1 | uninstall **不新增** `--agent` 旗標。AC-3 的「僅移除其中一個 agent」透過 `install.sh` 重設縮減 agents（保留共用 `~/.agents/skills` symlink），`uninstall.sh` 依設定檔單一／多 agent 去重處理。新增旗標約多 0.2–0.4 pt。 | **已由使用者確認同意** |
| 2 | 舊路徑清理函式放 `lib/installer-lib.sh`，M3 建立，M5 重用。 | 否 |
| 3 | install 先寫新 symlink，成功後才清舊路徑。 | 否 |
| 4 | 去重以 `target_path` 字串為準，保留第一筆。 | 否 |

### 待驗證假設
- `tests/run-all.sh` 使用固定清單，新增測試檔需手動登錄。
- ac / rag 測試受 agy 與 codex 共用目錄影響。
- `wf_test_summary` 的斷言總數會隨新增案例位移，基準為：config-lib 144、installer 208、uninstall 123、ac-installer 105、rag-installer 290、i18n 167。

### 驗證策略
- 每個里程碑跑對應測試，指令一律走 `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-<name>.sh`。
- M7 跑 `/bin/bash tests/run-all.sh` 與 i18n unittest，並 grep 殘留的舊路徑。
- 無法在本機驗證：ShellCheck（SKIP）、真實 agy / codex 行為。

### 分支流程（git-branch-workflow）
- 整合分支 `feat/agy-skills-to-agents`，各階段各自開 worktree，由主 session 負責所有 git 寫入。
- 每階段完成後由 Codex 以 `codex exec -s read-only` 做獨立唯讀審查。

---

## 介面契約與共用規範

1. **Shell 規則：** 相容 Bash 3.2。禁用 `rm -r` / `rm -rf`、`<<` / `<<<`、`declare -A`。需通過 ShellCheck。
2. **路徑解析：** 沿用 `wf_agent_skills_dir <id>`，先找 `WORKFLOW_SKILLS_DIR_<UPPER_ID>`，再用 `${home_override:-${WORKFLOW_HOME:-$HOME}}/<subdir>`。agy 的 subdir 改為 `.agents/skills`。
3. **去重契約：**
   - install 與 uninstall 在建立 plan 後，依 `target_path` 去重，保留第一筆。
   - `--status` 輸出**不去重**，仍同時輸出 `agy/<skill>` 與 `codex/<skill>`。
4. **舊路徑清理契約：**
   - 只在選到的 agent 含 agy 時觸發。範圍為全部 `WF_ALL_SKILLS`。
   - 舊路徑為 `<home>/.gemini/config/skills/<skill>`。只移除 `wf_symlink_state` 為 `ok` 的 symlink，使用 `rm -f`。
   - 第三方項目（`conflict-file`、`conflict-foreign-link`）保留，不觸發衝突、不觸發 `--backup`。
   - 若 `WORKFLOW_SKILLS_DIR_AGY` 解析後等於舊路徑，就跳過清理。要處理結尾斜線與 `/tmp` / `/private/tmp` 差異。
   - dry-run 與預檢失敗時不刪除任何東西。
   - 不碰 `mcp_config.json`，也不刪舊目錄本身。
5. **i18n：** 新 key 同步加到 `locales/en.sh` 與 `locales/zh-TW.sh`。保留機器 token：`[DRY-RUN]`、`DRY-RUN`、`with --yes`、`ok`、`missing`、`unchanged`。
6. **README 中立性閘門：** 只有 L98-127（`neutrality-allow` 區段）可以出現 agent 名稱。
7. **測試斷言總數：** 每次新增或移除案例後，同步更新 `wf_test_summary <EXPECTED>`。
8. **檔案所有權交接：** `locales/*.sh` 與 `tests/test_cli_i18n_bdd.py` 由 M3 取得，M5 在 M3 合併後接手。`tests/test-installer.sh` 由 M2 → M3 依序擁有。`tests/test-uninstall.sh` 由 M4 → M5 依序擁有。

---

## 里程碑清單

### M1: 切換 agy 預設路徑與設定測試
- **目標**： agy 預設 skills 路徑改為 `.agents/skills`，設定測試同步更新。
- **前置依賴**： 無。
- **子任務**：
  1. `agents.d/agy.sh` L8-10 的 printf 改為 `.agents/skills`。
  2. `tests/test-config-lib.sh` 把 L274 與 L283/286/287/290 的路徑與 override 預期值改為 `.agents/skills`。
  3. 確認 `agent_agy_mcp_config_relpath` 未變動。
- **允許修改檔案**： `agents.d/agy.sh`、`tests/test-config-lib.sh`
- **禁止修改檔案**： `install.sh`、`uninstall.sh`、`lib/*`、`locales/*`、`README.md`
- **建議 Builder Tier**： fast
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh`
  - `grep -c '\.agents/skills' agents.d/agy.sh`（預期 1）
  - `grep -c 'gemini/config/mcp_config.json' agents.d/agy.sh`（預期 1）
- **對應驗收標準**： AC-1（其他測試在 M2 / M4 / M6 完成前可能紅燈）

### M2: install 去重與路徑同步
- **目標**： install 對同一 `target_path` 只處理一次，測試路徑同步。
- **前置依賴**： M1。
- **子任務**：
  1. `install.sh` 在 plan_targets 建立後（L1003-1030 之後）依 `target_path` 去重。
  2. 確保衝突預檢、dry-run、實際寫入三處都使用去重後的清單。
  3. `tests/test-installer.sh` 把 L21、L236、L556、L559 與 override（L536/539/544/552）改為新路徑。
  4. 新增案例：agy + codex 同時選取時，只寫一次、無重複衝突訊息、`--status` 仍輸出兩筆。
  5. 更新 `wf_test_summary` 總數。
- **允許修改檔案**： `install.sh`、`tests/test-installer.sh`
- **禁止修改檔案**： `agents.d/*`、`uninstall.sh`、`lib/*`、`locales/*`、`README.md`
- **建議 Builder Tier**： default
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh`
- **對應驗收標準**： AC-2、AC-3

### M3: install 舊路徑清理（高風險）
- **目標**： install 成功寫入新 symlink 後，安全清理舊路徑上由本工具建立的 symlink。
- **前置依賴**： M2。
- **子任務**：
  1. 在 `lib/installer-lib.sh` 新增清理函式，遵守「介面契約」第 4 點。
  2. `install.sh` 在實際寫入全部成功後呼叫它。dry-run 只印出預覽，不刪除。
  3. 在 `locales/en.sh` 與 `locales/zh-TW.sh` 新增訊息 key，並保留機器 token。
  4. `tests/test-installer.sh` 新增案例 (a)–(g)：
     - (a) 舊 symlink 被移除。
     - (b) 第三方檔案或 symlink 保留，且不報衝突。
     - (c) dry-run 不刪除。
     - (d) override 等於舊路徑時跳過。
     - (e) 範圍涵蓋 `WF_ALL_SKILLS` 全部項目。
     - (f) 預檢失敗時不刪除。
     - (g) agent 不含 agy 時不觸發。
  5. `tests/test_cli_i18n_bdd.py` 補上新 key 的雙語檢查。
  6. 更新 `wf_test_summary` 總數。
- **允許修改檔案**： `install.sh`、`lib/installer-lib.sh`、`locales/en.sh`、`locales/zh-TW.sh`、`tests/test-installer.sh`、`tests/test_cli_i18n_bdd.py`
- **禁止修改檔案**： `agents.d/*`、`uninstall.sh`、`lib/workflow-common.sh`、`README.md`
- **建議 Builder Tier**： high
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py`
  - `grep -nE 'rm -r|rm -rf|<<<|declare -A' lib/installer-lib.sh install.sh`（預期無輸出）
- **對應驗收標準**： AC-2、AC-5

### M4: uninstall 去重與路徑同步
- **目標**： uninstall 依 `target_path` 去重，且設定檔只列單一 agent 時只移除該 agent 的項目。
- **前置依賴**： M1。可與 M2、M6 平行。
- **子任務**：
  1. `uninstall.sh` 在 plan 建立（L292-340）後依 `target_path` 去重。
  2. `tests/test-uninstall.sh` 把 L22、L121、L147-149、L527、L530、L541 改為新路徑。
  3. 新增案例：agy + codex 共用目錄時只刪一次；單一 agent 設定時範圍正確。
  4. 更新 `wf_test_summary` 總數。
- **允許修改檔案**： `uninstall.sh`、`tests/test-uninstall.sh`
- **禁止修改檔案**： `agents.d/*`、`install.sh`、`lib/*`、`locales/*`、`README.md`
- **建議 Builder Tier**： default
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`
- **對應驗收標準**： AC-3、AC-4

### M5: uninstall 舊路徑清理（高風險）
- **目標**： uninstall 在移除新路徑項目時，同步清理舊路徑上由本工具建立的 symlink。
- **前置依賴**： M3（函式與 locales 已合併）、M4。
- **子任務**：
  1. `uninstall.sh` 重用 M3 的清理函式。預覽模式只列出，不刪除。
  2. 保留既有安全檢查：`_path_has_symlink_component`、`wf_path_within_dir`，不安全路徑一律中止。
  3. 視需要在 `locales/*` 補 key，並更新 `tests/test_cli_i18n_bdd.py`。
  4. `tests/test-uninstall.sh` 新增案例：舊 symlink 被移除、第三方保留、預覽不刪除、override 等於舊路徑時跳過、symlink 元件不安全時中止。
  5. 更新 `wf_test_summary` 總數。
- **允許修改檔案**： `uninstall.sh`、`locales/en.sh`、`locales/zh-TW.sh`、`tests/test-uninstall.sh`、`tests/test_cli_i18n_bdd.py`
- **禁止修改檔案**： `agents.d/*`、`install.sh`、`lib/installer-lib.sh`、`README.md`
- **建議 Builder Tier**： high
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py`
  - `grep -nE 'rm -r|rm -rf|<<<|declare -A' uninstall.sh`（預期無輸出）
- **對應驗收標準**： AC-3、AC-4、AC-5

### M6: README 與周邊測試路徑
- **目標**： 文件與其餘測試的舊路徑全部換成新路徑。
- **前置依賴**： M1。可與 M2、M4 平行。
- **子任務**：
  1. `README.md` L105 改為 `~/.agents/skills`，並確認仍在 L98-127 的中立性允許區段內。
  2. `tests/test-ac-installer.sh` L522 與 `tests/test-rag-installer.sh` L409 改為新路徑。
  3. 必要時更新兩個檔案的 `wf_test_summary` 總數。
- **允許修改檔案**： `README.md`、`tests/test-ac-installer.sh`、`tests/test-rag-installer.sh`
- **禁止修改檔案**： `agents.d/*`、`install.sh`、`uninstall.sh`、`lib/*`、`locales/*`
- **建議 Builder Tier**： fast
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-ac-installer.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-rag-installer.sh`
  - `grep -n 'gemini/config/skills' README.md`（預期無輸出）
- **對應驗收標準**： AC-5

### M7: 整合驗證（僅驗證，不改檔）
- **目標**： 在整合分支上確認全部驗收標準通過。
- **前置依賴**： M1–M6 全部合併。
- **子任務**：
  1. 確認工作樹乾淨、沒有非預期檔案變動。
  2. 跑五個 AC 指令與 i18n unittest。
  3. 全專案 grep 殘留舊路徑，允許的出現處僅限 `mcp_config.json` 與舊路徑清理的程式與測試。
  4. 若失敗，列出失敗項目與檔案行號，交給新的 subagent 修正，不在此里程碑修改。
- **允許修改檔案**： 無
- **禁止修改檔案**： 全部
- **建議 Builder Tier**： default
- **自動化驗收指令**：
  - `git status --porcelain`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`
  - `/bin/bash tests/run-all.sh`
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tests/test_cli_i18n_bdd.py`
  - `grep -rn 'gemini/config/skills' --include='*.sh' --include='*.md' --include='*.py' .`
- **對應驗收標準**： AC-1、AC-2、AC-3、AC-4、AC-5

### M7.5: 修正 Final Audit r1 阻塞項（跨 agent 舊路徑保護與共用縮減回歸）
- **目標**： 修正 Final Audit r1 阻塞項 B2（舊路徑清理保護全部已選取 agent 目標目錄）、補足 B1 雙向 `agy,codex` 縮減保留測試並將 `tests/test-installer.sh` 的真實 HOME 比對移至檔尾。
- **前置依賴**： M7（Final Audit r1 完成）。
- **子任務**：
  1. 擴充 `lib/installer-lib.sh` 的 `wf_legacy_agy_cleanup_status` 與 `wf_cleanup_legacy_agy_skills`，支援比對全部作用中 agent 的目標目錄（不限 `agy` 自身），任一與舊路徑等價時即 `skip-equivalent` 跳過清理。
  2. 更新 `install.sh` 與 `uninstall.sh` 傳入全部作用中 agent 的 skills 目錄清單。
  3. `tests/test-installer.sh` 新增回歸案例：`WORKFLOW_SKILLS_DIR_CODEX=<legacy>` 搭配 `--agents agy,codex`（dry-run 與實際安裝皆保留 Codex 連結）、雙向 `agy,codex` → `codex` 與 `agy,codex` → `agy` 重設保留共用 `~/.agents/skills` 連結，並將 `REAL_HOME_AFTER` 檢查移至檔尾。
  4. `tests/test-uninstall.sh` 新增 `WORKFLOW_SKILLS_DIR_CODEX=<legacy>` 搭配 `agy,codex` 卸載不重複處理／保留第三方案例，更新兩檔 `wf_test_summary`。
- **允許修改檔案**： `lib/installer-lib.sh`、`install.sh`、`uninstall.sh`、`tests/test-installer.sh`、`tests/test-uninstall.sh`
- **禁止修改檔案**： `agents.d/*`、`locales/*`、`README.md`、`lib/workflow-common.sh`
- **建議 Builder Tier**： high
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`
  - `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning lib/installer-lib.sh install.sh uninstall.sh tests/test-installer.sh tests/test-uninstall.sh`
- **對應驗收標準**： AC-2、AC-3、AC-4、AC-5

---

## 平行工作軌與風險控管

### 依賴順序
`M1 → {M2, M4, M6} → M3（待 M2）→ M5（待 M3 與 M4）→ M7`

### 工作軌
| 軌 | 里程碑 | 專屬檔案 |
|---|---|---|
| A（install） | M2 → M3 | `install.sh`、`lib/installer-lib.sh`、`tests/test-installer.sh`、locales、i18n 測試（M3 取得） |
| B（uninstall） | M4 → M5 | `uninstall.sh`、`tests/test-uninstall.sh`、locales 與 i18n 測試（M5 在 M3 合併後接手） |
| C（文件與周邊測試） | M6 | `README.md`、`test-ac-installer.sh`、`test-rag-installer.sh` |

M2、M4、M6 的檔案互不重疊，可同時開三個 worktree。M3 與 M5 都要碰 locales，因此 M5 必須等 M3 合併。

### 風險與對策
| # | 風險 | 對策 |
|---|---|---|
| 1 | 舊路徑清理誤刪使用者自己的檔案 | 只刪 `wf_symlink_state` 為 `ok` 的 symlink；第三方一律保留；獨立成 M3、M5 並用 high tier |
| 2 | `WORKFLOW_SKILLS_DIR_AGY` 指到舊路徑，清理反而刪掉新安裝的項目 | 清理前做路徑正規化比對（結尾斜線、`/tmp` 與 `/private/tmp`），相等則跳過；案例 (d) 驗證 |
| 3 | 去重後 `--status` 少一筆 | 契約明定 `--status` 不去重；M2 新增案例檢查 |
| 4 | 斷言總數不符導致測試誤判 | 每個里程碑完成後重算 `wf_test_summary` |
| 5 | locales 兩份不同步，或機器 token 被翻譯 | i18n unittest 當閘門；M3 子任務明列保留 token |
| 6 | README 提到 agent 名稱違反中立性閘門 | M6 只改 L105，並確認仍在 L98-127 內 |
| 7 | M1 之後其他測試短暫紅燈被誤判為回歸 | M1 驗收只看 config-lib；其餘在 M2 / M4 / M6 恢復，M7 做全面確認 |

### 無法在本機驗證的項目
- ShellCheck（環境顯示 SKIP）。
- 真實 agy 與 codex 實際讀取 `~/.agents/skills` 的行為。

---

**下一步：** 請確認裁決 1，也就是 uninstall 不新增 `--agent` 旗標。確認後即可建立整合分支 `feat/agy-skills-to-agents`，並從 M1 開始建立階段 worktree。
