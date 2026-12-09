# 驗收規格：CLI 指令說明與安裝導引多語系（i18n）

- 主題：依系統語言環境決定主要 CLI `--help`／用法說明與 `install.sh` 互動導引語言，內建繁體中文（`zh-TW`）與英文（`en`，fallback），支援外部語系目錄擴充並更新 `README.md`
- ID 前綴：I18N

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | I18N_S01、I18N_S02、I18N_S03、I18N_S04、I18N_S05 |
| 輸入邊界值 | 適用 | I18N_S01_2（地區變體 `zh_HK`/`zh-Hant`/`zh`）、I18N_S01_3（`C`/`POSIX`/空值回退 `en`）、I18N_S02_2（翻譯缺失鍵回退 `en`） |
| 無效輸入 | 適用 | I18N_S01_4（未知語系回退 `en`）、I18N_S02_3（路徑穿越／非法字元語系拒絕載入並回退 `en`）、I18N_S03_3（CLI 未知選項寫 stderr 並 exit 1） |
| 權限不足 | 不適用 | 語系偵測與翻譯查詢為唯讀操作，不涉及帳號權限或寫入系統受限路徑 |
| 外部相依失敗 | 適用 | I18N_S02_2（語系檔缺失指定鍵時安全回退 `en`）、I18N_S05_1（自訂 `WORKFLOW_LOCALES_DIR` 僅實作部分鍵時其餘回退 `en`） |
| 重複或併發操作 | 不適用 | CLI `--help` 與語系解析為無狀態純查詢，無共享可變狀態 |
| 狀態轉換 | 不適用 | 語系判定於單次程序啟動時決定，無跨步驟狀態機 |
| 真實入口路徑 | 適用 | I18N_S03_1、I18N_S03_2、I18N_S03_3、I18N_S04_1、I18N_S04_2 以 `/bin/bash` 真實執行各 CLI 腳本 |

## 人工例外申請

無。

## 索取清單

無。

## I18N_S01 語系偵測與優先序

