# 核准紀錄：Windows Git Bash P0 相容性改造 v1

- 版本：v1
- 規格路徑：docs/acceptance/windows-p0-compat.md
- 規格 commit：117c44affb04e3875c563c9c84ecf0ff274f8dfc
- 規格雜湊：93da1d0c16632c7577b7a803158082b7c504e2a2
- 核准日期：2026-12-11
- 使用者原話：「核准 v1 117c44a」
- 核准範圍：新增 12、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 12、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | WINP0_S01_1 | 連結抽象函式在 Windows 偵測模式呼叫 `mklink /J`、POSIX 模式維持 `ln -s` | 2026-12-11 Windows 實機驗證 `install.sh` 退化為深複製 |
| 新增 | WINP0_S01_2 | 安裝後 `--status` 回報 `ok`、已安裝路徑可呼叫 `invoke-planner.sh --dry-run`，且 `uninstall.sh --yes` 不刪除來源檔 | 2026-12-11 Windows 實機驗證 `invoke-planner.sh` 失敗與安全卸載要求 |
| 新增 | WINP0_S02_1 | `stdout` 模式（`claude`）與 `file` 模式（`codex`）均改以 `stdin` 傳遞提示詞（含 RAG guidance） | 2026-12-11 Windows 實機驗證 `.cmd %*` 首行換行靜默截斷 |
| 新增 | WINP0_S02_2 | 超過 12,000 字元、含中文、逾 1,500 換行及行首 `--continue` 字樣的長提示完整送達 | 2026-12-11 Windows 實機驗證 >9,000 字報錯與 12,000 字 stdin 全通 |
| 新增 | WINP0_S02_3 | 防續接與唯讀命令護欄於 `stdin` 改造後仍維持阻斷 | 既有 `lib/wf-dispatch.sh` 唯讀護欄回歸保護 |
| 新增 | WINP0_S03_1 | 合法 `roles.conf` 轉存為 `CRLF`（`\r\n`）後驗證與狀態比對皆通過 | 2026-12-11 Windows 實機驗證 `wf_cfg_validate(CRLF)` exit 2 |
| 新增 | WINP0_S03_2 | `CRLF` 設定檔中夾帶非法 `$` 或反引號仍被拒絕 | 既有安全驗證邊界不可因 CRLF 容錯放寬 |
| 新增 | WINP0_S03_3 | Windows 磁碟機路徑正規化（`C:\Gas`、`C:/Gas/sub`、`repo_root=C:/Gas/workflow`） | 2026-12-11 Windows 實機驗證 `C:\Gas` 誤拼相對路徑 |
| 新增 | WINP0_S04_1 | `PATH` 中沒有 `python3`（或 `python3` 執行失敗如 MS Store 空殼）但有可用 `python` 時成功回退 | 2026-12-11 Windows 實機驗證 `python3: command not found` |
| 新增 | WINP0_S04_2 | `PATH` 中無任何可用 Python 3.9+ 時回傳非 0 | 無可用 Python 之錯誤處理邊界 |
| 新增 | WINP0_S05_1 | `helpers.py` `remove_loose_object` 刪除 `0o444` 唯讀 loose object 不觸發權限錯誤 | 2026-12-11 Windows 實機驗證 267 測試中 2 筆 `WinError 5` |
| 新增 | WINP0_S05_2 | 雙平台端到端實測：macOS `tests/run-all.sh` 全綠＋GCP Windows Server 2022（`wf-win-2022`）實機通過 P0 全項與 267 項 BDD 單元測試 | 使用者授權 GCP Windows 實機端到端驗收目標 |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | v1 初版規格建立 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 依 `bdd-acceptance` 八項檢查展開 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 無人工例外 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 宣告 GCP `wf-win-2022` 實測機來源 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| WINP0_S01_1 | b65e945e888b434104c7b922a7d199f1cf5f0cffbf743aded0e70ceae8598630 | 有效 | v1 |
| WINP0_S01_2 | b561059ab89b9472e3134f9a37bcd06526723a90eba4e01779535e3600669247 | 有效 | v1 |
| WINP0_S02_1 | 138bafdb2a57ff29b513ac4c74bed03b4797e10b0f6c0a9dd4eeba1268f2f70a | 有效 | v1 |
| WINP0_S02_2 | ce8c1437415e9f64be570b8b15febbaee47641e68c2fa8523e1f43a3e086b934 | 有效 | v1 |
| WINP0_S02_3 | 8e8fc097b880086db42d998d071c089cc0a2c93e3d30385ff202e5ba638c3edb | 有效 | v1 |
| WINP0_S03_1 | 541a0b2c827cac7a8341428024352df201e8a9b3a0cbb86dd305d4fdc914aef9 | 有效 | v1 |
| WINP0_S03_2 | dd9c5928fb0f63defadb03cdabd4bf5026eb5079a627c65dbf6b57422883c8a2 | 有效 | v1 |
| WINP0_S03_3 | 915179e7c0113d228180c7825422a3e6219e7241dd641af149914172b5e14a14 | 有效 | v1 |
| WINP0_S04_1 | f10e2015ed2de9d3a9adb701d0feb5f9f539de110f0308a27362d18f473639ea | 有效 | v1 |
| WINP0_S04_2 | 4f04f79daca599318595ec552dcbd6075ff47070c3ffa2c76d52476e1a1a9a35 | 有效 | v1 |
| WINP0_S05_1 | cf2057b20fce85df8d4e84821d767e04ac089e27c6d9f7c17d1ef9fb50e1fbb3 | 有效 | v1 |
| WINP0_S05_2 | 65d8bb8524c0e4dd9994c0f2e70e96ee32bd714d67f8384f5d394ef09bc3591a | 有效 | v1 |
| 區段：開頭 | 93f11bbfa720e742372626606ce38b8f2a4705e363657a36d51ebcf22a259869 | 有效 | v1 |
| 區段：案例展開檢查清單 | d2bfa65cbc59eea8900f2c15d2911d0a2b3d6dec743d10b68e35b19df04e288a | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | a2993aa712ca888e7f42b030cf615701e4dd18953e235646737a3ee9c163affb | 有效 | v1 |
