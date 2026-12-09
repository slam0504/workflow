# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 14 個（規格共 14 個案例，核准例外 0 個）：通過 14 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 python3 bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern test_cli_i18n_bdd.py tests
- 開始：2026-12-09T21:09:18.526+08:00
- 結束：2026-12-09T21:09:21.573+08:00
- 測試指令結束碼：0
- HEAD：ef8e473a5a6445f141aa84e5205f15478f0b226c
- 規格：docs/acceptance/cli-i18n.md
- 規格雜湊：a4812f813fdfe1657ed80276bf9736375d3d8350
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：e51f3325bf662f9a2199145ea9eca1ab5c89b46d
- ac_trace.py 所在 commit：ef8e473a5a6445f141aa84e5205f15478f0b226c
- ac_trace.py 位於受測工作目錄之外：否
- 執行型態：當時執行
- 執行目錄：/Users/eason/playground/workflow/.scratch/ac-runs/5103281b

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd 不是 HEAD 的祖先；經 squash commit ef8e473a5a6445f141aa84e5205f15478f0b226c（Phase cli-i18n-p1、Reviewed-SHA 9395f2b46514fc984dceacb8e7ffb6fb7b2a10fb）追溯，測試檔在 Reviewed-SHA 與 HEAD 相同

### 以 fake 通過

