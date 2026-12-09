# Request: agent-agnostic-installer

## 目標
- 解除 `workflow` repo 對特定 AI Agent（如 Antigravity／Claude Code／Codex）與特定模型名稱（如 opus／sonnet／pro／flash）的硬綁定，讓三個工作流（`teamwork-workflow`、`git-branch-workflow`、`bdd-acceptance`）皆以**中立角色**與**相對模型等級**（`high`／`default`／`fast`／`lite`）定義。
- 提供互動式安裝導引（例如根目錄 `install.sh`）：
  1. 先詢問使用者環境中有使用的 AI Agent（第一版內建 `Antigravity (AGY)`、`Claude Code`、`Codex`，支援 1／2／3 個任意組合，架構上易於後續擴充其他 Agent）。
  2. 再依使用者所選的 AI Agent，引導分配各角色由哪個 Agent 負責（例如：主控／整合／實作宿主 `host`、規劃師 `planner`、獨立審查／審計者 `auditor`；3 個 Agent 時預設推薦三方分工，2 個或 1 個 Agent 時提供合理分工與同 Agent 獨立隔離審查策略），並決定要安裝哪些工作流 skill。
  3. 根據問答結果寫出本機角色與 Agent 設定檔（支援環境變數覆寫路徑以利隔離測試），並將所選工作流 skill 安裝（symlink，具冪等與防誤覆蓋保護）到對應 AI Agent 的 skills 目錄。
- 將工作流腳本與規範文件改為透過本機設定檔／Agent 轉接層（adapter）運作：
  - `teamwork-workflow`：提供 Agent 無關的規劃師／審計者調度入口（依設定檔派發至使用者指定的 Agent CLI 或同 Agent 獨立唯讀 session），並保留既有名稱腳本的相容性或清楚遷移路徑；更新 `SKILL.md`、`teamwork-spec.md`、`references/*` 解除固定寫死 Claude／Codex。
  - `git-branch-workflow`：解除 `SKILL.md`（及必要規範同步處）將整合者／subagent 綁死 Claude、審查者綁死 Codex 的假設，改以設定檔／角色轉接層驅動送審與分工。
  - `bdd-acceptance`：解除 `SKILL.md` 僅列特定 Agent 呼叫語法與固定「4.4 Codex 審查」的綁定描述，改為中立審查者角色並納入統一安裝導引。
- 同步更新 `README.md` 與 CI（`.github/workflows/ci.yml`），使安裝導引與新轉接層納入自動化測試、Bash 3.2 相容檢核、`shellcheck` 與既有 `doc-size-gate` 門禁。

## 非目標（Out of Scope）
- 本階段不內建 Cursor、OpenCode、GitHub Copilot 等其他 IDE Agent 的完整 CLI 執行轉接器（但設定檔與 adapter 結構不得寫死僅限三者，須留有清晰擴充點）。
- 不重寫 `bdd-acceptance/tools/ac_trace.py` 的核心規格／指紋／核准鏈邏輯，亦不更動歷史草案檔（`git-branch-workflow-draft-v0.*.md`、`sim-v0.5.sh`）。
- 不實作雲端設定同步或跨機器自動安裝外部 AI Agent CLI 二進位檔（僅負責本 repo 的導引配置、skill 安裝與角色派發）。

## 邊界條件與限制
- **Bash 3.2 與跨平台相容**：所有新增與修改的 `.sh` 腳本必須通過 macOS `/bin/bash` 3.2 執行（不可用關聯陣列 `declare -A`、`${var,,}`、`mapfile` 等 Bash 4+ 語法）、零 quiet-error，並通過 `bash -n` 與 `shellcheck -S warning`。
- **核心規範檔大小上限門禁**：`workflow-qa/doc-size-gate.sh --ci` 必須通過，不得為了塞內容而任意拉高或繞過 `doc-size-limits.conf` 上限。
- **反自我審查原則不可失守**：即使使用者只選 1 個 AI Agent，規劃與審查角色仍須強制走獨立唯讀 session（或明確的乾淨上下文隔離／外部唯讀呼叫），不得在同一個實作對話裡自我審查通過。
- **安裝安全性與可測試性**：
  - 安裝腳本必須支援互動模式與非互動模式（如旗標／stdin，供 CI 與自動化測試驗證 1／2／3 個 Agent 組合）。
  - 所有自動化測試不得寫入真實 `$HOME`（必須可透過參數或環境變數重導至暫存目錄）。
  - 既有真實檔案或非本 repo symlink 存在時不得靜默刪除覆蓋（需備份、提示或明確旗標控制），且重跑同設定為冪等。
- **既有測試零迴歸**：`teamwork-workflow/tests/selftest.sh`、`git-branch-workflow/sim-v0.6.sh`、`workflow-qa/tests/test-doc-size-gate.sh`、`bdd-acceptance` unittest 全數必須維持通過，且執行後工作目錄乾淨。

## 可驗證驗收標準
- [ ] AC-1: 互動與非互動安裝導引能依「先選已使用的 AI Agent（AGY／Claude Code／Codex 1–3 個任意組合）→ 再決定各角色（主控／規劃／審查）分配 → 執行安裝」流程，正確產生本機角色設定檔並於對應 Agent 目錄建立所選 skill symlink，具冪等性、防覆蓋保護與卸載／狀態查詢能力（驗證方式：`/bin/bash tests/test-installer.sh` 或等效自動化測試套件於隔離 `$HOME` 通過）。
- [ ] AC-2: 角色調度與轉接層（Planner／Auditor／Reviewer）在 3-Agent（如 AGY+Claude+Codex）、2-Agent、1-Agent（如僅 Claude、僅 Codex、僅 AGY）設定下，皆能依本機設定檔正確解析目標 Agent、指令或隔離降級模式，並強制遵守唯讀／獨立審查護欄；無效設定或缺少對應 Agent CLI 時回傳非 0 並給明確錯誤訊息（驗證方式：`/bin/bash teamwork-workflow/tests/selftest.sh` 與轉接層自動化測試全數通過）。
- [ ] AC-3: 三個工作流核心文件（`teamwork-workflow`、`git-branch-workflow`、`bdd-acceptance`）與根目錄 `README.md` 已解除對特定 AI Agent／特定模型型號的硬綁定（相對模型等級 `high`/`default`/`fast`/`lite` 與中立角色名為主，具體 Agent 映射收斂至 adapter／安裝說明），且全部通過核心規範檔大小門禁（驗證方式：`/bin/bash workflow-qa/doc-size-gate.sh --ci` 與文件契約檢查通過）。
- [ ] AC-4: 全部追蹤中的 `.sh` 腳本通過語法檢查、ShellCheck（warning 等級）與 macOS `/bin/bash` 3.2 執行且零 quiet-error（驗證方式：`git ls-files '*.sh'` 全量跑 `bash -n`、`shellcheck -S warning` 及 `/bin/bash` 測試掃描通過）。
- [ ] AC-5: 既有全部測試套件與 CI 定義（`.github/workflows/ci.yml`）全數綠燈且工作目錄維持乾淨（驗證方式：依序執行 `teamwork-workflow/tests/selftest.sh`、`git-branch-workflow/sim-v0.6.sh`、`workflow-qa/tests/test-doc-size-gate.sh`、`workflow-qa/doc-size-gate.sh --ci`、`PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests` 及新增安裝／轉接測試全數 exit 0，且 `git status --porcelain --untracked-files=all` 為空）。

