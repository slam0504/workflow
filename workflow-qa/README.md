# workflow-qa

跨工作流（`teamwork-workflow`、`git-branch-workflow`、`bdd-acceptance`）共用的品質門禁與自動化檢查工具，相容 macOS 內建 `/bin/bash`（3.2）與 Linux bash。

## 目錄內容

| 檔案 | 用途 |
|---|---|
| `doc-size-gate.sh` | 核心規範／入口文件大小上限門禁腳本（支援 `--staged` 與 `--ci` 模式） |
| `doc-size-limits.conf` | 大小上限設定檔（`key=value`，單位為 bytes） |
| `tests/test-doc-size-gate.sh` | 隔離暫存 repo 的自動化正／負向測試腳本 |

## 設定檔格式（`doc-size-limits.conf`）

純文字 `key=value` 格式，支援 `#` 註解行與空白行：

```text
teamwork-workflow/skill/SKILL.md=16000
teamwork-workflow/teamwork-spec.md=24000
git-branch-workflow/skill/SKILL.md=20000
bdd-acceptance/skill/SKILL.md=36000
```

- 左側為相對於 repo 根目錄的檔案路徑（支援 UTF-8 檔名）。
- 右側為位元組（bytes）上限，必須為大於 `0` 的純整數且不超過 12 位數（防止 bash 3.2 整數溢位）。

## 使用方式

### 1. Pre-commit 模式（`--staged`，預設）

檢查 git index 中待提交的檔案大小：

```bash
bash workflow-qa/doc-size-gate.sh --staged
```

- 設定檔優先讀取 `HEAD:workflow-qa/doc-size-limits.conf`（防止同一個 commit 同時調高上限與加大文件）；僅在 `HEAD` 尚未包含該設定檔時退回讀取 index／工作目錄。
- 若檔案已超過上限，與 `HEAD` 版本比對：允許縮小或持平（`staged <= HEAD`），禁止繼續變大（`staged > HEAD`）。

### 2. CI 模式（`--ci`）

檢查工作目錄中所有列管檔案是否存在、是否為一般檔案且未超過上限：

```bash
bash workflow-qa/doc-size-gate.sh --ci
```

- 明確拒絕 symlink（目標檔或設定檔為 symlink 時立即失敗），防止以符號連結繞過檢查。

### 3. 安裝為本機 `pre-commit` hook

在 repo（或任一 linked worktree）根目錄透過 git 查詢有效的 hooks 目錄，避免直接寫入 `.git/hooks/pre-commit`（linked worktree 中 `.git` 是一般檔案而非目錄；使用 `git rev-parse --git-path hooks` 亦可自動支援 `core.hooksPath` 設定）：

```bash
HOOKS_DIR="$(git rev-parse --git-path hooks)"
HOOK_FILE="${HOOKS_DIR}/pre-commit"
mkdir -p "$HOOKS_DIR"

if [ -e "$HOOK_FILE" ]; then
  echo "已存在 ${HOOK_FILE}，請依下方說明手動整合（勿直接 >> 附加）"
else
  cat <<'EOF' > "$HOOK_FILE"
#!/bin/bash
bash workflow-qa/doc-size-gate.sh --staged || exit 1
EOF
  chmod +x "$HOOK_FILE"
fi
```

- **若 `"$HOOKS_DIR/pre-commit"` 已存在時的整合方式**：
  - 不可直接用 `>>` 附加在檔案尾端（既有腳本若含有 `exit 0`、`exec ...` 或非 bash 直譯器，附加內容將不會執行或導致語法錯誤），也不可直接覆蓋。
  - 若為純 shell hook 腳本：請人工檢視 `"$HOOKS_DIR/pre-commit"`，將 `bash workflow-qa/doc-size-gate.sh --staged || exit 1` 插入既有最後的 `exit 0` 或 `exec ...` 之前（或將原檔改名為 `pre-commit.local` 後由新 `pre-commit` 依序呼叫兩者）。
  - 若專案已使用 hook 管理工具（如 `pre-commit`、Husky、Lefthook）：請改將 `bash workflow-qa/doc-size-gate.sh --staged` 加入對應設定檔，而非手動修改產生的 hook 檔。

## 測試與驗證

```bash
for f in workflow-qa/doc-size-gate.sh workflow-qa/tests/test-doc-size-gate.sh; do /bin/bash -n "$f"; done
/bin/bash workflow-qa/tests/test-doc-size-gate.sh
/bin/bash workflow-qa/doc-size-gate.sh --ci
```