- I18N_S01_1｜通過｜預期：較高優先序變數覆寫較低優先序變數（如 `LANG=en_US.UTF-8` 搭配 `WORKFLOW_LANG=zh-TW` 回傳 `zh-TW`；`LANG=zh_TW.UTF-8` 搭配 `LC_ALL=en_US.UTF-8` 回傳 `en`；`LANG=zh_TW.UTF-8` 搭配 `LC_MESSAGES=en_US.UTF-8` 回傳 `en`）｜關鍵斷言：tests/test_cli_i18n_bdd.py:149 # AC-ASSERT: I18N_S01_1 wf_detect_lang respects WORKFLOW_LANG > LC_ALL > LC_MESSAGES > LANG priority｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S01_1_lang_detection_priority｜AssertionError｜1 != 0 : env={'LANG': 'en_US.UTF-8', 'LC_MESSAGES': 'en_US.UTF-8', 'LC_ALL': 'en_US.UTF-8', 'WORKFLOW_LANG': 'zh-TW'}: /bin/bash: /private/tmp/workflow-cli-i18n…
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S01_1_lang_detection_priority｜tests/test_cli_i18n_bdd.py:110｜通過｜資料模式：fake
- I18N_S01_2｜通過｜預期：`zh_TW.UTF-8`、`zh_HK.UTF-8`、`zh_MO`、`zh-Hant`、`zh-TW`、`zh` 皆解析為 `zh-TW`｜關鍵斷言：tests/test_cli_i18n_bdd.py:166 # AC-ASSERT: I18N_S01_2 zh variants normalize to zh-TW｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S01_2_zh_tw_variant_normalization｜AssertionError｜1 != 0 : lang=zh_TW.UTF-8: /bin/bash: /private/tmp/workflow-cli-i18n-p1-v2/lib/i18n.sh: No such file or directory
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S01_2_zh_tw_variant_normalization｜tests/test_cli_i18n_bdd.py:152｜通過｜資料模式：fake
- I18N_S01_3｜通過｜預期：`en_US.UTF-8`、`C`、`C.UTF-8`、`POSIX` 與四個環境變數皆未設定時均回傳 `en`｜關鍵斷言：tests/test_cli_i18n_bdd.py:189 # AC-ASSERT: I18N_S01_3 en, C, POSIX, and empty locale env fall back to en｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S01_3_en_c_posix_empty_fallback｜AssertionError｜1 != 0 : env={'LANG': 'en_US.UTF-8'}: /bin/bash: /private/tmp/workflow-cli-i18n-p1-v2/lib/i18n.sh: No such file or directory
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S01_3_en_c_posix_empty_fallback｜tests/test_cli_i18n_bdd.py:169｜通過｜資料模式：fake
- I18N_S01_4｜通過｜預期：設定 `WORKFLOW_LANG=fr_FR.UTF-8`（且 `locales/` 無 `fr` 檔）時解析為 `en`（不報錯、結束碼 0）｜關鍵斷言：tests/test_cli_i18n_bdd.py:204 # AC-ASSERT: I18N_S01_4 unknown locale fr_FR.UTF-8 safely falls back to en｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S01_4_unknown_locale_fallback｜AssertionError｜1 != 0 : /bin/bash: /private/tmp/workflow-cli-i18n-p1-v2/lib/i18n.sh: No such file or directory
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S01_4_unknown_locale_fallback｜tests/test_cli_i18n_bdd.py:192｜通過｜資料模式：fake
- I18N_S02_1｜通過｜預期：在 `zh-TW` 與 `en` 下查詢同一翻譯鍵並傳入參數，分別輸出對應語系且正確帶入參數的文字｜關鍵斷言：tests/test_cli_i18n_bdd.py:219 # AC-ASSERT: I18N_S02_1 zh-TW wf_msg formats placeholder and wf_msgln adds trailing newline｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S02_1_wf_msg_formatting_and_locales｜AssertionError｜1 != 0 : /bin/bash: /private/tmp/workflow-cli-i18n-p1-v2/lib/i18n.sh: No such file or directory
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S02_1_wf_msg_formatting_and_locales｜tests/test_cli_i18n_bdd.py:207｜通過｜資料模式：fake
- I18N_S02_2｜通過｜預期：使用僅定義部分鍵的自訂暫存語系檔，查詢未定義鍵時輸出 `locales/en.sh` 對應英文內容且不報錯｜關鍵斷言：tests/test_cli_i18n_bdd.py:253 # AC-ASSERT: I18N_S02_2 missing key in active locale falls back to en without error｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S02_2_missing_key_fallback_to_en｜AssertionError｜1 != 0 : /bin/bash: /private/tmp/workflow-cli-i18n-p1-v2/lib/i18n.sh: No such file or directory
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S02_2_missing_key_fallback_to_en｜tests/test_cli_i18n_bdd.py:230｜通過｜資料模式：fake
- I18N_S02_3｜通過｜預期：設定 `WORKFLOW_LANG=../evil`、`WORKFLOW_LANG=/tmp/evil`、`WORKFLOW_LANG=zh;id` 等值時，不執行任何外部腳本、安全回退 `en` 且結束碼 0｜關鍵斷言：tests/test_cli_i18n_bdd.py:283 # AC-ASSERT: I18N_S02_3 unsafe locale is rejected without executing external file and falls back to en｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S02_3_unsafe_locale_rejected｜AssertionError｜1 != 0 : locale='../evil': /bin/bash: /private/tmp/workflow-cli-i18n-p1-v2/lib/i18n.sh: No such file or directory
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S02_3_unsafe_locale_rejected｜tests/test_cli_i18n_bdd.py:256｜通過｜資料模式：fake
- I18N_S03_1｜通過｜預期：全部 8 支腳本皆以結束碼 `0` 結束、stdout 輸出繁體中文說明（含中文字詞如 `用法`／`選項`）且保留各腳本核心 CLI 旗標名稱（如 `--agents`、`--yes`、`--role`、`--workdir`、`--mode`、`--ci`）｜關鍵斷言：tests/test_cli_i18n_bdd.py:297 # AC-ASSERT: I18N_S03_1 zh-TW --help outputs Traditional Chinese usage without English Usage header｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S03_1_cli_help_zh_tw｜AssertionError｜'用法' not found in 'Usage: /private/tmp/workflow-cli-i18n-p1-v2/install.sh [OPTIONS]\n\nOptions:\n --agents <csv> Comma-separated agent IDs (e.g. agy,claude,code…
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S03_1_cli_help_zh_tw｜tests/test_cli_i18n_bdd.py:287｜通過｜資料模式：fake
- I18N_S03_2｜通過｜預期：全部 8 支腳本皆以結束碼 `0` 結束、stdout 輸出英文說明（含 `Usage:`）且保留核心 CLI 旗標名稱，無繁中殘留｜關鍵斷言：tests/test_cli_i18n_bdd.py:313 # AC-ASSERT: I18N_S03_2 ambient LANG=zh_TW.UTF-8 activates zh-TW before WORKFLOW_LANG=en overrides it｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S03_2_cli_help_en｜AssertionError｜'用法' not found in 'Usage: /private/tmp/workflow-cli-i18n-p1-v2/install.sh [OPTIONS]\n\nOptions:\n --agents <csv> Comma-separated agent IDs (e.g. agy,claude,code…
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S03_2_cli_help_en｜tests/test_cli_i18n_bdd.py:303｜通過｜資料模式：fake
- I18N_S03_3｜通過｜預期：以 `install.sh --unknown-opt`、`uninstall.sh --unknown-opt` 與 `wf-dispatch.sh --unknown-opt` 於 `WORKFLOW_LANG=zh-TW` 執行，皆回傳非 `0` 且 stderr 含繁中用法說明｜關鍵斷言：tests/test_cli_i18n_bdd.py:340 # AC-ASSERT: I18N_S03_3 unknown option exits non-zero and writes localized usage to stderr｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S03_3_unknown_option_stderr_zh_tw｜AssertionError｜'用法' not found in 'Error: unknown option "--unknown-opt"\nUsage: /private/tmp/workflow-cli-i18n-p1-v2/install.sh [OPTIONS]\n\nOptions:\n --agents <csv> Comma-se…
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S03_3_unknown_option_stderr_zh_tw｜tests/test_cli_i18n_bdd.py:329｜通過｜資料模式：fake
- I18N_S04_1｜通過｜預期：互動過程於 stdout 顯示繁體中文提示（含可用 Agent 清單標題、選擇提示、預設角色分配、單一 Agent 獨立唯讀隔離提醒、Skill 選擇），以結束碼 `0` 完成並正確寫出 `roles.conf` 與 symlinks｜關鍵斷言：tests/test_cli_i18n_bdd.py:365 # AC-ASSERT: I18N_S04_1 interactive install under LANG=zh_TW.UTF-8 emits zh-TW prompts and writes config/symlinks｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S04_1_interactive_install_zh_tw｜AssertionError｜'可用' not found in 'Available AI agents:\n 1) agy - Antigravity (AGY) [cli: agy (not found)]\n 2) claude - Claude Code [cli: claude (not found)]\n 3) codex - Cod…
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S04_1_interactive_install_zh_tw｜tests/test_cli_i18n_bdd.py:344｜通過｜資料模式：fake
- I18N_S04_2｜通過｜預期：`WORKFLOW_LANG=en` 覆寫下互動提示顯示英文；於 `WORKFLOW_LANG=zh-TW` 執行 `install.sh --dry-run`、`install.sh --status`、`uninstall.sh --dry-run` 時仍保留 `[DRY-RUN]`、`ok`、`with --yes` 等既有機器檢核關鍵字｜關鍵斷言：tests/test_cli_i18n_bdd.py:393 # AC-ASSERT: I18N_S04_2 WORKFLOW_LANG=en overrides LANG=zh_TW.UTF-8 for English interactive prompts｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S04_2_en_override_and_machine_compat｜tests/test_cli_i18n_bdd.py:378｜通過｜資料模式：fake
- I18N_S05_1｜通過｜預期：設定 `WORKFLOW_LOCALES_DIR=<tmpdir>` 與 `WORKFLOW_LANG=ja` 時，已翻譯鍵輸出日文、未翻譯鍵自動回退 `en`，且 `install.sh --help` 可直接套用該自訂語系｜關鍵斷言：tests/test_cli_i18n_bdd.py:460 # AC-ASSERT: I18N_S05_1 custom ja.sh translates defined keys and falls back to en for missing keys｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S05_1_custom_locales_dir_ja｜AssertionError｜1 != 0 : /bin/bash: /private/tmp/workflow-cli-i18n-p1-v2/lib/i18n.sh: No such file or directory
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S05_1_custom_locales_dir_ja｜tests/test_cli_i18n_bdd.py:435｜通過｜資料模式：fake
- I18N_S05_2｜通過｜預期：`README.md` 包含 `WORKFLOW_LANG`、`LC_ALL`、`LC_MESSAGES`、`LANG`、`zh-TW`、`locales/` 擴充說明，且 `workflow-qa/check-agent-neutrality.sh --ci` 結束碼 `0`｜關鍵斷言：tests/test_cli_i18n_bdd.py:476 # AC-ASSERT: I18N_S05_2 README.md documents CLI i18n env vars, zh-TW, and locales/ extension｜紅燈證據：/Users/eason/playground/workflow-records/cli-i18n/red-p1-v2.md｜紅燈 commit af6e00404709848ab12aa9639e59537ac26e46dd｜規格雜湊 a4812f813fdfe1657ed80276bf9736375d3d8350｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S05_2_readme_and_neutrality_gate｜AssertionError｜'WORKFLOW_LANG' not found in '# workflow\n\nAI 協作開發用的工作流程規範與 Agent 無關（Agent-Agnostic）安裝／調度工具集。每個工作流放在各自的子目錄，並透過中立角色（`host`／整合者／階段執行者、`planner`、`auditor`、`review…
    - 測試 test_cli_i18n_bdd.CliI18nBddTests::test_I18N_S05_2_readme_and_neutrality_gate｜tests/test_cli_i18n_bdd.py:468｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
