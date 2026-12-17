# 驗收規格：單一 Agent 沙盒環境調度、專案自包含安裝與純規劃審計補強

- 主題：新增 `--isolation <auto|external-cli|host-subtask>` 沙盒無 CLI 調度模式、`install.sh`/`uninstall.sh` `--project-dir [--copy]` 專案內自包含安裝與本機 `roles.conf` 自動探測、`invoke-auditor.sh --mode plan` 純規劃審計，並補強跨目錄內嵌、`check-artifacts.sh` `### [阻塞]` 清單解析、失敗候選檔 `.rejected` 保留與 `invoke-planner.sh` 標題層級正規化
- ID 前綴：SBX

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | SBX_S01_1、SBX_S02_1、SBX_S02_2、SBX_S02_4、SBX_S03_1、SBX_S04_2、SBX_S05_1 |
| 輸入邊界值 | 適用 | SBX_S02_2（設定 `WORKFLOW_HOME` 時不誤讀外部設定）、SBX_S04_1（預設 `8192`/`16384` 與超預算外部檔提醒）、SBX_S04_4（純 H1→H2 平移正規化 vs 缺章節損壞輸出） |
| 無效輸入 | 適用 | SBX_S01_3（非法 `--isolation` 值）、SBX_S02_3（單獨 `--copy`／混用 `--home`／衝突路徑）、SBX_S02_4（卸載遇外部 symlink 或路徑穿越拒絕）、SBX_S03_2（`--mode plan` 缺 `--review-pack`／混用 `--confirm-round`／非法 `--round`）、SBX_S04_2（缺結構化證據或跨至 `[建議]` 借證據） |
| 權限不足 | 適用 | SBX_S01_1、SBX_S02_1（模擬沙盒無外部 CLI PATH 且無全域 `~/.config` 讀取權限下，維持獨立唯讀 `host-subtask` 防自審護欄而不降級放行寫入或續接旗標） |
| 外部相依失敗 | 適用 | SBX_S01_2（外部 Agent CLI 不在 `PATH` 時，`auto` 自動降級 exit 5、未設或 `external-cli` 維持 exit 3）、SBX_S04_3（下游產出驗證失敗時保留 `.rejected` 且不覆寫既有正式報告） |
| 重複或併發操作 | 適用 | SBX_S02_1（重複執行 `--project-dir --copy` 冪等成功不報錯）；其餘調度與驗證腳本依獨立 `--output` 暫存檔原子替換，無共享可變全域狀態 |
| 狀態轉換 | 適用 | SBX_S01_2（`isolation=auto` 依 CLI 可用性於 `external-cli` 與 `host-subtask` 間切換）、SBX_S04_3（候選檔於驗證通過發布 `$OUTPUT` 與驗證失敗轉存 `${OUTPUT}.rejected` 間切換） |
| 真實入口路徑 | 適用 | SBX_S01_3、SBX_S02_1、SBX_S02_4、SBX_S05_2 以 `/bin/bash` 真實呼叫安裝、卸載、五支調度 CLI、驗證器與專案品質門禁腳本 |

## 人工例外申請

無。

## 索取清單

無。

## SBX_S01 沙盒無 CLI 調度模式（`--isolation` / `WORKFLOW_ISOLATION` / `roles.conf`）

