# 跨 Repo 工具串接契約（Link Contract）

本文件定義 `workflow`、`rag-harness`、`agent-context-mcp-server` 與 `kev-harness` 四個 repository 的安裝腳本在互動式與非互動式情境下之統一串接契約、預設值解析優先序、MCP 等價／衝突判定與冪等驗證標準。

---

## 1. 互動提問與預設值

- **固定互動提問文字**：各 repo 安裝腳本於互動模式下必須使用固定提示語：
  - `是否串接其他工具（是／否）`
- **預設選項**：預設為 **「否（獨立運作）」**。
  - 空輸入（直接按 `Enter`）、`否`、`n`、`N`、`no`、`NO` → 視為「否（獨立運作）」。
  - `是`、`y`、`Y`、`yes`、`YES` → 視為「是（啟用串接）」。
- **無條件向後相容**：已透過 CLI 明確傳入任一串接旗標時，視為明確要求串接，不因未再互動確認而被靜默關閉。

---

## 2. 統一 CLI 旗標與向後相容

### 2.1 統一串接旗標
- `--link`：明確啟用跨工具串接（互動模式可直接進入串接確認／設定流程；非互動模式下強制走串接邏輯）。
- `--no-link`：明確停用跨工具串接並強制走獨立模式（`--link` 與 `--no-link` 互斥，同時傳入或同時傳入 `--no-link` 與其他串接旗標時，必須以 exit code `2` 拒絕執行）。

### 2.2 既有旗標（100% 向後相容）
下列既有旗標之語意、參數格式與退出碼必須維持 100% 相容：
- 執行模式與檢查：`--non-interactive`、`--status`、`--check`、`--dry-run`、`--backup`
- RAG 相關：`--with-rag <mode>`、`--rag-db <path>`、`--rag-repo-url <url>`
- Agent Context 相關：`--ac-root <path>`、`--ac-python <path>`、`--ac-config-dir <path>`、`--ac-local-config <path>`
- 目標環境覆寫：`--home <path>`、`--config <path>`、`--project-dir <path>`

> 凡明確傳入 `--link`、`--with-rag`（非停用值如 `none`/`no`/`0`）、`--rag-db`、`--ac-root`、`--ac-python`、`--ac-config-dir`、`--ac-local-config` 任一旗標，皆視為啟用串接。

---

## 3. 完整行為矩陣

| 情境 | 條件 | 預期行為 | 設定檔／MCP 寫入 | 阻塞／退出碼 |
|---|---|---|---|---|
| **互動式 ＋ 選「是」** | `[ -t 0 ]` 為真且無 `--non-interactive`，回答「是」（或帶 `--link`） | 依第 5 節優先序自動偵測本機既有設定作為預設值並提示確認／允許手動覆寫 | 寫入對應串接欄位與 MCP 設定；重跑 sha256 不變 | 可正常讀取 TTY 輸入；成功 exit `0` |
| **互動式 ＋ 選「否」** | `[ -t 0 ]` 為真且無 `--non-interactive`，回答「否」或直接 `Enter`（預設） | 以獨立模式（standalone）完成安裝 | **不寫入**任何跨工具串接欄位，亦不新增或改寫跨工具 MCP entry | 不得強迫輸入串接路徑；成功 exit `0` |
| **`--non-interactive` 或無 TTY ＋ 無串接旗標** | 傳入 `--non-interactive` 或 `[ ! -t 0 ]`，且未帶 `--link`／`--with-rag`／`--rag-db`／`--ac-*`（或帶 `--no-link`） | **絕不阻塞**；自動採獨立模式完成安裝 | **不寫入**任何跨工具串接欄位或 MCP 設定 | `</dev/null` 執行不卡死；成功 exit `0` |
| **`--non-interactive`（或無 TTY）＋ 帶串接旗標** | 傳入 `--non-interactive` 或 `[ ! -t 0 ]`，且明確帶 `--link` 或任一串接旗標 | **絕不阻塞**；採明確旗標並依第 5 節優先序補齊未指定預設值；若必要欄位無法解析則立即報錯 | 寫入對應串接欄位與 MCP 設定；重跑 sha256 不變 | 缺必要參數時立即以非 0 退出（exit `2`），不可等待 stdin |
| **`--status` / `--check`** | 唯讀查詢旗標 | **絕不阻塞、絕不修改任何目標檔**；回報串接欄位、MCP 狀態（`unchanged` / `missing` / `config-absent` / `conflict` / `unconfigured` / `cli`） | 唯讀，不寫入任何檔案 | 依狀態規範回傳退出碼（有衝突或未就緒依各工具既有規範回傳） |

