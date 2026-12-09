# 規劃書：`readme-sync`（根目錄 `README.md` 版本號與測試數同步）

- **Topic**：`readme-sync`
- **整合分支**：`feat/readme-sync`（整合 worktree：`../workflow-int-readme`）
- **起點基準**：`main`（`e2f458f`）
- **規劃書版本**：`readme-sync-plan-v1`
- **共同起點 Tag**：`readme-sync-base-v1`
- **免審資格**：符合 v0.9.2 草案 4.4 白名單（僅修改單一純文件 `README.md`，無程式碼／腳本／測試變更，不改動規範語意），採 `Skip-Review`＋`Skip-Reviewed-SHA` 留痕流程。

## 階段 p1：`feat/readme-sync-p1-docs`（worktree：`../workflow-readme-p1`）
- **範圍**：僅根目錄 `README.md`
- **前置階段**：無
- **共用檔案負責者**：`p1` 專屬修改 `README.md`
- **允許開始條件**：`readme-sync-base-v1` 已建立並推送
- **完成條件**：
  1. 同步 `git-branch-workflow` 區塊版本號（`v0.9.1` → `v0.9.2`）與測試數（`sim-v0.6.sh` `68 項` → `90 項`，補充 v0.9.2 變更摘要）。
  2. 同步 `teamwork-workflow` 區塊測試數（`selftest.sh` `64 項` → `148 項`，反映 P0 護欄與三項契約變更檢核）。
  3. 僅修改 `README.md`（`git diff --name-only` 驗證），通過 `git diff --check` 與 `/bin/bash workflow-qa/doc-size-gate.sh --ci`。
  4. 寫入 `workflow-records/readme-sync/handoff-p1.md` 與 `workflow-records/readme-sync/skip-p1.md`（通過 `bash teamwork-workflow/skill/scripts/check-artifacts.sh skip` 驗證）。