## 執行環境與流程備註
- 目標路徑：`/Users/eason/playground/workflow`
- 是否套用 git-branch-workflow：是（整合分支 `feat/agent-agnostic-installer`，紀錄分支 `workflow-records`；工作流本身開發期仍透過 Teamwork Phase 1 Claude 規劃＋Phase 2 Codex 審計推進）
## 規劃總覽

**目標**：把 `workflow` repo 從綁定 Claude／Codex／特定模型名，改成「中立角色（`host`／`planner`／`auditor`／`reviewer`）＋ 相對模型等級（`high`／`default`／`fast`／`lite`）」。Agent 與模型的對映只存在於兩個地方：Agent 註冊表（`agents.d/*.sh`）與本機設定檔。再補上互動／非互動 `install.sh`、`uninstall.sh`、`--status`，以及 Agent 無關的調度入口。

**已讀證據**（來自 request.md、context-map.md 與本次唯讀查閱）：
- `invoke-claude-planner.sh`（157 行）的 `CMD=(claude -p --permission-mode plan --tools "Read,Glob,Grep" ...)` 與 `invoke-codex-auditor.sh` 的 `CMD=(codex exec -C ... -s read-only -o ...)` 是唯二硬綁定的執行點。
- 兩支腳本的 `--dry-run` 輸出前綴與 prompt 關鍵字被 `selftest.sh` 精確斷言（約第 842–1096 行）。因此舊腳本不能直接改，只能新增並存的入口，再以 wrapper 方式收斂。
- `selftest.sh` 對 `teamwork-workflow/skill/SKILL.md` 有詞彙禁區：`sonnet`、`opus`、`haiku`、`flash_lite` 等不得出現。
- `selftest.sh` 第 245 行會從 `artifacts.md` 抽出 milestones 範例交給 `check-artifacts.sh` 驗證，所以改 `artifacts.md` 時必須保留該範例的結構。
- 本機沒有 `shellcheck`，且 Bash 在本機為 3.2。

**設計決策**（均為最小可行方案）：
1. 共用邏輯放在 repo 根目錄 `lib/` 與 `agents.d/`。skill 一律以 symlink 安裝，腳本用 `cd -P` 解析實體路徑，就能回推 repo 根目錄，不需要複製檔案。
2. 設定檔採 `key=value` 純文字，用 `sed`／`grep` 解析，**不 `source`**，避免注入。
3. 新增入口：
   - 通用調度器 `lib/wf-dispatch.sh`。
   - Teamwork 的 `invoke-planner.sh`／`invoke-auditor.sh`。
   - git-branch-workflow 的 `invoke-reviewer.sh`。
4. 舊腳本先保持原樣，等新入口穩定後，再在 M6 改成「固定 `--agent` 的 wrapper」。舊腳本必須能在**沒有設定檔**的情況下運作，所以調度器支援 `--agent <id>` 明確模式。
5. 反自我審查：planner／auditor／reviewer 一律以「全新程序（fresh process）＋唯讀旗標」或「host 獨立唯讀子任務」執行。程序不得帶 `--resume`／`--continue` 類旗標。1-Agent 時，隔離靠「全新程序」，不靠同一對話。
6. 破壞性操作（卸載、移除 symlink 與設定檔）獨立成 M4；M3 只做「建立」與「遇衝突拒絕／備份改名」。
7. 新增 `workflow-qa/check-agent-neutrality.sh`，讓 AC-3「無硬綁定」變成可重跑的自動化檢查，而不是人工目視。

**待驗證假設**（需使用者或後續實測確認）：
- A1：AGY 是否有可無頭執行、可強制唯讀的 CLI 介面，**未驗證**。AGY adapter 預設宣告 `readonly_cli=unverified`，解析為 `isolation=host-subtask` 模式；若日後確認有可用 CLI，只需補 `agents.d/agy.sh`。
- A2：3-Agent 預設分工為 `host=agy`、`planner=claude`、`auditor=codex`，這是沿用 README 現況推定，需使用者確認。
- A3：`selftest.sh` 全文約 1,117 行，我只讀到與文件相關的斷言。其他斷言可能依賴 `references/*`、`README` 的字串，Builder 修改文件後必須全量重跑，失敗時**不得改弱測試**，要回報 Planner。
- A4：本機無 `shellcheck`，M1～M13 的 shellcheck 驗收在本機只能降級為跳過並明確標示，由 CI 真實執行。

## 介面契約與共用規範

### 1. 角色與等級
- 角色：`host`（主控／整合／實作宿主）、`planner`、`auditor`、`reviewer`。`reviewer` 供 git-branch-workflow 與 bdd-acceptance 的送審使用；未單獨設定時等於 `auditor`。
- 模型等級：`high`／`default`／`fast`／`lite`。`default` 表示不帶模型參數；`--model` 明確指定時優先於等級。
- 具體模型名只存在於 `agents.d/<id>.sh`；`runtime-adapters.md` 內既有的映射表由 M8 遷移到那裡，原檔改為指向 adapter。

### 2. 本機設定檔 `roles.conf`
- 路徑：`${WORKFLOW_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/workflow/roles.conf}`。
- 鍵（行格式 `key=value`，`#` 開頭為註解，值不得含換行與 `$`、反引號）：

| 鍵 | 說明 |
|---|---|
| `version=1` | 設定檔版本 |
| `repo_root=<abs>` | 本 repo 絕對路徑 |
| `agents=agy,claude,codex` | 使用者選擇的 Agent，逗號分隔，1–3 個以上均合法 |
| `role.host=<id>` | 主控 Agent |
| `role.planner=<id>` | 規劃 Agent |
| `role.auditor=<id>` | 審計 Agent |
| `role.reviewer=<id>` | 可省略，預設同 `role.auditor` |
| `skills=teamwork-workflow,git-branch-workflow,bdd-acceptance` | 已安裝的 skill |