```gherkin
Scenario: 在沙盒無外部 CLI 或無網路環境下透過 isolation 設定強制或自動切換至 host-subtask 隔離模式
  Given 一個宣告 readonly_cli=yes 的已註冊 Agent 與目標工作目錄
  When 以 --isolation、WORKFLOW_ISOLATION 或 roles.conf isolation= 呼叫 wf-dispatch.sh 及四支調度入口（invoke-planner / invoke-auditor / invoke-swarm / invoke-reviewer）
  Then host-subtask 強制走 exit 5 宿主唯讀子任務隔離；auto 於 PATH 有 CLI 時走 external-cli、無 CLI 時自動降級 exit 5；未設定或 external-cli 於無 CLI 時維持 exit 3；非法值回傳非 0
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SBX_S01_1 | 以 `--isolation host-subtask`、`WORKFLOW_ISOLATION=host-subtask` 或 `roles.conf` `isolation=host-subtask` 調度 `readonly_cli=yes` 之 Agent，並驗證三層優先序 | `--dry-run` 輸出 `[DRY-RUN] isolation: host-subtask`；在清空外部 Agent CLI 的 `PATH` 下正式執行不報 exit 3，回傳結束碼 `5` 並保留 prompt 檔與候選路徑；同時設定三層來源時優先序嚴格為 `--isolation` > `WORKFLOW_ISOLATION` > `roles.conf` | 權限 | 新增 | integration | fake（於暫存目錄建立隔離 `roles.conf` 與清空 Agent CLI 之 `PATH`，以 `/bin/bash` 呼叫 `wf-dispatch.sh` 與 `invoke-planner.sh`） |
| SBX_S01_2 | `isolation=auto` 依 `PATH` 是否存在目標 CLI 自動在 `external-cli` 與 `host-subtask` 間切換，且未設定或 `external-cli` 維持既有 exit 3 | 設定 `isolation=auto` 時：`PATH` 含 mock CLI 則走 `external-cli` 並以結束碼 `0` 產出結果；`PATH` 不含該 CLI 則自動降級走 `host-subtask` 並回傳結束碼 `5`；未設 `isolation` 或設 `isolation=external-cli` 且 `PATH` 無該 CLI 時，仍回傳結束碼 `3` | 狀態轉換 | 新增 | integration | fake（於暫存目錄切換含／不含 mock CLI 之 `PATH`，以 `/bin/bash` 執行 `wf-dispatch.sh` 與 `invoke-auditor.sh`） |
| SBX_S01_3 | 非法 `isolation` 值遭攔截，且五支調度 CLI 皆接通 `--isolation` 與雙語 `--help` | `--isolation`、`WORKFLOW_ISOLATION` 或 `roles.conf` `isolation=` 傳入非法值（如 `yolo`、`invalid`）時回傳非 `0` 並印出錯誤；`wf-dispatch.sh`、`invoke-planner.sh`、`invoke-auditor.sh`、`invoke-swarm.sh`、`invoke-reviewer.sh` 均接受 `--isolation` 且於 `WORKFLOW_LANG=en` 與 `WORKFLOW_LANG=zh-TW` 的 `--help` 顯示 `--isolation` 說明 | 入口 | 新增 | integration | fake（以 `/bin/bash` subprocess 測試五支 CLI `--isolation` 傳遞、非法參數與雙語 `--help`） |

## SBX_S02 專案內自包含安裝與安全卸載（`--project-dir [--copy]`）及 `roles.conf` 自動探測

```gherkin
Scenario: 於沙盒允許的工作區根目錄內建立自包含 .workflow 執行環境與相對連結並支援自動探測與安全卸載
  Given 一個模擬沙盒工作區的空白專案目錄（無全域 ~/.config/workflow/roles.conf 與外部 Agent CLI）
  When 執行 install.sh --project-dir <dir> [--copy] [--isolation <mode>] 與 uninstall.sh --project-dir <dir>
  Then 於 <dir>/.workflow 建立完整結構與 roles.conf 並連至 <dir>/<agent_skills_subdir>，區內腳本免傳 --config/--agent 即可自動探測 roles.conf 並冪等重跑；uninstall.sh 僅移除經驗證連結與正則設定檔且絕不遞迴刪目錄
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SBX_S02_1 | `install.sh --non-interactive --project-dir <proj> --copy --agents claude` 建立沙盒內自包含目錄、相對連結並支援免旗標自動探測與冪等重跑 | 結束碼 `0`（重複執行亦冪等回傳 `0`）；`<proj>/.workflow/` 具備 `lib/`、`agents.d/`、`locales/`、所選 skill 目錄與 `<proj>/.workflow/roles.conf`（預設含 `isolation=host-subtask` 與 `inline_budget=32768`，可由 `--isolation` 覆寫）；`<proj>/.claude/skills/teamwork-workflow` 為指向 `../../.workflow/teamwork-workflow/skill` 之相對連結；在無全域 `roles.conf` 且無外部 CLI 之 `PATH` 下直接呼叫 `<proj>/.claude/skills/teamwork-workflow/scripts/invoke-planner.sh` 免傳 `--config`/`--agent` 即自動探測 `<proj>/.workflow/roles.conf` 並回傳結束碼 `5` | 入口 | 新增 | integration | fake（於暫存目錄模擬隔離 HOME 與空白專案目錄，以 `/bin/bash` 執行 `install.sh --project-dir --copy` 與複製後之 `invoke-planner.sh`） |
| SBX_S02_2 | 不帶 `--copy` 之 `--project-dir <proj>`、`--workdir` 自動探測 `<proj>/.workflow/roles.conf` 與 `WORKFLOW_HOME` 隔離保護 | `install.sh --non-interactive --project-dir <proj> --agents claude` 寫出 `<proj>/.workflow/roles.conf` 並建立 `<proj>/.claude/skills/*` 連結；未設 `--config`/`WORKFLOW_CONFIG`/`WORKFLOW_HOME` 時以 `--workdir <proj>` 呼叫原 repo `wf-dispatch.sh --dry-run` 自動讀取 `<proj>/.workflow/roles.conf`；顯式設定 `WORKFLOW_HOME` 時則不讀取 `<proj>/.workflow/roles.conf`（維持既有測試隔離契約），且 `wf_cfg_write_rag_ac` 與 `wf_format_cfg_content_ac` 既有 14/13 參數輸出維持逐位元組不變 | 正常 | 新增 | integration | fake（於暫存目錄以 `/bin/bash` 執行 `install.sh` 與 `wf-dispatch.sh --dry-run` 驗證探測與隔離） |
| SBX_S02_3 | `--copy` 未搭配 `--project-dir`、`--project-dir` 混用 `--home`、或目標存在實體衝突且未帶 `--backup` 時安全拒絕 | 三種無效或衝突呼叫皆回傳非 `0`、stderr 印出明確錯誤路徑或原因，且不覆寫既有實體衝突檔案 | 錯誤 | 新增 | integration | fake（於暫存目錄構造無效旗標組合與預先存在的實體衝突檔，以 `/bin/bash` 呼叫 `install.sh`） |
| SBX_S02_4 | `uninstall.sh --project-dir <proj>` 安全卸載專案級連結（支援 `--copy` 與非 `--copy`）、預設 dry-run 與拒絕刪目錄／外部連結 | 未帶 `--yes` 時僅預覽不刪檔；帶 `--yes` 時僅移除經驗證指向原 repo 或 `<proj>/.workflow/<skill>/skill` 的 symlink，保留實體目錄（含 `<proj>/.workflow/`）與指向外部的 symlink 並絕不遞迴刪目錄；搭配 `--purge-config` 時一併移除正則檔案 `<proj>/.workflow/roles.conf`，遇 symlink `roles.conf` 或混用 `--home` 時回傳非 `0` 拒絕 | 入口 | 新增 | integration | fake（於暫存目錄對 `--project-dir` 與 `--project-dir --copy` 安裝結果執行 `uninstall.sh` 預覽、移除、外部連結保護與 `--purge-config` 測試） |

