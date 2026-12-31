# 驗收規格：Teamwork 子代理降階、單軌把關與接班檢查點強化

- 主題：補齊 `teamwork-workflow` 與 `git-branch-workflow` 規範缺口，確保原生 subagent 派工依 tier 顯式指定模型（禁留預設 `inherit`）、Auditor 依風險分級使用 `--tier`、雙工作流併用時維持單軌獨立把關不重複疊審，以及里程碑通過後強制核對 Self-Succession 接班門檻
- ID 前綴：TWQG

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | TWQG_S01_1、TWQG_S02_1、TWQG_S03_1 |
| 輸入邊界值 | 適用 | TWQG_S04_1（所有核心規範檔維持在 `doc-size-limits.conf` 位元組上限內） |
| 無效輸入 | 不適用 | 本變更僅更新工作流規範與適配文件，不新增 CLI 參數解析邏輯 |
| 權限不足 | 不適用 | 純靜態規範文件更新，不涉及權限模型或認證 |
| 外部相依失敗 | 不適用 | 不呼叫外部網路或遠端服務 |
| 重複或併發操作 | 不適用 | 無共享可變執行期狀態 |
| 狀態轉換 | 不適用 | 無新增狀態機，僅明確既有交接檢查點時機 |
| 真實入口路徑 | 適用 | TWQG_S04_1 以 `/bin/bash` 真實執行 `doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci` 與 `selftest.sh` |

## 人工例外申請

無。

## 索取清單

無。

## TWQG_S01 原生 subagent 顯式模型降階（禁留預設 inherit）

```gherkin
Scenario: 規範明確要求原生 subagent 派工依中立 tier 顯式指定模型，禁止非 default 等級沿用預設 inherit
  Given teamwork-workflow/skill/references/runtime-adapters.md 與 teamwork-workflow/skill/SKILL.md
  When 檢視原生 subagent 派工與模型等級規則
  Then runtime-adapters.md 明確要求非 default 等級必顯式傳入對應模型參數並禁留預設 inherit（含 AGY Model 對應），SKILL.md 以中立語句同步要求派工依 tier 指定模型且不讓 fast 角色繼承主 session 模型
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWQG_S01_1 | `runtime-adapters.md` 與 `SKILL.md` 一致規範原生 subagent 顯式指定模型且禁留預設 `inherit` | `runtime-adapters.md` 載明原生 subagent 派工（Explorer／Orchestrator／Builder）非 `default` 等級必顯式傳入對應模型參數、不得留預設 `inherit`（含 AGY `Model: "flash"`／`"flash_lite"`／`"pro"`）；`SKILL.md` 載明派工必顯式依 tier 指定模型、禁讓 `fast` 繼承主 session 模型，且不違反中立性檢查 | 正常 | 新增 | integration | fake（讀取 repo 內 `runtime-adapters.md` 與 `SKILL.md` 驗證規範條款） |

## TWQG_S02 Auditor 風險分級 tier 與雙工作流單軌獨立把關

```gherkin
Scenario: 規範明確界定 Auditor 風險分級 --tier 與 teamwork-workflow／git-branch-workflow 併用時的單軌把關原則
  Given teamwork-workflow/skill/SKILL.md、teamwork-workflow/teamwork-spec.md 與 git-branch-workflow/skill/SKILL.md
  When 檢視審計模型等級指引與兩套工作流併用時的審查規則
  Then 規範明定低風險里程碑審計可帶 --tier fast，Plan／高風險里程碑／Final Audit 維持 default 或 high，且兩套工作流併用時對同一里程碑或修補採單軌獨立唯讀把關（不重複疊審、不省略審查）
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWQG_S02_1 | `SKILL.md`、`teamwork-spec.md` 與 `git-branch-workflow/skill/SKILL.md` 補齊 Auditor `--tier` 風險分級與單軌獨立把關規範 | `teamwork-workflow/skill/SKILL.md` 與 `teamwork-spec.md` 均明定低風險里程碑審計可帶 `--tier fast`，Plan Audit／高風險里程碑／Final Audit 維持 `default`／`high`；且 `teamwork-workflow/skill/SKILL.md` 與 `git-branch-workflow/skill/SKILL.md` 均明定併用時同一里程碑或修補維持單軌獨立唯讀把關、不重複疊審且不省略審查 | 正常 | 新增 | integration | fake（讀取三份規範檔驗證條款存在且一致） |

## TWQG_S03 里程碑通過後強制核對 Self-Succession 接班門檻

```gherkin
Scenario: 每個里程碑通過更新 progress.md 時，須同步核對 Self-Succession 接班門檻
  Given teamwork-workflow/skill/SKILL.md 與 teamwork-workflow/teamwork-spec.md
  When 檢視里程碑通過後的狀態更新流程
  Then 兩份規範皆明定更新 progress.md 時須同步核對 Self-Succession 門檻，達標即產出 handover.md 換實例或請使用者開新對話，不得硬撐完剩餘里程碑
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWQG_S03_1 | `SKILL.md` 與 `teamwork-spec.md` 於里程碑通過步驟加入 Self-Succession 檢查點 | 兩檔於里程碑通過更新 `progress.md` 處均明定同步核對 Self-Succession 門檻，達標即依規範產出 `handover.md` 換實例或請使用者開新對話，不得硬撐完剩餘里程碑 | 正常 | 新增 | integration | fake（讀取 `SKILL.md` 與 `teamwork-spec.md` 驗證檢查點條款） |

## TWQG_S04 品質門禁與既有回歸全綠

```gherkin
Scenario: 更新規範文件後維持位元組上限、Agent 中立性與 Teamwork 自測全綠
  Given 更新後的規範與適配文件
  When 執行 doc-size-gate.sh --ci、check-agent-neutrality.sh --ci 與 teamwork-workflow/tests/selftest.sh
  Then 三項檢查皆以 exit 0 通過
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWQG_S04_1 | 文件大小上限、Agent 中立性與既有 `selftest.sh` 全數通過 | `workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci` 與 `teamwork-workflow/tests/selftest.sh` 全數以 exit `0` 通過 | 入口 | 既有 | integration | fake（於 repo 根目錄以 `/bin/bash` 執行三項既有門禁與自測） |
