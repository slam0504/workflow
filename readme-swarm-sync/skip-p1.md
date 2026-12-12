# Audit Skip Record: readme-swarm-sync-p1

## 跳過理由
- 符合白名單項目：純文件（根目錄 `README.md`）
- 說明：僅於根目錄 `README.md` 同步補充已合併之 `invoke-swarm.sh` 入口與最新測試套件數（11 → 20），無任何程式碼、腳本、測試或規範語意變更，符合 `git-branch-workflow-draft.md` v0.9.2 第 4.4 節白名單免審條件。

## 變更檔案清單
- `README.md`

## 自核證據
- `git -C ../workflow-readme-p1 diff --name-only readme-swarm-sync-base-v1..HEAD` -> exit 0（僅 `README.md`）
- `git -C ../workflow-readme-p1 diff --check readme-swarm-sync-base-v1..HEAD` -> exit 0
- `/bin/bash workflow-qa/check-agent-neutrality.sh --ci` -> exit 0
- `/bin/bash workflow-qa/doc-size-gate.sh --ci` -> exit 0
- `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_cli_i18n_bdd.py` -> exit 0（14/14 OK）
