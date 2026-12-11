# 驗收規格：Teamwork Workflow Context 節省優化 Stage 2（P1 減負與跨模型調度）

- 主題：落地 Phase 1 單點約束快取（`constraints.md`）與切片／前置閘門按路徑過濾、外部 CLI（Claude／Codex）冷啟動 MCP 隔離與 Codex Tier／3C 降階調度、交接檔骨架生成器（`scaffold-artifact.sh`），以及 `references/memory-rag.md` 文件去重與 `doc-size-limits.conf` 全量納管
- ID 前綴：TWS2

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | TWS2_S01_1、TWS2_S01_2、TWS2_S02_1、TWS2_S03_1、TWS2_S04_1 |
| 輸入邊界值 | 適用 | TWS2_S02_2（環境變數空值保留既有省略行為與護欄阻斷）、TWS2_S02_3（3C 預設降階與顯式覆寫）、TWS2_S04_2（全參考檔位元組上限門禁） |
| 無效輸入 | 適用 | TWS2_S01_3（不存在的 `--constraints` 路徑）、TWS2_S02_2（以 `-` 開頭之非法模型名觸發 exit 4 護欄）、TWS2_S03_2（拒絕覆寫既有檔與無效骨架類型） |
| 權限不足 | 不適用 | 本階段工具僅執行本機唯讀查詢、CLI 參數組裝與呼叫方指定路徑寫入，不涉及作業系統特權或遠端認證 |
| 外部相依失敗 | 不適用 | 外部 CLI 缺席與非 0 退出已由既有 `tests/test-adapter.sh` 與 `test-entries.sh` 覆蓋，本階段不改變其錯誤碼契約 |
| 重複或併發操作 | 不適用 | 骨架生成、約束過濾與參數組裝皆為針對獨立檔案路徑之無狀態單次操作，無共享可變全域狀態 |
| 狀態轉換 | 適用 | TWS2_S02_1（依 RAG／AC 啟用狀態與 `WORKFLOW_DISABLE_MCP_ISOLATION` 切換 MCP 隔離旗標）、TWS2_S03_2（依 `--force` 切換保護既有檔或覆寫） |
| 真實入口路徑 | 適用 | TWS2_S02_1、TWS2_S02_3、TWS2_S04_3 以 `/bin/bash` 真實呼叫 `wf-dispatch.sh`、`invoke-auditor.sh` 與專案品質門禁 |

## 人工例外申請

無。

## 索取清單

無。

## TWS2_S01 單點約束快取（`constraints.md`）按路徑過濾

```gherkin
Scenario: 切片與前置閘門依路徑過濾 constraints.md，避免子代理重複檢索全庫
  Given 包含全域規則（*）與多模組特定路徑規則的 constraints.md、milestones.md 與目標 git repository
  When 執行 slice-milestone.sh --constraints 與 pre-audit.sh --constraints
  Then 切片與審查包僅附帶命中該里程碑或變更路徑及全域規則之約束摘要，排除無關路徑約束；檔案不存在時回傳 exit 1 且不留殘檔
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS2_S01_1 | `slice-milestone.sh --constraints` 僅抽出命中里程碑允許路徑與全域 `*` 之約束 | 結束碼 `0`；切片含 `## 命中約束摘要`，保留匹配該里程碑 `允許修改檔案`（含精確路徑、目錄前綴與 glob）及 `*` 全域規則，**不包含**其他無關路徑約束，結尾仍為 `<<<切片結束>>>` | 正常 | 新增 | integration | fake（於暫存目錄建立含多路徑約束之 `constraints.md` 與 `milestones.md`，以 `/bin/bash` 執行 `slice-milestone.sh`） |
| TWS2_S01_2 | `pre-audit.sh --constraints` 依變更／未追蹤檔過濾約束並附入合法審查包 | 結束碼 `0`；產出之 `review-pack.md` 通過 `check-artifacts.sh review-pack`，內含 `## 命中約束清單` 並列出命中變更路徑與 `*` 之約束（保留 `[ac:...]`／雜湊來源標記），不包含未觸及模組約束 | 正常 | 新增 | integration | fake（於暫存隔離 git repo 修改特定路徑檔，搭配 `constraints.md` 以 `/bin/bash` 執行 `pre-audit.sh`） |
| TWS2_S01_3 | `--constraints` 指向不存在檔案時安全失敗 | `slice-milestone.sh` 與 `pre-audit.sh` 傳入不存在之 `--constraints` 路徑時皆回傳 exit `1`、stderr 印出明確錯誤訊息且不建立或殘留 `--output` 檔案 | 錯誤 | 新增 | integration | fake（於暫存目錄以 `/bin/bash` 呼叫兩支腳本傳入不存在路徑） |

