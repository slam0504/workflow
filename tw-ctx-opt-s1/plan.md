# 規劃書：tw-ctx-opt-s1（Teamwork Workflow Context 節省優化 Stage 1 — P0 核心）

- **主題**：`tw-ctx-opt-s1`
- **整合分支**：`feat/tw-ctx-opt-s1`（起點 `main` `a0ae1bc`）
- **驗收規格**：`docs/acceptance/tw-ctx-opt-s1.md`（ID 前綴 `TWS1`，v1 規格 commit `a4a1beb9c62a488d22307f713e17adc27f43a0c5`）
- **核准紀錄（核准後建立）**：`../workflow-records/tw-ctx-opt-s1/acceptance-approval-v1.md`
- **完整驗證指令**：
  ```bash
  /bin/bash tests/run-all.sh
  ```
  並搭配完整 `ac_trace.py --run`（含 `--verify-chain`，禁用 `--cases` 與 `--regression`）。

## 階段拆解

本階段屬單一內聚工具鏈與 SOP 契約更新（無高風險金流／權限／刪資料異動），依 `git-branch-workflow` 4.1 合併為單一階段 `p1` 批次實作與送審，流程與各關卡核對不省略。

### p1：Stage 1 核心腳本、調度擴充、雙語說明與 SOP 同步

| 欄位 | 內容 |
|---|---|
| 範圍 | `teamwork-workflow/skill/scripts/slice-milestone.sh`（新增）、`teamwork-workflow/skill/scripts/pre-audit.sh`（新增）、`teamwork-workflow/skill/scripts/invoke-auditor.sh`、`teamwork-workflow/skill/scripts/invoke-planner.sh`、`locales/en.sh`、`locales/zh-TW.sh`、`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/roles.md`、`teamwork-workflow/teamwork-spec.md`、`docs/acceptance/tw-ctx-opt-s1.tests.md`（新增）、`tests/test_tw_ctx_opt_s1_bdd.py`（新增） |
| 前置階段 | 無 |
| 共用檔案負責者 | p1（單一階段） |
| 允許開始條件 | v1 規格獲使用者核准、完成 `acceptance-approval-v1.md` 並通過 `--verify-chain`、且 `tw-ctx-opt-s1-base-v1` 已建立 |
| 完成條件 | 讓 `TWS1_S01_1`、`TWS1_S01_2`、`TWS1_S01_3`、`TWS1_S02_1`、`TWS1_S02_2`、`TWS1_S02_3`、`TWS1_S02_4`、`TWS1_S03_1`、`TWS1_S03_2`、`TWS1_S03_3`、`TWS1_S03_4`、`TWS1_S04_1` 由紅轉綠，且 `TWS1_S04_2` 與 `/bin/bash tests/run-all.sh` 全數通過 |
