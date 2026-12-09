# 規劃書：fix-audit-empty-blocking（修補 check-artifacts.sh 誤判 `[阻塞] 無`）

- **Topic**：`fix-audit-empty-blocking`
- **基準起點**：`origin/main`（`b6cd6a57e3e0aa2a0bce627df8181f6ca97e3f9b`）
- **規劃書 Tag**：`fix-audit-empty-blocking-plan-v1`
- **共同起點 Tag**：`fix-audit-empty-blocking-base-v1`
- **整合分支／worktree**：`feat/fix-audit-empty-blocking`（`/Users/eason/playground/workflow-int-audit-empty`）
- **階段分支／worktree（單一階段 p1）**：`feat/fix-audit-empty-blocking-p1-fix`（`/Users/eason/playground/workflow-audit-empty-p1`）
- **審查要求**：涉及核心驗證腳本與自動化測試，必走 Codex 4.4 唯讀審查（不適用免審白名單）。

## 問題背景（來自 trial-log.md 2026-12-09 實測）
`teamwork-workflow/skill/scripts/check-artifacts.sh` 的 `check_audit_detail()`（第 172 行 `is_blocking_list`）將任何以 `[阻塞]` 開頭的行都當成待舉證的阻塞問題；當 Codex 在「審計結論：通過」報告寫出 `**[阻塞] 無。**` 或 `- **[阻塞] 無。** 未發現驗收未達...` 時，腳本誤報 `missing structured evidence` 並以 exit 1 結束。

## 行為規格（BDD → TDD）
僅當下列三項條件**同時成立**時，才豁免該 `[阻塞]` 區段之結構化證據要求：
1. 報告最後非空行嚴格為 `審計結論：通過`（`審計結論：需修正` 報告絕不豁免任何 `[阻塞]` 條目）。
2. 該 `[阻塞]` 區段不含後續非空白正文或縮排子項（避免 `### [阻塞] 無` 或 `- [阻塞] 無` 下方夾帶未舉證問題）。
3. 該行去除開頭縮排、標題 `#` 或清單符號（`-`/`*`/`1.`/`1)`）、選填粗體 `**`、`[阻塞]`、選填粗體 `**`、選填冒號 `(：|:)` 與空白後，內容符合以下之一（ASCII 大小寫不敏感，且須嚴格在 `export LC_ALL=C` 下避免 UTF-8 `[...]` 單 byte 誤判）：
   - 獨立空值詞：`無阻塞問題`、`無阻塞項目`、`無阻塞項`、`無阻塞`、`無發現`、`無`、`none`、`n/a`，其後可接選填 `(。|\.)` 與選填 `**` 即結束；
   - 上述獨立空值詞後緊接句號 `(。|\.)`（可帶 `**`）與單行說明文字（例如 `- **[阻塞] 無。** 未發現驗收未達、越界修改、假測試、未實作項目或安全缺陷。`）；
   - 上述獨立空值詞後緊接括號補充（`（...）` 或 `(...)`）即結束。

**反例（必仍 exit 1）**：
- 以 `無` 開頭但非獨立空值詞的實質問題：`無法通過測試`、`無論如何都須修正`、`無效參數未檢查`
- `審計結論：需修正` 報告內的 `- **[阻塞] 無。**`
- `### [阻塞] 無` 下一行帶有未附證據的正文，或 `- **[阻塞] 無**` 底下有縮排子行
- 逗號後夾帶實質問題（例如 `- [阻塞] 無，但實際缺少整合測試`）

## 階段 p1 允許修改檔案與完成條件
- **允許修改**：
  - `teamwork-workflow/skill/scripts/check-artifacts.sh`
  - `teamwork-workflow/tests/selftest.sh`
  - `README.md`（同步更新 `selftest.sh` 通過項數）
- **禁止修改**：其他所有檔案。
- **驗證指令**（全部必過，含 macOS Bash 3.2 與 UTF-8 locale 測試）：
  1. `for s in $(git ls-files '*.sh'); do /bin/bash -n "$s" || exit 1; done`
  2. `bash teamwork-workflow/tests/selftest.sh`
  3. `/bin/bash teamwork-workflow/tests/selftest.sh`
  4. `LC_ALL=en_US.UTF-8 /bin/bash teamwork-workflow/tests/selftest.sh`
  5. `bash git-branch-workflow/sim-v0.6.sh`
  6. `bash workflow-qa/tests/test-doc-size-gate.sh`
  7. `bash workflow-qa/doc-size-gate.sh --ci`
- **交接紀錄**：`/Users/eason/playground/workflow-records/fix-audit-empty-blocking/handoff-p1.md`（階段執行者寫檔，整合者 commit）。
