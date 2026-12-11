# 規劃書：tw-ctx-opt-s2（Teamwork Workflow Context 節省優化 Stage 2 — P1 減負與跨模型調度）

- **主題**：`tw-ctx-opt-s2`
- **整合分支**：`feat/tw-ctx-opt-s2`（起點 `main` `90fe4f6`）
- **驗收規格**：`docs/acceptance/tw-ctx-opt-s2.md`（ID 前綴 `TWS2`，v1 規格 commit `12a9166f565d8fc8fb8d91198b5f943797e84fdb`）
- **核准紀錄（核准後建立）**：`../workflow-records/tw-ctx-opt-s2/acceptance-approval-v1.md`
- **完整驗證指令**：
  ```bash
  /bin/bash tests/run-all.sh
  ```
  並搭配完整 `ac_trace.py --run`（含 `--verify-chain`，禁用 `--cases` 與 `--regression`）。

## 階段拆解

本階段屬單一內聚調度／減負與文件門禁升級，合併為單一階段 `p1` 批次實作與送審（全部 commit 均帶 `Phase: tw-ctx-opt-s2-p1` trailer），流程與各關卡核對不省略。

### p1：約束快取過濾、MCP 隔離與 3C 降階、骨架生成、文件去重與大小門禁擴展

| 欄位 | 內容 |
|---|---|
| 範圍 | `teamwork-workflow/skill/scripts/slice-milestone.sh`、`teamwork-workflow/skill/scripts/pre-audit.sh`、`teamwork-workflow/skill/scripts/invoke-auditor.sh`、`teamwork-workflow/skill/scripts/scaffold-artifact.sh`（新增）、`lib/wf-dispatch.sh`、`agents.d/claude.sh`、`agents.d/codex.sh`、`teamwork-workflow/skill/SKILL.md`、`teamwork-workflow/skill/references/roles.md`、`teamwork-workflow/skill/references/artifacts.md`、`teamwork-workflow/skill/references/memory-rag.md`（新增）、`workflow-qa/doc-size-limits.conf`、`workflow-qa/neutrality-targets.conf`、`docs/acceptance/tw-ctx-opt-s2.tests.md`（新增）、`tests/test_tw_ctx_opt_s2_bdd.py`（新增） |
| 前置階段 | 無 |
| 共用檔案負責者 | p1（單一階段） |
| 允許開始條件 | v1 規格獲使用者核准、完成 `acceptance-approval-v1.md` 並通過 `--verify-chain`、且 `tw-ctx-opt-s2-base-v1` 已建立 |
| 完成條件 | 讓 `TWS2_S01_1`–`TWS2_S04_2`（10 個新增案例）由紅轉綠，且 `TWS2_S04_3` 與 `/bin/bash tests/run-all.sh` 全數通過 |