```gherkin
Scenario: 依環境變數優先序判定 CLI 輸出語系
  Given 使用者環境可能設定 WORKFLOW_LANG、LC_ALL、LC_MESSAGES、LANG
  When 呼叫 lib/i18n.sh 的 wf_detect_lang 解析語系
  Then 依 WORKFLOW_LANG > LC_ALL > LC_MESSAGES > LANG 優先序回傳正規化語系代碼，無法辨識時回退 en
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| I18N_S01_1 | 依優先序解析 `WORKFLOW_LANG` > `LC_ALL` > `LC_MESSAGES` > `LANG` | 較高優先序變數覆寫較低優先序變數（如 `LANG=en_US.UTF-8` 搭配 `WORKFLOW_LANG=zh-TW` 回傳 `zh-TW`；`LANG=zh_TW.UTF-8` 搭配 `LC_ALL=en_US.UTF-8` 回傳 `en`；`LANG=zh_TW.UTF-8` 搭配 `LC_MESSAGES=en_US.UTF-8` 回傳 `en`） | 正常 | 新增 | unit | fake（以獨立子行程設定環境變數呼叫 `/bin/bash` source `lib/i18n.sh`） |
| I18N_S01_2 | 繁體中文與中文地區代碼正規化 | `zh_TW.UTF-8`、`zh_HK.UTF-8`、`zh_MO`、`zh-Hant`、`zh-TW`、`zh` 皆解析為 `zh-TW` | 邊界 | 新增 | unit | fake（以獨立子行程設定環境變數呼叫 `wf_detect_lang`） |
| I18N_S01_3 | `en`、`C`、`POSIX` 與全空環境變數回退 `en` | `en_US.UTF-8`、`C`、`C.UTF-8`、`POSIX` 與四個環境變數皆未設定時均回傳 `en` | 邊界 | 新增 | unit | fake（以清空語系變數的子行程呼叫 `wf_detect_lang`） |
| I18N_S01_4 | 未內建的未知語系代碼回退 `en` | 設定 `WORKFLOW_LANG=fr_FR.UTF-8`（且 `locales/` 無 `fr` 檔）時解析為 `en`（不報錯、結束碼 0） | 錯誤 | 新增 | unit | fake（以獨立子行程設定 `WORKFLOW_LANG=fr_FR.UTF-8` 呼叫 `wf_detect_lang`） |

## I18N_S02 翻譯查詢、缺失鍵回退與安全護欄

```gherkin
Scenario: 依解析語系載入翻譯目錄並安全處理缺失鍵與非法語系值
  Given 專案提供 lib/i18n.sh 與 locales/en.sh、locales/zh-TW.sh
  When 查詢翻譯鍵、帶入 printf 佔位參數或提供非法語系字串
  Then 正常回傳對應語系文字、缺失鍵回退英文，且含路徑穿越或殼層字元的語系值一律拒絕載入外部檔案並回退 en
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| I18N_S02_1 | `wf_msg` 正常查詢與 `%s` 參數格式化 | 在 `zh-TW` 與 `en` 下查詢同一翻譯鍵並傳入參數，分別輸出對應語系且正確帶入參數的文字 | 正常 | 新增 | unit | fake（子行程 source `lib/i18n.sh` 呼叫 `wf_msg`） |
| I18N_S02_2 | 目標語系缺少翻譯鍵時自動回退 `en` | 使用僅定義部分鍵的自訂暫存語系檔，查詢未定義鍵時輸出 `locales/en.sh` 對應英文內容且不報錯 | 邊界 | 新增 | unit | fake（於暫存目錄建立部分翻譯語系檔並設 `WORKFLOW_LOCALES_DIR`） |
| I18N_S02_3 | 語系環境變數含路徑穿越或特殊字元時拒絕載入外部檔案 | 設定 `WORKFLOW_LANG=../evil`、`WORKFLOW_LANG=/tmp/evil`、`WORKFLOW_LANG=zh;id` 等值時，不執行任何外部腳本、安全回退 `en` 且結束碼 0 | 錯誤 | 新增 | unit | fake（於暫存目錄建立含 marker 寫檔指令的惡意 `.sh` 檔，驗證該檔未被執行且回傳 `en`） |

## I18N_S03 八支主要 CLI 的 `--help` 與用法說明多語系

