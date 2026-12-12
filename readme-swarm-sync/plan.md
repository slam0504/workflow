# 規劃書：根目錄 README.md 同步前置平行探勘資訊（readme-swarm-sync）

- 主題：`readme-swarm-sync`
- 整合分支：`feat/readme-swarm-sync`
- 規劃書 Tag：`readme-swarm-sync-plan-v1`
- 共同起點 Tag：`readme-swarm-sync-base-v1`（`f62c91b`）
- 驗證指令：`/bin/bash workflow-qa/check-agent-neutrality.sh --ci && /bin/bash workflow-qa/doc-size-gate.sh --ci && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p test_cli_i18n_bdd.py`

## 階段清單

### p1: 根目錄 README.md 純文件同步（`feat/readme-swarm-sync-p1-docs`）
- 範圍：`README.md`（白名單純文件免審 `Skip-Review`）
- 前置階段：無
- 完成條件：同步 `invoke-swarm.sh` 與最新測試套件數，通過 `check-agent-neutrality.sh --ci`、`doc-size-gate.sh --ci`、`test_cli_i18n_bdd.py` 與 `check-artifacts.sh skip`。
