# 交接紀錄：claude-dd-p0-p1-teamwork

- **目前狀態**：待審查（第 3 輪修正，分支：`feat/claude-dd-p0-p1-teamwork`，最新 SHA：`99a7b76d4cdc21a9f65815742bec1bcee0670144`）
- **目前整合分支基準**：`feat/claude-dd-p0`（`ece133700bdbda347bc3bf8389fe095a0e7cddb4`）
- **基準起點（共同起點）**：`claude-dd-p0-base-v1`（`9cdfd7d3e62adf6cce0620912d2d5f411e92f1e8`）
- **相關連結**：規劃書 `claude-dd-p0-plan-v1` ｜ 票單 `claude-dd-p0-plan-v1` ｜ 前輪審查紀錄 `review-p1-r1.md`、`review-p1-r2.md`（均已修正，待第 3 輪 Codex 審查）

## 1. 已做的決定
- **`SKILL.md` 標題去宿主禁字與檔案大小控制**：將 `SKILL.md` 標題由 `Teamwork Workflow` 改為 `Teamwork 協作工作流`，並將詳盡檢查清單與格式規範下沉至 `references/{audit-checklist.md,roles.md,artifacts.md}`，使 `SKILL.md`（`9108` bytes < 16,000）與 `teamwork-spec.md`（`10261` bytes < 24,000）遠低於門檻，且通過全 11 個宿主禁字檢查。
- **`check-artifacts.sh` 擴充且保持 Bash 3.2 與 POSIX/mawk awk 相容**：
  - `milestones` 模式支援半號插隊（`### M<N>.5:` 必含非空 `- **子任務**` 條目），整數里程碑須含 `- **子任務**` 或同時具備 `- **目標**` 與 `- **自動化驗收指令**`，並檢核 `Plan-Audit-Status` 僅允許 `reviewed` 或 `unreviewed (user-override)`。
  - `audit` 模式（第 3 輪依 `review-p1-r2.md` 阻塞 #2 強化）：保留結論行與 `unreviewed` 偽裝檢查；忽略 fenced code block（```` ``` ```` / `~~~`），偵測所有清單（`- [阻塞]`、`* [阻塞]`、`1. [阻塞]`、含粗體）與標題（`#{1,6} .*\[阻塞\]`）開頭的阻塞項目並依所屬縮排續行或小節內文（至下一個標題／頂層清單項／阻塞項為止）收集區塊；要求嚴格結構化證據（明確檔案路徑搭配行號／區間／錨點或反引號路徑搭配明確行號標示，或明確標記 `證據：`／`命令：`／`實測：`＋反引號指令含空白／`/`／`-`／`.`＋反引號外數字退出碼），不再把 `` `Error` `` 等單純字詞視為命令證據。
  - `review-pack` 模式：必含 `## 審查範圍`、`## 純事實清單` 與末尾哨兵 `<<<審查包結束>>>`。
  - `skip` 模式（第 3 輪依 `review-p1-r2.md` 阻塞 #1 強化）：必含非空 `## 跳過理由`、`## 變更檔案清單`、`## 自核證據`；`## 變更檔案清單` 逐行檢查實際行號，拒絕任何非清單文字行或 0 條路徑，每條 `- ` / `* ` 清單行僅允許最多一組尾端說明括號（須前接空白或緊接結尾反引號，且括號內不含反引號／路徑／副檔名），剩餘路徑若含反引號必為單一完整 `` `path` `` pair、不含空白／`,`／`、`／`;`／`*`／`?`／`{`／`}`／`..`／純斜線，並依 basename 嚴格白名單（不分大小寫 `LICENSE`、`LICENSE.md`、`LICENSE.txt` 或 `.md`/`.txt`/`.rst`/`.adoc`/`.png`/`.jpg`/`.jpeg`/`.gif`/`.svg`/`.webp`）攔截多路徑並列與非白名單檔案。
- **`invoke-codex-auditor.sh --confirm-round` 強制綁定 `--confirm-scope`**（第 3 輪依 `review-p1-r2.md` 建議修訂）：僅允許搭配 `--mode milestone`，且帶 `--confirm-round` 時必同時提供 `--confirm-scope <diff-range-or-file>`（缺則 exit 1），於 `--dry-run` 與 `3C` prompt 明確綁定受審修正範圍（並於 prompt 內反引號以 `\` 跳脫，避免 bash quiet-error）；同步更新 `SKILL.md` 與 `artifacts.md` 契約說明。

## 2. 已驗證／未驗證
- **已驗證**：
  - `for f in teamwork-workflow/skill/scripts/*.sh teamwork-workflow/tests/selftest.sh; do /bin/bash -n "$f" || exit 1; done` → 全部通過（macOS `/bin/bash` 3.2.57，受測 SHA：`99a7b76d4cdc21a9f65815742bec1bcee0670144`）
  - `/bin/bash teamwork-workflow/tests/selftest.sh` → 通過（`PASS=148 FAIL=0`，含 `review-p1-r2.md` 全部正反例、heading／fenced／多行清單舉證、多路徑免審拒審與 `--confirm-round` 強制綁定 `--confirm-scope`；stdout/stderr 掃描 0 筆 bash 3.2 quiet-error；受測 SHA：`99a7b76d4cdc21a9f65815742bec1bcee0670144`）
  - `LC_ALL=C /bin/bash teamwork-workflow/tests/selftest.sh` → 通過（`PASS=148 FAIL=0`，確認 `awk` 在位元組語系下與 UTF-8 相容）
  - `wc -c teamwork-workflow/skill/SKILL.md teamwork-workflow/teamwork-spec.md` → `9108` bytes（`< 16000`）與 `10261` bytes（`< 24000`），且 `SKILL.md` 11 個宿主禁字全部 0 命中
  - `git diff --check 9cdfd7d3e62adf6cce0620912d2d5f411e92f1e8..99a7b76d4cdc21a9f65815742bec1bcee0670144` → 通過（受測 SHA：`99a7b76d4cdc21a9f65815742bec1bcee0670144`）
- **未驗證**：
  - `shellcheck -S warning` → 本機未安裝 `shellcheck`，依規劃書交由後續 GitHub Actions Ubuntu CI 驗證。
  - 真實 `claude` / `codex` CLI 呼叫 → 階段驗證以 mock CLI 擷取 prompt 並搭配 `--dry-run` 驗證，未執行線上付費 CLI 實測。

## 3. 下一步
1. 由整合者於 `/Users/eason/playground/workflow-p0-p1` 送第 3 輪 Codex 唯讀審查（整合分支基準 `ece133700bdbda347bc3bf8389fe095a0e7cddb4`，共同起點 `9cdfd7d3e62adf6cce0620912d2d5f411e92f1e8`，受審 SHA `99a7b76d4cdc21a9f65815742bec1bcee0670144`）。
2. 審查通過後依 `git-branch-workflow` 4.5 / 4.6 整合回 `feat/claude-dd-p0` 並執行整合驗證。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 使用 macOS 內建 `/bin/bash`（GNU bash 3.2.57）執行 `teamwork-workflow/tests/selftest.sh`，不需額外 `.env` 或機密設定。