## SBX_S03 純規劃／架構評估審計模式（`invoke-auditor.sh --mode plan`）

```gherkin
Scenario: 對純規劃或架構評估產出執行獨立唯讀審計而不誤檢尚未開始的程式碼實作進度
  Given 已通過檢核的 request.md、milestones.md 與純事實 review-pack.md
  When 執行 invoke-auditor.sh --mode plan 搭配 --review-pack（或測試缺漏與非法參數組合）
  Then 產出專注於規劃完整性、重大三條件、領域盲點與未驗證路徑揭露的審計 prompt 並通過 check-artifacts.sh audit；缺 --review-pack 或混用 --confirm-round 時回傳 exit 1
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SBX_S03_1 | `invoke-auditor.sh --mode plan` 搭配 `--review-pack`（及選配 `--round`、`--prev-audit`）執行預覽與完整審計驗證 | `--dry-run` 回傳 `0` 並印出 `[DRY-RUN] mode:       plan`；正式執行回傳 `0`，送出的審計 prompt 明確標示規劃與評估審查（Plan Audit）、要求核對 `request.md`/`milestones.md`/`review-pack.md`、重大三條件、領域盲點與未驗證外部路徑誠實揭露，且明確指示不檢查程式碼實作完成度；產出報告通過 `check-artifacts.sh audit` | 正常 | 新增 | integration | fake（於暫存目錄搭配 mock readonly CLI 與合規 `request.md`/`milestones.md`/`review-pack.md` 執行 `invoke-auditor.sh --mode plan`） |
| SBX_S03_2 | `--mode plan` 缺 `--review-pack`、混用 `--confirm-round` 或傳入非法 `--round` 時回傳 exit 1，且雙語 `--help` 顯示 `plan` 模式 | `--mode plan` 未傳 `--review-pack`、搭配 `--confirm-round`、或 `--round 0` / `--round abc` 時皆回傳結束碼 `1` 並於 stderr 指出原因；`WORKFLOW_LANG=en` 與 `WORKFLOW_LANG=zh-TW` 下 `invoke-auditor.sh --help` 皆列出 `plan` 模式 | 錯誤 | 新增 | integration | fake（以 `/bin/bash` 呼叫 `invoke-auditor.sh` 測試無效參數組合與雙語 `--help`） |

## SBX_S04 跨目錄內嵌、驗證器 `### [阻塞]` 修正、失敗候選檔保留與 Planner H1→H2 防呆