- 驗證規則：
  - 所有 `role.*` 的 id 必須屬於 `agents=`，且已在註冊表中。
  - `role.planner` 與 `role.auditor` 必填。
  - 違反規則 → exit 2。

### 3. Agent 註冊表 `agents.d/<id>.sh`
- 每個檔案只定義函式，不執行任何動作：
  - `agent_<id>_label`
  - `agent_<id>_skills_subdir`：相對於 home，例如 `.claude/skills`。
  - `agent_<id>_cli_bin`
  - `agent_<id>_readonly_argv <role> <workdir> <output>`：每行輸出一個參數。
  - `agent_<id>_tier_model <tier>`
  - `agent_<id>_readonly_cli`：輸出 `yes`｜`unverified`。
- 擴充 Agent 只需新增一個檔案，不改調度器與安裝器；`lib/workflow-common.sh` 以檔案存在性與函式存在性（`type -t`）判斷，**不使用關聯陣列**。
- skills 目錄覆寫環境變數：`WORKFLOW_SKILLS_DIR_AGY`、`WORKFLOW_SKILLS_DIR_CLAUDE`、`WORKFLOW_SKILLS_DIR_CODEX`（以 `tr` 轉大寫得到名稱）。
- home 覆寫：`--home <dir>` 或 `WORKFLOW_HOME`；未指定時才用 `$HOME`。

### 4. 預設分工表（`install.sh` 非互動預設，可被旗標覆寫）
- 規則：host 優先序 `agy > claude > codex`（取已選者中最前）；auditor 優先取「非 host」者，順序 `codex > claude > agy`；planner 在 3-Agent 時取剩下的那個，其餘情況取 host 本人（全新程序）。

| 已選 Agent | host | planner | auditor |
|---|---|---|---|
| agy+claude+codex | agy | claude | codex |
| claude+codex | claude | claude（fresh） | codex |
| agy+codex | agy | agy（fresh） | codex |
| agy+claude | agy | agy（fresh） | claude |
| 僅 claude／僅 codex／僅 agy | 同一個 | 同一個（fresh） | 同一個（fresh，獨立唯讀） |

### 5. 調度器 `lib/wf-dispatch.sh`
- 呼叫：`wf-dispatch.sh --role <planner|auditor|reviewer> --workdir <dir> --prompt-file <f> --output <f> [--agent <id>] [--tier <t>] [--model <m>] [--dry-run]`。
- 解析順序：
  - 有 `--agent` 時直接用該 Agent，不讀設定檔（供舊腳本 wrapper 使用）。
  - 否則讀設定檔解析 `role.<role>`。
  - 找不到設定檔且無 `--agent` → exit 2，訊息指向 `install.sh`。
- 護欄（違反即非 0，不得降級放行）：
  - 指令一律走該 Agent 的唯讀 argv。
  - 不得出現 `--resume`、`--continue`、`-c`、`--session` 類續接旗標。
  - 要求 Agent 在 `agents=` 內。
  - CLI 必須通過 `command -v`。
- 隔離模式：
  - `external-cli`：該 Agent 的 `readonly_cli=yes` 時，以全新程序呼叫。
  - `host-subtask`：`readonly_cli=unverified` 時，印出 prompt 檔路徑與「需由 host 開獨立唯讀子任務」的明確說明並 exit 5；`--dry-run` 時 exit 0，且輸出標明 `isolation: host-subtask`。
- Exit code：`0` 成功、`1` 用法錯誤、`2` 設定錯誤或缺失、`3` CLI 不存在、`4` 護欄違反、`5` 需 host 子任務。

### 6. Teamwork 入口
- `invoke-planner.sh` 與 `invoke-auditor.sh` 沿用舊腳本的全部參數與 `[DRY-RUN]` 前綴格式，另加 `--agent`、`--tier`。
- 兩支腳本執行後仍呼叫 `check-artifacts.sh milestones|audit` 驗證。
- Prompt 主體與現有 `invoke-*` 完全一致，中立化只改角色稱呼，不改契約關鍵字（`高風險獨立切片`、`M2.5`、`確認輪 3C` 等）。

### 7. 安裝器
- `install.sh` 旗標：
  - `--agents <csv>`、`--host`、`--planner`、`--auditor`、`--reviewer`、`--skills <csv>`
  - `--home <dir>`、`--config <path>`、`--non-interactive`、`--dry-run`、`--backup`、`--status`
- 互動模式從 stdin 讀答案，測試用 here-doc 餵入。
- symlink 規則：
  - 目標已存在且是指向本 repo 同一 skill 的 symlink → 冪等略過。
  - 目標是實體檔案／目錄，或指向別處的 symlink → 預設拒絕，exit 非 0，並說明衝突路徑。
  - 帶 `--backup` 時才把衝突項改名為 `<name>.bak.<epoch>` 後建立連結；**不刪除任何內容**。
- `uninstall.sh`：只移除「確實指向本 repo skill」的 symlink；設定檔刪除需 `--purge-config`；預設只列出將執行的動作（dry-run），需 `--yes` 才執行。

### 8. 共通技術規範
- Bash 3.2 相容：禁用 `declare -A`、`${x,,}`、`mapfile`；空陣列展開用 `${arr[@]+"${arr[@]}"}`；`SC2155`、`SC2086`、`SC2034` 要處理乾淨。
- 靜默錯誤掃描：新增 `tests/scan-quiet.sh`（M1），語意同 CI 的 `run_and_scan`（stdout 排除 `[PASS]`／`  PASS:` 行後掃描）。
- 所有新增測試的 `$HOME`、設定檔、skills 目錄都必須用 `mktemp -d` 重導，結束時 `trap` 清除；不得在 repo 內留下任何追蹤外檔案（確保 `git status --porcelain --untracked-files=all` 為空）。
- `workflow-qa/doc-size-limits.conf` **全程禁止修改**。文件大小預算：`git-branch-workflow/skill/SKILL.md` 剩約 5,964 bytes，淨增量須 ≤ +1,500 bytes；`bdd-acceptance/skill/SKILL.md` 剩約 6,814 bytes；`teamwork-workflow/skill/SKILL.md` 剩約 6,892 bytes。
- `selftest.sh` 全程禁止修改；若其斷言與中立化措辭衝突，回報而不改測試（見風險 R2）。

