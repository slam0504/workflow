M5 發現 1 項資料安全阻塞：兩支新入口可能覆寫並刪除既有的 prompt 同名檔案。

## 1. 審查範圍與依據

- 工作目錄：`/tmp/workflow-p7`
- 基準 SHA：`3b3cc109b98fd2c242e3c6ccc46e433d6f06deb3`
- 受審 SHA：`6103f3d02537d622bcdc5444f6393ee3d9f35dcf`
- 依據：指定的 `request.md`、`milestones.md` 第 199–220 行 M5 規劃，以及指定的 `audit-checklist.md`。
- 已讀兩支新入口、完整新增測試、舊入口、調度器、Agent adapters、產出檢查器及保存的 `logs/m5-r1.log`。

本次未修改檔案、未執行 git 寫入。

## 2. 驗收標準逐項核對

以下程式路徑均相對於工作目錄。

| M5 驗收項目 | 核對結果與證據 |
|---|---|
| 新增中立 planner 入口，保留參數與 prompt 契約 | 已實作。`invoke-planner.sh:51–105` 解析參數，`:176–187` 傳遞角色、Agent、tier、model；`:213–243` 保留固定章節、高風險獨立切片及半號里程碑要求。 |
| 新增 auditor 入口，保留確認輪及非 git 目錄處理 | 已實作。`invoke-auditor.sh:142–163` 保留確認輪限制；`:299–305` 保留 3C 範圍要求。`agents.d/codex.sh:35–39` 處理 `--skip-git-repo-check`。 |
| 執行後檢查產出；host-subtask 回傳 5 並提供後續指令 | 已實作。planner `:253–265`、auditor `:319–332` 分別呼叫 `check-artifacts.sh`，並提供 host 後續驗證說明。 |
| 測試涵蓋 3／2／1 Agent、dry-run、確認輪、錯誤碼及 prompt | 測試原文涵蓋上述項目：`test-entries.sh:258–609`。保存紀錄 `logs/m5-r1.log:1–126` 綁定受審 SHA，實際包含 121 筆 PASS、0 筆 FAIL、`RC_ENTRIES=0`。 |
| 舊腳本及檢查器不變，既有測試零迴歸 | `git diff HEAD^ HEAD --name-status` 僅列出允許新增的三個檔案。保存紀錄 `logs/m5-r1.log:127–307` 包含 177 筆 PASS、0 筆 FAIL、`RC_SELFTEST=0`。 |

本次獨立實測：

- 三個新增檔案分別執行 `/bin/bash -n`，均 exit 0；環境為 Bash 3.2.57。
- 12 項唯讀檢查全部符合預期：三種 Agent 的 planner／auditor dry-run、合法與非法確認輪、未知 Agent、缺設定及非法 model。對應退出碼為 0／1／2／4，且未建立輸出目錄。
- `git status --porcelain --untracked-files=all` exit 0，stdout 為空；stderr 有 macOS git 啟動器無法建立快取的沙盒診斷。

因此，AC-2、AC-4、AC-5 的 **M5 對應部分**有上述證據；不代表全專案驗收已完成。

## 3. 問題清單

### [阻塞] B1：固定 prompt 路徑會破壞既有檔案

證據：

- [invoke-planner.sh:243](/tmp/workflow-p7/teamwork-workflow/skill/scripts/invoke-planner.sh:243)：以 `>` 直接寫入 prompt。
- [invoke-planner.sh:247](/tmp/workflow-p7/teamwork-workflow/skill/scripts/invoke-planner.sh:247)：固定使用 `${OUTPUT}.prompt.md`；第 254、268 行直接刪除該路徑。
- [invoke-auditor.sh:309](/tmp/workflow-p7/teamwork-workflow/skill/scripts/invoke-auditor.sh:309)：相同覆寫行為；第 313–314 行決定並寫入固定路徑，第 320、335 行刪除。

兩支入口皆未檢查該路徑是否已存在、是否為 symlink，或是否與輸入檔重疊。例如指定 `--request /work/plan.md.prompt.md --output /work/plan.md`，入口會在調度前覆寫需求檔；後續即使因設定錯誤退出，仍會刪除它。若該路徑為 symlink，重新導向也會覆寫其目標內容。

這是由已讀程式碼直接確認的資料損毀路徑，屬檢查清單第一層硬阻塞，無須套用第二層重大三條件。未執行破壞性重現。

修正應使用不覆寫既有檔案的唯一 prompt 路徑，只清理本次建立的檔案，並補上既有檔案、symlink 及輸入重疊的保全測試。

### [建議] 加強 prompt 契約斷言

`test-entries.sh:282` 的正規表示式允許只出現 `M2.5` 就通過，不能獨立保證「半號插隊必補子任務」仍存在。建議拆成兩個斷言。目前實作確實保留該要求，因此此項不構成阻塞。

## 4. 未驗證項目與原因

- **新增測試與 selftest 未於本次完整重跑**：套件需要建立暫存檔，且新增測試會執行 fixture 的 `git init`，不符合本次嚴格唯讀限制。121／177 項結果來自已讀、且 SHA 相符的保存紀錄。
- **ShellCheck 未執行**：`command -v shellcheck` exit 1；依規劃 A4，仍待 CI 驗證。
- **未執行實際 Agent CLI、host 子任務及變異測試**：涉及外部程序或寫入。本次確認的是調度組裝、靜態控制流程及保存的 mock CLI 測試結果。
- 首次以 heredoc 啟動唯讀檢查時，遭沙盒拒絕建立 shell 暫存檔；已改用 `python3 -c`，完成上述 12 項檢查。

審計結論：需修正