## TWS2_S02 外部 CLI 冷啟動 MCP 隔離、Codex Tier 映射與 3C 自動降階

```gherkin
Scenario: 調度器於未啟用 RAG/AC 時自動隔離無關 MCP schemas，並支援 Codex 環境變數 Tier 映射與 3C 確認輪降階
  Given lib/wf-dispatch.sh、agents.d/claude.sh、agents.d/codex.sh 與 invoke-auditor.sh
  When 以不同 RAG/AC 狀態、WORKFLOW_DISABLE_MCP_ISOLATION、WORKFLOW_CODEX_TIER_* 與 --confirm-round 旗標調度
  Then 未啟用 RAG/AC 時自動附加隔離旗標以節省冷啟動 token，啟用 RAG/AC 或停用隔離時保留 MCP；Codex 支援安全環境變數 Tier 映射；3C 確認輪未顯式指定等級時預設套用 fast
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS2_S02_1 | `wf-dispatch.sh` 依 RAG／AC 狀態對 Claude／Codex 套用或略過 MCP 隔離旗標 | 未啟用 RAG／AC 時：`--agent claude --dry-run` 命令含 `--strict-mcp-config`，`--agent codex --dry-run` 命令含 `--ephemeral` 與 `--ignore-user-config`；啟用 RAG 或 AC、或設 `WORKFLOW_DISABLE_MCP_ISOLATION=1` 時，兩者皆**不**附加 `--strict-mcp-config`／`--ignore-user-config`（Codex 仍保留 `--ephemeral`） | 入口 | 新增 | integration | fake（於暫存目錄以隔離 `roles.conf`、mock harness 與 `--dry-run` 呼叫 `/bin/bash lib/wf-dispatch.sh`） |
| TWS2_S02_2 | `agents.d/codex.sh` 支援 `WORKFLOW_CODEX_TIER_*` 環境變數映射且受護欄保護 | 未設環境變數時 `--agent codex --tier high --dry-run` 仍省略 `-m`（維持向後相容）；設定 `WORKFLOW_CODEX_TIER_FAST=codex-mini` 時 `--tier fast` 產生 `-m codex-mini`；設定 `WORKFLOW_CODEX_TIER_HIGH=-evil` 時遭 `wf-dispatch.sh` 護欄以 exit `4` 阻斷 | 邊界 | 新增 | integration | fake（以 `/bin/bash` 子行程搭配環境變數呼叫 `lib/wf-dispatch.sh --dry-run`） |
| TWS2_S02_3 | `invoke-auditor.sh --confirm-round`（3C）預設降階 `fast` 並允許顯式覆寫 | 未傳 `--tier`／`--model` 呼叫 `invoke-auditor.sh --mode milestone --milestone M1 --round 3 --confirm-round --confirm-scope HEAD~1..HEAD --agent claude --dry-run` 時，輸出含 `--model sonnet`（對應 `fast`）；顯式傳 `--tier high` 時為 `--model opus`、傳 `--model custom-m` 時為 `--model custom-m` | 入口 | 新增 | integration | fake（於暫存目錄建立輸入 fixture，以 `/bin/bash` 呼叫 `invoke-auditor.sh --dry-run` 驗證組裝指令） |

## TWS2_S03 交接檔骨架生成器（`scaffold-artifact.sh`）

```gherkin
Scenario: 以純腳本產生標準交接檔骨架，減少 Agent 為寫單一交接檔而全量讀取 artifacts.md
  Given teamwork-workflow/skill/scripts/scaffold-artifact.sh
  When 依類型產生 handover、review-pack、skip 或 constraints 骨架，或對已存在檔案／無效類型呼叫
  Then 正確產出符合結構規範的骨架檔，未帶 --force 拒絕覆寫既有檔，無效類型回傳 exit 1
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS2_S03_1 | 正確產生 `handover`、`review-pack`、`skip`、`constraints` 四類骨架 | 四類呼叫皆回傳 exit `0`；`handover` 通過 `check-artifacts.sh handover`、`review-pack` 通過 `check-artifacts.sh review-pack`、`skip` 含 `## 跳過理由`／`## 變更檔案清單`／`## 自核證據`、`constraints` 含 `# Constraints Cache` 與 `(paths: ...)` 範例；腳本本身不含 `<<` 且通過 `/bin/bash -n` | 正常 | 新增 | integration | fake（於暫存目錄以 `/bin/bash` 呼叫 `scaffold-artifact.sh` 並接續呼叫 `check-artifacts.sh` 驗證） |
| TWS2_S03_2 | 保護已存在檔案（須 `--force` 才覆寫）並拒絕無效類型或缺參數 | 目標檔已存在且未加 `--force` 時回傳 exit `1`、stderr 印錯誤且原檔位元組不變；加上 `--force` 回傳 exit `0` 並覆寫為新骨架；傳入未知類型（如 `unknown`）或缺參數時回傳 exit `1` | 錯誤 | 新增 | integration | fake（於暫存目錄建立標記檔並以 `/bin/bash` 呼叫 `scaffold-artifact.sh` 驗證退出碼與內容） |