## 里程碑清單

### M1: 設定檔與 Agent 註冊表共用函式庫
- **目標**：建立 `roles.conf` 的讀寫與驗證、Agent 註冊表載入、等級對映、預設分工計算，以及靜默錯誤掃描 helper。
- **前置依賴**：無
- **子任務**：
  1. 建立 `lib/workflow-common.sh`：`wf_config_path`、`wf_cfg_get`、`wf_cfg_write`（原子寫入：先寫暫存檔再 `mv`）、`wf_cfg_validate`（exit 2 與明確訊息）。
  2. 建立 `agents.d/agy.sh`、`claude.sh`、`codex.sh`，實作契約 §3 的全部函式；AGY 的 `readonly_cli` 回傳 `unverified`。
  3. 實作 `wf_default_assignment`（§4 分工表，以純 shell 字串運算，不用關聯陣列）與 `wf_tier_model`。
  4. 建立 `tests/helpers.sh`（assert 函式、隔離 `$HOME` 的建立與清除）與 `tests/scan-quiet.sh`。
  5. 建立 `tests/test-config-lib.sh`：涵蓋 7 種 Agent 組合的預設分工、無效設定（缺鍵、未知 Agent、role 不在 agents 內、值含 `$`）、等級對映、設定檔路徑覆寫（`WORKFLOW_CONFIG`、`XDG_CONFIG_HOME`）。
  6. 先寫失敗測試再實作，確認測試紅燈再轉綠燈。
