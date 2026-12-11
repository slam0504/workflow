# 驗收規格：Windows Git Bash P0 相容性改造

- 主題：修正 `workflow` 共用安裝層、調度層與測試輔助在 Windows（Git Bash／MSYS2）環境的 P0 阻礙（Junction 連結、`stdin` 提示傳遞、`CRLF` 與磁碟機路徑相容、`python` 偵測與唯讀物件清理），同時維持 macOS／Linux 既有行為完全通過
- ID 前綴：WINP0

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | WINP0_S01、WINP0_S02、WINP0_S03、WINP0_S04、WINP0_S05 |
| 輸入邊界值 | 適用 | WINP0_S02_2（12,000 字元含中文與逾千換行及 `--continue` 字樣）、WINP0_S03_1（`CRLF` 設定檔）、WINP0_S03_3（`C:\Gas` 與 `C:/Gas` 路徑） |
| 無效輸入 | 適用 | WINP0_S02_3（保留既有不可寫／續接旗標護欄 exit 4）、WINP0_S03_2（`CRLF` 設定檔內含非法 `$` 或反引號仍拒 exit 2）、WINP0_S04_2（無可用 Python 時回傳非 0） |
| 權限不足 | 適用 | WINP0_S01_1（Windows 下以不需系統管理員權限的 Directory Junction 取代原生 symlink，避免退化深複製）、WINP0_S05_1（解除 Windows 唯讀 `.git/objects` 屬性再刪除） |
| 外部相依失敗 | 適用 | WINP0_S04_1（環境無 `python3` 僅有 `python` 時自動回退）、WINP0_S04_2（完全無 Python 3.9+ 時失敗報錯） |
| 重複或併發操作 | 適用 | WINP0_S01_2（重複安裝與 `--status` 冪等性，及卸載不刪除來源目錄內容） |
| 狀態轉換 | 適用 | WINP0_S01_2（missing → installed ok → uninstalled missing，來源目錄完整保留） |
| 真實入口路徑 | 適用 | WINP0_S01_2（`install.sh`／`uninstall.sh`／已安裝路徑 `invoke-planner.sh --dry-run`）、WINP0_S02_1（`lib/wf-dispatch.sh`）、WINP0_S05_2（macOS 與 GCP Windows 實機端到端驗收） |

## 人工例外申請

無。

## 索取清單

| 要什麼 | 格式 | 為什麼無法模擬 | 用在哪些案例 | 提供方式（環境變數名稱或機密設定位置） |
|---|---|---|---|---|
| GCP Windows Server 2022 實測機（`wf-win-2022`） | 專案 `wf-win-test-20261211`、`asia-east1-b`，經 IAP SSH 連線 | Windows `cmd.exe` `.cmd` 批次參數截斷、NTFS `mklink /J` Junction 行為與 NTFS 唯讀 `.git/objects` `WinError 5` 僅能於真實 Windows 核心重現 | WINP0_S05_2 | 本機已登入 `gcloud` CLI 搭配環境變數 `WINP0_GCP_PROJECT`（預設 `wf-win-test-20261211`）與 `WINP0_GCP_VM`（預設 `wf-win-2022`），測試可選跳過或實機執行 |

## WINP0_S01 安裝器 Windows Junction 與安全卸載

```gherkin
Scenario: 在 Windows Git Bash 環境下安裝與卸載 skill 連結不退化為深複製
  Given 位於目標 repo 的 install.sh、uninstall.sh 與 lib/installer-lib.sh
  When 在 Windows（MSYS2／Git Bash）或模擬 Windows 連結模式執行安裝、狀態檢查、呼叫已安裝入口腳本與卸載
  Then 建立 Directory Junction 取代深複製、--status 回報 ok、從安裝路徑執行 invoke-planner.sh --dry-run 正確找到共用程式庫，且 uninstall.sh --yes 僅移除連結不刪來源目錄；POSIX 環境維持既有 ln -s
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WINP0_S01_1 | 連結抽象函式在 Windows 偵測模式呼叫 `mklink /J`、POSIX 模式維持 `ln -s` | 透過 `_wf_is_windows` 判定為 Windows 時，連結建立函式呼叫 `cmd //c mklink /J`（並將目標／來源路徑轉為 Windows 路徑格式）；非 Windows 維持 `ln -s`，結束碼皆為 `0` | 正常 | 新增 | unit | fake（於獨立子行程覆寫平台偵測與記錄 `cmd` 呼叫參數之 stub 驗證命令組裝） |
| WINP0_S01_2 | 安裝後 `--status` 回報 `ok`、已安裝路徑可呼叫 `invoke-planner.sh --dry-run`，且 `uninstall.sh --yes` 不刪除來源檔 | 執行 `install.sh` 後再執行 `install.sh --status` 全部 skill 顯示 `ok`（不含 `conflict-file`）、從已安裝路徑執行 `invoke-planner.sh --dry-run` 結束碼 `0`；執行 `uninstall.sh --yes` 後連結移除且原 repo `skill/SKILL.md` 仍完整存在 | 入口 | 新增 | integration | fake（以暫存 `--home` 執行真實 `install.sh`、`invoke-planner.sh`、`uninstall.sh`） |

