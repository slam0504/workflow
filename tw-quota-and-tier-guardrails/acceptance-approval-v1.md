# 核准紀錄：Teamwork 子代理降階、單軌把關與接班檢查點強化 v1

- 版本：v1
- 規格路徑：docs/acceptance/tw-quota-and-tier-guardrails.md
- 規格 commit：e4200c535af32e92dd27f83b63282e20488155ae
- 規格雜湊：56a18b62467b4b4bb492ad3310b53918ff7ece93
- 核准日期：2026-12-31
- 使用者原話：「核准 TWQG v1 驗收規格（commit e4200c5）」
- 核准範圍：新增 4、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 4、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | TWQG_S01_1 | `runtime-adapters.md` 與 `SKILL.md` 一致規範原生 subagent 顯式指定模型且禁留預設 `inherit` | 盤點 usage-report.md 與 AGY 預設 inherit 衝突缺口 |
| 新增 | TWQG_S02_1 | `SKILL.md`、`teamwork-spec.md` 與 `git-branch-workflow/skill/SKILL.md` 補齊 Auditor `--tier` 風險分級與單軌獨立把關規範 | 盤點 usage-report.md 雙軌疊審與單一帳號撞 5 小時上限缺口 |
| 新增 | TWQG_S03_1 | `SKILL.md` 與 `teamwork-spec.md` 於里程碑通過步驟加入 Self-Succession 檢查點 | 盤點 usage-report.md 主對話 214 次呼叫未觸發接班缺口 |
| 新增 | TWQG_S04_1 | 文件大小上限、Agent 中立性與既有 `selftest.sh` 全數通過 | 既有品質門禁與回歸保障 |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 初版規格建立 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| TWQG_S01_1 | 27066c68201c28fbe817abb4eff01aebd6ff058e5cc0723ff01c8194cbba44ad | 有效 | v1 |
| TWQG_S02_1 | e0d3a01ebca51fdc12dfa03bd553fa9705e1bf9d235a0fcaac13e90c32da611d | 有效 | v1 |
| TWQG_S03_1 | 0c1d24e794b18a01adda2b997fb8a49200094082f96dc6cb8d4ce5f5f2d72647 | 有效 | v1 |
| TWQG_S04_1 | 869a389275bf032f3f04310dca48876eb1ac2eee83a67b7e07cf838c65ad22ca | 有效 | v1 |
| 區段：開頭 | e8336f14f06be16a313d9cdcb1d428f4d7e7cca37eb32df4df3241ad269be24f | 有效 | v1 |
| 區段：案例展開檢查清單 | 312855bca3dfa1485b712e10f8a5e41506e373775f141f74069653d4e1e285c8 | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
