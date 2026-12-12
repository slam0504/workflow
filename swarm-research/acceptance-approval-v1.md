# 核准紀錄：Teamwork Workflow 前置唯讀平行探勘（swarm-research） v1

- 版本：v1
- 規格路徑：docs/acceptance/swarm-research.md
- 規格 commit：e19362bcb008a6843e041910d5a3e662a0b602d6
- 規格雜湊：d908b3bc43d734a84bfef28ef20e550f8d33db6d
- 核准日期：2026-12-12
- 使用者原話：「核准 swarm-research 驗收規格 v1 (e19362b)」
- 核准範圍：新增 11、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 11、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | SWARM_S01_1 | 純文字清單與 `--max-parallel 2` 受控並行派發 3 項探勘子任務 | 使用者需求二.1、二.3 |
| 新增 | SWARM_S01_2 | JSON 任務清單（陣列與 `{"tasks":[...]}` 物件）解析與 `--tier lite` 覆寫 | 使用者需求一.2、二.1、二.3 |
| 新增 | SWARM_S01_3 | `--dry-run` 零落盤預覽與邊界／錯誤輸入與相依缺失退出碼 | 八項檢查清單（邊界／無效／相依） |
| 新增 | SWARM_S02_1 | CLI 入口層直接傳入可寫或續接旗標（`--allow-write`、`--full-auto`、`--yolo`、`--dangerously-skip-permissions`、`--resume`、`--continue`、`--model -bad`） | 使用者需求一.2、二.3 |
| 新增 | SWARM_S02_2 | 自訂 `WORKFLOW_AGENTS_DIR` adapter 夾帶可寫或續接旗標（`--full-auto`、`-s workspace-write`、`--resume`） | 使用者需求一.2、二.3 |
| 新增 | SWARM_S03_1 | `readonly_cli=unverified` Agent 降級輸出多份獨立 prompt 並保護既有檔與 symlink | 使用者需求二.1、二.3 |
| 新增 | SWARM_S03_2 | `--synthesize-only` 收集子報告產出並驗證 `research-synthesis.md`（含缺檔錯誤攔截） | 使用者需求一.1、二.1 |
| 新增 | SWARM_S04_1 | `invoke-swarm.sh --help` 雙語輸出（`zh-TW` / `en`）與未知選項錯誤輸出 | 使用者需求二.1、二.3 |
| 新增 | SWARM_S04_2 | `check-artifacts.sh research-synthesis` 結構驗證與 `invoke-planner.sh --research` 銜接 | 使用者需求一.1、一.2、二.2 |
| 新增 | SWARM_S05_1 | `teamwork-workflow/README.md`、`skill/SKILL.md`、`teamwork-spec.md` 與 `skill/references/artifacts.md` 同步記錄 Swarm Research 並通過文件大小與中立性門禁 | 使用者需求二.2、二.3 |
| 新增 | SWARM_S05_2 | `teamwork-workflow/tests/test-swarm.sh` 納入 `tests/run-all.sh`，且 Bash 3.2 靜態檢查與既有 Teamwork 測試維持全綠 | 使用者需求二.3 |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | `bdd-acceptance` 模板規範 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | `bdd-acceptance` 模板規範 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | `bdd-acceptance` 模板規範 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | `bdd-acceptance` 模板規範 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| SWARM_S01_1 | 523b9c481f970b8540bb4cac34b2f73e7f2cedc9dadb0a1b0075c65e575bfab1 | 有效 | v1 |
| SWARM_S01_2 | 7c27e69f2c35d4bd1293e063646e3ae0f226d1c19a3e64b07912b83d325456fa | 有效 | v1 |
| SWARM_S01_3 | 9d76647c9ac8bca3af8dad9c9d1e6f8036070f6a8063c0f6e1b4c7839550c5d4 | 有效 | v1 |
| SWARM_S02_1 | 16fc128f68c27a997884ceee78cc96b7bc9740cdd5ab3488c89a396ab56dfa1e | 有效 | v1 |
| SWARM_S02_2 | db8a8df17c7e1568e91348aa8caa2b6f75278a8eacdcd66435b6cb0cdeb27e31 | 有效 | v1 |
| SWARM_S03_1 | c64b5e8433c556ee3e32b70cf36085fea806e1adb206f5fd0deb404dd80c12ae | 有效 | v1 |
| SWARM_S03_2 | a989e47fd949a8361b59795280bd6414d3c5bad14550209005223dd455ae39fd | 有效 | v1 |
| SWARM_S04_1 | e0210c3b76e0a6b3f9175a9ae574222256b38248317cd41fe9d385b79d79013f | 有效 | v1 |
| SWARM_S04_2 | 5b554e1b46adf4eba0109e959957fc0aee583e0884818825a594e74606f6c3d6 | 有效 | v1 |
| SWARM_S05_1 | 830f84720c1ce6e41e2ba07f8943b0d0235ff5c2ea07944a4a0fa25fa23351ce | 有效 | v1 |
| SWARM_S05_2 | 4d4267611003c4cd6d0af82a5a017c71d4d836965adbf4f2245cad8ee8d530e2 | 有效 | v1 |
| 區段：開頭 | c4ea441a1b183c8c8369b6464277b95550fff6ec6bcf27ed74bad0df885752a8 | 有效 | v1 |
| 區段：案例展開檢查清單 | bd04d6284017b6e2c767d9dce8042f026307976b0bea69f3301dad71b25a7a8e | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