## WINP0_S02 調度器透過 `stdin` 傳遞長多行提示詞

```gherkin
Scenario: lib/wf-dispatch.sh 改以 stdin 傳遞提示詞避免 Windows .cmd 換行與長度截斷
  Given 已設定可執行唯讀外部 CLI（stdout 模式與 file 模式）
  When 呼叫 lib/wf-dispatch.sh 傳入含中文、多行換行、超過 12,000 字元與類旗標字樣的提示檔
  Then CLI 從 stdin 收到完整未截斷的提示內容且不含命令列位置參數 -- <prompt>，同時既有的不可寫與續接旗標護欄仍以 exit 4 阻斷
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WINP0_S02_1 | `stdout` 模式（`claude`）與 `file` 模式（`codex`）均改以 `stdin` 傳遞提示詞（含 RAG guidance） | 兩模式呼叫外部 CLI 時不再附加 `-- "$PROMPT_TEXT"` 位置參數，mock CLI 從 `stdin` 讀得之內容與提示檔（含啟用 RAG 時附加之 guidance）逐位元組一致，結束碼 `0` | 入口 | 新增 | integration | fake（於暫存目錄建立記錄 `argv` 與 `stdin` 之 mock `claude`／`codex` 執行 `lib/wf-dispatch.sh`） |
| WINP0_S02_2 | 超過 12,000 字元、含中文、逾 1,500 換行及行首 `--continue` 字樣的長提示完整送達 | 傳入 >12,000 字元多行 UTF-8 提示檔（內含 `--continue`、`--write` 等字串）時，CLI 從 `stdin` 收到完整長度與換行數、未觸發錯誤或誤判為 CLI 旗標，結束碼 `0` | 邊界 | 新增 | integration | fake（產生 12,000+ 字元多行 UTF-8 提示檔經 `lib/wf-dispatch.sh` 送至 mock CLI 驗證位元組數與換行數） |
| WINP0_S02_3 | 防續接與唯讀命令護欄於 `stdin` 改造後仍維持阻斷 | 若 adapter 回傳含 `--resume`、`--continue`、`-c` 或可寫旗標之命令，`lib/wf-dispatch.sh` 仍回傳結束碼 `4` 並中止執行 | 錯誤 | 既有 | integration | fake（以惡意 adapter fixture 驗證護欄回傳 exit 4） |

## WINP0_S03 `roles.conf` `CRLF` 容錯與 Windows 路徑正規化

```gherkin
Scenario: 設定檔驗證容忍 CRLF 換行且入口腳本正確正規化 Windows 磁碟機路徑
  Given roles.conf 可能以 Windows CRLF 儲存，且呼叫端可能傳入 C:\Gas 或 C:/Gas 形式路徑
  When 執行 wf_cfg_validate、wf_config_state、wf_norm_path 與 invoke-planner.sh --dry-run
  Then 合法 CRLF roles.conf 驗證通過且不誤報 conflict-file，含注入字元仍以 exit 2 拒絕，且 C:\Gas 與 C:/Gas 均正確正規化不誤拼為相對路徑
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WINP0_S03_1 | 合法 `roles.conf` 轉存為 `CRLF`（`\r\n`）後驗證與狀態比對皆通過 | `wf_cfg_validate` 回傳結束碼 `0`；`wf_config_state` 比對相同內容之 `CRLF` 設定檔回傳 `ok`（非 `conflict-file`） | 邊界 | 新增 | unit | fake（產生標準 `roles.conf` 並將 `\n` 轉為 `\r\n` 後呼叫 `wf_cfg_validate` 與 `wf_config_state`） |
| WINP0_S03_2 | `CRLF` 設定檔中夾帶非法 `$` 或反引號仍被拒絕 | 含 `$(id)` 或反引號之 `CRLF` `roles.conf` 經 `wf_cfg_validate` 驗證仍回傳結束碼 `2` 且 stderr 含 `unsafe character` | 錯誤 | 新增 | unit | fake（建立含命令替換字元之 `CRLF` 設定檔呼叫 `wf_cfg_validate`） |
| WINP0_S03_3 | Windows 磁碟機路徑正規化（`C:\Gas`、`C:/Gas/sub`、`repo_root=C:/Gas/workflow`） | `wf_norm_path 'C:\Gas\sub'` 與 `wf_norm_path 'C:/Gas/sub'` 皆正規化為 `/c/Gas/sub`；`wf_cfg_validate` 接受 `repo_root=/c/Gas/workflow` 與 `repo_root=C:/Gas/workflow`；`invoke-planner.sh --dry-run` 傳入 Windows 形式路徑時不再誤拼成 `${PWD}/C:/...` | 邊界 | 新增 | integration | fake（子行程呼叫 `wf_norm_path`、`wf_cfg_validate` 與 `invoke-planner.sh --dry-run` 檢查輸出與退出碼） |