```gherkin
Scenario: 主要 CLI 工具依系統語言顯示對應語系的 --help 說明
  Given 八支主要 CLI 腳本（install.sh、uninstall.sh、wf-dispatch.sh、invoke-reviewer.sh、invoke-planner.sh、invoke-auditor.sh、check-agent-neutrality.sh、doc-size-gate.sh）
  When 分別於 zh-TW 與 en 環境執行 --help 或傳入未知選項
  Then --help 於 stdout 輸出對應語系說明並保留所有旗標名稱且結束碼 0；未知選項將對應語系用法寫至 stderr 並以非 0 結束
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| I18N_S03_1 | 八支主要 CLI 於 `WORKFLOW_LANG=zh-TW` 執行 `--help` | 全部 8 支腳本皆以結束碼 `0` 結束、stdout 輸出繁體中文說明（含中文字詞如 `用法`／`選項`）且保留各腳本核心 CLI 旗標名稱（如 `--agents`、`--yes`、`--role`、`--workdir`、`--mode`、`--ci`） | 入口 | 新增 | integration | fake（以 `/bin/bash` subprocess 設定 `WORKFLOW_LANG=zh-TW` 逐一呼叫 8 支 CLI `--help`） |
| I18N_S03_2 | 八支主要 CLI 於 `WORKFLOW_LANG=en` 執行 `--help` | 全部 8 支腳本皆以結束碼 `0` 結束、stdout 輸出英文說明（含 `Usage:`）且保留核心 CLI 旗標名稱，無繁中殘留 | 入口 | 新增 | integration | fake（以 `/bin/bash` subprocess 設定 `WORKFLOW_LANG=en` 逐一呼叫 8 支 CLI `--help`） |
| I18N_S03_3 | CLI 收到未知選項時於 stderr 輸出對應語系用法並回傳非 0 | 以 `install.sh --unknown-opt`、`uninstall.sh --unknown-opt` 與 `wf-dispatch.sh --unknown-opt` 於 `WORKFLOW_LANG=zh-TW` 執行，皆回傳非 `0` 且 stderr 含繁中用法說明 | 錯誤 | 新增 | integration | fake（以 `/bin/bash` subprocess 傳入 `--unknown-opt` 驗證 stderr 與結束碼） |

## I18N_S04 `install.sh` 互動導引多語系與機器欄位相容

```gherkin
Scenario: install.sh 互動安裝導引隨系統語言切換且不破壞機器解析輸出
  Given 隔離的暫存 HOME 目錄
  When 透過 stdin 執行 install.sh 互動安裝（含單一 Agent 模式）並檢視 --dry-run 與 --status
  Then 互動提示依語系顯示繁體中文或英文，且設定檔寫入、symlink 建立與既有機器解析狀態欄位維持相容
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| I18N_S04_1 | `LANG=zh_TW.UTF-8` 下執行 `install.sh` 互動安裝（單一 Agent） | 互動過程於 stdout 顯示繁體中文提示（含可用 Agent 清單標題、選擇提示、預設角色分配、單一 Agent 獨立唯讀隔離提醒、Skill 選擇），以結束碼 `0` 完成並正確寫出 `roles.conf` 與 symlinks | 入口 | 新增 | integration | fake（以暫存 `--home` 與 stdin pipe 執行 `/bin/bash install.sh`，不觸碰真實 `$HOME`） |
| I18N_S04_2 | `LANG=zh_TW.UTF-8` 搭配 `WORKFLOW_LANG=en` 執行互動安裝，且 `zh-TW` 下機器解析欄位與舊版 wrapper 維持相容 | `WORKFLOW_LANG=en` 覆寫下互動提示顯示英文；於 `WORKFLOW_LANG=zh-TW` 執行 `install.sh --dry-run`、`install.sh --status`、`uninstall.sh --dry-run` 時仍保留 `[DRY-RUN]`、`ok`、`with --yes` 等既有機器檢核關鍵字 | 入口 | 既有 | integration | fake（以暫存 `--home` 執行 `install.sh` 與 `uninstall.sh` 驗證輸出與檔案） |

## I18N_S05 語系目錄擴充與 README 文件同步

```gherkin
Scenario: 新增外部語系檔即可無痛擴充語言，且 README 完整記錄 i18n 使用與擴充方式
  Given 開發者依規範新增 locales/<lang>.sh 並查閱根目錄 README.md
  When 指定自訂 WORKFLOW_LOCALES_DIR 與對應 WORKFLOW_LANG，並檢查 README.md 內容與中立性門禁
  Then 新語系不需改動核心程式碼即可生效、未翻譯鍵回退 en，且 README.md 清楚說明語系優先序、內建語系與擴充步驟並通過 Agent 中立性檢查
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| I18N_S05_1 | 以 `WORKFLOW_LOCALES_DIR` 載入自訂 `ja.sh` 語系檔 | 設定 `WORKFLOW_LOCALES_DIR=<tmpdir>` 與 `WORKFLOW_LANG=ja` 時，已翻譯鍵輸出日文、未翻譯鍵自動回退 `en`，且 `install.sh --help` 可直接套用該自訂語系 | 正常 | 新增 | integration | fake（於暫存目錄建立 `ja.sh` 並呼叫 `lib/i18n.sh` 與 `install.sh --help`） |
| I18N_S05_2 | `README.md` 記錄 CLI i18n 規範並通過中立性門禁 | `README.md` 包含 `WORKFLOW_LANG`、`LC_ALL`、`LC_MESSAGES`、`LANG`、`zh-TW`、`locales/` 擴充說明，且 `workflow-qa/check-agent-neutrality.sh --ci` 結束碼 `0` | 正常 | 新增 | integration | fake（讀取 repo 內 `README.md` 並執行 `check-agent-neutrality.sh --ci`） |
