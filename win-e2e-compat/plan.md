## 規劃總覽

**目標**：在 GCP 專案 `wf-win-test-20261212` 的 Windows Server 2022 Spot VM `wf-win-2022`（asia-east1-b、e2-standard-2、僅 IAP）上，驗證 workflow repo 於 Git Bash/MSYS2 的行為；修補缺口後同機重測全綠，最後刪除 VM 與專案。macOS/Linux `/bin/bash tests/run-all.sh` 修補前後都必須 100% 綠。

**已確認事實（來自 context-map.md；以下缺陷為靜態閱讀結果，尚未在本次規劃中實測）**

| 編號 | 缺陷 | 主要位置 |
|---|---|---|
| BUG-1 | `roles.conf` 為 CRLF 時未去除 `\r`；`C:/` 路徑被拒；`ac_*` 值未正規化 | `lib/wf-dispatch.sh` :622-641、:285-321 |
| BUG-2 | install/uninstall/rag_mcp_config 未走 `wf_norm_path`，`C:/` 變成 `/C:/`（exit 3）；MCP `command` 寫死 `python3` | `install.sh`、`uninstall.sh`、`lib/rag_mcp_config.py` :864/870/1111、`lib/rag-mcp-config.sh` |
| BUG-3 | `abspath()` 只認 `/*`；`[ ! -f ]` 檢查早於 `wf_norm_path` | `slice-milestone.sh`、`pre-audit.sh`、`invoke-auditor.sh` |
| BUG-4 | Windows 上 `wf_resolve_cli_bin` 需逐 PATH 目錄找 `$dir/$bin` 再找 `$dir/${bin}.cmd` | `lib/workflow-common.sh` :110-129 |
| TEST-1 | 6 個 `tests/test_*_bdd.py` 寫死 `/bin/bash` | `tests/` |
| TEST-2 | 16 個 shell suite 因寫死 `python3`、直接 `ln -s`、`ln -sf` 到 `CLEAN_BIN` 而失敗 | `tests/` |

**Windows 基線（2026-12-12，`wf-win-2022`）**：Git 2.56.1、Node v26.15.0、Python 3.12.10、claude 2.1.346、codex 0.177.3；install、uninstall、非 admin Junction、使用 POSIX 路徑的 teamwork 腳本、bdd tools 267/267 已通過。

**里程碑順序**：M1 → M2 → (M3、M4、M5、M6、M7 平行) → M8 → M9 → M10
**合併順序**：M3 → M6 → M4 → M5 → M7

**驗證策略**：所有驗收為自動化指令（`gcloud` 查詢、`bash tests/run-all.sh`、各 suite、`git status --porcelain`、`grep`、`wc -c`）。不可在本機驗證者（真實 claude/codex 登入）列為使用者關卡，不以人工目視當驗收。

---

## 介面契約與共用規範

