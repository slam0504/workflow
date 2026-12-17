# 核准紀錄：單一 Agent 沙盒環境調度、專案自包含安裝與純規劃審計補強 v1

- 版本：v1
- 規格路徑：docs/acceptance/sandbox-subtask-compat.md
- 規格 commit：117a031b259bb1e39cd6b37893c15b638cc5429e
- 規格雜湊：5e12ed0224d868d4796699d4b3a45deb2e2876e8
- 核准日期：2026-12-17
- 使用者原話：「核准 v1 規格（commit 117a031）」
- 核准範圍：新增 15、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 15、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | SBX_S01_1 | 以 `--isolation host-subtask`、`WORKFLOW_ISOLATION=host-subtask` 或 `roles.conf` `isolation=host-subtask` 調度 `readonly_cli=yes` 之 Agent，並驗證三層優先序 | `pe-otel-plan` 問題紀錄第 4、16 點與 `lib/wf-dispatch.sh` 隔離契約 |
| 新增 | SBX_S01_2 | `isolation=auto` 依 `PATH` 是否存在目標 CLI 自動在 `external-cli` 與 `host-subtask` 間切換，且未設定或 `external-cli` 維持既有 exit 3 | `pe-otel-plan` 問題紀錄第 4 點與既有 exit 3 向後相容契約 |
| 新增 | SBX_S01_3 | 非法 `isolation` 值遭攔截，且五支調度 CLI 皆接通 `--isolation` 與雙語 `--help` | `pe-otel-plan` 問題紀錄第 4 點與 `locales/*.sh` 雙語 CLI 契約 |
| 新增 | SBX_S02_1 | `install.sh --non-interactive --project-dir <proj> --copy --agents claude` 建立沙盒內自包含目錄、相對連結並支援免旗標自動探測與冪等重跑 | `pe-otel-plan` 問題紀錄第 1、2、3 點與沙盒目錄結構依賴 |
| 新增 | SBX_S02_2 | 不帶 `--copy` 之 `--project-dir <proj>`、`--workdir` 自動探測 `<proj>/.workflow/roles.conf` 與 `WORKFLOW_HOME` 隔離保護 | `pe-otel-plan` 問題紀錄第 3 點與 `tests/test-rag-config.sh` 逐位元組相容契約 |
| 新增 | SBX_S02_3 | `--copy` 未搭配 `--project-dir`、`--project-dir` 混用 `--home`、或目標存在實體衝突且未帶 `--backup` 時安全拒絕 | `install.sh` 衝突保護契約 |
| 新增 | SBX_S02_4 | `uninstall.sh --project-dir <proj>` 安全卸載專案級連結（支援 `--copy` 與非 `--copy`）、預設 dry-run 與拒絕刪目錄／外部連結 | `uninstall.sh` 安全卸載鐵律（絕不遞迴刪除目錄） |
| 新增 | SBX_S03_1 | `invoke-auditor.sh --mode plan` 搭配 `--review-pack`（及選配 `--round`、`--prev-audit`）執行預覽與完整審計驗證 | `pe-otel-plan` 問題紀錄第 8、9 點與 `SKILL.md` 規劃預審契約 |
| 新增 | SBX_S03_2 | `--mode plan` 缺 `--review-pack`、混用 `--confirm-round` 或傳入非法 `--round` 時回傳 exit 1，且雙語 `--help` 顯示 `plan` 模式 | `pe-otel-plan` 問題紀錄第 8、9 點與 `invoke-auditor.sh` 參數檢核契約 |
| 新增 | SBX_S04_1 | `invoke-auditor.sh` 維持預設 `8192` 相容、支援 `roles.conf` `inline_budget`／`WORKFLOW_INLINE_BUDGET` 覆寫、內嵌 `CHECKLIST` 並對外部超預算檔發出提醒 | `pe-otel-plan` 問題紀錄第 7、11 點與 `T9.3`／`TWS1_S03` 相容契約 |
| 新增 | SBX_S04_2 | `check-artifacts.sh audit` 正確驗證 `### [阻塞]` 純分類標題下之清單與無標籤子清單，同時攔截缺證據項與跨 `[建議]` 借證據 | `pe-otel-plan` 問題紀錄第 12 點與 `selftest.sh:546-554` 防跨項借證據契約 |
| 新增 | SBX_S04_3 | `invoke-auditor.sh` 與 `invoke-planner.sh` 於 `check-artifacts.sh` 驗證失敗時保留 `${OUTPUT}.rejected` 且不覆寫既有正式輸出 | `pe-otel-plan` 問題紀錄第 13 點與 `T5.12a` 保護既有報告契約 |
| 新增 | SBX_S04_4 | `invoke-planner.sh` prompt 含 `# Milestones:` 首行骨架，並自動正規化純 H1→H2 固定章節偏移而不放行缺章節損壞輸出 | `pe-otel-plan` 問題紀錄第 6 點 |
| 新增 | SBX_S05_1 | 核心文件同步 `--isolation`、`--project-dir --copy`、`--mode plan`、共同上層 `--workdir` 與敏感掃描去識別化原則 | `pe-otel-plan` 問題紀錄第 7、11、14 點與核心文件一致性 |
| 新增 | SBX_S05_2 | 無 `<<` 靜態契約、`bash -n`、`doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci` 與既有核心測試套件全綠 | `workflow-qa` 品質守門與專案回歸測試契約 |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 初版規格建立 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 初版規格建立 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| SBX_S01_1 | 160f0d2a87d1c87ef3d0ec7f3711e1f3b255579bc7638ca5e04133eac4f57e6a | 有效 | v1 |
| SBX_S01_2 | 3b00365268400813568390c301bf6b0b4dd3cbbb0fc0123a2ed3ffac8fad035f | 有效 | v1 |
| SBX_S01_3 | e212d722e8324bd5539c231079a5fc46be1e98d601c3b528b378938b9b892d23 | 有效 | v1 |
| SBX_S02_1 | 7982de9250696baa6a7f3ed51fa30b248496768688dbd5412b6248f135edd978 | 有效 | v1 |
| SBX_S02_2 | 059ece904c7d096c573e64f6b7aa246c7acbe7ba38e4fcaa79a856c19fd4054b | 有效 | v1 |
| SBX_S02_3 | 076871f964411c10ba7304a0640990c8c489a82c0cb50f463f7fa10187a82632 | 有效 | v1 |
| SBX_S02_4 | faed73d60c59436d90e1bc490ea188c2bae8fdf7c1f327e9cde5380884c668c3 | 有效 | v1 |
| SBX_S03_1 | 9ddc2d8ad612f5b12153c074959afbddf7e88b343ad99c185963cfa4cfab337e | 有效 | v1 |
| SBX_S03_2 | 2df1994606816a12e8bcf2cc4b05ad3ba0f3508582732ea7f4b5860ec9785d76 | 有效 | v1 |
| SBX_S04_1 | 2520fedcd52d8b9187cad718cba31c292822a3146259f507ce07e2b6ac10423b | 有效 | v1 |
| SBX_S04_2 | 3ebc66ddad550e8db780ed950919517394ab33e81c8b09f3ef7d06faccf86623 | 有效 | v1 |
| SBX_S04_3 | 3bd129e5d62e7d4be422fcb46736dbf38719007def1c06334fddaa28e03584f3 | 有效 | v1 |
| SBX_S04_4 | 49bda666e5f83d1a49a85a5f97fd6977b916b2d3e2473c359fec5b51f62c95cc | 有效 | v1 |
| SBX_S05_1 | a2dc11eca7fa31d4afc22d0c797682108bf0a251812f7702660520b2ffe3a936 | 有效 | v1 |
| SBX_S05_2 | 55bfe01db4be2ef1e89f37ced03f6f2175fd4dd8541c16f534d52e60d1199d13 | 有效 | v1 |
| 區段：開頭 | cd4528e120afae7eb2d00e27e7bb761f2207c4e174a03e043c547d2059c32387 | 有效 | v1 |
| 區段：案例展開檢查清單 | 7a7224e9f3744360791e037a17067e2257ee1dc8249171b7e87aea6cf3449efb | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 08d703314c0213e6ed881f4e041c9612ac8e16ceefea3f1a8309b5625e8c901a | 有效 | v1 |
