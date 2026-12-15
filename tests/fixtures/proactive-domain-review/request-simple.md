# Request: 簡單工具腳本微調

## 目標
- 調整單一 CLI 工具的說明文字輸出格式。

## 非目標
- 不變更任何硬體架構、網路設定或採購規格。

## 邊界條件與限制
- 保持原有命令列參數相容性。

## 可驗證驗收標準
- [ ] AC-1: 簡單任務不須展開領域隱性前提反問即可通過 `check-artifacts.sh request`（驗證方式：`bash teamwork-workflow/skill/scripts/check-artifacts.sh request tests/fixtures/proactive-domain-review/request-simple.md`）

## 執行環境與流程備註
- 目標路徑：`./cli-helper`
- 是否套用 git-branch-workflow：否
- 任務類型：純程式實作
- 任務級別：簡單
