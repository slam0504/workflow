# Request: 舊版四標題需求規格（向後相容基準）

## 目標
- 驗證既有 4 標題需求規格在未宣告任務級別與任務類型時維持向後相容。

## 非目標
- 不新增額外領域審查區段或流程備註欄位。

## 邊界條件與限制
- 僅保留 Teamwork 舊版四個必填章節標題。

## 可驗證驗收標準
- [ ] AC-1: 舊版 4 標題規格維持通過 `check-artifacts.sh request`（驗證方式：`bash teamwork-workflow/skill/scripts/check-artifacts.sh request tests/fixtures/proactive-domain-review/request-legacy.md`）