```gherkin
Scenario: 補強跨目錄內嵌與提示、修復 check-artifacts.sh 分類阻塞標題誤殺、保留驗證失敗候選檔並自動正規化 Planner 純標題偏移
  Given 位於 --workdir 內外的審計依據檔、各類 [阻塞] 標題／清單格式之審計報告，以及含純 H1 偏移或格式損壞的 Planner/Auditor 輸出
  When 執行 invoke-auditor.sh、check-artifacts.sh audit 與 invoke-planner.sh
  Then 預設預算維持相容且可由設定覆寫並內嵌 CHECKLIST、合法 ### [阻塞] 分類清單通過而缺證據或跨項借證據仍阻斷、驗證失敗保留 .rejected 除錯檔，且純 H1 偏移自動正規化通過
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SBX_S04_1 | `invoke-auditor.sh` 維持預設 `8192` 相容、支援 `roles.conf` `inline_budget`／`WORKFLOW_INLINE_BUDGET` 覆寫、內嵌 `CHECKLIST` 並對外部超預算檔發出提醒 | 未設定時 `--dry-run` 預設 `inline-budget` 仍為 `8192`（Planner 為 `16384`）；`roles.conf` 設 `inline_budget=32768` 或設 `WORKFLOW_INLINE_BUDGET` 時自動套用（CLI `--inline-budget` 最高優先）並將 `CHECKLIST` 內嵌至 prompt；當位於 `--workdir` 外的輸入檔因超預算未能內嵌時，stderr 輸出跨目錄讀取提醒且不阻斷執行 | 邊界 | 新增 | integration | fake（於暫存目錄搭配外部依據檔、`roles.conf` `inline_budget` 與 mock CLI 執行 `invoke-auditor.sh`） |
| SBX_S04_2 | `check-artifacts.sh audit` 正確驗證 `### [阻塞]` 純分類標題下之清單與無標籤子清單，同時攔截缺證據項與跨 `[建議]` 借證據 | (1) `### [阻塞]` 純分類標題下接多條皆含結構化證據之 `- ` 清單，以及 `### [阻塞] <問題>` 下接 `- 位置：scripts/foo.sh:42` 子清單時，回傳 `0`；(2) 分類標題下任一條阻塞清單缺證據、分類標題下無阻塞項卻判 `需修正`、或 `### [阻塞] <問題>` 後緊接 `- [建議] ...（scripts/ok.sh:10）` 時，皆回傳 `1`，且 stderr 保留 `missing structured evidence` 並印出兩種合法證據格式範例 | 正常 | 新增 | unit | fake（於暫存目錄產生合規與違規審計報告 Markdown，以 `/bin/bash` 執行 `check-artifacts.sh audit`） |
| SBX_S04_3 | `invoke-auditor.sh` 與 `invoke-planner.sh` 於 `check-artifacts.sh` 驗證失敗時保留 `${OUTPUT}.rejected` 且不覆寫既有正式輸出 | 當預先存在舊版正式 `$OUTPUT`（內容為 `prior`）且 mock CLI 輸出不合規內容導致 `check-artifacts.sh` 失敗時，兩支腳本皆回傳非 `0`、原 `$OUTPUT` 內容維持 `prior` 不變、未通過之原始輸出完整保留於 `${OUTPUT}.rejected`，且 stderr 印出 `.rejected` 檔案路徑 | 狀態轉換 | 新增 | integration | fake（於暫存目錄搭配輸出不合規內容之 mock CLI 執行 `invoke-auditor.sh` 與 `invoke-planner.sh`） |
| SBX_S04_4 | `invoke-planner.sh` prompt 含 `# Milestones:` 首行骨架，並自動正規化純 H1→H2 固定章節偏移而不放行缺章節損壞輸出 | Planner prompt 明確包含 `# Milestones:` 首行範例與禁止將四個 `##` 章節升為 `#` 之規則；當 mock Planner 輸出四個單井號 `# 規劃總覽`／`# 介面契約與共用規範`／`# 里程碑清單`／`# 平行工作軌與風險控管` 與 `## M1:`（程式碼區塊內含 `# comment`）時，`invoke-planner.sh` 自動正規化標題層級（程式碼區塊與內文不變）並通過 `check-artifacts.sh milestones` 回傳 `0`；若缺任一固定章節仍回傳非 `0` 並保留 `${OUTPUT}.rejected` | 邊界 | 新增 | integration | fake（於暫存目錄以輸出 H1 偏移與缺章節損壞內容之 mock Planner CLI 執行 `invoke-planner.sh`） |

