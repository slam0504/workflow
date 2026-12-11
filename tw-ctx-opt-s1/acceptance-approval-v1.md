# 核准紀錄：tw-ctx-opt-s1 v1

- 版本：v1
- 規格路徑：docs/acceptance/tw-ctx-opt-s1.md
- 規格 commit：a4a1beb9c62a488d22307f713e17adc27f43a0c5
- 規格雜湊：aa06c6abba2a0d38699f2751e21401c76a9b544d
- 核准日期：2026-12-11
- 使用者原話：「核准 v1 規格（commit a4a1beb）：docs/acceptance/tw-ctx-opt-s1.md 的全部情境與案例（無例外）。」
- 核准範圍：新增 13、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 13、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | TWS1_S01_1 | 正常切出單一里程碑（含介面契約、對應 AC 與邊界限制） | Stage 1 P0-1 里程碑切片分析與使用者指示 |
| 新增 | TWS1_S01_2 | 編號前綴不誤配、半號里程碑精準匹配與無 AC 標記回退 | Stage 1 P0-1 里程碑切片邊界分析 |
| 新增 | TWS1_S01_3 | 缺必填選項、輸入檔不存在或找不到目標里程碑時安全失敗 | Stage 1 P0-1 錯誤處理規範 |
| 新增 | TWS1_S02_1 | 變更合規且 `--verify-cmd` 通過時回傳 exit 0 並產出合法審查包 | Stage 1 P0-2 零 Token 機械前置閘門分析 |
| 新增 | TWS1_S02_2 | 越界修改禁止檔案／範圍外追蹤檔或出現範圍外未追蹤殘留檔時以 exit 2 阻斷 | Stage 1 P0-2 邊界與紅旗阻斷規範 |
| 新增 | TWS1_S02_3 | `--verify-cmd` 失敗且輸出長 log 時完整存檔、截斷摘要並以 exit 2 阻斷 | Stage 1 P0-2 長 log 存檔與截斷規範 |
| 新增 | TWS1_S02_4 | diff 新增反偷懶關鍵字與 `git stash` 紅旗記錄且嚴格不改動受檢 repo | Stage 1 P0-2 機械紅旗與唯讀邊界規範 |
| 新增 | TWS1_S03_1 | `invoke-auditor.sh` 支援 `--review-pack`、`--slice`、`--prev-audit` 與安全內嵌 | Stage 1 P0-1/P0-3 調度接通與開局壓縮分析 |
| 新增 | TWS1_S03_2 | `--inline-budget 0` 或檔案超過預算時降級為路徑與行數提示（含 `invoke-planner.sh`） | Stage 1 P0-3 安全內嵌預算降級規範 |
| 新增 | TWS1_S03_3 | 新增旗標遇不存在檔案或非法 `--inline-budget` 時回傳 exit 1，且不帶新旗標保持相容 | Stage 1 P0-3 錯誤處理與向後相容規範 |
| 新增 | TWS1_S03_4 | `invoke-auditor.sh` 與 `invoke-planner.sh` 的 `--help` 雙語（`en` / `zh-TW`）涵蓋新旗標 | Stage 1 P0-3 專案 CLI i18n 既有契約 |
| 新增 | TWS1_S04_1 | `SKILL.md`、`roles.md`、`teamwork-spec.md` 同步 Stage 1 SOP 且保留反自審護欄 | Stage 1 P0-4 單里程碑合併與輕量編排分析 |
| 新增 | TWS1_S04_2 | 專案大小門禁、Agent 中立性、語法檢查與既有 Teamwork 測試套件維持綠燈 | 專案既有品質門禁契約 |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 初版建置 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| TWS1_S01_1 | d81f28438fb6d0af4a838828e02e6a4445f5e51330362790b3b462f420bb5f26 | 有效 | v1 |
| TWS1_S01_2 | e59bf5fc3a0233bfee948b1aa29597f5bc858c99d4603624285177a14418efee | 有效 | v1 |
| TWS1_S01_3 | 02f49e59d8404f584875d18a4348f92e231ee4ed9a09b9eb2adc7fba165a5870 | 有效 | v1 |
| TWS1_S02_1 | 543c948677463ba6bf08af212045bf913d0c47747cbe1a879eeebe90e476f963 | 有效 | v1 |
| TWS1_S02_2 | 5e519cfa88649eea619b649ef4eea3eb10b52e25fb9ddc0995aeaf754349386a | 有效 | v1 |
| TWS1_S02_3 | 8fa3186d0b51ae54cf456119a3ecfd6615216bee2db6c4b97e2630373a377723 | 有效 | v1 |
| TWS1_S02_4 | 652b730dcb55857723abefb2646310de05bc1d2db05321d4ee055d488a15a1f0 | 有效 | v1 |
| TWS1_S03_1 | 24a468cfdc864b4b598ab5d4042c24ca7f1df697bd6e33ead9bffafb5fd6f0f2 | 有效 | v1 |
| TWS1_S03_2 | e491c05b4e9672f321eef3c7b0c427cfce282877b28c58820b22bac58ff46a93 | 有效 | v1 |
| TWS1_S03_3 | 6264e3d72b1749a4e024bbd912df80c22e24b149c9135cd7f6117ea1c496c0d7 | 有效 | v1 |
| TWS1_S03_4 | 66ed4a892d43fd578fe2edd4fd30d5f27dd1f13d7e39ba564ec6d22444bb53e7 | 有效 | v1 |
| TWS1_S04_1 | 8f127675091d41abcd3fb9f7618462404cf4d2b59b52811b4cb53585e6c5b0b4 | 有效 | v1 |
| TWS1_S04_2 | 4efa41ccaa1ad74b5e6740df881eca27220f8c4fe2f75d7a414523f8f4c7b08b | 有效 | v1 |
| 區段：開頭 | 9c1c0f7fc39fdb9cd4be2b48d8aa9ce36b8563f136904ac721f3dc216e51555c | 有效 | v1 |
| 區段：案例展開檢查清單 | 879bda286fa0d7d10af59a159b905dbbad88a148d6a69a2f8b24c8609f109bf4 | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
