# 規劃書：tw-ctx-opt-s3（Teamwork Workflow Context 節省優化 Stage 3 — P2 事件驅動巡檢與 Context-Aware Self-Succession）

- **主題**：`tw-ctx-opt-s3`
- **整合分支**：`feat/tw-ctx-opt-s3`（起點 `main` `9603649`）
- **驗收規格**：`docs/acceptance/tw-ctx-opt-s3.md`（ID 前綴 `TWS3`，v1 規格 commit `af9e8d560f91a40be0750a92e71c5d1fe17c5f3a`）
- **核准紀錄**：`../workflow-records/tw-ctx-opt-s3/acceptance-approval-v1.md`
- **完整驗證指令**：
  ```bash
  /bin/bash tests/run-all.sh
  ```
  並搭配完整 `ac_trace.py --run`（含 `--verify-chain`，禁用 `--cases` 與 `--regression`）。

## 階段拆解

本階段屬單一內聚調度與自我接班門檻優化，合併為單一階段 `p1` 批次實作與送審（全部 commit 均帶 `Phase: tw-ctx-opt-s3-p1` trailer），流程與各關卡核對不省略。

### p1：`check-stale.sh --alert-only`、事件驅動巡檢與 Context-Aware Self-Succession 規範同步

| 欄位 | 內容 |
|---|---|
| 範圍 | `teamwork-workflow/skill/scripts/check-stale.sh`、`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/teamwork-spec.md`、`teamwork-workflow/skill/references/runtime-adapters.md`、`teamwork-workflow/skill/references/roles.md`、`docs/acceptance/tw-ctx-opt-s3.tests.md`（新增）、`tests/test_tw_ctx_opt_s3_bdd.py`（新增） |
| 前置階段 | 無 |
| 共用檔案負責者 | p1（單一階段） |
| 允許開始條件 | v1 規格獲使用者核准、完成 `acceptance-approval-v1.md` 並通過 `--verify-chain`、且 `tw-ctx-opt-s3-base-v1` 已建立 |
| 完成條件 | 讓 `TWS3_S01_1`–`TWS3_S02_2`（4 個新增案例）由紅轉綠，且 `TWS3_S03_1` 與 `/bin/bash tests/run-all.sh` 全數通過 |