---

## 4. 共用設定欄位

各工具間透過以下 6 個標準欄位交換串接組態（`workflow` 儲存於 `roles.conf`，其他工具於串接探測與寫入時同步對齊）：

| 欄位名稱 | 意義 | 典型預設／格式 |
|---|---|---|
| `rag_harness_root` | `rag-harness` repository 根目錄絕對路徑 | 候選 repo 偵測（如 `<playground>/rag-harness`） |
| `rag_db_path` | RAG SQLite 索引資料庫絕對路徑 | `~/.local/share/rag-harness/rag.sqlite`（或 repo 既有索引路徑） |
| `ac_root` | `agent-context-mcp-server` repository 根目錄絕對路徑 | 候選 repo 偵測（如 `<playground>/project/agent-context-mcp-server`） |
| `ac_python` | 執行 `agent_context.cli` 之虛擬環境 Python 絕對路徑（禁止系統 Python） | `<ac_root>/.venv/bin/python` |
| `ac_config_dir` | `agent-context` 主設定目錄絕對路徑 | `<ac_root>/config` |
| `ac_local_config` | `agent-context` 本機覆寫 YAML 絕對路徑 | `~/.config/agent-context/sources.local.yaml` |

---

## 5. 預設值解析優先序

啟用串接時，每個共用欄位必須嚴格依下列優先序（由高至低）解析預設值：

1. **明確旗標**：使用者於本次指令列顯式傳入的參數（如 `--rag-db`、`--ac-root`、`--ac-python`、`--ac-config-dir`、`--ac-local-config`）。
2. **`roles.conf`**：既有 `workflow` 設定檔（`~/.config/workflow/roles.conf`、`$WORKFLOW_CONFIG`、`--config` 指定檔，或 `<project>/.workflow/roles.conf`）中已紀錄之欄位值。
3. **既有 MCP 設定**：本機已存在之 agent MCP 設定檔（如 Claude `~/.claude.json`、Codex `~/.codex/config.toml`、Gemini / Antigravity `~/.gemini/antigravity/mcp_config.json` 等）中對應 server entry（`command`、`args` 內的 `--config-dir` / `--local-config`、`env.PYTHONPATH` 或 `rag-harness` 參數）反推取得之有效設定。
4. **候選路徑探測**：依序檢查本機標準路徑與同層／`project/` 候選位置：
   - `~/.local/share/rag-harness/rag.sqlite`
   - `~/.config/agent-context/sources.local.yaml`
   - 同層或 `project/` 下候選 repo（包含但不限於 `<parent>/rag-harness`、`<parent>/agent-context-mcp-server`、`<parent>/project/agent-context-mcp-server`、`~/rag-harness`、`~/project/agent-context-mcp-server`、`/Users/eason/playground/rag-harness`、`/Users/eason/playground/project/agent-context-mcp-server`）
   - 若偵測到 `ac_root`，優先檢查 `<ac_root>/.venv/bin/python` 作為 `ac_python` 候選（不得選用 `/usr/bin/python*` 等系統 Python）。
5. **手動輸入**：
   - **互動模式**：以上述 1–4 步取得之值作為提示預設值（按 `Enter` 沿用，輸入新值則覆寫）。
   - **非互動模式**：不得阻塞等待輸入；若必填欄位經 1–4 步仍為空且無合法預設值，必須明確輸出錯誤至 stderr 並以非 0 退出。

---

## 6. MCP 等價規則與寫入權責

### 6.1 嚴格等價界定（禁止以放寬比對掩蓋衝突）
比對既有 MCP server entry 與預期設定時，**僅允許對路徑字串進行正規化**，且依欄位性質區分如下：
- **一般路徑欄位**（`ac_root`、`ac_config_dir`、`ac_local_config`、`PYTHONPATH`、`rag_harness_root`、`rag_db_path`、`rag_mcp.py` 等）：使用 `realpath` 解析符號連結並消去 `.` / `..` 區段，並移除多餘尾端斜線（`/`）。
- **`ac_python`（`command`／虛擬環境 Python 直譯器）**：**禁止**使用 `realpath` 解析直譯器檔案本身的符號連結，以避免不同虛擬環境（例如 `<repoA>/.venv/bin/python` 與 `<repoB>/.venv/bin/python`）因指向同一支底層系統／Homebrew Python 而被誤判為等價。對 `ac_python` 僅允許純詞法層級的 `normpath`（消去 `.` / `..` 區段與移除冗餘／尾端斜線 `/`）；任何不同的虛擬環境路徑（即使底層為同一 Python binary）**必須一律判為 `conflict`**。

