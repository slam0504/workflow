# 驗收規格：Teamwork Workflow Context 節省優化 Stage 3（P2 事件驅動巡檢與 Context-Aware Self-Succession）

- 主題：新增 `check-stale.sh --alert-only` 靜默巡檢模式（正常狀態零輸出、僅於真正停滯時告警），並將事件驅動巡檢（單次條件逾時防呆）與 Context-Aware Self-Succession 門檻一致同步至 `SKILL.md`、`teamwork-spec.md`、`references/runtime-adapters.md` 與 `references/roles.md`
- ID 前綴：TWS3

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | TWS3_S01_1、TWS3_S02_1、TWS3_S02_2 |
| 輸入邊界值 | 適用 | TWS3_S01_1（`FRESH`／`done`／`waiting-handover` 三種非停滯狀態於 `--alert-only` 下皆零輸出）、TWS3_S01_2（逾時邊界 `STALE` 告警） |
| 無效輸入 | 適用 | TWS3_S01_2（缺檔、空檔、非正整數 `--max-minutes`、缺參數值、未知選項與非法時間戳） |
| 權限不足 | 不適用 | 本階段僅讀取呼叫方指定之 `progress.md` 與靜態規範文件，不涉及作業系統特權或遠端認證 |
| 外部相依失敗 | 不適用 | 本階段不呼叫外部網路、RAG／AC 或外部 CLI 服務 |
| 重複或併發操作 | 不適用 | `check-stale.sh` 為純唯讀單次檢查，無共享可變狀態或檔案寫入 |
| 狀態轉換 | 適用 | TWS3_S01_1 與 TWS3_S01_2（涵蓋 `running` FRESH → `running` STALE、`done`、`waiting-handover` 等 `progress.md` 狀態） |
| 真實入口路徑 | 適用 | TWS3_S01_1、TWS3_S01_2、TWS3_S03_1 以 `/bin/bash` 真實呼叫 `check-stale.sh` 與專案品質門禁／既有測試套件 |

## 人工例外申請

無。

## 索取清單

無。

## TWS3_S01 巡檢腳本靜默告警模式（`check-stale.sh --alert-only`）

```gherkin
Scenario: check-stale.sh 支援 --alert-only 靜默模式，正常狀態零輸出以節省主 Session Context，僅在真正停滯或錯誤時輸出
  Given 不同狀態（FRESH、STALE、done、waiting-handover）與異常輸入的 progress.md 檔案
  When 以 --alert-only 與預設模式執行 teamwork-workflow/skill/scripts/check-stale.sh
  Then 正常狀態在 --alert-only 下回傳 exit 0 且 stdout/stderr 均為空；STALE 回傳 exit 1 且於 stderr 輸出 STALE 告警；異常輸入回傳明確非 0 退出碼與錯誤訊息；未帶 --alert-only 時維持既有輸出行為
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS3_S01_1 | `--alert-only` 於 `FRESH`、`done`、`waiting-handover` 三種正常狀態下靜默通過且不破壞預設輸出 | 帶 `--alert-only` 執行三種正常狀態皆回傳 exit `0` 且 **stdout 與 stderr 均完全為空**；不帶 `--alert-only` 時仍維持原行為（`FRESH` 印出 `FRESH:`、`done`／`waiting-handover` 印出 `OK:` 並回傳 exit `0`） | 正常 | 新增 | integration | fake（於暫存目錄建立對應狀態與最新時間戳之 `progress.md`，以 `/bin/bash` 執行 `check-stale.sh`） |
| TWS3_S01_2 | `--alert-only` 於 `STALE` 逾時確實告警並安全攔截異常輸入 | 逾時之 `running` `progress.md` 帶 `--alert-only --max-minutes 20` 回傳 exit `1`、stdout 為空且 stderr 含 `STALE:`；缺檔、空檔、非數字 `--max-minutes` 或非法時間戳回傳 exit `2` 並於 stderr 印錯誤；`--max-minutes` 缺值或未知選項回傳 exit `1` 並於 stderr 印用法錯誤 | 錯誤 | 新增 | integration | fake（於暫存目錄建立逾時、空檔、壞時間戳 fixture 並以 `/bin/bash` 呼叫 `check-stale.sh`） |

## TWS3_S02 事件驅動巡檢與 Context-Aware Self-Succession 規範同步

```gherkin
Scenario: 事件驅動巡檢與 Context-Aware Self-Succession 門檻跨核心規範檔一致同步
  Given teamwork-workflow/skill/SKILL.md、teamwork-workflow/teamwork-spec.md、references/runtime-adapters.md 與 references/roles.md
  When 檢視 Phase 2 巡檢機制與 Self-Succession 觸發條件
  Then 三份巡檢規範一致採用事件驅動為主搭配單次條件逾時防呆與 check-stale.sh --alert-only，保留不支援條件計時器宿主之降級策略；三份接班規範一致更新為 Context-Aware 門檻且不殘留舊固定門檻
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS3_S02_1 | `SKILL.md`、`teamwork-spec.md` 與 `references/runtime-adapters.md` 一致規範事件驅動巡檢與 `--alert-only` | 三檔均明確規範「事件驅動為主＋單次條件逾時防呆（收到子代理回覆即取消）」與僅於 `check-stale.sh --alert-only` 回傳 exit `1`（`STALE`）時喚醒 Sentinel，並保留週期／交接點被動巡檢之宿主降級策略；不再將「固定每 10 分鐘喚醒主 session 輪詢」列為首選預設 | 正常 | 新增 | integration | fake（直接讀取 repo 內上述三份規範檔驗證條款存在與舊預設移除） |
| TWS3_S02_2 | `SKILL.md`、`teamwork-spec.md` 與 `references/roles.md` 一致更新 Context-Aware Self-Succession 門檻 | 三檔均一致載明四項觸發條件：每完成 **3–4 個輕量里程碑**、累計派發 **> 8 次子任務**（或超過 8 次）、單一里程碑退回 **≥ 2 輪**、或宿主回報 context 使用率 **> 55%**；且三檔皆不再殘留舊版固定門檻（「每完成 2 個里程碑」、「>6 次」／「超過 6 次」、「超過 3 輪」／「>3 輪」） | 正常 | 新增 | integration | fake（直接讀取 repo 內上述三份規範檔驗證新門檻一致且舊固定門檻已清除） |

## TWS3_S03 品質門禁與既有核心測試回歸

```gherkin
Scenario: Stage 3 變更不違反文件大小上限、Agent 中立性、Bash 靜態檢查與既有 Teamwork 測試
  Given 套用 Stage 3 修改後的 repo 工作樹
  When 執行 doc-size-gate.sh、check-agent-neutrality.sh、selftest.sh、test-entries.sh 與 check-stale.sh 靜態檢查
  Then 全部品質門禁與既有回歸測試均以 exit 0 通過，且 check-stale.sh 不含 here-doc
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS3_S03_1 | 專案既有品質門禁、靜態檢查與 Teamwork 測試維持全綠 | `workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`teamwork-workflow/tests/selftest.sh`、`teamwork-workflow/tests/test-entries.sh`、`/bin/bash -n` 與 `shellcheck -S warning`（對 `check-stale.sh`）全數以 exit `0` 通過，且 `check-stale.sh` 不含 `<<` | 入口 | 既有 | integration | fake（於 repo 根目錄以 `/bin/bash` 依序執行既有品質門禁、靜態檢查與回歸套件） |
