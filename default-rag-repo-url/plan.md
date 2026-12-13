# Plan: default-rag-repo-url

## 目標
將 `install.sh` 的 `DEFAULT_RAG_REPO_URL` 由 `https://github.com/slam0504/ai-harness.git` 更新為公開版 `https://github.com/slam0504/rag-harness.git`，並於 `tests/test-rag-installer.sh` 補齊預設 URL 驗證（含 `--dry-run` 自動 clone 預設 URL 斷言），維持既有 `--rag-repo-url` 覆寫、MCP Server 名稱 `ai-harness-rag` 及全部測試通過。

## 驗證指令
- `/bin/bash tests/run-all.sh`

## 階段清單

| 階段 | 範圍 | 前置階段 | 共用檔案負責者 | 允許開始條件 | 完成條件 |
|---|---|---|---|---|---|
| `default-rag-repo-url-p1` | `install.sh`、`tests/test-rag-installer.sh` | 無 | `p1` | `default-rag-repo-url-base-v1` 已建立 | `install.sh` 的 `DEFAULT_RAG_REPO_URL` 更新為 `https://github.com/slam0504/rag-harness.git`；`tests/test-rag-installer.sh` 新增自動化斷言驗證未傳 `--rag-repo-url` 時預設使用 `https://github.com/slam0504/rag-harness.git`（並保留 `--rag-repo-url` 覆寫驗證）；`/bin/bash tests/scan-quiet.sh /bin/bash tests/test-rag-installer.sh` 與 `/bin/bash tests/run-all.sh` 全數通過。 |