## TWS2_S04 文件去重（SSOT）、`memory-rag.md` 拆檔與大小門禁全量納管

```gherkin
Scenario: 抽出獨立 memory-rag.md、去重核心規範並將所有 references/*.md 納入 doc-size-limits.conf 門禁
  Given teamwork-workflow 核心文件、references/*.md 與 workflow-qa 品質門禁設定
  When 檢視拆檔連結、doc-size-limits.conf 納管項目並執行專案全部核心品質門禁與既有測試套件
  Then memory-rag.md 完整定義單點約束快取與按路徑引用，全數 5 份 references/*.md 皆納入大小門禁並通過，且中立性與既有核心測試維持全綠
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| TWS2_S04_1 | 新增 `references/memory-rag.md`、核心文件連結同步且納入中立性目標清單 | `teamwork-workflow/skill/references/memory-rag.md` 存在且記錄 `constraints.md` 單點快取、`--constraints` 按路徑過濾與唯讀雜湊驗證；`SKILL.md`、`roles.md` 與 `artifacts.md` 明確指向 `memory-rag.md` 與 `scaffold-artifact.sh`；`workflow-qa/neutrality-targets.conf` 已收錄 `teamwork-workflow/skill/references/memory-rag.md` | 正常 | 新增 | integration | fake（直接讀取 repo 內對應規範與設定檔驗證存在性與條款） |
| TWS2_S04_2 | `workflow-qa/doc-size-limits.conf` 納管全數 5 份 `teamwork-workflow/skill/references/*.md` 並通過門禁 | `doc-size-limits.conf` 包含 `roles.md`、`artifacts.md`、`audit-checklist.md`、`runtime-adapters.md`、`memory-rag.md` 全部 5 筆上限設定，且 `/bin/bash workflow-qa/doc-size-gate.sh --ci` 回傳 exit `0` | 邊界 | 新增 | integration | fake（讀取 `workflow-qa/doc-size-limits.conf` 並於 repo 根目錄執行 `doc-size-gate.sh --ci`） |
| TWS2_S04_3 | 專案既有品質門禁與核心調度／Teamwork 測試維持綠燈 | `workflow-qa/check-agent-neutrality.sh --ci`、`tests/test-adapter.sh`、`teamwork-workflow/tests/selftest.sh` 與 `teamwork-workflow/tests/test-entries.sh` 全數以 exit `0` 通過 | 入口 | 既有 | integration | fake（於 repo 根目錄以 `/bin/bash` 依序執行專案中立性門禁與既有測試套件） |