## SBX_S05 核心規範文件同步與全套專案品質門禁

```gherkin
Scenario: 核心規範文件同步沙盒調度、自包含安裝與純規劃審計規範並通過專案全部靜態與動態門禁
  Given 更新後的 teamwork-workflow 核心文件、README.md 與全部 Shell/Python 腳本
  When 檢查文件條款並執行 doc-size-gate.sh、check-agent-neutrality.sh、bash -n 與既有測試套件
  Then 核心文件一致記錄新機制與去識別化掃描原則、保留獨立唯讀反自審護欄，且不含 << 與全套品質門禁皆以 exit 0 通過
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| SBX_S05_1 | 核心文件同步 `--isolation`、`--project-dir --copy`、`--mode plan`、共同上層 `--workdir` 與敏感掃描去識別化原則 | `teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/runtime-adapters.md`、`teamwork-workflow/teamwork-spec.md` 與 `README.md` 一致記載上述機制與敏感掃描僅輸出鍵名位置（不印憑證原值）原則，且明確保留獨立唯讀、禁止同對話自審護欄 | 正常 | 新增 | integration | fake（直接讀取 repo 內四份規範文件核對關鍵條款與旗標名稱） |
| SBX_S05_2 | 無 `<<` 靜態契約、`bash -n`、`doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci` 與既有核心測試套件全綠 | 全部受影響 `.sh` 腳本不含 `<<` 且通過 `/bin/bash -n`；`workflow-qa/doc-size-gate.sh --ci`、`workflow-qa/check-agent-neutrality.sh --ci`、`teamwork-workflow/tests/test-entries.sh`、`teamwork-workflow/tests/selftest.sh`、`tests/test-installer.sh` 與 `tests/test-uninstall.sh` 皆回傳結束碼 `0` | 入口 | 既有 | integration | fake（於 repo 根目錄以 `/bin/bash` 執行靜態檢查、兩項品質門禁與既有測試套件） |