- **允許修改檔案**：`lib/workflow-common.sh`、`agents.d/agy.sh`、`agents.d/claude.sh`、`agents.d/codex.sh`、`tests/helpers.sh`、`tests/scan-quiet.sh`、`tests/test-config-lib.sh`
- **禁止修改檔案**：`workflow-qa/doc-size-limits.conf`、`teamwork-workflow/**`、`git-branch-workflow/**`、`bdd-acceptance/**`、`README.md`、`.github/workflows/ci.yml`、`install.sh`
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh`
  - `for f in lib/workflow-common.sh agents.d/*.sh tests/helpers.sh tests/scan-quiet.sh tests/test-config-lib.sh; do bash -n "$f" || exit 1; done`
  - `if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning lib/workflow-common.sh agents.d/*.sh tests/*.sh; else echo "[SKIP] shellcheck 未安裝，由 CI 驗證"; fi`
  - `test -z "$(git status --porcelain --untracked-files=all | grep -v -E '^(\?\?| M|A ) (lib|agents.d|tests)/')"`
- **對應驗收標準**：AC-1、AC-2、AC-4

### M2: 通用角色調度與轉接層（wf-dispatch）
- **目標**：以設定檔或 `--agent` 解析目標 Agent，組出唯讀的全新程序指令，並強制護欄與隔離降級。
- **前置依賴**：M1
- **子任務**：
  1. 建立 `lib/wf-dispatch.sh`，依契約 §5 實作參數解析、設定檔／`--agent` 解析、CLI `command -v` 檢查、`--dry-run` 輸出（含 `[DRY-RUN] agent:`、`isolation:`、`command:`）。
  2. 護欄：拒絕任何續接旗標、拒絕 Agent 不在 `agents=`、缺 CLI 回傳 exit 3、設定錯誤回傳 exit 2、護欄違反回傳 exit 4、`host-subtask` 回傳 exit 5。
  3. 實作 `--model` 與 `--tier` 的優先順序（`--model` > `--tier` > 不帶參數）。
  4. 建立 `tests/test-adapter.sh`：以 `PATH` 前置 mock CLI，涵蓋 3-Agent、2-Agent（三種）、1-Agent（claude／codex／agy 各一）設定；驗證解析結果、唯讀旗標存在、無續接旗標、缺 CLI／缺設定／未知 Agent／adapter 被竄改成非唯讀時皆非 0 且訊息明確。
  5. 測試中加入「auditor 與 host 同 Agent」案例，確認仍是全新程序，並且指令不含 host 的 session 參數。
- **允許修改檔案**：`lib/wf-dispatch.sh`、`tests/test-adapter.sh`
- **禁止修改檔案**：`lib/workflow-common.sh`、`agents.d/**`（需變更時回報 Planner，不得自行調整 M1 契約）、`teamwork-workflow/**`、`workflow-qa/doc-size-limits.conf`
- **建議 Builder Tier**：`high`（護欄與唯讀強制是反自我審查的核心）
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-adapter.sh`
  - `bash -n lib/wf-dispatch.sh tests/test-adapter.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-config-lib.sh`
  - `if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning lib/wf-dispatch.sh tests/test-adapter.sh; else echo "[SKIP] shellcheck 未安裝，由 CI 驗證"; fi`
- **對應驗收標準**：AC-2、AC-4

### M3: 互動／非互動安裝器（建立與狀態查詢）
- **目標**：依「選 Agent → 分配角色 → 選 skill → 寫設定檔並建立 symlink」流程完成安裝；具冪等、衝突拒絕、`--backup` 改名備份與 `--status`。
- **前置依賴**：M1
- **子任務**：
  1. 建立 `lib/installer-lib.sh`：skills 目錄解析（含 `WORKFLOW_SKILLS_DIR_*` 與 `--home`）、symlink 狀態判定（`ok`／`missing`／`conflict-file`／`conflict-foreign-link`）、安全建立、備份改名。
  2. 建立 `install.sh`：非互動旗標、互動式問答（從 stdin 讀）、`--dry-run` 只列動作、`--status` 逐項輸出狀態與設定檔摘要。
  3. 互動模式第一步詢問已使用的 Agent，第二步再依所選 Agent 提示分工預設（§4），可輸入覆寫；選到的 Agent 數量與任一組合都合法。
  4. 衝突時預設拒絕（exit 非 0、訊息含衝突路徑），只有 `--backup` 才改名備份；任何情況下都不刪除使用者檔案。
  5. 建立 `tests/test-installer.sh`：1／2／3 Agent 各組合、互動模式（here-doc）、冪等重跑、衝突拒絕、`--backup`、`--dry-run` 不寫入、`--status` 輸出，全部在隔離 `$HOME`。
  6. 測試中驗證：若測試意外碰到真實 `$HOME`（以哨兵檔案比對）則失敗。
- **允許修改檔案**：`install.sh`、`lib/installer-lib.sh`、`tests/test-installer.sh`
- **禁止修改檔案**：`uninstall.sh`、`lib/workflow-common.sh`、`agents.d/**`、`README.md`、`.github/workflows/ci.yml`、`workflow-qa/doc-size-limits.conf`
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
  - `bash -n install.sh lib/installer-lib.sh tests/test-installer.sh`
  - `/bin/bash install.sh --non-interactive --agents claude --home "$(mktemp -d)" --config "$(mktemp -d)/roles.conf" --dry-run`
  - `if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning install.sh lib/installer-lib.sh tests/test-installer.sh; else echo "[SKIP] shellcheck 未安裝，由 CI 驗證"; fi`
- **對應驗收標準**：AC-1、AC-4

### M4: 卸載與設定檔清除（高風險獨立切片）
- **目標**：提供僅移除「指向本 repo」symlink 的卸載能力；刪除動作預設為預覽，確認後才執行；是專門處理不可逆刪除的里程碑。
- **前置依賴**：M3
- **子任務**：
  1. 建立 `uninstall.sh`：讀取設定檔與 `lib/installer-lib.sh` 的狀態判定；預設僅列出將移除的項目（dry-run）；`--yes` 才實際移除；`--purge-config` 才刪除 `roles.conf`。
  2. 安全規則：只移除指向本 repo `<skill>/skill` 的 symlink；遇到實體檔案、目錄或指向別處的 symlink 一律保留並回報；絕不遞迴刪除、不使用 `rm -rf`。
  3. 解析路徑時先確認目標位於所設定的 skills 目錄內，避免路徑穿越。
  4. 建立 `tests/test-uninstall.sh`：預覽不改動、`--yes` 只移除正確 symlink、實體檔案與外部 symlink 不受影響、重複卸載冪等、`--purge-config` 行為、隔離 `$HOME` 哨兵檔案不受影響。
  5. 測試中加入惡意情境：symlink 指向 repo 外、skills 目錄本身是 symlink、設定檔指向異常路徑。
- **允許修改檔案**：`uninstall.sh`、`tests/test-uninstall.sh`
- **禁止修改檔案**：`install.sh`、`lib/installer-lib.sh`（需調整時回報 Planner）、`lib/workflow-common.sh`、`workflow-qa/doc-size-limits.conf`
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-uninstall.sh`
  - `bash -n uninstall.sh tests/test-uninstall.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-installer.sh`
  - `if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning uninstall.sh tests/test-uninstall.sh; else echo "[SKIP] shellcheck 未安裝，由 CI 驗證"; fi`
- **對應驗收標準**：AC-1、AC-4

### M5: Teamwork 中立調度入口（新增 invoke-planner／invoke-auditor）
- **目標**：新增 Agent 無關的 planner／auditor 入口，舊腳本維持原狀以保證既有測試零迴歸。
- **前置依賴**：M2
- **子任務**：
  1. 建立 `teamwork-workflow/skill/scripts/invoke-planner.sh`：參數同 `invoke-claude-planner.sh`，另加 `--agent`、`--tier`；prompt 以中立角色稱呼，但保留全部契約關鍵字；以 `cd -P` 解析 repo 根目錄後呼叫 `lib/wf-dispatch.sh`。
  2. 建立 `invoke-auditor.sh`：參數同 `invoke-codex-auditor.sh`，保留 `--confirm-round` 必配 `--confirm-scope`、僅限 `milestone` 模式等檢核與 `--skip-git-repo-check` 等價處理。
  3. 兩者執行後仍呼叫 `check-artifacts.sh`；`host-subtask` 模式回傳 exit 5 時，印出後續須由 host 呼叫 `check-artifacts.sh` 的說明。
  4. 建立 `teamwork-workflow/tests/test-entries.sh`：mock CLI，涵蓋 3／2／1 Agent、`--dry-run` 前綴、確認輪規則、錯誤退出碼；並比對 prompt 關鍵字與舊腳本一致。
  5. 確認不修改 `check-artifacts.sh`，輸出契約不變。
- **允許修改檔案**：`teamwork-workflow/skill/scripts/invoke-planner.sh`、`teamwork-workflow/skill/scripts/invoke-auditor.sh`、`teamwork-workflow/tests/test-entries.sh`
- **禁止修改檔案**：`teamwork-workflow/skill/scripts/invoke-claude-planner.sh`、`teamwork-workflow/skill/scripts/invoke-codex-auditor.sh`、`teamwork-workflow/skill/scripts/check-artifacts.sh`、`teamwork-workflow/tests/selftest.sh`、`teamwork-workflow/skill/SKILL.md`、`lib/**`、`agents.d/**`
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-entries.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/selftest.sh`
  - `bash -n teamwork-workflow/skill/scripts/invoke-planner.sh teamwork-workflow/skill/scripts/invoke-auditor.sh`
  - `if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning teamwork-workflow/skill/scripts/invoke-planner.sh teamwork-workflow/skill/scripts/invoke-auditor.sh teamwork-workflow/tests/test-entries.sh; else echo "[SKIP] shellcheck 未安裝，由 CI 驗證"; fi`
- **對應驗收標準**：AC-2、AC-4、AC-5

### M6: 舊腳本收斂為固定 Agent wrapper
- **目標**：把 `invoke-claude-planner.sh`／`invoke-codex-auditor.sh` 改成呼叫新入口並固定 `--agent`，保留完全相同的參數與 dry-run 輸出，消除 prompt 重複維護。
- **前置依賴**：M5
- **子任務**：
  1. 先全量跑 `selftest.sh` 記錄基準通過數。
  2. 將兩支舊腳本改為 wrapper：保留全部選項解析與 usage 文字，轉呼叫 `invoke-planner.sh --agent claude`／`invoke-auditor.sh --agent codex`，不依賴設定檔。
  3. 逐項比對 `--dry-run` 輸出與改前一致（`[DRY-RUN] command:` 含 `--permission-mode plan`、`--tools Read?,Glob?,Grep`、`--no-session-persistence`、`-s read-only`、`-o <OUTPUT>`）。
  4. 若 `selftest.sh` 任何一項失敗且無法在 wrapper 層修正 → **回滾本里程碑**，保留舊腳本原狀，並在交接記錄標示「重複 prompt 暫留」，不得修改 `selftest.sh`。
- **允許修改檔案**：`teamwork-workflow/skill/scripts/invoke-claude-planner.sh`、`teamwork-workflow/skill/scripts/invoke-codex-auditor.sh`
- **禁止修改檔案**：`teamwork-workflow/tests/selftest.sh`、`teamwork-workflow/skill/scripts/invoke-planner.sh`、`teamwork-workflow/skill/scripts/invoke-auditor.sh`、`teamwork-workflow/skill/scripts/check-artifacts.sh`
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/selftest.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/test-entries.sh`
  - `bash -n teamwork-workflow/skill/scripts/invoke-claude-planner.sh teamwork-workflow/skill/scripts/invoke-codex-auditor.sh`
  - `test -z "$(git status --porcelain --untracked-files=all | grep -v -E '^( M|M ) teamwork-workflow/skill/scripts/invoke-')"`
- **對應驗收標準**：AC-2、AC-4、AC-5

### M7: Agent 中立性檢查腳本
- **目標**：把「核心文件無硬綁定 Agent／模型名」變成可重跑的自動化檢查。
- **前置依賴**：無（可與 M1 同時開工）
- **子任務**：
  1. 建立 `workflow-qa/check-agent-neutrality.sh`：掃描指定的核心文件，對 `Claude`、`Codex`、`Antigravity`、`AGY`、`opus`、`sonnet`、`haiku`、`flash`、`gemini`（詞邊界）命中者回報行號並 exit 1。
  2. 建立 `workflow-qa/neutrality-targets.conf`（受檢清單：三個 `SKILL.md`、`teamwork-spec.md`、`references/*.md`、根 `README.md` 的「工作流說明」區段以外內容）與 `workflow-qa/neutrality-allowlist.conf`（允許出現 Agent 名的檔案與標記區段，如安裝說明與 adapter 文件）。
  3. 支援 `--ci`（拒絕 symlink 設定檔，風格比照 `doc-size-gate.sh`）與 `--root <dir>`（供測試用 fixture）。
  4. 建立 `workflow-qa/tests/test-agent-neutrality.sh`：以 fixture 驗證命中、白名單區段、詞邊界（避免 `professional` 誤判 `pro`）、symlink 拒絕。
  5. 本里程碑**不**把真實 repo 的 `--ci` 當成通過條件（文件尚未中立化），僅驗證腳本邏輯；真實 repo 檢查在 M11 納入 CI。
- **允許修改檔案**：`workflow-qa/check-agent-neutrality.sh`、`workflow-qa/neutrality-targets.conf`、`workflow-qa/neutrality-allowlist.conf`、`workflow-qa/tests/test-agent-neutrality.sh`
- **禁止修改檔案**：`workflow-qa/doc-size-gate.sh`、`workflow-qa/doc-size-limits.conf`、`workflow-qa/tests/test-doc-size-gate.sh`、所有 `SKILL.md`
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash workflow-qa/tests/test-agent-neutrality.sh`
  - `bash -n workflow-qa/check-agent-neutrality.sh workflow-qa/tests/test-agent-neutrality.sh`
  - `/bin/bash workflow-qa/tests/test-doc-size-gate.sh`
  - `if command -v shellcheck >/dev/null 2>&1; then shellcheck -S warning workflow-qa/check-agent-neutrality.sh workflow-qa/tests/test-agent-neutrality.sh; else echo "[SKIP] shellcheck 未安裝，由 CI 驗證"; fi`
- **對應驗收標準**：AC-3、AC-4

### M8: Teamwork 文件中立化
- **目標**：`SKILL.md`、`teamwork-spec.md`、`references/*`、`teamwork-workflow/README.md` 改以中立角色與相對等級描述，Agent／模型映射遷移到 adapter 說明。
- **前置依賴**：M5、M7
- **子任務**：
  1. `SKILL.md`：Planner／Auditor 改為角色名，呼叫入口改為 `invoke-planner.sh`／`invoke-auditor.sh` 與「依 `roles.conf` 解析」；保持 frontmatter、第 44–57 行引用路徑齊全，且不得出現 selftest 詞彙禁區字樣。
  2. `teamwork-spec.md`：固定 Claude／Codex 敘述改為角色與相對等級，並新增 1-Agent 反自我審查段落（全新程序＋唯讀）。
  3. `references/runtime-adapters.md`：改為指向 `agents.d/*.sh` 的 adapter 說明，具體模型對映僅留在此檔（屬 adapter 文件，列入白名單）。
  4. `references/roles.md`、`artifacts.md`、`audit-checklist.md`：中立化措辭；`artifacts.md` 中被 `selftest.sh` 抽取的 milestones 範例結構維持不變。
  5. `teamwork-workflow/README.md`：手動 `ln -s` 改為指向 `install.sh`。
  6. 每改完一個檔案即跑 `selftest.sh` 與 `doc-size-gate.sh --ci`，失敗不得修改測試。
- **允許修改檔案**：`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/teamwork-spec.md`、`teamwork-workflow/skill/references/runtime-adapters.md`、`teamwork-workflow/skill/references/roles.md`、`teamwork-workflow/skill/references/artifacts.md`、`teamwork-workflow/skill/references/audit-checklist.md`、`teamwork-workflow/README.md`
- **禁止修改檔案**：`teamwork-workflow/tests/selftest.sh`、`teamwork-workflow/skill/scripts/**`、`workflow-qa/doc-size-limits.conf`、其他 skill 的任何檔案
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash teamwork-workflow/tests/selftest.sh`
  - `/bin/bash workflow-qa/doc-size-gate.sh --ci`
  - `/bin/bash workflow-qa/check-agent-neutrality.sh --ci --only teamwork-workflow`
  - `/bin/bash workflow-qa/tests/test-doc-size-gate.sh`
- **對應驗收標準**：AC-3、AC-5

### M9: git-branch-workflow 審查者轉接與文件中立化
- **目標**：`SKILL.md` 的整合者／subagent／審查者改為中立角色，送審改由 `reviewer` 轉接層驅動，並嚴守大小預算。
- **前置依賴**：M2、M7
- **子任務**：
  1. 先讀 `git-branch-workflow-draft.md` 第 4.4、5.2 節，確認送審與 trailer 契約後再動手；**不修改**草案與 `sim-v0.5.sh`、`sim-v0.6.sh`。
  2. 建立 `git-branch-workflow/skill/scripts/invoke-reviewer.sh`：以 `lib/wf-dispatch.sh --role reviewer` 送審唯讀 session，輸入為 diff 範圍或分支，輸出審查報告檔；缺設定、缺 CLI 的錯誤行為比照 M2 契約。
  3. 改寫 `SKILL.md`：整合者／階段執行者／審查者皆為角色名；`codex exec ...` 指令段改為「執行 `invoke-reviewer.sh`」；專案規則檔提及改為中立說法（如「專案規則檔」）。
  4. 淨增量 ≤ +1,500 bytes，並以 `wc -c` 實測；超出時優先精簡文字，**不得**調整 `doc-size-limits.conf`。
  5. 建立 `tests/test-reviewer-adapter.sh`：mock CLI，驗證 3／2／1 Agent 下 reviewer 的解析、唯讀旗標、缺 CLI／缺設定的非 0 退出。
- **允許修改檔案**：`git-branch-workflow/skill/SKILL.md`、`git-branch-workflow/skill/scripts/invoke-reviewer.sh`、`tests/test-reviewer-adapter.sh`
- **禁止修改檔案**：`git-branch-workflow/git-branch-workflow-draft*.md`、`git-branch-workflow/sim-v0.5.sh`、`git-branch-workflow/sim-v0.6.sh`、`git-branch-workflow/trial-templates.md`、`workflow-qa/doc-size-limits.conf`、`lib/**`
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/bin/bash tests/scan-quiet.sh /bin/bash tests/test-reviewer-adapter.sh`
  - `/bin/bash tests/scan-quiet.sh /bin/bash git-branch-workflow/sim-v0.6.sh`
  - `/bin/bash workflow-qa/doc-size-gate.sh --ci`
  - `/bin/bash workflow-qa/check-agent-neutrality.sh --ci --only git-branch-workflow`
  - `bash -n git-branch-workflow/skill/scripts/invoke-reviewer.sh tests/test-reviewer-adapter.sh`
- **對應驗收標準**：AC-2、AC-3、AC-4、AC-5

### M10: bdd-acceptance 文件中立化
- **目標**：解除 `SKILL.md` 中僅列特定 Agent 呼叫語法（L7）與固定「4.4 Codex 審查」（L332）的綁定，改為中立審查者角色並指向統一安裝導引。
- **前置依賴**：M7
- **子任務**：
  1. L7 的呼叫語法改為「依所用 Agent 的 skill 呼叫方式」並指向 `install.sh`，不列各 Agent 專屬語法。
  2. L332 的「4.4 Codex 審查」改為「4.4 獨立審查（reviewer）」，改以 `invoke-reviewer.sh` 或同等唯讀獨立 session 描述；不改動 `ac_trace.py` 的規格／指紋／核准鏈邏輯與任何契約關鍵字。
  3. 以 `wc -c` 確認未超過 36,000 bytes，並與 `bdd-acceptance/tools/` 內任何依賴 SKILL.md 字串的測試交叉查證（context-map 稱 18 個測試檔均不讀取 SKILL.md，Builder 以 `grep` 再確認一次）。
  4. 設計檔（`bdd-acceptance-design*.md`）屬歷史紀錄，不修改。
- **允許修改檔案**：`bdd-acceptance/skill/SKILL.md`
- **禁止修改檔案**：`bdd-acceptance/tools/**`、`bdd-acceptance/bdd-acceptance-design*.md`、`workflow-qa/doc-size-limits.conf`
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  - `/bin/bash workflow-qa/doc-size-gate.sh --ci`
  - `/bin/bash workflow-qa/check-agent-neutrality.sh --ci --only bdd-acceptance`
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`
  - `test -z "$(git status --porcelain --untracked-files=all | grep -v -E '^ M bdd-acceptance/skill/SKILL.md$')"`
- **對應驗收標準**：AC-3、AC-5

### M11: CI 與總驗收腳本整合
- **目標**：把新增測試、中立性檢查納入 CI 的 Ubuntu 與 macOS Bash 3.2 工作，並提供本機可一鍵重跑的總驗收腳本。
- **前置依賴**：M2、M3、M4、M5、M6、M7、M8、M9、M10
- **子任務**：
  1. 建立 `tests/run-all.sh`：依序執行 AC-5 列出的全部既有測試與新增測試（含 `check-agent-neutrality.sh --ci`、`doc-size-gate.sh --ci`、`bash -n`／`shellcheck`（缺則明確印出 SKIP）），最後檢查 `git status --porcelain --untracked-files=all` 為空。
  2. 修改 `.github/workflows/ci.yml`：Ubuntu job 新增各測試步驟與中立性檢查；macOS Bash 3.2 job 以既有 `run_and_scan` 納入 `tests/test-config-lib.sh`、`test-adapter.sh`、`test-installer.sh`、`test-uninstall.sh`、`test-reviewer-adapter.sh`、`teamwork-workflow/tests/test-entries.sh`、`workflow-qa/tests/test-agent-neutrality.sh`。
  3. 既有 job 名稱與步驟順序保持不變，僅追加。
  4. 以 `git ls-files '*.sh'` 全量跑一次 `bash -n`，確認新增腳本全被追蹤與涵蓋。
- **允許修改檔案**：`.github/workflows/ci.yml`、`tests/run-all.sh`
- **禁止修改檔案**：`teamwork-workflow/tests/selftest.sh`、`workflow-qa/doc-size-limits.conf`、所有 `SKILL.md`、`README.md`
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/bin/bash tests/run-all.sh`
  - `python3 -c "import yaml,sys; yaml.safe_load(open('.github/workflows/ci.yml'))"`
  - `bash -c 'for f in $(git ls-files "*.sh"); do bash -n "$f" || exit 1; done'`
  - `grep -c 'check-agent-neutrality' .github/workflows/ci.yml`
- **對應驗收標準**：AC-1、AC-2、AC-3、AC-4、AC-5

### M12: 根目錄 README 與安裝說明
- **目標**：`README.md` 以中立角色與等級為主，新增安裝導引（`install.sh`／`uninstall.sh`／`--status`）與擴充 Agent 說明，把具體 Agent 映射收斂到安裝說明區段。
- **前置依賴**：M4、M8、M9、M10
- **子任務**：
  1. 移除手動 `ln -s` 指令與固定 Claude／Codex 分工敘述，改以角色表與預設分工表（§4）呈現。
  2. 新增安裝章節：互動與非互動用法、環境變數覆寫（`WORKFLOW_CONFIG`、`WORKFLOW_HOME`、`WORKFLOW_SKILLS_DIR_*`）、衝突處理與 `--backup`、卸載；並說明 1-Agent 的反自我審查機制。
  3. 新增「擴充其他 Agent」章節：說明新增 `agents.d/<id>.sh` 需實作的函式，不宣稱已支援 Cursor／OpenCode／Copilot。
  4. 具體 Agent 名稱只出現在安裝說明與擴充說明區段，並以白名單標記對應 M7 的設定。
- **允許修改檔案**：`README.md`、`workflow-qa/neutrality-allowlist.conf`（僅新增 README 安裝區段標記）
- **禁止修改檔案**：其餘所有文件與腳本、`workflow-qa/doc-size-limits.conf`
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  - `/bin/bash workflow-qa/check-agent-neutrality.sh --ci`
  - `/bin/bash workflow-qa/doc-size-gate.sh --ci`
  - `grep -q 'install.sh' README.md && ! grep -q 'ln -s' README.md`
  - `/bin/bash workflow-qa/tests/test-agent-neutrality.sh`
- **對應驗收標準**：AC-1、AC-3

### M13: 端到端整合驗證（僅驗證，不新增功能）
- **目標**：在乾淨工作目錄依 AC-5 全量重跑，確認全部綠燈、無髒檔、無 `$HOME` 污染。
- **前置依賴**：M1–M12 全部完成
- **子任務**：
  1. 在乾淨分支執行 `tests/run-all.sh`，並以 `/bin/bash`（Bash 3.2）重跑全部測試與靜默錯誤掃描。
  2. 以哨兵檔案方式確認真實 `$HOME`（`~/.claude/skills`、`~/.agents/skills`、`~/.gemini/config/skills`、`~/.config/workflow`）在測試前後未被改動。
  3. 逐項對照 AC-1～AC-5 並附實際輸出；shellcheck 若本機無法執行，如實列為「待 CI 驗證」。
  4. 發現問題只開修正清單（附檔案與行號）交回對應里程碑，本里程碑不直接改檔。
- **允許修改檔案**：（無；僅產生驗證報告於工作目錄外的記錄位置）
- **禁止修改檔案**：所有追蹤中的檔案
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  - `/bin/bash tests/run-all.sh`
  - `/bin/bash teamwork-workflow/tests/selftest.sh && /bin/bash git-branch-workflow/sim-v0.6.sh && /bin/bash workflow-qa/tests/test-doc-size-gate.sh && /bin/bash workflow-qa/doc-size-gate.sh --ci`
  - `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover bdd-acceptance/tools/tests`
  - `test -z "$(git status --porcelain --untracked-files=all)"`
- **對應驗收標準**：AC-1、AC-2、AC-3、AC-4、AC-5

## 平行工作軌與風險控管

### 依賴與平行軌
```
M1 ─┬─ M2 ─┬─ M5 ─ M6
    │      └─ M9
    └─ M3 ─ M4
M7 (獨立，可與 M1 同時) ─┬─ M8 (需 M5)
                          ├─ M9 (需 M2)
                          └─ M10
M2,M3,M4,M5,M6,M7,M8,M9,M10 ─ M11 ─ M12 ─ M13
```
- 第一波：M1 與 M7 平行。
- 第二波（M1 完成後）：M2 與 M3 平行；M7 完成後，M10 可隨時開工。
- 第三波：M4（接 M3）、M5（接 M2）、M9（接 M2＋M7）、M8（接 M5＋M7）平行；M6 接在 M5 後。
- 收斂：M11 → M12 → M13 必須串行，因為它們共同觸及 CI、README 與總驗收。
- 檔案所有權互不重疊：`install.sh`／`lib/installer-lib.sh`（M3）、`uninstall.sh`（M4）、`lib/wf-dispatch.sh`（M2）、`lib/workflow-common.sh` 與 `agents.d/**`（M1）、各 `SKILL.md`（M8／M9／M10 各一）、`ci.yml`（M11）、`README.md`（M12）。`workflow-qa/neutrality-allowlist.conf` 由 M7 建立、M12 僅追加標記，二者不同時進行。

### 主要風險與對策

| # | 風險 | 對策 |
|---|---|---|
| R1 | 舊腳本介面被改動導致 `selftest.sh` 大量失敗 | M5 只新增檔案不碰舊腳本；M6 獨立且有回滾條款；舊腳本支援無設定檔的 `--agent` 模式 |
| R2 | `selftest.sh` 有我未讀到的斷言依賴文件措辭（假設 A3） | M8 每改一檔就重跑；失敗時回報 Planner，不得改弱或刪除測試；改測試需使用者決策 |
| R3 | Bash 3.2 與 shellcheck 本機無法完整驗證（假設 A4） | `tests/scan-quiet.sh` 本機實測 Bash 3.2；shellcheck 本機缺時印出 SKIP 並於 M13 標「待 CI 驗證」，不寫成已驗證 |
| R4 | 1-Agent 時自我審查失守 | 調度器硬性禁止續接旗標、強制唯讀 argv、`host-subtask` 模式輸出明確說明；M2 以測試鎖定行為 |
| R5 | AGY 無可用的唯讀 CLI（假設 A1） | 預設降級為 `host-subtask`（exit 5）；不為了「能跑」而放寬唯讀護欄；實測確認後只改 `agents.d/agy.sh` |
| R6 | 安裝／卸載誤傷使用者既有檔案（高風險） | 破壞性操作獨立為 M4；預設預覽、僅移除指向本 repo 的 symlink、禁止 `rm -rf`、遇衝突一律保留並回報；測試以哨兵檔案驗證 |
| R7 | 測試污染真實 `$HOME` | 所有測試以 `mktemp -d` 重導 `--home`、`--config`、`WORKFLOW_SKILLS_DIR_*`；M13 以哨兵檔案比對前後狀態 |
| R8 | `git-branch-workflow/skill/SKILL.md` 超出大小預算 | 淨增量上限 +1,500 bytes，並以 `doc-size-gate.sh --ci` 實測；不得調整 `doc-size-limits.conf` |
| R9 | 中立性檢查誤判或漏檢 | M7 先以 fixture 測詞邊界與白名單；M8～M12 各自以 `--only` 範圍驗證，M11 再全量 |
| R10 | repo 根目錄回推依賴 symlink 安裝方式 | 文件明確標示僅支援 symlink 安裝；腳本以 `cd -P` 解析，並在 `test-adapter.sh` 內以 symlink 路徑呼叫驗證 |

### 需使用者決策的事項
1. 確認 3-Agent 預設分工（A2）是否為 `host=agy`、`planner=claude`、`auditor=codex`。
2. 確認 AGY 在實測前以 `host-subtask` 降級處理，是否可接受（A1、R5）。
3. 若 M6 回滾，是否接受舊腳本與新入口暫時並存、prompt 重複維護。

**自動化驗收的剩餘缺口**：本機沒有 `shellcheck`，`shellcheck -S warning` 的驗收只能在 CI 真正執行；其餘驗收指令皆為可在本機重複執行的真實命令。
