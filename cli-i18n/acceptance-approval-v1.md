# 核准紀錄：CLI 指令說明與安裝導引多語系（i18n） v1

- 版本：v1
- 規格路徑：docs/acceptance/cli-i18n.md
- 規格 commit：e8e84c5081e43ab6ae35416349d6b76986effc96
- 規格雜湊：a4812f813fdfe1657ed80276bf9736375d3d8350
- 核准日期：2026-12-09
- 使用者原話：「核准 v1 規格（commit e8e84c5）」
- 核准範圍：新增 14、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 14、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | I18N_S01_1 | 依優先序解析 `WORKFLOW_LANG` > `LC_ALL` > `LC_MESSAGES` > `LANG` | 使用者確認之偵測優先序 |
| 新增 | I18N_S01_2 | 繁體中文與中文地區代碼正規化 | 使用者確認內建 `zh-TW` |
| 新增 | I18N_S01_3 | `en`、`C`、`POSIX` 與全空環境變數回退 `en` | 使用者確認 `en` fallback |
| 新增 | I18N_S01_4 | 未內建的未知語系代碼回退 `en` | 使用者確認 `en` fallback |
| 新增 | I18N_S02_1 | `wf_msg` 正常查詢與 `%s` 參數格式化 | `lib/i18n.sh` 翻譯引擎規格 |
| 新增 | I18N_S02_2 | 目標語系缺少翻譯鍵時自動回退 `en` | `en` fallback 規格 |
| 新增 | I18N_S02_3 | 語系環境變數含路徑穿越或特殊字元時拒絕載入外部檔案 | 安全護欄（防任意檔載入） |
| 新增 | I18N_S03_1 | 八支主要 CLI 於 `WORKFLOW_LANG=zh-TW` 執行 `--help` | 使用者確認 8 支 CLI 範圍 |
| 新增 | I18N_S03_2 | 八支主要 CLI 於 `WORKFLOW_LANG=en` 執行 `--help` | 使用者確認 8 支 CLI 範圍 |
| 新增 | I18N_S03_3 | CLI 收到未知選項時於 stderr 輸出對應語系用法並回傳非 0 | CLI 錯誤處理邊界 |
| 新增 | I18N_S04_1 | `LANG=zh_TW.UTF-8` 下執行 `install.sh` 互動安裝（單一 Agent） | 使用者確認 `install.sh` 互動導引 |
| 新增 | I18N_S04_2 | `LANG=zh_TW.UTF-8` 搭配 `WORKFLOW_LANG=en` 執行互動安裝，且 `zh-TW` 下機器解析欄位與舊版 wrapper 維持相容 | 保留既有機器解析與相容性 |
| 新增 | I18N_S05_1 | 以 `WORKFLOW_LOCALES_DIR` 載入自訂 `ja.sh` 語系檔 | 使用者確認 `locales/<lang>.sh` 擴充 |
| 新增 | I18N_S05_2 | `README.md` 記錄 CLI i18n 規範並通過中立性門禁 | 使用者要求更新 README |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | 使用者本次需求 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 使用者本次需求 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 使用者本次需求 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 使用者本次需求 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| I18N_S01_1 | 2c9deaedc04b6ed2b93c6dbbbe307ba4ebeac07bf160757d716709dc662f8881 | 有效 | v1 |
| I18N_S01_2 | b56628245b8c837ea36a3e07e3ad7374833f6ffca2544d8460e1a5b9b8bd02de | 有效 | v1 |
| I18N_S01_3 | 318b12864da0cc10eaf0de65c03cbdc4d3daa02e0c817b8880cda4fb9d42cb6b | 有效 | v1 |
| I18N_S01_4 | 104baebb14eddcbac6e1add76c0da8f13dccb9f253d9d2940ccd0c58375f6c05 | 有效 | v1 |
| I18N_S02_1 | 5e4c60271fcbb7a51f253b5d51a2e2b4164465f1b0623391e5d181a21970e2dd | 有效 | v1 |
| I18N_S02_2 | d42f4191be4886060526d8dc7e8e6674797b33c903d8400970e54f643bf0e54a | 有效 | v1 |
| I18N_S02_3 | acc4d878e1e881d2ce6c98dc363db8466c13588b2965ed4e8fa1dfe8c6be7180 | 有效 | v1 |
| I18N_S03_1 | b678958e56645fac9f487b502de80700a5b73c7673ad0e210508a54eea5e43f7 | 有效 | v1 |
| I18N_S03_2 | c3fd4c291511f83d621c415eee509075819ab0e665f574b823327e15e20a14c0 | 有效 | v1 |
| I18N_S03_3 | 9e2ce35ba8344bacad7a8d95d8be15a737bc0c8f1c134bf52d83eaaed33a0373 | 有效 | v1 |
| I18N_S04_1 | 0e85e50c0786532d7cc447b1ca3579bbc79ce3230a0915235c0830a1ec674dd9 | 有效 | v1 |
| I18N_S04_2 | d0d8c2c8896a862da33373371ec03829cea49f852ae6810d0d66a4e9295fc44b | 有效 | v1 |
| I18N_S05_1 | 3810663b8efdc71a44862dff7b16cf89c05689b56c9143539f98f4aedf484a55 | 有效 | v1 |
| I18N_S05_2 | 1b545c1b48339c4046cc7bb6ba2a85ce9e169e8996a84d937c76775c9ea346e7 | 有效 | v1 |
| 區段：開頭 | bb44e57ab18fff547d1c400a3803a53d7c0e8e08c82855e1e9e67b001134b557 | 有效 | v1 |
| 區段：案例展開檢查清單 | e47bc8e3595347b77f58e783b5c303e01ffc3ddf35371f5cabf4c85047325aef | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