1. **路徑**：所有外部輸入路徑先經 `wf_norm_path`（`C:\`、`C:/`、`/c/` → 統一 POSIX），再做存在性與安全驗證。順序固定：normalize → validate → test。
2. **設定檔值**：讀 `roles.conf` 等設定後一律去除尾端 `\r`。
3. **Python**：一律透過 `wf_python_bin` 取得；非 Windows 維持 `python3`，行為不變。MCP config 的 `command` 同樣取自此函式。
4. **CLI 解析**：一律 `wf_resolve_cli_bin`；Windows 逐 PATH 目錄依序找 `$dir/$bin`、`$dir/${bin}.cmd`。
5. **Prompt 傳遞**：經 stdin（`< "$PROMPT_TMP"`），檔案無 BOM；長度 >12,000 字元的多行中文需通過。
6. **暫存**：一律放 `./.scratch/win-e2e/`，不使用 `/tmp`；已確認 `.git/info/exclude` 涵蓋，否則先加入。
7. **憑證**：不得寫入 repo 或版本控制檔；claude/codex 登入由使用者操作，Agent 不得繞過。
8. **測試修改規則**：M4、M6 只**新增** case；M7 只改 setup 區段（helper：`t_python`、`t_symlink`、`t_clean_bin_link`、`shutil.which("bash")`）。不得弱化既有斷言。
9. **跨平台守則**：每個生產檔修改都要在 macOS 跑 `/bin/bash tests/run-all.sh` 確認不退步。

---

## 里程碑清單

### M1: GCP 專案、Spot VM 與工具鏈部署

- **目標**：建立專案與 VM，僅 IAP 可連，部署 Git/Node/Python/claude/codex，產生 `C:\startup-bootstrap.done`。
- **前置依賴**：無（需使用者已授權 gcloud 與計費帳戶）。
- **子任務**：
  - [ ] 建立專案 `wf-win-test-20261212` 並綁定計費帳戶、啟用 `compute`、`iap` API。
  - [ ] 刪除 `default-allow-rdp`、`default-allow-ssh`。
  - [ ] 建立防火牆規則，來源僅 `35.235.240.0/20`，開 22/3389。
  - [ ] 建立 Windows Server 2022 Spot VM `wf-win-2022`（asia-east1-b、e2-standard-2），startup script 安裝工具鏈並於完成後寫 `C:\startup-bootstrap.done`。
  - [ ] 以 `gcloud compute ssh --tunnel-through-iap` 驗證可連。
- **允許修改檔案**：`./.scratch/win-e2e/m1/**`（腳本與紀錄，不入版控）。
- **禁止修改檔案**：repo 內所有追蹤檔案。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  ```bash
  gcloud projects describe wf-win-test-20261212 --format='value(lifecycleState)' | grep -x ACTIVE
  gcloud compute instances describe wf-win-2022 --project wf-win-test-20261212 --zone asia-east1-b --format='value(scheduling.provisioningModel,status)' | grep -E 'SPOT.*RUNNING'
  ! gcloud compute firewall-rules list --project wf-win-test-20261212 --format='value(name)' | grep -E '^default-allow-(rdp|ssh)$'
  gcloud compute firewall-rules list --project wf-win-test-20261212 --format='value(sourceRanges)' | grep -v '35.235.240.0/20' | wc -l | grep -x 0
  gcloud compute ssh wf-win-2022 --project wf-win-test-20261212 --zone asia-east1-b --tunnel-through-iap --command 'if exist C:\startup-bootstrap.done (echo OK)' | grep OK
  ```
- **對應驗收標準**：AC-1

### M2: Windows 基線重測與失敗分類

- **目標**：在 VM 上 clone repo、跑完整測試，把每個失敗歸入 BUG-1~4 / TEST-1~2 或「新發現」。
- **前置依賴**：M1
- **子任務**：
  - [ ] 在 VM 以非 admin 使用者 clone repo 至固定路徑。
  - [ ] 跑 `bash tests/run-all.sh`，輸出落地為 `./.scratch/win-e2e/m2/baseline.log`。
  - [ ] 逐一把失敗 suite 對應到缺陷編號，寫入 `./.scratch/win-e2e/m2/classification.md`；新發現者另列並回報使用者決定是否納入範圍。
  - [ ] 以基線驗證 install/uninstall/非 admin Junction 現況。
- **允許修改檔案**：`./.scratch/win-e2e/m2/**`
- **禁止修改檔案**：repo 內所有追蹤檔案。
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  ```bash
  test -s ./.scratch/win-e2e/m2/baseline.log
  test -s ./.scratch/win-e2e/m2/classification.md
  grep -cE 'BUG-[1-4]|TEST-[12]|NEW-' ./.scratch/win-e2e/m2/classification.md
  /bin/bash tests/run-all.sh   # macOS 基線仍全綠
  ```
- **對應驗收標準**：AC-2、AC-3（基線）

### M3: BUG-4 修補 — `wf_resolve_cli_bin`

- **目標**：Windows 上正確解析 npm 全域 wrapper（無副檔名 sh 與 `.cmd`）。
- **前置依賴**：M2
- **子任務**：
  - [ ] 先在測試新增失敗 case（模擬 PATH 內僅有 `claude.cmd`）。
  - [ ] 修改 `wf_resolve_cli_bin`：逐 PATH 目錄依序試 `$dir/$bin`、`$dir/${bin}.cmd`；非 Windows 路徑行為不變。
  - [ ] macOS 全套迴歸。
- **允許修改檔案**：`lib/workflow-common.sh`、`tests/test_workflow_common.sh`（若檔名不同，以 `grep -l wf_resolve_cli_bin tests/*` 結果為準，僅 append case）。
- **禁止修改檔案**：`lib/wf-dispatch.sh`、`install.sh`、`uninstall.sh`、其餘 `tests/**`。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  ```bash
  /bin/bash tests/test_workflow_common.sh
  /bin/bash tests/run-all.sh
  ```
- **對應驗收標準**：AC-4、AC-5

### M4: BUG-1 修補 — wf-dispatch 的 CRLF 與路徑正規化

- **目標**：`roles.conf` 為 CRLF 或含 `C:/` 時仍可派工；`ac_*` 值同樣正規化。
- **前置依賴**：M2（與 M3 合併順序相依：M3 先合）
- **子任務**：
  - [ ] 新增失敗 case：CRLF `roles.conf`、`C:/` 路徑、`ac_*` 含 `C:/`。
  - [ ] 解析處（:622-641）去除 `\r`；`_wf_validate_safe_abs_path`（:285-321）前先 `wf_norm_path`。
  - [ ] 對 `ac_*` 值套用相同正規化。
  - [ ] macOS 全套迴歸。
- **允許修改檔案**：`lib/wf-dispatch.sh`、dispatch 相關測試檔（僅 append case）。
- **禁止修改檔案**：`lib/workflow-common.sh`、`install.sh`、`uninstall.sh`、`teamwork-workflow/**`。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  ```bash
  grep -l 'wf-dispatch' tests/*.sh | xargs -n1 /bin/bash
  /bin/bash tests/run-all.sh
  ```
- **對應驗收標準**：AC-3、AC-4、AC-5

### M5: BUG-3 修補 — teamwork 腳本的 `abspath()`

- **目標**：`slice-milestone.sh`、`pre-audit.sh`、`invoke-auditor.sh` 接受 `C:\`、`C:/`、`/c/` 形式。
- **前置依賴**：M2
- **子任務**：
  - [ ] 新增失敗 case（Windows 風格路徑輸入）。
  - [ ] `abspath()` 先 `wf_norm_path` 再判斷；`[ ! -f ]` 移到正規化之後。
  - [ ] macOS 全套迴歸。
- **允許修改檔案**：`teamwork-workflow/skill/scripts/slice-milestone.sh`、`pre-audit.sh`、`invoke-auditor.sh`、`teamwork-workflow/tests/**`（僅 append case）。
- **禁止修改檔案**：`lib/**`、`install.sh`、`uninstall.sh`。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  ```bash
  for f in teamwork-workflow/tests/*.sh; do /bin/bash "$f" || exit 1; done
  /bin/bash tests/run-all.sh
  ```
- **對應驗收標準**：AC-3、AC-5

### M6: BUG-2 修補 — installer 與 MCP config

- **目標**：`install.sh`／`uninstall.sh` 接受 `C:/`；MCP `command` 由 `wf_python_bin` 決定。
- **前置依賴**：M3（需 `wf_python_bin` 行為已定）
- **子任務**：
  - [ ] 新增失敗 case：`C:/` 目標路徑不得變成 `/C:/`；Windows 模擬下 `command` 非 `python3`。
  - [ ] `install.sh`、`uninstall.sh` 在使用路徑前呼叫 `wf_norm_path`。
  - [ ] `lib/rag_mcp_config.py`（:864、870、1111）改由參數／環境接收 python 指令；`rag-mcp-config.sh`、`ac-mcp-config.sh`、`ac_mcp_config.py` 同步傳遞。
  - [ ] 確認非 Windows 輸出仍為 `python3`（既有斷言不變）。
- **允許修改檔案**：`install.sh`、`uninstall.sh`、`lib/rag_mcp_config.py`、`lib/rag-mcp-config.sh`、`lib/ac-mcp-config.sh`、`lib/ac_mcp_config.py`、`lib/installer-lib.sh`、對應測試檔（僅 append case）。
- **禁止修改檔案**：`lib/wf-dispatch.sh`、`lib/workflow-common.sh`、`teamwork-workflow/**`。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  ```bash
  grep -l -E 'install|rag.mcp|ac.mcp' tests/*.sh | xargs -n1 /bin/bash
  /bin/bash tests/run-all.sh
  ```
- **對應驗收標準**：AC-2、AC-3、AC-5

### M7: 測試套件 Windows 適配（TEST-1／TEST-2）

- **目標**：6 個 pytest 與 16 個 shell suite 在 Windows 可執行，且不改任何生產檔。
- **前置依賴**：M3（helper 與 PATH 解析行為穩定）
- **子任務**：
  - [ ] 6 個 `tests/test_*_bdd.py` 以 `shutil.which("bash")` 取代 `/bin/bash`。
  - [ ] shell suite 加入 helper：`t_python`（取代寫死 `python3`）、`t_symlink`（Junction／copy fallback）、`t_clean_bin_link`（取代 `ln -sf` 進 `CLEAN_BIN`）。
  - [ ] 只動 setup 區段，斷言一字不改。
- **允許修改檔案**：`tests/test_*_bdd.py`（6 個）、`tests/*.sh` 的 setup 區段、共用測試 helper 檔。
- **禁止修改檔案**：所有非測試生產檔（`lib/**`、`install.sh`、`uninstall.sh`、`teamwork-workflow/skill/**`）。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  ```bash
  git diff --name-only win-e2e-compat-base-v2..HEAD | grep -vE '^(tests/|teamwork-workflow/tests/|workflow-qa/tests/)' | wc -l | grep -x 0
  /bin/bash tests/run-all.sh
  ```
- **對應驗收標準**：AC-3、AC-5

### M8: Windows 整合重測、使用者登入關卡與 AC-4 檢查

- **目標**：M3–M7 合併後，在同一台 VM 重測 install/uninstall/Junction/全套測試，並以真實 claude/codex 驗 AC-4。
- **前置依賴**：M3、M4、M5、M6、M7 全部合併至整合分支
- **子任務**：
  - [ ] VM 上 `git pull` 整合分支，跑 `bash tests/run-all.sh`，全綠。
  - [ ] 重驗 CRLF 設定檔、12,000 字元多行 `.cmd` stdin、bdd-acceptance／tools／tests。
  - [ ] **使用者關卡**：請使用者在 VM 完成 `claude`／`codex` 登入（Agent 不代為登入、不保存憑證）；確認前不得進入下列子任務。
  - [ ] 經 `lib/wf-dispatch.sh`、`invoke-planner.sh`、`invoke-auditor.sh` 送 >12,000 字元中文多行 prompt。
  - [ ] 檢查 prompt 檔無 BOM（前 3 位元組非 `EF BB BF`）。
  - [ ] 唯讀護欄：執行前後 `git status --porcelain` 皆空。
- **允許修改檔案**：`./.scratch/win-e2e/m8/**`
- **禁止修改檔案**：repo 內所有追蹤檔案。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**（於 VM 內執行，以 IAP SSH 包裝）：
  ```bash
  bash tests/run-all.sh
  test "$(head -c3 "$PROMPT_FILE" | xxd -p)" != "efbbbf"
  test "$(wc -m < "$PROMPT_FILE")" -gt 12000
  test -z "$(git status --porcelain)"
  bash install.sh --dry-run && bash uninstall.sh --dry-run
  ```
- **對應驗收標準**：AC-2、AC-3、AC-4

### M8.5: BUG-5 修補 — Windows 真實 Codex CLI 唯讀沙盒啟用（AC-4 實機發現）

- **目標**：修正 Windows Server 2022 實機 AC-4 測出之 Codex `0.177.3` 預設 `sandbox backend: disabled` 導致 `codex exec -s read-only` 無法讀取任何檔案（`Rejected("approval request failed")`）的問題。
- **前置依賴**：M8（已於實機驗證 `--config windows.sandbox="unelevated"` 可在 `--ignore-user-config` 與 `codex.cmd` 下成功讀取檔案且硬擋寫入）。
- **子任務**：
  - [ ] 在 `agents.d/codex.sh` 的 `agent_codex_readonly_argv` 僅於 Windows（`MINGW*|MSYS*|CYGWIN*` 或 `WF_TEST_FORCE_WINDOWS=1`）補上 `--config` 與 `windows.sandbox="unelevated"`；POSIX 維持原狀。
  - [ ] 在 `lib/wf-dispatch.sh` 的 `wf_validate_readonly_cmd` 僅精準白名單放行成對參數 `--config` + `windows.sandbox="unelevated"`，其餘任何 `--config`／`--config=`／`-c` 仍一律以 `exit 4` 阻斷。
  - [ ] 在 `tests/test-adapter.sh` 新增正負向回歸測試（不可弱化既有斷言），並通過 `PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh`。
- **允許修改檔案**：`agents.d/codex.sh`、`lib/wf-dispatch.sh`、`tests/test-adapter.sh`。
- **禁止修改檔案**：其餘所有檔案。
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  ```bash
  /bin/bash tests/test-adapter.sh
  PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" /bin/bash tests/run-all.sh
  ```
- **對應驗收標準**：AC-4、AC-5

### M9: 雙平台最終迴歸與 `audit-final.md`

- **目標**：macOS 與 Windows 皆全綠，審計報告結論為通過。
- **前置依賴**：M8
- **子任務**：
  - [ ] macOS：`/bin/bash tests/run-all.sh`。
  - [ ] Windows：同指令於 VM。
  - [ ] 依 teamwork-workflow 產出 `audit-final.md`，經 Codex 唯讀審查（`codex exec -s read-only`）。
  - [ ] 若有 findings，回到對應里程碑以 git-branch-workflow 修補後重跑。
- **允許修改檔案**：`audit-final.md`（teamwork 工作目錄內）、`./.scratch/win-e2e/m9/**`
- **禁止修改檔案**：生產與測試檔（有 findings 時另開修補里程碑）。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  ```bash
  /bin/bash tests/run-all.sh
  grep -x '審計結論：通過' audit-final.md
  ```
- **對應驗收標準**：AC-5

### M10: 不可逆刪除 VM 與專案（獨立里程碑）

- **目標**：零殘留計費。
- **前置依賴**：M9，且**使用者明確同意刪除**（逐項確認 VM 與專案名稱；先確認 M9 證據已取回本機）。
- **子任務**：
  - [ ] 取得使用者明確同意。
  - [ ] 先把需保留的紀錄從 VM 取回 `./.scratch/win-e2e/`。
  - [ ] 刪除 VM `wf-win-2022`。
  - [ ] 刪除專案 `wf-win-test-20261212`。
- **允許修改檔案**：無（僅 gcloud 刪除動作）。
- **禁止修改檔案**：repo 內所有檔案。
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  ```bash
  ! gcloud projects list --format='value(projectId)' | grep -x wf-win-test-20261212
  gcloud projects list --filter='lifecycleState:DELETE_REQUESTED AND projectId=wf-win-test-20261212' --format='value(projectId)'
  ```
  （專案刪除後進入 30 天待還原期，`gcloud projects list` 預設不列出即達標；此為 GCP 行為，非零延遲。）
- **對應驗收標準**：AC-6

---

## 平行工作軌與風險控管

**平行軌**

| 軌 | 里程碑 | 檔案邊界 | 備註 |
|---|---|---|---|
| A | M3 | `lib/workflow-common.sh` | 最先合併，其他軌依賴其行為 |
| B | M6 | installer、MCP config | 依賴 M3 |
| C | M4 | `lib/wf-dispatch.sh` | 與 M6 共用測試檔時只 append |
| D | M5 | `teamwork-workflow/skill/scripts/*` | 完全獨立 |
| E | M7 | 測試 setup 區段 | 最後合併，避免與 M4、M6 的 append 衝突 |

合併順序：M3 → M6 → M4 → M5 → M7。每次合併後在 macOS 跑全套。

**風險與對策**

| 風險 | 對策 |
|---|---|
| Spot VM 被搶佔，測試中斷 | 重要紀錄隨時取回本機；中斷後重建 VM 並重跑 M1 驗收，必要時改 standard 佈建（需使用者同意成本變動） |
| 修補造成 macOS/Linux 退步 | 每個里程碑驗收含 `/bin/bash tests/run-all.sh`；非 Windows 分支維持原行為 |
| 使用者登入關卡延遲 | M8 明確標為關卡；其餘子任務先行，不阻塞 M9 以外工作 |
| 憑證外洩 | 不寫入 repo；`git status --porcelain` 與 `git diff` 檢查；暫存僅放 `./.scratch/` 並確認被 exclude |
| IAP 設定錯誤導致連不上或意外對外開放 | M1 驗收含防火牆來源範圍檢查與預設規則已移除 |
| 過早刪除資源 | M10 獨立、需明確同意，且前置為 M9 通過 |
| `core.autocrlf` 與 `wc -c` 造成位元組數與預期不符 | VM 上 clone 前設 `core.autocrlf=false`；長度檢查同時比對 `wc -m`／`wc -c` |
| 為通過測試而弱化斷言 | M7 規則：只改 setup、不改斷言；以 `git diff` 審查 |
| M2 分類出本計畫外的新缺陷 | 先回報使用者決定是否納入範圍，不自行擴大 |
| 4 個外部專案（小本設計等）被誤動 | 全部里程碑的允許修改清單皆限於本 repo 與 `./.scratch/`，不含外部專案 |

**未驗證項目（待實作期確認）**

- 上述 BUG 位置與行號為靜態閱讀結果，各里程碑開頭須先以失敗測試重現。
- 測試檔實際檔名（如 `tests/test_workflow_common.sh`）需以 `grep` 確認，本計畫以 `grep -l` 指令代替寫死。
- M10 的「專案刪除後 `gcloud projects list` 不含」依賴 GCP 預設不列 `DELETE_REQUESTED` 專案，需於執行時實測。

## 整合者裁示紀錄
- 2026-12-12（win-e2e-compat-p1 / M4）：核准依 `WINP0_S03_1`（`docs/acceptance/windows-p0-compat.md:69`）對齊 `tests/test-ac-dispatch.sh:463-469`（`T6.11`），將其由拒絕單一行尾 `\r\n` 改為驗證拒絕內嵌 `\r`（`exit 4`），並於尾端新增合法 `CRLF` `roles.conf`（含 `ac_*`）通過、`CRLF` 夾帶 `$`／反引號仍 `exit 4`、`ac_root=C:/...` 通過之回歸測試。

## 階段與里程碑對照（git-branch-workflow 整合者編排）
- `win-e2e-compat-p1`（`feat/win-e2e-compat-p1-core`）：合併實作 M3 + M4 + M5（允許修改：`lib/workflow-common.sh`、`lib/wf-dispatch.sh`、`teamwork-workflow/skill/scripts/{slice-milestone,pre-audit,invoke-auditor}.sh`、`tests/test-config-lib.sh`、`tests/test-ac-dispatch.sh`、`teamwork-workflow/tests/selftest.sh`）。
- `win-e2e-compat-p2`（`feat/win-e2e-compat-p2-installer-mcp`）：實作 M6（允許修改：`install.sh`、`uninstall.sh`、`lib/installer-lib.sh`、`lib/rag_mcp_config.py`、`lib/rag-mcp-config.sh`、`lib/ac-mcp-config.sh`、`lib/ac_mcp_config.py`、`tests/test-rag-mcp-config.sh`、`tests/test-rag-installer.sh`、`tests/test-ac-installer.sh`、`tests/test-installer.sh`、`tests/test-uninstall.sh`）。
- `win-e2e-compat-p3`（`feat/win-e2e-compat-p3-test-portability`）：實作 M7（僅修改測試 setup 區段與共用測試 helper，不得修改任何生產檔，亦不得弱化既有斷言）。
- 2026-12-12（win-e2e-compat-p3 / M7）：
  1. 核准 `tests/test_cli_i18n_bdd.py:384-388` 於 Windows 同時接受 `os.path.isjunction()`（對應 `WINP0_S01_1` / `lib/installer-lib.sh` 於 Windows 建立 NTFS Directory Junction，且 Python 3.12 `Path.is_symlink()` 對 Junction 回傳 `False`；macOS/Linux 不具 `os.path.isjunction` 維持嚴格 `is_symlink()`）。
  2. 明確同步 M7 允許修改範圍為 `^(tests/|teamwork-workflow/tests/|workflow-qa/tests/)`，零生產檔異動。
- `win-e2e-compat-p4`（`feat/win-e2e-compat-p4-codex-win-sandbox`）：實作 M8.5（允許修改：`agents.d/codex.sh`、`lib/wf-dispatch.sh`、`tests/test-adapter.sh`），解決 Windows 實機 AC-4 發現之 Codex 預設 `sandbox backend: disabled` 問題。
- 2026-12-13（win-e2e-compat-p4 / M8.5 r1 審查修正）：
  1. 核准 `agents.d/codex.sh` 於判定 Windows 時同時檢查 Bash 內建 `$OSTYPE`（`msys*|cygwin*`）與 `uname -s`（避免受限 `PATH` 缺少 `uname` 導致漏判），並將 `uname` 納入 `tests/test-adapter.sh` 之 `CLEAN_BIN`。
  2. 核准在 `tests/test-adapter.sh:145-149` 與 `tests/test-reviewer-adapter.sh:150-156` 的 `assert_no_continuation_flags`（P4 允許清單同步納入 `tests/test-reviewer-adapter.sh`），僅精準略過成對白名單參數 `ARG=--config` 緊接 `ARG=windows.sandbox="unelevated"`（其餘任何 `--config`／`-c` 仍必觸發失敗），確保 Windows 實機跑既有 `T1a.10`/`T1f.4`/`T1.16`/`T2.8` 不因合法白名單誤報。
- 2026-12-13（使用者結案範圍核定 — 對應 `audit-final.md` B1／B4）：
  1. 使用者明確核定：全部 5 項 Production 缺陷（BUG-1～BUG-5）與 AC-1／AC-2／AC-4（7/7 真實 `claude`/`codex` CLI ＋ `cmd.exe` 讀檔成功／寫檔 `Access is denied` 沙盒實證）皆已於真實 Windows Server 2022 嚴格實證通過（macOS 6/6 全綠含 52/52 ShellCheck），不再追加 P5 追修 Windows 測試框剩餘邊角（`test_tw_ctx_opt_s3_bdd.py` 未安裝 `shellcheck`、Python BDD `PATH`/`cp1252`、POSIX 檔案 symlink/`chmod 555` 與 8 支大型套件 240s 逾時），將其列為已知 Windows 測試框限制留痕。
  2. 使用者明確核准：先刪除 GCP VM `wf-win-2022` 與專案 `wf-win-test-20261212`（完成 AC-6 / M10）、通過 Final Success Audit 後，依 `git-branch-workflow` 4.7／4.8 將 `feat/win-e2e-compat` 合併回 `main` 並清理階段分支與 worktree。