經上述路徑正規化後，僅當以下所有欄位**逐一完全相等**時，方判定為等價（`unchanged`）：
- `command`（Python 直譯器路徑）
- `args`（完整參數陣列與順序，含 `--config-dir`、`--local-config`、`rag_mcp.py` / `--db` 等）
- `env`（含 `PYTHONPATH` 等環境變數鍵值對）

下列任何差異 **必須一律判為 `conflict` 並拒絕靜默寫入**（除非使用者顯式傳入 `--backup` 授權覆寫並建立備份）：
- 不同的 Python 直譯器（`command` / `ac_python` 不同）
- 不同的 `--config-dir`（`ac_config_dir` 不同）
- 不同的 `--local-config`（`ac_local_config` 不同）
- 不同的 `PYTHONPATH`（`env.PYTHONPATH` 不同）
- 不同的 `rag_db_path` 或 `rag_mcp.py` 路徑

> **嚴禁條款**：任何 repo 均不得以「只比對 server 名稱」或「忽略 `args` / `env` 差異」的方式放寬比對來掩蓋真實設定衝突。

### 6.2 雙向安裝順序與收斂權責
無論使用者先安裝哪一個工具，各安裝腳本均須透過讀取既有 `roles.conf` 與既有 MCP 設定（第 5 節第 2、3 順位）實現雙向零衝突收斂：

1. **順序 A：先安裝 `agent-context`（或 `rag-harness`），再安裝 `workflow`**
   - 前置工具先將真實的 `ac_python`、`ac_root`、`ac_config_dir`、`ac_local_config`（或 `rag_db_path`）寫入其本機設定與 MCP 設定檔。
   - 後續執行 `workflow/install.sh` 並選擇串接（互動選「是」或帶 `--link`）時，必須從既有 MCP 設定／`sources.local.yaml`／`rag.sqlite` 讀取完全相同的參數作為預設值並寫入 `roles.conf`，產出路徑正規化後完全一致的 MCP entry。
   - 結果：`workflow/install.sh --status` 與 `agent-context/install.sh --status` 皆回報零衝突（無 `ac-mcp=conflict`）。

2. **順序 B：先安裝 `workflow`，再安裝 `agent-context`（或 `rag-harness`）**
   - `workflow/install.sh` 先將串接參數寫入 `roles.conf` 與 MCP 設定檔。
   - 後續執行 `agent-context/install.sh`（或 `rag-harness/install.sh`）並選擇串接時，必須先讀取既有 `roles.conf` 與既有 MCP 設定作為預設值，確保產出的 `command`、`--config-dir`、`--local-config` 與 `PYTHONPATH` 與 `workflow` 所寫入者完全一致。
   - 結果：雙方設定與 MCP entry 收斂為等價，不產生 `conflict`，且重跑前後目標檔案 sha256 不變。

---

## 7. 冪等判定與測試隔離規範

### 7.1 冪等判定標準
- 以 SHA-256（macOS `shasum -a 256`）檢驗目標設定檔（`roles.conf`、各 agent MCP 設定檔、`sources.local.yaml` 等）。
- **通過條件**：在相同參數或直接按預設確認重跑安裝腳本前後，所有受影響目標設定檔的 SHA-256 雜湊值必須**完全相同**，且不得產生多餘 `.bak.*` 備份檔。

### 7.2 測試隔離規範
- 所有自動化測試必須使用隔離 `HOME`，位置一律建立於 `./.scratch/<task-name>/` 下，**嚴禁寫入 `/tmp` 或修改真實 `$HOME`**。
- 互動式測試應使用 PTY 工具（如 `tests/helpers/pty-run.sh`）確認 `[ -t 0 ]` 為真並精準送入多行回答；無 TTY 測試應使用 `--no-tty`（`</dev/null`）並搭配硬性逾時保護（逾時回傳 `124`）。
- 所有 Shell 腳本必須相容 macOS 內建 `/bin/bash` 3.2（禁止 `declare -A`、`mapfile`、`${var,,}`）。
