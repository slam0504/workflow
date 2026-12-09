# Audit Skip Record: readme-sync-p1

## 跳過理由
- 符合白名單項目：純文件（根目錄 `README.md`）
- 說明：僅同步根目錄 `README.md` 中既有章節之過期版本號（`v0.9.1` → `v0.9.2`）與既有自動化測試項目數（`sim-v0.6.sh` 68 → 90 項、`selftest.sh` 64 → 148 項），無任何程式碼、腳本、測試或規範語意變更，符合 `git-branch-workflow-draft.md` v0.9.2 第 4.4 節白名單免審條件。

## 變更檔案清單
- `README.md`

## 自核證據
- 執行的機械檢查指令：
  - `git -C /Users/eason/playground/workflow-readme-p1 diff --name-only readme-sync-base-v1..HEAD` -> exit 0（僅輸出 `README.md`）
  - `git -C /Users/eason/playground/workflow-readme-p1 diff --check` -> exit 0（無空白／格式錯誤）
  - `/bin/bash /Users/eason/playground/workflow-readme-p1/workflow-qa/doc-size-gate.sh --ci` -> exit 0（三個核心規範檔皆通過大小與 symlink 門禁）
