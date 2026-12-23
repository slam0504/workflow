# 規劃書：planner-arch-principles（v1）

- Topic：`planner-arch-principles`
- 規劃定稿 tag：`planner-arch-principles-plan-v1`
- 共同起點 tag：`planner-arch-principles-base-v1`
- 目標：在 `teamwork-workflow` 的 Planner 規範文件（`roles.md`）與實際產出 prompt 的腳本（`invoke-planner.sh`）補上一句條件式程式專案架構原則（BDD Use Case、DDD Domain 邊界、Clean Architecture 單向依賴），並補對應自動化斷言於 `test-entries.sh`。

## 驗證指令

```bash
/bin/bash workflow-qa/doc-size-gate.sh --ci \
  && /bin/bash workflow-qa/check-agent-neutrality.sh --ci \
  && /bin/bash teamwork-workflow/tests/test-entries.sh \
  && /bin/bash teamwork-workflow/tests/selftest.sh \
  && /bin/bash tests/run-all.sh
```

## 階段表

### p1：`feat/planner-arch-principles-p1-prompt`

| 欄位 | 內容 |
|---|---|
| 範圍（允許修改檔案） | `teamwork-workflow/skill/references/roles.md`、`teamwork-workflow/skill/scripts/invoke-planner.sh`、`teamwork-workflow/tests/test-entries.sh` |
| 前置階段 | 無 |
| 共用檔案負責者 | p1 單獨負責上述 3 檔 |
| 允許開始條件 | `planner-arch-principles-base-v1` 已建立並推送至 `origin` |
| 完成條件 | 1. `roles.md` 的 Planner `## 介面契約與共用規範` 說明補上條件式原則（程式專案須依 BDD 行為規格與商業邏輯界定 Use Case、DDD Domain 邊界與高內聚低耦合的 Clean Architecture 單向依賴）；2. `invoke-planner.sh` 的 `write_planner_prompt` 在「嚴格規則：」下補入對應一句；3. `test-entries.sh` 補上檢查 `planner_prompt` 包含該原則關鍵詞的斷言；4. `doc-size-gate.sh --ci`、`check-agent-neutrality.sh --ci`、`test-entries.sh`、`selftest.sh` 與 `tests/run-all.sh` 全數通過。 |