## WINP0_S04 跨平台 `python` 偵測（`wf_python_bin`）

```gherkin
Scenario: 環境缺少 python3 指令時自動回退至可用之 Python 3.9+ 執行檔
  Given lib/workflow-common.sh 提供 wf_python_bin 函式並供 lib/wf-dispatch.sh、lib/rag-mcp-config.sh 與 tests/run-all.sh 呼叫
  When PATH 中僅有 python 而無 python3（或 python3 為失敗空殼），或完全沒有可用 Python
  Then 僅有 python 時回傳可用的 python 路徑且結束碼 0；完全缺少可用 Python 3.9+ 時回傳非 0 並輸出明確錯誤
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WINP0_S04_1 | `PATH` 中沒有 `python3`（或 `python3` 執行失敗如 MS Store 空殼）但有可用 `python` 時成功回退 | `wf_python_bin` 跳過不可用 `python3`、回傳指向可用 Python 3.9+ 的 `python` 指令路徑且結束碼 `0` | 邊界 | 新增 | unit | fake（建立隔離 `PATH` 目錄，內含回傳 exit 9009 的假 `python3` 與指向真實 Python 3 之 `python` wrapper） |
| WINP0_S04_2 | `PATH` 中無任何可用 Python 3.9+ 時回傳非 0 | 隔離 `PATH` 內無 `python3`／`python`／`py`（或僅有回報 3.8 之 stub）時，`wf_python_bin` 回傳非 `0` 且 stderr 輸出錯誤訊息 | 錯誤 | 新增 | unit | fake（建立無可用 Python 3.9+ 之隔離 `PATH` 目錄呼叫 `wf_python_bin`） |

## WINP0_S05 Windows 唯讀物件清理修復與雙平台全套件實測

```gherkin
Scenario: bdd-acceptance 測試輔助可安全清理唯讀 Git 物件，且 macOS 與 Windows 實機全數通過
  Given bdd-acceptance/tools/tests/helpers.py 與完整 P0 改造程式碼
  When 執行 remove_loose_object 刪除唯讀權限物件、於 macOS 執行 tests/run-all.sh，並於 Windows Server 2022 實機驗證 P0 全項與 267 項 BDD 測試
  Then remove_loose_object 先解除唯讀屬性再刪除成功、macOS tests/run-all.sh 全數通過，且 Windows 實機通過 Junction 安裝／12,000 字 .cmd stdin／CRLF 與路徑／267 項 BDD 測試
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| WINP0_S05_1 | `helpers.py` `remove_loose_object` 刪除 `0o444` 唯讀 loose object 不觸發權限錯誤 | 建立權限設為 `0o444` 的 loose object 並呼叫 `remove_loose_object` 時，檔案成功刪除且不拋出 `PermissionError` | 權限 | 新增 | unit | fake（於暫存 Git repo 建立唯讀 loose object 呼叫 `FixtureProject.remove_loose_object`） |
| WINP0_S05_2 | 雙平台端到端實測：macOS `tests/run-all.sh` 全綠＋GCP Windows Server 2022（`wf-win-2022`）實機通過 P0 全項與 267 項 BDD 單元測試 | macOS 本機 `/bin/bash tests/run-all.sh` 結束碼 `0`；於 `wf-win-2022` 實機 Git Bash 驗證 `install.sh`（Junction）＋`--status` 全 `ok`＋已安裝 `invoke-planner.sh --dry-run` `exit 0`＋12,000 字多行 `.cmd` `stdin` 零截斷＋`CRLF` `roles.conf` 驗證 `exit 0`＋`python -m unittest discover -s bdd-acceptance/tools/tests` **267／267 全通過** | 入口 | 新增 | integration | sandbox（使用已授權建立之 GCP 獨立測試機 `wf-win-2022` 經 IAP SSH 實機執行驗證，並記錄實測輸出） |
